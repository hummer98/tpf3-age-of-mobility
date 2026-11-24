-- Minimum-distance fare (decision D-20261116-39): a ride of D metres or
-- less pays what vanilla charges for D; a longer one pays vanilla's
-- distance price, with no boarding charge (D-20261116-35). Each ride is
-- priced on its own, so a change of vehicle pays the minimum again (as on
-- real networks). There is no town test: it made a works bus between two
-- stops of one town pay a town flat fare it could never cover, and it cost
-- engine reads per ride (stop -> station group -> town).
--
-- How: the engine sends OnCalcTicketPrice (id SimEntityAtVehicleSystem,
-- param = list of { vehicleEntity, lineEntity, simEntity, basePrice,
-- distance }, scripts/gamescript.d.tl) whenever passengers leave a vehicle,
-- and multiplies each price by the answer's [i] (vanilla's
-- deliver_passengers subvention does the same, x2 per matching ride). The
-- multiplier is max(1, D / distance) x price index (city_flat_fare/fare.lua):
-- basePrice is proportional to the distance, so the minimum is vanilla's
-- price for D with the vehicle's price factor and the advanced passenger
-- income setting in it, and the price does not jump at D. Answers of
-- several scripts and features multiply (core/dispatch.lua combine), so the
-- company rank multiplier and rank_fare_off still act on top.
--
-- The price index (core/price_index.lua, 1 unless price_index is on) is the value of money
-- and scales every ride (D-20261115-41), also one whose distance cannot be
-- told.
--
-- The feature id stays city_flat_fare (its name changed): the id is the key
-- of the on/off setting in every save and of the saved data, and a new id
-- would leave the old one's data in the saves with no onDisable. The D
-- setting has a new key (min_distance), so a save's choice of the old
-- flat amount is not read as a distance.
--
-- Cost: the event is frequent and runs on varying worker Lua states. A ride
-- costs a few arithmetic steps and no engine call; the state is not read
-- per event: the counts of the monthly log line are buffered per worker and
-- written every FLUSH_ITEMS rides or FLUSH_SECS seconds, and at a month
-- change. A month's line is logged LINE_GRACE_SECS real seconds after the
-- month ended (or at the next month change, if that comes first), so the
-- counts other workers write after the month ended still go into it. It
-- used to wait a whole month: the line at the start of month N then was
-- month N - 2's, which read as a wrong number next to the other features'
-- month lines (in-game check 2026-11-16). A worker writes its old month's
-- buffer at its first event or update in the new month, so seconds are
-- enough.

local engine = require "hummer_age_of_mobility::/core/engine.lua"
local fare = require "hummer_age_of_mobility::/features/city_flat_fare/fare.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"

local F = {}

F.id = "city_flat_fare"
F.name = { ja = "最低距離運賃（短い乗車は一律）", en = "Minimum-distance fare" }
F.description = {
	ja = "1回の乗車ごとに運賃を決めます。最低距離までの短い乗車は一律の額、それより長い乗車はバニラと同じ距離比例の運賃です（初乗りなし）。乗り換えるたびに払います。額は物価指数に連動します。",
	en = "Prices each ride on its own. A short ride up to the minimum distance pays one flat amount; a longer ride pays vanilla's distance price (no boarding charge). Paid again on every change. The amount follows the price index.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "min_distance",
		name = { ja = "最低距離", en = "Minimum distance" },
		tooltip = {
			ja = "これ以下の乗車は、この距離を乗ったときのバニラの運賃を払います。500 m（初期設定）なら、難易度が初期設定のバスで約1,800です。",
			en = "A ride up to this distance pays vanilla's price for this distance. At the default 500 m, that is about 1,800 for a bus at default difficulty.",
		},
		values = {
			{ value = 200, ja = "200 m", en = "200 m" },
			{ value = 300, ja = "300 m", en = "300 m" },
			{ value = 500, ja = "500 m", en = "500 m" },
			{ value = 750, ja = "750 m", en = "750 m" },
			{ value = 1000, ja = "1,000 m", en = "1,000 m" },
		},
		default = 3,
	},
}

local EVENT = "OnCalcTicketPrice"
-- passengers; freight comes as TransportVehicleSystem (mechanics probe P5)
local PASSENGERS = "SimEntityAtVehicleSystem"

-- the first FIRST_MAX passenger events of each load get a line each (the
-- first ride's distance and basePrice, value and type), so every check in
-- game, also of a reloaded save, sees some
local FIRST_MAX = 5
-- buffered rides / seconds before a worker writes its counts
local FLUSH_ITEMS = 500
-- (a game month is only a minute or two of real time at x1)
local FLUSH_SECS = 10
-- real seconds after a month change before the closed month's line goes
-- out: two flush periods for the other workers' late counts
local LINE_GRACE_SECS = 2 * FLUSH_SECS
-- other ids of the event kept apart in the monthly line
local OTHER_MAX = 8
-- distance histogram of the monthly line: BINS bins of BIN metres (keys
-- h1..hBINS, flat numbers so the buffer merge stays a sum; only the bins
-- with rides are kept, the saved data stays small) and hover
local BIN = 100
local BINS = 30

local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

local function newStats()
	return {
		events = 0, rides = 0,
		-- where the ride's distance came from (fare.rideDistance)
		byDistance = 0, byBase = 0, none = 0,
		-- rides whose distance / basePrice is not a positive number: tells
		-- whether the engine fills them for passengers at all
		badDistance = 0, badBase = 0,
		-- event distances not used: basePrice / distance far from RATE
		rejected = 0,
		-- rides at or under D (multiplier above the index or at it, D exact)
		short = 0,
		-- multipliers answered (without the index: what D adds)
		mulSum = 0, mulMax = 0,
		-- basePrice / distance over the rides that had both: vanilla's rate
		-- per metre as the engine applies it (checks fare.RATE; its spread
		-- tells whether distance leaves out what basePrice has, the climb)
		rateSum = 0, rateN = 0, rateMin = 0, rateMax = 0,
		distSum = 0, hover = 0,
		flushes = 0, other = {},
	}
end

-- ids of the event other than passengers, at most OTHER_MAX of them
local function addOther(o, key, n)
	if o[key] == nil then
		local count = 0
		for _ in pairs(o) do count = count + 1 end
		if count >= OTHER_MAX then return end
	end
	o[key] = (tonumber(o[key]) or 0) + n
end

local function addStats(into, from)
	for k, v in pairs(from) do
		if type(v) == "number" then
			if k == "mulMax" or k == "rateMax" then
				into[k] = math.max(tonumber(into[k]) or 0, v)
			elseif k == "rateMin" then
				-- 0: none yet
				local a = tonumber(into[k]) or 0
				if v > 0 and (a <= 0 or v < a) then into[k] = v end
			else
				into[k] = (tonumber(into[k]) or 0) + v
			end
		end
	end
	into.other = type(into.other) == "table" and into.other or {}
	for id, n in pairs(from.other or {}) do addOther(into.other, id, n) end
end

local function init()
	-- tells a buffer of this save from one a reused Lua state kept from
	-- another save loaded before (a reload of the same save: the load
	-- stamp, see newBuf)
	return { token = string.format("%d-%d", os.time(), math.random(1, 1000000000)), cur = newStats(), first = 0 }
end

------------------------------------------------------------------------
-- per-worker buffer (rebuildable: losing it loses only log counts)
------------------------------------------------------------------------

local buf = nil
-- month this worker last saw closed in the state: update skips the state
-- read until the month changes
local knownClosed = nil
-- os.time when the closed month's line is due, as this worker last saw
-- the state (nil: none waiting): update reads the state again only then
local lineDue = nil

-- id of this load (core/load_marker.lua), nil when it cannot be read
local function loadStamp()
	local ok, m = pcall(loadMarker.read)
	return ok and type(m) == "table" and m.stamp ~= nil and tostring(m.stamp) or nil
end

local function newBuf(ctx, month)
	local s = ctx.state:get()
	-- a save without this feature's data yet: the month count starts here
	-- rather than wait for the next month change
	if s.month == nil and month >= 0 and not ctx.state:broken() then
		s.month, s.cur = month, newStats()
		ctx.state:set(s)
	end
	local stamp = loadStamp()
	local first = tonumber(s.first) or 0
	if s.firstStamp ~= stamp then first = 0 end
	return { token = s.token, stamp = stamp, month = month, stats = newStats(), pending = false,
		since = os.time(), firstDone = first >= FIRST_MAX or ctx.state:broken() }
end

local function flush(ctx)
	if not buf or not buf.pending then return end
	local s = ctx.state:get()
	if s.token ~= buf.token or loadStamp() ~= buf.stamp then
		-- another save, or the same one loaded again: what was counted
		-- before the load is not in this save's months
		buf = nil
		return
	end
	local open = tonumber(s.month)
	-- a month no update has opened yet: kept until one has, else these
	-- counts would become the closing month's
	if open and buf.month > open then return end
	s.cur = type(s.cur) == "table" and s.cur or newStats()
	buf.stats.flushes = buf.stats.flushes + 1
	-- the month the counts are from while it is still open (cur) or waits
	-- for its line (prev); counts of an older month (a worker that slept)
	-- go into the open one
	local into = s.cur
	if open and buf.month == open - 1 and type(s.prev) == "table" then into = s.prev end
	-- an older month's rides that missed its line (its grace was over):
	-- counted, so the line shows whether LINE_GRACE_SECS is long enough
	if open and buf.month < open and into == s.cur then
		s.cur.lateRides = (tonumber(s.cur.lateRides) or 0) + (tonumber(buf.stats.rides) or 0)
	end
	addStats(into, buf.stats)
	ctx.state:set(s)
	buf.stats, buf.pending, buf.since = newStats(), false, os.time()
end

local function ensureBuf(ctx, month)
	if buf and buf.month == month then return end
	if buf then flush(ctx) end
	buf = newBuf(ctx, month)
end

------------------------------------------------------------------------
-- logs
------------------------------------------------------------------------

local function num(v)
	v = tonumber(v)
	if not v then return "-" end
	return string.format("%.4g", v)
end

local function avg(sum, n)
	n = tonumber(n) or 0
	if n <= 0 then return "-" end
	return string.format("%.4g", (tonumber(sum) or 0) / n)
end

-- one line per event for the first events of a load, counted in the state
-- (the next event may land on another worker)
local function logFirst(ctx, n, ride)
	if buf.firstDone then return end
	local s = ctx.state:get()
	if ctx.state:broken() or s.token ~= buf.token then
		buf.firstDone = true
		return
	end
	local k = tonumber(s.first) or 0
	if s.firstStamp ~= buf.stamp then k = 0 end
	if k >= FIRST_MAX then
		buf.firstDone = true
		return
	end
	s.first, s.firstStamp = k + 1, buf.stamp
	ctx.state:set(s)
	if s.first >= FIRST_MAX then buf.firstDone = true end
	ctx.log.info(string.format("ride sample %d/%d: %d rides in the event; first: distance=%s (%s), basePrice=%s (%s), distance from %s = %s m, x%s (D %s m, price index %s), line=%s",
		s.first, FIRST_MAX, n, tostring(ride.distance), type(ride.distance), tostring(ride.base), type(ride.base),
		ride.src, num(ride.d), num(ride.m), num(ride.D), num(ride.index), tostring(ride.line)))
end

-- the upper edge of the bin where q of the rides with a distance are
-- reached ("<300": bins hold [lo, hi)), ">=3000" in the overflow
local function quantile(c, total, q)
	if total <= 0 then return "-" end
	local want, acc = q * total, 0
	for i = 1, BINS do
		acc = acc + (tonumber(c["h" .. i]) or 0)
		if acc >= want then return "<" .. tostring(i * BIN) end
	end
	return ">=" .. tostring(BINS * BIN)
end

-- The closed month in numbers for readers outside the game script (the
-- telemetry recorder reads s.month_summary, the state flattened for it
-- cuts big tables): the same numbers as the month line, so a viewer and
-- the log agree. Replaced at each close; set also for a month without
-- events (no line then), so a quiet month reads as 0 rides, not missing.
local function summaryOf(ctx, month, c)
	local v = {}
	local function put(k, x)
		x = tonumber(x)
		if x ~= nil and x == x and x ~= math.huge and x ~= -math.huge then v[k] = x end
	end
	local rides = tonumber(c.rides) or 0
	local measured = (tonumber(c.byDistance) or 0) + (tonumber(c.byBase) or 0)
	local rateN = tonumber(c.rateN) or 0
	put("events", tonumber(c.events) or 0)
	put("rides", rides)
	put("by_distance", tonumber(c.byDistance) or 0)
	put("by_base", tonumber(c.byBase) or 0)
	put("none", tonumber(c.none) or 0)
	put("bad_distance", tonumber(c.badDistance) or 0)
	put("bad_base", tonumber(c.badBase) or 0)
	put("rejected", tonumber(c.rejected) or 0)
	put("short", tonumber(c.short) or 0)
	if measured > 0 then
		put("short_ratio", (tonumber(c.short) or 0) / measured)
		put("dist_avg_m", (tonumber(c.distSum) or 0) / measured)
	end
	if rides > 0 then put("mul_avg", (tonumber(c.mulSum) or 0) / rides) end
	put("mul_max", c.mulMax)
	if rateN > 0 then
		put("rate_avg", (tonumber(c.rateSum) or 0) / rateN)
		put("rate_min", c.rateMin)
		put("rate_max", c.rateMax)
	end
	put("d_m", ctx.options.min_distance)
	for i = 1, BINS do
		local h = tonumber(c["h" .. i]) or 0
		if h > 0 then v["h" .. i] = h end
	end
	put("hover", tonumber(c.hover) or 0)
	put("flushes", tonumber(c.flushes) or 0)
	put("late_rides", tonumber(c.lateRides) or 0)
	return { month = tonumber(month), v = v }
end

local function monthLine(ctx, s, month, c)
	s.month_summary = summaryOf(ctx, month, c)
	if (tonumber(c.events) or 0) == 0 and next(c.other or {}) == nil then return end
	local other = {}
	for id, n in pairs(c.other or {}) do other[#other + 1] = tostring(id) .. "=" .. tostring(n) end
	table.sort(other)
	local rides = tonumber(c.rides) or 0
	local measured = (tonumber(c.byDistance) or 0) + (tonumber(c.byBase) or 0)
	local hist = {}
	for i = 1, BINS do
		local h = tonumber(c["h" .. i]) or 0
		if h > 0 then hist[#hist + 1] = string.format("%d-%d:%d", (i - 1) * BIN, i * BIN, h) end
	end
	if (tonumber(c.hover) or 0) > 0 then hist[#hist + 1] = string.format("%d+:%d", BINS * BIN, c.hover) end
	ctx.log.info(string.format("month %s: events %d, rides %d | distance from event %d, from basePrice %d, neither %d (distance not > 0 %d, basePrice not > 0 %d, distance rejected %d) | at or under D (now %s m) %d (%s) | distance m: avg %s, p25 %s, p50 %s, p75 %s, p90 %s | multiplier avg %s, max %s | basePrice/distance avg %s, min %s, max %s | flushes %d, rides of an earlier month after its line %d | other ids: %s",
		tostring(month), tonumber(c.events) or 0, rides,
		tonumber(c.byDistance) or 0, tonumber(c.byBase) or 0, tonumber(c.none) or 0, tonumber(c.badDistance) or 0, tonumber(c.badBase) or 0, tonumber(c.rejected) or 0,
		num(ctx.options.min_distance), tonumber(c.short) or 0, measured > 0 and string.format("%.1f%%", 100 * (tonumber(c.short) or 0) / measured) or "-",
		avg(c.distSum, measured), quantile(c, measured, 0.25), quantile(c, measured, 0.5), quantile(c, measured, 0.75), quantile(c, measured, 0.9),
		avg(c.mulSum, rides), num(c.mulMax), avg(c.rateSum, c.rateN),
		(tonumber(c.rateN) or 0) > 0 and num(c.rateMin) or "-", (tonumber(c.rateN) or 0) > 0 and num(c.rateMax) or "-",
		tonumber(c.flushes) or 0, tonumber(c.lateRides) or 0,
		#other > 0 and table.concat(other, " ") or "none"))
	-- its own line: 30 filled bins would push the summary past what a log
	-- line safely holds
	if #hist > 0 then
		ctx.log.info(string.format("month %s distance histogram (%d m bins): %s", tostring(month), BIN, table.concat(hist, " ")))
	end
end

-- The closed month's line once its grace is over (now: os.time); true
-- when it was logged and the slice changed. Otherwise lineDue is set to
-- when it will be due. s.prevMonth is missing in a save from before it
-- was kept: prev is always the month before the open one.
local function prevLine(ctx, s, now)
	lineDue = nil
	if type(s.prev) ~= "table" then return false end
	local at = tonumber(s.prevAt)
	local age = at and now - at or nil
	-- no time (an older save) or a clock that went back: due now
	if age and age >= 0 and age < LINE_GRACE_SECS then
		lineDue = at + LINE_GRACE_SECS
		return false
	end
	monthLine(ctx, s, tonumber(s.prevMonth) or ((tonumber(s.month) or 0) - 1), s.prev)
	s.prev, s.prevMonth, s.prevAt = nil, nil, nil
	return true
end

------------------------------------------------------------------------
-- the event
------------------------------------------------------------------------

local function field(item, k)
	local ok, v = pcall(function() return item[k] end)
	return ok and v or nil
end

local function priceRides(ctx, param)
	local items = engine.vec(param)
	local n = engine.maxn(items)
	local D = tonumber(ctx.options.min_distance) or fare.DEFAULT_D
	-- the value of money, for every ride (core: other features use it too)
	local index = priceIndex.value(ctx)
	local st = buf.stats
	st.events = st.events + 1
	local out, any = {}, false
	local firstRide = nil
	for i = 1, n do
		local item = items[i]
		if item ~= nil then
			local base = field(item, "basePrice")
			local distance = field(item, "distance")
			local m, src, d, rejected = fare.multiplier(distance, base, D, index)
			st.rides = st.rides + 1
			local b, dd = fare.positive(base), fare.positive(distance)
			if not dd then st.badDistance = st.badDistance + 1 end
			if not b then st.badBase = st.badBase + 1 end
			if rejected then st.rejected = st.rejected + 1 end
			if b and dd then
				local rate = b / dd
				st.rateSum, st.rateN = st.rateSum + rate, st.rateN + 1
				if st.rateMin <= 0 or rate < st.rateMin then st.rateMin = rate end
				if rate > st.rateMax then st.rateMax = rate end
			end
			if d then
				if src == "distance" then st.byDistance = st.byDistance + 1 else st.byBase = st.byBase + 1 end
				st.distSum = st.distSum + d
				local bin = math.floor(d / BIN) + 1
				if bin > BINS then
					st.hover = st.hover + 1
				else
					local k = "h" .. bin
					st[k] = (st[k] or 0) + 1
				end
				if d <= D then st.short = st.short + 1 end
			else
				st.none = st.none + 1
			end
			local mul = m / index
			st.mulSum = st.mulSum + mul
			if mul > st.mulMax then st.mulMax = mul end
			if m ~= 1 then out[i], any = m, true end
			if firstRide == nil then
				firstRide = { distance = distance, base = base, src = src, d = d,
					line = field(item, "lineEntity"), m = m, D = D, index = index }
			end
		end
	end
	buf.pending = true
	if firstRide then logFirst(ctx, n, firstRide) end
	if st.rides >= FLUSH_ITEMS or os.time() - buf.since >= FLUSH_SECS then flush(ctx) end
	return any and out or nil
end

local function countOther(id)
	addOther(buf.stats.other, tostring(id), 1)
	buf.pending = true
end

F.gameScript = {
	events = { EVENT },
	-- 2: the minimum-distance counts replaced the town ones (the old data
	-- is dropped: init)
	stateVersion = 2,
	init = function(_ctx) return init() end,
	update = function(ctx, _dt)
		local month = monthOf(engine.gameTime())
		if not month then return end
		-- this worker's counts of a month that is over
		if buf and buf.pending and buf.month < month then flush(ctx) end
		if knownClosed == month and (not lineDue or os.time() < lineDue) then return end
		local s = ctx.state:get()
		if ctx.state:broken() then
			knownClosed, lineDue = month, nil
			return
		end
		local m = tonumber(s.month)
		local changed = false
		if m == nil or m > month then
			-- first month (a partial one) or an older save: start counting
			s.month, s.cur, s.prev, s.prevMonth, s.prevAt = month, newStats(), nil, nil, nil
			changed = true
		elseif m < month then
			-- the month before, still waiting for its grace: out now
			if type(s.prev) == "table" then
				monthLine(ctx, s, tonumber(s.prevMonth) or (m - 1), s.prev)
			end
			local cur = type(s.cur) == "table" and s.cur or newStats()
			if month == m + 1 then
				s.prev, s.prevMonth, s.prevAt = cur, m, os.time()
			else
				-- months skipped (a load): nothing more to wait for
				monthLine(ctx, s, m, cur)
				s.prev, s.prevMonth, s.prevAt = nil, nil, nil
			end
			s.month, s.cur = month, newStats()
			changed = true
		end
		if prevLine(ctx, s, os.time()) then changed = true end
		if changed then ctx.state:set(s) end
		knownClosed = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name ~= EVENT then return nil end
		local month = monthOf(engine.gameTime())
		if month == nil then
			-- no clock: the fares still go, without counts
			month = -1
		end
		ensureBuf(ctx, month)
		if id ~= PASSENGERS then
			countOther(id)
			return nil
		end
		return priceRides(ctx, param)
	end,
	-- nothing of the fares stays in the save; the counts start over when
	-- the feature is switched on again
	onDisable = function(ctx)
		ctx.state:set(init())
		buf, knownClosed, lineDue = nil, nil, nil
	end,
}

return F
