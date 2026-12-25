-- transit_subsidy: a share of the passenger lines' vehicle costs paid back
-- every month as a SUBSIDY entry, by region and decade (D-20261117-04).
local T = ...

local f = T.feature("transit_subsidy")
local P = require "hummer_age_of_mobility::/core/price_index.lua"
local rates = require "hummer_age_of_mobility::/features/transit_subsidy/rates.lua"
local model = require "hummer_age_of_mobility::/features/transit_subsidy/model.lua"
local fleet = require "hummer_age_of_mobility::/features/transit_subsidy/fleet.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
local ledger = require "hummer_age_of_mobility::/features/price_index/ledger.lua"

local LEDGER = "transit_subsidy.ledger"
local PI_LEDGER = "price_index.ledger"
local FIXED = 60000
local MULT = { x0 = 1, x05 = 2, x1 = 3, x2 = 4 }
-- The feature is off and hidden (D-20261126-21): the game hands no param
-- for it, so it reads as off. The tests of how it works switch it on as a
-- param would (the switch's index 2).
local ON = 2

local J = {
	Type = { LOAN = 0, INTEREST = 1, CONSTRUCTION = 2, ACQUISITION = 3, MAINTENANCE = 4, INCOME = 5, OTHER = 6, SUBSIDY = 7 },
	Maintenance = { VEHICLE = 0, INFRASTRUCTURE = 1, OTHER = 2, VEHICLE_MAINTENANCE = 3 },
	Construction = { STREET = 0, TRACK = 1, SIGNAL = 2, STATION = 3, DEPOT = 4, BULLDOZER = 5, WAREHOUSE = 6, OTHER = 7 },
	Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, OTHER = 3, AIR = 4, WATER = 5 },
}
local CARRIER_ENUM = { ROAD = 10, RAIL = 11, TRAM = 12, OTHER = 13, AIR = 14, WATER = 15 }
-- finance row keys
local K = { track = 1, street = 2, vehicle = 3, vmaint = 4, subsidy = 5 }

-- price_index's test world: the journal, the finance table built from
-- w.book (what landed in each row), the calendar, the fleet
local function world(opts)
	opts = opts or {}
	local w = T.mock.world()
	P._resetForTests()
	w.year = 1985
	w.date = { year = 1985, month = 1 }
	w.keys = {
		[K.track] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.TRACK },
		[K.street] = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STREET },
		[K.vehicle] = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE, J.Construction.OTHER },
		[K.vmaint] = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE_MAINTENANCE, J.Construction.OTHER },
		[K.subsidy] = { J.Type.SUBSIDY, J.Maintenance.OTHER, J.Construction.OTHER },
	}
	w.finance = { header = T.mock.userdata({ "1984", "1985" }), rows = {} }
	api.type.JournalEntry = {
		Type = J.Type, Maintenance = J.Maintenance, Construction = J.Construction, Carrier = J.Carrier,
		new = function() return { category = {} } end,
	}
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.type.ChartConfig = { new = function() return {} end }
	api.cmd.makeJournalBookAssetCmd = function(player, entry, pos) return { kind = "journal", player = player, entry = entry, pos = pos } end
	api.engine.util.getCalendarDate = function(_t) return { year = w.date.year, month = w.date.month, day = w.date.day or 10 } end
	api.engine.util.finance = {
		computeFinanceTable = function(_player, _config)
			return {
				header = w.finance.header,
				foreach_transport = function(_self, fn, carrier)
					for _, r in ipairs(w.finance.rows[carrier] or {}) do fn(r[1], T.mock.userdata(r[2])) end
				end,
				unfoldKey = function(_self, key) return w.keys[key] end,
			}
		end,
	}
	w.rc = {}
	api.engine.util.vehicle = { getRunningCost = function(v)
		if w.rc[v] == false then error("no running cost") end
		return w.rc[v]
	end }
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	api.util.getApplicationTime = function() return w.appTime end
	w.appTime = 100
	w.modParams = opts.params or { transit_subsidy = ON }
	-- the book: [row carrier][kind][year] = booked in that year (negative: cost)
	w.merged = opts.merged
	w.book = {}
	w.applied = 0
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
	-- the journal commands sent since the last call land in their rows;
	-- returns { [row carrier .. "." .. kind] = sum } of what landed
	w.applyJournal = function(year)
		local names = {}
		for name, v in pairs(J.Carrier) do names[v] = name end
		local landed = {}
		for i = w.applied + 1, #w.sent do
			local c = w.sent[i]
			if c.kind == "journal" then
				local cat = c.entry.category
				local kind
				if cat.type == J.Type.SUBSIDY then kind = "subsidy"
				elseif cat.type ~= J.Type.MAINTENANCE then kind = nil
				elseif cat.maintenance == J.Maintenance.VEHICLE then kind = "vehicle"
				elseif cat.maintenance == J.Maintenance.VEHICLE_MAINTENANCE then kind = "vmaint"
				elseif cat.construction == J.Construction.TRACK then kind = "track"
				else kind = "street" end
				if kind then
					w.add_(names[cat.carrier], kind, year, c.entry.amount)
					local k = row(names[cat.carrier]) .. "." .. kind
					landed[k] = (landed[k] or 0) + c.entry.amount
				end
			end
		end
		w.applied = #w.sent
		return landed
	end
	w.table = function()
		w.finance.header = T.mock.userdata({ "1850 - 2850" })
		w.finance.rows = {}
		for carrier, v in pairs(J.Carrier) do
			local rows = {}
			for kind, ys in pairs(w.book[row(carrier)] or {}) do
				local sum = 0
				for _, v in pairs(ys) do sum = sum + v end
				rows[#rows + 1] = { K[kind], { sum } }
			end
			w.finance.rows[v] = rows
		end
	end
	return w
end

local function slice(w, id) return w.state.data and w.state.data.f and w.state.data.f[id or "transit_subsidy"] end

local function subsidies(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.kind == "journal" and c.entry.category.type == J.Type.SUBSIDY then out[#out + 1] = c end
	end
	return out
end

-- a vehicle: carrier name, running cost a year, capacities (passengers
-- first), on a line or not
local function vehicle(w, id, carrier, rc, caps, line)
	w.rc[id] = rc
	w.add(id, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM[carrier], line = line == false and -1 or 7,
		config = { capacities = T.mock.userdata(caps) } })
end

-- buses, a truck, a passenger and a freight train, a tram
local function fleetOf(w)
	vehicle(w, 501, "ROAD", 10000, { 40, 0 })
	vehicle(w, 502, "ROAD", 30000, { 0, 20 })
	vehicle(w, 503, "RAIL", 50000, { 300, 0 })
	vehicle(w, 504, "RAIL", 50000, { 0, 600 })
	vehicle(w, 505, "TRAM", 20000, { 100, 0 })
end

------------------------------------------------------------------------
-- settings and rates
------------------------------------------------------------------------

T.test("options: off by default and hidden (D-20261126-21); hidden, a switch handed over stays off", function()
	T.eq(f.defaultEnabled, false); T.eq(f.hidden, true)
	T.eq(T.options({ f }, {}).transit_subsidy.enabled, false, "a new game: off")
	T.eq(T.options({ f }, { transit_subsidy = ON }).transit_subsidy.enabled, false, "hidden: on as a param would, still off")
end)

-- every test below runs the feature as if switched on: the hidden mark
-- comes off for the rest of this file (the module is loaded afresh for the
-- next file, T.fresh)
T.unhide("transit_subsidy")

T.test("options: switched on (the hidden mark taken off), factor x1; x0 / x0.5 / x2", function()
	local o = T.options({ f }, { transit_subsidy = ON }).transit_subsidy
	T.eq(o.enabled, true); T.eq(o.mult, 1)
	T.eq(T.options({ f }, { transit_subsidy__mult = MULT.x0 }).transit_subsidy.mult, 0)
	T.eq(T.options({ f }, { transit_subsidy__mult = MULT.x05 }).transit_subsidy.mult, 0.5)
	T.eq(T.options({ f }, { transit_subsidy__mult = MULT.x2 }).transit_subsidy.mult, 2)
end)

T.test("rates: by region and decade (D-20261117-04)", function()
	local want = {
		europe = { [1900] = 0, [1950] = 0, [1959] = 0, [1960] = 0.10, [1969] = 0.10, [1970] = 0.25, [1980] = 0.40, [2030] = 0.40, [2050] = 0.40 },
		north_america = { [1900] = 0, [1969] = 0, [1970] = 0.20, [2030] = 0.20 },
		japan = { [1900] = 0, [1969] = 0, [1970] = 0.05, [1999] = 0.05 },
	}
	for r, ys in pairs(want) do
		for y, v in pairs(ys) do T.eq(rates.rateOf(r, y), v, r .. " " .. y) end
	end
	T.eq(rates.rateOf("atlantis", 1985), 0.40, "an unknown region reads Europe's")
	T.eq(rates.rateOf("europe", nil), 0)
	T.eq(rates.rateOf("europe", 1850), 0)
	-- era_and_region's slice
	T.eq(rates.rate(nil, 1985), 0.40, "no slice: the default region")
	T.eq(rates.rate({ region = "japan" }, 1985), 0.05)
	T.eq(rates.rate({ region = "north_america" }, 1965), 0)
end)

T.test("rates: a region switch moves over 5 years as region.mix says", function()
	local s = { region = "japan", from = "europe", switchYear = 1980 }
	T.near(rates.rate(s, 1980), 0.40, 1e-12)
	T.near(rates.rate(s, 1982.5), 0.40 + (0.05 - 0.40) * 0.5, 1e-12)
	T.near(rates.rate(s, 1985), 0.05, 1e-12)
	T.near(rates.rate(s, 1990), 0.05, 1e-12)
end)

------------------------------------------------------------------------
-- the era line
------------------------------------------------------------------------

T.test("era line: '公共交通への補助 10% → 25%： reason' in a decade where the rate changes", function()
	local l = rates.lines("europe", 1970)
	T.eq(#l.ja, 1); T.eq(#l.en, 1)
	T.eq(l.ja[1]:sub(1, #"公共交通への補助 10% → 25%： "), "公共交通への補助 10% → 25%： ")
	T.eq(l.en[1]:sub(1, #"Public transport subsidy 10% → 25%: "), "Public transport subsidy 10% → 25%: ")
	T.eq(rates.lines("europe", 1960).ja[1]:sub(1, #"公共交通への補助 0% → 10%"), "公共交通への補助 0% → 10%")
	T.eq(rates.lines("north_america", 1970).ja[1]:sub(1, #"公共交通への補助 0% → 20%"), "公共交通への補助 0% → 20%")
	T.eq(rates.lines("japan", 1970).ja[1]:sub(1, #"公共交通への補助 0% → 5%"), "公共交通への補助 0% → 5%")
	-- no change: no line (the first decade too, 0% from the start)
	for _, c in ipairs({ { "europe", 1900 }, { "europe", 1950 }, { "europe", 1990 }, { "japan", 1960 }, { "japan", 1980 }, { "north_america", 2030 } }) do
		T.eq(#rates.lines(c[1], c[2]).ja, 0, c[1] .. " " .. c[2])
	end
	-- at the setting's factor; x0: nothing to announce
	T.eq(rates.lines("europe", 1970, 2).ja[1]:sub(1, #"公共交通への補助 20% → 50%"), "公共交通への補助 20% → 50%")
	T.eq(#rates.lines("europe", 1970, 0).ja, 0)
	T.eq(#rates.lines("europe", nil).ja, 0)
end)

T.test("era line: every changing decade of every region has its reason, wrap-friendly", function()
	for r in pairs(rates.TABLE) do
		for d = rates.FIRST_DECADE, rates.LAST_DECADE, 10 do
			local c = rates.change(r, d)
			if c then
				T.truthy(rates.REASONS[r] and rates.REASONS[r][d], "reason for " .. r .. " " .. d)
				local l = rates.lines(r, d)
				T.truthy(not l.ja[1]:find("。 ", 1, true) and not l.ja[1]:find("、 ", 1, true), l.ja[1])
			else
				T.eq(rates.REASONS[r] and rates.REASONS[r][d], nil, "a reason without a change: " .. r .. " " .. d)
			end
		end
	end
end)

T.test("era line: in texts.runtimeLines only with show.subsidy, last; the notice carries it", function()
	local base = texts.runtimeLines("europe", 1970, { express = false })
	local with = texts.runtimeLines("europe", 1970, { express = false, subsidy = true })
	T.eq(#with.ja, #base.ja + 1)
	T.eq(with.ja[#with.ja], rates.lines("europe", 1970).ja[1])
	T.eq(with.en[#with.en], rates.lines("europe", 1970).en[1])
	T.eq(texts.runtimeLines("europe", 1970, { subsidy = 2 }).ja[#with.ja], rates.lines("europe", 1970, 2).ja[1])
	T.eq(#texts.runtimeLines("europe", 1970, { express = false, subsidy = 0 }).ja, #base.ja, "x0: no line")
	T.eq(#texts.runtimeLines("europe", 1970, { express = false, subsidy = false }).ja, #base.ja)
	-- the notification: with the factor sent, the line; a notice without the field, none
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local line = rates.lines("japan", 1970).en[1]
	T.truthy(build({ kind = "era", region = "japan", decade = 1970, subsidy = 1 }, "en").description:find(line, 1, true))
	T.eq(build({ kind = "era", region = "japan", decade = 1970 }, "en").description:find(line, 1, true), nil)
	T.eq(build({ kind = "era", region = "japan", decade = 1970, subsidy = 0 }, "en").description:find("Public transport subsidy", 1, true), nil)
	-- the popup: only while the feature is on
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
	local function popupHas(on, mult)
		local p = view.popup({
			lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
			isOn = function(id) return id == "era_and_region" or id == "aom_window" or (on and id == "transit_subsidy") end,
			era = { region = "europe" }, texts = texts, region = region, decade = 1980, subsidyMult = mult,
		})
		local all = {}
		for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
		return table.concat(all, "\n")
	end
	T.truthy(popupHas(true):find(rates.lines("europe", 1980).ja[1], 1, true), "on")
	T.truthy(popupHas(true, 0.5):find(rates.lines("europe", 1980, 0.5).ja[1], 1, true), "at the factor")
	T.eq(popupHas(false):find("公共交通への補助", 1, true), nil, "off")
end)

T.test("era line: the game script's era notice sends the factor while on, false while off", function()
	local NOTIFICATION = 4
	local function sent(params)
		local w = T.mock.world()
		w.year = 1970
		w.configDict = { nameList = "::/names/europe/europe.names" }
		w.modParams = params
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		T.worker({ "era_and_region", "transit_subsidy" }, w).update(nil, w.state, 1)
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then return c.p.params end
		end
		return nil
	end
	T.eq(sent({ era_and_region__notices = NOTIFICATION }).subsidy, false, "a new game: off, no line")
	T.eq(sent({ era_and_region__notices = NOTIFICATION, transit_subsidy = ON }).subsidy, 1)
	T.eq(sent({ era_and_region__notices = NOTIFICATION, transit_subsidy = ON, transit_subsidy__mult = MULT.x2 }).subsidy, 2)
	T.eq(sent({ era_and_region__notices = NOTIFICATION, transit_subsidy = 1 }).subsidy, false, "off")
end)

------------------------------------------------------------------------
-- passengers only
------------------------------------------------------------------------

T.test("fleet: the passengers' part per carrier, by capacity and only on a line", function()
	local w = world()
	fleetOf(w)
	-- a bus without a line, a mixed train (coach 100 + wagons 300), a
	-- vehicle of OTHER, one whose running cost raises
	vehicle(w, 506, "ROAD", 10000, { 40, 0 }, false)
	vehicle(w, 507, "RAIL", 40000, { 100, 300 })
	vehicle(w, 508, "OTHER", 99999, { 10 })
	vehicle(w, 509, "WATER", false, { 200, 0 })
	local wt, fail = fleet.weights(0)
	T.eq(fail, 1)
	T.eq(wt.ROAD.all, 50000); T.eq(wt.ROAD.pass, 10000, "the truck and the bus without a line: none")
	T.eq(wt.ROAD.n, 3); T.eq(wt.ROAD.np, 1)
	T.eq(wt.RAIL.all, 140000); T.eq(wt.RAIL.pass, 50000 + 40000 * 0.25)
	T.eq(wt.TRAM.pass, 20000)
	T.eq(wt.OTHER.all, 99999, "counted, never subsidised (model.CARRIERS)")
	T.eq(wt.WATER.all, 0, "unreadable running cost weighs nothing")
	-- the crew in the weight; the running cost as getRunningCost gives it
	-- (the price index in it already, written into the models by
	-- price_index: D-20261124-05), not x the index again
	local wt2 = fleet.weights(1000)
	T.eq(wt2.ROAD.all, 50000 + 3 * 1000); T.eq(wt2.ROAD.pass, 10000 + 1000)
	-- U5 (D-20261216-09, factors D-20261216-17): the crew by carrier, each
	-- vehicle its own carrier's amount (ROAD's x0.4, TRAM's x0.7); an
	-- unreadable running cost still weighs its crew
	local by = { ROAD = 400, RAIL = 1000, TRAM = 700, WATER = 1000, OTHER = 1000 }
	local wt3, fail3 = fleet.weights(by)
	T.eq(fail3, 1)
	T.eq(wt3.ROAD.all, 50000 + 3 * 400); T.eq(wt3.ROAD.pass, 10000 + 400)
	T.eq(wt3.RAIL.all, 140000 + 3 * 1000)
	T.eq(wt3.TRAM.all, 20000 + 700)
	T.eq(wt3.WATER.all, 1000, "running cost unreadable: its crew all the same")
	-- a carrier missing from the table: no crew (price_index off gives {})
	local wt4 = fleet.weights({ RAIL = 1000 })
	T.eq(wt4.ROAD.all, 50000); T.eq(wt4.RAIL.all, 143000)
	T.eq(fleet.weights({}).ROAD.all, 50000)
	-- no passenger cargo id, no capacities: no passengers
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() error("x") end }
	T.eq(fleet.weights(0).ROAD.pass, 0)
	T.eq(fleet.passengerShare({ config = {} }, 0), 0)
	-- none at all
	world()
	T.eq(next((fleet.weights(0))), nil)
end)

T.test("model: rows spent x the passengers' share x the rate; freight-only carriers get nothing", function()
	local wt = { ROAD = { all = 40000, pass = 10000, n = 2, np = 1 }, RAIL = { all = 50000, pass = 0, n = 1, np = 0 } }
	local prev = { month = 100, year = 1985, read = true, weights = wt,
		total = { ["ROAD.vehicle"] = -1000, ["ROAD.vmaint"] = -100, ["RAIL.vehicle"] = -5000 } }
	local now = { month = 101, year = 1985, read = true, weights = wt,
		total = { ["ROAD.vehicle"] = -9000, ["ROAD.vmaint"] = -2100, ["RAIL.vehicle"] = -15000,
			["ROAD.track"] = -1e9 } }
	local r = model.compute(prev, now, 0.4)
	T.eq(r.spent, 10000 + 10000)
	T.eq(r.carriers[1].carrier, "ROAD"); T.eq(r.carriers[1].spent, 10000); T.eq(r.carriers[1].share, 0.25)
	T.eq(r.carriers[1].amount, 1000)
	T.eq(r.carriers[2].carrier, "RAIL"); T.eq(r.carriers[2].amount, 0, "freight only")
	T.eq(r.amount, 1000)
	-- a refund is no cost; the same month / going back / no prev: nothing
	local refund = { month = 102, year = 1985, read = true, weights = wt, total = { ["ROAD.vehicle"] = -8000 } }
	T.eq(model.compute(now, refund, 0.4).amount, 0)
	T.eq(model.compute(now, now, 0.4), nil)
	T.eq(model.compute(now, prev, 0.4), nil)
	T.eq(model.compute(nil, now, 0.4), nil)
	-- a table not read: nothing
	T.eq(model.compute(prev, { month = 101, year = 1985, read = false, weights = wt }, 0.4).amount, 0)
	-- the vehicle rows only are kept
	local kept = model.vehicleRows(now.total)
	T.truthy(kept["ROAD.vehicle"] and kept["ROAD.vmaint"]); T.eq(kept["ROAD.track"], nil)
end)

T.test("model: TRAM rows read as ROAD's: the trams weigh in the ROAD row, nothing under TRAM", function()
	local wt = { ROAD = { all = 40000, pass = 10000, n = 2, np = 1 }, TRAM = { all = 20000, pass = 20000, n = 1, np = 1 } }
	local prev = { month = 100, year = 1985, read = true, weights = wt, alias = { TRAM = "ROAD" }, total = { ["ROAD.vehicle"] = 0 } }
	local now = { month = 101, year = 1985, read = true, weights = wt, alias = { TRAM = "ROAD" },
		total = { ["ROAD.vehicle"] = -6000, ["TRAM.vehicle"] = -6000 } }
	local r = model.compute(prev, now, 1)
	T.eq(#r.carriers, 1); T.eq(r.carriers[1].carrier, "ROAD")
	T.eq(r.carriers[1].share, 0.5); T.eq(r.amount, 3000)
end)

------------------------------------------------------------------------
-- with price_index, month by month
------------------------------------------------------------------------

-- vanilla's month: { carrier, kind, amount }
local SPEND = {
	{ "ROAD", "vehicle", 300000 }, { "ROAD", "vmaint", 30000 }, { "TRAM", "vehicle", 150000 },
	{ "RAIL", "vehicle", 400000 }, { "RAIL", "vmaint", 50000 }, { "RAIL", "track", 20000 }, { "ROAD", "street", 10000 },
}

local NAMES = { "price_index", "transit_subsidy" }

-- one game month: the GUI reads the table (both features) and sends, the
-- game script takes both snapshots and books from update, then vanilla
-- spends and the journal lands. Returns what landed of the mod's entries.
local function playMonth(w, m, names)
	local y = math.floor(m / 12)
	w.date = { year = y, month = m % 12 + 1 }
	w.year = y
	w.table()
	local n = #w.sent
	-- (7 days of the month gone: price_index bills by this clock)
	w.gameTime = m * 1000 + 300
	w.appTime = w.appTime + 3
	T.worker(names or NAMES, w).guiUpdate(nil, w.state, w.guiState)
	for i = n + 1, #w.sent do
		local c = w.sent[i]
		if c.kind == "event" and (c.name == LEDGER or c.name == PI_LEDGER) then
			T.worker(names or NAMES, w).handleEvent(nil, w.state, "", c.id, c.name, c.p)
		end
	end
	w.gameTime = m * 1000 + 310
	T.worker(names or NAMES, w).update(nil, w.state, 1)
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], y, -e[3]) end
	return w.applyJournal(y)
end

local function run(opts, from, count, names)
	local w = world(opts)
	api.util.getDefaultYearDuration = function() return 12000 end
	fleetOf(w)
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], math.floor(from / 12) - 1, -e[3] * 12) end
	for _, e in ipairs(SPEND) do w.add_(e[1], e[2], math.floor(from / 12), -e[3] * (from % 12)) end
	local months = {}
	for m = from, from + count - 1 do
		local before = #subsidies(w)
		local landed = playMonth(w, m, names)
		local s = slice(w)
		local new = {}
		for i = before + 1, #subsidies(w) do new[#new + 1] = subsidies(w)[i] end
		months[#months + 1] = { m = m, landed = landed, last = s and s.last, sub = new, pi = slice(w, "price_index") }
	end
	return w, months
end

-- the passengers' share of a row carrier with the crew in the weights, as
-- the GUI weighs them, the two reads' weights summed (model.share). The
-- running cost is getRunningCost as it is: in game it holds the price
-- index already (price_index writes it into the models, D-20261124-05),
-- so it is not multiplied again
local function shares(m1, m2, merged)
	local sum = {}
	for _, m in ipairs({ m1, m2 }) do
		local y = math.floor(m / 12)
		local Wi = P.wageAt(y)
		local crew = FIXED * Wi
		local function w(rc) return rc + crew end
		-- buses and trucks x0.4 of the crew, trams x0.7 (D-20261216-17), as
		-- price_index bills it
		local function wr(rc) return rc + crew * 0.4 end
		local function wt(rc) return rc + crew * 0.7 end
		local rows = {
			ROAD = { all = wr(10000) + wr(30000), pass = wr(10000) },
			RAIL = { all = 2 * w(50000), pass = w(50000) },
			TRAM = { all = wt(20000), pass = wt(20000) },
		}
		if merged then rows.ROAD = { all = rows.ROAD.all + rows.TRAM.all, pass = rows.ROAD.pass + rows.TRAM.pass } end
		for c, r in pairs(rows) do
			sum[c] = sum[c] or { all = 0, pass = 0 }
			sum[c].all, sum[c].pass = sum[c].all + r.all, sum[c].pass + r.pass
		end
	end
	local out = {}
	for c, r in pairs(sum) do out[c] = r.pass / r.all end
	return out
end

local function expectMonths(w, months, merged)
	if os.getenv("TS_DEBUG") then for _, l in ipairs(w.logs) do print(l) end end
	T.eq(months[1].last, nil, "the first month is a starting point")
	for i = 2, #months do
		local mo, prev = months[i], months[i - 1]
		local tag = "month " .. mo.m
		local rate = rates.rateOf("europe", math.floor(prev.m / 12))
		local sh = shares(prev.m, mo.m, merged)
		-- price_index's nominal stays vanilla's amount: the subsidy never
		-- enters it
		local b = mo.pi.last
		T.eq(b.vehicle, 850000, tag .. ": price_index's nominal running cost")
		T.eq(b.vmaint, 80000, tag)
		-- no running cost or maintenance surcharge in the rows
		-- (D-20261124-05): the rows carry the index once, as the engine
		-- charged them (the maintenance follows the running costs), so the
		-- subsidy refunds x the index once; price_index surcharges the track
		-- and road upkeep only, rows the subsidy does not read
		T.near(b.surcharge, (20000 + 10000) * (b.price - 1), 4, tag .. ": no running cost or maintenance surcharge")
		-- the subsidy: what the vehicle rows spent (vanilla's + price_index's
		-- entries in them that landed after the older read), x share x rate
		local want = {}
		for _, c in ipairs({ "ROAD", "RAIL", "TRAM" }) do
			if not (merged and c == "TRAM") then
				local spent = 0
				for _, e in ipairs(SPEND) do
					local row = (merged and e[1] == "TRAM") and "ROAD" or e[1]
					if row == c and (e[2] == "vehicle" or e[2] == "vmaint") then spent = spent + e[3] end
				end
				for _, kind in ipairs({ "vehicle", "vmaint" }) do spent = spent - (prev.landed[c .. "." .. kind] or 0) end
				want[c] = math.floor(spent * sh[c] * rate + 0.5)
			end
		end
		local got = {}
		for _, j in ipairs(mo.sub) do
			T.eq(j.entry.category.type, J.Type.SUBSIDY, tag)
			T.truthy(j.entry.amount > 0, tag .. ": money in")
			for name, v in pairs(J.Carrier) do if v == j.entry.category.carrier then got[name] = (got[name] or 0) + j.entry.amount end end
		end
		for c, v in pairs(want) do T.near(got[c] or 0, v, 1, tag .. " " .. c) end
		if merged then T.eq(got.TRAM, nil, tag .. ": nothing under TRAM") end
		-- the price_index entries were in the rows (the AoM costs are paid back too)
		if i > 2 then T.truthy((prev.landed["RAIL.vehicle"] or 0) < 0, tag .. ": price_index booked in the rows") end
		-- the subsidies of the month before landed in the SUBSIDY row and are
		-- not in this month's cost
		if i > 2 then T.truthy((prev.landed["ROAD.subsidy"] or 0) > 0, tag) end
	end
	T.eq(w.logsWith("transit_subsidy: WARNING"), 0)
	T.eq(w.logsWith("price_index: WARNING bill"), 0, "price_index's insurance never needed")
end

T.test("with price_index: every month once, no double count (own entries, next month's nominal)", function()
	local w, months = run({}, 1985 * 12 + 2, 6)
	expectMonths(w, months, false)
	-- the subsidy's month summary for the telemetry
	local ms = slice(w).month_summary
	T.truthy(ms and type(ms.month) == "number", "keyed by a game month")
	T.eq(ms.v.rate, 0.40); T.eq(ms.v.mult, 1); T.eq(ms.v.rate_table, 0.40)
	T.truthy(ms.v.subsidy > 0 and ms.v.cost > 0 and ms.v.spent > ms.v.cost)
	T.eq(ms.v.subsidy, ms.v.subsidy_road + ms.v.subsidy_rail + ms.v.subsidy_tram)
	for _, v in pairs(ms.v) do T.eq(type(v), "number") end
	T.eq(w.logsWith("transit_subsidy: subsidy 1985-"), 5)
end)

T.test("with price_index: TRAM rows handed out as ROAD's are read once", function()
	local w, months = run({ merged = true }, 1985 * 12 + 2, 5)
	expectMonths(w, months, true)
	T.truthy(slice(w).snap.alias and slice(w).snap.alias.TRAM == "ROAD")
end)

T.test("with price_index: over a year change", function()
	local w, months = run({}, 1985 * 12 + 9, 6)
	expectMonths(w, months, false)
end)

T.test("without price_index: vanilla's costs only, the same flow", function()
	local w, months = run({}, 1985 * 12 + 2, 3, { "transit_subsidy" })
	local mo = months[3]
	local sh = 10000 / 40000
	local roadSpent = 300000 + 30000
	local got = 0
	for _, j in ipairs(mo.sub) do if j.entry.category.carrier == J.Carrier.ROAD then got = got + j.entry.amount end end
	T.eq(got, math.floor(roadSpent * sh * 0.40 + 0.5))
	T.eq(slice(w, "price_index"), nil)
end)

T.test("x0: nothing booked; a decade at 0%: nothing booked", function()
	local w = world()
	w.modParams = { transit_subsidy = ON, transit_subsidy__mult = MULT.x0 }
	local _, months = (function()
		local ww, mm = w, {}
		api.util.getDefaultYearDuration = function() return 12000 end
		fleetOf(ww)
		for m = 1985 * 12 + 2, 1985 * 12 + 4 do playMonth(ww, m) mm[#mm + 1] = slice(ww) end
		return ww, mm
	end)()
	T.eq(#subsidies(w), 0)
	T.eq(slice(w).last.subsidy, 0, "x0 pays nothing")
	T.eq(slice(w).pending, nil)
	-- 1955 in Europe: 0%
	local w2, m2 = run({}, 1955 * 12 + 2, 3)
	T.eq(#subsidies(w2), 0)
	T.eq(m2[3].last.rate, 0)
end)

T.test("off: vanilla (no snapshot, no entries)", function()
	local w = world()
	w.modParams = { transit_subsidy = 1 }
	api.util.getDefaultYearDuration = function() return 12000 end
	fleetOf(w)
	for m = 1985 * 12 + 2, 1985 * 12 + 4 do playMonth(w, m) end
	for _, c in ipairs(w.sent) do T.truthy(c.name ~= LEDGER, "no snapshot") end
	T.eq(#subsidies(w), 0)
	T.eq(slice(w), nil)
end)

------------------------------------------------------------------------
-- the game script's edges
------------------------------------------------------------------------

local function snap(month, year, total, weights, read)
	return { month = month, year = year, read = read ~= false, total = total or {}, weights = weights or {} }
end
local WT = { ROAD = { all = 100, pass = 100, n = 1, np = 1 } }

local function ledgerEvent(w, p)
	return T.worker("transit_subsidy", w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", LEDGER, p)
end

T.test("game script: booked from update only, once, not between a build's pre and post", function()
	local w = world()
	ledgerEvent(w, snap(1985 * 12, 1985, { ["ROAD.vehicle"] = 0 }, WT))
	ledgerEvent(w, snap(1985 * 12 + 1, 1985, { ["ROAD.vehicle"] = -1000 }, WT))
	T.eq(#subsidies(w), 0, "nothing from handleEvent")
	T.eq(#slice(w).pending, 1)
	local s = T.worker("transit_subsidy", w)
	s.handleEvent(nil, w.state, "", "", "onPreBuildProposal", {})
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	T.eq(#subsidies(w), 0, "held during a build")
	T.worker("transit_subsidy", w).handleEvent(nil, w.state, "", "", "onPostBuildProposal", {})
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	local j = subsidies(w)
	T.eq(#j, 1); T.eq(j[1].entry.amount, 400); T.eq(j[1].entry.category.carrier, J.Carrier.ROAD)
	T.eq(j[1].entry.time, -1); T.eq(j[1].player, 99)
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	T.eq(#subsidies(w), 1, "once")
	-- a resend of the same month: ignored
	ledgerEvent(w, snap(1985 * 12 + 1, 1985, { ["ROAD.vehicle"] = -9000 }, WT))
	T.eq(slice(w).pending, nil)
end)

T.test("game script: a table not read keeps the old base; an unusable snapshot is logged once; an unreadable state takes nothing", function()
	local w = world()
	ledgerEvent(w, snap(1985 * 12, 1985, { ["ROAD.vehicle"] = 0 }, WT))
	ledgerEvent(w, snap(1985 * 12 + 1, 1985, {}, WT, false))
	T.eq(slice(w).pending, nil)
	T.eq(slice(w).snap.month, 1985 * 12 + 1); T.eq(slice(w).snap.total["ROAD.vehicle"], 0)
	ledgerEvent(w, snap(1985 * 12 + 2, 1985, { ["ROAD.vehicle"] = -2000 }, WT))
	T.eq(slice(w).pending[1].amount, 800, "two months' costs with the next read")
	ledgerEvent(w, "junk"); ledgerEvent(w, { month = "x" })
	T.eq(w.logsWith("ledger snapshot unusable"), 1)
	-- broken state
	local w2 = world()
	w2.state.get = function() error("unreadable") end
	ledgerEvent(w2, snap(1985 * 12, 1985, {}, WT))
	T.eq(w2.state.data, nil)
end)

T.test("onDisable: what was not sent goes, it starts afresh", function()
	local w = world()
	-- an update while on: the core then knows it was on
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	ledgerEvent(w, snap(1985 * 12, 1985, { ["ROAD.vehicle"] = 0 }, WT))
	ledgerEvent(w, snap(1985 * 12 + 1, 1985, { ["ROAD.vehicle"] = -1000 }, WT))
	T.truthy(slice(w).pending)
	w.modParams = { transit_subsidy = 1 }
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	T.eq(slice(w).pending, nil); T.eq(slice(w).snap, nil)
	T.eq(#subsidies(w), 0)
end)

T.test("GUI: one snapshot a month on the read day, vehicle rows and weights only", function()
	local w = world()
	fleetOf(w)
	w.add_("ROAD", "vehicle", 1985, -500); w.add_("RAIL", "track", 1985, -9)
	w.table()
	w.date = { year = 1985, month = 3, day = 7 }
	local s = T.worker("transit_subsidy", w)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 0, "before the 8th")
	w.date.day = 8
	w.appTime = w.appTime + 3
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	local p = w.sent[1].p
	T.eq(w.sent[1].name, LEDGER); T.eq(p.month, 1985 * 12 + 2); T.eq(p.read, true)
	T.eq(p.total["ROAD.vehicle"], -500); T.eq(p.total["RAIL.track"], nil)
	T.eq(p.weights.ROAD.pass, 10000)
	-- not again within the wait; taken: not again this month
	w.appTime = w.appTime + 5
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	ledgerEvent(w, p)
	w.appTime = w.appTime + 100
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#w.sent, 1)
	T.truthy(ledger ~= nil)
end)

T.test("GUI: a slow read of the table and the fleet (perf's clock) logs one line, a quick one none", function()
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local function run(stepUs)
		local w = world()
		fleetOf(w)
		w.add_("ROAD", "vehicle", 1985, -500)
		w.table()
		w.date = { year = 1985, month = 3, day = 8 }
		local us = 0
		-- every read of perf's clock moves it on; the GUI's clock stands
		perf._setClock(function() us = us + stepUs; return us end)
		local ok, err = pcall(function() T.worker("transit_subsidy", w).guiUpdate(nil, w.state, w.guiState) end)
		perf._setClock(nil)
		if not ok then error(err, 0) end
		T.eq(#w.sent, 1, "the snapshot sent")
		return w.logsWith("transit_subsidy: ledger and fleet read ms")
	end
	T.eq(run(10000), 0, "10 ms: no line")
	T.eq(run(60000), 1, "60 ms: one line")
end)

------------------------------------------------------------------------
-- review additions
------------------------------------------------------------------------

T.test("x2 and x0.5 pay twice and half of x1 through the monthly flow", function()
	local function total(mult)
		local w = world()
		if mult then w.modParams = { transit_subsidy = ON, transit_subsidy__mult = mult } end
		api.util.getDefaultYearDuration = function() return 12000 end
		fleetOf(w)
		for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 1984, -e[3] * 12) end
		for _, e in ipairs(SPEND) do w.add_(e[1], e[2], 1985, -e[3] * 2) end
		for m = 1985 * 12 + 2, 1985 * 12 + 4 do playMonth(w, m, { "transit_subsidy" }) end
		local sum = 0
		for _, j in ipairs(subsidies(w)) do sum = sum + j.entry.amount end
		return sum, slice(w).last.rate
	end
	local one, r1 = total(nil)
	local two, r2 = total(MULT.x2)
	local half, r05 = total(MULT.x05)
	T.truthy(one > 0)
	T.near(two, 2 * one, 4); T.near(half, one / 2, 4)
	T.eq(r1, 0.40); T.eq(r2, 0.80); T.eq(r05, 0.20)
end)

-- the game script with era_and_region's slice in the state (read through
-- ctx.peek); the subsidy of one month at month m
local function withRegion(eraSlice, m)
	local w = world()
	local era = T.feature("era_and_region")
	w.state.data = { f = { era_and_region = eraSlice }, v = { era_and_region = era.gameScript.stateVersion }, core = {} }
	local names = { "era_and_region", "transit_subsidy" }
	local function ev(month, spent)
		T.worker(names, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", LEDGER,
			{ month = month, year = math.floor(month / 12), read = true, total = { ["ROAD.vehicle"] = spent }, weights = { ROAD = { all = 1, pass = 1, n = 1, np = 1 } } })
	end
	ev(m, 0)
	ev(m + 1, -100000)
	return slice(w).last
end

T.test("game script: the region from era_and_region's slice, a switch blended month by month", function()
	T.eq(withRegion({ region = "japan" }, 1985 * 12 + 2).rate, 0.05)
	T.eq(withRegion({ region = "north_america" }, 1975 * 12 + 2).subsidy, 20000)
	T.eq(withRegion({ region = "north_america" }, 1965 * 12 + 2).subsidy, 0)
	-- Europe -> Japan from 1980: half way in mid-1982 (month by month)
	local sw = { region = "japan", from = "europe", switchYear = 1980 }
	local a = withRegion(sw, 1982 * 12 + 6).rate
	T.near(a, 0.40 + (0.05 - 0.40) * 0.5, 1e-9)
	local b = withRegion(sw, 1982 * 12 + 7).rate
	T.truthy(b < a and b > 0.05, "the next month a little lower")
end)

T.test("game script: a decade boundary pays the older month's decade", function()
	-- December 1969 .. January 1970 in Europe: the 1960s' 10%
	T.eq(withRegion({ region = "europe" }, 1969 * 12 + 11).rate, 0.10)
	T.eq(withRegion({ region = "europe" }, 1970 * 12).rate, 0.25)
end)

T.test("model: a carrier no longer aliased has no base", function()
	local wt = { ROAD = { all = 1, pass = 1, n = 1, np = 1 }, TRAM = { all = 1, pass = 1, n = 1, np = 1 } }
	-- TRAM read as ROAD's before, as its own now: TRAM is not paid this month
	local p2 = { month = 100, year = 1985, read = true, weights = wt, alias = { TRAM = "ROAD" }, total = { ["ROAD.vehicle"] = -50 } }
	local n2 = { month = 101, year = 1985, read = true, weights = wt,
		total = { ["ROAD.vehicle"] = -150, ["TRAM.vehicle"] = -5000 } }
	local r2 = model.compute(p2, n2, 1)
	T.eq(#r2.carriers, 1); T.eq(r2.carriers[1].carrier, "ROAD"); T.eq(r2.amount, 100)
end)

T.test("era line: a share with a fraction shows one decimal (x0.5 of Japan's 5%)", function()
	T.eq(rates.lines("japan", 1970, 0.5).ja[1]:sub(1, #"公共交通への補助 0% → 2.5%"), "公共交通への補助 0% → 2.5%")
	T.eq(rates.pct(0.25), "25%"); T.eq(rates.pct(0.025), "2.5%")
end)

T.test("month summary: months counts from the last table read after a month not read", function()
	local w = world()
	api.util.getDefaultYearDuration = function() return 12000 end
	local function ev(p) ledgerEvent(w, p) end
	local a = snap(1985 * 12, 1985, { ["ROAD.vehicle"] = 0 }, WT); a.at = 5
	ev(a)
	ev(snap(1985 * 12 + 1, 1985, {}, WT, false))
	ev(snap(1985 * 12 + 2, 1985, { ["ROAD.vehicle"] = -2000 }, WT))
	T.eq(slice(w).month_summary.v.months, 2)
	T.eq(slice(w).month_summary.v.subsidy, 800)
end)

-- D-20261126-21: in a new game (no param for it: it is hidden) the feature
-- is off. Nothing of it runs: no snapshot, no subsidy, no slice, no warning,
-- and price_index's monthly flow (its sends, its journal entries, its slice)
-- is the same as with price_index alone
T.test("hidden and off in a new game: no subsidy, and price_index's months as without it", function()
	local function journal(w)
		local out = {}
		for _, c in ipairs(w.sent) do
			if c.kind == "journal" then
				out[#out + 1] = string.format("%s %s %s", tostring(c.entry.category.type), tostring(c.entry.category.carrier), tostring(c.entry.amount))
			elseif c.kind == "event" then
				out[#out + 1] = "event " .. tostring(c.name)
			end
		end
		return table.concat(out, "\n")
	end
	local function piSlice(w)
		local s = slice(w, "price_index") or {}
		local keys = {}
		for k in pairs(s) do keys[#keys + 1] = k end
		table.sort(keys)
		local out = {}
		for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(type(s[k]) == "table" and #s[k] or s[k]) end
		return table.concat(out, ",")
	end
	local both, mb = run({ params = {} }, 1985 * 12 + 2, 4, NAMES)
	local alone, ma = run({ params = {} }, 1985 * 12 + 2, 4, { "price_index" })
	T.eq(#subsidies(both), 0, "no subsidy booked")
	T.eq(slice(both), nil, "no slice: its hooks never ran")
	for _, c in ipairs(both.sent) do T.truthy(not (c.kind == "event" and c.name == LEDGER), "no snapshot sent") end
	T.eq(both.logsWith("transit_subsidy"), 0, "not a line in the log")
	T.eq(journal(both), journal(alone), "the same sends and entries")
	T.truthy(journal(alone):find("event", 1, true), "price_index did send")
	T.eq(piSlice(both), piSlice(alone), "price_index's slice")
	T.eq(#mb, #ma)
	for i = 1, #ma do T.eq(#(mb[i].landed or {}), #(ma[i].landed or {}), "what landed, month " .. i) end
end)

T.test("bill ring U2: the subsidy sent goes into the ring as an income (positive), per carrier", function()
	local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
	local w = world()
	w.gameTime = 5 * 100
	ledgerEvent(w, snap(1985 * 12, 1985, { ["ROAD.vehicle"] = 0 }, WT))
	ledgerEvent(w, snap(1985 * 12 + 1, 1985, { ["ROAD.vehicle"] = -1000 }, WT))
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	local j = subsidies(w)
	T.eq(#j, 1)
	local r = w.state.data.core.ring
	T.eq(ring.at(r, 5, "ROAD", "subsidy"), j[1].entry.amount)
	T.eq(ring.at(r, 5), 400)
	T.worker("transit_subsidy", w).update(nil, w.state, 1)
	T.eq(ring.at(w.state.data.core.ring, 5), 400, "once")
end)

-- vanilla's finance window names the row "助成金" (msgid "Subsidies"), so
-- the description points there; only that word was approved for change
-- (2026-12-16), so the other "補助金" and the English stay as they were
T.test("texts: the description names vanilla's finance row 助成金", function()
	T.truthy(f.description.ja:find("財務では助成金の行に入り、", 1, true))
	T.eq(f.description.ja:find("補助金の行", 1, true), nil)
	T.truthy(f.description.ja:find("補助金として払い戻します", 1, true))
	-- vanilla's own subsidies are its "助成金" too (approved 2026-12-16)
	T.truthy(f.description.ja:find("バニラの助成金には触りません", 1, true))
	T.eq(f.description.ja:find("バニラの補助金", 1, true), nil)
end)

-- only that one word changed: the mod's own refund keeps "補助金" once, and
-- "助成金" stands for vanilla's row and vanilla's subsidies only
T.test("texts: the description's 補助金 and 助成金, each where it belongs", function()
	local ja = f.description.ja
	local function count(w) local _, n = ja:gsub(w, "") return n end
	T.eq(count("補助金"), 1, "the mod's refund only")
	T.eq(count("助成金"), 2, "vanilla's finance row and vanilla's subsidies")
	T.truthy(ja:find("毎月、補助金として払い戻します", 1, true))
end)
