-- cleaning_plant_off: the cleaning plant's .con loses its menu entry,
-- everything a built plant runs on stays (decision D-20261119-02)
local T = ...

local f = T.feature("cleaning_plant_off")
local plant = require "hummer_age_of_mobility::/features/cleaning_plant_off/plant.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

local CLEANUP = "::/game_mechanics/emission/pollution_cleanup_facility.con.lua"

-- the cleaning plant's construction as base defines it (the parts that matter)
local function cleanupCon()
	return {
		description = { name = "Cleaning Plant" },
		availability = {},
		order = 1300,
		menuCategory = { categories = { { category = "perks_mechanics", order = 5000 } } },
		metadata = { company = { perkCategory = "MECHANICS", rankAndPermits = { { 10, 15 } } } },
		updateScript = { fileName = "pollution_cleanup_facility.script@updateFn", params = { emissionConfig = { main = {
			{ pollution = -50.0, pollutionRadius = 700 },
			{ pollution = -10000.0, pollutionRadius = 700 },
			{ pollution = -20000.0, pollutionRadius = 700 },
			{ pollution = -40000.0, pollutionRadius = 700 },
		} }, stockListConfig = { rules = { { input = { { 8 } } } } } } },
		entityWindowScript = { fileName = "::pollution_cleanup_facility_hud.script@entityWindowFn" },
	}
end

local function apply(raw, fileName, data, features)
	local w = T.mock.world()
	local fs = features or { f }
	T.dispatch.installModifiers(fs, T.options(fs, raw or {}), addModifier)
	return w.applyModifiers("loadConstruction", fileName, data), w
end

T.test("options: on by default, no settings besides the switch", function()
	T.eq(T.options({ f }, {}).cleaning_plant_off.enabled, true)
	T.eq(f.params, nil)
end)

T.test("file match: the base .con under its path only", function()
	T.truthy(plant.isCleanupCon(CLEANUP))
	T.truthy(plant.isCleanupCon("::/game_mechanics/emission/pollution_cleanup_facility.con"))
	T.truthy(plant.isCleanupCon("game_mechanics/emission/pollution_cleanup_facility.con.lua"))
	for _, p in ipairs({
		"::/game_mechanics/emission/pollution_cleanup_facility.script.lua",
		"::/game_mechanics/emission/pollution_cleanup_facility_v2.con.lua",
		"::/game_mechanics/emission/pollution_cleanup_facility.con.lua.bak",
		"::/industries/oil_refinery.con.lua",
		"",
	}) do T.eq(plant.isCleanupCon(p), false, p) end
	T.eq(plant.isCleanupCon(nil), false)
end)

T.test("on: no menu entry, so neither the build menu nor the rank rewards list it", function()
	local d, w = apply({}, CLEANUP, cleanupCon())
	T.eq(d.menuCategory, nil)
	T.eq(w.logsWith("cleaning plant taken out of the build menu"), 1)
end)

-- a plant in a save is a construction of this file: it must still load and run
T.test("on: what a built plant runs on is kept (effect, machines, limit, window)", function()
	local d = apply({}, CLEANUP, cleanupCon())
	local main = d.updateScript.params.emissionConfig.main
	T.eq(main[1].pollution, -50.0); T.eq(main[2].pollution, -10000.0)
	T.eq(main[3].pollution, -20000.0); T.eq(main[4].pollution, -40000.0)
	T.eq(d.updateScript.fileName, "pollution_cleanup_facility.script@updateFn")
	T.eq(d.updateScript.params.stockListConfig.rules[1].input[1][1], 8, "machines input")
	T.eq(d.metadata.company.rankAndPermits[1][1], 10)
	T.eq(d.metadata.company.rankAndPermits[1][2], 15, "vanilla's limit, no longer lifted")
	T.eq(d.metadata.company.perkCategory, "MECHANICS")
	T.eq(d.entityWindowScript.fileName, "::pollution_cleanup_facility_hud.script@entityWindowFn")
	T.eq(d.description.name, "Cleaning Plant")
end)

T.test("off: the plant is vanilla's (menu, rank 10, 15)", function()
	local d, w = apply({ cleaning_plant_off = 1 }, CLEANUP, cleanupCon())
	T.eq(d.menuCategory.categories[1].category, "perks_mechanics")
	T.eq(d.metadata.company.rankAndPermits[1][2], 15)
	T.eq(w.logsWith("cleaning plant"), 0)
end)

T.test("other constructions and odd data are left alone", function()
	local other = cleanupCon()
	local d = apply({}, "::/industries/oil_refinery.con.lua", other)
	T.eq(d.menuCategory.categories[1].category, "perks_mechanics")
	T.eq(apply({}, CLEANUP, nil), nil, "nil data")
	local _, w = apply({}, CLEANUP, { description = {} })
	T.eq(w.logsWith("has no menu entry, left as it is"), 1, "already hidden: warned")
	T.eq(plant.hide("x"), nil)
	T.eq(plant.hide({ menuCategory = { categories = {} } }), false)
end)

-- no feature of the index puts the menu back (the garbage feature used to
-- change this file too)
T.test("all features of the index: the plant stays out of the menu", function()
	local all = T.registry.loadIndex().list
	local d = apply({}, CLEANUP, cleanupCon(), all)
	T.eq(d.menuCategory, nil)
	T.eq(d.metadata.company.rankAndPermits[1][2], 15)
end)

T.test("AoM window: listed in the pollution tab", function()
	local found
	for _, t in ipairs(tabs.TABS) do
		for _, x in ipairs(t.features or {}) do
			if x.id == "cleaning_plant_off" then found = t.key end
		end
	end
	T.eq(found, "pollution")
end)
