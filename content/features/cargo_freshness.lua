-- Fresh cargo (decisions D-20261117-06, -53): an item of a perishable cargo type
-- (deadline 1286 s or less: meat, beverages, fish, vegetables, grain in
-- vanilla) is worth more the more of its deadline is left when it reaches
-- a town building: a freight surcharge and more town experience, up to
-- x1.3 with half the time or more left, x1.0 at the deadline and after it
-- (no penalty). Distance and speed play no part (for cargo, freshness
-- alone, and only for goods where freshness matters; distance
-- belongs to where industries are placed). Vanilla's supply rating is not
-- touched.
--
-- Only up to the demand: per town and cargo type, an item gets the reward
-- while the items rewarded in the last 12 months (this one included) are
-- fewer than the demand, the rest none (one kind pushed in
-- beyond the capacity should earn no bonus). The demand is base's own
-- figure, townBuildingSystem.getCargoSupplyAndLimit(town)[type][2], what
-- town_util.getCargoSupplyDemandsLandUse floors into "demand" and the town
-- window shows as "supply / demand". It is a year's items (D-20261129-16,
-- measured: 12 months of deliveries came to 1.0-1.6 times it), so the
-- count runs over a ring of 12 months (model.WINDOW; the closed months in
-- the state's hist), not one month; the setting can widen it (x2, or no
-- cap). Only rewarded items count: not those over the cap, so a pair
-- flooded for a month earns again as soon as old months leave the ring,
-- and not late ones (x1), so late deliveries never keep a line made
-- faster from earning (D-20261129-16). When the demand
-- cannot be read at all, the item is not capped (if the game cannot
-- tell, so be it).
-- docs/cargo_freshness_ingame.md has the checks.
--
-- Freight to anything that is not a town building (an industry): nothing.
-- Base gives no experience there, and there is no demand figure to cap a
-- surcharge with, so an industry could be flooded for a bonus the cap
-- exists to prevent (decision 2026-11-17: towns only).
--
-- How: base's town_growth.script.tl answers OnCalcTicketPrice from
-- TransportVehicleSystem (param: list of { vehicleEntity, lineEntity,
-- simEntity, stockListEntity, basePrice, distance }) and adds
-- expPerCargoItemToTown x 2^tier x the town's xp factor for every item
-- whose stockListEntity is a TOWN_BUILDING (no cap). This feature answers
-- the same event with [i] = the item's surcharge (base's own deliver_cargo
-- subventions answer freight the same way, [i] = 2 per matching item) (the core folds the price
-- index's [0] into it, core/dispatch.lua foldFare) and sums, per town,
-- base's experience of each rewarded item x (multiplier - 1) without the
-- town factor; at the month's close that sum x the town's factor
-- (town_util.getXpFactor: authority and construction bonus, as base
-- multiplies the item's own experience) goes out as raw experience
-- (Towns/_debugAddExperience, as passenger_speed_xp), the fraction carried.
-- passenger_speed_xp and prosperity_xp only count passenger arrivals, so
-- no item is counted twice.
--
-- The time left: SIM_CARGO.pickupTime (when the item was put on a
-- vehicle, D-20261117-53; not startTime, when it was made: an item that
-- waited long at a station but rode fast still earns, the reward is for
-- the transport) and deliveryExtensionDuration against the game clock,
-- all taken as ms; the
-- deadline is base's adjusted delivery time (getAdjustedDeliveryTime,
-- seconds, what base's cargo lifetime chart shows), the cargo file's
-- timeToDeliverInSeconds when that cannot be read. Whether the units fit
-- is to be checked in game: the first items of every load get a line with
-- the raw numbers, and the monthly line has the shares in quarters.
--
-- Cost (freight arrivals are many): an item to a town building costs one
-- read (SIM_CARGO; the building's town is cached per worker), an item to
-- anything else one read (its TOWN_BUILDING, which it lacks) and stops
-- there. A cargo type's deadline, tier and
-- category are read once per Lua state, the demand once per town, type and
-- month per worker. Counts gather in a per-worker buffer that reaches the
-- state every FLUSH_ITEMS perishable items or FLUSH_SECS seconds and at a
-- month change; the cap a worker applies is what the state had at its last
-- read (every SYNC_SECS, and at an event of a pair near its cap at most
-- every SYNC_SECS a worker, see NEAR_CAP) plus its own buffer.
-- Workers delivering to one pair within the same seconds can still pass
-- it, by what the others counted and had not written when it last read:
-- roughly at most FLUSH_ITEMS items a worker, besides what came in the up
-- to SYNC_SECS its read can be old; the monthly line counts those items
-- ("rewarded past the cap").
-- core/perf.lua times the handler under this feature's id.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local res = require "hummer_age_of_mobility::/core/res.lua"
local model = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
local card = require "hummer_age_of_mobility::/features/cargo_freshness/card.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
-- base's town of a building (cached), xp factor, developing test, raw
-- experience command and rounding carry: shared with passenger_speed_xp
local arrivals = require "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua"

local F = {}

F.id = "cargo_freshness"
F.name = { ja = "生鮮貨物の鮮度のご褒美", en = "Fresh cargo bonus" }
F.description = {
	ja = "期限が1286秒以下の生鮮貨物（バニラでは肉・飲料・魚・野菜・穀物。ほかの MOD の貨物も同じ基準。穀物はバニラでは町の需要にならないので、ご褒美は付きません）が町の建物に届いたとき、車両に積まれてからの期限の残りが多いほどその1個の割増運賃と町の経験値を増やします（残り50%以上で最大×1.3、残り0%で×1.0、その間は直線。期限切れは×1.0（割増なし）で、バニラと同じく町の「配達」の評価は下がります）。ご褒美は町・品目ごとに、直近12か月で需要の量までの個数だけです。距離と速さは使わず、バニラの供給の評価は変えません。産業への配送には付きません。期限は作られた時刻ではなく車両に積まれた時刻から数えるので、駅で積み込みを待った時間は数えません。",
	en = "When perishable cargo (deadline 1286 s or less: meat, beverages, fish, vegetables and grain in vanilla; other mods' cargo by the same rule; vanilla towns never demand grain, so grain earns nothing) reaches a town building, the more of its deadline is left since it was loaded onto a vehicle, the more that item earns: a freight surcharge and extra town experience (up to x1.3 with half the time or more left, x1.0 at none left, in a straight line between; late items x1.0 (no surcharge) and, as in vanilla, they lower the town's delivery rating). Over the last 12 months, only up to the demand per town and cargo type. Distance and speed play no part, and vanilla's supply rating is unchanged. Deliveries to industries get nothing. The deadline is counted from loading, not from when the item was made, so time spent waiting at the station does not count.",
}
F.defaultEnabled = true

-- the vehicle window's freshness card (card.lua)
F.strings = card.STRINGS

F.params = {
	{
		key = "fare_max",
		name = { ja = "割増運賃の最大", en = "Surcharge at most" },
		tooltip = {
			ja = "期限の残りが「最大になる残り」以上のときの運賃の倍率。×1.0 で割増運賃を付けません。",
			en = "The freight income multiplier when at least the \"full from\" share of the deadline is left. \"None\": no surcharge.",
		},
		values = {
			{ value = 1.0, ja = "×1.0（なし）", en = "x1.0 (none)" },
			{ value = 1.1, ja = "×1.1", en = "x1.1" },
			{ value = 1.2, ja = "×1.2", en = "x1.2" },
			{ value = 1.3, ja = "×1.3", en = "x1.3" },
			{ value = 1.5, ja = "×1.5", en = "x1.5" },
		},
		default = 4,
	},
	{
		key = "xp_max",
		name = { ja = "町の経験値の倍率の最大", en = "Town experience at most" },
		tooltip = {
			ja = "期限の残りが「最大になる残り」以上のとき、その1個が届いたときの町の経験値（バニラの値）に掛ける倍率。増えた分は月1回まとめて町の経験値に加算します。×1.0 では増やしません。",
			en = "The multiplier on the town experience that item gives in vanilla when at least the \"full from\" share of the deadline is left; the extra goes to the town once a month. \"None\": no extra town experience.",
		},
		values = {
			{ value = 1.0, ja = "×1.0（なし）", en = "x1.0 (none)" },
			{ value = 1.1, ja = "×1.1", en = "x1.1" },
			{ value = 1.2, ja = "×1.2", en = "x1.2" },
			{ value = 1.3, ja = "×1.3", en = "x1.3" },
			{ value = 1.5, ja = "×1.5", en = "x1.5" },
		},
		default = 4,
	},
	{
		key = "full_at",
		name = { ja = "最大になる残り", en = "Full from" },
		tooltip = {
			ja = "期限の残りがこの割合以上なら最大の倍率。0% から ここまでは直線で増えます。",
			en = "With at least this share of the deadline left, the full multiplier; from 0% up to it, in a straight line.",
		},
		values = {
			{ value = 0.25, ja = "25%", en = "25%" },
			{ value = 0.5, ja = "50%", en = "50%" },
			{ value = 0.75, ja = "75%", en = "75%" },
			{ value = 1.0, ja = "100%", en = "100%" },
		},
		default = 2,
	},
	{
		key = "cap",
		name = { ja = "ご褒美の上限", en = "Bonus up to" },
		tooltip = {
			ja = "町・品目ごとに、直近12か月でご褒美が付く個数の上限。",
			en = "How many items per town and cargo type can earn the bonus over the last 12 months.",
		},
		values = {
			{ value = 1, ja = "需要の量まで", en = "The demand" },
			{ value = 2, ja = "需要の2倍まで", en = "Twice the demand" },
			{ value = 0, ja = "上限なし", en = "No cap" },
		},
		default = 1,
	},
}

local EVENT = "OnCalcTicketPrice"
-- freight; passengers come as SimEntityAtVehicleSystem (city_flat_fare)
local FREIGHT = "TransportVehicleSystem"

local TOWN_GROWTH_CONFIG = "::/game_mechanics/towns/town_growth_config.res"
local TOWN_GROWTH_NEEDLE = "game_mechanics/towns/town_growth_config.res"
-- base's town_growth_config.res expPerCargoItemToTown
local EXP_PER_ITEM_DEFAULT = 10

-- perishable items to towns a worker
-- buffers before it writes, and seconds; small, because the cap of one
-- worker sees the others' counts only at its flush
local FLUSH_ITEMS = 200
-- seconds between two reads of the others' counts in a worker (a read
-- copies the state; a write copies it back, so reads come more often
-- than writes)
local SYNC_SECS = 2
-- A pair (town, type) near its cap (the last NEAR_CAP, FLUSH_ITEMS or
-- half a month's share of the cap, cap / 24, whichever is most) has the
-- state read at its first item of an event and this worker's counts
-- written at the end of it: the workers' counts meet there, so the cap is
-- passed by roughly at most what another worker counted and had not
-- written yet (it writes at FLUSH_ITEMS items or FLUSH_SECS seconds, and
-- at once in the window: the window is at least FLUSH_ITEMS so a whole
-- unwritten buffer cannot carry a worker across it unseen), besides what
-- came in the up to SYNC_SECS a read can be old. The cap counts 12
-- months, so a pair supplied steadily sits above half of it all year; a
-- window of half the cap (as when it counted one month) would cost these
-- round trips on nearly every event. A pair seen full is not read again
-- that month. The read (and its write) comes at most every SYNC_SECS a
-- worker, not a pair: one read renews every pair's counts, and a worker
-- serving many small pairs (all in the window) must not read and write
-- the whole state at the event of each.
local NEAR_CAP = 20
local FLUSH_SECS = 5
-- the first items of each load logged with the raw time numbers
local FIRST_MAX = 5
-- log lines over ~1000 characters get cut in game
local LOG_CHUNK = 950
-- town / cargo pairs named in the monthly line
local LOG_PAIRS = 8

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
		-- items in the events, to a town building, to anything else, no
		-- stock list entity
		items = 0, toTown = 0, toOther = 0, noStock = 0,
		-- items whose SIM_CARGO was gone, whose cargo type could not be read
		gone = 0, badCargo = 0,
		-- perishable items to towns: inside the demand, over it, of a town
		-- with no demand for the type, demand unreadable (uncapped)
		fresh = 0, inDemand = 0, over = 0, noDemand = 0, demandUnknown = 0,
		-- inside the demand and above x1 (fare or xp): rewarded; the sum of
		-- their fare multipliers and the money added (basePrice x (m - 1),
		-- before the price index), the raw experience added (before the
		-- town factor)
		rewarded = 0, fareSum = 0, fareN = 0, fareMoney = 0, xpRaw = 0,
		-- items late and with time numbers that give no share
		late = 0, badTime = 0,
		-- perishable items to anything else, and those surcharged
		industry = 0, industryRewarded = 0,
		-- the shares in quarters (model.BINS)
		h1 = 0, h2 = 0, h3 = 0, h4 = 0, h5 = 0,
		reads = 0, flushes = 0,
		-- state reads near a cap (sync), and at the close the items paid
		-- past the cap all the same (workers that judged on stale counts)
		capReads = 0, overPaid = 0,
		-- items of a month whose buffer came in after the month closed
		lateItems = 0,
	}
end

local function addStats(into, from)
	for k, v in pairs(from) do
		if type(v) == "number" then into[k] = (tonumber(into[k]) or 0) + v end
	end
end

local function newCur()
	-- used[town][cargo] items counted, demand[town][cargo] = { demand,
	-- supply } as read, xp[town] raw experience to add
	return { used = {}, demand = {}, xp = {}, st = newStats() }
end

local function init()
	-- tells a buffer of this save from one a reused Lua state kept from a
	-- save loaded before; hist: the closed months' rewarded items
	-- (model.pushMonth), what the 12-month cap counts besides the open month
	return { token = string.format("%d-%d", os.time(), math.random(1, 1000000000)), cur = newCur(), carry = {}, first = 0, hist = {} }
end

------------------------------------------------------------------------
-- per-Lua-state caches (rebuildable)
------------------------------------------------------------------------

-- [cargo type id] = { fresh, deadlineMs, rawSeconds, adjSeconds, tier, name }
local cargoCache = {}
-- building -> town (passenger_speed_xp/arrivals.lua)
local townCache = arrivals.newCache()
-- this worker's demand reads of the month: [town:cargo] = { d, s } or false
local demandCache = { month = nil, t = {} }
local expPerItem = nil

local function economyTier(category)
	local ok, tier = pcall(function()
		local econ = api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId))
		return econ.cargoCategories[category].tier
	end)
	return ok and tonumber(tier) or nil
end

local function cargoInfo(ct)
	local key = tonumber(ct)
	if key == nil then return nil end
	local info = cargoCache[key]
	if info ~= nil then return info or nil end
	local ok, c = pcall(function() return api.res.cargoTypeRep.get(key) end)
	if not ok or c == nil then
		-- not read again for every item of it
		cargoCache[key] = false
		return nil
	end
	local raw = tonumber(field(c, "timeToDeliverInSeconds"))
	info = { fresh = model.isTarget(raw), rawSeconds = raw, name = tostring(field(c, "name") or key) }
	if info.fresh then
		local okA, adj = pcall(function() return api.engine.util.stock.getAdjustedDeliveryTime(key) end)
		adj = okA and tonumber(adj) or nil
		if adj and adj > 0 then info.adjSeconds = adj end
		info.deadlineMs = (info.adjSeconds or raw) * 1000
		info.tier = economyTier(field(c, "category"))
	end
	cargoCache[key] = info
	return info
end

-- read once per Lua state; a miss keeps base's default rather than scan
-- the repository again on every event
local function expPer()
	if expPerItem then return expPerItem end
	local rep = res.genericRep()
	local id = rep and res.find(rep, TOWN_GROWTH_CONFIG, TOWN_GROWTH_NEEDLE)
	local ok, v = pcall(function() return tonumber(rep.get(id).data.expPerCargoItemToTown) end)
	expPerItem = ok and v or EXP_PER_ITEM_DEFAULT
	return expPerItem
end

-- base's demand and supply of a town for one cargo type, as
-- town_util.getCargoSupplyDemandsLandUse makes them (floor of the limit;
-- supply rounded up, at most the demand). nil when it cannot be read.
-- Once per town, type and month in a worker.
local function demandOf(st, month, town, ct)
	if demandCache.month ~= month then demandCache.month, demandCache.t = month, {} end
	local key = tostring(town) .. ":" .. tostring(ct)
	local v = demandCache.t[key]
	if v == nil then
		st.reads = st.reads + 1
		local ok, d, s = pcall(function()
			local all = api.engine.system.townBuildingSystem.getCargoSupplyAndLimit(town)
			local e = all[ct]
			if e == nil then return 0, 0 end
			local dd = math.floor(tonumber(e[2]) or 0)
			return dd, math.min(math.ceil(tonumber(e[1]) or 0), dd)
		end)
		v = ok and { d, s } or false
		demandCache.t[key] = v
	end
	if v == false then return nil end
	return v[1], v[2]
end

------------------------------------------------------------------------
-- per-worker buffer (rebuildable: losing it loses counts of a few seconds)
------------------------------------------------------------------------

local buf = nil
-- month this worker last saw closed in the state
local knownClosed = nil

-- the save and load the caches above were filled in (a Lua state can
-- outlive a load: building ids and demands of another save must not be used)
local cacheKey = nil

local function add2(t, a, b, n)
	t[a] = t[a] or {}
	t[a][b] = (t[a][b] or 0) + n
end

-- The items rewarded in the 12 months ending with month, as the state
-- holds them, as { past = [town][cargo], open = [town][cargo] } (read
-- through usedOf, never written): past the closed months, open the
-- state's open month's paid when it is one of the 12 (month itself, or
-- one before it an update has not closed yet: a worker can reach a new
-- month first). past is the sum the close kept for the open month (win)
-- when it is for this month, so a read does not walk hist; otherwise (a
-- worker ahead of the close, or still on a closed month) hist is summed.
local function windowOf(s, month)
	local win = s.win
	local past
	if type(win) == "table" and tonumber(win.m) == month and type(win.t) == "table" then
		past = win.t
	else
		past = model.windowCounts(s.hist, month)
	end
	local open = tonumber(s.month)
	local paid = type(s.cur) == "table" and s.cur.paid or nil
	if not (open and open <= month and open > month - model.WINDOW and type(paid) == "table") then paid = {} end
	return { past = past, open = paid }
end

-- the sums of the closed months for month, kept at a close (and after a
-- late buffer changed hist)
local function keepWin(s, month)
	s.win = { m = month, t = model.windowCounts(s.hist, month) }
end

local function newBuf(ctx, month)
	local s = ctx.state:get()
	local broken = ctx.state:broken()
	-- a save without this feature's month yet: the count starts here
	-- rather than wait for the next month change
	if s.month == nil and month >= 0 and not broken then
		s.month, s.cur = month, newCur()
		ctx.state:set(s)
	end
	local stamp = loadStamp()
	local key = tostring(s.token) .. "/" .. tostring(stamp)
	if key ~= cacheKey then
		cacheKey = key
		townCache = arrivals.newCache()
		demandCache = { month = nil, t = {} }
		expPerItem = nil
	end
	local first = tonumber(s.first) or 0
	if s.firstStamp ~= stamp then first = 0 end
	return { token = s.token, stamp = stamp, month = month, base = windowOf(s, month),
		used = {}, paid = {}, xp = {}, demand = {}, full = {}, nearReadAt = 0, stats = newStats(), n = 0, pending = false, since = os.time(), readAt = os.time(),
		firstDone = first >= FIRST_MAX or broken }
end

-- add2 into a saved table: a value that is not a count (a broken save)
-- starts again from 0 rather than fail the write
local function addSaved(t, a, b, n)
	if type(t[a]) ~= "table" then t[a] = {} end
	t[a][b] = model.count(t[a][b]) + n
end

local function flush(ctx)
	if not buf or not buf.pending then return end
	local s = ctx.state:get()
	if s.token ~= buf.token or loadStamp() ~= buf.stamp then
		-- another save, or the same one loaded again: what was counted
		-- before the load is not this save's
		buf = nil
		return
	end
	local open = tonumber(s.month)
	-- a month no update has opened yet: kept until one has (and not tried
	-- again before FLUSH_SECS: every event would read the state for it)
	if open and buf.month > open then
		buf.since = os.time()
		return
	end
	s.cur = type(s.cur) == "table" and s.cur or newCur()
	local cur = s.cur
	cur.used = type(cur.used) == "table" and cur.used or {}
	cur.demand = type(cur.demand) == "table" and cur.demand or {}
	cur.xp = type(cur.xp) == "table" and cur.xp or {}
	cur.paid = type(cur.paid) == "table" and cur.paid or {}
	cur.st = type(cur.st) == "table" and cur.st or newStats()
	buf.stats.flushes = buf.stats.flushes + 1
	if open == nil or buf.month == open then
		for t, list in pairs(buf.used) do
			for c, n in pairs(list) do addSaved(cur.used, t, c, n) end
		end
		for t, list in pairs(buf.paid) do
			for c, n in pairs(list) do addSaved(cur.paid, t, c, n) end
		end
		for t, list in pairs(buf.demand) do
			cur.demand[t] = type(cur.demand[t]) == "table" and cur.demand[t] or {}
			for c, ds in pairs(list) do
				if cur.demand[t][c] == nil then cur.demand[t][c] = ds end
			end
		end
		addStats(cur.st, buf.stats)
	else
		-- a month already closed: the items are counted so the line shows
		-- how many came late, and those rewarded join that month in hist,
		-- where they still cap the next 11 months
		cur.st.lateItems = (tonumber(cur.st.lateItems) or 0) + buf.stats.fresh + buf.stats.industry
		cur.st.flushes = (tonumber(cur.st.flushes) or 0) + 1
		local into = nil
		for _, e in ipairs(type(s.hist) == "table" and s.hist or {}) do
			if type(e) == "table" and tonumber(e.m) == buf.month and type(e.paid) == "table" then
				into = e
				break
			end
		end
		-- a month closed with nothing rewarded written has no entry
		if not into and next(buf.paid) ~= nil and buf.month > open - model.WINDOW then
			s.hist = model.pushMonth(s.hist, buf.month, buf.paid, open)
		elseif into then
			for t, list in pairs(buf.paid) do
				for c, n in pairs(list) do
					if type(into.paid[t]) ~= "table" then into.paid[t] = {} end
					into.paid[t][c] = model.count(into.paid[t][c]) + n
				end
			end
		end
		if next(buf.paid) ~= nil and open then keepWin(s, open) end
	end
	-- experience earned is never dropped: a late buffer's goes with the
	-- open month
	for t, x in pairs(buf.xp) do cur.xp[t] = (tonumber(cur.xp[t]) or 0) + x end
	ctx.state:set(s)
	if open == nil or buf.month == open then buf.base = windowOf(s, buf.month) end
	buf.used, buf.paid, buf.xp, buf.demand, buf.stats = {}, {}, {}, {}, newStats()
	buf.n, buf.pending, buf.since, buf.readAt = 0, false, os.time(), os.time()
end

-- The other workers' counts into this worker's view of the month: its own
-- written first (flush), else the state's counts read. A worker that had
-- no event for a while would otherwise cap a whole unloading on counts
-- seconds old.
local function sync(ctx)
	if not buf then return end
	buf.readAt = os.time()
	local s = ctx.state:get()
	if s.token ~= buf.token or loadStamp() ~= buf.stamp then
		buf = nil
		return
	end
	-- also before an update has opened buf.month: the month still open in
	-- the state is one of buf.month's 12
	buf.base = windowOf(s, buf.month)
end

local function ensureBuf(ctx, month)
	if buf and buf.month == month then return end
	if buf then flush(ctx) end
	buf = newBuf(ctx, month)
end

-- the items rewarded of a pair in the 12 months, as this worker sees
-- them: the state's at its last read and its own not yet written
local function usedOf(t, c)
	local past, open = buf.base.past, buf.base.open
	local p = type(past[t]) == "table" and model.count(past[t][c]) or 0
	local o = type(open[t]) == "table" and model.count(open[t][c]) or 0
	local u = buf.paid[t] and buf.paid[t][c] or 0
	return p + o + u
end

------------------------------------------------------------------------
-- the event
------------------------------------------------------------------------

local function num(v, fmt)
	v = tonumber(v)
	if not v then return "-" end
	return string.format(fmt or "%.4g", v)
end

-- one line per item for the first perishable items of a load, counted in
-- the state (the next event may land on another worker): the raw numbers
-- tell whether pickupTime and the game clock are both ms (startTime is
-- logged beside it, to see how long items wait before a vehicle; "age"
-- is since the pickup)
local function logFirst(ctx, x)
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
	ctx.log.info(string.format("item sample %d/%d: %s (type %s, deadline %s s, adjusted %s s), now %s, startTime %s, pickupTime %s, extension %s, age %s ms, left %s%s, to %s, demand %s supply %s rewarded 12m %s, fare x%s, xp x%s",
		s.first, FIRST_MAX, x.info.name, tostring(x.ct), num(x.info.rawSeconds), num(x.info.adjSeconds), num(x.now, "%d"),
		tostring(x.start), tostring(x.pickup), tostring(x.ext), x.now and tonumber(x.pickup) and num(x.now - tonumber(x.pickup), "%d") or "-",
		x.share and string.format("%.0f%%", 100 * x.share) or "-", x.late and " (late)" or "",
		x.town and ("town " .. tostring(x.town)) or "not a town", num(x.demand), num(x.supply), num(x.used), num(x.fm, "%.3f"), num(x.xm, "%.3f")))
end

local function handle(ctx, param)
	local o = ctx.options
	local fareMax, xpMax = tonumber(o.fare_max) or model.DEFAULT_MAX, tonumber(o.xp_max) or model.DEFAULT_MAX
	-- nothing to give: vanilla, without a read
	if fareMax <= 1 and xpMax <= 1 then return nil end
	local fullAt = tonumber(o.full_at) or model.DEFAULT_FULL_AT
	local capF = tonumber(o.cap) or 1
	local now = engine.gameTime()
	local month = monthOf(now) or -1
	ensureBuf(ctx, month)
	-- a worker idle for a while would cap a whole unloading on old counts
	-- (an event of coal only leaves stats pending: those wait for the month
	-- change, not a write of the whole state every few seconds)
	if buf.pending and buf.n > 0 and os.time() - buf.since >= FLUSH_SECS then
		flush(ctx)
	elseif os.time() - (buf.readAt or 0) >= SYNC_SECS then
		sync(ctx)
	end
	-- another save's buffer was dropped
	if not buf then ensureBuf(ctx, month) end
	local items = engine.vec(param)
	local n = engine.maxn(items)
	local st = buf.stats
	local out, any = {}, false
	local nearAny = false
	for i = 1, n do
		local item = items[i]
		if item ~= nil then
			st.items = st.items + 1
			local sl = tonumber(field(item, "stockListEntity"))
			local town = nil
			if not sl or sl < 0 then
				st.noStock = st.noStock + 1
			else
				local t = arrivals.townOf(townCache, st, sl, false)
				if type(t) == "number" and t >= 0 then town = t end
				if town then st.toTown = st.toTown + 1 else st.toOther = st.toOther + 1 end
			end
			if town then
				st.reads = st.reads + 1
				local sc = engine.getComp(field(item, "simEntity"), CT().SIM_CARGO)
				local ct = sc and tonumber(field(sc, "cargoType")) or nil
				local info = ct and cargoInfo(ct) or nil
				if not sc then
					st.gone = st.gone + 1
				elseif not info then
					st.badCargo = st.badCargo + 1
				elseif info.fresh then
					local pickup, ext = field(sc, "pickupTime"), field(sc, "deliveryExtensionDuration")
					local share, late = model.remaining(now, pickup, ext, info.deadlineMs)
					if share == nil then
						st.badTime = st.badTime + 1
					else
						if late then st.late = st.late + 1 end
						local b = "h" .. model.bin(share, late)
						st[b] = st[b] + 1
					end
					local fm = model.multiplier(share, fareMax, fullAt)
					local xm = model.multiplier(share, xpMax, fullAt)
					local d, s
					local used
					if town then
						st.fresh = st.fresh + 1
						local tk, ck = tostring(town), tostring(ct)
						d, s = demandOf(st, month, town, ct)
						used = usedOf(tk, ck)
						if d == nil then
							st.demandUnknown = st.demandUnknown + 1
						else
							buf.demand[tk] = buf.demand[tk] or {}
							if buf.demand[tk][ck] == nil then buf.demand[tk][ck] = { d, s } end
							if d <= 0 then st.noDemand = st.noDemand + 1 end
							local limit = d * capF
							local pk = tk .. ":" .. ck
							local near = capF > 0 and d > 0 and not buf.full[pk] and used >= limit - math.max(NEAR_CAP, FLUSH_ITEMS, limit / (2 * model.WINDOW)) and used < limit
							if near and os.time() - buf.nearReadAt >= SYNC_SECS then
								-- the read sees every worker that flushed, and a pair
								-- found full is not read again this month; at most
								-- once per SYNC_SECS a worker (NEAR_CAP)
								nearAny, buf.nearReadAt = true, os.time()
								st.capReads = st.capReads + 1
								sync(ctx)
								if not buf then return any and out or nil end
								used = usedOf(tk, ck)
							end
						end
						if model.inDemand(used, d, capF) then
							st.inDemand = st.inDemand + 1
						else
							if d ~= nil and capF > 0 then buf.full[tk .. ":" .. ck] = true end
							st.over = st.over + 1
							fm, xm = 1, 1
						end
						-- every perishable item, for the month line's pairs
						add2(buf.used, tk, ck, 1)
						local xp = 0
						if xm > 1 and info.tier then
							xp = model.baseXp(expPer(), info.tier) * (xm - 1)
							buf.xp[tk] = (buf.xp[tk] or 0) + xp
							st.xpRaw = st.xpRaw + xp
						end
						if fm > 1 or xp > 0 then
							st.rewarded = st.rewarded + 1
							-- what the cap counts (usedOf): rewarded items only. One
							-- over the cap is not, so the count stays at the cap and a
							-- flooded pair earns again when its old months leave the
							-- ring; a late one (x1) is not, so late deliveries never
							-- use up the cap of a line made faster (D-20261129-16)
							add2(buf.paid, tk, ck, 1)
						end
					end
					if fm > 1 then
						out[i], any = fm, true
						st.fareSum, st.fareN = st.fareSum + fm, st.fareN + 1
						local base = tonumber(field(item, "basePrice"))
						if base and base > 0 then st.fareMoney = st.fareMoney + base * (fm - 1) end
					end
					buf.n = buf.n + 1
					if not buf.firstDone then
						logFirst(ctx, { info = info, ct = ct, now = now, start = field(sc, "startTime"), pickup = pickup, ext = ext,
							share = share, late = late, town = town, demand = d, supply = s, used = used, fm = fm, xm = xm })
					end
				end
			end
		end
	end
	buf.pending = true
	if nearAny or buf.n >= FLUSH_ITEMS or (buf.n > 0 and os.time() - buf.since >= FLUSH_SECS) then flush(ctx) end
	return any and out or nil
end

------------------------------------------------------------------------
-- month close
------------------------------------------------------------------------

local function summaryOf(st, sent, towns, factorUnknown)
	local v = {}
	local function put(k, x)
		x = tonumber(x)
		if x ~= nil and x == x and x ~= math.huge and x ~= -math.huge then v[k] = x end
	end
	for _, k in ipairs({ "items", "toTown", "toOther", "fresh", "inDemand", "over", "noDemand", "demandUnknown", "rewarded",
		"late", "badTime", "industry", "industryRewarded", "gone", "badCargo", "flushes", "lateItems", "capReads", "overPaid" }) do
		put(k, tonumber(st[k]) or 0)
	end
	put("fareMoney", tonumber(st.fareMoney) or 0)
	local fareN = tonumber(st.fareN) or 0
	if fareN > 0 then put("fareMulAvg", (tonumber(st.fareSum) or 0) / fareN) end
	put("xpRaw", tonumber(st.xpRaw) or 0)
	put("xpSent", sent)
	put("xpTowns", towns)
	put("xpFactorUnknown", factorUnknown and 1 or 0)
	for i = 1, #model.BINS do put("h" .. i, tonumber(st["h" .. i]) or 0) end
	local items = tonumber(st.items) or 0
	if items > 0 then put("readsPerItem", (tonumber(st.reads) or 0) / items) end
	return v
end

-- Closes month m into s and returns the experience to send; nothing is
-- sent here (the caller saves the close first, so a failure after the
-- sends cannot pay the same month again).
local function closeMonth(ctx, s, m, now)
	local cur = type(s.cur) == "table" and s.cur or newCur()
	local st = type(cur.st) == "table" and cur.st or newStats()
	s.carry = type(s.carry) == "table" and s.carry or {}
	local keys = {}
	for k in pairs(type(cur.xp) == "table" and cur.xp or {}) do keys[k] = true end
	for k in pairs(s.carry) do keys[k] = true end
	local list = {}
	for k in pairs(keys) do list[#list + 1] = k end
	table.sort(list)
	local sends, total, factorUnknown = {}, 0, false
	for _, key in ipairs(list) do
		local town = tonumber(key)
		if not town or not engine.exists(town) or not arrivals.developing(town) then
			-- base gives a stopped town no experience: nothing carried
			s.carry[key] = nil
		else
			local f, known = arrivals.xpFactor(town)
			if not known then factorUnknown = true end
			local raw = tonumber(cur.xp and cur.xp[key]) or 0
			local amount
			amount, s.carry[key] = arrivals.split(raw * f, s.carry[key])
			if s.carry[key] == 0 then s.carry[key] = nil end
			if amount > 0 then
				sends[#sends + 1] = { town, amount }
				total = total + amount
			end
		end
	end
	-- items rewarded past the cap all the same: workers that judged on
	-- counts not yet written by the others (the cap as set now)
	local capF = tonumber(ctx.options.cap) or 1
	local overPaid = 0
	local paid = type(cur.paid) == "table" and cur.paid or {}
	-- the cap counts the 12 months: what the 11 before m already held
	local before = model.windowCounts(s.hist, m)
	-- the pairs with most items: delivered against base's demand
	local pairsList = {}
	for t, l in pairs(type(cur.used) == "table" and cur.used or {}) do
		for c, u in pairs(l) do
			local ds = cur.demand and cur.demand[t] and cur.demand[t][c]
			local d = type(ds) == "table" and tonumber(ds[1]) or nil
			local p = type(paid[t]) == "table" and model.count(paid[t][c]) or 0
			local had = before[t] and before[t][c] or 0
			if d and capF > 0 then overPaid = overPaid + math.max(0, p - math.max(0, math.ceil(d * capF) - had)) end
			pairsList[#pairsList + 1] = { u, t, c, ds, had + p }
		end
	end
	st.overPaid = overPaid
	s.month_summary = { month = m, v = summaryOf(st, total, #sends, factorUnknown) }
	table.sort(pairsList, function(a, b) return a[1] > b[1] end)
	local top = {}
	-- names only for the pairs shown
	for i = 1, math.min(LOG_PAIRS, #pairsList) do
		local u, t, c, ds, r12 = pairsList[i][1], pairsList[i][2], pairsList[i][3], pairsList[i][4], pairsList[i][5]
		local info = cargoCache[tonumber(c)]
		-- items of the month against the demand, then the rewarded of the
		-- 12 months ending with it: what the cap compares
		top[i] = string.format("%s/%s %d of %s (supply %s) rewarded 12m %d", engine.nameOf(tonumber(t) or t), (info and info.name) or c, u,
			type(ds) == "table" and num(ds[1]) or "?", type(ds) == "table" and num(ds[2]) or "?", r12)
	end
	local fareN = tonumber(st.fareN) or 0
	local detail = string.format("month %s: items %d (to towns %d, elsewhere %d) | perishable to towns %d: in demand %d, over %d (no demand %d), rewarded past the cap %d (cap reads %d), demand unread %d, rewarded %d | elsewhere %d, surcharged %d | left late/0-25/25-50/50-75/75-100%%: %d/%d/%d/%d/%d, no share %d | fare x%s avg, +%s money | xp raw %s, sent %d to %d towns%s | reads/item %s, flushes %d, late items %d | town/cargo items of demand: %s",
		tostring(m), st.items or 0, st.toTown or 0, st.toOther or 0, st.fresh or 0, st.inDemand or 0, st.over or 0, st.noDemand or 0,
		overPaid, st.capReads or 0, st.demandUnknown or 0, st.rewarded or 0, st.industry or 0, st.industryRewarded or 0,
		st.h1 or 0, st.h2 or 0, st.h3 or 0, st.h4 or 0, st.h5 or 0, st.badTime or 0,
		fareN > 0 and string.format("%.3f", (st.fareSum or 0) / fareN) or "-", num(st.fareMoney, "%.0f"),
		num(st.xpRaw, "%.1f"), total, #sends, factorUnknown and " (xp factor unread: x1)" or "",
		(st.items or 0) > 0 and string.format("%.2f", (st.reads or 0) / st.items) or "-", st.flushes or 0, st.lateItems or 0,
		#top > 0 and table.concat(top, ", ") or "none")
	-- once a month, and only when perishables were delivered
	ctx.log.over("perishable items", (st.fresh or 0) + (st.industry or 0), 0, detail:sub(1, LOG_CHUNK))
	s.hist = model.pushMonth(s.hist, m, paid, now)
	keepWin(s, now)
	s.cur = newCur()
	return sends
end

F.gameScript = {
	-- the card's read is a GUI event: it reaches guiHandleEvent only when
	-- the game script subscribes the name (CONTRIBUTING)
	events = { EVENT, card.EV_READ },
	stateVersion = 1,
	init = function(_ctx) return init() end,
	update = function(ctx, _dt)
		local month = monthOf(engine.gameTime())
		if not month then return end
		-- this worker's counts of a month that is over
		if buf and buf.pending and buf.month < month then flush(ctx) end
		if knownClosed == month then return end
		local s = ctx.state:get()
		-- experience is sent and recorded: never from a state that cannot
		-- be saved (it would send again on every update)
		if ctx.state:broken() then
			knownClosed = month
			return
		end
		local m = tonumber(s.month)
		if m == nil or m > month then
			-- first month (a partial one) or an older save: start counting;
			-- a clock gone back would find its own months in hist and
			-- count them twice, so the 12 months start over too
			s.month, s.cur = month, newCur()
			if m ~= nil then s.hist, s.win = {}, nil end
			ctx.state:set(s)
		elseif m < month then
			local sends = closeMonth(ctx, s, m, month)
			s.month = month
			ctx.state:set(s)
			for _, x in ipairs(sends) do arrivals.send(x[1], x[2]) end
		end
		knownClosed = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name ~= EVENT or id ~= FREIGHT then return nil end
		return handle(ctx, param)
	end,
	-- the fares and experience already given stay; the counts start over
	-- when the feature is switched on again
	onDisable = function(ctx)
		ctx.state:set(init())
		buf, knownClosed = nil, nil
	end,
}

------------------------------------------------------------------------
-- GUI: the vehicle window's freshness card
------------------------------------------------------------------------

-- the perishable cargo type ids, read once per Lua state (cargoTypeRep
-- getAll; the deadline of each from cargoInfo); false: unreadable
local freshIds = nil
local function freshTypes()
	if freshIds ~= nil then return freshIds or {} end
	local ok, all = pcall(function() return api.res.cargoTypeRep.getAll() end)
	if not ok or type(all) ~= "table" then
		freshIds = false
		return {}
	end
	local ids = {}
	for id in pairs(all) do
		local info = cargoInfo(id)
		if info and info.fresh then ids[#ids + 1] = tonumber(id) end
	end
	table.sort(ids)
	freshIds = ids
	return ids
end

-- the item list of one cargo type in base's map of a vehicle (map[type]
-- in the API's terms; a list read from the engine is 1-based, as base's
-- windows read passengers at [1] for type 0): the entry whose first
-- item's SIM_CARGO is of that type
local function itemsOf(byCargo, ct)
	for _, k in ipairs({ ct + 1, ct }) do
		local list = engine.vec(field(byCargo, k))
		local first = list[1]
		local sc = first ~= nil and engine.getComp(first, CT().SIM_CARGO) or nil
		if sc and tonumber(field(sc, "cargoType")) == ct then return list end
	end
	return {}
end

-- The cargo types some town on the map demands now (the TOWN component's
-- cargoNeeds: { cargo type, factor } pairs per district, as base's
-- town_growth.script.tl reads them), as a set; nil when no town can be
-- read (then nothing is left out). Kept DEMAND_SECONDS: needs change with
-- a town's level, rarely. A perishable no town demands earns no surcharge
-- (the fare event caps by the town's demand, 0 for it: vanilla's grain),
-- so the card leaves it out rather than show a surcharge never paid.
local DEMAND_SECONDS = 30
local demanded, demandedAt = nil, nil
local function demandedTypes()
	local t = clock.now() or os.time()
	if demandedAt ~= nil and t >= demandedAt and t - demandedAt < DEMAND_SECONDS then return demanded end
	demandedAt = t
	local okL, towns = pcall(engine.entitiesWith, CT().TOWN)
	local set, read = {}, false
	for _, town in ipairs(okL and towns or {}) do
		local tc = engine.getComp(town, CT().TOWN)
		local raw = tc and field(tc, "cargoNeeds") or nil
		if raw ~= nil then
			read = true
			for _, d in ipairs(engine.vec(raw)) do
				for _, pair in ipairs(engine.vec(d)) do
					local id = tonumber(field(pair, 1))
					if id then set[id] = true end
				end
			end
		end
	end
	demanded = read and set or nil
	return demanded
end

-- The card of one vehicle (card.build), nil when it carries no perishable
-- item some town demands. Main thread only (fireGuiScriptEvent). Cheap
-- when there is nothing: a count per perishable type; base's map of every
-- vehicle's items (its cost not yet measured in game) is read only when
-- one is aboard.
local map, mapAt = nil, nil
local function vehicleCard(ctx, entity)
	local v = tonumber(entity)
	if not v or not engine.exists(v) then return nil end
	local aboard = {}
	local wanted = demandedTypes()
	for _, ct in ipairs(freshTypes()) do
		if wanted == nil or wanted[ct] then
			local ok, n = pcall(function() return api.engine.system.simEntityAtVehicleSystem.getVehicleSimEntitiesCountForCargoType(v, ct) end)
			if ok and (tonumber(n) or 0) > 0 then aboard[#aboard + 1] = ct end
		end
	end
	if #aboard == 0 then return nil end
	-- one read of base's map per game moment: several open windows in the
	-- same tick share it
	local now = engine.gameTime()
	if mapAt == nil or mapAt ~= now then
		local okA, all = pcall(function() return api.engine.system.simEntityAtVehicleSystem.getVehicle2Cargo2SimEntitesMap() end)
		map, mapAt = okA and all or nil, now
	end
	local okM, byCargo = pcall(function() return map[v] end)
	if not okM or byCargo == nil then return nil end
	local cargos = {}
	for _, ct in ipairs(aboard) do
		local info = cargoInfo(ct)
		local items = {}
		for _, e in ipairs(itemsOf(byCargo, ct)) do
			local sc = engine.getComp(e, CT().SIM_CARGO)
			if sc then items[#items + 1] = { pickup = tonumber(field(sc, "pickupTime")), ext = tonumber(field(sc, "deliveryExtensionDuration")) } end
		end
		local okI, icon = pcall(function() return api.res.cargoTypeRep.get(ct).icon end)
		cargos[#cargos + 1] = { name = info and info.name or tostring(ct), icon = okI and icon or nil,
			deadlineMs = info and info.deadlineMs, items = items }
	end
	local o = ctx.options
	local lang = text.language()
	return card.build({
		tr = function(k) return text.get(F.id, k, card.STRINGS[k], lang) end,
		lang = lang, now = now, cargos = cargos,
		fareMax = tonumber(o.fare_max) or model.DEFAULT_MAX, fullAt = tonumber(o.full_at) or model.DEFAULT_FULL_AT,
	})
end

local TICK_SECONDS, TICK_FRAMES = 2, 120
-- by the clock; by frames without one
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES)

F.gui = {
	-- the card reads again every 2 s (the clock line counts down)
	update = function(_ctx)
		if not tick() then return end
		if api and api.gui and api.gui.fireReactEvent then pcall(api.gui.fireReactEvent, card.EV_TICK, {}) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= card.EV_READ then return nil end
		-- { fresh = card } (nil: nothing aboard), so the core's merge of
		-- answers keeps it apart from other features' fields
		return { fresh = vehicleCard(ctx, type(param) == "table" and param.entity or nil) or false }
	end,
}

return F
