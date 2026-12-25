-- Cargo base charge (decision D-20261216-05): a freight fare is a base
-- charge plus vanilla's distance price, the charge once per item when it
-- reaches its receiver, the same amount for every cargo type and receiver
-- (town building, industry, anything else). It is F in 1900 money ("0.5
-- km" = 1,900: vanilla's 3.8 $/m x 500 m) x the price index. Supply and
-- demand that spawned next to each other then pay more than a few metres'
-- price (from about 300 m an item pays more than the boost upkeep). The
-- part of D-20261117-06 that kept short freight cheap as in vanilla is
-- replaced; freshness is not.
--
-- How: base's freight event OnCalcTicketPrice (id TransportVehicleSystem,
-- param = list of { vehicleEntity, lineEntity, simEntity, stockListEntity,
-- basePrice, distance }, scripts/gamescript.d.tl) is answered with [i] =
-- 1 + F / basePrice[i] (cargo_base_fare/fare.lua), so basePrice x [i] =
-- basePrice + F. Answers multiply (core/dispatch.lua combine): the fresh
-- cargo surcharge (cargo_freshness, up to x1.3) also scales the charge,
-- and price_index's [0] is folded into every item (foldFare), which makes
-- the charge F x the index without this feature reading the index. An
-- item with no usable basePrice gets no answer (x1). Passengers are not
-- answered (city_flat_fare prices them). Vanilla's freight income setting
-- is not read: the charge is a fixed amount (plan, filled point (3)).
--
-- Unknown, for the e2e (docs/cargo_base_fare_ingame.md): whether an item
-- moved through a warehouse or a station gets the event once (basePrice
-- of both legs) or at each unloading. So the counts keep the receivers'
-- kinds and how many items came twice (by simEntity), and the last few
-- items are kept with their simEntity, basePrice and multiplier for the
-- read-only readout (cargo_base_fare/readout.lua, D-20261130-15).
--
-- Cost: a few arithmetic steps per item and no state read per event. The
-- receiver's kind costs at most two component reads the first time a
-- worker sees a stock list (TOWN_BUILDING, then INDUSTRY), then nothing:
-- a stock list's kind does not change, so it is cached per worker (up to
-- DEST_CACHE_MAX, cleared at a load). Counts gather in a per-worker buffer
-- written every FLUSH_ITEMS items or FLUSH_SECS seconds and at a month
-- change. core/perf.lua times the handler under this feature's id.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local fare = require "hummer_age_of_mobility::/features/cargo_base_fare/fare.lua"

local F = {}

F.id = "cargo_base_fare"
F.name = { ja = "貨物の基本料金", en = "Cargo base charge" }
F.description = {
	ja = "貨物の運賃に、1個ごとの基本料金を追加します。運賃は「基本料金 ＋ 距離に比例するバニラの運賃」になります。基本料金は、貨物が届け先（町でも産業でも）に着いたときに付き、品目によらず同じ額です（初期設定は1900年の額で1,900、バニラの運賃のおよそ 0.5 km 分。物価指数が掛かります）。倉庫で積み替えても1個につき1回です。",
	en = "Adds a base charge per item to cargo fares, so a fare is the base charge plus vanilla's distance price. The charge is added when the item reaches its destination, a town or an industry, and is the same for every cargo type (by default 1,900 in 1900 money, about vanilla's fare for 0.5 km; the price index applies). Cargo that goes through a warehouse still gets it only once.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "amount",
		name = { ja = "基本料金（km 換算）", en = "Base charge (in km)" },
		tooltip = {
			ja = "貨物1個の基本料金です。0.5 km は1900年の額で1,900（バニラの貨物の運賃のおよそ 0.5 km 分）で、0.25 km・1 km はその半分・2倍です。物価指数が掛かります。",
			en = "The base charge per item of cargo: 0.5 km is 1,900 in 1900 money (about vanilla's cargo fare for 0.5 km); 0.25 km and 1 km are half and twice that. The price index applies.",
		},
		-- value: F in 1900 money (fare.RATE x the distance)
		values = {
			{ value = 950, ja = "0.25 km", en = "0.25 km" },
			{ value = 1900, ja = "0.5 km", en = "0.5 km" },
			{ value = 3800, ja = "1 km", en = "1 km" },
		},
		default = 2,
	},
}

local EVENT = "OnCalcTicketPrice"
-- freight; passengers come as SimEntityAtVehicleSystem (city_flat_fare)
local FREIGHT = "TransportVehicleSystem"

-- items / seconds a worker buffers before it writes
local FLUSH_ITEMS = 500
local FLUSH_SECS = 10
-- stock lists whose kind a worker keeps
local DEST_CACHE_MAX = 20000
-- log lines over ~1000 characters get cut in game
local LOG_CHUNK = 950

local function CT() return api.type.ComponentType end

local function field(o, k)
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

-- id of this load (core/load_marker.lua), nil when it cannot be read
local function loadStamp()
	local ok, m = pcall(loadMarker.read)
	return ok and type(m) == "table" and m.stamp ~= nil and tostring(m.stamp) or nil
end

local function newStats()
	return {
		-- events, their items, items answered (a base charge), items with
		-- no usable basePrice (x1)
		events = 0, items = 0, charged = 0, noBase = 0,
		-- the base charges added (sum of F, 1900 money: before the price
		-- index and the fresh surcharge), the multipliers answered
		charge = 0, mulSum = 0, mulMax = 0, extreme = 0,
		-- receivers: a town building, an industry, anything else, no stock
		-- list (stockListEntity < 0 or missing)
		town = 0, industry = 0, other = 0, noStock = 0,
		-- items whose simEntity came before (this buffer or the state's last
		-- SEEN_MAX)
		repeats = 0,
		flushes = 0,
		-- items of a month already closed when their buffer was written
		lateItems = 0,
	}
end

local function addStats(into, from)
	for k, v in pairs(from) do
		if type(v) == "number" then
			if k == "mulMax" then
				into[k] = math.max(tonumber(into[k]) or 0, v)
			else
				into[k] = (tonumber(into[k]) or 0) + v
			end
		end
	end
end

local function init()
	-- token: tells a buffer of this save from one a reused Lua state kept
	-- from another save; total: since the feature was switched on
	return { token = string.format("%d-%d", os.time(), math.random(1, 1000000000)), cur = newStats(), total = newStats(),
		recent = {}, seen = {} }
end

------------------------------------------------------------------------
-- per-worker caches and buffer (rebuildable)
------------------------------------------------------------------------

-- [stock list entity] = "town" / "industry" / "other"
local destCache, destSize = {}, 0
-- the save and load the cache was filled in
local cacheKey = nil

local buf = nil
-- month this worker last saw closed in the state
local knownClosed = nil

-- the receiver's kind; at most two reads per stock list and worker
local function destOf(sl)
	if not sl or sl < 0 then return "noStock" end
	local d = destCache[sl]
	if d then return d end
	if engine.getComp(sl, CT().TOWN_BUILDING) then
		d = "town"
	elseif engine.getComp(sl, CT().INDUSTRY) then
		d = "industry"
	else
		d = "other"
	end
	if destSize >= DEST_CACHE_MAX then destCache, destSize = {}, 0 end
	destCache[sl] = d
	destSize = destSize + 1
	return d
end

local function newBuf(ctx, month)
	local s = ctx.state:get()
	-- a save without this feature's month yet: the count starts here
	if s.month == nil and month >= 0 and not ctx.state:broken() then
		s.month, s.cur = month, newStats()
		ctx.state:set(s)
	end
	local stamp = loadStamp()
	local key = tostring(s.token) .. "/" .. tostring(stamp)
	if key ~= cacheKey then
		-- entity ids of another save or load are not this one's
		cacheKey, destCache, destSize = key, {}, 0
	end
	-- recent: a ring of RECENT slots (tables reused: no table per item),
	-- at the next write position ri, rn filled
	return { token = s.token, stamp = stamp, month = month, stats = newStats(), sims = {}, simSet = {},
		recent = {}, ri = 1, rn = 0, pending = false, since = os.time() }
end

-- the buffered recent items, oldest first
local function recentList(b)
	local out = {}
	local start = b.rn < fare.RECENT and 1 or b.ri
	for k = 0, b.rn - 1 do
		local e = b.recent[(start - 1 + k) % fare.RECENT + 1]
		out[#out + 1] = { sim = e.sim, sl = e.sl, line = e.line, base = e.base, mul = e.mul, dest = e.dest, t = e.t }
	end
	return out
end

local function flush(ctx)
	if not buf or not buf.pending then return end
	local s = ctx.state:get()
	if s.token ~= buf.token or loadStamp() ~= buf.stamp then
		-- another save, or the same one loaded again
		buf = nil
		return
	end
	local open = tonumber(s.month)
	-- a month no update has opened yet: kept until one has (not tried
	-- again before FLUSH_SECS)
	if open and buf.month > open then
		buf.since = os.time()
		return
	end
	local st = buf.stats
	-- items another worker (or an earlier buffer) already had
	local seen = type(s.seen) == "table" and s.seen or {}
	local set = {}
	for _, k in ipairs(seen) do set[k] = true end
	for _, k in ipairs(buf.sims) do
		if set[k] then
			st.repeats = st.repeats + 1
		else
			set[k] = true
			seen[#seen + 1] = k
		end
	end
	if #seen > fare.SEEN_MAX then
		local kept = {}
		for i = #seen - fare.SEEN_MAX + 1, #seen do kept[#kept + 1] = seen[i] end
		seen = kept
	end
	s.seen = seen
	st.flushes = st.flushes + 1
	-- a closed month's items go into the open month, counted late
	if open and buf.month < open then st.lateItems = st.lateItems + st.items end
	s.cur = type(s.cur) == "table" and s.cur or newStats()
	s.total = type(s.total) == "table" and s.total or newStats()
	addStats(s.cur, st)
	addStats(s.total, st)
	local recent = type(s.recent) == "table" and s.recent or {}
	for _, e in ipairs(recentList(buf)) do recent[#recent + 1] = e end
	if #recent > fare.RECENT then
		local kept = {}
		for i = #recent - fare.RECENT + 1, #recent do kept[#kept + 1] = recent[i] end
		recent = kept
	end
	s.recent = recent
	ctx.state:set(s)
	buf.stats, buf.sims, buf.simSet = newStats(), {}, {}
	buf.ri, buf.rn = 1, 0
	buf.pending, buf.since = false, os.time()
end

local function ensureBuf(ctx, month)
	if buf and buf.month == month then return end
	if buf then flush(ctx) end
	buf = newBuf(ctx, month)
end

------------------------------------------------------------------------
-- the event
------------------------------------------------------------------------

local function remember(item, now, sl, base, m, dest)
	local slot = buf.recent[buf.ri]
	if slot == nil then
		slot = {}
		buf.recent[buf.ri] = slot
	end
	local sim = field(item, "simEntity")
	slot.sim = tonumber(sim) or (sim ~= nil and tostring(sim) or nil)
	slot.sl, slot.line = sl, tonumber(field(item, "lineEntity"))
	slot.base, slot.mul, slot.dest, slot.t = tonumber(base), m, dest, now
	buf.ri = buf.ri % fare.RECENT + 1
	if buf.rn < fare.RECENT then buf.rn = buf.rn + 1 end
end

local function handle(ctx, param)
	local now = engine.gameTime()
	ensureBuf(ctx, monthOf(now) or -1)
	local items = engine.vec(param)
	local n = engine.maxn(items)
	local amount = tonumber(ctx.options.amount) or fare.DEFAULT_F
	local st = buf.stats
	st.events = st.events + 1
	local out, any = {}, false
	for i = 1, n do
		local item = items[i]
		if item ~= nil then
			st.items = st.items + 1
			local base = field(item, "basePrice")
			local m = fare.multiplier(base, amount)
			if m then
				out[i], any = m, true
				st.charged, st.charge = st.charged + 1, st.charge + amount
				st.mulSum = st.mulSum + m
				if m > st.mulMax then st.mulMax = m end
				if m > fare.EXTREME then st.extreme = st.extreme + 1 end
			else
				st.noBase = st.noBase + 1
			end
			local sl = tonumber(field(item, "stockListEntity"))
			local dest = destOf(sl)
			st[dest] = st[dest] + 1
			local sim = field(item, "simEntity")
			if sim ~= nil then
				local k = tostring(sim)
				if buf.simSet[k] then
					st.repeats = st.repeats + 1
				else
					buf.simSet[k] = true
					buf.sims[#buf.sims + 1] = k
				end
			end
			remember(item, now, sl, base, m or 1, dest)
		end
	end
	buf.pending = true
	if st.items >= FLUSH_ITEMS or os.time() - buf.since >= FLUSH_SECS then flush(ctx) end
	return any and out or nil
end

------------------------------------------------------------------------
-- month close
------------------------------------------------------------------------

-- the month's numbers for readers outside the game script (the telemetry
-- reads s.month_summary): set also for a month without items
local function summaryOf(c)
	local v = {}
	for k, x in pairs(c) do
		x = tonumber(x)
		if x ~= nil and x == x and x ~= math.huge and x ~= -math.huge then v[k] = x end
	end
	local charged = tonumber(c.charged) or 0
	if charged > 0 then v.mulAvg = (tonumber(c.mulSum) or 0) / charged end
	return v
end

local function closeMonth(ctx, s, m)
	local c = type(s.cur) == "table" and s.cur or newStats()
	s.month_summary = { month = m, v = summaryOf(c) }
	local items = tonumber(c.items) or 0
	-- once a month, and only with items
	if items <= 0 then return end
	local charged = tonumber(c.charged) or 0
	local line = string.format("month %s: events %d, items %d (charged %d, no basePrice %d) | base charge +%.0f (1900 money, F now %s) | multiplier avg %s, max %s, over x%d %d | to town buildings %d, industries %d, other %d, no stock list %d | same item again %d | flushes %d, late items %d",
		tostring(m), tonumber(c.events) or 0, items, charged, tonumber(c.noBase) or 0,
		tonumber(c.charge) or 0, tostring(ctx.options.amount),
		charged > 0 and string.format("%.4g", (tonumber(c.mulSum) or 0) / charged) or "-", string.format("%.4g", tonumber(c.mulMax) or 0),
		fare.EXTREME, tonumber(c.extreme) or 0,
		tonumber(c.town) or 0, tonumber(c.industry) or 0, tonumber(c.other) or 0, tonumber(c.noStock) or 0,
		tonumber(c.repeats) or 0, tonumber(c.flushes) or 0, tonumber(c.lateItems) or 0)
	ctx.log.info(line:sub(1, LOG_CHUNK))
end

F.gameScript = {
	events = { EVENT },
	-- cur: the open month's counts, total: since switched on, recent: the
	-- last RECENT items, seen: the last SEEN_MAX simEntities (strings),
	-- month_summary: the closed month
	stateVersion = 1,
	init = function(_ctx) return init() end,
	update = function(ctx, _dt)
		local month = monthOf(engine.gameTime())
		if not month then return end
		-- this worker's counts of a month that is over
		if buf and buf.pending and buf.month < month then flush(ctx) end
		if knownClosed == month then return end
		local s = ctx.state:get()
		if ctx.state:broken() then
			knownClosed = month
			return
		end
		local m = tonumber(s.month)
		if m == nil or m > month then
			-- first month (a partial one) or a clock gone back: start counting
			s.month, s.cur = month, newStats()
			ctx.state:set(s)
		elseif m < month then
			closeMonth(ctx, s, m)
			s.month, s.cur = month, newStats()
			ctx.state:set(s)
		end
		knownClosed = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name ~= EVENT or id ~= FREIGHT then return nil end
		return handle(ctx, param)
	end,
	-- the charges already paid stay; the counts start over when the
	-- feature is switched on again
	onDisable = function(ctx)
		ctx.state:set(init())
		buf, knownClosed = nil, nil
	end,
}

return F
