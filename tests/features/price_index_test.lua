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

-- a world with the journal, the finance table and the calendar.
-- w.finance = { header = {...}, rows = { [carrierNumber] = { { key, {values} } } } }
-- w.keys[key] = { type, maintenance, construction }; w.date = { year, month }
local function world()
	local w = T.mock.world()
	P._resetForTests()
	w.year = 1900
	w.date = { year = 1900, month = 1 }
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
	-- day: past the read day (READ_DAY 8) unless a test sets one
	api.engine.util.getCalendarDate = function(_t) return { year = w.date.year, month = w.date.month, day = w.date.day or 10 } end
	api.engine.util.finance = {
		computeFinanceTable = function(player, config)
			w.tableCalls = w.tableCalls + 1
			if w.financeFails then error("std::exception") end
			T.eq(player, 99); T.eq(config.count, ledger.COLUMNS)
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

-- a snapshot as the GUI sends it
local function snap(month, year, ytd, vehicles, read)
	return { month = month, year = year, read = read ~= false, ytd = ytd or {}, vehicles = vehicles or {} }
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
	local prev = snap(100, 1934, { ["RAIL.track"] = { y1934 = -1000 }, ["ROAD.street"] = { y1934 = -200 }, ["ROAD.vehicle"] = { y1934 = -5000 } })
	local now = snap(101, 1934, { ["RAIL.track"] = { y1934 = -3000 }, ["ROAD.street"] = { y1934 = -500 }, ["ROAD.vehicle"] = { y1934 = -9000 } })
	local P34 = P.priceAt(1934)
	local r = bill.compute(prev, now, {}, P34, 1, 0)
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
	local r0 = bill.compute(prev, now, {}, 1, 1, 0)
	T.eq(r0.surcharge, 0); T.eq(#r0.charges, 0)
	T.eq(r0.nominal.track, 2000)
end)

T.test("bill: the mod's own bookings are taken out; refunds are not scaled", function()
	local prev = snap(100, 1950, { ["RAIL.track"] = { y1950 = -1000 } })
	-- -3000 spent in the rows, of which -500 was our own surcharge
	local now = snap(101, 1950, { ["RAIL.track"] = { y1950 = -4000 } })
	local r = bill.compute(prev, now, { ["RAIL.track"] = -500 }, 2, 1, 0)
	T.eq(r.nominal.track, 2500)
	T.eq(r.surcharge, 2500)
	-- a month with more refund than cost: nothing
	local r2 = bill.compute(prev, snap(101, 1950, { ["RAIL.track"] = { y1950 = -500 } }), {}, 2, 1, 0)
	T.eq(r2.nominal.track, 0); T.eq(#r2.charges, 0)
end)

T.test("bill: a year change adds the new year's column", function()
	local prev = snap(12 * 1950 + 11, 1950, { ["RAIL.track"] = { y1950 = -11000, y1949 = -9000 } })
	local now = snap(12 * 1951, 1951, { ["RAIL.track"] = { y1951 = -300, y1950 = -12000 } })
	local r = bill.compute(prev, now, {}, 1, 1, 0)
	-- December's rest (1000) + January so far (300); 1949 is not counted
	T.eq(r.nominal.track, 1300)
end)

T.test("bill: nothing against no / the same / a later starting point", function()
	local a = snap(100, 1934)
	T.eq(bill.compute(nil, a, {}, 2, 2, FIXED), nil)
	T.eq(bill.compute(a, snap(100, 1934), {}, 2, 2, FIXED), nil)
	T.eq(bill.compute(a, snap(99, 1934), {}, 2, 2, FIXED), nil)
	T.eq(bill.compute(a, {}, {}, 2, 2, FIXED), nil)
end)

T.test("bill: fixed cost per vehicle x wage index, by the count only", function()
	local W = P.wageAt(1980)
	local one = bill.compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED)
	T.eq(one.fixed, bill.round(FIXED / 12 * W))
	T.eq(one.vehicles, 1)
	local ten = bill.compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 4, RAIL = 6 }), {}, 1, W, FIXED)
	T.eq(ten.vehicles, 10)
	T.eq(ten.fixed, bill.round(4 * FIXED / 12 * W) + bill.round(6 * FIXED / 12 * W))
	T.near(ten.fixed, 10 * one.fixed, 2)
	-- in the running cost row of each carrier
	local rows = {}
	for _, c in ipairs(ten.charges) do rows[c.carrier] = c end
	T.eq(rows.RAIL.kind, "vehicle"); T.eq(rows.RAIL.amount, -bill.round(6 * FIXED / 12 * W))
	-- months between snapshots, at most MAX_MONTHS
	local three = bill.compute(snap(100, 1980), snap(103, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED)
	T.eq(three.months, 3); T.eq(three.fixed, bill.round(FIXED / 12 * W * 3))
	T.eq(bill.compute(snap(100, 1980), snap(200, 1980, {}, { ROAD = 1 }), {}, 1, W, FIXED).months, bill.MAX_MONTHS)
	-- no fixed cost set: none
	T.eq(bill.compute(snap(100, 1980), snap(101, 1980, {}, { ROAD = 5 }), {}, 1, W, 0).fixed, 0)
	-- the table not read: no surcharge, the fixed cost all the same
	local unread = bill.compute(snap(100, 1980, { ["RAIL.track"] = { y1980 = -1 } }),
		snap(101, 1980, { ["RAIL.track"] = { y1980 = -9999 } }, { ROAD = 1 }, false), {}, 3, W, FIXED)
	T.eq(unread.surcharge, 0); T.eq(unread.fixed, one.fixed)
end)

------------------------------------------------------------------------
-- the GUI's ledger
------------------------------------------------------------------------

T.test("ledger: track / road upkeep and running costs per carrier, this year and the one before", function()
	local w = world()
	keys(w)
	w.finance.rows[J.Carrier.RAIL] = {
		{ K_TRACK, { -1, -2, -300, -400 } },
		{ K_STATION, { -9, -9, -9, -9 } },
		{ K_RUN, { 0, 0, -50, -60 } },
	}
	w.finance.rows[J.Carrier.ROAD] = {
		{ K_STREET, { 0, 0, -7, -8 } },
		{ K_VMAINT, { 0, 0, -9, -9 } },
	}
	local ytd, years = ledger.readTable(1900)
	T.truthy(years.y1900 and years.y1899, "both year columns found")
	T.eq(ytd["RAIL.track"].y1900, -400); T.eq(ytd["RAIL.track"].y1899, -300)
	T.eq(ytd["RAIL.vehicle"].y1900, -60)
	T.eq(ytd["ROAD.street"].y1900, -8)
	T.eq(ytd["ROAD.vmaint"].y1900, -9)
	T.eq(ytd["RAIL.station"], nil)
	local n = 0
	for _ in pairs(ytd) do n = n + 1 end
	T.eq(n, 4, "stations are not billed (the year table has them)")
	-- unfoldKey handing back userdata: read by index all the same
	w.keys[K_TRACK] = T.mock.userdata(w.keys[K_TRACK])
	T.eq(ledger.readTable(1900)["RAIL.track"].y1900, -400)
	-- only this year's column: the old year is not among the years found
	w.finance.header = T.mock.userdata({ "1900" })
	local _, only = ledger.readTable(1900)
	T.eq(only.y1899, nil); T.eq(only.y1900, true)
	-- a header without the year: not read, the header in the reason
	w.finance.header = T.mock.userdata({ "a", "b" })
	w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { -1, -2 } } }
	local none, why2 = ledger.readTable(1900)
	T.eq(none, nil)
	T.truthy(why2:find("no column for 1900", 1, true) and why2:find("a | b", 1, true), why2)
	-- the table raising
	w.financeFails = true
	local none2, why3 = ledger.readTable(1900)
	T.eq(none2, nil); T.truthy(why3:find("std::exception", 1, true), why3)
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
	T.eq(events[1].p.ytd["RAIL.track"].y1900, -100)
	-- the game script has not taken it yet: not sent again within the wait
	w.appTime = w.appTime + 5
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	w.appTime = w.appTime + 40
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 2)
	-- taken: nothing more this month
	s.handleEvent(nil, w.state, "", "hummer_age_of_mobility", LEDGER, w.sent[2].p)
	T.eq(slice(w).snap.month, 1900 * 12)
	w.appTime = w.appTime + 100
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 2)
	-- the next month: a new snapshot
	w.date = { year = 1900, month = 2 }
	w.appTime = w.appTime + 3
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 3); T.eq(w.sent[3].p.month, 1900 * 12 + 1)
	-- every frame does not read: within LOOK_SECONDS nothing at all
	local calls = w.tableCalls
	w.date = { year = 1900, month = 3 }
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.tableCalls, calls)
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
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.track"] = { y1950 = -1000 } }, { RAIL = 2 }))
	T.eq(slice(w).snap.month, m0)
	T.eq(slice(w).pending, nil, "a starting point bills nothing")
	T.eq(w.logsWith("ledger 1950-01: starting point"), 1)
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.track"] = { y1950 = -3000 } }, { RAIL = 2 }))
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
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["RAIL.track"] = { y1950 = -3000 - 2000 - surcharge } }, { RAIL = 2 }))
	T.eq(slice(w).last.track, 2000, "our own entry is not billed again")
	T.eq(#slice(w).bookedLog, 0, "taken out: the log starts again")
	-- the same month again (a resend): ignored
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, {}, { RAIL = 50 }))
	T.eq(#slice(w).pending, 2)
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
	ledgerEvent(guiScript(w), w, at(snap(m0, y, { ["RAIL.income"] = { y1980 = 100000 } }, { RAIL = 1 }), m0))
	-- a starting point bills nothing and leaves no summary
	T.eq(slice(w).month_summary, nil)
	ledgerEvent(guiScript(w), w, at(snap(m0 + 1, y, { ["RAIL.income"] = { y1980 = 300000 },
		["RAIL.track"] = { y1980 = -10000 } }, { RAIL = 1 }), m0 + 1))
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
	ledgerEvent(guiScript(w), w, at(snap(m0 + 2, y, { ["RAIL.income"] = { y1980 = 400000 },
		["RAIL.track"] = { y1980 = -20000 } }, { RAIL = 1 }), m0 + 2))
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
	-- a starting snapshot from before the revenue was read (no income rows:
	-- noBase): the bill has no income, so no income keys either
	local w5 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	ledgerEvent(guiScript(w5), w5, at(snap(m0, y, { ["RAIL.track"] = { y1980 = -1000 } }, { RAIL = 1 }), m0))
	ledgerEvent(guiScript(w5), w5, at(snap(m0 + 1, y, { ["RAIL.income"] = { y1980 = 300000 }, ["RAIL.track"] = { y1980 = -2000 } },
		{ RAIL = 1 }), m0 + 1))
	local v5 = slice(w5).month_summary.v
	T.eq(v5.income, nil); T.eq(v5.income_rail, nil, "no base: the year to date would read as one month")
	-- a snapshot without its time (an older save): no month, no summary
	local w4 = world()
	ledgerEvent(guiScript(w4), w4, snap(m0, y, {}, { RAIL = 1 }))
	ledgerEvent(guiScript(w4), w4, snap(m0 + 1, y, {}, { RAIL = 1 }))
	T.eq(slice(w4).month_summary, nil); T.truthy(slice(w4).last ~= nil, "the bill itself still goes")
end)

T.test("game script: 1900 bills no surcharge, only the crew", function()
	local w = world()
	local m0 = 1900 * 12
	ledgerEvent(guiScript(w), w, snap(m0, 1900, { ["ROAD.street"] = { y1900 = -100 } }, { ROAD = 3 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1900, { ["ROAD.street"] = { y1900 = -900 } }, { ROAD = 3 }))
	guiScript(w).update(nil, w.state, 1)
	local j = journal(w)
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -bill.round(3 * FIXED / 12))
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
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.track"] = { y1980 = -1000 } }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, {}, {}, false))
	T.eq(slice(w).pending, nil)
	T.eq(slice(w).snap.month, m0 + 1)
	T.eq(slice(w).snap.ytd["RAIL.track"].y1980, -1000)
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["RAIL.track"] = { y1980 = -5000 } }))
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
	ledgerEvent(guiScript(w), w, snap(dec, 1950, { ["ROAD.street"] = { y1950 = -11000, y1949 = -9000 } }))
	local now = snap(jan, 1951, { ["ROAD.street"] = { y1951 = -300, y1950 = -12000 } }, { ROAD = 1 })
	now.years = { y1951 = true, y1950 = true }
	ledgerEvent(guiScript(w), w, now)
	local last = slice(w).last
	T.eq(last.street, 1300)
	T.eq(last.price, P.priceAt(1950)); T.eq(last.wage, P.wageAt(1950))
	T.eq(slice(w).snap.year, 1951)
	-- the old year's column missing: told in the log
	local w2 = world()
	ledgerEvent(guiScript(w2), w2, snap(dec, 1950, { ["ROAD.street"] = { y1950 = -11000 } }))
	local bad = snap(jan, 1951, { ["ROAD.street"] = { y1951 = -300 } })
	bad.years = { y1951 = true }
	ledgerEvent(guiScript(w2), w2, bad)
	T.eq(w2.logsWith("no 1950 column in the table"), 1)
end)

-- regression (in game 2026-11-16): "bill 2046-12..2047-01: ... finance
-- table not read (no column for 2047 in the header (2043 | 2044 | 2045 |
-- 2046)), no surcharge": at January's first look the new year has no
-- column yet, so December's rest comes from the old year's column
T.test("year change: January's table without the new year's column bills December from the old one", function()
	local w = world()
	keys(w)
	local dec, jan, feb = 2046 * 12 + 11, 2047 * 12, 2047 * 12 + 1
	local function read(month, year, header, values)
		w.finance.header = T.mock.userdata(header)
		w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, values } }
		local s, why = ledger.snapshot(month, year)
		s.why = why
		return s, why
	end
	-- the reader alone: read, only the old year found
	w.finance.header = T.mock.userdata({ "2043", "2044", "2045", "2046" })
	w.finance.rows[J.Carrier.RAIL] = { { K_TRACK, { -1, -2, -3, -12000 } } }
	local ytd, years = ledger.readTable(2047, jan)
	T.truthy(ytd, tostring(years))
	T.eq(years.y2046, true); T.eq(years.y2047, nil)
	T.eq(ytd["RAIL.track"].y2046, -12000); T.eq(ytd["RAIL.track"].y2047, nil)
	-- two years back is still no year to read from
	local none, why = ledger.readTable(2048, 2048 * 12)
	T.eq(none, nil); T.truthy(why:find("no column for 2048", 1, true), why)
	-- January only: later in the year the year to date would be counted
	-- twice (once missing, then all at once), so the table stays unread
	local mid, whyMid = ledger.readTable(2047, 2047 * 12 + 5)
	T.eq(mid, nil); T.truthy(whyMid:find("no column for 2047", 1, true), whyMid)
	T.eq(ledger.readTable(2047), nil, "no month: not read")
	-- through the game script: December, January (no 2047 column), February
	local P46, P47 = P.priceAt(2046), P.priceAt(2047)
	T.truthy(P46 > 1, "a surcharge to see")
	local s0, why0 = read(dec, 2046, { "2043", "2044", "2045", "2046" }, { -1, -2, -9000, -11000 })
	T.eq(why0, nil)
	ledgerEvent(guiScript(w), w, s0)
	local s1, why1 = read(jan, 2047, { "2043", "2044", "2045", "2046" }, { -1, -2, -9000, -12000 })
	T.eq(why1, nil, "January's table is read")
	T.eq(s1.read, true)
	ledgerEvent(guiScript(w), w, s1)
	T.eq(w.logsWith("finance table not read"), 0)
	T.eq(w.logsWith("column in the table"), 0, "December is not lost")
	local last = slice(w).last
	T.eq(last.track, 1000, "December's rest from the 2046 column")
	T.eq(last.surcharge, bill.round(1000 * (P46 - 1)))
	T.eq(last.price, P46)
	local decSurcharge = last.surcharge
	-- December's surcharge is booked in January, so it lands in 2047
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 1)
	-- February: the 2047 column has come, with January's 500 and our booking
	local s2 = read(feb, 2047, { "2044", "2045", "2046", "2047" }, { -2, -9000, -12000, -500 - decSurcharge })
	ledgerEvent(guiScript(w), w, s2)
	last = slice(w).last
	T.eq(last.track, 500, "January counted once, December not again, our booking taken out")
	T.eq(last.surcharge, bill.round(500 * (P47 - 1)))
end)

-- for measuring the late economy (decision 2026-11-16: measure first):
-- the month's revenue and the mod's bill against it, in the bill line
T.test("income: the month's revenue per carrier and the bill's share of it in the log", function()
	-- bill.compute: the change of the revenue rows, also across a year
	local prev = snap(12 * 1980 + 4, 1980, { ["RAIL.income"] = { y1980 = 50000 }, ["ROAD.income"] = { y1980 = 10000 } })
	local now = snap(12 * 1980 + 5, 1980, { ["RAIL.income"] = { y1980 = 80000 }, ["ROAD.income"] = { y1980 = 20000 },
		["RAIL.track"] = { y1980 = -1000 } }, { ROAD = 1 })
	local r = bill.compute(prev, now, {}, 2, 1, 12000)
	T.eq(r.income.total, 40000); T.eq(r.income.RAIL, 30000); T.eq(r.income.ROAD, 10000)
	T.eq(r.income.AIR, nil)
	-- revenue is never billed
	for _, c in ipairs(r.charges) do T.truthy(c.kind ~= bill.INCOME, c.kind) end
	T.eq(r.surcharge, 1000)
	local yc = bill.compute(snap(12 * 1980 + 11, 1980, { ["RAIL.income"] = { y1980 = 90000, y1979 = 1 } }),
		snap(12 * 1981, 1981, { ["RAIL.income"] = { y1981 = 700, y1980 = 100000 } }), {}, 1, 1, 0)
	T.eq(yc.income.total, 10700, "December's rest and January so far")
	-- a table not read: no income
	T.eq(bill.compute(prev, snap(12 * 1980 + 5, 1980, {}, {}, false), {}, 2, 1, 0).income, nil)
	-- the log line
	local w = world()
	local y = 1980
	local m0 = y * 12
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.income"] = { y1980 = 100000 }, ["ROAD.income"] = { y1980 = 0 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.income"] = { y1980 = 300000 }, ["ROAD.income"] = { y1980 = 100000 },
		["RAIL.track"] = { y1980 = -10000 } }, { RAIL = 1 }))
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
	ledgerEvent(guiScript(w3), w3, snap(m0, y, { ["RAIL.income"] = { y1980 = 0 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.income"] = { y1980 = 0 } }, { RAIL = 1 }))
	T.eq(w3.logsWith("income: total 0 (passengers and cargo together"), 1)
	T.eq(w3.logsWith("surcharge/income -, fixed/income -"), 1)

	-- the first bill after the update: the saved snapshot has no revenue
	-- rows, so the year to date is not shown as the month's
	local w4 = world()
	ledgerEvent(guiScript(w4), w4, snap(m0 + 5, y, { ["RAIL.track"] = { y1980 = -100 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w4), w4, snap(m0 + 6, y, { ["RAIL.track"] = { y1980 = -200 }, ["RAIL.income"] = { y1980 = 9000000 } }, { RAIL = 1 }))
	T.eq(w4.logsWith("income: no base yet"), 1)
	T.eq(w4.logsWith("surcharge/income"), 0)
	T.eq(slice(w4).last.income, nil)
	ledgerEvent(guiScript(w4), w4, snap(m0 + 7, y, { ["RAIL.track"] = { y1980 = -300 }, ["RAIL.income"] = { y1980 = 9500000 } }, { RAIL = 1 }))
	T.eq(slice(w4).last.income, 500000, "from the next month on")
end)

T.test("game script: the crew is taken out of its row next month; no maintenance surcharge", function()
	local w = world()
	local y = 1990
	local m0 = y * 12
	local P90, W90 = P.priceAt(y), P.wageAt(y)
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["RAIL.vehicle"] = { y1990 = -1000 }, ["RAIL.vmaint"] = { y1990 = -100 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["RAIL.vehicle"] = { y1990 = -2000 }, ["RAIL.vmaint"] = { y1990 = -300 } }, { RAIL = 1 }))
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
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["RAIL.vehicle"] = { y1990 = -2000 + sum.vehicle }, ["RAIL.vmaint"] = { y1990 = -300 + sum.vmaint } }, { RAIL = 1 }))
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
	ledgerEvent(guiScript(w), w, at(snap(m0, y, { ["RAIL.track"] = { y1970 = -1000 } }), 10))
	ledgerEvent(guiScript(w), w, at(snap(m0 + 1, y, { ["RAIL.track"] = { y1970 = -2000 } }), 20))
	guiScript(w).update(nil, w.state, 1)
	local first = -bill.round(1000 * (P70 - 1))
	T.eq(journal(w)[1].entry.amount, first)
	T.eq(slice(w).bookedLog[1].month, m0 + 1, "tagged with the snapshot it went out after")
	ledgerEvent(guiScript(w), w, at(snap(m0 + 2, y, { ["RAIL.track"] = { y1970 = -3000 + first } }), 30))
	T.eq(slice(w).last.track, 1000, "our entry taken out although its game time is far past the snapshot's")
	T.eq(#slice(w).bookedLog, 0)
	-- an entry held back (a build) past the next snapshot is tagged with
	-- that one: not taken out of its table, taken out of the one after
	local second = -bill.round(1000 * (P70 - 1))
	ledgerEvent(guiScript(w), w, at(snap(m0 + 3, y, { ["RAIL.track"] = { y1970 = -4000 + first } }), 0))
	T.eq(slice(w).last.track, 1000)
	guiScript(w).update(nil, w.state, 1)
	T.eq(#journal(w), 3, "the held surcharge and this month's")
	T.eq(journal(w)[2].entry.amount, second); T.eq(journal(w)[3].entry.amount, second)
	T.eq(slice(w).bookedLog[1].month, m0 + 3); T.eq(slice(w).bookedLog[2].month, m0 + 3)
	ledgerEvent(guiScript(w), w, at(snap(m0 + 4, y, { ["RAIL.track"] = { y1970 = -5000 + first + 2 * second } }), 0))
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
	local ytd = ledger.readTable(2020)
	-- only the revenue, and that for the log (bill.INCOME, never billed)
	T.eq(ytd["RAIL.income"].y2020, 1000)
	ytd["RAIL.income"] = nil
	T.eq(next(ytd), nil, "none of the others is read")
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
	T.eq(ledger.readTable(1950)["RAIL.signal"].y1950, -1000)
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


T.test("signals: the first bill after the update takes the signal rows as its base only", function()
	-- the older snapshot was saved before signals were read (no signals flag)
	local prev = { month = 1950 * 12, year = 1950, read = true, ytd = { ["RAIL.track"] = { y1950 = -9000 } } }
	local now = { month = 1950 * 12 + 1, year = 1950, read = true, signals = true,
		ytd = { ["RAIL.track"] = { y1950 = -10000 }, ["RAIL.signal"] = { y1950 = -11000 } } }
	local res = bill.compute(prev, now, {}, 3, 1, 0)
	T.eq(res.nominal.signal, 0, "not the whole year to date as one month")
	T.eq(res.nominal.track, 1000)
	T.eq(res.surcharge, 2000)
	T.eq(res.signalNoBase, true)
	-- the month after: billed
	local later = { month = now.month + 1, year = 1950, read = true, signals = true,
		ytd = { ["RAIL.track"] = { y1950 = -10000 }, ["RAIL.signal"] = { y1950 = -12000 } } }
	local res2 = bill.compute(now, later, {}, 3, 1, 0)
	T.eq(res2.nominal.signal, 1000)
	T.eq(res2.surcharge, 2000)
	T.eq(res2.signalNoBase, nil)
	-- through the game script: the flag survives the saved snapshot
	local w = world()
	ledgerEvent(guiScript(w), w, prev)
	ledgerEvent(guiScript(w), w, now)
	T.eq(slice(w).snap.signals, true)
	T.eq(w.logsWith("signals: no base yet"), 1)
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
	ledgerEvent(guiScript(w), w, snap(m0, 1950, { ["RAIL.vehicle"] = { y1950 = -10000 }, ["RAIL.vmaint"] = { y1950 = -1000 },
		["RAIL.track"] = { y1950 = -500 }, ["ROAD.street"] = { y1950 = -50 }, ["RAIL.signal"] = { y1950 = -5 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, 1950, { ["RAIL.vehicle"] = { y1950 = -30000 }, ["RAIL.vmaint"] = { y1950 = -3000 },
		["RAIL.track"] = { y1950 = -1500 }, ["ROAD.street"] = { y1950 = -150 }, ["RAIL.signal"] = { y1950 = -15 } }, { RAIL = 1 }))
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
	local prev = snap(100, 1950, { ["ROAD.vehicle"] = { y1950 = -1000 } })
	local now = snap(101, 1950, { ["ROAD.vehicle"] = { y1950 = -5000 } })
	T.eq(bill.compute(prev, now, {}, 2, 1, 0).surcharge, 0)
	bill.BILL_RUNNING = true
	local ok, err = pcall(function()
		local r = bill.compute(prev, now, {}, 2, 1, 0)
		T.eq(r.surcharge, 4000)
		T.eq(r.charges[1].kind, "vehicle")
		T.eq(#bill.jumps({ from = 100, to = 101, vehicle = 100000 },
			{ months = 1, nominal = { vehicle = 900000, track = 0, street = 0, vmaint = 0, signal = 0 } }), 1)
	end)
	bill.BILL_RUNNING = false
	if not ok then error(err, 0) end
	-- bill.BILL_VMAINT alike for the maintenance row
	local pm = snap(100, 1950, { ["ROAD.vmaint"] = { y1950 = -100 } })
	local nm = snap(101, 1950, { ["ROAD.vmaint"] = { y1950 = -600 } })
	T.eq(bill.compute(pm, nm, {}, 2, 1, 0).surcharge, 0)
	T.eq(bill.compute(pm, nm, {}, 2, 1, 0).nominal.vmaint, 500)
	bill.BILL_VMAINT = true
	ok, err = pcall(function()
		local r = bill.compute(pm, nm, {}, 2, 1, 0)
		T.eq(r.surcharge, 500)
		T.eq(r.charges[1].kind, "vmaint")
		T.eq(#bill.jumps({ from = 100, to = 101, vmaint = 100000 },
			{ months = 1, nominal = { vmaint = 900000, track = 0, street = 0, vehicle = 0, signal = 0 } }), 1, "the insurance watches it again")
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
-- what the mod's journal commands book land in year-to-date rows per
-- carrier and kind; the table shows the last four years that have a
-- booking (in game a new year's column comes with its first booking).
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
	w.guiClock = function(m) return m * 1000 end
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
		local years = {}
		for _, kinds in pairs(w.book) do
			for _, ys in pairs(kinds) do for y in pairs(ys) do years[y] = true end end
		end
		local list = {}
		for y in pairs(years) do list[#list + 1] = y end
		table.sort(list)
		while #list > 4 do table.remove(list, 1) end
		local header = {}
		for i, y in ipairs(list) do header[i] = tostring(y) end
		w.finance.header = T.mock.userdata(header)
		w.finance.rows = {}
		for carrier, v in pairs(J.Carrier) do
			local rows = {}
			for kind, ys in pairs(w.book[row(carrier)] or {}) do
				local vals = {}
				for i, y in ipairs(list) do vals[i] = ys[y] or 0 end
				rows[#rows + 1] = { KIND_KEY[kind], vals }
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
	local ev
	for i = n + 1, #w.sent do
		if w.sent[i].kind == "event" then ev = w.sent[i] end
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
	-- last year's spending, so the table has columns from the start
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
	-- seven months over a year change (2046-09 .. 2047-03): in January the
	-- table has no 2047 column at the first look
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
	-- the older version's state: a base read with TRAM as its own carrier,
	-- its bookings of the month (in the rows) logged with a game time of
	-- the game script, later than the GUI's snapshot time
	w.table()
	local base = ledger.snapshot(m0, 2046)
	base.alias = nil
	base.ytd["TRAM.vehicle"] = base.ytd["ROAD.vehicle"]
	base.ytd["TRAM.street"] = base.ytd["ROAD.street"]
	base.at = 5000
	w.state.data = { f = { price_index = { snap = base, bookedLog = {
		{ key = "ROAD.vehicle", amount = -1000000, at = 900000 },
		{ key = "TRAM.vehicle", amount = -2000000, at = 900000 },
	} } }, v = { price_index = 1 } }
	w.add_("ROAD", "vehicle", 2046, -3000000)
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 2046, -e[3]) end
	local s = playMonth(w, m0 + 1, SPEND)
	T.eq(s.last.vehicle, 9200000, "both older entries taken out of the merged row")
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
	-- last year's spending, so the table has columns from the start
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

T.test("bill's time: a date without a day reads at the first look (as before), the uneven line", function()
	-- no day: read at once
	local w = world()
	keys(w)
	api.engine.util.getCalendarDate = function() return { year = 1950, month = 3 } end
	local g = guiScript(w)
	g.guiUpdate(nil, w.state, w.guiState)
	local ev
	for _, c in ipairs(w.sent) do if c.kind == "event" then ev = c end end
	T.truthy(ev, "sent"); T.eq(ev.p.day, nil)
	-- before the read day: nothing
	local w2 = world()
	keys(w2)
	w2.date = { year = 1950, month = 3, day = 7 }
	guiScript(w2).guiUpdate(nil, w2.state, w2.guiState)
	T.eq(#w2.sent, 0)
	w2.date.day = 8
	w2.appTime = w2.appTime + 3
	guiScript(w2).guiUpdate(nil, w2.state, w2.guiState)
	T.eq(#w2.sent, 1); T.eq(w2.sent[1].p.day, 8)
	-- bill.uneven: tracks and roads against the last whole bill
	local last = { from = 100, to = 101, track = 30000, street = 70000 }
	local function res(t, st, months) return { months = months or 1, nominal = { track = t, street = st } } end
	T.eq(bill.uneven(last, res(30000, 70000)), nil)
	T.eq(bill.uneven(last, res(30000, 94000)), nil, "x1.24")
	T.near(bill.uneven(last, res(50000, 100000)), 1.5, 1e-9)
	T.near(bill.uneven(last, res(15000, 35000)), 0.5, 1e-9)
	T.eq(bill.uneven(last, res(60000, 140000, 2)), nil, "a month's worth against a month's worth")
	T.eq(bill.uneven({ from = 100, to = 101, track = 500 }, res(5000, 0)), nil, "under UNEVEN_MIN")
	T.eq(bill.uneven({ from = 100, to = 101, track = 30000, partial = true }, res(90000, 0)), nil)
	T.eq(bill.uneven(nil, res(1, 1)), nil)
	T.eq(bill.uneven({}, res(1, 1)), nil)
	-- through the game script: a line, nothing held
	local w3 = world()
	api.util.getDefaultYearDuration = function() return 12e6 end
	local y = 1990
	local m0 = y * 12
	ledgerEvent(guiScript(w3), w3, snap(m0, y, { ["RAIL.track"] = { y1990 = -10000 } }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.track"] = { y1990 = -20000 } }))
	ledgerEvent(guiScript(w3), w3, snap(m0 + 2, y, { ["RAIL.track"] = { y1990 = -30000 } }))
	T.eq(w3.logsWith("upkeep x"), 0)
	slice(w3).pending = nil
	local s3 = snap(m0 + 3, y, { ["RAIL.track"] = { y1990 = -45000 } })
	s3.day = 9
	ledgerEvent(guiScript(w3), w3, s3)
	T.eq(w3.logsWith("bill 1990-03..1990-04: track and road upkeep x1.50 a month against the last bill (1990-02..1990-03), tables read on day ? and day 9"), 1)
	T.eq(slice(w3).last.track, 15000, "billed as read")
	T.eq(slice(w3).snap.day, 9)
	-- not after a starting point (a clock gone back keeps the last bill)
	local back = snap(m0, y, { ["RAIL.track"] = { y1990 = -1000 } })
	ledgerEvent(guiScript(w3), w3, back)
	ledgerEvent(guiScript(w3), w3, snap(m0 + 1, y, { ["RAIL.track"] = { y1990 = -2000 } }))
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
	-- January's start after the look (the column comes later that day),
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
	local function res(v, months)
		return { months = months or 1, nominal = { street = v, track = 100000, vmaint = 0, vehicle = 0, signal = 0 } }
	end
	T.eq(#bill.jumps(last, res(299999)), 0)
	local j = bill.jumps(last, res(300000))
	T.eq(#j, 1); T.eq(j[1].kind, "street"); T.eq(j[1].before, 100000); T.eq(j[1].now, 300000)
	T.eq(#bill.jumps(last, res(600000, 2)), 1, "a month's worth against a month's worth")
	T.eq(#bill.jumps(last, res(500000, 2)), 0)
	-- track from 5,000: under JUMP_MIN, a start from nearly nothing
	T.eq(#bill.jumps({ from = 100, to = 101, track = 5000 }, res(0)), 0)
	T.eq(#bill.jumps({ from = 100, to = 101, street = 100000, partial = true }, res(900000)), 0)
	T.eq(#bill.jumps(nil, res(900000)), 0)
	T.eq(#bill.jumps({}, res(900000)), 0)
	-- the running costs get no surcharge (D-20261124-05): a jump there has
	-- nothing to hold and no bill of ours behind it
	T.eq(#bill.jumps({ from = 100, to = 101, vehicle = 100000 },
		{ months = 1, nominal = { vehicle = 900000, track = 0, street = 0, vmaint = 0, signal = 0 } }), 0)
	T.eq(#bill.jumps({ from = 100, to = 101, vmaint = 100000 },
		{ months = 1, nominal = { vmaint = 900000, track = 0, street = 0, vehicle = 0, signal = 0 } }), 0, "the maintenance alike")
	-- through the game script
	local w = world()
	local y = 1990
	local m0 = y * 12
	ledgerEvent(guiScript(w), w, snap(m0, y, { ["ROAD.street"] = { y1990 = -1000000 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 1, y, { ["ROAD.street"] = { y1990 = -2000000 } }, { RAIL = 1 }))
	T.eq(slice(w).last.partial, true, "the first bill after a starting point is no measure")
	ledgerEvent(guiScript(w), w, snap(m0 + 2, y, { ["ROAD.street"] = { y1990 = -3000000 } }, { RAIL = 1 }))
	T.eq(slice(w).last.partial, nil)
	T.eq(slice(w).last.street, 1000000, "nothing was booked: the rows are vanilla's")
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 3, y, { ["ROAD.street"] = { y1990 = -9000000 } }, { RAIL = 1 }))
	T.eq(w.logsWith("WARNING bill 1990-03..1990-04: nominal x3 or more"), 1)
	T.eq(w.logsWith("street 1,000,000 -> 6,000,000 a month"), 1)
	local pend = slice(w).pending
	T.eq(#pend, 1)
	T.eq(pend[1].fixed, true, "only the crew: the road surcharge held")
	T.eq(slice(w).last.surcharge, 0)
	T.eq(w.logsWith("(held: "), 1)
	-- only the kind that jumped is held, the others are billed
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 4, y, { ["ROAD.street"] = { y1990 = -15000000 }, ["RAIL.track"] = { y1990 = -1000 } }, { RAIL = 1 }))
	ledgerEvent(guiScript(w), w, snap(m0 + 5, y, { ["ROAD.street"] = { y1990 = -21000000 }, ["RAIL.track"] = { y1990 = -101000 } }, { RAIL = 1 }))
	slice(w).pending = nil
	ledgerEvent(guiScript(w), w, snap(m0 + 6, y, { ["ROAD.street"] = { y1990 = -45000000 }, ["RAIL.track"] = { y1990 = -201000 } }, { RAIL = 1 }))
	local kinds = {}
	for _, c in ipairs(slice(w).pending) do kinds[#kinds + 1] = c.fixed and "crew" or c.kind end
	table.sort(kinds)
	T.eq(table.concat(kinds, ","), "crew,track")
	T.eq(slice(w).last.surcharge, bill.round(100000 * (P.priceAt(y) - 1)))
end)

T.test("ledger: a carrier with another's rows or journal value is read once, under the first", function()
	local w = world()
	keys(w)
	local rows = { { K_RUN, { 0, 0, -50, -60 } }, { K_INCOME, { 0, 0, 900, 1000 } } }
	w.finance.rows[J.Carrier.ROAD] = rows
	w.finance.rows[J.Carrier.TRAM] = { { K_INCOME, { 0, 0, 900, 1000 } }, { K_RUN, { 0, 0, -50, -60 } } }
	w.finance.rows[J.Carrier.RAIL] = { { K_RUN, { 0, 0, -50, -61 } } }
	local ytd, _, alias = ledger.readTable(1900)
	T.eq(alias.TRAM, "ROAD")
	T.eq(alias.RAIL, nil, "one value off: its own")
	T.eq(ytd["TRAM.vehicle"], nil); T.eq(ytd["ROAD.vehicle"].y1900, -60); T.eq(ytd["RAIL.vehicle"].y1900, -61)
	-- carriers with nothing (all 0 or no rows) are not one another's
	w.finance.rows[J.Carrier.TRAM] = { { K_RUN, { 0, 0, 0, 0 } } }
	w.finance.rows[J.Carrier.WATER] = { { K_RUN, { 0, 0, 0, 0 } } }
	local _, _, a2 = ledger.readTable(1900)
	T.eq(next(a2), nil)
	-- the same journal value for two carriers
	api.type.JournalEntry.Carrier = { ROAD = 0, RAIL = 1, TRAM = 0, OTHER = 3, AIR = 4, WATER = 5 }
	w.finance.rows[0] = rows
	local y3, _, a3 = ledger.readTable(1900)
	T.eq(a3.TRAM, "ROAD"); T.eq(y3["TRAM.vehicle"], nil)
	-- in the snapshot
	local sn = ledger.snapshot(1900 * 12, 1900)
	T.eq(sn.alias.TRAM, "ROAD")
end)

T.test("bill: an aliased carrier's crew and bookings go to the row it is read from", function()
	local prev = { month = 100, year = 1990, read = true, ytd = { ["ROAD.vehicle"] = { y1990 = -1000 } } }
	local now = { month = 101, year = 1990, read = true, alias = { TRAM = "ROAD" },
		ytd = { ["ROAD.vehicle"] = { y1990 = -1000 - 500 - 300 - 200 } }, vehicles = { ROAD = 1, TRAM = 2 } }
	-- 300 under ROAD and 200 under TRAM (an older version) are the mod's
	local res = bill.compute(prev, now, { ["ROAD.vehicle"] = -300, ["TRAM.vehicle"] = -200 }, 2, 1, 1200)
	T.eq(res.nominal.vehicle, 500)
	T.eq(res.takenOut.vehicle, 500)
	for _, c in ipairs(res.charges) do T.eq(c.carrier, "ROAD") end
	T.eq(res.vehicles, 3)
	T.eq(res.fixed, 100 + 200)
	-- splitBooked: by the snapshot month, a missing month counts as in
	local inT, later = bill.splitBooked({ { key = "A", amount = -1, month = 5 }, { key = "A", amount = -2, month = 6 },
		{ key = "A", amount = -4, at = 99 }, { amount = -8 } }, 6)
	T.eq(inT.A, -5); T.eq(#later, 1); T.eq(later[1].amount, -2)
	local all = bill.splitBooked(nil, 6)
	T.eq(next(all), nil)
	-- the other way round: read as ROAD's before, as its own now: no base
	-- for this month (not its whole year to date as one month)
	local p2 = { month = 101, year = 1990, read = true, alias = { TRAM = "ROAD" },
		ytd = { ["ROAD.vehicle"] = { y1990 = -2000 }, ["ROAD.income"] = { y1990 = 50 } } }
	local n2 = { month = 102, year = 1990, read = true,
		ytd = { ["ROAD.vehicle"] = { y1990 = -2500 }, ["TRAM.vehicle"] = { y1990 = -90000 },
			["ROAD.income"] = { y1990 = 60 }, ["TRAM.income"] = { y1990 = 7000 } } }
	local r2 = bill.compute(p2, n2, {}, 2, 1, 0)
	T.eq(r2.nominal.vehicle, 500)
	T.eq(r2.income.total, 10)
	local n3 = { month = 103, year = 1990, read = true,
		ytd = { ["ROAD.vehicle"] = { y1990 = -3000 }, ["TRAM.vehicle"] = { y1990 = -90100 } } }
	T.eq(bill.compute(n2, n3, {}, 2, 1, 0).nominal.vehicle, 600, "from the month after: its own")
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
	T.truthy(G.META.features.price_index.ja:find("ゲームプレイ設定「インフレ」を、物価と賃金の上がる速さとして使う", 1, true))
	T.truthy(G.META.features.price_index.en:find("\"Inflation\" as the speed at which prices and wages rise", 1, true))
	T.truthy(G.META.features.rank_fare_off.ja:find("「インフレ」", 1, true))
	-- the factors the META line names are the core's
	for i, l in ipairs(P.LEVELS) do
		local x = tostring(l.factor):gsub("%.0$", "")
		T.truthy(G.META.features.price_index.en:find(l.en .. " x" .. x, 1, true), "META factor " .. l.en)
	end
	local md = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	T.truthy(md:find(P.levelsText("en"), 1, true), "mod.io en: the levels")
	T.truthy(md:find("AoM uses vanilla's gameplay setting \"Inflation\" as the speed at which prices and wages rise", 1, true))
	T.truthy(md:find("AoM ではバニラのゲームプレイ設定「インフレ」を、物価と賃金の上がる速さとして使います（バニラのランクによる運賃の減額は AoM が止めています）", 1, true))
	for i, l in ipairs(P.LEVELS) do
		local r = P.rates(i)
		T.truthy(md:find("「" .. l.ja .. "」" .. P.percent(r.price) .. "・" .. P.percent(r.wage), 1, true), "mod.io ja " .. l.ja)
	end
	T.eq(md:find("インフレ係数", 1, true), nil)
	T.eq(md:find("詳細設定", 1, true), nil)
	T.truthy(md:find("簡単＝低い", 1, true)); T.truthy(md:find("Easy Low", 1, true))
	-- a change mid-save is not supported, so not told (D-20261126-16)
	T.eq(md:find(P.CHANGE_NOTE.ja, 1, true), nil); T.eq(md:find(P.CHANGE_NOTE.en, 1, true), nil)
	T.eq(md:find("inflation factor setting is ignored", 1, true), nil)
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
