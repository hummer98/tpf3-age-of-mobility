-- price_index: the price index and the wage index on the money. Fares and
-- freight x the price index, the buildings' year table = the price index
-- (preRunFn), a monthly surcharge of nominal x (index - 1) on track / road
-- / signal upkeep and vehicle maintenance read from vanilla's finance table
-- in the GUI, vehicle purchase prices and running costs written into the
-- models as nominal x index, and a fixed crew cost per vehicle x the wage
-- index.
local T = ...

local f = T.feature("price_index")
local P = require "hummer_age_of_mobility::/core/price_index.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"
local ledger = require "hummer_age_of_mobility::/features/price_index/ledger.lua"

local PAX = "SimEntityAtVehicleSystem"
local FREIGHT = "TransportVehicleSystem"
local LEDGER = "price_index.ledger"
local CARRY_OVER = "price_index.carry_over"
local FIXED = 60000

-- journal enums as numbers, the carriers' enum another set of numbers (the
-- code must map them by name)
local J = {
	Type = { LOAN = 0, INTEREST = 1, CONSTRUCTION = 2, ACQUISITION = 3, MAINTENANCE = 4, INCOME = 5, OTHER = 6, SUBSIDY = 7 },
	Maintenance = { VEHICLE = 0, INFRASTRUCTURE = 1, OTHER = 2, VEHICLE_MAINTENANCE = 3 },
	Construction = { STREET = 0, TRACK = 1, SIGNAL = 2, STATION = 3, DEPOT = 4, BULLDOZER = 5, WAREHOUSE = 6, OTHER = 7 },
	Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, OTHER = 3, AIR = 4, WATER = 5 },
}
local CARRIER_ENUM = { ROAD = 10, RAIL = 11, TRAM = 12, OTHER = 13, AIR = 14, WATER = 15 }

-- the game time of a day (30 a month) of a calendar month, the two months
-- in step as they are at calendar speed 1
local function clockAt(month, day)
	local ms = math.floor(api.util.getDefaultYearDuration() / 12)
	return month * ms + (day - 1) * ms / 30
end

-- a world with the journal, the finance table and the calendar.
-- w.finance = { header = {...}, rows = { [carrierNumber] = { { key, {values} } } } }
-- w.keys[key] = { type, maintenance, construction }; w.date = { year, month }
local function world()
	local w = T.mock.world()
	P._resetForTests()
	w.year = 1900
	w.date = { year = 1900, month = 1 }
	-- the game time goes with the date unless a test sets one
	w.gameTime = nil
	setmetatable(w, { __index = function(_, k)
		return k == "gameTime" and clockAt(w.date.year * 12 + w.date.month - 1, w.date.day or 10) or nil
	end })
	w.keys = {}
	w.finance = { header = T.mock.userdata({ "1897", "1898", "1899", "1900" }), rows = {} }
	w.tableCalls = 0
	api.type.JournalEntry = {
		Type = J.Type, Maintenance = J.Maintenance, Construction = J.Construction, Carrier = J.Carrier,
		new = function() return { category = {} } end,
	}
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.type.ChartConfig = { new = function() return {} end }
	api.cmd.makeJournalBookAssetCmd = function(player, entry, pos)
		return { kind = "journal", player = player, entry = entry, pos = pos }
	end
	-- day: past the read day (the 8th) unless a test sets one
	api.engine.util.getCalendarDate = function(_t) return { year = w.date.year, month = w.date.month, day = w.date.day or 10 } end
	api.engine.util.finance = {
		computeFinanceTable = function(player, config)
			w.tableCalls = w.tableCalls + 1
			if w.financeFails then error("std::exception") end
			T.eq(player, 99); T.eq(config.count, ledger.COLUMNS)
			T.eq(config.interval, api.util.getDefaultYearDuration() * 1000, "one column for everything")
			return {
				header = w.finance.header,
				foreach_transport = function(_self, fn, carrier)
					for _, r in ipairs(w.finance.rows[carrier] or {}) do fn(r[1], T.mock.userdata(r[2])) end
				end,
				unfoldKey = function(_self, key) return w.keys[key] end,
			}
		end,
	}
	api.util.getApplicationTime = function() return w.appTime end
	w.appTime = 100
	w.modParams = {}
	return w
end

-- finance row keys used below
local K_TRACK, K_STREET, K_RUN, K_STATION, K_VMAINT = 1, 2, 3, 4, 5
local K_BUY, K_BUILD_TRACK, K_SUBSIDY, K_SIGNAL, K_INCOME = 6, 7, 8, 9, 10
local function keys(w)
	w.keys[K_TRACK] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.TRACK }
	w.keys[K_STREET] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STREET }
	w.keys[K_RUN] = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE, J.Construction.OTHER }
	w.keys[K_VMAINT] = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE_MAINTENANCE, J.Construction.OTHER }
	-- not billed: stations follow the year table
	w.keys[K_STATION] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STATION }
	-- never billed: purchases and construction (their prices follow the
	-- index in the resources, D-20261116-54/55), subsidies and income are
	-- not costs
	w.keys[K_BUY] = { J.Type.ACQUISITION, J.Maintenance.OTHER, J.Construction.OTHER }
	w.keys[K_BUILD_TRACK] = { J.Type.CONSTRUCTION, J.Maintenance.OTHER, J.Construction.TRACK }
	w.keys[K_SUBSIDY] = { J.Type.SUBSIDY, J.Maintenance.OTHER, J.Construction.OTHER }
	-- billed: signal upkeep (D-20261116-55)
	w.keys[K_SIGNAL] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.SIGNAL }
	w.keys[K_INCOME] = { J.Type.INCOME, J.Maintenance.VEHICLE, J.Construction.TRACK }
end

-- a snapshot as the GUI sends it, each with the next number, read on the
-- 10th
local snaps = 0
local function snap(month, year, total, vehicles, read)
	snaps = snaps + 1
	return { n = snaps, month = month, year = year, at = clockAt(month, 10), read = read ~= false, total = total or {}, vehicles = vehicles or {} }
end

-- bill.compute with the crew of the months between the two
local function compute(prev, now, booked, priceIndex, wageIndex, fixed, crewFactor)
	return bill.compute(prev, now, booked, priceIndex, wageIndex, fixed, crewFactor, now.month - prev.month)
end

local function slice(w) return w.state.data and w.state.data.f and w.state.data.f.price_index end

local function journal(w)
	local out = {}
	for _, c in ipairs(w.sent) do if c.kind == "journal" then out[#out + 1] = c end end
	return out
end

------------------------------------------------------------------------
-- settings and load time
------------------------------------------------------------------------

T.test("options: on by default, fixed cost 60,000 a year", function()
	local o = T.options({ f }, {}).price_index
	T.eq(o.enabled, true)
	T.eq(o.fixed_cost, FIXED)
	T.eq(T.options({ f }, { price_index__fixed_cost = 1 }).price_index.fixed_cost, 0)
end)

T.test("preRunFn: the buildings' year table becomes the price index", function()
	local _w = world()
	local cfg = { costs = {}, treeCostYearMultipliers = { [1900] = 1.0, [1920] = 1.5, [2020] = 6.0 } }
	local ran, failed = T.dispatch.runPreRun({ f }, T.options({ f }, {}), cfg, { [P.SETTING_KEY] = 3 })
	T.eq(ran, 1); T.eq(#failed, 0)
	local t = cfg.treeCostYearMultipliers
	T.eq(t[1900], 1); T.eq(t[1850], 1)
	T.near(t[1920], 1.015 ^ 20, 1e-12)
	T.near(t[2020], 1.015 ^ 120, 1e-9)
	T.truthy(t[1934] ~= nil, "an entry every year (the engine takes the last one at or before the year)")
end)

-- D-20261117-05: the setting's level sets the buildings' table as it sets
-- the rest
T.test("preRunFn: the year table follows the inflation level (none flat, very high faster)", function()
	local function table_(level)
		local _w = world()
		local cfg = { costs = {}, treeCostYearMultipliers = { [1900] = 1.0 } }
		T.dispatch.runPreRun({ f }, T.options({ f }, {}), cfg, { [P.SETTING_KEY] = level })
		return cfg.treeCostYearMultipliers, _w
	end
	local none = table_(1)
	T.eq(none[1920], 1); T.eq(none[2046], 1)
	local vh, w = table_(5)
	T.near(vh[1920], 1.021 ^ 20, 1e-12)
	T.truthy(w.logsWith("2.1% a year, inflation setting level 5") == 1, "the log names the level and rate")
	local unread = table_(nil)
	T.near(unread[1920], 1.015 ^ 20, 1e-12)
end)

T.test("preRunFn: off leaves vanilla's table alone (through mod.script)", function()
	local w = world()
	local cfg = { costs = {}, treeCostYearMultipliers = { [1900] = 1.0, [1920] = 1.5 } }
	T.modScript().preRunFn({}, {}, { [""] = {}, hummer_age_of_mobility = { price_index = 1 } }, cfg)
	T.eq(cfg.treeCostYearMultipliers[1920], 1.5)
	T.eq(cfg.treeCostYearMultipliers[1934], nil)
	-- on: written, one line in the log
	T.modScript().preRunFn({}, {}, { [""] = {}, hummer_age_of_mobility = {} }, cfg)
	T.near(cfg.treeCostYearMultipliers[1920], 1.015 ^ 20, 1e-12)
	T.eq(w.logsWith("price_index: building year table = price index"), 1)
end)

------------------------------------------------------------------------
-- fares
------------------------------------------------------------------------

local function fareEvent(s, w, id, rides)
	return s.handleEvent(nil, w.state, "", id, "OnCalcTicketPrice", rides)
end

T.test("fares: city_flat_fare's multiplier carries the price index", function()
	local w = world()
	w.year = 2020
	api.util.getDefaultYearDuration = function() return 12e6 end
	w.gameTime = 10e6 + 1
	local s = T.worker({ "city_flat_fare", "price_index" }, w)
	-- a ride far over the minimum distance: vanilla's price x the index
	local r = fareEvent(s, w, PAX, { { vehicleEntity = 1, lineEntity = 2, simEntity = 3, basePrice = 5 * 5000, distance = 5000 } })
	T.near(r[1], 1.015 ^ 120, 1e-9)
	T.eq(r[0], nil, "price_index does not add its own on top")
	-- price_index off: the index is 1, nothing to answer for a long ride
	w.modParams = { price_index = 1 }
	s = T.worker({ "city_flat_fare", "price_index" }, w)
	T.eq(fareEvent(s, w, PAX, { { vehicleEntity = 1, lineEntity = 2, simEntity = 4, basePrice = 5 * 5000, distance = 5000 } }), nil)
end)

T.test("fares: freight, and passengers while city_flat_fare is off, get { [0] = index }", function()
	local w = world()
	w.year = 2020
	local s = T.worker({ "price_index" }, w)
	T.near(fareEvent(s, w, FREIGHT, {})[0], 1.015 ^ 120, 1e-9)
	-- city_flat_fare not in this script: price_index answers the passengers
	T.near(fareEvent(s, w, PAX, {})[0], 1.015 ^ 120, 1e-9)
	T.eq(fareEvent(s, w, "SomethingElse", {}), nil)
	-- 1900: index 1, nothing to answer
	w.year = 1900
	T.eq(fareEvent(s, w, FREIGHT, {}), nil)
	-- with city_flat_fare on, freight only
	w.year = 1950
	s = T.worker({ "city_flat_fare", "price_index" }, w)
	api.util.getDefaultYearDuration = function() return 12e6 end
	T.near(fareEvent(s, w, FREIGHT, {})[0], 1.015 ^ 50, 1e-9)
	-- no state read for a fare: the event is frequent
	T.eq(slice(w), nil)
end)

------------------------------------------------------------------------
-- the bill (pure)
------------------------------------------------------------------------

T.test("bill: surcharge = nominal x (index - 1), zero in 1900", function()
	local prev = snap(100, 1934, { ["RAIL.track"] = -1000, ["ROAD.street"] = -200, ["ROAD.vehicle"] = -5000 })
	local now = snap(101, 1934, { ["RAIL.track"] = -3000, ["ROAD.street"] = -500, ["ROAD.vehicle"] = -9000 })
	local P34 = P.priceAt(1934)
	local r = compute(prev, now, {}, P34, 1, 0)
	T.eq(r.nominal.track, 2000); T.eq(r.nominal.street, 300); T.eq(r.nominal.vehicle, 4000)
	-- the running costs are read but not surcharged (D-20261124-05: their
	-- index is in the models' runningCosts)
	T.eq(r.surcharge, bill.round(2000 * (P34 - 1)) + bill.round(300 * (P34 - 1)))
	local byKey = {}
	for _, c in ipairs(r.charges) do byKey[c.carrier .. "." .. c.kind] = c.amount end
	T.eq(byKey["RAIL.track"], -bill.round(2000 * (P34 - 1)), "a cost: negative")
	T.eq(byKey["ROAD.street"], -bill.round(300 * (P34 - 1)))
	T.eq(byKey["ROAD.vehicle"], nil, "no running cost surcharge")
	-- 1900: index 1, nothing
	local r0 = compute(prev, now, {}, 1, 1, 0)
	T.eq(r0.surcharge, 0); T.eq(#r0.charges, 0)
	T.eq(r0.nominal.track, 2000)
end)

T.test("bill: the mod's own bookings are taken out; refunds are not scaled", function()
	local prev = snap(100, 1950, { ["RAIL.track"] = -1000 })
	-- -3000 spent in the rows, of which -500 was our own surcharge
	local now = snap(101, 1950, { ["RAIL.track"] = -4000 })
	local r = compute(prev, now, { ["RAIL.track"] = -500 }, 2, 1, 0)
	T.eq(r.nominal.track, 2500)
	T.eq(r.surcharge, 2500)
	-- a month with more refund than cost: nothing
	local r2 = compute(prev, snap(101, 1950, { ["RAIL.track"] = -500 }), {}, 2, 1, 0)
	T.eq(r2.nominal.track, 0); T.eq(#r2.charges, 0)
end)

T.test("bill: a key's change is its total's; one missing from a table had nothing in it", function()
	T.eq(bill.delta({ a = -11000 }, { a = -12300 }, "a"), -1300)
	T.eq(bill.delta({}, { a = -300 }, "a"), -300)
	T.eq(bill.delta({ a = -300 }, {}, "a"), 300, "no cost: a refund, never billed")
	T.eq(bill.delta(nil, nil, "a"), 0)
	T.eq(bill.delta({ a = 0 / 0 }, { a = "x" }, "a"), 0)
end)

T.test("bill: without a table before, or one now, no surcharge; without months, no crew", function()
	local a = snap(100, 1934, { ["RAIL.track"] = -1000 })
	local b = snap(101, 1934, { ["RAIL.track"] = -3000 }, { RAIL = 1 })
	local first = bill.compute(nil, b, {}, 2, 2, FIXED, nil, 1)
	T.eq(first.read, false); T.eq(first.surcharge, 0); T.eq(first.income, nil); T.eq(first.fixed, FIXED / 12 * 2)
	local unread = bill.compute(a, snap(101, 1934, {}, { RAIL = 1 }, false), {}, 2, 2, FIXED, nil, 1)
	T.eq(unread.read, false); T.eq(unread.surcharge, 0); T.eq(unread.fixed, FIXED / 12 * 2)
	local between = bill.compute(a, b, {}, 2, 2, FIXED, nil, 0)
	T.eq(between.read, true); T.eq(between.surcharge, 2000); T.eq(between.fixed, 0); T.eq(#between.charges, 1)
	T.eq(bill.compute(a, b, {}, 2, 2, FIXED).fixed, 0, "no months given")
end)

T.test("bill: fixed cost per vehicle x wage index x the carrier's crew factor, by the count only", function()
	local W = P.wageAt(1980)
	local cf = P.crewFactor
	local one = compute(snap(100, 1980), snap(101, 1980, {}, { RAIL = 1 }), {}, 1, W, FIXED, cf)
	T.eq(one.fixed, bill.round(FIXED / 12 * W))
	T.eq(one.vehicles, 1)
	local bus = compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED, cf)
	T.eq(bus.fixed, bill.round(FIXED / 12 * W * 0.4), "a bus or truck: x0.4 (D-20261216-17)")
	local tram = compute(snap(100, 1980), snap(101, 1980, {}, { TRAM = 1 }), {}, 1, W, FIXED, cf)
	T.eq(tram.fixed, bill.round(FIXED / 12 * W * 0.7), "a tram: x0.7 (D-20261216-17)")
	local ten = compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 4, RAIL = 6 }), {}, 1, W, FIXED, cf)
	T.eq(ten.vehicles, 10)
	T.eq(ten.fixed, bill.round(4 * FIXED / 12 * W * 0.4) + bill.round(6 * FIXED / 12 * W))
	T.near(ten.fixed, 7.6 * one.fixed, 2)
	-- in the running cost row of each carrier
	local rows = {}
	for _, c in ipairs(ten.charges) do rows[c.carrier] = c end
	T.eq(rows.RAIL.kind, "vehicle"); T.eq(rows.RAIL.amount, -bill.round(6 * FIXED / 12 * W))
	T.eq(rows.ROAD.kind, "vehicle"); T.eq(rows.ROAD.amount, -bill.round(4 * FIXED / 12 * W * 0.4))
	-- months between snapshots, at most MAX_MONTHS
	local three = compute(snap(100, 1980), snap(103, 1980, {}, { RAIL = 1 }), {}, 1, W, FIXED, cf)
	T.eq(three.months, 3); T.eq(three.fixed, bill.round(FIXED / 12 * W * 3))
	T.eq(compute(snap(100, 1980), snap(200, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED, cf).months, bill.MAX_MONTHS)
	-- no fixed cost set: none
	T.eq(compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 5 }), {}, 1, W, 0, cf).fixed, 0)
	-- the table not read: no surcharge, the fixed cost all the same
	local unread = compute(snap(100, 1980, { ["RAIL.track"] = -1 }),
		snap(101, 1980, { ["RAIL.track"] = -9999 }, { RAIL = 1 }, false), {}, 3, W, FIXED, cf)
	T.eq(unread.surcharge, 0); T.eq(unread.fixed, one.fixed)
	-- no factor handed in (bill.lua requires nothing): every carrier x1
	T.eq(compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED).fixed, one.fixed)
end)

-- U2 (D-20261216-17): the crew by carrier, ROAD x0.4, TRAM x0.7, the rest
-- as before
T.test("crew U2: fixedBy / vehiclesBy per carrier, ROAD x0.4, TRAM x0.7, the others the formula from before", function()
	local cf = P.crewFactor
	local V = { ROAD = 4, RAIL = 3, TRAM = 2, WATER = 1, AIR = 1, OTHER = 1 }
	local r = compute(snap(100, 1950), snap(101, 1950, {}, V), {}, 1, 1.5, FIXED, cf)
	T.eq(r.fixedBy.ROAD, 12000)
	T.eq(r.fixedBy.RAIL, 22500)
	T.eq(r.fixedBy.TRAM, 10500)
	T.eq(r.fixedBy.WATER, 7500); T.eq(r.fixedBy.AIR, 7500); T.eq(r.fixedBy.OTHER, 7500)
	T.eq(r.fixed, 12000 + 22500 + 10500 + 3 * 7500)
	T.eq(r.vehicles, 12)
	for c, n in pairs(V) do T.eq(r.vehiclesBy[c], n, c) end
	-- ROAD 4, TRAM 2, RAIL 3: round((4 x 0.4 + 2 x 0.7 + 3 x 1) x a month)
	-- over 1 and 3 months, each carrier at its own factor, the parts
	-- adding up to the whole (each part rounded once: +-1 a part)
	for _, case in ipairs({ { 1, 1.5 }, { 3, P.wageAt(1987) }, { 2, 4.123456 } }) do
		local months, W = case[1], case[2]
		local x = compute(snap(100, 1950), snap(100 + months, 1950, {}, { ROAD = 4, TRAM = 2, RAIL = 3 }), {}, 1, W, FIXED, cf)
		local perMonth = FIXED / 12 * W
		T.near(x.fixed, bill.round((4 * 0.4 + 2 * 0.7 + 3 * 1) * perMonth * months), 2, "months " .. months)
		T.eq(x.fixedBy.ROAD, bill.round(4 * perMonth * months * 0.4), "ROAD months " .. months)
		T.eq(x.fixedBy.TRAM, bill.round(2 * perMonth * months * 0.7), "TRAM months " .. months)
		T.eq(x.fixedBy.RAIL, bill.round(3 * perMonth * months), "RAIL months " .. months)
		T.eq(x.fixedBy.ROAD + x.fixedBy.TRAM + x.fixedBy.RAIL, x.fixed)
	end
	-- the formula before the change, written out by hand: every carrier
	-- but ROAD and TRAM bills exactly what it billed
	local function before(n, W, months) return bill.round(n * FIXED / 12 * W * months) end
	for _, case in ipairs({ { 3, 1.5, 1 }, { 7, P.wageAt(1987), 2 }, { 1, P.wageAt(1923), 3 }, { 13, 4.123456, 12 } }) do
		local n, W, months = case[1], case[2], case[3]
		local vv = {}
		for _, c in ipairs(bill.CARRIERS) do vv[c] = n end
		local x = compute(snap(100, 1950), snap(100 + months, 1950, {}, vv), {}, 1, W, FIXED, cf)
		for _, c in ipairs({ "RAIL", "WATER", "AIR", "OTHER" }) do
			T.eq(x.fixedBy[c], before(n, W, months), c .. " n " .. n .. " months " .. months)
		end
		T.eq(x.fixedBy.ROAD, bill.round(n * FIXED / 12 * W * months * 0.4), "ROAD n " .. n)
		T.eq(x.fixedBy.TRAM, bill.round(n * FIXED / 12 * W * months * 0.7), "TRAM n " .. n)
	end
	-- three months: still x0.4 and x0.7 (5 buses = 2 trains, 10 trams = 7 trains)
	local three = compute(snap(100, 1950), snap(103, 1950, {}, { ROAD = 5, RAIL = 2, TRAM = 10 }), {}, 1, 1.5, FIXED, cf)
	T.eq(three.fixedBy.ROAD, three.fixedBy.RAIL)
	T.eq(three.fixedBy.TRAM * 2, three.fixedBy.RAIL * 7)
	-- a carrier without vehicles: not in the tables
	T.eq(three.fixedBy.WATER, nil); T.eq(three.vehiclesBy.WATER, nil)
	-- no fixed cost: all 0 (the vehicles still counted)
	local none = compute(snap(100, 1950), snap(101, 1950, {}, V), {}, 1, 1.5, 0, cf)
	T.eq(none.fixed, 0)
	for _, c in ipairs(bill.CARRIERS) do T.eq(none.fixedBy[c] or 0, 0, c) end
	T.eq(none.vehicles, 12)
end)

-- U3: a tram's crew in ROAD's row as before, the two amounts apart
T.test("crew U3: TRAM aliased to ROAD: two crew charges in ROAD's row, ROAD's at x0.4, TRAM's at x0.7", function()
	local cf = P.crewFactor
	local prev = { month = 100, year = 1990, read = true, total = {} }
	local now = { month = 101, year = 1990, read = true, alias = { TRAM = "ROAD" }, total = {}, vehicles = { ROAD = 3, TRAM = 2 } }
	local res = compute(prev, now, {}, 1, 1, 1200, cf)
	local crew = {}
	for _, c in ipairs(res.charges) do
		if c.fixed then
			T.eq(c.carrier, "ROAD"); T.eq(c.kind, "vehicle"); T.eq(c.fixed, true)
			crew[#crew + 1] = c.amount
		end
	end
	T.eq(#crew, 2)
	T.eq(res.fixedBy.ROAD, 120); T.eq(res.fixedBy.TRAM, 140)
	T.eq(crew[1] + crew[2], -(res.fixedBy.ROAD + res.fixedBy.TRAM))
	T.eq(crew[1], -120, "ROAD's first (bill.CARRIERS' order)"); T.eq(crew[2], -140)
end)

------------------------------------------------------------------------
-- the GUI's ledger
------------------------------------------------------------------------

T.test("ledger: track / road upkeep and running costs per carrier, summed since the company began", function()
	local w = world()
	keys(w)
	w.finance.header = T.mock.userdata({ "1900 - 2400" })
	w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { -703 } }, { K_STATION, { -9 } }, { K_RUN, { -110 } } }
	w.finance.rows[J.Carrier.ROAD] = { { K_STREET, { -15 } }, { K_VMAINT, { -18 } } }
	local total, why = ledger.readTable()
	T.eq(why, nil)
	T.eq(total["RAIL.track"], -703)
	T.eq(total["RAIL.vehicle"], -110)
	T.eq(total["ROAD.street"], -15)
	T.eq(total["ROAD.vmaint"], -18)
	T.eq(total["RAIL.station"], nil)
	local n = 0
	for _ in pairs(total) do n = n + 1 end
	T.eq(n, 4, "stations are not billed (the year table has them)")
	-- unfoldKey handing back userdata: read by index all the same
	w.keys[K_TRACK] = T.mock.userdata(w.keys[K_TRACK])
	T.eq(ledger.readTable()["RAIL.track"], -703)
	-- more columns than one, whatever their header says: all of them; a kind
	-- in two rows: both
	w.finance.header = T.mock.userdata({ "1/53 - 6/53", "", "1954 - 1955" })
	w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { -1, -2, -300 } }, { K_TRACK, { 0, 0, -40 } }, { K_RUN, { 0, -5 } } }
	total = ledger.readTable()
	T.eq(total["RAIL.track"], -343); T.eq(total["RAIL.vehicle"], -5)
	-- beyond 32 bits
	w.finance.rows[J.Carrier.RAIL] = { { K_INCOME, { 3000000001 } } }
	T.eq(ledger.readTable()["RAIL.income"], 3000000001)
	T.truthy(1461000 * ledger.WIDE_YEARS < 2 ^ 31, "the column's width inside 32 bits")
	-- a table without a column: not read (as "nothing so far" it would make
	-- the next one a bill of the whole history)
	w.finance.header = T.mock.userdata({})
	local none, why2 = ledger.readTable()
	T.eq(none, nil); T.eq(why2, "the finance table has no column")
	-- the table raising, the year unreadable
	w.financeFails = true
	local none2, why3 = ledger.readTable()
	T.eq(none2, nil); T.truthy(why3:find("std::exception", 1, true), why3)
	api.util.getDefaultYearDuration = function() error("no") end
	local none3, why4 = ledger.readTable()
	T.eq(none3, nil); T.eq(why4, "the year's length cannot be read")
end)

T.test("ledger: vehicles counted per carrier, whatever their capacity", function()
	local w = world()
	w.add(501, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.ROAD, capacity = 16 })
	w.add(502, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.ROAD, capacity = 120 })
	w.add(503, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.RAIL, capacity = 800 })
	w.add(504, "TRANSPORT_VEHICLE", { carrier = 99 })
	local v = ledger.vehicles()
	T.eq(v.ROAD, 2); T.eq(v.RAIL, 1); T.eq(v.WATER, nil)
	-- none
	local w2 = world()
	T.eq(next(ledger.vehicles()), nil)
	T.truthy(w2 ~= nil)
end)

local function guiScript(w, names)
	return T.worker(names or { "price_index" }, w)
end

T.test("GUI: one snapshot a month, sent to the game script, again only after a while", function()
	local w = world()
	keys(w)
	w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { 0, 0, 0, -100 } } }
	local s = guiScript(w)
	s.guiUpdate(nil, w.state, w.guiState)
	local events = {}
	for _, c in ipairs(w.sent) do if c.kind == "event" then events[#events + 1] = c end end
	T.eq(#events, 1)
	T.eq(events[1].name, LEDGER)
	T.eq(events[1].id, "hummer_age_of_mobility")
	T.eq(events[1].p.month, 1900 * 12); T.eq(events[1].p.year, 1900); T.eq(events[1].p.read, true)
	T.eq(events[1].p.total["RAIL.track"], -100)
	-- the game script has not taken it yet: not sent again within the wait
	w.appTime = w.appTime + 5
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	w.appTime = w.appTime + 40
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 2)
	-- taken: nothing more this month
	s.handleEvent(nil, w.state, "", "hummer_age_of_mobility", LEDGER, w.sent[2].p)
	T.eq(slice(w).snap.month, 1900 * 12); T.eq(slice(w).seq, 1); T.eq(slice(w).crewMonth, 1900 * 12)
	w.appTime = w.appTime + 100
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 2)
	-- the next month: a new snapshot
	w.date = { year = 1900, month = 2 }
	w.appTime = w.appTime + 3
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 3); T.eq(w.sent[3].p.month, 1900 * 12 + 1); T.eq(w.sent[3].p.n, 2)
	-- every frame does not read: within LOOK_SECONDS nothing at all
	local calls = w.tableCalls
	w.date = { year = 1900, month = 3 }
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.tableCalls, calls)
end)

T.test("GUI: a snapshot not taken yet: another month sends anew at once, the same month waits", function()
	local w = world()
	keys(w)
	local s = guiScript(w)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	w.appTime = w.appTime + 3
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1, "the same month: within the wait")
	w.date = { year = 1900, month = 2 }
	w.appTime = w.appTime + 3
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 2, "another month: no wait")
	T.eq(w.sent[2].p.month, 1900 * 12 + 1); T.eq(w.sent[2].p.n, 1, "the number still not taken")
end)

T.test("GUI: a build's surcharge waiting to be sent does not hold the read, a bill's entry does", function()
	local function sends(kind)
		local w = world()
		keys(w)
		w.state.data = { f = { price_index = { pending = { { carrier = "RAIL", kind = kind, amount = -5 } } } }, v = { price_index = 1 } }
		guiScript(w).guiUpdate(nil, w.state, w.guiState)
		return #w.sent
	end
	T.eq(sends(bill.BUILD_TRACK), 1); T.eq(sends(bill.BUILD_STREET), 1)
	T.eq(sends("track"), 0); T.eq(sends("vehicle"), 0)
end)

T.test("GUI: a slow read of the table (perf's clock) logs one line, a quick one none", function()
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local function run(stepUs)
		local w = world()
		keys(w)
		w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { 0, 0, 0, -100 } } }
		local us = 0
		-- every read of perf's clock moves it on; the GUI's clock stands
		perf._setClock(function() us = us + stepUs; return us end)
		local ok, err = pcall(function() guiScript(w).guiUpdate(nil, w.state, w.guiState) end)
		perf._setClock(nil)
		if not ok then error(err, 0) end
		T.eq(#w.sent, 1, "the snapshot sent")
		return w.logsWith("price_index: ledger read ms")
	end
	T.eq(run(10000), 0, "10 ms: no line")
	T.eq(run(60000), 1, "60 ms: one line")
end)

------------------------------------------------------------------------
-- the game script: ledger in, journal out
------------------------------------------------------------------------

local function ledgerEvent(s, w, p)
	return s.handleEvent(nil, w.state, "", "hummer_age_of_mobility", LEDGER, p)
end

T.test("game script: starting point, then the month's bill booked from update, own bookings taken out next month", function()
	local w = world()
	local y = 1950
	local P50, W50 = P.priceAt(y), P.wageAt(y)
	local m0 = y * 12
	-- each call a new worker: the state carries everything
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.track"] = -1000 }, { RAIL = 2 }))
	T.eq(slice(w).snap.month, m0)
	T.eq(slice(w).pending, nil, "a starting point bills nothing")
	T.eq(w.logsWith("ledger 1950-01: starting point"), 1)
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.track"] = -3000 }, { RAIL = 2 }))
	local pend = slice(w).pending
	T.eq(#pend, 2)
	local surcharge = bill.round(2000 * (P50 - 1))
	local fixed = bill.round(2 * FIXED / 12 * W50)
	T.eq(w.logsWith("bill 1950-01..1950-02"), 1)
	T.eq(#journal(w), 0, "nothing sent from handleEvent")
	-- update books it
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.eq(#j, 2)
	T.eq(j[1].entry.amount, -surcharge)
	T.eq(j[1].entry.category.type, J.Type.MAINTENANCE)
	T.eq(j[1].entry.category.maintenance, J.Maintenance.INFRASTRUCTURE)
	T.eq(j[1].entry.category.construction, J.Construction.TRACK)
	T.eq(j[1].entry.category.carrier, J.Carrier.RAIL)
	T.eq(j[1].entry.time, -1)
	T.eq(j[1].player, 99)
	T.eq(j[2].entry.amount, -fixed)
	T.eq(j[2].entry.category.maintenance, J.Maintenance.VEHICLE)
	T.eq(j[2].entry.category.carrier, J.Carrier.RAIL)
	T.eq(slice(w).pending, nil)
	local log = slice(w).bookedLog
	T.eq(#log, 2)
	T.eq(log[1].key, "RAIL.track"); T.eq(log[1].amount, -surcharge)
	T.eq(log[2].key, "RAIL.vehicle"); T.eq(log[2].amount, -fixed)
	-- booked once only
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 2)
	-- next month: the rows hold vanilla's 2000 more plus our surcharge
	local third = snap(m0 + 2, y, { ["RAIL.track"] = -3000 - 2000 - surcharge }, { RAIL = 2 })
	ledgerEvent(guiScript(w), w, third)
	T.eq(slice(w).last.track, 2000, "our own entry is not billed again")
	T.eq(#slice(w).bookedLog, 0, "taken out: the log starts again")
	-- the same number again (a resend): ignored, also with another month
	for _, m in ipairs({ m0 + 2, m0 + 3 }) do
		local again = snap(m, y, {}, { RAIL = 50 })
		again.n = third.n
		ledgerEvent(guiScript(w), w, again)
		T.eq(#slice(w).pending, 2)
		T.eq(slice(w).last.track, 2000)
	end
end)

-- U4 (D-20261216-09, factors D-20261216-17): the crew by carrier in the bill line, the telemetry's
-- numbers and the read-only readout
T.test("crew U4: the bill line, month_summary and readout().last_bill carry the crew by carrier", function()
	local w = world()
	local y = 1950
	local m0 = y * 12
	local W = P.wageAt(y)
	api.util.getDefaultYearDuration = function() return 12e6 end
	local V = { ROAD = 4, RAIL = 3, TRAM = 2 }
	local function at(sn, month) sn.at, sn.day = month * 1e6, 9; return sn end
	ledgerEvent(guiScript(w), w, at(snap(m0, y, {}, V), m0))
	ledgerEvent(guiScript(w), w, at(snap(m0 + 1, y, {}, V), m0 + 1))
	local line
	for _, l in ipairs(w.logs) do if l:find("bill 1950-01..1950-02", 1, true) then line = l end end
	T.truthy(line, "bill line")
	T.truthy(line:find("fixed: 9 vehicles (ROAD 4 x 0.4, RAIL 3 x 1, TRAM 2 x 0.7) = 6 vehicle-equivalents x 60,000 a year x "
		.. string.format("%.3f", W) .. " x 1 month(s)", 1, true), line)
	local v = slice(w).month_summary.v
	T.eq(v.fixed_road, bill.round(4 * FIXED / 12 * W * 0.4))
	T.eq(v.fixed_rail, bill.round(3 * FIXED / 12 * W))
	T.eq(v.fixed_tram, bill.round(2 * FIXED / 12 * W * 0.7))
	T.eq(v.vehicles_road, 4); T.eq(v.vehicles_rail, 3); T.eq(v.vehicles_tram, 2)
	T.eq(v.fixed_water, nil, "a carrier without vehicles: no key"); T.eq(v.vehicles_water, nil)
	T.eq(v.crew_factor_road, 0.4); T.eq(v.crew_factor_tram, 0.7)
	T.eq(v.fixed_road + v.fixed_rail + v.fixed_tram, v.fixed)
	T.eq(v.vehicles, 9)
	-- what E2 needs to work the formula out: the months and the setting
	T.eq(v.months, 1); T.eq(v.fixed_cost, FIXED)
	T.truthy(line:find("= " .. string.format("%s", (tostring(v.fixed):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))), 1, true), line)
	for k, x in pairs(v) do T.eq(type(x), "number", k) end
	-- the readout for eval: the same numbers, nothing written
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 700 end }
	w.add(700, "GAME_SCRIPT", { state = w.state:get() })
	local lb = require("hummer_age_of_mobility::/features/price_index/catalogue_price.lua").readout().last_bill
	T.truthy(lb, "last_bill")
	for _, k in ipairs({ "fixed", "vehicles", "fixed_road", "fixed_rail", "fixed_tram", "vehicles_road", "vehicles_rail",
		"vehicles_tram", "crew_factor_road", "crew_factor_tram", "months", "fixed_cost", "wage" }) do
		T.eq(lb[k], v[k], k)
	end
end)

T.test("month summary: the bill line's numbers in the state for the telemetry, keyed by the bill's start", function()
	local w = world()
	local y = 1980
	local m0 = y * 12
	-- the snapshot's game time: the summary's month is the game month of it
	-- (12e6 ms a year here: 1e6 a month), the ledger's calendar keys go to
	-- cal_month / cal_to_month; here the game time counts from year 0, so
	-- the two agree
	api.util.getDefaultYearDuration = function() return 12e6 end
	-- read on the 8th, then the 9th (the first look after the 8th): from / to must not swap
	local reads = 0
	local function at(sn, month) reads = reads + 1; sn.at, sn.day = month * 1e6 + 7 * 1e6 / 30, reads == 1 and 8 or 9; return sn end
	ledgerEvent(guiScript(w), w, at(snap(m0, y, { ["RAIL.income"] = 100000 }, { RAIL = 1 }), m0))
	-- a starting point bills nothing and leaves no summary
	T.eq(slice(w).month_summary, nil)
	ledgerEvent(guiScript(w), w, at(snap(m0 + 1, y, { ["RAIL.income"] = 300000,
		["RAIL.track"] = -10000 }, { RAIL = 1 }), m0 + 1))
	local last, ms = slice(w).last, slice(w).month_summary
	T.eq(ms.month, m0)
	local v = ms.v
	T.eq(v.cal_month, m0); T.eq(v.cal_to_month, m0 + 1); T.eq(v.to_month, nil)
	T.eq(v.surcharge, last.surcharge); T.eq(v.fixed, last.fixed); T.eq(v.income, 200000); T.eq(last.income, 200000)
	T.eq(v.price, last.price); T.eq(v.wage, last.wage); T.eq(v.vehicles, last.vehicles); T.eq(v.track, last.track)
	-- the first bill after a starting point is part of a month (s.last.partial)
	T.eq(v.partial, 1); T.eq(last.partial, true)
	-- the income the bill read, by carrier, and when (the same numbers as
	-- the line's "income: total ... = RAIL ..." and "tables read on day")
	T.eq(v.income_rail, 200000); T.eq(v.income_road, nil, "a carrier without income: no key")
	T.eq(v.read_day_from, 8); T.eq(v.read_day_to, 9)
	T.eq(v.read_at_from, m0 * 1e6 + 7 * 1e6 / 30); T.eq(v.read_at_to, (m0 + 1) * 1e6 + 7 * 1e6 / 30)
	for k, x in pairs(v) do T.eq(type(x), "number", k) end
	-- the next bill is a whole one
	ledgerEvent(guiScript(w), w, at(snap(m0 + 2, y, { ["RAIL.income"] = 400000,
		["RAIL.track"] = -20000 }, { RAIL = 1 }), m0 + 2))
	T.eq(slice(w).month_summary.month, m0 + 1)
	T.eq(slice(w).month_summary.v.partial, 0)
	T.eq(slice(w).month_summary.v.income, 100000)
	-- the game month comes from the game time, not the calendar key: a game
	-- whose time does not count from year 0 still gets its own month
	local w3 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	local function at3(sn, gm) sn.at = gm * 1e6 + 1; return sn end
	ledgerEvent(guiScript(w3), w3, at3(snap(m0, y, {}, { RAIL = 1 }), 5))
	ledgerEvent(guiScript(w3), w3, at3(snap(m0 + 1, y, {}, { RAIL = 1 }), 6))
	T.eq(slice(w3).month_summary.month, 5); T.eq(slice(w3).month_summary.v.cal_month, m0)
	-- a table not read: no income key, partial 1
	local w2 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	ledgerEvent(guiScript(w2), w2, at(snap(m0, y, {}, { RAIL = 1 }), m0))
	ledgerEvent(guiScript(w2), w2, at(snap(m0 + 1, y, {}, { RAIL = 1 }, false), m0 + 1))
	T.eq(slice(w2).month_summary.v.income, nil)
	T.eq(slice(w2).month_summary.v.partial, 1)
	-- a snapshot without its time cannot be told a month: nothing billed
	local w4 = world()
	local timeless = snap(m0, y, {}, { RAIL = 1 })
	timeless.at = nil
	ledgerEvent(guiScript(w4), w4, timeless)
	T.eq(slice(w4).month_summary, nil); T.eq(slice(w4).seq, nil)
	T.eq(w4.logsWith("ledger snapshot unusable"), 1)
end)

T.test("month summary: bills in one calendar month and over several: the game's months beside the calendar's", function()
	local w = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	local y = 1980
	local m0 = y * 12
	local function at(gm, day, sn) sn.at, sn.day = gm * 1e6, day; return sn end
	ledgerEvent(guiScript(w), w, at(5.3, 8, snap(m0, y, { ["RAIL.track"] = -1000, ["RAIL.income"] = 10 }, { RAIL = 1 })))
	-- the calendar slow: the same month
	ledgerEvent(guiScript(w), w, at(6.3, 16, snap(m0, y, { ["RAIL.track"] = -3000, ["RAIL.income"] = 110 }, { RAIL = 1 })))
	local ms = slice(w).month_summary
	T.eq(ms.month, 5); T.eq(ms.v.track, 2000); T.eq(ms.v.months, 1); T.eq(ms.v.fixed_rail, bill.round(FIXED / 12 * P.wageAt(y)))
	T.eq(ms.v.cal_month, m0); T.eq(ms.v.cal_to_month, m0)
	T.eq(ms.v.game_month, 5); T.eq(ms.v.game_to_month, 6)
	T.eq(w.logsWith("price_index: bill 1980-01: price index"), 1, "the month named once")
	T.eq(w.logsWith("| 1 month(s) of the game's clock (5..6)"), 1)
	-- the calendar fast: months of it left out; this bill two months late
	ledgerEvent(guiScript(w), w, at(8.4, 9, snap(m0 + 11, y, { ["RAIL.track"] = -8000, ["RAIL.income"] = 1110 }, { RAIL = 1 })))
	ms = slice(w).month_summary
	T.eq(ms.month, 6); T.eq(ms.v.track, 5000); T.eq(ms.v.income, 1000); T.eq(ms.v.months, 2)
	T.eq(ms.v.cal_month, m0); T.eq(ms.v.cal_to_month, m0 + 11)
	T.eq(ms.v.game_month, 6); T.eq(ms.v.game_to_month, 8)
	T.eq(w.logsWith("price_index: bill 1980-01..1980-12: price index"), 1)
	for k, x in pairs(ms.v) do T.eq(type(x), "number", k) end
	-- another in a month billed already (the GUI sends none): nothing
	local n = #slice(w).pending
	ledgerEvent(guiScript(w), w, at(8.9, 30, snap(m0 + 11, y, { ["RAIL.track"] = -9000 }, { RAIL = 1 })))
	T.eq(#slice(w).pending, n); T.eq(slice(w).billedTo, 8); T.eq(slice(w).month_summary.v.track, 5000)
end)

T.test("game script: 1900 bills no surcharge, only the crew", function()
	local w = world()
	local m0 = 1900 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1900, { ["ROAD.street"] = -100 }, { ROAD = 3 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1900, { ["ROAD.street"] = -900 }, { ROAD = 3 }))
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.eq(#j, 1)
	-- three buses or trucks: x0.4 of the crew each (D-20261216-17)
	T.eq(j[1].entry.amount, -bill.round(3 * FIXED / 12 * 0.4))
	T.eq(slice(w).last.surcharge, 0)
end)

T.test("game script: no bookings between a build's pre and post (the mark expires)", function()
	local w = world()
	local m0 = 1960 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1960, {}, { ROAD = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1960, {}, { ROAD = 1 }))
	guiScript(w).handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", {})
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0)
	guiScript(w).handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", {})
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 1)
	-- a pre without its post: held 30 real seconds, then sent, however
	-- many workers update in between
	local realTime = os.time
	local clock = 1000
	os.time = function() return clock end
	local ok, err = pcall(function()
		ledgerEvent(guiScript(w), w, snap(m0 + 2, 1960, {}, { ROAD = 1 }))
		guiScript(w).handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", {})
		for _ = 1, 50 do guiScript(w).update(nil, w.state, 1) end
		clock = 1029
		guiScript(w).update(nil, w.state, 1)
		T.eq(#journal(w), 1)
		clock = 1030
		guiScript(w).update(nil, w.state, 1)
		T.eq(#journal(w), 2)
		-- one worker looks once a second
		ledgerEvent(guiScript(w), w, snap(m0 + 3, 1960, {}, { ROAD = 1 }))
		local s = guiScript(w)
		clock = 2000
		s.update(nil, w.state, 1)
		T.eq(#journal(w), 3)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	T.eq(w.logsWith("pre event came without its post"), 1)
end)

T.test("game script: a table not read keeps the old base, the upkeep comes with the next read", function()
	local w = world()
	local y = 1980
	local m0 = y * 12
	local P80 = P.priceAt(y)
	w.modParams = { price_index__fixed_cost = 1 }
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.track"] = -1000 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, {}, {}, false))
	T.eq(slice(w).pending, nil)
	T.eq(slice(w).crewMonth, m0 + 1); T.eq(slice(w).snap.month, m0)
	T.eq(slice(w).snap.total["RAIL.track"], -1000)
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["RAIL.track"] = -5000 }))
	T.eq(slice(w).pending[1].amount, -bill.round(4000 * (P80 - 1)))
end)

T.test("game script: an unreadable state takes nothing (the GUI sends again)", function()
	local w = world()
	w.state.get = function() error("unreadable") end
	ledgerEvent(guiScript(w), w, snap(100, 1950, {}, { ROAD = 1 }))
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0)
end)

T.test("off: no fares, no ledger, no bookings, no snapshot", function()
	local w = world()
	w.year = 2020
	w.modParams = { price_index = 1 }
	local s = guiScript(w)
	T.eq(fareEvent(s, w, FREIGHT, {}), nil)
	ledgerEvent(s, w, snap(100, 2020, {}, { ROAD = 5 }))
	ledgerEvent(s, w, snap(101, 2020, {}, { ROAD = 5 }))
	s.update(nil, w.state, 1)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 0)
	T.eq(slice(w), nil)
end)

T.test("onDisable: what was not sent goes, billing starts afresh", function()
	local w = world()
	-- an update while on: the core then knows it was on
	guiScript(w).update(nil, w.state, 1)
	ledgerEvent(guiScript(w), w, snap(100, 1950, {}, { ROAD = 1 }))
	ledgerEvent(guiScript(w), w, snap(101, 1950, {}, { ROAD = 1 }))
	T.eq(#slice(w).pending, 1)
	w.modParams = { price_index = 1 }
	guiScript(w).update(nil, w.state, 1)
	T.eq(slice(w).pending, nil)
	T.eq(slice(w).snap, nil)
	T.eq(#journal(w), 0)
end)

T.test("game script: a year change bills December's rest and January at the old year's index", function()
	local w = world()
	local dec, jan = 1950 * 12 + 11, 1951 * 12
	ledgerEvent(guiScript(w), w, snap(dec, 1950, { ["ROAD.street"] = -20000 }))
	ledgerEvent(guiScript(w), w, snap(jan, 1951, { ["ROAD.street"] = -21300 }, { ROAD = 1 }))
	local last = slice(w).last
	T.eq(last.street, 1300)
	T.eq(last.price, P.priceAt(1950)); T.eq(last.wage, P.wageAt(1950))
	T.eq(slice(w).snap.year, 1951)
	ledgerEvent(guiScript(w), w, snap(jan + 1, 1951, { ["ROAD.street"] = -22000 }, { ROAD = 1 }))
	T.eq(slice(w).last.street, 700); T.eq(slice(w).last.price, P.priceAt(1951))
end)

T.test("game script: the crew at the wages of the calendar year at the bill before, whatever the date", function()
	local w = world()
	local dec, jan = 1950 * 12 + 11, 1951 * 12
	local function on(day, sn) sn.day = day; return sn end
	ledgerEvent(guiScript(w), w, on(8, snap(dec, 1950, { ["ROAD.street"] = -20000 }, { RAIL = 1 })))
	-- 3 January (the calendar at another speed): December's year for both
	ledgerEvent(guiScript(w), w, on(3, snap(jan, 1951, { ["ROAD.street"] = -21000 }, { RAIL = 1 })))
	T.eq(slice(w).last.price, P.priceAt(1950)); T.eq(slice(w).last.street, 1000)
	T.eq(slice(w).last.fixed, bill.round(FIXED / 12 * P.wageAt(1950))); T.eq(slice(w).last.wage, P.wageAt(1950))
	T.eq(slice(w).crewMonth, jan)
	T.eq(w.logsWith("bill 1950-12..1951-01"), 1)
	ledgerEvent(guiScript(w), w, on(8, snap(jan + 1, 1951, { ["ROAD.street"] = -21500 }, { RAIL = 1 })))
	T.eq(slice(w).last.fixed, bill.round(FIXED / 12 * P.wageAt(1951))); T.eq(slice(w).last.wage, P.wageAt(1951))
	T.eq(slice(w).last.price, P.priceAt(1951)); T.eq(slice(w).last.street, 500)
	-- a clock gone back: a starting point, nothing billed
	local pending = #slice(w).pending
	ledgerEvent(guiScript(w), w, on(8, snap(dec, 1950, { ["ROAD.street"] = -20000 }, { RAIL = 1 })))
	T.eq(#slice(w).pending, pending); T.eq(slice(w).crewMonth, dec); T.eq(slice(w).snap.start, true)
	T.eq(w.logsWith("ledger 1950-12: starting point"), 2)
end)

T.test("game script: the game time gone back within a month: a starting point, nothing billed against the later table", function()
	local w = world()
	local m0 = 1950 * 12
	local function at(ms, sn) sn.at, sn.day = ms, 8; return sn end
	ledgerEvent(guiScript(w), w, at(900000, snap(m0, 1950, { ["RAIL.track"] = -1000 }, { RAIL = 1 })))
	ledgerEvent(guiScript(w), w, at(500000, snap(m0, 1950, { ["RAIL.track"] = -9000 }, { RAIL = 1 })))
	T.eq(slice(w).pending, nil); T.eq(slice(w).last, nil)
	T.eq(slice(w).snap.start, true); T.eq(slice(w).snap.at, 500000); T.eq(slice(w).crewMonth, m0)
	T.eq(w.logsWith("ledger 1950-01: starting point"), 2)
	-- counted from there on
	ledgerEvent(guiScript(w), w, at(620000, snap(m0 + 1, 1950, { ["RAIL.track"] = -9700 }, { RAIL = 1 })))
	T.eq(slice(w).last.track, 700)
end)

-- for measuring the late economy (decision 2026-11-16: measure first):
-- the month's revenue and the mod's bill against it, in the bill line
T.test("income: the month's revenue per carrier and the bill's share of it in the log", function()
	-- bill.compute: the change of the revenue rows, also across a year
	local prev = snap(12 * 1980 + 4, 1980, { ["RAIL.income"] = 50000, ["ROAD.income"] = 10000 })
	local now = snap(12 * 1980 + 5, 1980, { ["RAIL.income"] = 80000, ["ROAD.income"] = 20000,
		["RAIL.track"] = -1000 }, { ROAD = 1 })
	local r = compute(prev, now, {}, 2, 1, 12000)
	T.eq(r.income.total, 40000); T.eq(r.income.RAIL, 30000); T.eq(r.income.ROAD, 10000)
	T.eq(r.income.AIR, nil)
	-- revenue is never billed
	for _, c in ipairs(r.charges) do T.truthy(c.kind ~= bill.INCOME, c.kind) end
	T.eq(r.surcharge, 1000)
	-- a table not read: no income
	T.eq(compute(prev, snap(12 * 1980 + 5, 1980, {}, {}, false), {}, 2, 1, 0).income, nil)
	-- the log line
	local w = world()
	local y = 1980
	local m0 = y * 12
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.income"] = 100000, ["ROAD.income"] = 0 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.income"] = 300000, ["ROAD.income"] = 100000,
		["RAIL.track"] = -10000 }, { RAIL = 1 }))
	local last = slice(w).last
	T.eq(last.income, 300000)
	local line
	for _, l in ipairs(w.logs) do if l:find("bill 1980-01..1980-02", 1, true) then line = l end end
	T.truthy(line, "bill line")
	T.truthy(line:find("income: total 300,000 = ROAD 100,000, RAIL 200,000", 1, true), line)
	T.truthy(line:find(string.format("surcharge/income %.1f%%", 100 * last.surcharge / 300000), 1, true), line)
	T.truthy(line:find(string.format("fixed/income %.1f%%", 100 * last.fixed / 300000), 1, true), line)
	-- a table not read: said so, no shares
	local w2 = world()
	ledgerEvent(guiScript(w2), w2, snap(m0, y, {}, { RAIL = 1 }))
	ledgerEvent(guiScript(w2), w2, snap(m0 + 1, y, {}, { RAIL = 1 }, false))
	T.eq(w2.logsWith("income: table not read"), 1)
	T.eq(slice(w2).last.income, nil)
	-- no revenue: no share to divide by
	local w3 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	ledgerEvent(guiScript(w3), w3, snap(m0, y, { ["RAIL.income"] = 0 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.income"] = 0 }, { RAIL = 1 }))
	T.eq(w3.logsWith("income: total 0 (passengers and cargo together"), 1)
	T.eq(w3.logsWith("surcharge/income -, fixed/income -"), 1)
end)

T.test("game script: the crew is taken out of its row next month; no maintenance surcharge", function()
	local w = world()
	local y = 1990
	local m0 = y * 12
	local P90, W90 = P.priceAt(y), P.wageAt(y)
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.vehicle"] = -1000, ["RAIL.vmaint"] = -100 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.vehicle"] = -2000, ["RAIL.vmaint"] = -300 }, { RAIL = 1 }))
	T.eq(slice(w).last.vmaint, 200)
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	local sum = { vehicle = 0, vmaint = 0 }
	for _, c in ipairs(j) do
		if c.entry.category.maintenance == J.Maintenance.VEHICLE_MAINTENANCE then sum.vmaint = sum.vmaint + c.entry.amount
		else sum.vehicle = sum.vehicle + c.entry.amount end
	end
	-- no maintenance surcharge: vanilla works it out from the running
	-- costs, which hold the index (bill.BILL_VMAINT)
	T.eq(sum.vmaint, 0)
	-- the running cost row: the crew only (no running cost surcharge,
	-- D-20261124-05)
	T.eq(sum.vehicle, -bill.round(FIXED / 12 * W90))
	-- next month vanilla spent nothing: the rows only grew by our entries
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["RAIL.vehicle"] = -2000 + sum.vehicle, ["RAIL.vmaint"] = -300 + sum.vmaint }, { RAIL = 1 }))
	T.eq(slice(w).last.vehicle, 0)
	T.eq(slice(w).last.vmaint, 0)
end)

T.test("game script: entries are told by the snapshot they went out after, not by the clocks", function()
	local w = world()
	local y = 1970
	local m0 = y * 12
	local P70 = P.priceAt(y)
	w.modParams = { price_index__fixed_cost = 1 }
	-- the GUI's snapshot times are small, the game script's clock far ahead
	-- (the old comparison of the two left every entry out of the table)
	local function at(p, t) p.at = t; return p end
	w.gameTime = 5000000
	ledgerEvent(guiScript(w), w, at(snap(m0, y, { ["RAIL.track"] = -1000 }), 130))
	ledgerEvent(guiScript(w), w, at(snap(m0 + 1, y, { ["RAIL.track"] = -2000 }), 230))
	guiScript(w).update(nil, w.state, 1)
	local first = -bill.round(1000 * (P70 - 1))
	T.eq(journal(w)[1].entry.amount, first)
	T.eq(slice(w).bookedLog[1].n, slice(w).seq, "tagged with the snapshot it went out after")
	ledgerEvent(guiScript(w), w, at(snap(m0 + 2, y, { ["RAIL.track"] = -3000 + first }), 330))
	T.eq(slice(w).last.track, 1000, "our entry taken out although its game time is far past the snapshot's")
	T.eq(#slice(w).bookedLog, 0)
	-- an entry held back (a build) past the next snapshot is tagged with
	-- that one: not taken out of its table, taken out of the one after
	local second = -bill.round(1000 * (P70 - 1))
	ledgerEvent(guiScript(w), w, at(snap(m0 + 3, y, { ["RAIL.track"] = -4000 + first }), 430))
	T.eq(slice(w).last.track, 1000)
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 3, "the held surcharge and this month's")
	T.eq(journal(w)[2].entry.amount, second); T.eq(journal(w)[3].entry.amount, second)
	T.eq(slice(w).bookedLog[1].n, slice(w).seq); T.eq(slice(w).bookedLog[2].n, slice(w).seq)
	ledgerEvent(guiScript(w), w, at(snap(m0 + 4, y, { ["RAIL.track"] = -5000 + first + 2 * second }), 530))
	T.eq(slice(w).last.track, 1000)
end)

T.test("game script: an unusable snapshot is logged once per save", function()
	local w = world()
	ledgerEvent(guiScript(w), w, "x")
	ledgerEvent(guiScript(w), w, { year = 1950 })
	T.eq(w.logsWith("ledger snapshot unusable"), 1)
	T.eq(slice(w).snap, nil)
end)

T.test("preRunFn through mod.script: no mod params found, nothing applied", function()
	local w = world()
	local cfg = { costs = {}, treeCostYearMultipliers = { [1920] = 1.5 } }
	T.modScript().preRunFn({}, {}, nil, cfg)
	T.eq(cfg.treeCostYearMultipliers[1920], 1.5)
	T.eq(w.logsWith("no mod params among the arguments"), 1)
end)

T.test("ledger: no calendar date, no snapshot", function()
	local w = world()
	api.engine.util.getCalendarDate = function() error("no date") end
	T.eq(ledger.date(), nil)
	guiScript(w).guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 0)
end)

T.test("purchases, construction, subsidies and income are never billed", function()
	local w = world()
	keys(w)
	w.year = 2020
	w.date = { year = 2020, month = 1 }
	w.finance.header = T.mock.userdata({ "2017", "2018", "2019", "2020" })
	local function rows(v)
		w.finance.rows[J.Carrier.RAIL] = {
			{ K_BUY, { 0, 0, 0, -v } }, { K_BUILD_TRACK, { 0, 0, 0, -v } },
			{ K_SUBSIDY, { 0, 0, 0, v } }, { K_INCOME, { 0, 0, 0, v } },
		}
	end
	rows(1000)
	local total = ledger.readTable()
	-- only the revenue, and that for the log (bill.INCOME, never billed)
	T.eq(total["RAIL.income"], 1000)
	total["RAIL.income"] = nil
	T.eq(next(total), nil, "none of the others is read")
	-- through the whole path: two months with big purchases, nothing billed
	local s = guiScript(w)
	s.guiUpdate(nil, w.state, w.guiState)
	ledgerEvent(s, w, w.sent[#w.sent].p)
	rows(5000000)
	w.date = { year = 2020, month = 2 }
	w.appTime = w.appTime + 10
	s.guiUpdate(nil, w.state, w.guiState)
	ledgerEvent(s, w, w.sent[#w.sent].p)
	T.eq(slice(w).last.surcharge, 0)
	T.eq(slice(w).last.income, 5000000 - 1000, "the revenue is told")
	T.eq(slice(w).pending, nil)
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0)
	-- the kinds billed: no purchase, construction or subsidy among them
	for _, k in ipairs(bill.KINDS) do
		T.truthy(k == "track" or k == "street" or k == "vehicle" or k == "vmaint" or k == "signal", "billed kind " .. k)
	end
end)

T.test("signals: their upkeep is read and billed in the signal row (D-20261116-55)", function()
	T.eq(bill.BILL_SIGNALS, true)
	local found = false
	for _, k in ipairs(bill.KINDS) do if k == "signal" then found = true end end
	T.truthy(found, "signal among the kinds")
	local w = world()
	keys(w)
	w.year = 1950
	w.date = { year = 1950, month = 1 }
	w.finance.header = T.mock.userdata({ "1947", "1948", "1949", "1950" })
	w.modParams = { price_index__fixed_cost = 1 }
	w.finance.rows[J.Carrier.RAIL] = { { K_SIGNAL, { 0, 0, 0, -1000 } } }
	T.eq(ledger.readTable()["RAIL.signal"], -1000)
	local s = guiScript(w)
	s.guiUpdate(nil, w.state, w.guiState)
	ledgerEvent(s, w, w.sent[#w.sent].p)
	w.finance.rows[J.Carrier.RAIL] = { { K_SIGNAL, { 0, 0, 0, -4000 } } }
	w.date = { year = 1950, month = 2 }
	w.appTime = w.appTime + 10
	s.guiUpdate(nil, w.state, w.guiState)
	ledgerEvent(s, w, w.sent[#w.sent].p)
	T.eq(slice(w).last.signal, 3000)
	T.eq(w.logsWith("signal 3,000"), 1)
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -bill.round(3000 * (P.priceAt(1950) - 1)))
	T.eq(j[1].entry.category.maintenance, J.Maintenance.INFRASTRUCTURE)
	T.eq(j[1].entry.category.construction, J.Construction.SIGNAL)
	T.eq(j[1].entry.category.carrier, J.Carrier.RAIL)
end)

------------------------------------------------------------------------
-- vehicle purchase prices (D-20261116-54)
------------------------------------------------------------------------

local VP = require "hummer_age_of_mobility::/features/price_index/catalogue_price.lua"
local MARKER = "hummer_age_of_mobility::/core/aom_load_marker.res"

-- the model resources of one load, shared by every worker as in the game
-- (one per process). list: { { name, metadata, visible = false? } }. Every
-- cost field written is counted in rep.writes.
local function modelRep(w, list)
	local rep = { writes = 0 }
	local store, names, visible = {}, {}, {}
	for i, m in ipairs(list) do
		local md = {}
		for k, v in pairs(m[2] or {}) do md[k] = v end
		if md.cost then
			local raw = {}
			for k, v in pairs(md.cost) do raw[k] = v end
			md.cost = setmetatable({}, {
				__index = raw,
				__newindex = function(_, k, v) rep.writes = rep.writes + 1; raw[k] = v end,
			})
		end
		-- the running costs (D-20261124-05) counted alike
		if md.maintenance then
			local raw = {}
			for k, v in pairs(md.maintenance) do raw[k] = v end
			md.maintenance = setmetatable({}, {
				__index = raw,
				__newindex = function(_, k, v) rep.writes = rep.writes + 1; raw[k] = v end,
			})
		end
		-- ids from 10 on: a position in a list is not an id
		store[9 + i], names[9 + i], visible[9 + i] = { metadata = md }, m[1], m.visible ~= false
	end
	rep.get = function(id)
		if not store[id] then error("no model " .. tostring(id)) end
		return store[id]
	end
	rep.getName = function(id) return names[id] end
	rep.getAll = function(includeInvisible)
		local out = {}
		for id, n in pairs(names) do if includeInvisible or visible[id] then out[id] = n end end
		return out
	end
	rep.cost = function(id) return store[id].metadata.cost end
	rep.maint = function(id) return store[id].metadata.maintenance end
	api.res.modelRep = rep
	return rep
end

local TV = { transportVehicle = {} }
local function vehicle(price, priceScale) return { transportVehicle = TV, cost = { price = price, priceScale = priceScale } } end
-- ids 10.. in this order
local function fleet()
	return {
		{ "vehicle/bus/american_post_coach.mdl", vehicle(48441) },
		{ "vehicle/train/derived.mdl", vehicle(-1, 1.5) },
		{ "vehicle/train/derived_noscale.mdl", vehicle(-1) },
		{ "vehicle/free.mdl", vehicle(0) },
		{ "vehicle/odd.mdl", vehicle(-5) },
		-- a building with a price: not a vehicle, not touched
		{ "building/house.mdl", { cost = { price = 1000 } } },
		{ "tree/oak.mdl", {} },
		{ "vehicle/hidden.mdl", vehicle(30000), visible = false },
	}
end

local function vpWorld(year, stamp)
	local w = world()
	w.year = year
	w.genericRep({ { MARKER, { status = "applied", stamp = stamp or "load-1" } } })
	return w, modelRep(w, fleet())
end

local function prices(rep)
	return { coach = rep.cost(10).price, scale = rep.cost(11).priceScale, noscale = rep.cost(12).priceScale,
		derivedPrice = rep.cost(11).price, free = rep.cost(13).price, odd = rep.cost(14).price,
		house = rep.cost(15).price, hidden = rep.cost(17).price }
end

local function round(v) return math.floor(v + 0.5) end

T.test("vehicle prices: nominal and target arithmetic, the nominal read back exactly", function()
	T.eq(VP.nominalOf({ price = 48441 }, 1).value, 48441)
	T.eq(VP.nominalOf({ price = -1, priceScale = 2 }, 1).field, "priceScale")
	T.eq(VP.nominalOf({ price = -1 }, 4).value, 0.25)
	T.eq(VP.nominalOf({ price = 0 }, 1), nil)
	T.eq(VP.nominalOf({ price = -5 }, 1), nil)
	T.eq(VP.nominalOf({}, 1), nil)
	T.eq(VP.nominalOf(nil, 1), nil)
	T.eq(VP.nominalOf({ price = 100 }, 0).value, 100, "a bad factor counts as 1")
	-- every written price gives its nominal back, whatever the year
	for _, n in ipairs({ 1, 7, 261, 48441, 135111, 9999999 }) do
		for _, y in ipairs({ 1901, 1950, 2000, 2020, 2150 }) do
			local Py = P.priceAt(y)
			local v = VP.target(VP.SPEC.vehicle, { field = "price", value = n }, Py)
			T.eq(VP.nominalOf({ price = v }, Py).value, n, n .. " in " .. y)
		end
	end
end)

T.test("vehicle prices: 1900 stays nominal, nothing written", function()
	local w, rep = vpWorld(1900)
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(prices(rep).coach, 48441)
	T.eq(slice(w).prices.vehicle.factor, 1)
	T.eq(slice(w).prices.vehicle.stamp, "load-1")
	T.eq(w.logsWith("catalogue prices 1900: price index 1.000, prices nominal"), 1)
	-- other workers: no second line, no write
	for _ = 1, 5 do guiScript(w).update(nil, w.state, 1) end
	T.eq(rep.writes, 0)
	T.eq(w.logsWith("catalogue prices 1900"), 1)
end)

T.test("vehicle prices: 2000 is nominal x 1.015^100, priceScale for price -1, others untouched", function()
	local w, rep = vpWorld(2000)
	local P2000 = 1.015 ^ 100
	guiScript(w).update(nil, w.state, 1)
	local p = prices(rep)
	T.eq(p.coach, round(48441 * P2000))
	T.near(p.scale, 1.5 * P2000, 1e-9)
	T.near(p.noscale, P2000, 1e-9)
	T.eq(p.derivedPrice, -1, "the engine still derives it")
	T.eq(p.free, 0); T.eq(p.odd, -5)
	T.eq(p.house, 1000, "not a vehicle")
	T.eq(p.hidden, round(30000 * P2000), "invisible models count")
	T.near(slice(w).prices.vehicle.factor, P2000, 1e-12)
	T.eq(slice(w).prices.vehicle.year, 2000)
	T.eq(w.logsWith("catalogue prices 2000 (after load): price index 4.432"), 1)
	T.eq(w.logsWith("vehicle models 6: 4 written (2 by priceScale), 2 left"), 1)
	T.eq(w.logsWith("e.g. vehicle/bus/american_post_coach.mdl price 48,441 -> 214,693"), 1)
end)

T.test("vehicle prices: never twice, however many workers and calls", function()
	local w, rep = vpWorld(2000)
	local P2000 = 1.015 ^ 100
	guiScript(w).update(nil, w.state, 1)
	local writes = rep.writes
	for _ = 1, 10 do guiScript(w).update(nil, w.state, 1) end
	-- the same worker again, later
	local realTime = os.time
	local clock = 5000
	os.time = function() return clock end
	local ok, err = pcall(function()
		local s = guiScript(w)
		for i = 1, 30 do clock = 5000 + i; s.update(nil, w.state, 1) end
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	T.eq(rep.writes, writes, "no write after the first")
	T.eq(prices(rep).coach, round(48441 * P2000))
	T.eq(w.logsWith("catalogue prices 2000"), 1)
end)

T.test("vehicle prices: within the year nothing changes, a new year writes nominal x the new index", function()
	local w, rep = vpWorld(1950)
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 50))
	local writes = rep.writes
	-- later in 1950 (the game time moves, the year does not)
	w.gameTime = w.gameTime + 100000
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, writes)
	w.year = 1951
	guiScript(w).update(nil, w.state, 1)
	-- from the nominal, not 1950's price x 1.015
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 51))
	T.near(prices(rep).scale, 1.5 * 1.015 ^ 51, 1e-9)
	T.eq(prices(rep).hidden, round(30000 * 1.015 ^ 51))
	T.eq(w.logsWith("catalogue prices 1951 (from 2.105)"), 1)
	-- many years on, back and forth: always nominal x index
	for _, y in ipairs({ 1990, 2040, 1960, 2100 }) do
		w.year = y
		guiScript(w).update(nil, w.state, 1)
		T.eq(prices(rep).coach, round(48441 * P.priceAt(y)), "year " .. y)
		T.eq(prices(rep).hidden, round(30000 * P.priceAt(y)), "year " .. y)
	end
end)

T.test("vehicle prices: after a reload the nominal resources are scaled from the nominal again", function()
	local w, rep = vpWorld(2000, "load-1")
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	-- the save is loaded again: the resources as in the files, a new stamp,
	-- the state (from the save) still says load-1 x 4.43
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	rep = modelRep(w, fleet())
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100), "not 4.43 x 4.43, not / 4.43")
	T.eq(slice(w).prices.vehicle.stamp, "load-2")
	T.eq(w.logsWith("catalogue prices 2000 (after load)"), 2)
	-- reloaded in 1900 from a later save is not a case; a save of 1900 after
	-- one of 2000: nominal, recorded, nothing written
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-3" } } })
	rep = modelRep(w, fleet())
	w.year = 1900
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(slice(w).prices.vehicle.factor, 1)
end)

T.test("vehicle prices: a worker that lives on into the next load finds the new stamp", function()
	local w, rep = vpWorld(2000, "load-1")
	local realTime = os.time
	local clock = 1000
	os.time = function() return clock end
	local ok, err = pcall(function()
		local s = guiScript(w)
		s.update(nil, w.state, 1)
		w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
		rep = modelRep(w, fleet())
		clock = 1005
		s.update(nil, w.state, 1)
		T.eq(rep.writes, 0, "trusted for a while")
		clock = 1011
		s.update(nil, w.state, 1)
		T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("vehicle prices: CAP_YEAR caps them like the other money", function()
	local w, rep = vpWorld(2000)
	P.CAP_YEAR = 1950
	local ok, err = pcall(function()
		guiScript(w).update(nil, w.state, 1)
		T.eq(prices(rep).coach, round(48441 * 1.015 ^ 50))
	end)
	P.CAP_YEAR = nil
	if not ok then error(err, 0) end
end)

T.test("vehicle prices: off writes nothing", function()
	local w, rep = vpWorld(2000)
	w.modParams = { price_index = 1 }
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(slice(w), nil)
end)

T.test("vehicle prices: switched off and on again in the same load, not scaled twice", function()
	local w, rep = vpWorld(2000)
	guiScript(w).update(nil, w.state, 1)
	w.modParams = { price_index = 1 }
	guiScript(w).update(nil, w.state, 1)
	T.truthy(slice(w).prices.vehicle ~= nil, "onDisable keeps what the resources carry")
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100), "not written back while off")
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100), "off: the new year writes nothing")
	w.modParams = {}
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 101))
end)

T.test("vehicle prices: no load stamp, an unreadable state or no model list write nothing", function()
	-- the marker as the file has it (postRunFn never wrote): no stamp
	local w, rep = vpWorld(2000)
	w.genericRep({ { MARKER, { status = "none" } } })
	local s = guiScript(w)
	s.update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(w.logsWith("catalogue prices: the load marker has no stamp"), 1)
	-- no genericRep at all
	api.res.genericRep = nil
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	-- an unreadable state: nothing written that could not be recorded
	w, rep = vpWorld(2000)
	w.state.get = function() error("unreadable") end
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	-- getAll answering userdata: one line, nothing written, no failure
	w, rep = vpWorld(2000)
	rep.getAll = function() return T.mock.userdata({ "x" }) end
	s = guiScript(w)
	s.update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(w.logsWith("vehicle models: not listed"), 1)
	T.eq(w.logsWith("update failed"), 0, "the hook did not fail")
	-- no modelRep
	w = vpWorld(2000)
	api.res.modelRep = nil
	guiScript(w).update(nil, w.state, 1)
	T.eq(w.logsWith("vehicle models: not listed (no modelRep here)"), 1)
	-- no year yet
	w, rep = vpWorld(nil)
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(slice(w) and slice(w).prices, nil)
end)

T.test("vehicle prices: a model that cannot be written is counted, the others are", function()
	local w, rep = vpWorld(2000)
	local get = rep.get
	rep.get = function(id)
		if id == 10 and rep.listed then error("std::exception") end
		return get(id)
	end
	local vehicleIds = VP.ids
	VP.ids = function(r, k) local ids = vehicleIds(r, k); rep.listed = true; return ids end
	local ok, err = pcall(function() guiScript(w).update(nil, w.state, 1) end)
	VP.ids = vehicleIds
	if not ok then error(err, 0) end
	T.eq(prices(rep).coach, 48441)
	T.eq(prices(rep).hidden, round(30000 * 1.015 ^ 100))
	T.eq(w.logsWith("vehicle models: 1 of 6 not written"), 1)
	T.eq(slice(w).prices.vehicle.carry["10"], 1, "the missed one still carries the nominal")
	-- the next year writes it from its nominal, not 48441 / 4.43
	rep.listed = false
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 101))
	T.eq(prices(rep).hidden, round(30000 * 1.015 ^ 101))
	T.eq(slice(w).prices.vehicle.carry, nil)
	-- and nothing more within the year
	local writes = rep.writes
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, writes)
end)

T.test("vehicle prices: a miss in a later year keeps the factor that model still carries", function()
	local w, rep = vpWorld(1950)
	guiScript(w).update(nil, w.state, 1)
	local get = rep.get
	rep.get = function(id)
		if id == 10 and rep.fail then error("std::exception") end
		return get(id)
	end
	local vehicleIds = VP.ids
	VP.ids = function(r, k) local ids = vehicleIds(r, k); rep.fail = true; return ids end
	w.year = 1960
	local ok, err = pcall(function() guiScript(w).update(nil, w.state, 1) end)
	VP.ids = vehicleIds
	if not ok then error(err, 0) end
	T.near(slice(w).prices.vehicle.carry["10"], 1.015 ^ 50, 1e-12)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 50))
	rep.fail = false
	w.year = 1970
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 70))
	T.eq(prices(rep).hidden, round(30000 * 1.015 ^ 70))
end)

T.test("vehicle prices: a new stamp over resources that kept the last write is not scaled twice", function()
	local w, rep = vpWorld(2000, "load-1")
	guiScript(w).update(nil, w.state, 1)
	T.eq(slice(w).prices.vehicle.sample.name, "vehicle/bus/american_post_coach.mdl")
	-- a new load whose models were not read again (same rep, new stamp)
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	local writes = rep.writes
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	T.eq(rep.writes, writes)
	T.eq(slice(w).prices.vehicle.stamp, "load-2")
	T.eq(w.logsWith("the resources were not read again"), 1)
	guiScript(w).update(nil, w.state, 1)
	T.eq(w.logsWith("the resources were not read again"), 1, "said once")
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 101))
	-- a different model under the sample's id (another save): not taken for it
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-3" } } })
	local list = fleet()
	list[1][1] = "vehicle/other.mdl"
	rep = modelRep(w, list)
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 101))
end)

T.test("vehicle prices: getAll(true) without vehicles is tried again without the argument", function()
	local w, rep = vpWorld(2000)
	local getAll = rep.getAll
	rep.getAll = function(inv) if inv then return {} end return getAll(false) end
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	T.eq(prices(rep).hidden, 30000, "only what getAll() lists")
	-- no vehicle at all: a line, nothing recorded
	local w2, rep2 = vpWorld(2000)
	rep2.getAll = function() return { [15] = "building/house.mdl" } end
	guiScript(w2).update(nil, w2.state, 1)
	T.eq(w2.logsWith("vehicle models: not listed (none among them)"), 1)
	T.eq(slice(w2) and slice(w2).prices and slice(w2).prices.vehicle, nil)
end)

T.test("vehicle prices: a factor back from the state a hair off is the same", function()
	T.truthy(VP.same(4.432046478, 4.432046478 * (1 + 1e-12)))
	T.truthy(not VP.same(1.015 ^ 100, 1.015 ^ 101))
	T.truthy(not VP.same(nil, 1))
	local w, rep = vpWorld(2000)
	guiScript(w).update(nil, w.state, 1)
	slice(w).prices.vehicle.factor = slice(w).prices.vehicle.factor * (1 + 1e-13)
	local writes = rep.writes
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, writes)
end)

T.test("vehicle prices: a fault there does not stop the monthly bookings", function()
	local w = vpWorld(1950)
	local m0 = 1950 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1950, {}, { ROAD = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, {}, { ROAD = 1 }))
	local year = P.year
	P.year = function() error("boom") end
	local ok, err = pcall(function()
		for _ = 1, 8 do guiScript(w).update(nil, w.state, 1) end
	end)
	P.year = year
	if not ok then error(err, 0) end
	T.eq(#journal(w), 1)
	T.eq(w.logsWith("update failed"), 0)
	T.truthy(w.logsWith("catalogue prices failed") >= 1)
	-- one worker: the same fault once, then a line when it is over
	local s = guiScript(w)
	P.year = function() error("boom") end
	local realTime = os.time
	local clock = 3000
	os.time = function() return clock end
	local before = w.logsWith("catalogue prices failed")
	ok, err = pcall(function()
		for i = 1, 5 do clock = 3000 + i; s.update(nil, w.state, 1) end
		T.eq(w.logsWith("catalogue prices failed"), before + 1)
		P.year = year
		clock = 3100
		s.update(nil, w.state, 1)
		T.eq(w.logsWith("catalogue prices: working again"), 1)
	end)
	P.year = year
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("vehicle prices: the monthly bill keeps working alongside", function()
	local w, rep = vpWorld(1950)
	local m0 = 1950 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1950, {}, { ROAD = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, {}, { ROAD = 1 }))
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 50))
	T.eq(slice(w).pending, nil)
	T.truthy(slice(w).snap ~= nil)
end)

------------------------------------------------------------------------
-- catalogue prices beyond vehicles: none at run time (cost read-only)
-- (D-20261116-55: builds get their difference instead, below)
------------------------------------------------------------------------


T.test("the version before's snapshot (year columns, no total) is no base: a starting point, the crew billed, then as usual", function()
	local w = world()
	local m0 = 1950 * 12
	w.state.data = { f = { price_index = { snap = { month = m0, year = 1950, day = 8, read = true, signals = true,
		ytd = { ["RAIL.track"] = { y1949 = -9000, y1950 = -500 } }, years = { y1950 = true }, vehicles = { RAIL = 1 } } } }, v = { price_index = 1 } }
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, { ["RAIL.track"] = -10000, ["RAIL.signal"] = -11000, ["RAIL.income"] = 700000 }, { RAIL = 1 }))
	T.eq(slice(w).last.surcharge, 0, "not the whole history as one month")
	T.eq(slice(w).last.fixed, bill.round(FIXED / 12 * P.wageAt(1950)))
	T.eq(slice(w).last.partial, true)
	T.eq(slice(w).last.income, nil)
	T.eq(w.logsWith("bill 1950-01..1950-02"), 1)
	T.eq(w.logsWith("finance table not read (no table read before to compare with), no surcharge"), 1)
	T.eq(slice(w).snap.total["RAIL.track"], -10000)
	ledgerEvent(guiScript(w), w, snap(m0 + 2, 1950, { ["RAIL.track"] = -11000, ["RAIL.signal"] = -12000, ["RAIL.income"] = 800000 }, { RAIL = 1 }))
	T.eq(slice(w).last.track, 1000); T.eq(slice(w).last.signal, 1000); T.eq(slice(w).last.income, 100000)
	T.eq(slice(w).last.partial, true, "from a starting point")
end)

T.test("an older version's crew month as one of the game's clock: the due month nearest to the last 8th, less the unpaid", function()
	local MS = bill.MONTH_MS
	T.eq(MS * 12, 1461000)
	T.eq(bill.dueMonth(27999, MS), -1); T.eq(bill.dueMonth(28000, MS), 0); T.eq(bill.dueMonth(MS + 27999, MS), 0); T.eq(bill.dueMonth(MS + 28000, MS), 1)
	-- m: the calendar month; the 8th 3 days before the 7 days are gone, on
	-- them and 3 days after: month 5 each time, from the 8th to the 7th of
	-- the next month
	local m = 23500
	for _, off in ipairs({ -3, 0, 3 }) do
		local eighth = 5 * MS + 28000 + off * 4000
		for days = 0, 29 do
			local day = 8 + days
			local month = m
			if day > 30 then day, month = day - 30, m + 1 end
			T.eq(bill.carryOver(m, eighth + days * 4000, month, day, MS), 5, "off " .. off .. ", " .. days .. " days on")
			-- two 8ths gone by without a bill; more than 12
			T.eq(bill.carryOver(m - 2, eighth + days * 4000, month, day, MS), 3)
			T.eq(bill.carryOver(m - 20, eighth + days * 4000, month, day, MS), 5 - 12)
		end
		-- no day: as on the 8th
		T.eq(bill.carryOver(m, eighth, m, nil, MS), 5)
	end
	-- billed ahead of the date (a clock gone back): nothing unpaid
	T.eq(bill.carryOver(m + 3, 5 * MS + 28000, m, 8, MS), 5)
end)

T.test("GUI: an older version's state: its date sent once, again only after the wait, then taken over once", function()
	local w = world()
	keys(w)
	w.date = { year = 1950, month = 3, day = 20 }
	local m = 1950 * 12 + 2
	-- entries still to send do not hold it
	w.state.data = { f = { price_index = { crewMonth = m, seq = 7, triedAt = 5, pending = { { carrier = "RAIL", kind = "track", amount = -5 } },
		last = { from = m - 1, to = m, track = 1 } } }, v = { price_index = 1 } }
	local g = guiScript(w)
	local function look(wait)
		w.appTime = w.appTime + wait
		g.guiUpdate(nil, w.state, w.guiState)
	end
	look(3); look(3)
	T.eq(#w.sent, 1); T.eq(w.sent[1].name, CARRY_OVER); T.eq(w.sent[1].p.at, w.gameTime); T.eq(w.sent[1].p.month, m); T.eq(w.sent[1].p.day, 20)
	look(40)
	T.eq(#w.sent, 2, "lost: sent again")
	local function take(p) guiScript(w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", CARRY_OVER, p) end
	take("x"); take({ month = m })
	T.eq(slice(w).billedTo, nil, "unusable: nothing done")
	take(w.sent[1].p)
	local s = slice(w)
	T.eq(s.billedTo, m); T.eq(s.crewMonth, m); T.eq(s.triedAt, nil); T.eq(s.carried, true); T.eq(s.last.partial, true); T.eq(#s.pending, 1)
	-- the second one arrives too, months later: done already
	take({ at = w.gameTime + 500, month = m + 5, day = 20 })
	T.eq(slice(w).billedTo, m)
	T.eq(w.logsWith("an older version's save"), 1)
	guiScript(w).update(nil, w.state, 1)
	local n = #w.sent
	look(40)
	T.eq(#w.sent, n, "nothing due yet")
	-- a snapshot reaching such a state first: taken over on the way
	local w2 = world()
	w2.state.data = { f = { price_index = { crewMonth = m } }, v = { price_index = 1 } }
	ledgerEvent(guiScript(w2), w2, snap(m + 1, 1950, {}, { RAIL = 1 }))
	T.eq(slice(w2).billedTo, m + 1); T.eq(slice(w2).last.months, 1); T.eq(slice(w2).last.partial, true); T.eq(slice(w2).carried, nil)
end)

T.test("an older version's save: neither its last bill nor the first one here measures the next for the insurance", function()
	local w = world()
	local m = 1950 * 12
	w.state.data = { f = { price_index = { crewMonth = m, seq = 1, snap = { n = 1, month = m, year = 1950, day = 10, at = clockAt(m, 10), total = {} },
		last = { from = m - 1, to = m, span = 1, street = 30000 } } }, v = { price_index = 1 } }
	local function month(i, total)
		local sn = snap(m + i, 1950, { ["ROAD.street"] = -total })
		ledgerEvent(guiScript(w), w, sn)
		-- counted as vanilla's: nothing booked in between
		slice(w).pending = nil
		return slice(w).last
	end
	T.eq(month(1, 100000).partial, true, "x3.3 the old last bill")
	T.eq(month(2, 500000).partial, nil, "x4 the first bill here")
	T.eq(w.logsWith("nominal x3 or more"), 0)
	month(3, 2100000)
	T.eq(w.logsWith("nominal x3 or more"), 1, "from then on as ever")
end)

T.test("construction prices: the first version's vp from an earlier load is not taken for this one", function()
	local w, rep = vpWorld(2000, "load-2")
	-- the save holds the first version's vp of the load before (the game
	-- restarted for the update: the resources are nominal again)
	w.state.data = { f = { price_index = { vp = { stamp = "load-1", factor = 1.015 ^ 100, year = 2000 } } } }
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	local writes = rep.writes
	for _ = 1, 3 do guiScript(w).update(nil, w.state, 1) end
	T.eq(rep.writes, writes)
	T.eq(slice(w).vp, nil)
	T.eq(slice(w).prices.vehicle.stamp, "load-2")
end)

T.test("catalogue prices: a fault while logging still records what was written", function()
	local w, rep = vpWorld(2000)
	rep.getName = function() return setmetatable({}, { __tostring = function() error("no name") end }) end
	guiScript(w).update(nil, w.state, 1)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	T.near(slice(w).prices.vehicle.factor, 1.015 ^ 100, 1e-12)
	T.eq(w.logsWith("vehicle models: written, log failed"), 1)
	local writes = rep.writes
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, writes, "not scaled again")
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
end)


------------------------------------------------------------------------
-- vehicle running costs (D-20261124-05): written into the models like the
-- purchase prices, no surcharge on the running cost row
------------------------------------------------------------------------

local function runVehicle(price, running)
	return { transportVehicle = TV, cost = { price = price }, maintenance = { lifespan = 36525, runningCosts = running } }
end
-- ids 10.. in this order
local function runFleet()
	return {
		{ "vehicle/bus/american_post_coach.mdl", runVehicle(48441, 16147) },
		-- the price by priceScale, the running costs its own
		{ "vehicle/train/derived.mdl", runVehicle(-1, 5000) },
		{ "vehicle/free_to_run.mdl", runVehicle(1000, 0) },
		-- -1 left at run time (a model addCostMetadata skipped)
		{ "vehicle/unpriced.mdl", runVehicle(1000, -1) },
		{ "vehicle/no_maintenance.mdl", vehicle(2000) },
		{ "vehicle/empty_maintenance.mdl", { transportVehicle = TV, cost = { price = 3000 }, maintenance = {} } },
		-- not a vehicle: not touched
		{ "building/house.mdl", { cost = { price = 1000 }, maintenance = { runningCosts = 100 } } },
		{ "vehicle/hidden.mdl", runVehicle(30000, 9000), visible = false },
	}
end

local function runWorld(year, stamp)
	local w = world()
	w.year = year
	w.genericRep({ { MARKER, { status = "applied", stamp = stamp or "load-1" } } })
	return w, modelRep(w, runFleet())
end

local function running(rep)
	return { coach = rep.maint(10).runningCosts, derived = rep.maint(11).runningCosts, free = rep.maint(12).runningCosts,
		unpriced = rep.maint(13).runningCosts, none = rep.maint(14), empty = rep.maint(15).runningCosts,
		house = rep.maint(16).runningCosts, hidden = rep.maint(17).runningCosts }
end

T.test("running costs: nominal and target arithmetic, the same index and rounding as the price", function()
	T.eq(VP.runningNominalOf({ runningCosts = 16147 }, 1).value, 16147)
	T.eq(VP.runningNominalOf({ runningCosts = 16147 }, 1).field, "runningCosts")
	T.eq(VP.runningNominalOf({ runningCosts = 0 }, 1), nil, "free to run: left alone")
	T.eq(VP.runningNominalOf({ runningCosts = -1 }, 1), nil)
	T.eq(VP.runningNominalOf({ runningCosts = "x" }, 1), nil)
	T.eq(VP.runningNominalOf({}, 1), nil)
	T.eq(VP.runningNominalOf(nil, 1), nil)
	T.eq(VP.runningNominalOf({ runningCosts = 100 }, 0).value, 100, "a bad factor counts as 1")
	T.eq(VP.runningNominalOf({ runningCosts = 100 }, nil).value, 100)
	-- the holder: vehicles only, nil for none
	T.eq(VP.SPEC.running.holder({ metadata = { maintenance = { runningCosts = 1 } } }), nil, "not a vehicle")
	T.eq(VP.SPEC.running.holder({ metadata = { transportVehicle = TV } }), nil, "no maintenance")
	T.eq(VP.SPEC.running.holder({}), nil)
	-- every written value gives its nominal back, and is what the price of
	-- the same nominal would be: one index, one rounding
	for _, n in ipairs({ 1, 7, 261, 16147, 135111, 9999999 }) do
		for _, y in ipairs({ 1901, 1950, 2000, 2020, 2150 }) do
			local Py = P.priceAt(y)
			local v = VP.target(VP.SPEC.running, { field = "runningCosts", value = n }, Py)
			T.eq(v, VP.target(VP.SPEC.vehicle, { field = "price", value = n }, Py), n .. " in " .. y .. ": as the price")
			T.eq(v, round(n * Py))
			T.eq(VP.runningNominalOf({ runningCosts = v }, Py).value, n, n .. " in " .. y)
		end
	end
end)

T.test("running costs: 1900 nominal; 2000 nominal x the index like the price; 0, -1, none and non-vehicles untouched", function()
	local w, rep = runWorld(1900)
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(running(rep).coach, 16147)
	T.eq(slice(w).prices.running.factor, 1)
	T.eq(slice(w).prices.running.stamp, "load-1")
	local P2000 = 1.015 ^ 100
	w, rep = runWorld(2000)
	guiScript(w).update(nil, w.state, 1)
	local r = running(rep)
	T.eq(r.coach, round(16147 * P2000))
	T.eq(rep.cost(10).price, round(48441 * P2000), "the price with the same index")
	T.eq(r.derived, round(5000 * P2000), "a model priced by priceScale: its running costs written all the same")
	T.near(rep.cost(11).priceScale, P2000, 1e-9)
	T.eq(r.free, 0); T.eq(r.unpriced, -1); T.eq(r.none, nil); T.eq(r.empty, nil)
	T.eq(r.house, 100, "not a vehicle")
	T.eq(r.hidden, round(9000 * P2000), "invisible models count")
	T.near(slice(w).prices.running.factor, P2000, 1e-12)
	T.eq(slice(w).prices.running.year, 2000)
	T.eq(w.logsWith("vehicle running costs 6: 3 written, 3 left, e.g. vehicle/bus/american_post_coach.mdl runningCosts 16,147 -> "), 1)
	T.eq(w.logsWith("WARNING"), 0)
end)

T.test("running costs: never twice (workers, calls, years back and forth, a reload, resources not read again)", function()
	local w, rep = runWorld(2000)
	local P2000 = 1.015 ^ 100
	guiScript(w).update(nil, w.state, 1)
	local writes = rep.writes
	for _ = 1, 10 do guiScript(w).update(nil, w.state, 1) end
	T.eq(rep.writes, writes, "no write after the first")
	T.eq(running(rep).coach, round(16147 * P2000))
	-- a new year: from the nominal, not 2000's x 1.015
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * 1.015 ^ 101))
	T.eq(running(rep).hidden, round(9000 * 1.015 ^ 101))
	for _, y in ipairs({ 1990, 2040, 1960, 2100, 1900 }) do
		w.year = y
		guiScript(w).update(nil, w.state, 1)
		T.eq(running(rep).coach, round(16147 * P.priceAt(y)), "year " .. y)
		T.eq(rep.cost(10).price, round(48441 * P.priceAt(y)), "year " .. y .. ": the price alike")
	end
	-- a reload: the resources nominal again, a new stamp
	w.year = 2000
	guiScript(w).update(nil, w.state, 1)
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	rep = modelRep(w, runFleet())
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * P2000), "not x the index twice, not / it")
	T.eq(slice(w).prices.running.stamp, "load-2")
	-- a new stamp over resources that kept the write (not read again)
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-3" } } })
	writes = rep.writes
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * P2000))
	T.eq(rep.writes, writes)
	T.eq(w.logsWith("vehicle running costs: new load load-3 but vehicle/bus/american_post_coach.mdl still holds the written"), 1)
end)

T.test("running costs: switched off and on again in the same load, not scaled twice", function()
	local w, rep = runWorld(2000)
	guiScript(w).update(nil, w.state, 1)
	w.modParams = { price_index = 1 }
	guiScript(w).update(nil, w.state, 1)
	T.truthy(slice(w).prices.running ~= nil, "onDisable keeps what the resources carry")
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * 1.015 ^ 100), "off: the new year writes nothing")
	w.modParams = {}
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * 1.015 ^ 101))
end)

T.test("running costs: the running cost and maintenance rows get no surcharge, the crew, tracks and roads do", function()
	local w = runWorld(1950)
	keys(w)
	local P50, W50 = P.priceAt(1950), P.wageAt(1950)
	local m0 = 1950 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1950, { ["RAIL.vehicle"] = -10000, ["RAIL.vmaint"] = -1000,
		["RAIL.track"] = -500, ["ROAD.street"] = -50, ["RAIL.signal"] = -5 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, { ["RAIL.vehicle"] = -30000, ["RAIL.vmaint"] = -3000,
		["RAIL.track"] = -1500, ["ROAD.street"] = -150, ["RAIL.signal"] = -15 }, { RAIL = 1 }))
	guiScript(w).update(nil, w.state, 1)
	local by = {}
	for _, c in ipairs(journal(w)) do
		local cat = c.entry.category
		local k = cat.maintenance == J.Maintenance.VEHICLE and "vehicle" or cat.maintenance == J.Maintenance.VEHICLE_MAINTENANCE and "vmaint"
			or cat.construction == J.Construction.TRACK and "track" or cat.construction == J.Construction.STREET and "street" or "signal"
		by[k] = (by[k] or 0) + c.entry.amount
	end
	T.eq(by.vehicle, -bill.round(FIXED / 12 * W50), "the crew only")
	T.eq(by.vmaint, nil, "no maintenance surcharge either (from the running costs)")
	T.eq(slice(w).last.vmaint, 2000, "the maintenance row is still read")
	T.eq(by.track, -bill.round(1000 * (P50 - 1)))
	T.eq(by.street, -bill.round(100 * (P50 - 1)))
	-- the first bill after a starting point without the signals flag takes
	-- them as the base only (signals: below); the rest as before
	T.eq(slice(w).last.vehicle, 20000, "the row is still read (log, telemetry)")
	T.eq(w.logsWith("vehicle running 20,000 (indexed in the models, no surcharge), vehicle maintenance 2,000 (from the running costs, no surcharge)"), 1)
end)

T.test("running costs: the bill line tells the index the models carry; the switch back on surcharges the row again", function()
	-- written in 1950: the bill line says so (a write that did not happen
	-- shows only there, the row getting no surcharge)
	local w = runWorld(1950)
	guiScript(w).update(nil, w.state, 1)
	local m0 = 1950 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1950, {}, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, {}, { RAIL = 1 }))
	T.eq(w.logsWith(string.format("running costs in the models x %.3f (1950)", P.priceAt(1950))), 1)
	-- never written (no load stamp): told
	local w2 = runWorld(1950)
	w2.genericRep({ { MARKER, { status = "none" } } })
	guiScript(w2).update(nil, w2.state, 1)
	ledgerEvent(guiScript(w2), w2, snap(m0, 1950, {}, { RAIL = 1 }))
	ledgerEvent(guiScript(w2), w2, snap(m0 + 1, 1950, {}, { RAIL = 1 }))
	T.eq(w2.logsWith("running costs in the models: not written yet"), 1)
	-- bill.BILL_RUNNING only for the tests: on, the row is surcharged as before
	local prev = snap(100, 1950, { ["ROAD.vehicle"] = -1000 })
	local now = snap(101, 1950, { ["ROAD.vehicle"] = -5000 })
	T.eq(compute(prev, now, {}, 2, 1, 0).surcharge, 0)
	bill.BILL_RUNNING = true
	local ok, err = pcall(function()
		local r = compute(prev, now, {}, 2, 1, 0)
		T.eq(r.surcharge, 4000)
		T.eq(r.charges[1].kind, "vehicle")
		T.eq(#bill.jumps({ from = 100, to = 101, vehicle = 100000 },
			{ nominal = { vehicle = 900000, track = 0, street = 0, vmaint = 0, signal = 0 } }), 1)
	end)
	bill.BILL_RUNNING = false
	if not ok then error(err, 0) end
	-- bill.BILL_VMAINT alike for the maintenance row
	local pm = snap(100, 1950, { ["ROAD.vmaint"] = -100 })
	local nm = snap(101, 1950, { ["ROAD.vmaint"] = -600 })
	T.eq(compute(pm, nm, {}, 2, 1, 0).surcharge, 0)
	T.eq(compute(pm, nm, {}, 2, 1, 0).nominal.vmaint, 500)
	bill.BILL_VMAINT = true
	ok, err = pcall(function()
		local r = compute(pm, nm, {}, 2, 1, 0)
		T.eq(r.surcharge, 500)
		T.eq(r.charges[1].kind, "vmaint")
		T.eq(#bill.jumps({ from = 100, to = 101, vmaint = 100000 },
			{ nominal = { vmaint = 900000, track = 0, street = 0, vehicle = 0, signal = 0 } }), 1, "the insurance watches it again")
	end)
	bill.BILL_VMAINT = false
	if not ok then error(err, 0) end
end)

T.test("running costs: a model whose running costs cannot be written is carried, its price is written", function()
	local w, rep = runWorld(2000)
	-- the coach's maintenance refuses writes once listed; its cost does not
	local m = rep.maint(10)
	local mt = getmetatable(m)
	local set = mt.__newindex
	mt.__newindex = function(t, k, v) if rep.refuse then error("std::exception") end return set(t, k, v) end
	local ids = VP.ids
	VP.ids = function(r, k) local out = ids(r, k); if k == "running" then rep.refuse = true end; return out end
	local ok, err = pcall(function() guiScript(w).update(nil, w.state, 1) end)
	VP.ids = ids
	if not ok then error(err, 0) end
	T.eq(running(rep).coach, 16147, "not written")
	T.eq(rep.cost(10).price, round(48441 * 1.015 ^ 100), "the price kind goes on")
	T.eq(running(rep).hidden, round(9000 * 1.015 ^ 100), "the others are written")
	T.eq(slice(w).prices.running.carry["10"], 1, "the missed one still carries the nominal")
	T.eq(slice(w).prices.vehicle.carry, nil)
	T.eq(w.logsWith("vehicle running costs: 1 of 6 not written"), 1)
	-- the next year writes it from its nominal
	rep.refuse = false
	w.year = 2001
	guiScript(w).update(nil, w.state, 1)
	T.eq(running(rep).coach, round(16147 * 1.015 ^ 101))
	T.eq(running(rep).hidden, round(9000 * 1.015 ^ 101))
	T.eq(slice(w).prices.running.carry, nil)
end)

T.test("running costs: the index goes on ship_rework's running costs once (its modifier at load, price_index at run time)", function()
	local sr = T.feature("ship_rework")
	local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"
	local BASE = apply.BASE_MODULES[1]
	-- base's formula for a value below 0 (ship_rework_test has the whole fake)
	local fake = { addCostMetadata = function(_f, data)
		local md = data.metadata
		if md.cost.price < 0 then md.cost.price = 600000 end
		if md.maintenance.runningCosts < 0 then md.maintenance.runningCosts = math.floor(100000 * (md.maintenance.runningCostScale or 1) + 0.5) end
		return data
	end }
	local old = package.loaded[BASE]
	package.loaded[BASE] = fake
	apply.resetBase()
	local ok, err = pcall(function()
		local d = { metadata = {
			availability = { yearFrom = 1900, yearTo = 1930 },
			cost = { price = 123456 },
			maintenance = { lifespan = 36525, runningCosts = 20000 },
			transportVehicle = { carrier = "WATER", loadSpeed = 20, transportModes = { "SMALL_SHIP" }, compartments = { { loadConfigs = {
				{ cargoEntry = { capacity = 400, cargoTypeSet = { cargoClassesIncluded = { "BULK" }, cargoClassesExcluded = {}, cargoTypesIncluded = {}, cargoTypesExcluded = {} } } } } } } },
			waterVehicle = { topSpeed = 60 / 3.6, weightMaxPayload = 24000 },
		} }
		-- the load: ship_rework's loadModel modifier decides the running costs
		local lw = T.mock.world()
		lw.modParams = {}
		T.dispatch.installModifiers({ sr }, T.options({ sr }, {}), addModifier)
		lw.applyModifiers("loadModel", "other_mod_1::/vehicle/ship/someone_freighter/someone_freighter.mdl", d)
		local reworked = d.metadata.maintenance.runningCosts
		local scale = d.metadata.maintenance.runningCostScale
		T.truthy(reworked ~= 20000 and reworked > 0, "ship_rework priced it again: " .. tostring(reworked))
		-- the game: price_index takes what the load left as the nominal
		local w = world()
		w.year = 2000
		w.genericRep({ { MARKER, { status = "applied", stamp = "load-1" } } })
		local rep = modelRep(w, { { "vehicle/ship/someone_freighter.mdl", d.metadata } })
		guiScript(w).update(nil, w.state, 1)
		T.eq(rep.maint(10).runningCosts, round(reworked * 1.015 ^ 100))
		T.eq(rep.maint(10).runningCostScale, scale, "ship_rework's scale is not touched")
		-- again: no second index
		guiScript(w).update(nil, w.state, 1)
		T.eq(rep.maint(10).runningCosts, round(reworked * 1.015 ^ 100))
	end)
	package.loaded[BASE] = old
	apply.resetBase()
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- the bill feeding on itself (in game 2026-11-16, aom-long-12m: the
-- nominal grew x7.8 a month with the surcharge, -0.79 to -7.4 bn in three
-- months)
------------------------------------------------------------------------

-- A journal behind the finance table: what vanilla spends each month and
-- what the mod's journal commands book land in rows per carrier and kind;
-- the table shows them in one column, everything since the company began.
-- merged: the TRAM rows are the ROAD rows (one row for both, both carriers'
-- entries land in it), as the table handed them out in game.
local KIND_KEY = { track = K_TRACK, street = K_STREET, vehicle = K_RUN, vmaint = K_VMAINT }
local function journalWorld(opts)
	local w = world()
	keys(w)
	w.merged = opts.merged
	w.book = {}
	w.applied = 0
	-- the game script's clock and the GUI's: different bases and units
	w.guiClock = function(m) return clockAt(m, 10) end
	w.gsClock = function(m) return 7 + m * 1000000 end
	local function row(carrier)
		if w.merged and carrier == "TRAM" then return "ROAD" end
		return carrier
	end
	w.add_ = function(carrier, kind, year, amount)
		local c = row(carrier)
		w.book[c] = w.book[c] or {}
		w.book[c][kind] = w.book[c][kind] or {}
		w.book[c][kind][year] = (w.book[c][kind][year] or 0) + amount
	end
	-- the mod's journal commands sent since the last call land in the rows
	w.applyJournal = function(year)
		local names = {}
		for name, v in pairs(J.Carrier) do names[v] = name end
		for i = w.applied + 1, #w.sent do
			local c = w.sent[i]
			if c.kind == "journal" and c.entry.category.type == J.Type.MAINTENANCE then
				local cat = c.entry.category
				local kind
				if cat.maintenance == J.Maintenance.VEHICLE then kind = "vehicle"
				elseif cat.maintenance == J.Maintenance.VEHICLE_MAINTENANCE then kind = "vmaint"
				elseif cat.construction == J.Construction.TRACK then kind = "track"
				elseif cat.construction == J.Construction.STREET then kind = "street"
				else kind = "signal" end
				w.add_(names[cat.carrier], kind, year, c.entry.amount)
			end
		end
		w.applied = #w.sent
	end
	w.table = function()
		w.finance.header = T.mock.userdata({ "1850 - 2850" })
		w.finance.rows = {}
		for carrier, v in pairs(J.Carrier) do
			local rows = {}
			for kind, ys in pairs(w.book[row(carrier)] or {}) do
				local sum = 0
				for _, v in pairs(ys) do sum = sum + v end
				rows[#rows + 1] = { KIND_KEY[kind], { sum } }
			end
			w.finance.rows[v] = rows
		end
	end
	return w
end

-- One game month: the GUI reads the table at its start (on its clock) and
-- sends the snapshot, the game script bills it and books from update (on
-- its clock), then vanilla spends the month's amounts and the mod's
-- entries land. Returns the game script's slice after the month.
local function playMonth(w, m, spend)
	local y = math.floor(m / 12)
	w.date = { year = y, month = m % 12 + 1 }
	w.table()
	local n = #w.sent
	w.gameTime = w.guiClock(m)
	w.appTime = w.appTime + 3
	guiScript(w).guiUpdate(nil, w.state, w.guiState)
	if #w.sent > n and w.sent[#w.sent].name == CARRY_OVER then
		-- an older version's state: taken over at one look, billed at the next
		guiScript(w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", CARRY_OVER, w.sent[#w.sent].p)
		w.appTime = w.appTime + 3
		guiScript(w).guiUpdate(nil, w.state, w.guiState)
	end
	local ev
	for i = n + 1, #w.sent do
		if w.sent[i].name == LEDGER then ev = w.sent[i] end
	end
	-- the event's command reaches the game script a bit later
	w.gameTime = w.gsClock(m)
	if ev then ledgerEvent(guiScript(w), w, ev.p) end
	w.gameTime = w.gsClock(m) + 10
	guiScript(w).update(nil, w.state, 1)
	-- vanilla (and the ageing bill of vehicle_aging, a booking of another
	-- feature in the running cost row: vanilla's for this bill) spends
	for _, e in ipairs(spend) do w.add_(e[1], e[2], y, -e[3]) end
	w.applyJournal(y)
	return slice(w)
end

local SPEND = {
	{ "RAIL", "track", 16820 }, { "ROAD", "street", 100000 }, { "TRAM", "street", 28538 },
	{ "ROAD", "vehicle", 3000000 }, { "TRAM", "vehicle", 1500000 }, { "RAIL", "vehicle", 4000000 },
	{ "ROAD", "vmaint", 300000 }, { "RAIL", "vmaint", 500000 },
	-- vehicle_aging's monthly bill
	{ "RAIL", "vehicle", 500000 }, { "TRAM", "vehicle", 200000 },
}

local function runMonths(merged, from, count)
	local w = journalWorld({ merged = merged })
	w.add(501, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.ROAD })
	w.add(502, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.TRAM })
	w.add(503, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.RAIL })
	-- last year's spending: a history before the first look
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], math.floor(from / 12) - 1, -e[3] * 12) end
	-- and this year's up to the first month
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], math.floor(from / 12), -e[3] * (from % 12)) end
	local bills = {}
	for m = from, from + count - 1 do
		local s = playMonth(w, m, SPEND)
		if s.last and s.last.to == m then bills[#bills + 1] = s.last end
	end
	return w, bills
end

local function expectSteady(w, bills, count)
	if os.getenv("PI_DEBUG") then for _, l in ipairs(w.logs) do print(l) end end
	T.eq(#bills, count - 1, "a bill every month after the starting point")
	for i, b in ipairs(bills) do
		local tag = "bill " .. i .. " (" .. tostring(b.from) .. ".." .. tostring(b.to) .. ")"
		-- vanilla's amounts a month, each counted once, the mod's own
		-- surcharge and crew of the month before taken out
		T.eq(b.track, 16820, tag)
		T.eq(b.street, 128538, tag)
		T.eq(b.vehicle, 9200000, tag)
		T.eq(b.vmaint, 800000, tag)
		-- the running costs (vehicle) and the maintenance (vmaint) read but
		-- not surcharged: their index is in the models (D-20261124-05)
		local nominal = 16820 + 128538
		T.near(b.surcharge, nominal * (b.price - 1), 10, tag .. ": surcharge = nominal x (index - 1)")
	end
	T.eq(w.logsWith("WARNING bill"), 0, "the insurance never needed")
end

T.test("bill: own entries come out of the next month's nominal, GUI and game script on different clocks", function()
	-- seven months over a year change (2046-09 .. 2047-03)
	local w, bills = runMonths(false, 2046 * 12 + 8, 7)
	expectSteady(w, bills, 7)
	T.truthy(bills[4].price < bills[5].price, "the new year's index from January's bill on")
end)

T.test("bill: TRAM rows handed out as the ROAD rows are read once, the bill stays steady", function()
	local w, bills = runMonths(true, 2046 * 12 + 9, 6)
	expectSteady(w, bills, 6)
	T.truthy(slice(w).snap.alias and slice(w).snap.alias.TRAM == "ROAD")
	T.eq(w.logsWith("rows read once: TRAM = ROAD"), #bills)
	-- the tram's crew is booked in the row it is read from
	local tramCrew = 0
	for _, c in ipairs(journal(w)) do
		if c.entry.category.carrier == J.Carrier.TRAM then tramCrew = tramCrew + 1 end
	end
	T.eq(tramCrew, 0, "nothing booked under TRAM while its rows are ROAD's")
end)

T.test("bill: the update in a running save (older bookings with a game time, TRAM keys in the base)", function()
	local w = journalWorld({ merged = true })
	local m0 = 2046 * 12 + 10
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 2045, -e[3] * 12) end
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 2046, -e[3] * 10) end
	-- the older version's state: year columns, TRAM as its own carrier, its
	-- bookings of the month (in the rows) logged with a game time of the game
	-- script, later than the GUI's snapshot time
	w.state.data = { f = { price_index = { snap = { month = m0, year = 2046, at = 5000, read = true,
		ytd = { ["ROAD.vehicle"] = { y2046 = -45000000 }, ["TRAM.vehicle"] = { y2046 = -45000000 } }, years = { y2046 = true },
		vehicles = {}, signals = true }, bookedLog = {
		{ key = "ROAD.vehicle", amount = -1000000, at = 900000 },
		{ key = "TRAM.vehicle", amount = -2000000, month = m0 },
	} } }, v = { price_index = 1 } }
	w.add_("ROAD", "vehicle", 2046, -3000000)
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 2046, -e[3]) end
	local s = playMonth(w, m0 + 1, SPEND)
	T.eq(s.last.surcharge, 0, "the first table read: a starting point")
	T.eq(#s.bookedLog, 0, "the older entries are in it")
	s = playMonth(w, m0 + 2, SPEND)
	T.eq(s.last.vehicle, 9200000)
	T.eq(s.last.street, 128538)
end)

------------------------------------------------------------------------
-- the bill's time (in game 2026-11-16, aom-long-12m 2046-11 .. 2047-03:
-- track and road upkeep 0.5, 1, 1.5, 0.5 months' worth, vehicle running
-- 8.4M, 11.3M, 19.7M, 3.0M; the table was read at the month's first look,
-- and the bookings at the month's start came before that look in February
-- only)
------------------------------------------------------------------------

-- vanilla's upkeep: half a month at the month's start, half at mid-month
-- (its amounts in game moved in steps of half a month); vehicle_aging's
-- bill at the month's start, in the running cost row (vanilla's for this
-- bill)
local HALF = { { "RAIL", "track", 16820 }, { "ROAD", "street", 128538 }, { "ROAD", "vehicle", 3000000 }, { "RAIL", "vmaint", 300000 } }
local AGEING = { "RAIL", "vehicle", 5400000 }
local A_MONTH = { track = 33640, street = 257076, vehicle = 6000000 + 5400000, vmaint = 600000 }

-- Days of the game from (month key, day) to (month key, day), 30 a month.
-- On each day: the bookings that come before the GUI's look, the look (on
-- the days look says), the game script's bill and bookings, then the
-- bookings after the look. The month's start bookings come before the
-- look on the 1st when early(m) says so, else after it; mid-month's on
-- the 16th. g: the GUI's worker (one Lua state for the whole run, as in
-- game). Returns the bills ({ last, snapshot day }) and what vanilla
-- booked ({ [kind] = total }) from the starting point on (from the first
-- day when counting: a run that goes on from an earlier one).
local function playDays(w, g, from, to, early, look, counting)
	local bills, booked, started = {}, { track = 0, street = 0, vehicle = 0, vmaint = 0 }, counting == true
	local function spend(list, y)
		for _, e in ipairs(list) do
			w.add_(e[1], e[2], y, -e[3])
			if started then booked[e[2]] = booked[e[2]] + e[3] end
		end
	end
	local m, d = from[1], from[2]
	while m < to[1] or (m == to[1] and d <= to[2]) do
		local y = math.floor(m / 12)
		local start = { AGEING }
		for _, e in ipairs(HALF) do start[#start + 1] = e end
		if d == 1 and early(m) then spend(start, y) end
		if d == 16 then spend(HALF, y) end
		if look(m, d) then
			w.date = { year = y, month = m % 12 + 1, day = d }
			w.table()
			local n = #w.sent
			w.appTime = w.appTime + 3
			g.guiUpdate(nil, w.state, w.guiState)
			local ev
			for i = n + 1, #w.sent do
				if w.sent[i].kind == "event" then ev = w.sent[i] end
			end
			if ev then
				local before = slice(w) and slice(w).last
				ledgerEvent(guiScript(w), w, ev.p)
				started = true
				local s = slice(w)
				if s.last and s.last ~= before then bills[#bills + 1] = { last = s.last, day = ev.p.day } end
			end
			-- the game script runs the same features as the GUI (w.names):
			-- its bookkeeping records which are on (core.on), and the GUI
			-- reads dev_tests from that record
			guiScript(w, w.names).update(nil, w.state, 1)
			w.applyJournal(y)
		end
		if d == 1 and not early(m) then spend(start, y) end
		d = d + 1
		if d > 30 then m, d = m + 1, 1 end
	end
	return bills, booked
end

local function dayWorld()
	local w = journalWorld({ merged = true })
	w.add(501, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.ROAD })
	w.add(503, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.RAIL })
	-- last year's spending: a history before the first look
	for _, e in ipairs(HALF) do w.add_(e[1], e[2], 2045, -e[3] * 24) end
	-- and some of 2046's (the first look may be before any booking of the
	-- month)
	for _, e in ipairs(HALF) do w.add_(e[1], e[2], 2046, -e[3] * 16) end
	return w
end

local function everyDay() return true end

T.test("bill's time: start-of-month bookings before or after the look, every bill one month's worth, over a year change", function()
	local w = dayWorld()
	local g = guiScript(w)
	-- the month's start bookings before the look on the 1st in February
	-- (as in game) and in October, after it in the other months
	local function early(m) return m % 12 == 1 or m % 12 == 9 end
	-- 2046-09 day 1 .. 2047-05 day 12: starting point in September, then
	-- eight bills over the year change
	local bills, booked = playDays(w, g, { 2046 * 12 + 8, 1 }, { 2047 * 12 + 4, 12 }, early, everyDay)
	if os.getenv("PI_DEBUG") then for _, l in ipairs(w.logs) do print(l) end end
	T.eq(#bills, 8)
	local sum = { track = 0, street = 0, vehicle = 0, vmaint = 0 }
	for i, b in ipairs(bills) do
		local tag = "bill " .. i .. " (" .. tostring(b.last.from) .. ".." .. tostring(b.last.to) .. ")"
		T.eq(b.day, 8, tag .. ": read on the 8th")
		for kind, v in pairs(A_MONTH) do
			T.eq(b.last[kind], v, tag .. " " .. kind .. ": one month's worth")
			sum[kind] = sum[kind] + b.last[kind]
		end
		T.near(b.last.surcharge, (A_MONTH.track + A_MONTH.street) * (b.last.price - 1), 10, tag .. ": no running cost or maintenance surcharge")
	end
	for kind, v in pairs(A_MONTH) do T.eq(sum[kind], 8 * v, kind .. ": the sum is eight months") end
	-- what vanilla booked after the starting point and up to the last read
	-- (the rest of May comes with the next bill)
	T.eq(booked.track - sum.track, 0)
	T.eq(w.logsWith("x3 or more"), 0)
	T.eq(w.logsWith("upkeep x"), 0, "no uneven bill")
	T.eq(w.logsWith("finance table not read"), 0)
	T.eq(w.logsWith("column in the table"), 0, "December not lost")
	T.eq(w.logsWith("tables read on day 8 and day 8"), 8, "the days in the bill line (the first from the starting point too)")
end)

T.test("bill's time: a start mid-month, a load before the read day, looks that skip the 8th; the sum is kept", function()
	local w = dayWorld()
	local g = guiScript(w)
	local function early(m) return m % 2 == 0 end
	-- the save starts on 2046-11-20: the starting point there
	local bills, booked = playDays(w, g, { 2046 * 12 + 10, 20 }, { 2047 * 12 + 1, 30 }, early, everyDay)
	if os.getenv("PI_DEBUG") then for _, l in ipairs(w.logs) do print(l) end end
	T.eq(w.logsWith("ledger 2046-11: starting point"), 1)
	T.eq(slice(w).snap.day, 8)
	T.eq(#bills, 3)
	T.eq(bills[1].last.partial, true, "from the 20th: part of a month")
	T.eq(bills[1].last.track, 16820, "the 20th to the 8th: the start of December only")
	T.eq(bills[2].last.track, A_MONTH.track); T.eq(bills[3].last.track, A_MONTH.track)
	T.eq(bills[3].last.vehicle, A_MONTH.vehicle)
	-- a reload on 2047-03-01 (a new GUI state): nothing read before the
	-- 8th, then the looks skip days (a fast game): the 9th
	g = guiScript(w)
	local n = w.logsWith("price_index: bill ")
	local more, booked2 = playDays(w, g, { 2047 * 12 + 2, 1 }, { 2047 * 12 + 2, 7 }, early, everyDay, true)
	T.eq(#more, 0, "not before the read day")
	T.eq(w.logsWith("price_index: bill "), n)
	local skip = function(_m, d) return d % 3 == 0 end
	local more2, booked3 = playDays(w, g, { 2047 * 12 + 2, 8 }, { 2047 * 12 + 4, 12 }, early, skip, true)
	T.eq(#more2, 3)
	for i, b in ipairs(more2) do
		T.eq(b.day, 9, "bill " .. i)
		T.eq(b.last.track, A_MONTH.track, "bill " .. i .. ": one month's worth, the 8th to the 9th too")
		T.eq(b.last.vehicle, A_MONTH.vehicle, "bill " .. i)
	end
	-- the sum from the starting point: every booking up to the last read
	-- counted once (nothing booked between the 9th and the 12th of May)
	local total, all = 0, booked.track + booked2.track + booked3.track
	for _, b in ipairs(bills) do total = total + b.last.track end
	for _, b in ipairs(more2) do total = total + b.last.track end
	T.eq(total, all)
end)

T.test("bill's time: due once 7 days of the game's clock's month are gone, whatever the date says; the uneven line", function()
	-- the date without a day, or on the 1st: read all the same
	for _, date in ipairs({ { year = 1950, month = 3 }, { year = 1950, month = 3, day = 1 } }) do
		local w = world()
		keys(w)
		api.util.getDefaultYearDuration = function() return 1461000 end
		api.engine.util.getCalendarDate = function() return date end
		w.gameTime = 5 * 121750 + 27999
		local g = guiScript(w)
		g.guiUpdate(nil, w.state, w.guiState)
		T.eq(#w.sent, 0, "not before the 7 days, a starting point either")
		w.gameTime = 5 * 121750 + 28000
		w.appTime = w.appTime + 3
		g.guiUpdate(nil, w.state, w.guiState)
		T.eq(#w.sent, 1); T.eq(w.sent[1].p.day, date.day); T.eq(w.sent[1].p.at, 636750)
	end
	-- the month's length unreadable: the known one, the crew still billed
	local w2 = world()
	api.util.getDefaultYearDuration = function() error("no") end
	local function at(ms, sn) sn.at = ms; return sn end
	ledgerEvent(guiScript(w2), w2, at(5 * 121750 + 28000, { n = 1, month = 100, year = 1950, vehicles = { RAIL = 1 } }))
	ledgerEvent(guiScript(w2), w2, at(6 * 121750 + 28000, { n = 2, month = 101, year = 1950, vehicles = { RAIL = 1 } }))
	T.eq(slice(w2).billedTo, 6); T.eq(#slice(w2).pending, 1)
	-- bill.uneven: tracks and roads against the last whole bill
	local last = { from = 100, to = 101, track = 30000, street = 70000 }
	local function res(t, st) return { nominal = { track = t, street = st } } end
	T.eq(bill.uneven(last, res(30000, 70000)), nil)
	T.eq(bill.uneven(last, res(30000, 94000)), nil, "x1.24")
	T.near(bill.uneven(last, res(50000, 100000)), 1.5, 1e-9)
	T.near(bill.uneven(last, res(15000, 35000)), 0.5, 1e-9)
	T.eq(bill.uneven(last, res(60000, 140000), 2), nil, "a month's worth against a month's worth")
	T.eq(bill.uneven(last, res(15000, 35000), 0.5), nil, "too short a time to compare")
	T.near(bill.uneven(last, res(15000, 35000), 0.75), 0.5, 1e-9, "shared out over one month, not less")
	T.eq(bill.uneven({ span = 0.5, track = 30000 }, res(90000, 0)), nil, "the last one too short")
	T.near(bill.uneven({ span = 1.5, track = 30000 }, res(60000, 0)), 3, 1e-9)
	T.eq(bill.uneven({ from = 100, to = 101, track = 500 }, res(5000, 0)), nil, "under UNEVEN_MIN")
	T.eq(bill.uneven({ from = 100, to = 101, track = 30000, partial = true }, res(90000, 0)), nil)
	T.eq(bill.uneven(nil, res(1, 1)), nil)
	T.eq(bill.uneven({}, res(1, 1)), nil)
	-- through the game script: a line, nothing held
	local w3 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	local y = 1990
	local m0 = y * 12
	ledgerEvent(guiScript(w3), w3, snap(m0, y, { ["RAIL.track"] = -10000 }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.track"] = -20000 }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 2, y, { ["RAIL.track"] = -30000 }))
	T.eq(w3.logsWith("upkeep x"), 0)
	slice(w3).pending = nil
	local s3 = snap(m0 + 3, y, { ["RAIL.track"] = -45000 })
	s3.day = 9
	ledgerEvent(guiScript(w3), w3, s3)
	T.eq(w3.logsWith("bill 1990-03..1990-04: track and road upkeep x1.50 a month against the last bill (1990-02..1990-03), tables read on day ? and day 9"), 1)
	T.eq(slice(w3).last.track, 15000, "billed as read")
	T.eq(slice(w3).snap.day, 9)
	-- not after a starting point (a clock gone back keeps the last bill)
	local back = snap(m0, y, { ["RAIL.track"] = -1000 })
	ledgerEvent(guiScript(w3), w3, back)
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.track"] = -2000 }))
	T.eq(w3.logsWith("upkeep x"), 1, "a part of a month is not compared")
end)

-- the probe is a test: with the development test tools on
local PROBE_FEATURES = { "price_index", "dev_tests" }

T.test("ledger probe: off with dev_tests off (the default): no line, no reads of its own", function()
	local w = dayWorld()
	w.names = PROBE_FEATURES
	local g = guiScript(w, PROBE_FEATURES)
	local reads = 0
	local real = ledger.readTable
	ledger.readTable = function(...) reads = reads + 1 return real(...) end
	local ok, err = pcall(function()
		local function early(m) return m % 12 == 1 end
		playDays(w, g, { 2046 * 12 + 11, 3 }, { 2047 * 12 + 1, 20 }, early, everyDay)
	end)
	ledger.readTable = real
	if not ok then error(err, 0) end
	T.eq(w.logsWith("ledger probe"), 0)
	T.truthy(reads <= 4, "the snapshots' reads only: " .. reads)
end)

T.test("ledger probe: the days the rows moved, one line after the month after next is read", function()
	local w = dayWorld()
	w.modParams.dev_tests = 2
	w.names = PROBE_FEATURES
	local g = guiScript(w, PROBE_FEATURES)
	local function early(m) return m % 12 == 1 end
	playDays(w, g, { 2046 * 12 + 11, 3 }, { 2047 * 12 + 1, 20 }, early, everyDay)
	T.eq(w.logsWith("ledger probe"), 1)
	local line
	for _, l in ipairs(w.logs) do if l:find("ledger probe", 1, true) then line = l end end
	-- January's start after the look,
	-- mid-month, the mod's bill after the 8th's read, February's start
	-- before the look
	T.truthy(line:find("2047-01-02 track -16,820", 1, true), line)
	T.truthy(line:find("2047-01-16 track -16,820, road -128,538", 1, true), line)
	T.truthy(line:find("2047-02-01 track -16,820", 1, true), line)
	T.truthy(line:find("snapshots sent 2046-12-08, 2047-01-08, 2047-02-08", 1, true), line)
	-- and no more lines in that GUI state
	playDays(w, g, { 2047 * 12 + 1, 21 }, { 2047 * 12 + 3, 10 }, early, everyDay)
	T.eq(w.logsWith("ledger probe"), 1)
end)

T.test("ledger probe: a resend is listed once; given up when no snapshot gets sent", function()
	local function run(failSend)
		local w = dayWorld()
		w.modParams.dev_tests = 2
		w.names = PROBE_FEATURES
		local g = guiScript(w, PROBE_FEATURES)
		local realSend = api.cmd.sendCommand
		if failSend then api.cmd.sendCommand = function() error("lost") end end
		local reads = 0
		local real = ledger.readTable
		ledger.readTable = function(...) reads = reads + 1 return real(...) end
		local m = 2046 * 12 + 10
		for i = 0, 5 do
			for _, d in ipairs({ 3, 9, 20 }) do
				local mm = m + i
				w.date = { year = math.floor(mm / 12), month = mm % 12 + 1, day = d }
				w.table()
				w.appTime = w.appTime + 40
				g.guiUpdate(nil, w.state, w.guiState)
			end
		end
		local after = reads
		w.appTime = w.appTime + 40
		g.guiUpdate(nil, w.state, w.guiState)
		ledger.readTable = real
		api.cmd.sendCommand = realSend
		local line
		for _, l in ipairs(w.logs) do if l:find("ledger probe", 1, true) then line = l end end
		return w, line, reads - after
	end
	-- the game script never takes the snapshot: sent on the 9th and again
	-- on the 20th, listed once a month
	local w, line, last = run(false)
	T.eq(w.logsWith("ledger probe"), 1)
	local tail1 = "snapshots sent 2046-11-09, 2046-12-09, 2047-01-09"
	T.eq(line:sub(-#tail1), tail1, line)
	T.eq(last, 1, "after the line: only the snapshot's own read")
	-- nothing ever sent: given up after four months
	local w2, line2, last2 = run(true)
	T.truthy(line2, "logged once it gave up")
	T.eq(w2.logsWith("ledger probe"), 1)
	T.truthy(line2:find("snapshots sent%s*$"), line2)
	T.eq(last2, 1, "the probe reads no more (the snapshot's read only)")
end)

T.test("bill: the insurance holds a surcharge whose nominal jumped x3, the crew is billed", function()
	-- the unit
	local last = { from = 100, to = 101, street = 100000, track = 5000 }
	local function res(v)
		return { nominal = { street = v, track = 100000, vmaint = 0, vehicle = 0, signal = 0 } }
	end
	T.eq(#bill.jumps(last, res(299999)), 0)
	local j = bill.jumps(last, res(300000))
	T.eq(#j, 1); T.eq(j[1].kind, "street"); T.eq(j[1].before, 100000); T.eq(j[1].now, 300000)
	T.eq(#bill.jumps(last, res(600000), 2), 1, "a month's worth against a month's worth")
	T.eq(#bill.jumps(last, res(500000), 2), 0)
	-- three halves in a little over a month against a half in less than one:
	-- vanilla's own rhythm, not held (not rounded); under a month as a month
	T.eq(#bill.jumps({ span = 0.9, street = 50000 }, res(150000), 1.02), 0)
	T.eq(#bill.jumps({ span = 0.9, street = 50000 }, res(150000), 1), 1)
	T.eq(#bill.jumps({ span = 0.9, street = 50000 }, res(100000), 0.5), 0)
	-- the span: game months, 1 when a time is missing
	T.eq(bill.span(121750, 365250, 121750), 2); T.eq(bill.span(0, 60875, 121750), 0.5)
	T.eq(bill.span(nil, 5, 100), 1); T.eq(bill.span(5, nil, 100), 1); T.eq(bill.span(5, 6, nil), 1)
	-- track from 5,000: under JUMP_MIN, a start from nearly nothing
	T.eq(#bill.jumps({ from = 100, to = 101, track = 5000 }, res(0)), 0)
	T.eq(#bill.jumps({ from = 100, to = 101, street = 100000, partial = true }, res(900000)), 0)
	T.eq(#bill.jumps(nil, res(900000)), 0)
	T.eq(#bill.jumps({}, res(900000)), 0)
	-- the running costs get no surcharge (D-20261124-05): a jump there has
	-- nothing to hold and no bill of ours behind it
	T.eq(#bill.jumps({ from = 100, to = 101, vehicle = 100000 },
		{ nominal = { vehicle = 900000, track = 0, street = 0, vmaint = 0, signal = 0 } }), 0)
	T.eq(#bill.jumps({ from = 100, to = 101, vmaint = 100000 },
		{ nominal = { vmaint = 900000, track = 0, street = 0, vehicle = 0, signal = 0 } }), 0, "the maintenance alike")
	-- through the game script
	local w = world()
	local y = 1990
	local m0 = y * 12
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["ROAD.street"] = -1000000 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["ROAD.street"] = -2000000 }, { RAIL = 1 }))
	T.eq(slice(w).last.partial, true, "the first bill after a starting point is no measure")
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["ROAD.street"] = -3000000 }, { RAIL = 1 }))
	T.eq(slice(w).last.partial, nil)
	T.eq(slice(w).last.street, 1000000, "nothing was booked: the rows are vanilla's")
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 3, y, { ["ROAD.street"] = -9000000 }, { RAIL = 1 }))
	T.eq(w.logsWith("WARNING bill 1990-03..1990-04: nominal x3 or more"), 1)
	T.eq(w.logsWith("street 1,000,000 -> 6,000,000 a month"), 1)
	local pend = slice(w).pending
	T.eq(#pend, 1)
	T.eq(pend[1].fixed, true, "only the crew: the road surcharge held")
	T.eq(slice(w).last.surcharge, 0)
	T.eq(w.logsWith("(held: "), 1)
	-- only the kind that jumped is held, the others are billed
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 4, y, { ["ROAD.street"] = -15000000, ["RAIL.track"] = -1000 }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 5, y, { ["ROAD.street"] = -21000000, ["RAIL.track"] = -101000 }, { RAIL = 1 }))
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 6, y, { ["ROAD.street"] = -45000000, ["RAIL.track"] = -201000 }, { RAIL = 1 }))
	local kinds = {}
	for _, c in ipairs(slice(w).pending) do kinds[#kinds + 1] = c.fixed and "crew" or c.kind end
	table.sort(kinds)
	T.eq(table.concat(kinds, ","), "crew,track")
	T.eq(slice(w).last.surcharge, bill.round(100000 * (P.priceAt(y) - 1)))
end)

T.test("ledger: a carrier with another's rows or journal value is read once, under the first", function()
	local w = world()
	keys(w)
	w.finance.header = T.mock.userdata({ "1900 - 2400" })
	local rows = { { K_RUN, { -60 } }, { K_INCOME, { 1000 } } }
	w.finance.rows[J.Carrier.ROAD] = rows
	w.finance.rows[J.Carrier.TRAM] = { { K_INCOME, { 1000 } }, { K_RUN, { -60 } } }
	w.finance.rows[J.Carrier.RAIL] = { { K_RUN, { -61 } } }
	local total, _, alias = ledger.readTable()
	T.eq(alias.TRAM, "ROAD")
	T.eq(alias.RAIL, nil, "one value off: its own")
	T.eq(total["TRAM.vehicle"], nil); T.eq(total["ROAD.vehicle"], -60); T.eq(total["RAIL.vehicle"], -61)
	-- carriers with nothing (all 0 or no rows) are not one another's
	w.finance.rows[J.Carrier.TRAM] = { { K_RUN, { 0 } } }
	w.finance.rows[J.Carrier.WATER] = { { K_RUN, { 0 } } }
	local _, _, a2 = ledger.readTable()
	T.eq(next(a2), nil)
	-- the same journal value for two carriers
	api.type.JournalEntry.Carrier = { ROAD = 0, RAIL = 1, TRAM = 0, OTHER = 3, AIR = 4, WATER = 5 }
	w.finance.rows[0] = rows
	local y3, _, a3 = ledger.readTable()
	T.eq(a3.TRAM, "ROAD"); T.eq(y3["TRAM.vehicle"], nil)
	-- in the snapshot
	local sn = ledger.snapshot(1, 1900 * 12, 1900)
	T.eq(sn.alias.TRAM, "ROAD")
end)

T.test("bill: an aliased carrier's crew and bookings go to the row it is read from", function()
	local prev = { month = 100, year = 1990, read = true, total = { ["ROAD.vehicle"] = -1000 } }
	local now = { month = 101, year = 1990, read = true, alias = { TRAM = "ROAD" },
		total = { ["ROAD.vehicle"] = -1000 - 500 - 300 - 200 }, vehicles = { ROAD = 1, TRAM = 2 } }
	-- 300 under ROAD and 200 under TRAM (an older version) are the mod's
	local res = compute(prev, now, { ["ROAD.vehicle"] = -300, ["TRAM.vehicle"] = -200 }, 2, 1, 1200)
	T.eq(res.nominal.vehicle, 500)
	T.eq(res.takenOut.vehicle, 500)
	for _, c in ipairs(res.charges) do T.eq(c.carrier, "ROAD") end
	T.eq(res.vehicles, 3)
	T.eq(res.fixed, 100 + 200)
	-- splitBooked: by the snapshot's number; one without (an older version's,
	-- by month or time) counts as in, however large its month
	local inT, later = bill.splitBooked({ { key = "A", amount = -1, n = 5 }, { key = "A", amount = -2, n = 6 },
		{ key = "A", amount = -4, at = 99 }, { key = "A", amount = -16, month = 22811 }, { amount = -8 } }, 6)
	T.eq(inT.A, -21); T.eq(#later, 1); T.eq(later[1].amount, -2)
	local all = bill.splitBooked(nil, 6)
	T.eq(next(all), nil)
	-- the other way round: read as ROAD's before, as its own now: no base
	-- for this month (not its whole total as one month)
	local p2 = { month = 101, year = 1990, read = true, alias = { TRAM = "ROAD" },
		total = { ["ROAD.vehicle"] = -2000, ["ROAD.income"] = 50 } }
	local n2 = { month = 102, year = 1990, read = true,
		total = { ["ROAD.vehicle"] = -2500, ["TRAM.vehicle"] = -90000,
			["ROAD.income"] = 60, ["TRAM.income"] = 7000 } }
	local r2 = compute(p2, n2, {}, 2, 1, 0)
	T.eq(r2.nominal.vehicle, 500)
	T.eq(r2.income.total, 10)
	local n3 = { month = 103, year = 1990, read = true,
		total = { ["ROAD.vehicle"] = -3000, ["TRAM.vehicle"] = -90100 } }
	T.eq(compute(n2, n3, {}, 2, 1, 0).nominal.vehicle, 600, "from the month after: its own")
end)

------------------------------------------------------------------------
-- builds of tracks and roads: the difference after the build (5.)
------------------------------------------------------------------------

local function buildParam(segments, costs, extra)
	local proposal = { proposal = { addedSegments = segments }, toAdd = {}, toRemove = {} }
	for k, v in pairs(extra or {}) do proposal[k] = v end
	return { [1] = proposal, [2] = { costs = costs } }
end
local TRACK_SEG = { type = 1, trackEdge = { trackType = 3 } }
local STREET_SEG = { type = 0, streetEdge = { streetType = 2 }, trackEdge = { trackType = -1 } }

local function buildEvents(w, s, param, before, after)
	w.balance = before
	s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", param)
	w.balance = after
	s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", param)
end

local function balanceWorld(year)
	local w = world()
	w.year = year
	api.engine.util.finance.getPlayersBalance = function(p) T.eq(p, 99); return w.balance end
	return w
end

T.test("builds: a track build is billed costs x (index - 1) in CONSTRUCTION / TRACK, from update", function()
	local w = balanceWorld(1950)
	local P50 = P.priceAt(1950)
	local s = guiScript(w)
	buildEvents(w, s, buildParam({ STREET_SEG, TRACK_SEG }, 100000), 1000000, 900000)
	T.eq(#journal(w), 0, "nothing sent inside the build's events")
	local pend = slice(w).pending
	T.eq(#pend, 1); T.eq(pend[1].kind, bill.BUILD_TRACK); T.eq(pend[1].amount, -bill.round(100000 * (P50 - 1)))
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -bill.round(100000 * (P50 - 1)))
	T.eq(j[1].entry.category.type, J.Type.CONSTRUCTION)
	T.eq(j[1].entry.category.construction, J.Construction.TRACK)
	T.eq(j[1].entry.category.carrier, J.Carrier.RAIL)
	T.eq(#(slice(w).bookedLog or {}), 0, "not among the maintenance bookings")
	T.eq(w.logsWith("WARNING build"), 0)
	-- a street build
	buildEvents(w, s, buildParam({ STREET_SEG }, 2000), 900000, 898000)
	guiScript(w).update(nil, w.state, 1)
	j = journal(w)
	T.eq(#j, 2)
	T.eq(j[2].entry.category.construction, J.Construction.STREET)
	T.eq(j[2].entry.category.carrier, J.Carrier.ROAD)
	T.eq(j[2].entry.amount, -bill.round(2000 * (P50 - 1)))
	-- the month's bill line counts them
	ledgerEvent(guiScript(w), w, snap(1950 * 12, 1950, {}))
	ledgerEvent(guiScript(w), w, snap(1950 * 12 + 1, 1950, {}))
	T.eq(w.logsWith("builds since the last bill: 2, charged 102,000"), 1)
	T.eq(slice(w).builds, nil)
end)

T.test("builds: constructions, nothing charged, no segments, 1900, and a balance that disagrees", function()
	local w = balanceWorld(1950)
	local s = guiScript(w)
	-- a station with its tracks: the year table prices it
	buildEvents(w, s, buildParam({ TRACK_SEG }, 500000, { toAdd = { { fileName = "station/rail/x.con" } } }), 1000, 0)
	-- a station bulldozed
	buildEvents(w, s, buildParam({ TRACK_SEG }, 500000, { toRemove = { 77 } }), 1000, 0)
	-- refunds and nothing
	buildEvents(w, s, buildParam({ TRACK_SEG }, -300), 1000, 1300)
	buildEvents(w, s, buildParam({ TRACK_SEG }, 0), 1000, 1000)
	buildEvents(w, s, { [1] = { proposal = {} }, [2] = { costs = 10 } }, 1000, 990)
	buildEvents(w, s, { [1] = { proposal = {} } }, 1000, 1000)
	buildEvents(w, s, "odd", 1000, 1000)
	buildEvents(w, s, buildParam({ TRACK_SEG }, "x"), 1000, 1000)
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0)
	T.eq(slice(w).inBuild, nil, "every post cleared its pre")
	-- the balance went down by more than the costs: told, billed on the costs
	buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 10000, 5000)
	T.eq(w.logsWith("WARNING build: charged 1,000 by the build's costs, the balance went down by 5,000"), 1)
	T.eq(#slice(w).pending, 1)
	-- infinite money (no balance): billed on the costs, nothing told
	slice(w).pending = nil
	buildEvents(w, s, buildParam({ STREET_SEG }, 1000), nil, nil)
	T.eq(#slice(w).pending, 1)
	-- 1900: index 1, nothing
	local w2 = balanceWorld(1900)
	buildEvents(w2, guiScript(w2), buildParam({ TRACK_SEG }, 100000), 1000000, 900000)
	T.eq(slice(w2).pending, nil)
	-- off: nothing
	local w3 = balanceWorld(1950)
	w3.modParams = { price_index = 1 }
	buildEvents(w3, guiScript(w3), buildParam({ TRACK_SEG }, 100000), 1000000, 900000)
	T.eq(slice(w3), nil)
end)

T.test("builds: a balance the build left as it was is not the player's: not billed, not told", function()
	local w = balanceWorld(1950)
	local s = guiScript(w)
	-- the mod's own or a town's streets: costs, but the player's balance stays
	buildEvents(w, s, buildParam({ STREET_SEG }, 40000), 500000, 500000)
	buildEvents(w, s, buildParam({ TRACK_SEG }, 40000), 500000, 500001)
	-- the mod's own farm (constructions in it): the balance stays, nothing told
	buildEvents(w, s, buildParam({ STREET_SEG }, 90000, { toAdd = { { fileName = "industry/farm.con" } } }), 500000, 500000)
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0)
	T.eq(slice(w).pending, nil)
	T.eq(w.logsWith("WARNING build"), 0)
	T.eq(slice(w).inBuild, nil)
	T.eq(slice(w).preBalances, nil, "every post took its pre's balance")
	-- a player's station with a balance that disagrees: not billed, not told
	buildEvents(w, s, buildParam({ TRACK_SEG }, 500000, { toAdd = { { fileName = "station/rail/x.con" } } }), 1000000, 100)
	T.eq(w.logsWith("WARNING build"), 0)
	-- the player's street right after: billed as before, nothing told
	buildEvents(w, s, buildParam({ STREET_SEG }, 2000), 900000, 898000)
	T.eq(#slice(w).pending, 1)
	T.eq(slice(w).pending[1].amount, -bill.round(2000 * (P.priceAt(1950) - 1)))
	T.eq(w.logsWith("WARNING build"), 0)
	-- only the pre's balance unread: billed on the costs
	slice(w).pending = nil
	buildEvents(w, s, buildParam({ STREET_SEG }, 2000), nil, 898000)
	T.eq(#slice(w).pending, 1)
	-- only the post's balance unread: billed on the costs, nothing told
	slice(w).pending = nil
	buildEvents(w, s, buildParam({ STREET_SEG }, 2000), 898000, nil)
	T.eq(#slice(w).pending, 1)
	T.eq(w.logsWith("WARNING build"), 0)
end)

T.test("builds: one inside another's pre and post reads its own balance, the outer one its own", function()
	local w = balanceWorld(1950)
	local s = guiScript(w)
	local P50 = P.priceAt(1950)
	-- outer: the player's street (-3000); inner: a town's street (balance stays)
	w.balance = 100000
	s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 3000))
	w.balance = 97000
	s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 500))
	s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ STREET_SEG }, 500))
	T.eq(slice(w).pending, nil, "the inner one left the balance: not billed")
	T.truthy(slice(w).inBuild ~= nil, "still inside the outer build")
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 0, "nothing sent inside the outer build")
	s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ STREET_SEG }, 3000))
	T.eq(#slice(w).pending, 1, "the outer one read against its own pre: billed")
	T.eq(slice(w).pending[1].amount, -bill.round(3000 * (P50 - 1)))
	T.eq(w.logsWith("WARNING build"), 0)
	T.eq(slice(w).inBuild, nil); T.eq(slice(w).preBalances, nil)
	-- outer: a town's (stays); inner: the player's track (-8000)
	slice(w).pending = nil
	w.balance = 50000
	s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 700))
	s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ TRACK_SEG }, 8000))
	w.balance = 42000
	s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ TRACK_SEG }, 8000))
	T.eq(#slice(w).pending, 1)
	T.eq(slice(w).pending[1].kind, bill.BUILD_TRACK)
	s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ STREET_SEG }, 700))
	T.eq(#slice(w).pending, 1, "the town's outer street is not billed off the inner charge")
	T.eq(w.logsWith("WARNING build"), 0)
end)

T.test("builds: a pre without its post is dropped after the hold, the next build reads its own", function()
	local w = balanceWorld(1950)
	local s = guiScript(w)
	local realTime = os.time
	local clock = 5000
	os.time = function() return clock end
	local ok, err = pcall(function()
		w.balance = 100000
		s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 1))
		-- a second pre at once with no post for the first: the post takes the last
		w.balance = 90000
		s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 1000))
		w.balance = 89000
		s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ STREET_SEG }, 1000))
		T.eq(#slice(w).pending, 1)
		T.eq(w.logsWith("WARNING build"), 0)
		T.eq(#slice(w).preBalances, 1, "the lost pre still open")
		-- 30 s on: the lost pre is gone, a build left as it was is not billed
		clock = 5030
		slice(w).pending = nil
		buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 89000, 89000)
		T.eq(slice(w).pending, nil)
		T.eq(slice(w).preBalances, nil)
		T.eq(slice(w).inBuild, nil)
		-- an older version's single value is never read
		slice(w).preBalance = 1
		w.balance = 89000
		s.handleEvent(nil, w.state, "", "apply_command", "onPostBuildProposal", buildParam({ STREET_SEG }, 1000))
		T.eq(slice(w).preBalance, nil)
		T.eq(slice(w).pending, nil, "no pre's balance kept, the balance readable: whose build it is cannot be told, not billed")
		T.eq(w.logsWith("WARNING build"), 0, "not compared with the old value")
		-- a pre without its post holds the bookings from itself, not from the
		-- later builds (the player's street at 5050)
		w.balance = 89000
		s.handleEvent(nil, w.state, "", "apply_command", "onPreBuildProposal", buildParam({ STREET_SEG }, 1))
		clock = 5050
		buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 89000, 88000)
		T.eq(slice(w).inBuild, 5030, "held from the lost pre's time")
		clock = 5059
		guiScript(w).update(nil, w.state, 1)
		T.eq(#journal(w), 0)
		clock = 5060
		guiScript(w).update(nil, w.state, 1)
		T.eq(#journal(w), 1, "sent 30 s after the lost pre, not 30 s after the street's")
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("builds: odd pre-balance entries in the state do not raise", function()
	local w = balanceWorld(1950)
	local s = guiScript(w)
	buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 10000, 10000)
	slice(w).preBalances = { "x", { at = "y" }, 5 }
	buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 10000, 9000)
	T.eq(#slice(w).pending, 1)
	-- not a list (a cycle cannot come: the saved state is serialised)
	slice(w).preBalances = "odd"
	buildEvents(w, s, buildParam({ STREET_SEG }, 1000), 9000, 8000)
	T.eq(#slice(w).pending, 2)
end)

T.test("builds: the segment list under its other names, userdata segments, a track type of -1 is a street", function()
	T.eq(bill.buildKind({ { proposal = { segmentsToAdd = { TRACK_SEG } } } }), bill.BUILD_TRACK)
	T.eq(bill.buildKind({ { proposal = { edgesToAdd = T.mock.userdata({ STREET_SEG }) } } }), bill.BUILD_STREET)
	T.eq(bill.buildKind({ { proposal = { addedSegments = { { trackEdge = { trackType = 0 } } } } } }), bill.BUILD_TRACK)
	T.eq(bill.buildKind({ { proposal = { addedSegments = { {} } } } }), bill.BUILD_STREET)
	-- TF3: type only; Public Roads' comp.roadType
	T.eq(bill.buildKind({ { proposal = { addedSegments = { { type = 1 } } } } }), bill.BUILD_TRACK)
	T.eq(bill.buildKind({ { proposal = { addedSegments = { { type = 0, comp = { roadType = "TRACK_TYPE" } } } } } }), bill.BUILD_TRACK)
	T.eq(bill.buildKind({ { proposal = { addedSegments = { { type = 0, comp = { roadType = "STREET" } } } } } }), bill.BUILD_STREET)
	local raising = setmetatable({}, { __index = function() error("no field") end })
	T.eq(bill.buildKind({ raising }), nil)
	T.eq(bill.buildKind(nil), nil)
end)

T.test("street and track templates, bridges, tunnels, crossings: not written at run time", function()
	local w, rep = vpWorld(2000)
	-- read-only in game: a write raises
	local writes = 0
	local tpl = setmetatable({}, { __index = { cost = 180 }, __newindex = function() writes = writes + 1; error("cannot write to read only member 'cost'") end })
	api.res.streetTemplateRep = { getAll = function() return { [20] = "track/standard.street_template" } end, get = function() return tpl end,
		getName = function() return "track/standard.street_template" end }
	-- an older version's entries in the state are left alone
	w.state.data = { f = { price_index = { prices = { street = { stamp = "load-1", factor = 1, year = 2000, tried = 2000 } } } }, v = { price_index = 1 } }
	guiScript(w).update(nil, w.state, 1)
	T.eq(writes, 0)
	T.eq(prices(rep).coach, round(48441 * 1.015 ^ 100))
	T.eq(w.logsWith("not written"), 0)
	T.eq(w.logsWith("street and track"), 0)
	T.eq(w.logsWith("catalogue prices 2000 (after load): price index 4.432 (1.5% a year) | vehicle models "), 1)
end)

-- D-20261117-05: vanilla's inflation setting as the indices' speed, told
-- in the feature's text, the mod list (generate.lua META) and the mod.io
-- page, ja and en
T.test("texts: the inflation setting's meaning in AoM, everywhere the indices are described", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local f = T.feature("price_index")
	for _, lang in ipairs({ "ja", "en" }) do
		T.truthy(f.description[lang]:find(P.EXPLAIN[lang], 1, true), lang .. ": explanation")
		T.truthy(f.description[lang]:find(P.levelsText(lang), 1, true), lang .. ": levels")
		-- a change mid-game is not supported, so not told (D-20261126-16)
		T.eq(f.description[lang]:find(P.CHANGE_NOTE[lang], 1, true), nil, lang .. ": no word on a level changed mid-save")
	end
	local G = dofile(T.root .. "/tools/generate.lua")
	-- the mod list and mod.io (the same text): what the setting does, the
	-- numbers left to the settings and the AoM window
	T.truthy(G.META.features.price_index.ja:find("上がる速さは、ゲームプレイ設定の「インフレ」で選べます。", 1, true))
	T.truthy(G.META.features.price_index.en:find("The gameplay setting \"Inflation\" sets how fast prices and wages rise.", 1, true))
	local md = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	T.eq(md:find("インフレ係数", 1, true), nil)
	T.eq(md:find("詳細設定", 1, true), nil)
	-- a change mid-save is not supported, so not told (D-20261126-16)
	T.eq(md:find(P.CHANGE_NOTE.ja, 1, true), nil); T.eq(md:find(P.CHANGE_NOTE.en, 1, true), nil)
	T.eq(md:find("inflation factor setting is ignored", 1, true), nil)
end)

-- D-20261216-03: the bank's loan offers follow the price index, so every
-- place that lists what the index applies to names them too; the economy
-- tab's row gives the value only (the 1900 amount x the index), since
-- "rises with the index" would read as on top of vanilla's growth by year
T.test("texts: the bank's loan offers in the description, mod.io, the summary and the economy tab", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local f = T.feature("price_index")
	local line = {
		ja = "銀行の融資のオファーの額（融資総額）も、物価指数に合わせて上がります（1900年の額 × 物価指数）。",
		en = "The bank's loan offers also rise with the price index (the 1900 amount x the index).",
	}
	for _, lang in ipairs({ "ja", "en" }) do
		local at = f.description[lang]:find(line[lang], 1, true)
		T.truthy(at, lang .. ": the loan sentence")
		T.truthy(at < f.description[lang]:find(P.EXPLAIN[lang], 1, true), lang .. ": before the explanation")
	end
	local G = dofile(T.root .. "/tools/generate.lua")
	T.truthy(G.META.features.price_index.ja:find("銀行の融資の額も物価とともに上がり、収入の多い会社ではさらに増えます。", 1, true))
	T.truthy(G.META.features.price_index.en:find("The bank's loan offers rise with prices too, and further for a company with a large income.", 1, true))
	-- D-20261216-21: the company's income sentence follows the loan one
	local income = {
		ja = "収入の多い会社では、4種類のオファーを1つずつ合わせた額が、直近12か月の運賃・貨物の収入のおよそ50%になるまで引き上げます。",
		en = " For a company with a large income, the offers are raised so that one of each of the four kinds would add up to about 50% of the last 12 months' fare and freight income.",
	}
	for _, lang in ipairs({ "ja", "en" }) do
		T.truthy(f.description[lang]:find(line[lang] .. income[lang], 1, true), lang .. ": the income sentence after the loan one")
	end
	-- the economy tab: right after the price index's row, shown as its group's rows are
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local rows
	for _, t in ipairs(tabs.TABS) do
		if t.key == "economy" then
			for _, g in ipairs(t.groups or {}) do
				if g.title and g.title.ja == "物価" then rows = g.rows end
			end
		end
	end
	T.truthy(rows, "the prices group")
	local vi
	for i, r in ipairs(rows) do
		if r.cond.ja == "物価指数" then vi = i end
	end
	T.truthy(vi, "the price index's row")
	local r = rows[vi + 1]
	T.eq(r.cond.ja, "銀行の融資"); T.eq(r.cond.en, "Bank loans")
	T.eq(r.res.ja, "オファーの額は、物価指数に合わせて上がります。収入の多い会社ではさらに上がり、4種類（$〜$$$$）を1つずつ借りると、合計が直近12か月の運賃と貨物の収入のおよそ{1}%になります")
	T.eq(r.res.en, "The offers rise with the price index. For a company with a large income they rise further: one of each of the four kinds ($ to $$$$) adds up to about {1}% of the last 12 months' fare and freight income")
	T.eq(r.values()[1], "50", "{1}: loans.lua's INCOME_SHARE in percent")
	T.eq(table.concat(r.needs, ","), "price_index")
	T.eq(r.whenOn, nil, "shown as the group's other rows")
end)

-- U9 (D-20261216-09) / U6 (D-20261216-17): buses and trucks pay x0.4 and
-- trams x0.7 of the crew, so every place that tells the crew amount says
-- so (one amount for every vehicle would no longer add up to the bill):
-- the economy tab's row, the setting's tooltip, the description, mod.io
-- and the summary
T.test("texts: the crew cost's x0.4 for buses and trucks and x0.7 for trams in the economy tab, the setting, the description, mod.io and the summary", function()
	local f = T.feature("price_index")
	T.truthy(f.description.ja:find("毎月請求します。バス・トラックは0.4倍、トラムは0.7倍です。", 1, true), "description ja")
	T.truthy(f.description.en:find("; buses and trucks pay x0.4, trams x0.7.", 1, true), "description en")
	local tip
	for _, p in ipairs(f.params) do
		if p.key == "fixed_cost" then tip = p.tooltip end
	end
	T.truthy(tip, "the fixed_cost setting")
	T.truthy(tip.ja:find("バス・トラックは0.4倍、トラムは0.7倍です。", 1, true), "tooltip ja")
	T.truthy(tip.en:find("Buses and trucks pay x0.4, trams x0.7.", 1, true), "tooltip en")
	-- the 1900 coach comparison is gone: the coach is a bus and pays less
	T.eq(tip.ja:find("馬車", 1, true), nil); T.eq(tip.en:find("coach", 1, true), nil)
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local r
	for _, t in ipairs(tabs.TABS) do
		if t.key == "economy" then
			for _, g in ipairs(t.groups or {}) do
				for _, row in ipairs(g.rows or {}) do
					if row.cond and row.cond.ja == "車両1台ごとの乗務員の固定費" then r = row end
				end
			end
		end
	end
	T.truthy(r, "the crew row")
	T.truthy(r.res.ja:find("に分けて請求します。バス・トラックは0.4倍、トラムは0.7倍です。", 1, true), "economy ja")
	T.truthy(r.res.en:find("billed in monthly parts. Buses and trucks pay x0.4, trams x0.7. ", 1, true), "economy en")
	-- D-20261126-22 (user, 2026-12-18): the row shows the factors only, with no
	-- note on which vehicles they cover
	T.eq(r.res.ja:find("馬車を含む", 1, true), nil, "economy ja: no 馬車を含む")
	T.eq(r.res.en:find("horse", 1, true), nil, "economy en: no horse")
	local G = dofile(T.root .. "/tools/generate.lua")
	T.truthy(G.META.features.price_index.ja:find("車両1台ごとに、乗務員の固定費も毎月かかります。", 1, true), "summary ja")
	T.truthy(G.META.features.price_index.en:find("Every vehicle also pays a fixed crew cost each month.", 1, true), "summary en")
	local md = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	-- the old half is gone from every crew text
	local crewTexts = { f.description.ja, f.description.en, tip.ja, tip.en, r.res.ja, r.res.en,
		G.META.features.price_index.ja, G.META.features.price_index.en }
	for i, t in ipairs(crewTexts) do
		T.eq(t:find("半分", 1, true), nil, "no 半分 " .. i)
		T.eq(t:find("half", 1, true), nil, "no half " .. i)
	end
	for _, l in ipairs({ "その半分", "は半分です", "pay half", "half for buses" }) do
		T.eq(md:find(l, 1, true), nil, "mod.io: " .. l)
	end
	-- the numbers the texts name are the factors the bill uses: a factor
	-- changed in core/price_index.lua without its texts fails here
	local function x(v) return (string.format("%g", v)) end
	local road, tram = x(P.crewFactor("ROAD")), x(P.crewFactor("TRAM"))
	local function has(t, what, tag) T.truthy(t:find(what, 1, true), tag .. ": " .. what) end
	has(f.description.ja, "バス・トラックは" .. road .. "倍、トラムは" .. tram .. "倍です。", "description ja")
	has(tip.ja, "バス・トラックは" .. road .. "倍、トラムは" .. tram .. "倍です。", "tooltip ja")
	has(r.res.ja, "バス・トラックは" .. road .. "倍、トラムは" .. tram .. "倍です", "economy ja")
	has(f.description.en, "buses and trucks pay x" .. road .. ", trams x" .. tram .. ".", "description en")
	has(tip.en, "Buses and trucks pay x" .. road .. ", trams x" .. tram .. ".", "tooltip en")
	has(r.res.en, "pay x" .. road .. ", trams x" .. tram, "economy en")
end)

-- D-20261126-16: switching a region or a feature's setting mid-game is
-- out of scope, so the setting's text says nothing about doing it
T.test("texts: the setting's description says nothing about changing it mid-game", function()
	local f = T.feature("price_index")
	for _, w in ipairs({ "途中", "読み直して" }) do
		T.eq(f.description.ja:find(w, 1, true), nil, "ja: " .. w)
	end
	for _, w in ipairs({ "running save", "reload the save" }) do
		T.eq(f.description.en:find(w, 1, true), nil, "en: " .. w)
	end
end)

------------------------------------------------------------------------
-- rail passenger cars (D-20261201-13): their running costs written as
-- nominal x (0.4 x price index + 0.6 x wage index), every other vehicle's
-- (freight trains among them) as before
------------------------------------------------------------------------

local TM = { TRAIN = 1, ELECTRIC_TRAIN = 2, TRAM = 3, ELECTRIC_TRAM = 4, TRAM_TRACK = 5, ELECTRIC_TRAM_TRACK = 6, BUS = 7, TRUCK = 8, SHIP = 9 }
local PAX_ID = 0

-- the enums and the passenger cargo id as the engine hands them out
local function railEnums()
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.enum.TransportMode = TM
	api.type.enum.TransportVehicleState = { IN_DEPOT = 0, EN_ROUTE = 1, AT_TERMINAL = 2, GOING_TO_DEPOT = 3 }
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return PAX_ID end }
end

local function lc(capacity, classes, types)
	return { cargoEntry = { capacity = capacity, cargoTypeSet = { cargoClassesIncluded = classes or {}, cargoTypesIncluded = types or {} } } }
end
-- a model's transportVehicle: carrier name, mode names, load configs (one
-- compartment)
local function tvOf(carrier, modes, configs)
	local m = {}
	for i, n in ipairs(modes or {}) do m[i] = TM[n] end
	return { carrier = carrier and CARRIER_ENUM[carrier] or nil, transportModes = m,
		compartments = configs and { { loadConfigs = configs } } or {} }
end
local SEATS = { lc(40, { "PASSENGERS" }) }
local GOODS = { lc(20, { "PIECE_GOODS", "BULK" }) }
local function carModel(tv, price, running)
	return { transportVehicle = tv, cost = { price = price }, maintenance = { lifespan = 36525, runningCosts = running } }
end
-- ids 10.. in this order
local function railFleet()
	return {
		{ "vehicle/train/coach.mdl", carModel(tvOf("RAIL", { "TRAIN" }, SEATS), 30000, 10000) },
		{ "vehicle/train/emu.mdl", carModel(tvOf("RAIL", { "ELECTRIC_TRAIN" }, SEATS), 80000, 20000) },
		{ "vehicle/train/loco.mdl", carModel(tvOf("RAIL", { "TRAIN" }), 90000, 30000) },
		{ "vehicle/train/wagon.mdl", carModel(tvOf("RAIL", { "TRAIN" }, GOODS), 20000, 4000) },
		{ "vehicle/train/lightrail.mdl", carModel(tvOf("RAIL", { "TRAIN", "ELECTRIC_TRAM" }, SEATS), 50000, 12000) },
		{ "vehicle/tram/tram.mdl", carModel(tvOf("TRAM", { "ELECTRIC_TRAM" }, SEATS), 40000, 9000) },
		{ "vehicle/bus/bus.mdl", carModel(tvOf("ROAD", { "BUS" }, SEATS), 20000, 6000) },
		{ "vehicle/ship/ferry.mdl", carModel(tvOf("WATER", { "SHIP" }, SEATS), 200000, 50000) },
		-- seats and cargo both: a passenger car
		{ "vehicle/train/mail_coach.mdl", carModel(tvOf("RAIL", { "TRAIN" }, { lc(20, { "PASSENGERS" }), lc(10, { "MAIL" }) }), 30000, 8000) },
		-- seats by the passenger cargo type (many mods' files)
		{ "vehicle/train/modded_coach.mdl", carModel(tvOf("RAIL", { "TRAIN" }, { lc(50, {}, { "PASSENGERS" }) }), 30000, 11000) },
		-- a passenger config of capacity 0: no seats
		{ "vehicle/train/empty_coach.mdl", carModel(tvOf("RAIL", { "TRAIN" }, { lc(0, { "PASSENGERS" }) }), 30000, 7000) },
	}
end
local COACH, EMU, LOCO, WAGON, LIGHTRAIL, TRAM, BUS, FERRY, MAILCOACH, MODCOACH, EMPTYCOACH = 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20
local NOMINAL = { [COACH] = 10000, [EMU] = 20000, [LOCO] = 30000, [WAGON] = 4000, [LIGHTRAIL] = 12000, [TRAM] = 9000,
	[BUS] = 6000, [FERRY] = 50000, [MAILCOACH] = 8000, [MODCOACH] = 11000, [EMPTYCOACH] = 7000 }
local PASS = { [COACH] = true, [EMU] = true, [MAILCOACH] = true, [MODCOACH] = true }

local function railWorld(year, stamp)
	local w = world()
	w.year = year
	railEnums()
	w.genericRep({ { MARKER, { status = "applied", stamp = stamp or "load-1" } } })
	return w, modelRep(w, railFleet())
end

local function F(y) return VP.railPassFactor(P.priceAt(y), P.wageAt(y)) end

T.test("rail passenger cars: the factor, its share in one place", function()
	T.eq(VP.RAIL_PASS_WAGE_SHARE, 0.6)
	T.eq(VP.wageSharePercent(), 60)
	T.near(VP.railPassFactor(2.57, 4.79), 0.4 * 2.57 + 0.6 * 4.79, 1e-12)
	-- 1953 in the spec's numbers: x 1.52 against the price index alone
	T.near(VP.railPassFactor(2.57, 4.79) / 2.57, 1.52, 0.005)
	-- wage index = price index: the price index, as before
	for _, x in ipairs({ 1, 1.5, 2.105, 6 }) do T.near(VP.railPassFactor(x, x), x, 1e-12) end
	T.eq(VP.railPassFactor(2, nil), 2, "no wage index: the price index")
	-- the share moved: the factor follows
	VP.RAIL_PASS_WAGE_SHARE = 0.5
	local ok, err = pcall(function()
		T.near(VP.railPassFactor(2, 4), 3, 1e-12)
		T.eq(VP.wageSharePercent(), 50)
	end)
	VP.RAIL_PASS_WAGE_SHARE = 0.6
	if not ok then error(err, 0) end
end)

T.test("rail passenger cars: told from locomotives, wagons, light rail, trams, buses and ships", function()
	world()
	railEnums()
	local function yes(tv) return (VP.railPassenger(tv)) end
	local function why(tv) return select(2, VP.railPassenger(tv)) end
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, SEATS)), true, "a coach")
	T.eq(yes(tvOf("RAIL", { "ELECTRIC_TRAIN" }, SEATS)), true, "a multiple unit's car")
	T.eq(why(tvOf("RAIL", { "TRAIN" })), "no seats", "a locomotive")
	T.eq(why(tvOf("RAIL", { "TRAIN" }, GOODS)), "no seats", "a wagon")
	T.eq(why(tvOf("RAIL", { "TRAIN", "TRAM_TRACK" }, SEATS)), "light rail")
	T.eq(why(tvOf("RAIL", { "ELECTRIC_TRAM" }, SEATS)), "light rail")
	T.eq(why(tvOf("TRAM", { "ELECTRIC_TRAM" }, SEATS)), "not rail", "a tram")
	T.eq(why(tvOf("ROAD", { "BUS" }, SEATS)), "not rail", "a bus")
	T.eq(why(tvOf("WATER", { "SHIP" }, SEATS)), "not rail", "a ship")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, { lc(20, { "PASSENGERS" }), lc(10, { "MAIL" }) })), true, "seats and cargo")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, { lc(20, { "PASSENGERS", "MAIL" }) })), true, "one config for both")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, { lc(50, {}, { "PASSENGERS" }) })), true, "the passenger type by name")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, { lc(50, {}, { PAX_ID }) })), true, "the passenger type by id")
	T.eq(why(tvOf("RAIL", { "TRAIN" }, { lc(0, { "PASSENGERS" }) })), "no seats", "capacity 0")
	T.eq(why(tvOf("RAIL", { "TRAIN" }, { lc(nil, { "PASSENGERS" }) })), "no seats", "no capacity")
	T.eq(why(tvOf("RAIL", { "TRAIN" }, { { cargoEntry = {} } })), "no seats", "no cargo set")
	-- unreadable: never a passenger car
	T.eq(why(nil), "not rail")
	T.eq(why({}), "not rail", "no carrier")
	T.eq(why(tvOf("RAIL", {}, SEATS)), "modes unread", "no mode read")
	T.eq(why({ carrier = CARRIER_ENUM.RAIL, compartments = { { loadConfigs = SEATS } } }), "modes unread")
	-- the engine's lists as userdata
	local ud = T.mock.userdata
	T.eq(yes({ carrier = CARRIER_ENUM.RAIL, transportModes = ud({ TM.TRAIN }),
		compartments = ud({ { loadConfigs = ud({ { cargoEntry = { capacity = 30, cargoTypeSet = { cargoClassesIncluded = ud({ "PASSENGERS" }) } } } }) } }) }), true, "userdata lists")
	-- fields that raise when read (an engine object)
	local raising = setmetatable({}, { __index = function() error("no such member") end })
	T.eq(why(raising), "not rail")
	-- the engine's walk of the set where it can be called (vanilla's
	-- store): an exclusion counts, the names do not
	api.res.cargoTypeRep.forEachCargoType = function(set, fn)
		for _, c in ipairs(set.cargoClassesIncluded or {}) do
			if c == "PASSENGERS" and not set.excludePax then fn(PAX_ID) elseif c == "UNIVERSAL" then fn(PAX_ID); fn(5) end
		end
	end
	local excl = lc(30, { "PASSENGERS" }); excl.cargoEntry.cargoTypeSet.excludePax = true
	T.eq(why(tvOf("RAIL", { "TRAIN" }, { excl })), "no seats", "the walk decides")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, { lc(30, { "UNIVERSAL" }) })), true, "a class holding passengers")
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, SEATS)), true)
	-- the walk raising: by name again
	api.res.cargoTypeRep.forEachCargoType = function() error("not here") end
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, SEATS)), true, "by name when the walk fails")
	-- no passenger id: by name
	api.res.cargoTypeRep.getPassengerCargoTypeId = function() error("not ready") end
	T.eq(yes(tvOf("RAIL", { "TRAIN" }, SEATS)), true, "by name without the id")
	T.eq(why(tvOf("RAIL", { "TRAIN" }, GOODS)), "no seats")
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return PAX_ID end }
	-- the enums missing: nobody is one
	api.type.enum.TransportMode = nil
	T.eq(why(tvOf("RAIL", { "TRAIN" }, SEATS)), "modes unread")
	api.type.enum.Carrier = nil
	T.eq(why(tvOf("RAIL", { "TRAIN" }, SEATS)), "not rail")
end)

T.test("rail passenger cars: running costs x (0.4 P + 0.6 W), everything else x P, prices x P", function()
	local w, rep = railWorld(1950)
	guiScript(w).update(nil, w.state, 1)
	local P50, F50 = P.priceAt(1950), F(1950)
	T.truthy(F50 > P50 + 0.1, "the wage index grows faster")
	for id, n in pairs(NOMINAL) do
		local want = PASS[id] and round(n * F50) or round(n * P50)
		T.eq(rep.maint(id).runningCosts, want, rep.getName(id))
	end
	-- purchase prices: the price index for all, the passenger cars too
	T.eq(rep.cost(COACH).price, round(30000 * P50))
	T.eq(rep.cost(EMU).price, round(80000 * P50))
	T.eq(rep.cost(LOCO).price, round(90000 * P50))
	T.near(slice(w).prices.running_pass.factor, F50, 1e-12)
	T.near(slice(w).prices.running.factor, P50, 1e-12)
	T.near(slice(w).prices.vehicle.factor, P50, 1e-12)
	T.eq(w.logsWith(string.format("rail passenger running costs x %.3f 4: 4 written, 0 left", F50)), 1)
	T.eq(w.logsWith("vehicle running costs 7: 7 written, 0 left"), 1)
	T.eq(w.logsWith("WARNING"), 0)
end)

T.test("rail passenger cars: a freight train costs to the unit what it did", function()
	-- before this change every vehicle's running costs were nominal x P:
	-- the locomotive and the wagon still are, every year
	for _, y in ipairs({ 1900, 1925, 1953, 1980, 2020 }) do
		local w, rep = railWorld(y)
		guiScript(w).update(nil, w.state, 1)
		T.eq(rep.maint(LOCO).runningCosts, round(30000 * P.priceAt(y)), "loco " .. y)
		T.eq(rep.maint(WAGON).runningCosts, round(4000 * P.priceAt(y)), "wagon " .. y)
		T.eq(rep.cost(LOCO).price, round(90000 * P.priceAt(y)), "loco price " .. y)
	end
end)

T.test("rail passenger cars: a new year writes nominal x the new mix, not from last year's value", function()
	local w, rep = railWorld(1950)
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.maint(COACH).runningCosts, round(10000 * F(1950)))
	for _, y in ipairs({ 1951, 1990, 2040, 1960, 2100, 1900 }) do
		w.year = y
		guiScript(w).update(nil, w.state, 1)
		T.eq(rep.maint(COACH).runningCosts, round(10000 * F(y)), "coach " .. y)
		T.eq(rep.maint(EMU).runningCosts, round(20000 * F(y)), "emu " .. y)
		T.eq(rep.maint(LOCO).runningCosts, round(30000 * P.priceAt(y)), "loco " .. y)
	end
	T.eq(w.logsWith(string.format("rail passenger running costs x %.3f 4: 4 written", F(1951))), 1)
	-- a reload: the resources nominal again, not x the mix twice
	w.year = 2000
	guiScript(w).update(nil, w.state, 1)
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	rep = modelRep(w, railFleet())
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.maint(COACH).runningCosts, round(10000 * F(2000)))
	T.eq(rep.maint(LOCO).runningCosts, round(30000 * P.priceAt(2000)))
end)

T.test("rail passenger cars: 1900 and inflation \"None\" write nothing, as before", function()
	local w, rep = railWorld(1900)
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0)
	T.eq(slice(w).prices.running_pass.factor, 1)
	-- None: neither index rises, so 1980 is nominal too
	w, rep = railWorld(1980)
	api.engine.config.getModParams = function() return { [""] = { [P.SETTING_KEY] = 1 }, hummer_age_of_mobility = w.modParams } end
	P._resetForTests()
	guiScript(w).update(nil, w.state, 1)
	T.eq(rep.writes, 0, "nothing written")
	for id, n in pairs(NOMINAL) do T.eq(rep.maint(id).runningCosts, n, rep.getName(id)) end
	T.eq(slice(w).prices.running_pass.factor, 1)
	P._resetForTests()
end)

T.test("rail passenger cars: a game without any is no fault", function()
	local w, rep = runWorld(1950)
	railEnums()
	guiScript(w).update(nil, w.state, 1)
	T.eq(w.logsWith("WARNING"), 0)
	T.eq(running(rep).coach, round(16147 * P.priceAt(1950)))
	T.eq(w.logsWith(string.format("rail passenger running costs x %.3f 0: 0 written, 0 left", F(1950))), 1)
	T.near(slice(w).prices.running_pass.factor, F(1950), 1e-12)
end)

-- a train of the given model ids (state: TransportVehicleState name)
local function train(w, e, ids, state)
	local parts = {}
	for i, id in ipairs(ids) do parts[i] = { part = { modelId = id }, purchaseTime = 0 } end
	w.add(e, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.RAIL, state = api.type.enum.TransportVehicleState[state or "EN_ROUTE"],
		transportVehicleConfig = { vehicles = T.mock.userdata(parts) } })
end

T.test("rail passenger cars: the bill's numbers in month_summary.v and the bill line", function()
	local w = railWorld(1950)
	keys(w)
	guiScript(w).update(nil, w.state, 1)
	-- a loco with 3 coaches, a multiple unit of 2 in a depot, a freight
	-- train, a light rail car, a tram
	train(w, 501, { LOCO, COACH, COACH, MAILCOACH })
	train(w, 502, { EMU, EMU }, "IN_DEPOT")
	train(w, 503, { LOCO, WAGON, WAGON })
	train(w, 504, { LIGHTRAIL })
	w.add(505, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.TRAM, transportVehicleConfig = { vehicles = { { part = { modelId = TRAM } } } } })
	local m0 = 1950 * 12
	local a = snap(m0, 1950, {}, { RAIL = 4, TRAM = 1 }); a.at = 1000
	local b = snap(m0 + 1, 1950, {}, { RAIL = 4, TRAM = 1 }); b.at = 1100
	ledgerEvent(guiScript(w), w, a)
	ledgerEvent(guiScript(w), w, b)
	local v = slice(w).month_summary.v
	local P50, F50 = P.priceAt(1950), F(1950)
	T.near(v.factor_rail_pass, F50, 1e-12)
	T.near(v.factor_other, P50, 1e-12)
	T.eq(v.rail_pass_n, 5, "3 cars + 2 in a depot; locos, wagons, light rail and the tram not")
	-- out of a depot only: two coaches and the mail coach, from the nominal
	T.eq(v.rail_pass_extra, bill.round((10000 + 10000 + 8000) * (F50 - P50) / 12))
	local n = 0
	for _ in pairs(v) do n = n + 1 end
	T.truthy(n <= 40, "the recorder's limit: " .. n)
	T.eq(w.logsWith(string.format("running costs in the models x %.3f (1950), rail passenger cars x %.3f (1950): 5 cars (2 in a depot), about %s a month",
		P50, F50, (tostring(v.rail_pass_extra):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")))), 1)
	-- the crew and the other bills as before: nothing for the cars here
	for _, c in ipairs(journal(w)) do
		T.eq(c.entry.category.maintenance, J.Maintenance.VEHICLE, "the crew only")
	end
end)

T.test("rail passenger cars: no numbers while nothing is written under this load", function()
	local w = railWorld(1950)
	w.genericRep({ { MARKER, { status = "none" } } })
	keys(w)
	guiScript(w).update(nil, w.state, 1)
	train(w, 501, { COACH })
	local m0 = 1950 * 12
	local a = snap(m0, 1950, {}, { RAIL = 1 }); a.at = 1000
	local b = snap(m0 + 1, 1950, {}, { RAIL = 1 }); b.at = 1100
	ledgerEvent(guiScript(w), w, a)
	ledgerEvent(guiScript(w), w, b)
	local v = slice(w).month_summary.v
	T.eq(v.factor_rail_pass, nil); T.eq(v.factor_other, nil)
	T.eq(v.rail_pass_n, 1, "the cars are counted all the same")
	T.eq(v.rail_pass_extra, nil, "no estimate without the factors")
	T.eq(w.logsWith("running costs in the models: not written yet, rail passenger cars not written yet: 1 cars (0 in a depot)"), 1)
end)

T.test("rail passenger cars: the fleet count (nil, empty, unknown models)", function()
	local w, rep = railWorld(1950)
	T.eq(VP.fleet(nil, 1), nil, "no modelRep")
	T.eq(VP.fleet(rep, 1).n, 0, "no vehicles")
	train(w, 501, { COACH, 999, LOCO })
	w.add(502, "TRANSPORT_VEHICLE", {})
	local f = VP.fleet(rep, 1)
	T.eq(f.n, 1); T.eq(f.depot, 0); T.eq(f.nominal, 10000)
	-- written x 2: the nominal read back through the factor
	rep.maint(COACH).runningCosts = 20000
	T.eq(VP.fleet(rep, 2).nominal, 10000)
	api.engine.forEachEntityWithComponent = function() error("std::exception") end
	T.eq(VP.fleet(rep, 1), nil, "vehicles not listed")
end)

T.test("rail passenger cars: the read-only readout for eval", function()
	local w, rep = railWorld(1953)
	guiScript(w).update(nil, w.state, 1)
	train(w, 501, { LOCO, COACH, EMU })
	-- AoM's game script state as the GAME_SCRIPT component holds it
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		T.eq(name, "hummer_age_of_mobility::/age_of_mobility.gs"); return 700 end }
	w.add(700, "GAME_SCRIPT", { state = w.state:get() })
	local writes = rep.writes
	local r = VP.readout()
	T.eq(rep.writes, writes, "nothing written")
	T.eq(r.share, 0.6)
	T.near(r.factor_rail_pass, F(1953), 1e-12)
	-- (another load's factor is not what the models carry: below)
	T.near(r.factor_other, P.priceAt(1953), 1e-12)
	T.eq(r.running_pass.thisLoad, true); T.eq(r.running_pass.year, 1953)
	T.eq(r.models.rail_pass, 4); T.eq(r.models["light rail"], 1); T.eq(r.models["no seats"], 3)
	T.eq(r.rail_pass_n, 2)
	T.truthy(r.sample ~= nil and PASS[r.sample.id], "a sample car")
	-- a new load not written yet: the factors recorded are not the models'
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-9" } } })
	r = VP.readout()
	T.eq(r.running_pass.thisLoad, false)
	T.eq(r.factor_rail_pass, nil); T.eq(r.factor_other, nil)
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-1" } } })
	-- no state: the models and cars all the same, the reason told
	api.engine.system.gameScriptSystem = nil
	r = VP.readout()
	T.truthy(r.state:find("not read", 1, true))
	T.eq(r.factor_rail_pass, nil)
	T.eq(r.rail_pass_n, 2)
end)

T.test("rail passenger cars: the AoM window's row takes the share from the model", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local found = 0
	for _, tab in ipairs(tabs.TABS) do
		for _, g in ipairs(tab.groups or {}) do
			for _, r in ipairs(g.rows or {}) do
				if type(r.res) == "table" and tostring(r.res.en):find("rise with the wage index, which grows faster than prices", 1, true) then
					found = found + 1
					T.eq(r.values()[1], "60")
					T.truthy(r.res.ja:find("{1}%", 1, true) and r.res.en:find("{1}%", 1, true), "the number comes in as {1}")
					VP.RAIL_PASS_WAGE_SHARE = 0.55
					local v = r.values()[1]
					VP.RAIL_PASS_WAGE_SHARE = 0.6
					T.eq(v, "55", "follows the model")
				end
			end
		end
	end
	T.eq(found, 1)
end)

-- D-20261201-13, aom-text's approved texts
-- (passenger_train_wage_share_texts_20261201.md): the share is told in the
-- costs group of the AoM window and in the description, both from
-- the model's one value
local function economyGroups()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for _, tab in ipairs(tabs.TABS) do
		if tab.key == "economy" then return tab.groups end
	end
end

T.test("rail passenger cars: the AoM window's texts as approved; the share's row in the costs group, {1} = 60", function()
	local groups = economyGroups()
	T.truthy(groups, "the economy tab")
	local price, costs
	for _, g in ipairs(groups) do
		if g.title.ja == "物価" then price = g end
		if g.title.ja == "費用" then costs = g end
	end
	T.truthy(price and costs, "both groups")
	T.eq(costs.title.en, "Costs")
	T.eq(costs.rows[1].cond.ja, "車両1台ごとの乗務員の固定費")
	T.eq(costs.rows[1].cond.en, "Each vehicle's crew cost")
	T.eq(costs.rows[1].res.en, "{1} a year x the wage index (up 2.5% a year at \"Normal\" inflation), billed in monthly parts. Buses and trucks pay x0.4, trams x0.7. It is charged even while a vehicle is stopped or in the depot")
	local r = costs.rows[2]
	T.eq(r.cond.ja, "客車と動力分散方式の車両")
	T.eq(r.cond.en, "Passenger wagons and multiple units")
	T.eq(r.res.ja, "運行費と整備費の{1}%は、物価指数より速く上がる人件費指数で上がります。ライトレールは含みません")
	T.eq(r.res.en, "{1}% of the running and maintenance costs rise with the wage index, which grows faster than prices. Light rail is not included")
	T.eq(r.values()[1], "60")
	-- read each time from the model: 0.5 gives 50
	VP.RAIL_PASS_WAGE_SHARE = 0.5
	local ok, v = pcall(function() return r.values()[1] end)
	VP.RAIL_PASS_WAGE_SHARE = 0.6
	if not ok then error(v, 0) end
	T.eq(v, "50")
	-- the prices group keeps no line of its own on the share
	for _, row in ipairs(price.rows) do
		T.eq(row.res.ja:find("60%", 1, true), nil, row.cond.ja)
		-- (the bank loans' {1}% is the income share, D-20261216-21)
		if row.cond.ja ~= "銀行の融資" then
			T.eq(row.res.ja:find("{1}%", 1, true), nil, row.cond.ja)
		end
	end
	-- the provisional wording is gone from every economy row
	for _, g in ipairs(groups) do
		for _, row in ipairs(g.rows) do
			for _, t in ipairs({ row.cond, row.res }) do
				T.eq(t.ja:find("客車・気動車・電車", 1, true), nil)
				T.eq(t.en:find("with seats", 1, true), nil)
			end
		end
	end
end)

T.test("rail passenger cars: the description's share comes from the model (60, and 50 when the model says 0.5)", function()
	local d = T.feature("price_index").description
	T.truthy(d.ja:find("旅客を乗せる客車と動力分散方式車両（ライトレールを除く）では、運行費の60%が、物価指数の代わりに人件費指数で上がります。", 1, true), d.ja)
	T.truthy(d.en:find("For passenger wagons and multiple-unit cars that carry passengers (not light rail), 60% of the running cost follows the wage index instead of the price index.", 1, true), d.en)
	-- right after the maintenance sentence (aom-text's place for it)
	T.truthy(d.ja:find("運行費と一緒に上がります。旅客を乗せる客車", 1, true))
	T.truthy(d.en:find("from that value. For passenger wagons", 1, true))
	-- the old provisional words are not there
	T.eq(d.en:find("with seats", 1, true), nil)
	-- the description is made at load: read the feature again with 0.5
	local path = T.registry.modulePath("price_index")
	VP.RAIL_PASS_WAGE_SHARE = 0.5
	package.loaded[path] = nil
	local ok, d2 = pcall(function() return T.feature("price_index").description end)
	VP.RAIL_PASS_WAGE_SHARE = 0.6
	package.loaded[path] = nil
	T.feature("price_index")
	if not ok then error(d2, 0) end
	T.truthy(d2.ja:find("運行費の50%が", 1, true), d2.ja)
	T.truthy(d2.en:find(", 50% of the running cost", 1, true), d2.en)
	T.eq(d2.ja:find("運行費の60%が", 1, true), nil)
end)

T.test("rail passenger cars: the other features' tooltips count the wage index's rise too", function()
	-- (vehicle_aging's running cost setting, checked here before, is gone:
	-- D-20261215-07, its values are fixed)
	local ts = T.feature("transit_subsidy").description
	T.truthy(ts.ja:find("車両の運行費・整備費（物価指数・人件費指数で上がった分を含む）", 1, true), ts.ja)
	T.truthy(ts.en:find("(with what the price and wage indices add)", 1, true), ts.en)
end)

------------------------------------------------------------------------
-- one scan of the models for the three kinds' lists: the lists, the
-- writes, the state and the log lines are what a scan per kind gave
------------------------------------------------------------------------

-- everything the lists have to tell apart, the vehicles spread over ids
-- below and above 100 (sorted as numbers, not as text)
local function mixedFleet()
	local pax = function() return tvOf("RAIL", { "TRAIN" }, SEATS) end
	local list = {
		{ "vehicle/train/coach.mdl", carModel(pax(), 30000, 10000) },
		{ "vehicle/price_only.mdl", { transportVehicle = tvOf("ROAD", { "BUS" }, SEATS), cost = { price = 7000 } } },
		{ "vehicle/running_only.mdl", { transportVehicle = tvOf("ROAD", { "TRUCK" }, GOODS), maintenance = { runningCosts = 900 } } },
		{ "vehicle/train/coach_running_only.mdl", { transportVehicle = pax(), maintenance = { runningCosts = 1100 } } },
		{ "vehicle/train/coach_price_only.mdl", { transportVehicle = pax(), cost = { price = 8000 } } },
		{ "vehicle/neither.mdl", { transportVehicle = pax() } },
		{ "vehicle/train/hidden_coach.mdl", carModel(pax(), 31000, 10100), visible = false },
		{ "vehicle/bus/hidden_bus.mdl", carModel(tvOf("ROAD", { "BUS" }, SEATS), 21000, 6100), visible = false },
		{ "building/house.mdl", { cost = { price = 1000 }, maintenance = { runningCosts = 100 } } },
		{ "vehicle/train/derived.mdl", { transportVehicle = tvOf("RAIL", { "TRAIN" }), cost = { price = -1, priceScale = 1.5 },
			maintenance = { runningCosts = 5000 } } },
	}
	for i = 1, 85 do list[#list + 1] = { "tree/oak" .. i .. ".mdl", {} } end
	for _, m in ipairs(railFleet()) do list[#list + 1] = m end
	return list
end

local function mixedWorld(year, stamp)
	local w = world()
	w.year = year
	railEnums()
	w.genericRep({ { MARKER, { status = "applied", stamp = stamp or "load-1" } } })
	return w, modelRep(w, mixedFleet())
end

-- how the lists were made before: the whole of getAll(true) for every
-- kind, getAll() when that gave the kind nothing
local function idsBefore(rep, kind)
	local function running(pass)
		return function(obj)
			local md = obj.metadata
			if md == nil or md.transportVehicle == nil then return nil end
			if (VP.railPassenger(md.transportVehicle) == true) ~= pass then return nil end
			return md.maintenance
		end
	end
	local holder = ({
		vehicle = function(obj)
			local md = obj.metadata
			if md == nil or md.transportVehicle == nil then return nil end
			return md.cost
		end,
		running = running(false), running_pass = running(true),
	})[kind]
	local function pass(all)
		local ids, out = {}, {}
		for id in pairs(all) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local ok, h = pcall(function() return holder(rep.get(id)) end)
			if ok and h ~= nil then out[#out + 1] = id end
		end
		return out
	end
	local out = pass(rep.getAll(true))
	if #out == 0 then out = pass(rep.getAll()) end
	return out
end

T.test("one scan: the three lists hold the same ids in the same order as a scan per kind", function()
	local w, rep = mixedWorld(1950)
	local store = {}
	for id in pairs(rep.getAll(true)) do store[id] = rep.get(id) end
	local bus = carModel(tvOf("ROAD", { "BUS" }, SEATS), 100, 10)
	-- fields that raise when read, as an engine object's can
	local function raising(md, key)
		return setmetatable({}, { __index = function(_, k) if k == key then error("std::exception") end return md[k] end })
	end
	store[200] = {}                                                       -- no metadata
	store[201] = "raises"                                                 -- get raises
	store[202] = { metadata = carModel(tvOf("RAIL", { "TRAIN" }, SEATS), 100, 10) } -- only told apart with a fault
	store[203] = { metadata = raising(bus, "cost") }
	store[204] = { metadata = raising(bus, "maintenance") }
	store[205] = { metadata = raising(bus, "transportVehicle") }
	store[206] = raising({}, "metadata")
	store[207] = { metadata = bus }
	-- far apart, so that the table hands them out in another order
	for _, id in ipairs({ 90001, 70007, 50021, 30011, 20029 }) do store[id] = { metadata = bus } end
	rep.get = function(id)
		if store[id] == "raises" then error("std::exception") end
		return store[id]
	end
	rep.getAll = function()
		local out = {}
		for id in pairs(store) do out[id] = "m" .. id end
		return out
	end
	local last, sorted = 0, true
	for id in pairs(rep.getAll(true)) do sorted, last = sorted and id > last, id end
	T.eq(sorted, false, "getAll's own order is not the lists'")
	local railPassenger, faulty = VP.railPassenger, store[202].metadata.transportVehicle
	VP.railPassenger = function(tv) if tv == faulty then error("std::exception") end return railPassenger(tv) end
	local ok, err = pcall(function()
		local seen, got = {}, {}
		for _, kind in ipairs(VP.KINDS) do
			local want = table.concat(idsBefore(rep, kind), " ")
			got[kind] = table.concat(VP.ids(rep, kind, seen), " ")
			T.eq(got[kind], want, kind)
			T.eq(table.concat(VP.ids(rep, kind), " "), want, kind .. ", asked alone")
		end
		-- the ids themselves, so that both ways failing alike is seen too
		T.eq(got.vehicle, "10 11 14 16 17 19 105 106 107 108 109 110 111 112 113 114 115 202 204 207 20029 30011 50021 70007 90001")
		T.eq(got.running, "12 17 19 107 108 109 110 111 112 115 203 207 20029 30011 50021 70007 90001")
		T.eq(got.running_pass, "10 13 16 105 106 113 114")
	end)
	VP.railPassenger = railPassenger
	if not ok then error(err, 0) end
end)

-- counts what the lists cost: getAll calls, and the get calls made while
-- a list is made (the writes get each model once more). fn runs with it.
local function counting(rep, fn)
	local c = { all = 0, gets = 0, most = 0 }
	local per, listing = {}, false
	local getAll, get, ids = rep.getAll, rep.get, VP.ids
	rep.getAll = function(...) c.all = c.all + 1; return getAll(...) end
	rep.get = function(id)
		if listing then
			c.gets, per[id] = c.gets + 1, (per[id] or 0) + 1
			c.most = math.max(c.most, per[id])
		end
		return get(id)
	end
	VP.ids = function(...)
		listing = true
		local out, why = ids(...)
		listing = false
		return out, why
	end
	local ok, err = pcall(fn)
	rep.getAll, rep.get, VP.ids = getAll, get, ids
	if not ok then error(err, 0) end
	return c
end

local function countText(c) return c.all .. " getAll, " .. c.gets .. " get, at most " .. c.most .. " a model" end

T.test("one scan: getAll once and each model once, after a load and in a new worker's new year; none in the same worker", function()
	local realTime, clock = os.time, 1000
	os.time = function() return clock end
	local ok, err = pcall(function()
		local w, rep = mixedWorld(1950)
		local n = #mixedFleet()
		local s = guiScript(w)
		local once = "1 getAll, " .. n .. " get, at most 1 a model"
		T.eq(countText(counting(rep, function() s.update(nil, w.state, 1) end)), once, "after a load")
		T.eq(rep.cost(COACH).price, round(30000 * P.priceAt(1950)))
		w.year, clock = 1951, 2000
		T.eq(countText(counting(rep, function() s.update(nil, w.state, 1) end)), "0 getAll, 0 get, at most 0 a model", "the same worker")
		T.eq(rep.cost(COACH).price, round(30000 * P.priceAt(1951)), "written all the same")
		w.year, clock = 1952, 3000
		T.eq(countText(counting(rep, function() guiScript(w).update(nil, w.state, 1) end)), once, "a new worker")
		T.eq(rep.cost(COACH).price, round(30000 * P.priceAt(1952)))
		-- no rail passenger car among the vehicles: not looked for again
		w, rep = runWorld(1950)
		railEnums()
		T.eq(countText(counting(rep, function() guiScript(w).update(nil, w.state, 1) end)),
			"1 getAll, " .. #runFleet() .. " get, at most 1 a model", "without rail passenger cars")
		T.eq(w.logsWith("WARNING"), 0)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

-- every price and running cost of railFleet is its nominal x the year's
-- factor
local function expectRail(rep, y, msg)
	for i, m in ipairs(railFleet()) do
		local id = 9 + i
		T.eq(rep.cost(id).price, round(m[2].cost.price * P.priceAt(y)), msg .. ": price of " .. m[1])
		T.eq(rep.maint(id).runningCosts, round(NOMINAL[id] * (PASS[id] and F(y) or P.priceAt(y))), msg .. ": running costs of " .. m[1])
	end
end

T.test("one scan: the index goes on once for all three kinds (workers, years back and forth, a reload, off and on)", function()
	local w, rep = railWorld(1950)
	for _ = 1, 3 do guiScript(w).update(nil, w.state, 1); expectRail(rep, 1950, "1950") end
	for _, y in ipairs({ 1951, 2040, 1960, 1900, 1980 }) do
		w.year = y
		for _ = 1, 2 do guiScript(w).update(nil, w.state, 1); expectRail(rep, y, "year " .. y) end
	end
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	rep = modelRep(w, railFleet())
	for _ = 1, 2 do guiScript(w).update(nil, w.state, 1); expectRail(rep, 1980, "reloaded") end
	w.modParams = { price_index = 1 }
	w.year = 1981
	guiScript(w).update(nil, w.state, 1)
	expectRail(rep, 1980, "off")
	w.modParams = {}
	for _ = 1, 2 do guiScript(w).update(nil, w.state, 1); expectRail(rep, 1981, "on again") end
end)

local function dump(v)
	if type(v) == "number" then return string.format("%.12g", v) end
	if type(v) ~= "table" then return tostring(v) end
	local names, out = {}, {}
	for k in pairs(v) do names[#names + 1] = tostring(k) end
	table.sort(names)
	for i, k in ipairs(names) do out[i] = k .. "=" .. dump(v[k]) end
	return "{" .. table.concat(out, " ") .. "}"
end

-- what the code with a scan per kind (0.10.0, 6c9a76c7) wrote, recorded
-- and logged for this very run
local BEFORE = [[
== load 1950
10 {price=63157 running=29044}
11 {price=14737}
12 {running=1895}
13 {running=3195}
14 {price=16842}
16 {price=65263 running=29334}
17 {price=44210 running=12842}
18 {price=1000 running=100}
19 {price=-1 running=10526 scale=3.15786363091}
105 {price=63157 running=29044}
106 {price=168419 running=58087}
107 {price=189472 running=63157}
108 {price=42105 running=8421}
109 {price=105262 running=25263}
110 {price=84210 running=18947}
111 {price=42105 running=12631}
112 {price=421048 running=105262}
113 {price=63157 running=23235}
114 {price=63157 running=31948}
115 {price=63157 running=14737}
vehicle {factor=2.10524242061 sample={field=price id=10 name=vehicle/train/coach.mdl nominal=30000 now=63157} stamp=load-1 tried=1950 year=1950}
running {factor=2.10524242061 sample={field=runningCosts id=12 name=vehicle/running_only.mdl nominal=900 now=1895} stamp=load-1 tried=1950 year=1950}
running_pass {factor=2.90436220007 sample={field=runningCosts id=10 name=vehicle/train/coach.mdl nominal=10000 now=29044} stamp=load-1 tried=1950 year=1950}
[AgeOfMobility] price_index: catalogue prices 1950 (after load): price index 2.105 (1.5% a year) | vehicle models 17: 17 written (1 by priceScale), 0 left, e.g. vehicle/train/coach.mdl price 30,000 -> 63,157 | vehicle running costs 10: 10 written, 0 left, e.g. vehicle/running_only.mdl runningCosts 900 -> 1,895 | rail passenger running costs x 2.904 7: 7 written, 0 left, e.g. vehicle/train/coach.mdl runningCosts 10,000 -> 29,044
== 1951
10 {price=64105 running=29686}
11 {price=14958}
12 {running=1923}
13 {running=3265}
14 {price=17095}
16 {price=66241 running=29982}
17 {price=44873 running=13035}
18 {price=1000 running=100}
19 {price=-1 running=10684 scale=3.20523158537}
105 {price=64105 running=29686}
106 {price=170946 running=59371}
107 {price=192314 running=64105}
108 {price=42736 running=8547}
109 {price=106841 running=25642}
110 {price=85473 running=19231}
111 {price=42736 running=12821}
112 {price=427364 running=106841}
113 {price=64105 running=23748}
114 {price=64105 running=32654}
115 {price=64105 running=14958}
vehicle {factor=2.13682105692 sample={field=price id=10 name=vehicle/train/coach.mdl nominal=30000 now=64105} stamp=load-1 tried=1951 year=1951}
running {factor=2.13682105692 sample={field=runningCosts id=12 name=vehicle/running_only.mdl nominal=900 now=1923} stamp=load-1 tried=1951 year=1951}
running_pass {factor=2.96855028538 sample={field=runningCosts id=10 name=vehicle/train/coach.mdl nominal=10000 now=29686} stamp=load-1 tried=1951 year=1951}
[AgeOfMobility] price_index: catalogue prices 1951 (from 2.105): price index 2.137 (1.5% a year) | vehicle models 17: 17 written (1 by priceScale), 0 left, e.g. vehicle/train/coach.mdl price 30,000 -> 64,105 | vehicle running costs 10: 10 written, 0 left, e.g. vehicle/running_only.mdl runningCosts 900 -> 1,923 | rail passenger running costs x 2.969 7: 7 written, 0 left, e.g. vehicle/train/coach.mdl runningCosts 10,000 -> 29,686
== reload 1951
10 {price=64105 running=29686}
11 {price=14958}
12 {running=1923}
13 {running=3265}
14 {price=17095}
16 {price=66241 running=29982}
17 {price=44873 running=13035}
18 {price=1000 running=100}
19 {price=-1 running=10684 scale=3.20523158537}
105 {price=64105 running=29686}
106 {price=170946 running=59371}
107 {price=192314 running=64105}
108 {price=42736 running=8547}
109 {price=106841 running=25642}
110 {price=85473 running=19231}
111 {price=42736 running=12821}
112 {price=427364 running=106841}
113 {price=64105 running=23748}
114 {price=64105 running=32654}
115 {price=64105 running=14958}
vehicle {factor=2.13682105692 sample={field=price id=10 name=vehicle/train/coach.mdl nominal=30000 now=64105} stamp=load-2 tried=1951 year=1951}
running {factor=2.13682105692 sample={field=runningCosts id=12 name=vehicle/running_only.mdl nominal=900 now=1923} stamp=load-2 tried=1951 year=1951}
running_pass {factor=2.96855028538 sample={field=runningCosts id=10 name=vehicle/train/coach.mdl nominal=10000 now=29686} stamp=load-2 tried=1951 year=1951}
[AgeOfMobility] price_index: catalogue prices 1951 (after load): price index 2.137 (1.5% a year) | vehicle models 17: 17 written (1 by priceScale), 0 left, e.g. vehicle/train/coach.mdl price 30,000 -> 64,105 | vehicle running costs 10: 10 written, 0 left, e.g. vehicle/running_only.mdl runningCosts 900 -> 1,923 | rail passenger running costs x 2.969 7: 7 written, 0 left, e.g. vehicle/train/coach.mdl runningCosts 10,000 -> 29,686
]]

T.test("one scan: a load in 1950, 1951 and a reload write, record and log what a scan per kind did", function()
	local w, rep = mixedWorld(1950)
	local out = {}
	local function step(name)
		local from = #w.logs
		guiScript(w).update(nil, w.state, 1)
		out[#out + 1] = "== " .. name
		local ids = {}
		for id in pairs(rep.getAll(true)) do ids[#ids + 1] = id end
		table.sort(ids)
		for _, id in ipairs(ids) do
			local c, m = rep.cost(id), rep.maint(id)
			if c or m then
				out[#out + 1] = id .. " " .. dump({ price = c and c.price, scale = c and c.priceScale, running = m and m.runningCosts })
			end
		end
		for _, kind in ipairs(VP.KINDS) do out[#out + 1] = kind .. " " .. dump(slice(w).prices[kind]) end
		for i = from + 1, #w.logs do
			if w.logs[i]:find("catalogue prices", 1, true) or w.logs[i]:find("WARNING", 1, true) then out[#out + 1] = w.logs[i] end
		end
	end
	step("load 1950")
	w.year = 1951
	step("1951")
	w.genericRep({ { MARKER, { status = "applied", stamp = "load-2" } } })
	rep = modelRep(w, mixedFleet())
	step("reload 1951")
	local want = {}
	for line in BEFORE:gmatch("[^\n]+") do want[#want + 1] = line end
	for i = 1, math.max(#want, #out) do T.eq(out[i], want[i], "line " .. i) end
end)

T.test("one scan: nothing among getAll(true) is tried again without the argument, for all kinds in one go", function()
	local w, rep = railWorld(1950)
	local getAll = rep.getAll
	rep.getAll = function(inv) if inv then return { [5] = "tree/oak.mdl" } end return getAll(false) end
	local c = counting(rep, function() guiScript(w).update(nil, w.state, 1) end)
	expectRail(rep, 1950, "by getAll()")
	T.eq(c.all, 2, "getAll(true), then getAll()")
	T.eq(w.logsWith("WARNING"), 0)
	-- getAll(true) refused: getAll() lists them
	w, rep = railWorld(1950)
	local all = rep.getAll
	rep.getAll = function(inv) if inv ~= nil then error("no such overload") end return all(false) end
	guiScript(w).update(nil, w.state, 1)
	expectRail(rep, 1950, "getAll(true) refused")
	T.eq(w.logsWith("WARNING"), 0)
end)

T.test("one scan: no vehicle in either list, or a getAll that fails: a warning a kind, once, nothing written", function()
	local LABELS = { vehicle = "vehicle models", running = "vehicle running costs", running_pass = "rail passenger running costs" }
	local realTime, clock = os.time, 1000
	os.time = function() return clock end
	-- why per kind (nil: no warning; an empty list is the kind's normal case)
	local function check(name, getAll, why)
		local w, rep = railWorld(1950)
		rep.getAll = getAll
		local s = guiScript(w)
		for i = 1, 3 do
			clock = clock + 100
			s.update(nil, w.state, 1)
			for _, kind in ipairs(VP.KINDS) do
				local want = why[kind]
				T.eq(w.logsWith(LABELS[kind] .. ": not listed"), want and 1 or 0, name .. ", look " .. i .. ", " .. kind)
				if want then T.eq(w.logsWith(LABELS[kind] .. ": not listed (" .. want .. "), prices left as they are"), 1, name .. ": " .. kind) end
				local e = slice(w) and slice(w).prices and slice(w).prices[kind]
				if want then T.eq(e, nil, name .. ": nothing recorded for " .. kind) else T.near(e.factor, F(1950), 1e-12) end
			end
		end
		T.eq(rep.writes, 0, name)
		T.eq(w.logsWith("catalogue prices: "), 0, name .. ": no other fault")
	end
	local ok, err = pcall(function()
		local none = { vehicle = "none among them", running = "none among them" }
		check("no vehicle", function() return { [5] = "tree/oak.mdl" } end, none)
		check("empty", function() return {} end, none)
		check("empty, then a fault", function(inv) if inv then return {} end error("boom", 0) end, none)
		local all = "getAll failed: boom"
		check("fault", function() error("boom", 0) end, { vehicle = all, running = all, running_pass = all })
		local ud = "getAll failed: getAll gave a userdata"
		check("userdata", function() return T.mock.userdata({ "x" }) end, { vehicle = ud, running = ud, running_pass = ud })
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("one scan: one kind's fault, while listing or writing, leaves the others written and recorded", function()
	for _, where in ipairs({ "ids", "apply" }) do
		for _, bad in ipairs(VP.KINDS) do
			local w, rep = railWorld(1950)
			local real = VP[where]
			VP[where] = function(r, kind, ...)
				if kind == bad then error("std::exception", 0) end
				return real(r, kind, ...)
			end
			local ok, err = pcall(function() guiScript(w).update(nil, w.state, 1) end)
			VP[where] = real
			if not ok then error(err, 0) end
			local msg = where .. " of " .. bad
			local P50, F50 = P.priceAt(1950), F(1950)
			T.eq(rep.cost(COACH).price, bad == "vehicle" and 30000 or round(30000 * P50), msg)
			T.eq(rep.maint(LOCO).runningCosts, bad == "running" and 30000 or round(30000 * P50), msg)
			T.eq(rep.maint(COACH).runningCosts, bad == "running_pass" and 10000 or round(10000 * F50), msg)
			for _, kind in ipairs(VP.KINDS) do
				local e = slice(w).prices[kind]
				if kind == bad then T.eq(e, nil, msg) else T.near(e.factor, kind == "running_pass" and F50 or P50, 1e-12, msg) end
			end
			T.eq(w.logsWith("catalogue prices: " .. bad .. " failed: std::exception"), 1, msg)
			-- over: the kind that failed catches up, the others stay
			guiScript(w).update(nil, w.state, 1)
			expectRail(rep, 1950, msg .. ", over")
		end
	end
end)

------------------------------------------------------------------------
-- the bill ring (core/bill_ring.lua, U2 of the statistics tab's plan)
------------------------------------------------------------------------

T.test("bill ring U2: every entry sent goes into the ring with its amount (crew, track, street, signal; TRAM under ROAD), builds left out", function()
	local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
	local w = balanceWorld(1950)
	local m0 = 1950 * 12
	-- column 7 of the game clock (the mock's month column is 100 ms)
	w.gameTime = 7 * 100 + 30
	ledgerEvent(guiScript(w), w, { n = 1, month = m0, year = 1950, at = 630, read = true,
		total = { ["RAIL.track"] = -1000, ["ROAD.street"] = -500, ["RAIL.signal"] = -100 },
		vehicles = { RAIL = 2, TRAM = 1, ROAD = 3 } })
	ledgerEvent(guiScript(w), w, { n = 2, month = m0 + 1, year = 1950, at = 730, read = true,
		total = { ["RAIL.track"] = -3000, ["ROAD.street"] = -1500, ["RAIL.signal"] = -400 },
		vehicles = { RAIL = 2, TRAM = 1, ROAD = 3 } })
	-- a build's surcharge waiting beside the bill: sent, but not in the ring
	local pend = slice(w).pending
	pend[#pend + 1] = { carrier = "RAIL", kind = bill.BUILD_TRACK, amount = -777 }
	w.state.data.f.price_index.pending = pend
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.truthy(#j >= 6, "track, street, signal, three crews and the build")
	local want = { crew = {}, track = {}, street = {}, signal = {} }
	local names = {}
	for name, n in pairs(J.Carrier) do names[n] = name end
	local all, build = 0, 0
	for _, c in ipairs(j) do
		local e = c.entry
		local carrier = ring.carrierKey(names[e.category.carrier])
		local kind
		if e.category.type == J.Type.CONSTRUCTION then
			build = build + e.amount
		elseif e.category.maintenance == J.Maintenance.VEHICLE then
			kind = "crew"
		elseif e.category.construction == J.Construction.TRACK then
			kind = "track"
		elseif e.category.construction == J.Construction.STREET then
			kind = "street"
		elseif e.category.construction == J.Construction.SIGNAL then
			kind = "signal"
		end
		if kind then
			want[kind][carrier] = (want[kind][carrier] or 0) + e.amount
			all = all + e.amount
		end
	end
	T.eq(build, -777)
	local r = w.state.data.core.ring
	T.truthy(r ~= nil, "a ring saved")
	for kind, by in pairs(want) do
		for carrier, amount in pairs(by) do
			T.eq(ring.at(r, 7, carrier, kind), amount, kind .. " " .. carrier)
		end
	end
	T.eq(ring.at(r, 7), all, "the ring's sum = the entries' sum, the build left out")
	T.eq(r.cols["7"].TRAM, nil, "the tram's crew under ROAD")
	local perMonth = FIXED / 12 * P.wageAt(1950)
	-- ROAD's three at x0.4, TRAM's one at x0.7 (D-20261216-17), both in ROAD's column
	T.eq(ring.at(r, 7, "ROAD", "crew"), -bill.round(3 * perMonth * 0.4) - bill.round(perMonth * 0.7), "ROAD's three and TRAM's one")
	T.truthy(ring.at(r, 7, "RAIL", "signal") < 0, "the signals' difference is in")
	-- sent once: the ring does not grow on the next update
	guiScript(w).update(nil, w.state, 1)
	T.eq(ring.at(w.state.data.core.ring, 7), all)
end)

T.test("bill ring U2: a vehicle entry that is not the fixed crew goes in as running, not crew", function()
	local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
	local w = balanceWorld(1950)
	local m0 = 1950 * 12
	w.gameTime = 7 * 100 + 30
	ledgerEvent(guiScript(w), w, { n = 1, month = m0, year = 1950, at = 630, read = true, total = {}, vehicles = { RAIL = 2 } })
	ledgerEvent(guiScript(w), w, { n = 2, month = m0 + 1, year = 1950, at = 730, read = true, total = {}, vehicles = { RAIL = 2 } })
	local pend = slice(w).pending
	local crew = 0
	for _, c in ipairs(pend) do if c.kind == "vehicle" and c.fixed then crew = crew + c.amount end end
	T.truthy(crew < 0, "the month's crew waiting")
	pend[#pend + 1] = { carrier = "RAIL", kind = "vehicle", amount = -55 }
	w.state.data.f.price_index.pending = pend
	guiScript(w).update(nil, w.state, 1)
	local r = w.state.data.core.ring
	T.eq(ring.at(r, 7, "RAIL", "running"), -55)
	T.eq(ring.at(r, 7, "RAIL", "crew"), crew, "the crew only the fixed entries")
end)

T.test("bill ring U2: an entry that could not be sent is not in the ring", function()
	local w = world()
	local y = 1950
	ledgerEvent(guiScript(w), w, snap(y * 12, y, { ["RAIL.track"] = -1000 }, { RAIL = 2 }))
	ledgerEvent(guiScript(w), w, snap(y * 12 + 1, y, { ["RAIL.track"] = -3000 }, { RAIL = 2 }))
	T.eq(#slice(w).pending, 2, "the surcharge and the crew to send")
	api.cmd.makeJournalBookAssetCmd = function() error("no journal") end
	guiScript(w).update(nil, w.state, 1)
	T.eq(w.logsWith("2 of 2 journal entries not sent"), 1, "both were tried")
	T.eq(w.state.data.core.ring, nil)
end)
