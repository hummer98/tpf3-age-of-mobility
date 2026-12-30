-- cargo_freshness: perishable cargo (deadline <= 1286 s) delivered to a
-- town building earns a surcharge and extra town experience by the share
-- of its deadline left, only up to the demand per town and type over the
-- last 12 months (D-20261129-16).
local T = ...

local f = T.feature("cargo_freshness")
local model = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
local dispatch = require "hummer_age_of_mobility::/core/dispatch.lua"

local EVENT = "OnCalcTicketPrice"
local FREIGHT = "TransportVehicleSystem"
local MONTH = 1e6
local SEC = 1000

-- cargo types: [id] = { name, deadline s, category, tier }
local CARGO = {
	[1] = { "meat", 900, "meat", 1 },
	[2] = { "grain", 1286, "grain", 0 },
	[3] = { "fabric", 1500, "fabric", 1 },
	[4] = { "coal", 3000, "coal", 0 },
	-- a mod's cargo one second past the line
	[5] = { "mod_cheese", 1287, "cheese", 1 },
	-- a mod's perishable without a category tier (base gives no xp)
	[6] = { "mod_milk", 600, "milk", nil },
}

-- town 1 (buildings 101, 102), town 2 (building 201), industry 500;
-- base's demand of town 1 is w.limits[1][cargo] = { supply, limit }
local function world(opts)
	opts = opts or {}
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	w.gameTime = 10 * MONTH + 1
	local cats = {}
	for id, c in pairs(CARGO) do cats[c[3]] = { tier = c[4] } end
	api.res.cargoTypeRep = { get = function(id)
		local c = CARGO[id]
		if not c then error("no cargo " .. tostring(id)) end
		return { name = c[1], timeToDeliverInSeconds = c[2], category = c[3] }
	end }
	api.res.getBaseConfig = function() return { economyId = "temperate" } end
	api.res.economyRep = { find = function() return 7 end, get = function() return { cargoCategories = cats } end }
	w.adjusted = {}
	api.engine.util.stock = { getAdjustedDeliveryTime = function(id)
		if w.adjusted[id] then return w.adjusted[id] end
		return CARGO[id] and CARGO[id][2]
	end }
	w.limits = { [1] = { [1] = { 0, 1000 }, [2] = { 0, 1000 }, [6] = { 0, 1000 } }, [2] = { [1] = { 0, 1000 } } }
	w.limitCalls = 0
	api.engine.system.townBuildingSystem.getCargoSupplyAndLimit = function(town)
		w.limitCalls = w.limitCalls + 1
		if w.limitsFail then error("not here") end
		return w.limits[town] or {}
	end
	w.genericRep({ { "::/game_mechanics/towns/town_growth_config.res", { expPerCargoItemToTown = 10 } } })
	w.factor = { [1] = 1, [2] = 1 }
	w.modules["/game_mechanics/towns/town_util.tl"] = { getXpFactor = function(t) return w.factor[t] or 1 end }
	w.add(1, "TOWN", { developmentActive = true })
	w.add(2, "TOWN", { developmentActive = opts.stopped ~= true })
	w.add(101, "TOWN_BUILDING", { town = 1 })
	w.add(102, "TOWN_BUILDING", { town = 1 })
	w.add(201, "TOWN_BUILDING", { town = 2 })
	w.add(500, "CONSTRUCTION", {})
	w.nextSim = 10000
	return w
end

-- an item of cargo ct to stock, with the share left (of the deadline) at now,
-- counted from its pickup; it was made three deadlines before that, so
-- every test here would see it late if the clock ran from startTime
local function item(w, ct, stock, left, extra)
	w.nextSim = w.nextSim + 1
	local deadline = (w.adjusted[ct] or CARGO[ct][2]) * SEC
	local age = deadline * (1 - left)
	local sc = { cargoType = ct, startTime = w.gameTime - age - 3 * deadline, pickupTime = w.gameTime - age, deliveryExtensionDuration = 0 }
	for k, v in pairs(extra or {}) do sc[k] = v end
	w.add(w.nextSim, "SIM_CARGO", sc)
	return { vehicleEntity = 70, lineEntity = 900, simEntity = w.nextSim, stockListEntity = stock, basePrice = 100, distance = 1000 }
end

local function items(w, nItems, ct, stock, left)
	local list = {}
	for i = 1, nItems do list[i] = item(w, ct, stock, left) end
	return list
end

-- a new worker's Lua state: the feature file's module locals start empty
local function fresh()
	package.loaded[T.registry.modulePath("cargo_freshness")] = nil
	return T.feature("cargo_freshness")
end

local function worker(w) return T.gameScript({ fresh() }, w) end

local function event(s, w, list, id)
	return s.handleEvent(nil, w.state, "", id or FREIGHT, EVENT, list)
end

local function slice(w) return w.state.data.f.cargo_freshness end

local function sentXp(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.name == "_debugAddExperience" then out[c.p.entity] = (out[c.p.entity] or 0) + c.p.amount end
	end
	return out
end

-- the open month closed: in the next month the given workers update (each
-- writes its buffer first; the first one closes the month), or a new one
local function closeMonth(w, ...)
	w.gameTime = w.gameTime + MONTH
	local list = { ... }
	if #list == 0 then list = { worker(w) } end
	for _, s in ipairs(list) do s.update(nil, w.state, 1) end
end

------------------------------------------------------------------------
-- options and the model
------------------------------------------------------------------------

T.test("options: defaults are the provisional values", function()
	local o = T.options({ f }, {}).cargo_freshness
	T.eq(o.enabled, true)
	T.eq(o.fare_max, 1.3); T.eq(o.xp_max, 1.3); T.eq(o.full_at, 0.5)
	T.eq(o.cap, 1); T.eq(o.fare_scope, nil, "no scope setting: towns only")
end)

T.test("model: the 1286 s line (vanilla's perishables in, the next ones out)", function()
	T.truthy(model.isTarget(900), "meat"); T.truthy(model.isTarget(1125), "fish")
	T.truthy(model.isTarget(1286), "grain, on the line")
	T.eq(model.isTarget(1287), false); T.eq(model.isTarget(1500), false)
	T.eq(model.isTarget(nil), false); T.eq(model.isTarget(0), false); T.eq(model.isTarget("x"), false)
end)

T.test("model: share left and the multiplier (x1.3 from half, straight to x1 at none, late x1)", function()
	local share, late = model.remaining(2000, 1000, 0, 4000)
	T.near(share, 0.75, 1e-9); T.eq(late, false)
	T.near(model.multiplier(0.75, 1.3, 0.5), 1.3, 1e-9)
	T.near(model.multiplier(0.5, 1.3, 0.5), 1.3, 1e-9)
	T.near(model.multiplier(0.25, 1.3, 0.5), 1.15, 1e-9)
	T.near(model.multiplier(0.0, 1.3, 0.5), 1.0, 1e-9)
	share, late = model.remaining(6000, 1000, 0, 4000)
	T.eq(share, 0); T.eq(late, true)
	T.eq(model.multiplier(share, 1.3, 0.5), 1)
	-- the extension adds to the allowed time
	share = model.remaining(5000, 1000, 4000, 4000)
	T.near(share, 0.5, 1e-9)
	-- no share: a start in the future, missing numbers, a start of 0 (the
	-- value taken as a pickupTime never set)
	T.eq(model.remaining(1000, 2000, 0, 4000), nil)
	T.eq(model.remaining(nil, 1000, 0, 4000), nil)
	T.eq(model.remaining(2000, nil, 0, 4000), nil)
	T.eq(model.remaining(2000, 1000, 0, 0), nil)
	T.eq(model.remaining(2000, 0, 0, 4000), nil)
	T.eq(model.remaining(2000, -5, 0, 4000), nil)
	-- the start is the moment itself: all of it left
	T.eq(model.remaining(2000, 2000, 0, 4000), 1)
	-- the setting "none"
	T.eq(model.multiplier(1, 1.0, 0.5), 1)
	T.eq(model.multiplier(nil, 1.3, 0.5), 1)
end)

T.test("model: demand cap and base's experience", function()
	T.eq(model.inDemand(2, 3, 1), true); T.eq(model.inDemand(3, 3, 1), false)
	T.eq(model.inDemand(5, 3, 2), true); T.eq(model.inDemand(6, 3, 2), false)
	T.eq(model.inDemand(1e9, 3, 0), true, "no cap")
	T.eq(model.inDemand(1e9, nil, 1), true, "demand unread: no cap")
	T.eq(model.inDemand(0, 0, 1), false, "no demand: nothing")
	T.eq(model.baseXp(10, 0), 10); T.eq(model.baseXp(10, 2), 40); T.eq(model.baseXp(10, nil), 0)
	T.eq(model.bin(0, true), 1); T.eq(model.bin(0.1, false), 2); T.eq(model.bin(0.6, false), 4); T.eq(model.bin(1, false), 5)
end)

------------------------------------------------------------------------
-- the fare event
------------------------------------------------------------------------

T.test("event: perishables to a town get the surcharge, others nothing", function()
	local w = world()
	local s = worker(w)
	local list = { item(w, 1, 101, 0.75), item(w, 4, 101, 0.9), item(w, 3, 101, 0.9), item(w, 2, 101, 0.5), item(w, 5, 101, 0.9), item(w, 1, 101, 0.25) }
	local r = event(s, w, list)
	T.near(r[1], 1.3, 1e-9, "meat, 75% left")
	T.eq(r[2], nil, "coal"); T.eq(r[3], nil, "fabric 1500 s")
	T.near(r[4], 1.3, 1e-9, "grain on the 1286 line")
	T.eq(r[5], nil, "a mod's 1287 s cargo")
	T.near(r[6], 1.15, 1e-9, "a quarter left")
end)

T.test("event: passengers and other events are not this feature's", function()
	local w = world()
	local s = worker(w)
	T.eq(event(s, w, { item(w, 1, 101, 1) }, "SimEntityAtVehicleSystem"), nil)
	T.eq(s.handleEvent(nil, w.state, "", FREIGHT, "OnSomethingElse", { item(w, 1, 101, 1) }), nil)
end)

T.test("event: a late item gets x1 (no penalty) and is counted late", function()
	local w = world()
	local s = worker(w)
	local r = event(s, w, { item(w, 1, 101, -0.5), item(w, 1, 101, 0) })
	T.eq(r, nil)
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.late, 1); T.eq(v.h1, 1); T.eq(v.rewarded, 0); T.eq(v.fresh, 2)
	T.eq(sentXp(w)[1], nil)
end)

T.test("event: the adjusted delivery time is the deadline, the file's value picks the types", function()
	local w = world()
	-- base's adjusted time for meat is twice the file's: 75% of the file's
	-- time gone leaves 62.5% of the adjusted one
	w.adjusted[1] = 1800
	local s = worker(w)
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 1, pickupTime = w.gameTime - 0.75 * 900 * SEC, deliveryExtensionDuration = 0 })
	local r = event(s, w, { { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 } })
	T.near(r[1], 1.3, 1e-9)
end)

T.test("event: items with no share (pickup in the future, no time) get x1 and do not use the cap", function()
	local w = world()
	w.limits[1][1] = { 0, 1 }
	local s = worker(w)
	local r = event(s, w, { item(w, 1, 101, 1, { pickupTime = w.gameTime + 5 }), item(w, 1, 101, 1) })
	-- only rewarded items count against the cap (D-20261129-16)
	T.eq(r[1], nil, "no share: x1")
	T.near(r[2], 1.3, 1e-9, "the cap still open for the fresh one")
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.badTime, 1); T.eq(v.over, 0); T.eq(v.inDemand, 2); T.eq(v.rewarded, 1)
end)

------------------------------------------------------------------------
-- the demand cap
------------------------------------------------------------------------

T.test("demand: only the first <demand> items of a town and type in 12 months", function()
	local w = world()
	w.limits[1][1] = { 2, 3 }
	local s = worker(w)
	local r = event(s, w, items(w, 5, 1, 101, 1))
	T.near(r[1], 1.3, 1e-9); T.near(r[3], 1.3, 1e-9)
	T.eq(r[4], nil); T.eq(r[5], nil)
	-- another building of the same town shares the demand; another town has its own
	T.eq(event(s, w, { item(w, 1, 102, 1) }), nil)
	T.near(event(s, w, { item(w, 1, 201, 1) })[1], 1.3, 1e-9)
	-- another type of the same town has its own
	T.near(event(s, w, { item(w, 2, 101, 1) })[1], 1.3, 1e-9)
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.inDemand, 5); T.eq(v.over, 3)
	T.truthy(w.logsWith("e1/meat 6 of 3 (supply 2)") == 1, "the pair in the month line")
	-- a new month: the 3 of the month before still count (D-20261129-16)
	T.eq(event(worker(w), w, items(w, 1, 1, 101, 1)), nil)
end)

------------------------------------------------------------------------
-- the 12-month cap (D-20261129-16): base's demand is a year's items
------------------------------------------------------------------------

T.test("model: the ring counts the 11 closed months before the one judged", function()
	local hist = {}
	-- months 1..12 closed with 1 item each
	for m = 1, 12 do hist = model.pushMonth(hist, m, { ["1"] = { ["1"] = 1 } }, m + 1) end
	T.eq(#hist, 11, "month 1 left when month 13 opened")
	T.eq(hist[1].m, 2)
	T.eq(model.windowCounts(hist, 13)["1"]["1"], 11, "months 2..12")
	-- month 12 is closed in this hist: a worker still on it counts it (in a
	-- game hist never holds the open month)
	T.eq(model.windowCounts(hist, 12)["1"]["1"], 11, "months 2..12, the closed month judged included")
	T.eq(model.windowCounts(hist, 11)["1"]["1"], 10, "months 2..11")
	T.eq(model.windowCounts(hist, 14)["1"]["1"], 10, "month 2 left too")
	T.eq(next(model.windowCounts(hist, 30)), nil, "all of them gone")
	-- a month at or after now (a clock that went back) is not kept
	T.eq(#model.pushMonth({}, 20, { ["1"] = { ["1"] = 1 } }, 20), 0)
	-- a month with nothing inside the cap adds no entry
	T.eq(#model.pushMonth({}, 5, {}, 6), 0)
end)

T.test("model: broken hist values count nothing and do not fail", function()
	for _, h in ipairs({ nil, {}, "x", 5, { "x", 7, {} }, { { m = "a", paid = {} } }, { { m = 5, paid = "x" } },
		{ { m = 5, paid = { ["1"] = "x" } } }, { { m = 5, paid = { ["1"] = { ["1"] = "x" } } } },
		{ { m = 5, paid = { ["1"] = { ["1"] = -3, ["2"] = 0 / 0, ["3"] = math.huge } } } } }) do
		T.eq(next(model.windowCounts(h, 6)), nil)
		T.eq(#model.pushMonth(h, 5, h, 6), 0)
	end
	T.eq(next(model.windowCounts({ { m = 5, paid = { ["1"] = { ["1"] = 2 } } } }, nil)), nil, "no month")
	-- a number in a string is a number (how a value may come back)
	T.eq(model.windowCounts({ { m = 5, paid = { ["1"] = { ["1"] = "2" } } } }, 6)["1"]["1"], 2)
end)

-- os.time moved on by secs while fn runs (the flush and sync clocks)
local function later(secs, fn)
	local real = os.time
	local t0 = real()
	os.time = function() return t0 + secs end
	local ok, err = pcall(fn)
	os.time = real
	if not ok then error(err, 0) end
end

-- n items of meat to town 1 in the open month, the count rewarded
local function deliver(w, s, n)
	local r = event(s, w, items(w, n, 1, 101, 1))
	local paid = 0
	for i = 1, n do if r and r[i] then paid = paid + 1 end end
	return paid
end

T.test("12 months: the sum runs across months, and the first month leaves in the 13th", function()
	local w = world()
	w.limits[1][1] = { 0, 12 }
	local s = worker(w)
	-- 2 a month for 6 months: 12, the cap
	for _ = 1, 6 do
		T.eq(deliver(w, s, 2), 2)
		closeMonth(w, s)
	end
	for _ = 7, 12 do
		T.eq(deliver(w, s, 1), 0, "months 7..12: the first six fill the cap")
		closeMonth(w, s)
	end
	-- month 13: month 1's 2 left the ring
	T.eq(deliver(w, s, 3), 2)
	closeMonth(w, s)
	T.eq(deliver(w, s, 3), 2, "month 14: month 2's")
	T.eq(#slice(w).hist <= 11, true)
end)

T.test("12 months: right after the start, what has gathered (not scaled up)", function()
	local w = world()
	w.limits[1][1] = { 0, 12 }
	local s = worker(w)
	T.eq(deliver(w, s, 5), 5, "month 1: 5 of 12")
	closeMonth(w, s)
	T.eq(deliver(w, s, 10), 7, "month 2: 7 more to 12")
end)

T.test("12 months: a delivery that crosses the cap earns up to it", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	T.eq(deliver(w, s, 8), 8)
	closeMonth(w, s)
	local r = event(s, w, items(w, 5, 1, 101, 1))
	T.truthy(r[1] ~= nil and r[2] ~= nil and r[3] == nil and r[5] == nil, "2 of 5 in one delivery")
end)

T.test("12 months: no demand and no cap", function()
	local w = world()
	w.limits[1][1] = { 0, 0 }
	local s = worker(w)
	T.eq(deliver(w, s, 3), 0, "demand 0: nothing")
	closeMonth(w, s)
	w.limits[1][1] = nil
	T.eq(deliver(w, worker(w), 3), 0, "no entry for the type: nothing")
	local w2 = world()
	w2.limits[1][1] = { 0, 2 }
	w2.modParams = { cargo_freshness__cap = 3 }
	local s2 = worker(w2)
	for _ = 1, 3 do
		T.eq(deliver(w2, s2, 5), 5, "no cap")
		closeMonth(w2, s2)
	end
	local w3 = world()
	w3.limitsFail = true
	local s3 = worker(w3)
	for _ = 1, 2 do
		T.eq(deliver(w3, s3, 5), 5, "demand unread: no cap")
		closeMonth(w3, s3)
	end
end)

T.test("12 months: setting x2 counts twice the demand over the months", function()
	local w = world()
	w.limits[1][1] = { 0, 3 }
	w.modParams = { cargo_freshness__cap = 2 }
	local s = worker(w)
	T.eq(deliver(w, s, 4), 4)
	closeMonth(w, s)
	T.eq(deliver(w, s, 4), 2)
end)

T.test("12 months: the counts are saved, a new worker of a reloaded state sees the same sum", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	for _ = 1, 3 do
		deliver(w, s, 3)
		closeMonth(w, s)
	end
	T.eq(model.windowCounts(slice(w).hist, 13)["1"]["1"], 9)
	-- the engine state written and read back (a save and its load)
	local w2 = world()
	w2.gameTime = w.gameTime
	w2.limits[1][1] = { 0, 10 }
	w2.state.data = T.State.deepcopy(w.state.data)
	T.eq(deliver(w2, worker(w2), 3), 1, "9 of 10 kept")
end)

T.test("12 months: an old or broken hist in the state does not fail and counts nothing", function()
	for _, h in ipairs({ false, "x", 5, { "x" }, { { m = "a" } }, { { m = 12, paid = "x" } }, { { m = 12, paid = { ["1"] = { ["1"] = "x" } } } } }) do
		local w = world()
		w.limits[1][1] = { 0, 3 }
		local s = worker(w)
		event(s, w, {})
		if h == false then slice(w).hist = nil else slice(w).hist = h end
		T.eq(deliver(w, worker(w), 3), 3)
		closeMonth(w, s)
		T.eq(type(slice(w).hist), "table")
		T.eq(deliver(w, worker(w), 3), 0, "the month before counts")
	end
end)

T.test("12 months: late items do not use the cap; fresh ones the same month still earn", function()
	local w = world()
	w.limits[1][1] = { 0, 5 }
	local s = worker(w)
	T.eq(event(s, w, items(w, 5, 1, 101, -0.5)), nil, "late: x1")
	T.eq(deliver(w, s, 4), 4, "the cap untouched by the late ones")
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.late, 5); T.eq(v.rewarded, 4)
	T.eq(model.windowCounts(slice(w).hist, 12)["1"]["1"], 4)
	-- 4 of 5 used: one more the next month
	T.eq(deliver(w, s, 3), 1)
end)

T.test("12 months: x2 fills twice the demand, then earns again when the month leaves", function()
	local w = world()
	w.limits[1][1] = { 0, 3 }
	w.modParams = { cargo_freshness__cap = 2 }
	local s = worker(w)
	T.eq(deliver(w, s, 8), 6)
	closeMonth(w, s)
	for m = 2, 12 do
		T.eq(deliver(w, s, 1), 0, "month " .. m)
		closeMonth(w, s)
	end
	T.eq(deliver(w, s, 8), 6, "month 13")
end)

T.test("12 months: a worker still on a month already closed counts that month", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	T.eq(deliver(w, s, 6), 6)
	closeMonth(w, s)
	-- an event stamped with the closed month (the state is on the next)
	w.gameTime = w.gameTime - MONTH
	T.eq(deliver(w, worker(w), 10), 4, "6 of the closed month count")
end)

T.test("12 months: inf, nan and odd counts in the open month and the kept sum count nothing", function()
	for _, bad in ipairs({ math.huge, 0 / 0, -5, "x", {} }) do
		local w = world()
		w.limits[1][1] = { 0, 3 }
		local s = worker(w)
		event(s, w, {})
		local sl = slice(w)
		sl.cur.paid = { ["1"] = { ["1"] = bad }, ["2"] = bad }
		sl.win = { m = sl.month, t = { ["1"] = { ["1"] = bad }, ["2"] = "x" } }
		T.eq(deliver(w, worker(w), 3), 3, tostring(bad))
	end
	-- a kept sum for another month is not used; one for this month is
	for _, x in ipairs({ { -1, 3, "win of another month" }, { 0, 1, "win of this month" } }) do
		local w = world()
		w.limits[1][1] = { 0, 3 }
		event(worker(w), w, {})
		local sl = slice(w)
		sl.win = { m = sl.month + x[1], t = { ["1"] = { ["1"] = 2 } } }
		T.eq(deliver(w, worker(w), 3), x[2], x[3])
	end
end)

T.test("12 months: a late buffer's items reach the kept sum the open month reads", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local a = worker(w)
	-- in the window from the first item: read and written, then 3 more in
	-- the same second, not written
	T.eq(deliver(w, a, 1), 1)
	T.eq(deliver(w, a, 3), 3)
	closeMonth(w)
	a.update(nil, w.state, 1)
	T.eq(slice(w).win.t["1"]["1"], 4)
	T.eq(deliver(w, worker(w), 10), 6)
end)

T.test("12 months: a clock gone back starts the 12 months over (no month counted twice)", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	T.eq(deliver(w, s, 6), 6)
	closeMonth(w, s)
	w.gameTime = w.gameTime - MONTH
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).hist, 0)
	T.eq(slice(w).win, nil)
	T.eq(deliver(w, worker(w), 10), 10)
end)

T.test("cost: a small cap (inside the near-cap window from the start) is read and written at most every SYNC_SECS", function()
	local w = world()
	w.limits[1][1] = { 0, 120 }
	local s = worker(w)
	event(s, w, {})
	local sets = w.state.sets
	-- 20 events a second apart, 1 item each, never full
	for k = 1, 20 do later(k, function() event(s, w, items(w, 1, 1, 101, 1)) end) end
	local writes = w.state.sets - sets
	later(30, function() closeMonth(w, s) end)
	local reads = slice(w).month_summary.v.capReads
	T.truthy(reads <= 10, "reads " .. tostring(reads))
	-- a write with each read, and the FLUSH_SECS writes between: not one per event
	T.truthy(writes <= 14, "writes " .. tostring(writes))
end)

T.test("cost: five small pairs in turn, a second apart: the near-cap read and write come every SYNC_SECS a worker, not a pair", function()
	local w = world()
	w.limits[1] = { [1] = { 0, 100 }, [2] = { 0, 100 }, [6] = { 0, 100 } }
	w.limits[2] = { [1] = { 0, 100 }, [2] = { 0, 100 } }
	local pairsList = { { 1, 101 }, { 2, 101 }, { 6, 101 }, { 1, 201 }, { 2, 201 } }
	local s = worker(w)
	event(s, w, {})
	local sets = w.state.sets
	for k = 1, 20 do
		local p = pairsList[(k - 1) % 5 + 1]
		later(k, function() event(s, w, items(w, 1, p[1], p[2], 1)) end)
	end
	local writes = w.state.sets - sets
	later(30, function() closeMonth(w, s) end)
	local v = slice(w).month_summary.v
	T.eq(v.rewarded, 20, "none full")
	T.truthy(v.capReads <= 10, "reads " .. tostring(v.capReads))
	T.truthy(writes <= 14, "writes " .. tostring(writes))
end)

T.test("cost: a worker ahead of the month's opening reads the state for its write once per FLUSH_SECS, not every event", function()
	local w = world()
	local s = worker(w)
	-- past the load's sample lines (each reads the state)
	event(s, w, items(w, 5, 1, 101, 1))
	later(6, function() event(s, w, {}) end)
	-- the next month, no update yet
	w.gameTime = w.gameTime + MONTH
	local gets = 0
	local get = w.state.get
	w.state.get = function(self) gets = gets + 1; return get(self) end
	later(10, function() event(s, w, items(w, 1, 1, 101, 1)) end)
	later(16, function()
		event(s, w, items(w, 1, 1, 101, 1))
		local first = gets
		for _ = 1, 5 do event(s, w, items(w, 1, 1, 101, 1)) end
		-- one read: the SYNC_SECS read of the others' counts
		T.truthy(gets - first <= 1, "the same second: no read for a write that cannot land, " .. tostring(gets - first))
	end)
	w.state.get = get
end)

T.test("12 months: an item with experience only, or with a surcharge only, counts", function()
	for _, x in ipairs({ { { cargo_freshness__fare_max = 1 }, "xp only" }, { { cargo_freshness__xp_max = 1 }, "surcharge only" } }) do
		local w = world()
		w.limits[1][1] = { 0, 10 }
		w.modParams = x[1]
		local s = worker(w)
		event(s, w, items(w, 3, 1, 101, 1))
		closeMonth(w, s)
		T.eq(slice(w).month_summary.v.rewarded, 3, x[2])
		T.eq(model.windowCounts(slice(w).hist, 12)["1"]["1"], 3, x[2])
	end
end)

T.test("12 months: the close keeps the sum of the months before the new one", function()
	local w = world()
	w.limits[1][1] = { 0, 100 }
	local s = worker(w)
	for _ = 1, 3 do
		deliver(w, s, 4)
		closeMonth(w, s)
	end
	local sl = slice(w)
	T.eq(sl.win.m, sl.month)
	T.eq(sl.win.t["1"]["1"], 12)
	T.truthy(w.logsWith("rewarded 12m 12") == 1, "the month line has the 12-month count")
end)

T.test("design: a twelfth of the demand every month earns every month", function()
	local w = world()
	w.limits[1][1] = { 0, 120 }
	local s = worker(w)
	for m = 1, 24 do
		T.eq(deliver(w, s, 10), 10, "month " .. m)
		closeMonth(w, s)
	end
end)

T.test("design: the whole demand in one month, then nothing for 11 months", function()
	local w = world()
	w.limits[1][1] = { 0, 120 }
	local s = worker(w)
	T.eq(deliver(w, s, 130), 120)
	closeMonth(w, s)
	for m = 2, 12 do
		T.eq(deliver(w, s, 1), 0, "month " .. m)
		closeMonth(w, s)
	end
	T.eq(deliver(w, s, 10), 10, "month 13: the flood left the ring")
end)

T.test("12 months: a late buffer's items join their closed month in hist", function()
	local w = world()
	w.limits[1][1] = { 0, 1000 }
	local a = worker(w)
	-- a keeps 4 unwritten (far from the cap: no near-cap write)
	event(a, w, items(w, 4, 1, 101, 1))
	T.eq((slice(w).cur.paid or {})["1"], nil, "not written before the close")
	local b = worker(w)
	event(b, w, items(w, 2, 1, 101, 1))
	later(6, function() event(b, w, {}) end)
	closeMonth(w)
	a.update(nil, w.state, 1)
	T.eq(slice(w).cur.st.lateItems, 4)
	T.eq(model.windowCounts(slice(w).hist, 12)["1"]["1"], 6, "b's 2 + a's late 4")
	-- a month closed with nothing written: the late items make its entry
	local w2 = world()
	w2.limits[1][1] = { 0, 1000 }
	local a2 = worker(w2)
	event(a2, w2, items(w2, 4, 1, 101, 1))
	closeMonth(w2)
	T.eq(#slice(w2).hist, 0)
	a2.update(nil, w2.state, 1)
	T.eq(model.windowCounts(slice(w2).hist, 12)["1"]["1"], 4)
end)

-- what a worker writes after its month closed goes into the open month's
-- record (D-20261230-03)

T.test("month record: what is written after the close is in the two months' sum, every count", function()
	local w = world()
	-- town 2: a demand of 2 meat, none for grain, milk's cannot be read
	w.limits[2] = { [1] = { 0, 2 }, [6] = 5 }
	local a, b = worker(w), worker(w)
	w.add(90001, "SIM_CARGO", { cargoType = 99 })
	-- a keeps one item of each kind unwritten
	event(a, w, {
		item(w, 1, 101, 1), item(w, 1, 101, 0.6), item(w, 1, 101, 0.3), item(w, 1, 101, 0.1), item(w, 1, 101, -0.5),
		item(w, 1, 101, 1, { pickupTime = w.gameTime + 5 }),
		item(w, 4, 101, 1), item(w, 1, 500, 1), item(w, 1, -1, 1),
		{ simEntity = 424242, stockListEntity = 101 }, { simEntity = 90001, stockListEntity = 101 },
	})
	event(b, w, items(w, 1, 1, 101, 1))
	later(6, function() event(b, w, {}) end)
	local before = T.State.deepcopy(slice(w).cur.st)
	T.eq(before.items, 1, "only b wrote before the close")
	local clock = w.gameTime
	closeMonth(w)
	-- an event a began before the close: a pair at its cap has a read the
	-- state, and write at the end of it
	w.gameTime = clock
	event(a, w, { item(w, 1, 201, 1), item(w, 1, 201, 1), item(w, 1, 201, 1), item(w, 2, 201, 1), item(w, 6, 201, 1) })
	local after = slice(w).cur.st
	local all = {
		items = 17, toTown = 15, toOther = 1, noStock = 1, gone = 1, badCargo = 1,
		fresh = 12, inDemand = 10, over = 2, noDemand = 1, demandUnknown = 1,
		rewarded = 8, fareSum = 10.04, fareN = 8, fareMoney = 204, xpRaw = 34.8,
		late = 1, badTime = 1, industry = 0, industryRewarded = 0,
		h1 = 1, h2 = 1, h3 = 1, h4 = 1, h5 = 7,
		reads = 24, capReads = 1,
	}
	-- these three are not sums of what arrived
	local other = { flushes = true, lateItems = true, overPaid = true }
	for k in pairs(after) do T.truthy(all[k] or other[k], "a count this test does not know: " .. k) end
	for k, n in pairs(all) do T.near(before[k] + after[k], n, 1e-6, k) end
end)

T.test("month record: flushes is the number of writes, late ones included", function()
	local w = world()
	local a1, a2, b = worker(w), worker(w), worker(w)
	event(a1, w, items(w, 4, 1, 101, 1))
	event(a2, w, items(w, 3, 1, 101, 1))
	event(b, w, items(w, 1, 1, 101, 1))
	later(6, function() event(b, w, {}) end)
	closeMonth(w)
	T.eq(slice(w).month_summary.v.flushes, 1, "b's")
	a1.update(nil, w.state, 1)
	T.eq(slice(w).cur.st.flushes, 1)
	a2.update(nil, w.state, 1)
	T.eq(slice(w).cur.st.flushes, 2)
	-- a new worker: b still holds the count of its empty event, a write more
	local c = worker(w)
	event(c, w, items(w, 2, 1, 101, 1))
	closeMonth(w, c)
	T.eq(slice(w).month_summary.v.flushes, 3, "a1's, a2's and c's")
end)

T.test("month record: late items are part of the perishable items, never more", function()
	local w = world()
	local a1, a2, b = worker(w), worker(w), worker(w)
	event(a1, w, items(w, 4, 1, 101, 1))
	-- coal is no perishable: not among the late items either
	event(a2, w, { item(w, 1, 101, -1), item(w, 4, 101, 1) })
	closeMonth(w)
	for _, s in ipairs({ a1, a2 }) do
		s.update(nil, w.state, 1)
		local st = slice(w).cur.st
		T.eq(st.lateItems, st.fresh + st.industry, "nothing of the open month yet")
	end
	event(b, w, items(w, 2, 1, 101, 1))
	closeMonth(w, b)
	local v = slice(w).month_summary.v
	T.eq(v.fresh + v.industry, 7); T.eq(v.lateItems, 5)
end)

T.test("month record: a late write leaves the open month's cap, fares and experience as they were", function()
	local w = world()
	w.limits[1][1] = { 0, 210 }
	local a = worker(w)
	T.eq(deliver(w, a, 5), 5)
	closeMonth(w)
	a.update(nil, w.state, 1)
	-- another demand in the new month: the old month's must not stand for it
	w.limits[1][1] = { 0, 212 }
	local b = worker(w)
	local r = event(b, w, items(w, 220, 1, 101, 1))
	-- 212 less the 5 of the closed month
	T.near(r[1], 1.3, 1e-9); T.near(r[207], 1.3, 1e-9); T.eq(r[208], nil)
	T.eq(slice(w).cur.used["1"]["1"], 220); T.eq(slice(w).cur.paid["1"]["1"], 207)
	closeMonth(w, b)
	T.eq(sentXp(w)[1], 1272, "212 items at 6")
	T.eq(slice(w).month_summary.v.overPaid, 0)
	T.eq(w.logsWith("e1/meat 220 of 212 (supply 0) rewarded 12m 212"), 1)
	T.eq(deliver(w, worker(w), 1), 0, "the 12 months are full")
end)

T.test("cost: a pair supplied steadily under its 12-month cap is not read near the cap every event", function()
	local w = world()
	w.limits[1][1] = { 0, 12000 }
	local s = worker(w)
	local k = 0
	for _ = 1, 14 do
		-- events 10 s apart: the SYNC_SECS limit alone would not hold reads back
		for _ = 1, 10 do
			k = k + 1
			later(10 * k, function() event(s, w, items(w, 100, 1, 101, 1)) end)
		end
		later(10 * k + 5, function() closeMonth(w, s) end)
	end
	-- 11000 of 12000 from the 11 months before: the window (cap / 24 = 500,
	-- more than FLUSH_ITEMS) is the second half of the month, not every
	-- event as with half the cap
	T.truthy(slice(w).month_summary.v.capReads <= 5, "cap reads " .. tostring(slice(w).month_summary.v.capReads))
end)

T.test("12 months: a worker in a month no update has closed yet counts the open month too", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	deliver(w, s, 8)
	later(6, function() event(s, w, {}) end)
	-- the next month, with no update yet
	w.gameTime = w.gameTime + MONTH
	T.eq(deliver(w, worker(w), 5), 2)
end)

T.test("12 months: overPaid counts what the month paid past the cap left by the months before", function()
	local w = world()
	w.limits[1][1] = { 0, 10 }
	local s = worker(w)
	deliver(w, s, 6)
	closeMonth(w, s)
	-- two workers in the same second: b judges on its own view
	local a, b = worker(w), worker(w)
	event(a, w, items(w, 1, 1, 101, 1))
	event(b, w, items(w, 1, 1, 101, 1))
	event(a, w, items(w, 4, 1, 101, 1))
	event(b, w, items(w, 4, 1, 101, 1))
	later(6, function() event(a, w, {}); event(b, w, {}) end)
	closeMonth(w, a, b)
	local v = slice(w).month_summary.v
	T.eq(v.inDemand - v.overPaid, 4, "4 left of 10 after the month before's 6")
end)

T.test("demand: one demand read per town and type per worker and month", function()
	local w = world()
	local s = worker(w)
	event(s, w, items(w, 10, 1, 101, 1))
	event(s, w, items(w, 10, 1, 102, 1))
	T.eq(w.limitCalls, 1)
	event(s, w, items(w, 1, 2, 101, 1))
	T.eq(w.limitCalls, 2)
end)

T.test("demand: a full buffer (200 items) is written and the next worker caps on it", function()
	local w = world()
	w.limits[1][1] = { 0, 210 }
	local a = worker(w)
	local ra = event(a, w, items(w, 200, 1, 101, 1))
	T.eq(slice(w).cur.used["1"]["1"], 200)
	T.near(ra[200], 1.3, 1e-9)
	local rb = event(worker(w), w, items(w, 20, 1, 101, 1))
	local paid = 0
	for i = 1, 20 do if rb[i] then paid = paid + 1 end end
	T.eq(paid, 10)
end)

T.test("demand: two workers, a few seconds apart, meet the cap (near-cap read and write)", function()
	local w = world()
	w.limits[1][1] = { 0, 60 }
	local a, b = worker(w), worker(w)
	-- both open their buffers on one item each (neither is written)
	event(a, w, items(w, 1, 1, 101, 1))
	event(b, w, items(w, 1, 1, 101, 1))
	local paid = 0
	local function count(r) for i = 1, 60 do if r and r[i] then paid = paid + 1 end end end
	-- the pair is in the near-cap window from the start (FLUSH_ITEMS is
	-- more than the cap): each worker read and wrote at its first item
	later(2, function() count(event(a, w, items(w, 60, 1, 101, 1))) end)
	later(5, function() count(event(b, w, items(w, 60, 1, 101, 1))) end)
	-- a: 58 of 60 after both firsts; b: none
	T.eq(paid, 58)
	later(8, function() event(a, w, {}); event(b, w, {}) end)
	closeMonth(w, a, b)
	local v = slice(w).month_summary.v
	T.eq(v.overPaid, 0, "nothing past the cap")
	T.eq(v.inDemand, 60); T.eq(v.over, 62); T.eq(v.rewarded, 60)
	T.truthy(v.capReads >= 1, "the state was read near the cap")
end)

T.test("demand: within the same second the overshoot is bounded and counted", function()
	local w = world()
	w.limits[1][1] = { 0, 60 }
	local a, b = worker(w), worker(w)
	event(a, w, items(w, 1, 1, 101, 1))
	event(b, w, items(w, 1, 1, 101, 1))
	event(a, w, items(w, 60, 1, 101, 1))
	event(b, w, items(w, 60, 1, 101, 1))
	later(6, function() event(a, w, {}); event(b, w, {}) end)
	closeMonth(w, a, b)
	local v = slice(w).month_summary.v
	-- a's second event came within SYNC_SECS of its read and write, so its
	-- 59 were not written when b judged: the overshoot is what another
	-- worker had not written (at most FLUSH_ITEMS)
	T.truthy(v.overPaid > 0 and v.overPaid <= 59, "over " .. tostring(v.overPaid))
	T.eq(v.inDemand - v.overPaid, 60)
end)

T.test("demand: a worker idle for SYNC_SECS reads the others' counts before judging", function()
	local w = world()
	w.limits[1][1] = { 0, 100 }
	local a, b = worker(w), worker(w)
	event(b, w, items(w, 1, 1, 101, 1))
	event(a, w, items(w, 1, 1, 101, 1))
	-- b goes on alone up to the cap (its counts written in the near-cap
	-- window, SYNC_SECS after its first)
	later(2, function() event(b, w, items(w, 98, 1, 101, 1)) end)
	later(5, function()
		-- a's own view is 2 of 100: only its read on waking tells it the
		-- pair is full
		T.eq(event(a, w, items(w, 5, 1, 101, 1)), nil)
	end)
end)

T.test("demand: a big cap (cap / 24 window): another worker's unwritten items pass it by at most FLUSH_ITEMS", function()
	local w = world()
	w.limits[1][1] = { 0, 12000 }
	local a, b = worker(w), worker(w)
	-- a, far from the window, keeps 150 unwritten
	T.eq(deliver(w, a, 150), 150)
	-- b fills the cap in writes of FLUSH_ITEMS, never seeing a's 150
	local paidB = 0
	for _ = 1, 61 do paidB = paidB + deliver(w, b, 200) end
	T.eq(paidB, 12000)
	-- a on waking reads the state and stops
	later(3, function() T.eq(deliver(w, a, 10), 0) end)
	later(9, function() event(a, w, {}); event(b, w, {}) end)
	closeMonth(w, a, b)
	local v = slice(w).month_summary.v
	T.eq(v.overPaid, 150, "a's unwritten items")
	T.truthy(v.overPaid <= 200, "at most FLUSH_ITEMS")
end)

T.test("demand: setting x2 and no cap", function()
	local w = world()
	w.limits[1][1] = { 0, 2 }
	w.modParams = { cargo_freshness__cap = 2 }
	local r = event(worker(w), w, items(w, 5, 1, 101, 1))
	T.truthy(r[4] ~= nil and r[5] == nil, "x2: four")
	local w2 = world()
	w2.limits[1][1] = { 0, 2 }
	w2.modParams = { cargo_freshness__cap = 3 }
	r = event(worker(w2), w2, items(w2, 5, 1, 101, 1))
	T.truthy(r[5] ~= nil, "no cap")
end)

T.test("demand: unreadable means no cap (counted), no demand for the type means no reward", function()
	local w = world()
	w.limitsFail = true
	local s = worker(w)
	local r = event(s, w, items(w, 3, 1, 101, 1))
	T.truthy(r[3] ~= nil)
	closeMonth(w, s)
	T.eq(slice(w).month_summary.v.demandUnknown, 3)
	local w2 = world()
	w2.limits[1][1] = nil
	local s2 = worker(w2)
	T.eq(event(s2, w2, items(w2, 2, 1, 101, 1)), nil)
	closeMonth(w2, s2)
	T.eq(slice(w2).month_summary.v.noDemand, 2)
end)

T.test("demand: a userdata entry list from the engine is read by index", function()
	local w = world()
	w.limits[1][1] = T.mock.userdata({ 0, 1 })
	local r = event(worker(w), w, items(w, 2, 1, 101, 1))
	T.truthy(r[1] ~= nil and r[2] == nil)
end)

------------------------------------------------------------------------
-- not a town
------------------------------------------------------------------------

T.test("industry: no surcharge and no experience, with no setting to open them", function()
	local w = world()
	w.modParams = { cargo_freshness__fare_scope = 2 }
	local s = worker(w)
	T.eq(event(s, w, items(w, 3, 1, 500, 1)), nil, "an old save's scope param is ignored")
	closeMonth(w, s)
	T.eq(next(sentXp(w)), nil)
	-- a negative stock list entity (no target) is nothing
	T.eq(event(worker(w), w, { item(w, 1, -1, 1) }), nil)
end)

T.test("industry: costs one read per item and no SIM_CARGO read", function()
	local w = world()
	local reads = 0
	local gc = api.engine.getComponent
	api.engine.getComponent = function(e, t)
		if t ~= "GAME_TIME" then reads = reads + 1 end
		return gc(e, t)
	end
	event(worker(w), w, items(w, 10, 1, 500, 1))
	T.eq(reads, 10)
end)

------------------------------------------------------------------------
-- experience
------------------------------------------------------------------------

T.test("experience: base's item xp x (m - 1) x the town factor, at the month close", function()
	local w = world()
	w.factor[1] = 0.5
	-- meat tier 1: 10 x 2 = 20 a item; x1.3 adds 6; 10 items 60; x0.5 = 30
	local s = worker(w)
	event(s, w, items(w, 10, 1, 101, 1))
	T.eq(next(sentXp(w)), nil, "nothing before the close")
	closeMonth(w, s)
	T.eq(sentXp(w)[1], 30)
	local v = slice(w).month_summary.v
	T.near(v.xpRaw, 60, 1e-9); T.eq(v.xpSent, 30); T.eq(v.xpTowns, 1)
	T.near(v.fareMoney, 300, 1e-9, "10 x 100 x 0.3")
	T.near(v.fareMulAvg, 1.3, 1e-9)
	-- the next close sends nothing more
	closeMonth(w)
	T.eq(sentXp(w)[1], 30)
end)

T.test("experience: a fraction is carried to the next month", function()
	local w = world()
	w.factor[1] = 0.25
	-- grain tier 0: 10 a item, x1.3 adds 3, x0.25 = 0.75 each
	local s = worker(w)
	event(s, w, items(w, 2, 2, 101, 1))
	closeMonth(w, s)
	T.eq(sentXp(w)[1], 1)
	T.near(slice(w).carry["1"], 0.5, 1e-9)
	event(s, w, items(w, 2, 2, 101, 1))
	closeMonth(w, s)
	T.eq(sentXp(w)[1], 3)
end)

T.test("experience: none for a stopped town, a type without a tier, or xp_max none", function()
	local w = world({ stopped = true })
	local s = worker(w)
	event(s, w, items(w, 10, 1, 201, 1))
	event(s, w, items(w, 10, 6, 101, 1))
	closeMonth(w, s)
	T.eq(next(sentXp(w)), nil)
	local w2 = world()
	w2.modParams = { cargo_freshness__xp_max = 1 }
	local s2 = worker(w2)
	local r = event(s2, w2, items(w2, 2, 1, 101, 1))
	T.near(r[1], 1.3, 1e-9, "the fare still")
	closeMonth(w2, s2)
	T.eq(next(sentXp(w2)), nil)
end)

T.test("experience: a late worker's buffer is paid with the next month", function()
	local w = world()
	w.limits[1][1] = { 0, 1000 }
	local a = worker(w)
	event(a, w, items(w, 5, 1, 101, 1))
	-- the month closes on another worker before a flushes
	closeMonth(w)
	T.eq(sentXp(w)[1], nil)
	-- a's next update writes its old buffer into the open month
	a.update(nil, w.state, 1)
	T.near(slice(w).cur.xp["1"], 30, 1e-9)
	T.eq(slice(w).cur.st.lateItems, 5)
	closeMonth(w)
	T.eq(sentXp(w)[1], 30)
end)

------------------------------------------------------------------------
-- settings, off, edge cases
------------------------------------------------------------------------

T.test("settings x1.0 for both: vanilla, no reads at all", function()
	local w = world()
	w.modParams = { cargo_freshness__fare_max = 1, cargo_freshness__xp_max = 1 }
	local reads = 0
	local gc = api.engine.getComponent
	api.engine.getComponent = function(e, t) reads = reads + 1; return gc(e, t) end
	local s = worker(w)
	T.eq(event(s, w, items(w, 5, 1, 101, 1)), nil)
	T.eq(reads, 0)
	closeMonth(w, s)
	T.eq(next(sentXp(w)), nil)
end)

T.test("switched off: no answer and no experience", function()
	local w = world()
	w.modParams = { cargo_freshness = 1 }
	local s = worker(w)
	T.eq(event(s, w, items(w, 5, 1, 101, 1)), nil)
	closeMonth(w, s)
	T.eq(next(sentXp(w)), nil)
end)

T.test("edge cases: nil param, empty list, userdata list, nil fields, gone cargo, unknown type", function()
	local w = world()
	local s = worker(w)
	T.eq(event(s, w, nil), nil)
	T.eq(event(s, w, {}), nil)
	local r = event(s, w, T.mock.userdata({ item(w, 1, 101, 1), item(w, 4, 101, 1) }))
	T.near(r[1], 1.3, 1e-9); T.eq(r[2], nil)
	T.eq(event(s, w, { {} }), nil, "an item without fields")
	T.eq(event(s, w, { { simEntity = 424242, stockListEntity = 101 } }), nil, "SIM_CARGO gone")
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 99, startTime = 0 })
	T.eq(event(s, w, { { simEntity = w.nextSim, stockListEntity = 101 } }), nil, "unknown cargo type")
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.gone, 1); T.eq(v.badCargo, 1)
end)

T.test("combined with the price index's [0]: every item gets [i] x [0]", function()
	local w = world()
	local r = event(worker(w), w, { item(w, 1, 101, 1), item(w, 4, 101, 1) })
	local folded = dispatch.foldFare(dispatch.combine({ [0] = 2 }, r, true), { 1, 2 })
	T.near(folded[1], 2.6, 1e-9); T.near(folded[2], 2, 1e-9); T.eq(folded[0], nil)
end)

T.test("log: the first items of a load get a sample line each, five in all", function()
	local w = world()
	for _ = 1, 4 do event(worker(w), w, items(w, 2, 1, 101, 1)) end
	T.eq(w.logsWith("item sample"), 5)
	T.eq(w.logsWith("item sample 1/5: meat (type 1, deadline 900 s, adjusted 900 s)"), 1)
end)

T.test("month line: once a month, only with perishables", function()
	local w = world()
	closeMonth(w)
	T.eq(w.logsWith("cargo_freshness: perishable items"), 0)
	local s = worker(w)
	event(s, w, items(w, 2, 1, 101, 1))
	closeMonth(w, s)
	T.eq(w.logsWith("perishable items"), 1)
	T.eq(slice(w).month_summary.v.fresh, 2)
end)

T.test("state: kept small and plain, survives new workers; onDisable starts over", function()
	local w = world()
	-- an update first: the core records the feature as on (onDisable is
	-- for a feature that was on)
	worker(w).update(nil, w.state, 1)
	event(worker(w), w, items(w, 200, 1, 101, 1))
	local s = slice(w)
	T.eq(type(s.token), "string")
	T.eq(s.cur.used["1"]["1"], 200)
	T.eq(s.cur.paid["1"]["1"], 200)
	T.eq(s.cur.demand["1"]["1"][2], 0)
	local script = T.gameScript({ fresh() }, w)
	w.modParams = { cargo_freshness = 1 }
	script.update(nil, w.state, 1)
	T.eq(next(slice(w).cur.used), nil, "onDisable: counts start over")
end)

T.test("state unreadable: the close sends nothing, however often update runs", function()
	local w = world()
	local s = worker(w)
	event(s, w, items(w, 200, 1, 101, 1))
	w.gameTime = w.gameTime + MONTH
	local get = w.state.get
	w.state.get = function() error("unreadable") end
	for _ = 1, 3 do worker(w).update(nil, w.state, 1) end
	T.eq(next(sentXp(w)), nil)
	w.state.get = get
	worker(w).update(nil, w.state, 1)
	T.eq(sentXp(w)[1], 60 * 200 / 10)
	worker(w).update(nil, w.state, 1)
	T.eq(sentXp(w)[1], 60 * 200 / 10, "paid once")
end)

T.test("another save in the same Lua state: the old buffer is dropped, not counted in", function()
	local w = world()
	local s = worker(w)
	event(s, w, items(w, 3, 1, 101, 1))
	-- a new save: a new token in the state
	w.state.data.f.cargo_freshness.token = "other"
	w.gameTime = w.gameTime + MONTH
	s.update(nil, w.state, 1)
	T.eq(slice(w).month_summary.v.fresh, 0)
	T.eq(next(sentXp(w)), nil)
end)

T.test("event: the item's extension counts in its allowed time", function()
	local w = world()
	local s = worker(w)
	-- meat 900 s, all of it gone, but 900 s of extension: half left
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 1, startTime = w.gameTime - 5000 * SEC, pickupTime = w.gameTime - 900 * SEC, deliveryExtensionDuration = 900 * SEC })
	local r = event(s, w, { { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 } })
	T.near(r[1], 1.3, 1e-9)
end)

-- D-20261117-53: the deadline runs from the pickup, not from when the item
-- was made. The numbers of a fish item read in a game: made 2927.8 s
-- before arrival, picked up 469.2 s before it, deadline 1125 s.
local GAME_NOW, GAME_START, GAME_PICKUP = 199921600, 196993800, 199452400

T.test("model: a fish item made long ago but carried fast has most of its deadline left", function()
	local share, late = model.remaining(GAME_NOW, GAME_PICKUP, 0, 1125 * SEC)
	T.near(share, (1125000 - 469200) / 1125000, 1e-9); T.eq(late, false)
	T.near(model.multiplier(share, 1.3, 0.5), 1.3, 1e-9)
	-- from startTime it would have been late: what the old rule gave
	local _, oldLate = model.remaining(GAME_NOW, GAME_START, 0, 1125 * SEC)
	T.eq(oldLate, true)
end)

T.test("event: an item that waited long at the station but rode fast earns the surcharge (pickupTime, not startTime)", function()
	local w = world()
	w.gameTime = GAME_NOW
	w.adjusted[2] = 1125
	local s = worker(w)
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 2, startTime = GAME_START, pickupTime = GAME_PICKUP, deliveryExtensionDuration = 0 })
	local r = event(s, w, { { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 } })
	T.near(r[1], 1.3, 1e-9)
	-- the other way round: made just now (as if), but aboard past the deadline
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 2, startTime = GAME_NOW - 1, pickupTime = GAME_NOW - 1200 * SEC, deliveryExtensionDuration = 0 })
	T.eq(event(s, w, { { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 } }), nil, "late from the pickup: x1")
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.late, 1); T.eq(v.rewarded, 1)
end)

T.test("event: pickupTime missing, 0 or in the future gives no share (x1, counted unreadable), even with a fresh startTime", function()
	local w = world()
	local s = worker(w)
	local list = {}
	for i, pickup in ipairs({ false, 0, w.gameTime + 5 }) do
		w.nextSim = w.nextSim + 1
		local sc = { cargoType = 1, startTime = w.gameTime - 10 * SEC, deliveryExtensionDuration = 0 }
		if pickup then sc.pickupTime = pickup end
		w.add(w.nextSim, "SIM_CARGO", sc)
		list[i] = { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 }
	end
	T.eq(event(s, w, list), nil)
	closeMonth(w, s)
	local v = slice(w).month_summary.v
	T.eq(v.badTime, 3); T.eq(v.late, 0); T.eq(v.rewarded, 0)
end)

T.test("event: the extension adds to a deadline counted from the pickup, whatever startTime says", function()
	local w = world()
	local s = worker(w)
	-- meat 900 s: aboard 1350 s, 900 s of extension -> 450 of 1800 left (25%)
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 1, startTime = 1, pickupTime = w.gameTime - 1350 * SEC, deliveryExtensionDuration = 900 * SEC })
	local r = event(s, w, { { simEntity = w.nextSim, stockListEntity = 101, basePrice = 100 } })
	T.near(r[1], 1.15, 1e-9)
end)

T.test("demand: a userdata map from getCargoSupplyAndLimit is read by index", function()
	local w = world()
	w.limits[1] = T.mock.userdata({ { 0, 1 } })
	local r = event(worker(w), w, items(w, 2, 1, 101, 1))
	T.truthy(r[1] ~= nil and r[2] == nil)
end)

T.test("with price_index through the core: [i] x the index for every item", function()
	local w = world()
	local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
	local old = priceIndex.source
	priceIndex.source = function() return 2 end
	local ok, err = pcall(function()
		local s = T.gameScript({ T.feature("price_index"), fresh() }, w)
		local r = event(s, w, { item(w, 1, 101, 1), item(w, 4, 101, 1), item(w, 1, 500, 1) })
		T.near(r[1], 2.6, 1e-9); T.near(r[2], 2, 1e-9); T.near(r[3], 2, 1e-9); T.eq(r[0], nil)
	end)
	priceIndex.source = old
	if not ok then error(err, 0) end
end)

T.test("caches: an unreadable cargo type is asked once per Lua state", function()
	local w = world()
	local asked = 0
	local get = api.res.cargoTypeRep.get
	api.res.cargoTypeRep.get = function(id) if id == 99 then asked = asked + 1 end; return get(id) end
	local s = worker(w)
	for _ = 1, 3 do
		w.nextSim = w.nextSim + 1
		w.add(w.nextSim, "SIM_CARGO", { cargoType = 99, startTime = 0 })
		event(s, w, { { simEntity = w.nextSim, stockListEntity = 101 } })
	end
	T.eq(asked, 1)
end)

T.test("cost: events without perishables never write the state", function()
	local w = world()
	local s = worker(w)
	event(s, w, items(w, 1, 4, 101, 1))
	local sets = w.state.sets
	later(10, function()
		for _ = 1, 5 do event(s, w, items(w, 3, 4, 101, 1)) end
	end)
	T.eq(w.state.sets, sets)
end)

T.test("cost: a pair that stays in its near-cap window is read and written at most every SYNC_SECS", function()
	local w = world()
	w.limits[1][1] = { 0, 100 }
	local s = worker(w)
	-- 60 of 100: in the window, never full
	event(s, w, items(w, 60, 1, 101, 1))
	local sets = w.state.sets
	for _ = 1, 10 do event(s, w, items(w, 1, 1, 101, 1)) end
	T.truthy(w.state.sets - sets <= 1, "writes " .. tostring(w.state.sets - sets))
end)

------------------------------------------------------------------------
-- the vehicle window's freshness card
------------------------------------------------------------------------

local card = require "hummer_age_of_mobility::/features/cargo_freshness/card.lua"
local function trc(k) return card.STRINGS[k].ja end
local MIN = 60 * SEC

-- an item of a card's input with share left of a deadline (ms) at now
local function citem(now, deadline, left, ext)
	ext = ext or 0
	return { pickup = now - (deadline + ext) * (1 - left), ext = ext }
end

T.test("card: nothing perishable aboard gives no card; a type without items or deadline is left out", function()
	T.eq(card.build({ tr = trc, now = 0, cargos = {} }), nil)
	T.eq(card.build({ tr = trc, now = 0 }), nil)
	T.eq(card.build({ tr = trc, now = 0, cargos = { { name = "肉", deadlineMs = 900 * SEC, items = {} } } }), nil)
	T.eq(card.build({ tr = trc, now = 0, cargos = { { name = "肉", items = { { pickup = 1 } } } } }), nil, "no deadline")
	T.eq(card.build({ tr = trc, now = 0, cargos = { 5 } }), nil, "odd entry")
end)

T.test("card: all fresh - full surcharge, green bar, minutes until it starts to fall", function()
	local now, d = 100 * MIN, 900 * SEC
	-- 82% left: 32% of 900 s to the 50% line = 288 s = 4 min
	local c = card.build({ tr = trc, now = now, cargos = { { name = "肉", icon = "meat.tga", deadlineMs = d,
		items = { citem(now, d, 0.82), citem(now, d, 0.9) } } } })
	T.eq(c.title, "鮮度")
	T.eq(c.note, "町の建物に届けたときだけ付きます（産業への配送には付きません）。")
	local r = c.rows[1]
	T.eq(r.name, "肉"); T.eq(r.icon, "meat.tga")
	T.eq(r.inZone, 2); T.eq(r.total, 2)
	T.eq(r.countTip, "積まれてからの期限の残りが50%以上の個数／積んでいる個数")
	T.near(r.bar.value, 0.82, 1e-9); T.eq(r.bar.on, true); T.eq(r.bar.text, "82%")
	T.eq(r.bar.tooltip, "肉: いちばん長く積まれている荷の期限の残り 82%")
	T.eq(r.fare.label, "+30%"); T.eq(r.fare.on, true)
	T.eq(r.fare.tooltip, "いま届けたときの割増（期限の残り50%以上で最大+30%、0%で+0%）")
	T.eq(r.clock.text, "割増が減り始めるまで あと 4分"); T.eq(r.clock.late, nil)
	-- no word "ボーナス" anywhere in the card's texts
	for k, s in pairs(card.STRINGS) do T.eq(s.ja:find("ボーナス", 1, true), nil, k) end
end)

T.test("card: the 50% line - exactly half is in the zone, just under is not; the clock switches to the deadline", function()
	local now, d = 100 * MIN, 1000 * SEC
	local at = card.build({ tr = trc, now = now, cargos = { { name = "魚", deadlineMs = d, items = { citem(now, d, 0.5) } } } }).rows[1]
	T.eq(at.inZone, 1); T.eq(at.bar.on, true); T.eq(at.fare.label, "+30%")
	T.eq(at.clock.text, "割増が減り始めるまで あと 1分未満")
	local under = card.build({ tr = trc, now = now, cargos = { { name = "魚", deadlineMs = d, items = { citem(now, d, 0.49) } } } }).rows[1]
	T.eq(under.inZone, 0); T.eq(under.bar.on, false); T.eq(under.bar.text, "49%")
	-- just under the line reads under it (down, not rounded up to 50%)
	local hair = card.build({ tr = trc, now = now, cargos = { { name = "魚", deadlineMs = d, items = { citem(now, d, 0.496) } } } }).rows[1]
	T.eq(hair.bar.text, "49%"); T.eq(hair.bar.on, false)
	-- 1.3 at half, straight to 1 at none: 0.49 -> +29%
	T.eq(under.fare.label, "+29%"); T.eq(under.fare.on, true)
	-- 49% of 1000 s = 490 s = 8 min
	T.eq(under.clock.text, "期限まで あと 8分（いちばん長く積まれている荷）")
	-- the setting "full from 75%": the zone and the tooltips follow it
	local s75 = card.build({ tr = trc, now = now, fullAt = 0.75, cargos = { { name = "魚", deadlineMs = d, items = { citem(now, d, 0.6) } } } }).rows[1]
	T.eq(s75.inZone, 0); T.eq(s75.bar.on, false)
	T.eq(s75.countTip, "積まれてからの期限の残りが75%以上の個数／積んでいる個数")
end)

T.test("card: past the deadline - grey clock, +0%, bar 0; a late oldest item with a fresh one still counts down", function()
	local now, d = 100 * MIN, 900 * SEC
	local late = card.build({ tr = trc, now = now, cargos = { { name = "野菜", deadlineMs = d, items = { citem(now, d, -0.5), citem(now, d, -0.1) } } } }).rows[1]
	T.eq(late.inZone, 0); T.eq(late.bar.value, 0); T.eq(late.bar.on, false); T.eq(late.bar.text, "0%")
	T.eq(late.fare.label, "+0%"); T.eq(late.fare.on, false)
	T.eq(late.clock.text, "期限切れ（割増なし）"); T.eq(late.clock.late, true)
	-- one late, one at 80%: the bar is the oldest (0%), the clock the oldest in time
	local mixed = card.build({ tr = trc, now = now, cargos = { { name = "野菜", deadlineMs = d, items = { citem(now, d, -0.5), citem(now, d, 0.8) } } } }).rows[1]
	T.eq(mixed.bar.value, 0); T.eq(mixed.inZone, 1); T.eq(mixed.total, 2)
	-- the average of x1 and x1.3
	T.eq(mixed.fare.label, "+15%")
	T.eq(mixed.clock.text, "割増が減り始めるまで あと 4分")
	-- an item whose numbers give no share (a start in the future) earns x1
	local odd = card.build({ tr = trc, now = now, cargos = { { name = "野菜", deadlineMs = d, items = { { pickup = now + 5 }, citem(now, d, 0.9) } } } }).rows[1]
	T.eq(odd.total, 2); T.eq(odd.inZone, 1); T.eq(odd.fare.label, "+15%")
end)

T.test("card: several types, one row each in order; strawberries (450 s) count like any perishable", function()
	local now = 100 * MIN
	T.truthy(model.isTarget(450), "strawberries' deadline is a perishable's")
	local c = card.build({ tr = trc, now = now, fareMax = 1.5, cargos = {
		{ name = "いちご", deadlineMs = 450 * SEC, items = { citem(now, 450 * SEC, 0.7) } },
		{ name = "肉", deadlineMs = 900 * SEC, items = { citem(now, 900 * SEC, 0.3), citem(now, 900 * SEC, 0.6) } },
	} })
	T.eq(#c.rows, 2)
	T.eq(c.rows[1].name, "いちご"); T.eq(c.rows[1].fare.label, "+50%", "the setting x1.5")
	-- 20% of 450 s = 90 s = 1 min
	T.eq(c.rows[1].clock.text, "割増が減り始めるまで あと 1分")
	T.eq(c.rows[2].name, "肉"); T.eq(c.rows[2].inZone, 1); T.eq(c.rows[2].total, 2)
	T.eq(c.rows[2].fare.tooltip, "いま届けたときの割増（期限の残り50%以上で最大+50%、0%で+0%）")
	-- the extension counts in the allowed time, as the fare event's share
	local ext = card.build({ tr = trc, now = now, cargos = { { name = "肉", deadlineMs = 900 * SEC, items = { citem(now, 900 * SEC, 0.8, 300 * SEC) } } } })
	T.near(ext.rows[1].bar.value, 0.8, 1e-9)
	T.eq(card.minutesText(trc, 59 * SEC), "1分未満"); T.eq(card.minutesText(trc, 61 * SEC), "1分"); T.eq(card.minutesText(trc, nil), "1分未満")
end)

-- the GUI read: vehicle 70 carries items of the given types
local function aboard(w, byType)
	local ids = {}
	for id in pairs(CARGO) do ids[id] = CARGO[id][1] end
	local get = api.res.cargoTypeRep.get
	api.res.cargoTypeRep.getAll = function() return ids end
	api.res.cargoTypeRep.get = function(id) local c = get(id); c.icon = "icon" .. tostring(id) .. ".tga"; return c end
	local map, counts = {}, {}
	for ct, lefts in pairs(byType) do
		local list = {}
		for i, left in ipairs(lefts) do
			local it = item(w, ct, 101, left)
			list[i] = it.simEntity
		end
		-- base's lists are 1-based: type ct at ct + 1
		map[ct + 1] = list
		counts[ct] = #list
	end
	w.mapCalls = 0
	api.engine.system.simEntityAtVehicleSystem = {
		getVehicleSimEntitiesCountForCargoType = function(v, ct) return v == 70 and counts[ct] or 0 end,
		getVehicle2Cargo2SimEntitesMap = function() w.mapCalls = w.mapCalls + 1 return { [70] = map } end,
	}
	w.add(70, "TRANSPORT_VEHICLE", {})
end

local function guiRead(w, entity, lang)
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = lang or "ja" } end } end }
	local r = worker(w).guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { entity = entity })
	_G.app = nil
	return r
end

T.test("GUI read: the vehicle's perishables only (fabric and coal left out), names and icons; the map read only with one aboard", function()
	local w = world()
	aboard(w, { [1] = { 0.9, 0.3 }, [3] = { 0.9 }, [4] = { 0.9 } })
	local r = guiRead(w, 70)
	T.eq(#r.fresh.rows, 1, "meat only")
	T.eq(r.fresh.rows[1].name, "meat"); T.eq(r.fresh.rows[1].icon, "icon1.tga")
	T.eq(r.fresh.rows[1].total, 2); T.eq(r.fresh.rows[1].inZone, 1)
	T.eq(w.mapCalls, 1)
	-- the percents in the player's language
	local label = r.fresh.rows[1].fare.label
	T.truthy(label:find("^%+%d+%%$"), label)
	T.eq(guiRead(w, 70, "fr").fresh.rows[1].fare.label, (label:gsub("%%", "\194\160%%")))
	-- nothing perishable aboard: false, without the map read
	local w2 = world()
	aboard(w2, { [4] = { 0.9 } })
	T.eq(guiRead(w2, 70).fresh, false)
	T.eq(w2.mapCalls, 0)
	-- gone vehicle, no entity: false
	T.eq(guiRead(w2, 99).fresh, false)
	T.eq(guiRead(w2, nil).fresh, false)
	-- other events: nothing
	T.eq(worker(w).guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, "other", { entity = 70 }), nil)
end)

T.test("GUI read: the feature off answers nothing (no card); the read is subscribed in the game script", function()
	local w = world()
	aboard(w, { [1] = { 0.9 } })
	w.modParams = { cargo_freshness = 1 }
	T.eq(guiRead(w, 70), nil)
	local found = false
	for _, n in ipairs(f.gameScript.events) do if n == card.EV_READ then found = true end end
	T.truthy(found, "EV_READ in gameScript.events")
end)

T.test("card: no clock, the surcharge set to none, or no readable times give no card", function()
	local now, d = 100 * MIN, 900 * SEC
	local cargos = { { name = "肉", deadlineMs = d, items = { citem(now, d, 0.9) } } }
	T.truthy(card.build({ tr = trc, now = now, cargos = cargos }))
	T.eq(card.build({ tr = trc, cargos = cargos }), nil, "no clock")
	T.eq(card.build({ tr = trc, now = now, fareMax = 1.0, cargos = cargos }), nil, "x1.0: nothing earned")
	T.eq(card.build({ tr = trc, now = now, cargos = { { name = "肉", deadlineMs = d, items = { { pickup = now + 5 }, { pickup = 0 }, {} } } } }), nil,
		"times unreadable: not \"past the deadline\"")
end)

T.test("GUI read: the card counts from the pickup, as the fare does (an item made long ago but carried fast is fresh)", function()
	local w = world()
	aboard(w, { [1] = { 0.9 } })
	local r = guiRead(w, 70).fresh.rows[1]
	-- item() made it three deadlines before its pickup: late from startTime
	T.near(r.bar.value, 0.9, 1e-9); T.eq(r.inZone, 1); T.eq(r.fare.label, "+30%")
	-- 40% of 900 s to the 50% line = 360 s = 6 min
	T.eq(r.clock.text, "割増が減り始めるまで あと 6分")
end)

T.test("GUI read: an item without pickupTime gives no share; a type with only such items has no row", function()
	local w = world()
	aboard(w, { [1] = { 0.9 } })
	for _, comps in pairs(w.components) do
		local sc = comps[api.type.ComponentType.SIM_CARGO]
		if sc then sc.pickupTime = nil end
	end
	T.eq(guiRead(w, 70).fresh, false)
end)

T.test("GUI read: strawberries (a 450 s cargo) through the read; the settings reach the card; the map's 0-based form; one map read per moment", function()
	CARGO[7] = { "strawberries", 450, "strawberries", 2 }
	local w = world()
	aboard(w, { [7] = { 0.7 }, [1] = { 0.6 } })
	w.modParams = { cargo_freshness__fare_max = 5, cargo_freshness__full_at = 3 }
	local r = guiRead(w, 70).fresh
	T.eq(#r.rows, 2)
	T.eq(r.rows[1].name, "meat"); T.eq(r.rows[2].name, "strawberries")
	-- x1.5 and "full from 75%": 0.7 is under the line, x1 + 0.5 x 0.7 / 0.75
	T.eq(r.rows[2].inZone, 0); T.eq(r.rows[2].fare.label, "+47%")
	T.eq(w.mapCalls, 1)
	-- a map keyed by the type itself (0-based) is read too
	local map = api.engine.system.simEntityAtVehicleSystem.getVehicle2Cargo2SimEntitesMap()[70]
	local shifted = {}
	for k, v in pairs(map) do shifted[k - 1] = v end
	api.engine.system.simEntityAtVehicleSystem.getVehicle2Cargo2SimEntitesMap = function() w.mapCalls = w.mapCalls + 1 return { [70] = shifted } end
	w.modParams = {}
	w.gameTime = w.gameTime + 1
	T.eq(#guiRead(w, 70).fresh.rows, 2)
	CARGO[7] = nil
end)

T.test("GUI read: only the perishables some town demands (vanilla's grain left out); the needs read once in 30 s; unreadable needs leave nothing out", function()
	local w = world()
	aboard(w, { [1] = { 0.9 }, [2] = { 0.9 } })
	-- town 1 demands meat (commercial), town 2 coal; nobody grain
	local needsReads = 0
	local function needs(list) return setmetatable({}, { __index = function(_, k)
		if k == "cargoNeeds" then needsReads = needsReads + 1 return list end
	end }) end
	w.components[1].TOWN = needs({ {}, { { 1, 1.0 } }, {} })
	w.components[2].TOWN = needs({ { { 4, 1.0 } }, {}, {} })
	local t = 1000
	api.util.getApplicationTime = function() return t end
	local s = worker(w)
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	local function read() return s.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { entity = 70 }) end
	local r = read()
	T.eq(#r.fresh.rows, 1); T.eq(r.fresh.rows[1].name, "meat")
	local n = needsReads
	-- within 30 s: the needs are not read again; a town that now demands grain shows after
	w.components[2].TOWN = needs({ { { 4, 1.0 }, { 2, 0.5 } }, {}, {} })
	t = t + 10
	T.eq(#read().fresh.rows, 1); T.eq(needsReads, n)
	t = t + 25
	T.eq(#read().fresh.rows, 2, "grain demanded now")
	-- only grain aboard and nobody demands it: no card, no map read
	local w2 = world()
	aboard(w2, { [2] = { 0.9 } })
	w2.components[1].TOWN = needs({ {}, { { 1, 1.0 } }, {} })
	w2.components[2].TOWN = needs({ {}, {}, {} })
	T.eq(guiRead(w2, 70).fresh, false)
	T.eq(w2.mapCalls, 0)
	-- no town's needs readable: nothing left out, grain shows
	local w3 = world()
	aboard(w3, { [2] = { 0.9 } })
	T.eq(#guiRead(w3, 70).fresh.rows, 1)
	_G.app = nil
	api.gui = nil
end)

T.test("GUI update: a TICK every 2 s", function()
	local w = world()
	local fired = {}
	local t = 1000
	api.util.getApplicationTime = function() return t end
	api.gui = { fireReactEvent = function(n) fired[#fired + 1] = n end }
	local s = worker(w)
	s.guiUpdate(nil, w.state, w.guiState)
	t = t + 1
	s.guiUpdate(nil, w.state, w.guiState)
	t = t + 2
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 2); T.eq(fired[1], card.EV_TICK)
	api.gui = nil
end)

T.test("plugin: res at order 11 (right after base's basics and cargo, 10), the ageing card at 54 (before UI Overhaul's 55)", function()
	T.eq(T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.res@type"), "react-plugin ::VehicleEowExtensionPoint")
	local d = T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.res@data")
	T.eq(d.order, 11)
	T.eq(d.filePath, "hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@AoM_CargoFreshness")
	T.eq(T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.res@data").order, 54)
end)

-- the plugin with the game-like fake builtin and base's parts recorded
local function pluginWorld(withBase)
	local w = world()
	local R = { handlers = {}, mounts = {}, cell = nil }
	R.RegisterPluginRecipe = function(ext, _name, fn) R.ext = ext; R.fn = fn; return fn end
	R.useState = function(init)
		if R.cell == nil then R.cell = { v = init } end
		return { old = function() return R.cell.v end, set = function(_, x) R.cell.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.handlers[name] = fn end
	local B = T.mock.builtin()
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEP" }
	if withBase then
		w.modules["/gui/main/content_card.tl"] = { ContentCard = B.recipe("ContentCard") }
		w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = B.recipe("IconLabelIndicator") }
		w.modules["/gui/entity_window/entity_window_util.tl"] = { ProgressDisplay = B.recipe("ProgressDisplay") }
		w.modules["/gui/entity_window/industry_react_util.tl"] = { IconAndLabelWidget = B.recipe("IconAndLabelWidget") }
	end
	return w, R, B
end

local CARD = { title = "鮮度", note = "町の建物だけ", rows = {
	{ name = "肉", icon = "meat.tga", inZone = 2, total = 2, countTip = "ct",
		bar = { value = 0.8, on = true, text = "80%", tooltip = "bt" }, fare = { label = "+30%", on = true, tooltip = "ft" },
		clock = { text = "あと 4分" } },
	{ name = "野菜", icon = "veg.tga", inZone = 0, total = 3, countTip = "ct",
		bar = { value = 0, on = false, text = "0%", tooltip = "bt" }, fare = { label = "+0%", on = false, tooltip = "ft" },
		clock = { text = "期限切れ（割増なし）", late = true } },
} }

T.test("plugin: the design's rows - booster table, green or grey cells, clock lines, grey note; empty without a card", function()
	local _, R, B = pluginWorld(true)
	local answer = { fresh = CARD }
	local calls = 0
	api.gui = { fireGuiScriptEvent = function(id, name, p) calls = calls + 1; T.eq(id, card.UI_ID); T.eq(name, card.EV_READ); T.eq(p.entity, 70); return answer end }
	T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@AoM_CargoFreshness")
	T.eq(R.ext, "VEP")
	local params = { entityId = 70, ownershipState = "Player", gameCtx = {} }
	local tree = B.tree(R.fn(params))
	T.eq(calls, 0, "no API in the render")
	T.eq(tree.w, "BoxLayout"); T.eq(#(tree.children or {}), 0)
	R.mounts[1]()
	tree = B.tree(R.fn(params))
	T.eq(tree.meta.class, "box-plugin-vertical-space")
	local box = tree.children[1]
	T.eq(box.children[1].layout.children[1].text, "鮮度")
	local rows = box.children[2].extraChildrenPermanent[1].children
	local tbl = rows[1]
	T.eq(tbl.meta.class, "booster-widget")
	T.eq(tbl.layout.w, "TableLayout"); T.eq(table.concat(tbl.layout.columnWeights, ","), "-1,50,-1")
	local trs = tbl.layout.rows
	T.eq(#trs, 4, "a booster row and a clock row per type")
	-- meat: every cell boosted (green)
	local c1 = trs[1].cells
	for _, c in ipairs(c1) do T.eq(c.meta.class, "boosted") end
	local first = c1[1].layout.children[1]
	T.eq(first.w, "IconAndLabelWidget"); T.eq(first.icon, "meat.tga"); T.eq(first.iconTooltip, "肉"); T.eq(first.count, "2/2"); T.eq(first.countTooltip, "ct")
	-- the bar with its text laid over (the tooltip over the text too)
	local holder = c1[2].layout.children[1]
	T.eq(holder.w, "Component"); T.eq(holder.meta.class, "aom-fresh-bar")
	local over = holder.layout
	T.eq(over.w, "FloatingLayout")
	local bar = over.children[1].item
	T.eq(bar.w, "ProgressDisplay"); T.eq(bar.value, 0.8); T.eq(bar.extraValue, 0); T.eq(bar.text, nil); T.eq(bar.tooltip, "bt")
	T.eq(over.children[2].item.text, "80%"); T.eq(over.children[2].item.meta.tooltip, "bt")
	local eff = c1[3].layout.children[1]
	T.eq(eff.w, "IconLabelIndicator"); T.eq(eff.meta.class, "boost-factor-indicator"); T.eq(eff.label, "+30%")
	T.eq(eff.iconPath, "::/gui/entity_window/icons/preference_price.tga")
	-- the clock row: the watch and the text in the bar's column
	local clock = trs[2].cells[2]
	T.eq(clock.meta.class, "aom-fresh-clock")
	T.eq(clock.layout.children[1].path, "::/gui/entity_window/icons/symbol_stop_watch.tga")
	T.eq(clock.layout.children[2].text, "あと 4分"); T.eq(clock.layout.children[2].meta.class, "font-scale-annotation")
	-- vegetables: grey (no boosted cell), the bar's grey extra part, the clock grey
	local c3 = trs[3].cells
	for _, c in ipairs(c3) do T.eq(c.meta.class, "") end
	local vegBar = c3[2].layout.children[1].layout.children[1].item
	T.eq(vegBar.value, 0); T.eq(vegBar.extraValue, 0)
	T.eq(trs[4].cells[2].layout.children[2].meta.class, "font-scale-annotation, aom-note")
	T.eq(trs[4].cells[2].layout.children[1].meta.class, "aom-fresh-watch, aom-note", "the watch grey too")
	T.eq(trs[2].cells[2].layout.children[1].meta.class, "aom-fresh-watch")
	-- the note at the end, grey
	T.eq(rows[2].text, "町の建物だけ"); T.eq(rows[2].meta.class, "font-scale-annotation, aom-note")
	-- nothing aboard: the card goes
	answer = { fresh = false }
	R.handlers[card.EV_TICK]()
	T.eq(#(B.tree(R.fn(params)).children or {}), 0)
	-- an unreadable answer keeps what was shown
	answer = { fresh = CARD }
	R.handlers[card.EV_TICK]()
	answer = nil
	R.handlers[card.EV_TICK]()
	T.eq(#B.tree(R.fn(params)).children, 1)
	-- not the player's vehicle, another vehicle: no card
	T.eq(#(B.tree(R.fn({ entityId = 70, ownershipState = "Other" })).children or {}), 0)
	T.eq(#(B.tree(R.fn({ entityId = 71, ownershipState = "Player" })).children or {}), 0)
	api.gui = nil
end)

-- the rows of a card of one type, built by the plugin's rows() with base's
-- ProgressDisplay recorded; returns the node in the bar's cell
local function barCell(bar)
	local _, _, B = pluginWorld(true)
	local t = T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@_testing")
	local mods = { entity_window_util = { ProgressDisplay = B.recipe("ProgressDisplay") } }
	local out = t.rows(B.b, mods, nil, { title = "x", rows = { { name = "肉", icon = "m.tga", inZone = 1, total = 1, bar = bar, fare = {}, clock = {} } } })
	local tbl = B.tree(out[1])
	return tbl.layout.rows[1].cells[2].layout.children[1]
end

T.test("bar: the tooltip over its text too (base's ProgressDisplay gives it the bars only), the bars as before", function()
	for _, on in ipairs({ true, false }) do
		-- in a Component of AoM's class (card.css.lua sizes it as base's booster bar)
		local holder = barCell({ value = 0.8, on = on, text = "80%", tooltip = "bt" })
		T.eq(holder.w, "Component"); T.eq(holder.meta.class, "aom-fresh-bar")
		local over = holder.layout
		T.eq(over.w, "FloatingLayout")
		T.eq(#over.children, 2)
		local bars, text = over.children[1], over.children[2]
		T.eq(bars.w, "FloatingLayoutChild"); T.eq(bars.v, -1); T.eq(bars.h, -1)
		T.eq(bars.item.w, "ProgressDisplay")
		-- on: base's main bar; off: the extra (grey) one, as before
		T.eq(bars.item.value, on and 0.8 or 0); T.eq(bars.item.extraValue, on and 0 or 0.8)
		T.eq(bars.item.tooltip, "bt"); T.eq(bars.item.text, nil, "the text drawn once, over the bars")
		T.eq(text.w, "FloatingLayoutChild"); T.eq(text.v, 0.5); T.eq(text.h, 0.5)
		T.eq(text.item.w, "TextView"); T.eq(text.item.text, "80%")
		T.eq(text.item.meta.class, "font-scale-annotation"); T.eq(text.item.meta.tooltip, "bt")
	end
end)

T.test("bar: a text only or a tooltip only: base's ProgressDisplay as before", function()
	for _, on in ipairs({ true, false }) do
		local p = barCell({ value = 0.6, on = on, text = "60%" })
		T.eq(p.w, "ProgressDisplay"); T.eq(p.text, "60%"); T.eq(p.tooltip, nil); T.eq(p.meta, nil)
		T.eq(p.value, on and 0.6 or 0); T.eq(p.extraValue, on and 0 or 0.6)
		p = barCell({ value = 0.6, on = on, tooltip = "bt" })
		T.eq(p.w, "ProgressDisplay"); T.eq(p.tooltip, "bt"); T.eq(p.text, nil)
		T.eq(p.value, on and 0.6 or 0); T.eq(p.extraValue, on and 0 or 0.6)
	end
end)

T.test("bar: without base's FloatingLayout, base's ProgressDisplay as before; without ProgressDisplay a plain bar", function()
	local _, _, B = pluginWorld(true)
	local t = T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@_testing")
	local plain = { type = B.b.type }
	for _, k in ipairs({ "Component", "BoxLayout", "ProgressBar", "TextView", "ImageView", "Row", "TableLayout" }) do plain[k] = B.b[k] end
	local c = { title = "x", rows = { { name = "肉", icon = "m.tga", bar = { value = 0.8, on = true, text = "80%", tooltip = "bt" }, fare = {}, clock = {} } } }
	local mods = { entity_window_util = { ProgressDisplay = B.recipe("ProgressDisplay") } }
	local p = B.tree(t.rows(plain, mods, nil, c)[1]).layout.rows[1].cells[2].layout.children[1]
	T.eq(p.w, "ProgressDisplay"); T.eq(p.text, "80%"); T.eq(p.tooltip, "bt"); T.eq(p.value, 0.8); T.eq(p.extraValue, 0)
	p = B.tree(t.rows(B.b, {}, nil, c)[1]).layout.rows[1].cells[2].layout.children[1]
	T.eq(p.w, "ProgressBar"); T.eq(p.value, 0.8); T.eq(p.meta.tooltip, "bt"); T.eq(p.meta.class, "font-scale-annotation")
end)

T.test("plugin without base's parts: plain icon, count, bar and label; odd answers do not raise", function()
	local _, R, B = pluginWorld(false)
	local answer = { fresh = CARD }
	api.gui = { fireGuiScriptEvent = function() return answer end }
	T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@AoM_CargoFreshness")
	local params = { entityId = 70 }
	R.fn(params)
	R.mounts[1]()
	local tree = B.tree(R.fn(params))
	T.eq(tree.w, "BoxLayout")
	for _, a in ipairs({ { fresh = { title = "x", rows = { 5, { bar = 3 } } } }, { fresh = { title = "x" } }, { fresh = 7 }, 7 }) do
		answer = a
		R.handlers[card.EV_TICK]()
		T.eq(B.tree(R.fn(params)).w, "BoxLayout")
	end
	api.gui = nil
end)

T.test("css: the watch at 16 beside its text, the grey note by base's NeutralLight", function()
	local rules = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/cargo_freshness/card.css.lua", "t", env))()
	env.data()
	T.eq(rules["!aom-fresh-clock ImageView!aom-fresh-watch"].size[1], 16)
	T.near(rules["TextView!aom-note"].color[1], 0xb3 / 255, 1e-9)
	T.near(rules["!aom-fresh-clock ImageView!aom-note"].color[1], 0xb3 / 255, 1e-9)
	-- the bar with its text laid over: sized and padded as base's booster bar
	T.eq(table.concat(rules["!booster-widget R::Component!aom-fresh-bar"].size, ","), "-1,-1")
	T.eq(table.concat(rules["!booster-widget !aom-fresh-bar TextView"].padding, ","), "0,8,0,0")
end)
