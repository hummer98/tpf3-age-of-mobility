-- ship_rework: ship roles by the speed in port (ship_role_speed_spec_20261124,
-- sections 2, 5 and 8). The numbers themselves are checked against the
-- specification in ship_rework_test.lua (its SPEC table); this file checks
-- what they are for: the general cargo ships load slower than vanilla, the
-- ships built for one cargo load faster than they do, the fishing boats
-- carry four times as much, the Votrans Towboat Cargo carries bulk alone
-- (the one ship that loses cargo: its goods, machines and fish), the general
-- ships keep all they carry, the three sale ends leave no year without a
-- ship of the kind, and the Sydfart runs at 22 km/h (section 9).
local T = ...

local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end
local function row(id)
	for _, r in ipairs(tbl.SHIPS) do if r.id == id then return r end end
	error("no row " .. id, 2)
end
local function loadSpeedOf(r) return r.loadSpeed or r.was.loadSpeed end

local function lc(classes, capacity, types)
	return { cargoEntry = { capacity = capacity, loadIndicator = "bay_0", seats = {},
		cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes, cargoTypesExcluded = {},
			cargoTypesIncluded = types or {} } }, toHide = {} }
end

local function model(comps, loadSpeed)
	local compartments = {}
	for i, lcs in ipairs(comps) do compartments[i] = { loadConfigs = lcs } end
	return { metadata = {
		availability = { yearFrom = 1935, yearTo = 1990 },
		cost = { price = -1 },
		maintenance = { runningCosts = -1 },
		transportVehicle = { carrier = "WATER", compartments = compartments, loadSpeed = loadSpeed or 20,
			transportModes = { "SMALL_SHIP" }, engineTransportModes = { "SMALL_SHIP" } },
		waterVehicle = { topSpeed = 9.1667, weightMaxPayload = 36000 },
	} }
end

local function fakeCtx()
	local ctx = { warns = {} }
	ctx.log = { warn = function(s) ctx.warns[#ctx.warns + 1] = s end, info = function() end }
	return ctx
end

local function classesOf(l) return table.concat(l.cargoEntry.cargoTypeSet.cargoClassesIncluded, "+") end

-- vanilla's load configs (base/content/vehicle/ship/<n>.zip, the .mdl's
-- capacity: four times the shown one), as ship_rework_cargo_test and
-- ship_rework_stats_test copy them
local REAL = {
	votrans_universal = function() return model({ { lc({ "BULK" }, 120), lc({ "FLATBED", "GOODS" }, 120) } }) end,
	british_columbia = function() return model({ { lc({ "UNIVERSAL" }, 40) } }, 10) end,
	kakadua = function() return model({ { lc({ "UNIVERSAL" }, 60) } }, 20) end,
	baltica = function() return model({ { lc({ "UNIVERSAL" }, 80) } }, 20) end,
}

-- the general cargo ships: they may carry anything (the specification's
-- section 2)
local GENERAL = { "wilhelm", "dunara_castle", "sydfart", "terra_nova", "wopper" }
local FISHING = { "british_columbia", "kakadua", "baltica" }
-- the ships built for one cargo that the specification keeps fast: the
-- tankers and the bulk-only Votrans
local SPECIALISED = { "zoroaster", "votrans_tanker", "damen_tanker", "luise_deymann", "votrans_universal" }

------------------------------------------------------------------------
-- the design's directions
------------------------------------------------------------------------

T.test("role speed: the five general cargo ships load at 0.6 of vanilla's loadSpeed", function()
	for _, id in ipairs(GENERAL) do
		local r = row(id)
		T.truthy(r.loadSpeed, id .. ": a loadSpeed of its own")
		T.near(r.loadSpeed, r.was.loadSpeed * 0.6, 1e-9, id)
		T.truthy(r.loadSpeed < r.was.loadSpeed, id .. ": slower than vanilla")
		-- may still carry anything: no cargo kind, or passengers alone taken out
		T.truthy(r.cargo == nil or r.cargo == "cargo_only", id .. ": no cargo taken out")
	end
end)

T.test("role speed: every fishing boat and every specialised ship loads faster than every general cargo ship", function()
	local slowest = math.huge
	local fastestGeneral = 0
	for _, id in ipairs(GENERAL) do fastestGeneral = math.max(fastestGeneral, loadSpeedOf(row(id))) end
	for _, id in ipairs(FISHING) do
		local s = loadSpeedOf(row(id))
		slowest = math.min(slowest, s)
		T.truthy(s > fastestGeneral, id .. " " .. s .. " > " .. fastestGeneral)
	end
	for _, id in ipairs(SPECIALISED) do
		local s = loadSpeedOf(row(id))
		T.truthy(s > fastestGeneral, id .. " " .. s .. " > " .. fastestGeneral)
	end
	-- the fishing boats well ahead of the general ships (the specification's
	-- section 1: loading "much faster")
	T.truthy(slowest >= 2 * fastestGeneral, "fishing boats at least twice the general ships: " .. slowest)
end)

T.test("role speed: the fishing boats carry fish alone, four times vanilla's capacity, loadSpeed 40", function()
	for _, id in ipairs(FISHING) do
		local r = row(id)
		T.eq(r.cargo, "fish_only", id)
		T.eq(r.capacity, 4 * r.was.capacity, id .. " capacity")
		T.eq(r.loadSpeed, 40, id .. " loadSpeed")
		T.truthy(r.loadSpeed > r.was.loadSpeed, id .. ": faster than vanilla")
		T.eq(r.topSpeed, nil, id .. ": top speed unchanged")
	end
end)

T.test("role speed: the ships the specification leaves alone", function()
	-- herkules_xi_universal: the modern multi-purpose ship, fast, all its cargo
	local h = row("herkules_xi_universal")
	T.eq(h.loadSpeed, 25); T.eq(h.cargo, nil)
	-- sternwheeler: already the slowest (10), its passengers load at it too
	local s = row("sternwheeler")
	T.eq(s.loadSpeed, nil); T.eq(s.was.loadSpeed, 10)
	-- the tankers: loadSpeed and liquid kept
	T.eq(row("votrans_tanker").loadSpeed, 25)
	for _, id in ipairs({ "zoroaster", "votrans_tanker", "damen_tanker", "luise_deymann" }) do
		local r = row(id)
		T.eq(r.cargo, nil, id .. ": cargo kept")
		if id ~= "votrans_tanker" then T.eq(r.loadSpeed, nil, id .. ": loadSpeed unchanged") end
	end
	-- the container ships keep stage 2's numbers
	T.eq(row("tora_typ").loadSpeed, nil)
	T.eq(row("virgo_universal").loadSpeed, 30)
	T.eq(row("yara_birkeland").loadSpeed, 35)
end)

-- the store years of the ships whose sale ends meet (base build 40444's
-- .mdl files, as ship_rework_stats_test's fixture has them; the table's
-- own yearFrom where it has one)
local YEAR_FROM = { votrans_tanker = 1935, damen_tanker = 1996, wopper = 1950 }

T.test("role speed: the sale ends leave no year without a tanker or a small ship for goods and machines", function()
	-- tankers: Zoroaster to 1935, Votrans Tanker 1935 to 1996, Damen from 1996
	T.eq(row("zoroaster").yearTo, 1935); T.eq(row("zoroaster").was.yearTo, 1910)
	T.truthy(row("zoroaster").yearTo >= YEAR_FROM.votrans_tanker, "zoroaster meets the Votrans Tanker")
	T.eq(row("votrans_tanker").yearTo, 1996); T.eq(row("votrans_tanker").was.yearTo, 1990)
	T.truthy(row("votrans_tanker").yearTo >= YEAR_FROM.damen_tanker, "the Votrans Tanker meets the Damen")
	-- small ships for goods and machines: the Votrans is bulk only now, so
	-- the Sydfart goes on to the Wopper
	T.eq(row("sydfart").yearTo, 1950); T.eq(row("sydfart").was.yearTo, 1930)
	T.truthy(row("sydfart").yearTo >= YEAR_FROM.wopper, "the Sydfart meets the Wopper")
	T.eq(row("wopper").yearTo, 0, "the Wopper has no end")
end)

------------------------------------------------------------------------
-- bulk_only (cargo.lua)
------------------------------------------------------------------------

T.test("bulk_only: the Votrans' FLATBED+GOODS config goes, BULK alone is kept, capacity kept", function()
	local d = REAL.votrans_universal()
	local ctx = fakeCtx()
	local ch = cargo.apply(file("votrans_universal"), d, row("votrans_universal"), ctx)
	T.eq(ch[1], "cargo bulk_only (load configs 2 -> 1)")
	local lcs = d.metadata.transportVehicle.compartments[1].loadConfigs
	T.eq(#lcs, 1)
	T.eq(classesOf(lcs[1]), "BULK")
	T.eq(#lcs[1].cargoEntry.cargoTypeSet.cargoTypesIncluded, 0)
	T.eq(lcs[1].cargoEntry.capacity, 120, "capacity kept")
	T.eq(#ctx.warns, 0)
	-- again: nothing more to do
	T.eq(cargo.apply(file("votrans_universal"), d, row("votrans_universal"), ctx), nil)
	-- the modes stay
	T.eq(d.metadata.transportVehicle.transportModes[1], "SMALL_SHIP")
end)

T.test("bulk_only: every compartment; a mixed config keeps BULK alone; cargo types dropped", function()
	local function comp() return { lc({ "FLATBED", "GOODS" }, 640), lc({ "BULK" }, 640) } end
	local d = model({ comp(), comp() })
	T.eq(cargo.apply(file("x"), d, { cargo = "bulk_only" }, fakeCtx())[1], "cargo bulk_only (load configs 4 -> 2)")
	for i, c in ipairs(d.metadata.transportVehicle.compartments) do
		T.eq(#c.loadConfigs, 1, "compartment " .. i)
		T.eq(classesOf(c.loadConfigs[1]), "BULK", "compartment " .. i)
	end
	d = model({ { lc({ "LIQUID", "BULK" }, 40, { "::/cargos/fish/fish.cargo" }) } })
	cargo.apply(file("x"), d, { cargo = "bulk_only" }, fakeCtx())
	local l = d.metadata.transportVehicle.compartments[1].loadConfigs[1]
	T.eq(classesOf(l), "BULK")
	T.eq(#l.cargoEntry.cargoTypeSet.cargoTypesIncluded, 0)
end)

T.test("bulk_only: a ship with no BULK config stays as it was, one warning; odd data passes", function()
	local d = model({ { lc({ "LIQUID" }, 120) } })
	local ctx = fakeCtx()
	T.eq(cargo.apply(file("odd"), d, { cargo = "bulk_only" }, ctx), nil)
	T.eq(classesOf(d.metadata.transportVehicle.compartments[1].loadConfigs[1]), "LIQUID")
	T.eq(#ctx.warns, 1)
	-- one compartment of two with no bulk: the whole ship stays
	d = model({ { lc({ "BULK" }, 120), lc({ "GOODS" }, 120) }, { lc({ "GOODS" }, 120) } })
	T.eq(cargo.apply(file("odd2"), d, { cargo = "bulk_only" }, ctx), nil)
	T.eq(#d.metadata.transportVehicle.compartments[1].loadConfigs, 2)
	T.eq(#ctx.warns, 2, "one warning for each ship")
	T.eq(cargo.apply(file("odd"), nil, { cargo = "bulk_only" }, ctx), nil)
	T.eq(cargo.apply(file("odd"), {}, { cargo = "bulk_only" }, ctx), nil)
	T.eq(cargo.apply(file("odd"), model({}), { cargo = "bulk_only" }, ctx), nil)
	T.eq(cargo.apply(file("odd"), model({ {} }), { cargo = "bulk_only" }, ctx), nil)
end)

------------------------------------------------------------------------
-- stats.lua then cargo.lua, as apply.lua runs them
------------------------------------------------------------------------

local function both(id, d)
	local r = row(id)
	stats.apply(file(r.file or r.id), d, r, {})
	cargo.apply(file(r.file or r.id), d, r, fakeCtx())
	return d.metadata.transportVehicle, r
end

T.test("stats then cargo: the Votrans Towboat Cargo, 260 bulk, loadSpeed 25", function()
	local tv, r = both("votrans_universal", REAL.votrans_universal())
	T.eq(#tv.compartments[1].loadConfigs, 1)
	T.eq(classesOf(tv.compartments[1].loadConfigs[1]), "BULK")
	T.eq(tv.compartments[1].loadConfigs[1].cargoEntry.capacity, r.capacity * tbl.CAPACITY_UNIT)
	T.eq(cost.shownCapacity(tv), 260)
	T.eq(tv.loadSpeed, 25)
end)

T.test("stats then cargo: each fishing boat fish only, its new capacity on the fish config, loadSpeed 40", function()
	for _, id in ipairs(FISHING) do
		local d = REAL[id]()
		local tv, r = both(id, d)
		local lcs = tv.compartments[1].loadConfigs
		T.eq(#lcs, 1, id)
		T.eq(lcs[1].cargoEntry.cargoTypeSet.cargoTypesIncluded[1], cargo.FISH, id)
		T.eq(#lcs[1].cargoEntry.cargoTypeSet.cargoClassesIncluded, 0, id)
		T.eq(lcs[1].cargoEntry.capacity, r.capacity * tbl.CAPACITY_UNIT, id)
		T.eq(cost.shownCapacity(tv), r.capacity, id)
		T.eq(tv.loadSpeed, 40, id)
		-- a second pass on the fish-only config (the type, no class) keeps
		-- the capacity: stats.lua counts a cargo type as cargo
		both(id, d)
		T.eq(cost.shownCapacity(tv), r.capacity, id .. " second pass")
		T.eq(#tv.compartments[1].loadConfigs, 1, id .. " second pass")
	end
	-- a config already fish only before stats (another mod's copy written so)
	local d = model({ { lc({}, 40, { cargo.FISH }) } }, 10)
	local tv, r = both("british_columbia", d)
	T.eq(cost.shownCapacity(tv), r.capacity, "a fish-typed config takes the capacity")
end)

T.test("stats then cargo: the general ships' loadSpeed written, their cargo kept", function()
	-- sydfart: LIQUID+FLATBED+GOODS and BULK, both stay (liquid and fish too)
	local d = model({ { lc({ "LIQUID", "FLATBED", "GOODS" }, 80), lc({ "BULK" }, 80) } })
	local tv = both("sydfart", d)
	T.eq(tv.loadSpeed, 12)
	T.eq(#tv.compartments[1].loadConfigs, 2)
	T.eq(classesOf(tv.compartments[1].loadConfigs[1]), "LIQUID+FLATBED+GOODS")
	T.eq(classesOf(tv.compartments[1].loadConfigs[2]), "BULK")
	-- wopper: the same shape
	d = model({ { lc({ "LIQUID", "FLATBED", "GOODS" }, 160), lc({ "BULK" }, 160) } }, 25)
	tv = both("wopper", d)
	T.eq(tv.loadSpeed, 15)
	T.eq(#tv.compartments[1].loadConfigs, 2)
end)

------------------------------------------------------------------------
-- price and running costs through apply.loadModel (base's formula faked
-- as in ship_rework_pipeline_test: mc = topSpeed x 0.65 x .mdl capacity / 4
-- x c; price = mc x 6, runningCosts = mc x runningCostScale). Unlike the
-- pipeline's copy it leaves out the rounding and priceScale, so the ratios
-- below can be compared exactly; a change to base's formula goes in both
------------------------------------------------------------------------

local function fakeBase()
	local c = 3.7 * 365 * 4 / 2 * 0.5 / 2
	return { addCostMetadata = function(_fileName, data)
		local md = data.metadata
		local cap = 0
		for _, comp in ipairs(md.transportVehicle.compartments) do
			local best = 0
			for _, l in ipairs(comp.loadConfigs) do
				local s = l.cargoEntry.cargoTypeSet
				if #s.cargoClassesIncluded > 0 or #s.cargoTypesIncluded > 0 then best = math.max(best, l.cargoEntry.capacity) end
			end
			cap = cap + best
		end
		local mc = md.waterVehicle.topSpeed * 0.65 * cap / 4 * c
		if md.cost.price < 0 then md.cost.price = mc * 6 end
		if md.maintenance.runningCosts < 0 then md.maintenance.runningCosts = mc * (md.maintenance.runningCostScale or 1) end
		return data
	end }
end

-- price and running costs of one ship after the modifier, with the row's
-- field set to value for the run (nil: that field left vanilla's)
local function priced(id, make, field, value)
	local BASE = apply.BASE_MODULES[1]
	local r = row(id)
	local oldBase, oldValue = package.loaded[BASE], r[field]
	package.loaded[BASE] = fakeBase()
	apply.resetBase()
	r[field] = value
	local out
	local ok, err = pcall(function()
		local d = make()
		apply.loadModel(file(r.file or r.id), d, { log = { info = function() end, warn = function() end } })
		out = { price = d.metadata.cost.price, runningCosts = d.metadata.maintenance.runningCosts,
			scale = d.metadata.maintenance.runningCostScale, kmh = d.metadata.waterVehicle.topSpeed * 3.6 }
	end)
	r[field] = oldValue
	package.loaded[BASE] = oldBase
	apply.resetBase()
	if not ok then error(err, 0) end
	return out
end

T.test("sydfart: 22 km/h, its price and running costs down with the speed (about 0.73)", function()
	local r = row("sydfart")
	T.eq(r.topSpeed, 22); T.eq(r.was.topSpeed, 30)
	local function make()
		local d = model({ { lc({ "LIQUID", "FLATBED", "GOODS" }, 80), lc({ "BULK" }, 80) } })
		d.metadata.waterVehicle.topSpeed = 30 / 3.6
		return d
	end
	local now, before = priced("sydfart", make, "topSpeed", 22), priced("sydfart", make, "topSpeed", nil)
	T.near(now.kmh, 22, 1e-9); T.near(before.kmh, 30, 1e-9)
	-- the speed factor is 1 at both (max(1, v / 30)): the formula is not changed
	T.near(now.scale, before.scale, 1e-12)
	T.near(now.price / before.price, 22 / 30, 1e-9)
	T.near(now.runningCosts / before.runningCosts, 22 / 30, 1e-9)
	T.truthy(now.price < before.price and now.runningCosts < before.runningCosts)
end)

T.test("fishing boats: four times the capacity, four times the price and running costs", function()
	for _, id in ipairs(FISHING) do
		local now, before = priced(id, REAL[id], "capacity", row(id).capacity), priced(id, REAL[id], "capacity", nil)
		T.near(now.scale, before.scale, 1e-12, id .. ": size factor 1 at both")
		T.near(now.price / before.price, 4, 1e-9, id .. " price")
		T.near(now.runningCosts / before.runningCosts, 4, 1e-9, id .. " running costs")
	end
end)
