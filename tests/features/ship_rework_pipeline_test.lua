-- ship_rework: the whole loadModel path on real ships, stats -> cargo ->
-- cost -> recost, through the feature's own modifier (each part has its
-- own tests; this one checks that they fit together: what stats.lua writes
-- is what cargo.lua then merges, and what both leave is what cost.lua and
-- base's pricing read).
--
-- The fixtures are the ships' .mdl fields the four steps read or write,
-- copied from the files (vanilla's base/content/vehicle/ship/<n>.zip for
-- dunara_castle, sternwheeler and british_columbia; the official mod's
-- wilhelm_v02.mdl and ds_schaffhausen_v02.mdl, mod.io 6435532), 2026-11-23:
-- load configs with their seats and load indicators, speed, loadSpeed,
-- payload, years, and price / runningCosts as the .mdl has them (-1; base
-- prices them before the modifier, so the fixture is priced by the fake
-- first, as the game would hand it over).
local T = ...

local f = T.feature("ship_rework")
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"

local BASE = apply.BASE_MODULES[1]

local function seq(a, b)
	local r = {}
	for i = a, b do r[#r + 1] = i end
	return r
end

-- a fake of base's model_metadata_util.addCostMetadata for water vehicles:
-- per compartment the largest load config that carries anything (classes or
-- types included), the file's capacity, summed; mc = round(topSpeed x 0.65
-- x capacity / 4 x c); price = round(mc x 6 x priceScale) and runningCosts
-- = round(mc x runningCostScale), each only when below 0
local function fakeBase()
	local B = { calls = 0 }
	local c = 3.7 * 365 * 4 / 2 * 0.5 / 2
	function B.addCostMetadata(_fileName, data)
		B.calls = B.calls + 1
		local md = data.metadata
		local cap = 0
		for _, comp in ipairs(md.transportVehicle.compartments) do
			local best = 0
			for _, lc in ipairs(comp.loadConfigs) do
				local s = lc.cargoEntry.cargoTypeSet
				if #s.cargoClassesIncluded > 0 or #s.cargoTypesIncluded > 0 then best = math.max(best, lc.cargoEntry.capacity) end
			end
			cap = cap + best
		end
		local mc = math.floor(md.waterVehicle.topSpeed * 0.65 * cap / 4 * c + 0.5)
		if md.cost.price < 0 then md.cost.price = math.floor(mc * 6 * (md.cost.priceScale or 1) + 0.5) end
		if md.maintenance.runningCosts < 0 then
			md.maintenance.runningCosts = math.floor(mc * (md.maintenance.runningCostScale or 1) + 0.5)
		end
		return data
	end
	return B
end

local function lc(classes, capacity, indicator, seats)
	return { cargoEntry = { capacity = capacity,
		cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes, cargoTypesExcluded = {}, cargoTypesIncluded = {} },
		loadIndicator = indicator, seats = seats or {} }, toHide = {} }
end

local function model(fx, comps)
	local compartments = {}
	for i, lcs in ipairs(comps) do compartments[i] = { loadConfigs = lcs } end
	return { metadata = {
		availability = { yearFrom = fx.yearFrom, yearTo = fx.yearTo },
		cost = { price = -1 },
		maintenance = { lifespan = 36525, runningCosts = -1 },
		transportVehicle = { carrier = "WATER", compartments = compartments, loadSpeed = fx.loadSpeed,
			engineTransportModes = { fx.mode }, transportModes = { fx.mode } },
		waterVehicle = { topSpeed = fx.topSpeed, weightMaxPayload = fx.weightMaxPayload },
	} }
end

local REAL = {
	dunara_castle = function()
		return model({ yearFrom = 1875, yearTo = 1930, loadSpeed = 20, topSpeed = 5.5556, weightMaxPayload = 24000, mode = "SHIP" }, {
			{ lc({ "PASSENGERS", "UNIVERSAL" }, 80, "", seq(1, 20)), lc({ "UNIVERSAL" }, 80, "") },
			{ lc({ "PASSENGERS" }, 80, "", seq(21, 48)), lc({ "UNIVERSAL" }, 80, "") },
		})
	end,
	wilhelm_v02 = function()
		local function comp() return { lc({ "UNIVERSAL" }, 76, "bay_0"), lc({ "PASSENGERS", "UNIVERSAL" }, 76, "bay_0", seq(1, 31)) } end
		return model({ yearFrom = 1850, yearTo = 1910, loadSpeed = 20, topSpeed = 6.11111, weightMaxPayload = 0, mode = "SMALL_SHIP" },
			{ comp(), comp() })
	end,
	ds_schaffhausen_v02 = function()
		local function comp() return { lc({ "UNIVERSAL" }, 130, "bay_0"), lc({ "PASSENGERS", "UNIVERSAL" }, 130, "bay_0", seq(1, 48)) } end
		return model({ yearFrom = 1913, yearTo = 1985, loadSpeed = 40, topSpeed = 8.88889, weightMaxPayload = 0, mode = "SMALL_SHIP" },
			{ comp(), comp() })
	end,
	british_columbia = function()
		return model({ yearFrom = 1884, yearTo = 1948, loadSpeed = 10, topSpeed = 9.7222, weightMaxPayload = 12000, mode = "SMALL_SHIP" },
			{ { lc({ "UNIVERSAL" }, 40, "bay_0") } })
	end,
	sternwheeler = function()
		return model({ yearFrom = 1915, yearTo = 1960, loadSpeed = 10, topSpeed = 11.1111, weightMaxPayload = 18000, mode = "SMALL_SHIP" }, {
			{ lc({ "PASSENGERS" }, 60, ""), lc({ "UNIVERSAL" }, 60, "bay_0") },
			{ lc({ "PASSENGERS" }, 60, ""), lc({ "UNIVERSAL" }, 60, "bay_1") },
		})
	end,
}

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

local function has(t, v)
	for _, x in ipairs(t or {}) do if x == v then return true end end
	return false
end

-- every load config of a model, in order
local function configs(d)
	local out = {}
	for _, comp in ipairs(d.metadata.transportVehicle.compartments) do
		for _, l in ipairs(comp.loadConfigs) do out[#out + 1] = l.cargoEntry end
	end
	return out
end

-- one ship through the game's order: base prices the .mdl, then the
-- feature's loadModel modifier. Returns the data, the world (its log),
-- and the price base gave first
local function run(name)
	local d = REAL[name]()
	local payload = d.metadata.waterVehicle.weightMaxPayload
	local out, w, first
	local B = fakeBase()
	local old = package.loaded[BASE]
	package.loaded[BASE] = B
	apply.resetBase()
	local ok, err = pcall(function()
		B.addCostMetadata(file(name), d)
		first = { price = d.metadata.cost.price, runningCosts = d.metadata.maintenance.runningCosts }
		w = T.mock.world()
		T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
		out = w.applyModifiers("loadModel", file(name), d)
	end)
	package.loaded[BASE] = old
	apply.resetBase()
	if not ok then error(err, 0) end
	T.eq(out, d, name .. ": the same table")
	T.eq(B.calls, 2, name .. ": base priced it again")
	T.eq(w.logsWith("ship_rework: "), 1, name .. ": one log line")
	T.eq(w.logsWith("failed"), 0, name .. ": no part failed")
	T.eq(w.logsWith("NOT priced again"), 0, name)
	T.eq(w.logsWith("check this ship"), 0, name .. ": a listed ship is never named so")
	T.eq(d.metadata.waterVehicle.weightMaxPayload, payload, name .. ": payload stays vanilla's")
	return d, w, first
end

-- the scale cost.lua must have set, from the ship as the parts left it
local function wantScale(name, d, kmh, cargoShown, passengersOnly)
	local tv = d.metadata.transportVehicle
	T.eq(cost.cargoCapacity(tv), cargoShown, name .. ": cargo capacity for the size factor")
	T.eq(cost.passengersOnly(tv), passengersOnly, name .. ": passengers only")
	local s = cost.scale(kmh, cargoShown, false, passengersOnly)
	T.near(d.metadata.maintenance.runningCostScale, s, 1e-9, name .. ": runningCostScale")
	return s
end

local function rowOf(name) return tbl.rowOf(file(name)) end

T.test("pipeline: dunara castle ends a cargo ship, one UNIVERSAL loading per compartment, the row's capacity shown", function()
	local d, w, first = run("dunara_castle")
	local row = rowOf("dunara_castle")
	local tv = d.metadata.transportVehicle
	T.eq(#tv.compartments, 2)
	local shares = require("hummer_age_of_mobility::/features/ship_rework/stats.lua").split(row.capacity, 2)
	for i, comp in ipairs(tv.compartments) do
		-- stats gives both cargo configs the compartment's share, cargo then
		-- turns the mixed one into the UNIVERSAL one already there: one
		-- loading, not two
		T.eq(#comp.loadConfigs, 1, "compartment " .. i .. ": exactly one loading")
		local e = comp.loadConfigs[1].cargoEntry
		T.eq(#e.cargoTypeSet.cargoClassesIncluded, 1, "compartment " .. i)
		T.eq(e.cargoTypeSet.cargoClassesIncluded[1], "UNIVERSAL", "compartment " .. i)
		T.eq(e.capacity, shares[i] * tbl.CAPACITY_UNIT, "compartment " .. i)
		T.eq(#e.seats, 0, "compartment " .. i .. ": no seats")
	end
	for _, e in ipairs(configs(d)) do
		T.truthy(not has(e.cargoTypeSet.cargoClassesIncluded, "PASSENGERS"), "no passengers")
	end
	T.eq(cost.shownCapacity(tv), row.capacity, "the row's capacity shown")
	T.truthy(has(tv.transportModes, "SHIP"), "still a big ship")
	wantScale("dunara_castle", d, row.topSpeed or row.was.topSpeed, row.capacity, false)
	T.truthy(d.metadata.cost.price > first.price, "dearer to buy: it carries more")
	T.eq(w.logsWith("capacity " .. row.was.capacity .. " -> " .. row.capacity), 1)
	T.eq(w.logsWith("(listed)"), 1)
end)

T.test("pipeline: wilhelm (official) cargo only, its capacity kept", function()
	local d, w = run("wilhelm_v02")
	local tv = d.metadata.transportVehicle
	for i, comp in ipairs(tv.compartments) do
		T.eq(#comp.loadConfigs, 1, "compartment " .. i)
		local e = comp.loadConfigs[1].cargoEntry
		T.eq(e.cargoTypeSet.cargoClassesIncluded[1], "UNIVERSAL")
		T.eq(e.capacity, 76, "no capacity in the table: kept")
		T.eq(#e.seats, 0)
	end
	local row = rowOf("wilhelm_v02")
	T.eq(row.capacity, nil, "no capacity in the table")
	T.eq(cost.shownCapacity(tv), row.was.capacity)
	wantScale("wilhelm_v02", d, row.topSpeed or row.was.topSpeed, row.was.capacity, false)
	T.eq(w.logsWith("(official)"), 1)
end)

T.test("pipeline: ds schaffhausen (official) passengers only, its seats, size 1", function()
	local d, w = run("ds_schaffhausen_v02")
	local tv = d.metadata.transportVehicle
	for i, comp in ipairs(tv.compartments) do
		T.eq(#comp.loadConfigs, 1, "compartment " .. i)
		local e = comp.loadConfigs[1].cargoEntry
		T.eq(#e.cargoTypeSet.cargoClassesIncluded, 1)
		T.eq(e.cargoTypeSet.cargoClassesIncluded[1], "PASSENGERS")
		T.eq(e.capacity, 130); T.eq(#e.seats, 48)
	end
	T.eq(cost.shownCapacity(tv), rowOf("ds_schaffhausen_v02").was.capacity)
	-- size 1 (the specification's example: ship_rework_test.lua's SPEC_EXAMPLES)
	local s = wantScale("ds_schaffhausen_v02", d, 8.88889 * 3.6, 0, true)
	T.near(s, cost.speedFactor(8.88889 * 3.6), 1e-12)
	T.eq(w.logsWith("passengers only"), 1)
end)

T.test("pipeline: a fishing boat carries fish only, the row's capacity and loadSpeed", function()
	local d = run("british_columbia")
	local tv = d.metadata.transportVehicle
	T.eq(#tv.compartments[1].loadConfigs, 1)
	local s = tv.compartments[1].loadConfigs[1].cargoEntry.cargoTypeSet
	T.eq(#s.cargoClassesIncluded, 0)
	T.eq(#s.cargoTypesIncluded, 1)
	T.eq(s.cargoTypesIncluded[1], "::/cargos/fish/fish.cargo")
	-- stats.lua's capacity reaches the config cargo.lua then narrows to fish
	-- (ship_role_speed_spec_20261124: 10 -> 40)
	local row = rowOf("british_columbia")
	T.eq(row.capacity, 40)
	T.eq(cost.shownCapacity(tv), row.capacity)
	T.eq(tv.compartments[1].loadConfigs[1].cargoEntry.capacity, row.capacity * tbl.CAPACITY_UNIT)
	T.eq(tv.loadSpeed, row.loadSpeed)
	-- 35 km/h (9.7222 m/s), 40 cargo: 1.167 x 1 (small ships are not dearer)
	local sc = wantScale("british_columbia", d, 9.7222 * 3.6, row.capacity, false)
	T.near(sc, 9.7222 * 3.6 / 30, 1e-9)
	-- base prices fish like any cargo: still a priced ship
	T.truthy(d.metadata.cost.price > 0 and d.metadata.maintenance.runningCosts > 0)
	T.truthy(has(tv.transportModes, "SMALL_SHIP"))
end)

T.test("pipeline: sternwheeler the row's cargo over two compartments, its seats kept, the row's speed", function()
	local d, w = run("sternwheeler")
	local row = rowOf("sternwheeler")
	local shares = require("hummer_age_of_mobility::/features/ship_rework/stats.lua").split(row.capacity, 2)
	local tv = d.metadata.transportVehicle
	for i, comp in ipairs(tv.compartments) do
		T.eq(#comp.loadConfigs, 2, "compartment " .. i .. ": passengers and cargo, as before")
		T.eq(comp.loadConfigs[1].cargoEntry.cargoTypeSet.cargoClassesIncluded[1], "PASSENGERS")
		T.eq(comp.loadConfigs[1].cargoEntry.capacity, 60, "seats stay")
		T.eq(comp.loadConfigs[2].cargoEntry.cargoTypeSet.cargoClassesIncluded[1], "UNIVERSAL")
		T.eq(comp.loadConfigs[2].cargoEntry.capacity, shares[i] * tbl.CAPACITY_UNIT)
	end
	T.near(d.metadata.waterVehicle.topSpeed, row.topSpeed / 3.6, 1e-9)
	-- the size factor from the cargo, not from the seats
	wantScale("sternwheeler", d, row.topSpeed, row.capacity, false)
	T.eq(w.logsWith("capacity " .. row.was.capacity .. " -> " .. row.capacity .. ", km/h " .. row.was.topSpeed .. " -> " .. row.topSpeed), 1)
end)
