local T = ...

local f = T.feature("clean_maintenance")
local logic = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

-- the wrapper script read the way the game reads it: in the shared globals
-- (its data() global and the vanilla script's are one variable, which the
-- loader saves and restores), then data() taken out of _G again
local script
do
	local chunk = assert(loadfile(T.root .. "/content/features/clean_maintenance/maint.script.lua", "t", _G))
	chunk()
	script = rawget(_G, "data")()
	rawset(_G, "data", nil)
end
local updateFn, lib = script.updateFn, script.lib

-- the resource names as the game hands them to loadConstruction
-- (depots/<kind>.zip holds <kind>/<kind>_maint_station.con.lua)
local CON = {
	road = "::/depots/road/road_maint_station.con.lua",
	rail = "::/depots/rail/rail_maint_station.con.lua",
	water = "::/depots/water/water_maint_station.con.lua",
}
local SCRIPT = {
	road = "::/depots/road/road_maint_station.script",
	rail = "::/depots/rail/rail_maint_station.script",
	water = "::/depots/water/water_maint_station.script",
}

-- vanilla numbers (base build 40444, <kind>_maint_station.script.lua updateFn)
local VANILLA = {
	road = { idle = { 20, 40 }, full = { 40, 80 }, cost = 60000, upkeep = 10000, radius = 600, pool = 16 },
	rail = { idle = { 20, 50 }, full = { 40, 100 }, cost = 240000, upkeep = 40000, radius = 800, pool = 12 },
	water = { idle = { 20, 50 }, full = { 40, 100 }, cost = 240000, upkeep = 40000, radius = 1400, pool = 12 },
}

local ERAS = { { 1900, 1940, 1 }, { 1940, 1980, 3 }, { 1980, 0, 9 } }
local MENU = { road = { "road_buildings", 8000 }, rail = { "rail_buildings", 6000 }, water = { "water_buildings", 20000 } }

-- the parts of the vanilla .con this feature reads or must keep: three
-- templates, one per era (base build 40444)
local function con(kind, extra)
	local v = VANILLA[kind]
	local templates = {}
	for i, era in ipairs(ERAS) do
		templates[i] = {
			type = "DYNAMIC",
			availability = { yearFrom = era[1], yearTo = era[2] },
			description = {
				name = kind .. " maintenance", description = kind .. " maintenance text",
				icon = kind .. "_maint_station.tga", previewIcon = kind .. "_maint_station_preview.tga",
				attributes = {
					noise = { v.idle[1], -1 }, pollution = { v.idle[2], -1 },
					maintenanceCost = { v.upkeep * era[3], -1 }, cost = { v.cost * era[3], -1 },
				},
			},
			data = { params = {} },
			menuCategory = { categories = { { category = MENU[kind][1], order = MENU[kind][2] } } },
		}
	end
	local d = {
		description = { name = kind .. " maintenance", attributes = {
			noise = { v.idle[1], -1 }, pollution = { v.idle[2], -1 },
			maintenanceCost = { v.upkeep * 2, -1 }, cost = { v.cost * 2, -1 },
		} },
		availability = {},
		updateScript = { fileName = kind .. "_maint_station.script@updateFn", params = {} },
		createTemplateScript = { fileName = kind .. "_maint_station.script@createTemplateFn", params = {} },
		constructionTemplates = templates,
	}
	for k, x in pairs(extra or {}) do d[k] = x end
	return d
end

-- a vanilla-like updateFn: what the engine gets from the real one, reduced
-- to the fields that matter here (road reads captureParams.radius)
local calls = {}
local function vanillaUpdate(kind)
	return function(captureParams, params)
		calls[#calls + 1] = { kind = kind, captureParams = captureParams, params = params }
		local v = VANILLA[kind]
		local depot = {
			depot = { catchmentArea = { radius = kind == "road" and (captureParams.radius or v.radius) or v.radius }, maintenancePool = v.pool },
			metadata = { emissions = {
				{ noise = v.idle[1], pollution = v.idle[2] },
				{ noise = v.full[1], pollution = v.full[2] },
			} },
			emissionEmitter = {},
		}
		return { subconstructions = { depot }, cost = v.cost, maintenanceCost = v.upkeep, snapPoint = { kind = kind } }
	end
end

-- the vanilla scripts as files that define the global data(), the way the
-- game's .script.lua files do
local function installVanillaScripts()
	calls = {}
	lib.reset()
	for kind, path in pairs(SCRIPT) do
		package.loaded[path .. ".lua"] = nil
		package.preload[path .. ".lua"] = function()
			rawset(_G, "data", function()
				return { updateFn = vanillaUpdate(kind), createTemplateFn = function() return {} end }
			end)
		end
	end
end

local function cleanup()
	for _, path in pairs(SCRIPT) do
		package.preload[path .. ".lua"] = nil
		package.loaded[path .. ".lua"] = nil
	end
	rawset(_G, "data", nil)
	lib.reset()
end

-- climate: the config dict's (a temperate map's when not given; false: none)
local function apply(raw, fileName, data, climate)
	local w = T.mock.world()
	if climate == nil then climate = "::/climates/temperate/temperate.clima" end
	T.dispatch.installModifiers({ f }, T.options({ f }, raw), addModifier, { configDict = { climate = climate or nil } })
	return w.applyModifiers("loadConstruction", fileName, data), w
end

local function ourParam(template)
	local found
	for _, p in ipairs(template.data and template.data.params or {}) do
		if type(p) == "table" and p.key == logic.PARAM_KEY then
			T.eq(found, nil, "one clean param only")
			found = p
		end
	end
	return found
end

-- what the build menu hands the builder for a template
-- (construction_react_util.tl: desc.params, then the template's
-- data.params), each param at its default; values 1-based
local function builderParams(d, index)
	local params = {}
	local function add(list)
		for _, p in ipairs(type(list) == "table" and list or {}) do
			if type(p) == "table" and p.key then params[p.key] = p.defaultIndex or 1 end
		end
	end
	add(d.params)
	local t = d.constructionTemplates[index]
	if t.data and t.data.params then add(t.data.params) end
	params.templateIndex = index - 1
	return params
end

-- the build menu's own test of a template's year (construction.tl:
-- yearFrom <= year < yearTo, 0 = no bound), with the .con's availability
-- as the fallback field by field (construction_react_util.tl)
local function inMenu(d, template, year)
	local av, con = template.availability or {}, d.availability or {}
	local from = av.yearFrom or con.yearFrom or 0
	local to = av.yearTo or con.yearTo or 0
	return (from == 0 or from <= year) and (to == 0 or to > year)
end

-- the clean templates the build menu lists in a year
local function cleanInMenu(d, year)
	local out = {}
	for _, t in ipairs(d.constructionTemplates) do
		if ourParam(t) and inMenu(d, t, year) then out[#out + 1] = t end
	end
	return out
end

local function deepEq(a, b, path)
	path = path or "result"
	if type(a) ~= "table" or type(b) ~= "table" then
		T.eq(a, b, path)
		return
	end
	for k, v in pairs(a) do deepEq(v, b[k], path .. "." .. tostring(k)) end
	for k in pairs(b) do T.truthy(a[k] ~= nil, path .. "." .. tostring(k) .. " missing") end
end


T.test("options: on by default, the woodland type = pollution / noise x0.2, upkeep x2", function()
	local o = T.options({ f }, {})
	T.eq(o.clean_maintenance.enabled, true)
	T.eq(o.clean_maintenance.emissions, 0.2)
	T.eq(o.clean_maintenance.maintenance, 2)
	-- the ship's, and those of the clean road / rail buildings of 0.11 and before
	T.eq(logic.CLEAN_FACTORS.emissions, 0.3); T.eq(logic.CLEAN_FACTORS.maintenance, 3)
	T.eq(T.options({ f }, { clean_maintenance__emissions = 4 }).clean_maintenance.emissions, 0.1)
	T.eq(T.options({ f }, { clean_maintenance__maintenance = 3 }).clean_maintenance.maintenance, 5)
end)

T.test("the wrapper's constants are logic.lua's", function()
	T.eq(lib.PARAM_KEY, logic.PARAM_KEY)
	T.eq(lib.LEGACY_PARAM_KEY, logic.LEGACY_PARAM_KEY)
	T.eq(lib.LEGACY_CLEAN, logic.LEGACY_CLEAN)
	T.eq(lib.MARKER, logic.MARKER)
	-- the build option older versions saved with the buildings
	T.eq(logic.LEGACY_PARAM_KEY, "hummer_aom_maint_type"); T.eq(logic.LEGACY_CLEAN, 2)
	T.truthy(logic.PARAM_KEY ~= logic.MARKER and logic.PARAM_KEY ~= logic.LEGACY_PARAM_KEY, "own names")
	T.eq(logic.WRAPPER, "hummer_age_of_mobility::/features/clean_maintenance/maint.script@updateFn")
	T.truthy(io.open(T.root .. "/content/features/clean_maintenance/maint.script.lua"), "the file WRAPPER names")
end)

T.test("the wrapper requires none of this mod's modules (it runs where that is untried)", function()
	local src = io.open(T.root .. "/content/features/clean_maintenance/maint.script.lua"):read("*a")
	T.eq(src:find("require%s*%(?%s*[\"']hummer_age_of_mobility"), nil)
end)

T.test("kindOf: the three vanilla maintenance buildings only", function()
	for kind, file in pairs(CON) do
		T.eq(logic.kindOf(file), kind)
		T.eq(logic.kindOf(file:gsub("%.lua$", "")), kind, "without .lua")
	end
	T.eq(logic.kindOf("road/road_maint_station.con"), "road")
	T.eq(logic.kindOf("::/depots/road/road_depot.con.lua"), nil)
	T.eq(logic.kindOf("::/depots/road/road_maint_station_v2.con.lua"), nil)
	T.eq(logic.kindOf("::/depots/road/road_maint_station.con.lua.bak"), nil)
	T.eq(logic.kindOf("::/depots/air/air_maint_station.con.lua"), nil)
	T.eq(logic.kindOf("::/x/myroad_maint_station.con.lua"), nil)
	T.eq(logic.kindOf("::/x/my_road_maint_station.con.lua"), nil)
	T.eq(logic.kindOf(nil), nil)
	T.eq(logic.kindOf(5), nil)
end)

T.test("resolveScript: relative, mod-absolute and full references", function()
	T.eq(logic.resolveScript(CON.road, "road_maint_station.script@updateFn"), "::/depots/road/road_maint_station.script@updateFn")
	T.eq(logic.resolveScript("other_mod::/depots/road/road_maint_station.con", "/s/x.script@updateFn"), "other_mod::/s/x.script@updateFn")
	T.eq(logic.resolveScript(CON.road, "/s/x.script@updateFn"), "::/s/x.script@updateFn")
	T.eq(logic.resolveScript(CON.road, "m::/s/x.script@updateFn"), "m::/s/x.script@updateFn")
	T.eq(logic.resolveScript(CON.road, nil), nil)
end)

T.test("build menu: every kind gets one clean item per era, after the standard ones", function()
	for kind, file in pairs(CON) do
		local v = VANILLA[kind]
		local original = con(kind)
		local d = apply({}, file, con(kind))
		T.eq(#d.constructionTemplates, 6, kind)
		T.eq(d.params, nil, "no build option on the .con any more")
		for i = 1, 3 do
			local std, clean = d.constructionTemplates[i], d.constructionTemplates[i + 3]
			deepEq(std, original.constructionTemplates[i], kind .. " standard " .. i)
			T.eq(ourParam(std), nil, kind .. " standard has no clean param")
			T.eq(clean.description.icon, logic.icon(kind))
			T.eq(clean.description.previewIcon, kind .. "_maint_station_preview.tga", "the same model, the same picture")
			T.truthy(clean.description.name:find(kind .. " maintenance", 1, true) and clean.description.name ~= std.description.name, clean.description.name)
			T.truthy(clean.description.description:find(kind .. " maintenance text", 1, true), "vanilla text kept")
			T.truthy(clean.description.description:find("0.3", 1, true) and not clean.description.description:find("{", 1, true), clean.description.description)
			T.eq(clean.menuCategory.categories[1].category, MENU[kind][1])
			T.eq(clean.menuCategory.categories[1].order, MENU[kind][2] + 1, "right after the standard one")
			T.eq(std.menuCategory.categories[1].order, MENU[kind][2])
			local a = clean.description.attributes
			T.near(a.noise[1], v.idle[1] * 0.3, 1e-9, kind); T.near(a.pollution[1], v.idle[2] * 0.3, 1e-9, kind)
			T.eq(a.noise[2], -1)
			T.eq(a.maintenanceCost[1], v.upkeep * ERAS[i][3] * 3, kind)
			T.eq(a.cost[1], v.cost * ERAS[i][3], kind .. " build cost")
			local p = ourParam(clean)
			T.truthy(p, kind .. " clean param")
			T.eq(#p.values, 1)
			T.eq(p.defaultIndex, 1)
			T.eq(p.postConstructionModifiable, false, "fixed once built")
			T.truthy(p.values[1] == "Clean (higher upkeep)" or p.values[1] == "低公害（維持費が高い）", p.values[1])
			T.truthy(p.name == "Type" or p.name == "型", p.name)
			T.truthy(p.tooltip:find("0.3", 1, true) and not p.tooltip:find("{", 1, true), p.tooltip)
			T.truthy(clean.description ~= std.description and clean.menuCategory ~= std.menuCategory and clean.data ~= std.data)
		end
		T.eq(d.updateScript.fileName, logic.WRAPPER, kind)
		local cfg = d.updateScript.params[logic.MARKER]
		T.eq(cfg.original, SCRIPT[kind] .. "@updateFn", kind)
		T.eq(cfg.emissions, 0.3); T.eq(cfg.maintenance, 3)
		-- the factors in the player's language; the script's stay numbers
		T.inLanguage("de", function()
			local de = apply({}, file, con(kind))
			local t = de.constructionTemplates[4]
			for _, x in ipairs({ t.description.description, ourParam(t).tooltip }) do
				T.truthy(x:find("0,3", 1, true) and not x:find("0.3", 1, true), x)
			end
			T.eq(de.updateScript.params[logic.MARKER].emissions, 0.3)
		end)
		T.eq(d.createTemplateScript.fileName, kind .. "_maint_station.script@createTemplateFn")
		deepEq(d.description, original.description, kind .. " description")
	end
end)

T.test("year: the ship's clean item from 1970 (1970-1979 the 1940s model, 1980 on the 1980 one), never one of road or rail", function()
	T.eq(logic.YEAR_FROM, 1970)
	for kind, file in pairs(CON) do
		local d = apply({}, file, con(kind))
		for _, year in ipairs({ 1900, 1939, 1940, 1950, 1969 }) do
			T.eq(#cleanInMenu(d, year), 0, kind .. " " .. year)
		end
		for _, year in ipairs({ 1970, 1975, 1979, 1980, 2050 }) do
			local list = cleanInMenu(d, year)
			T.eq(#list, kind == "water" and 1 or 0, kind .. " " .. year)
			T.eq(list[1], kind == "water" and d.constructionTemplates[year < 1980 and 5 or 6] or nil, kind .. " " .. year)
		end
		-- the standard items are vanilla's, every year
		for _, year in ipairs({ 1900, 1969, 1970, 1980 }) do
			local n = 0
			for i = 1, 3 do if inMenu(d, d.constructionTemplates[i], year) then n = n + 1 end end
			T.eq(n, 1, kind .. " standard " .. year)
		end
		-- the 1900-1940 copy stays in the list (the clean items keep their
		-- places), its window empty
		local first = d.constructionTemplates[4]
		T.eq(first.availability.yearFrom, 1970); T.eq(first.availability.yearTo, 1970)
	end
end)

T.test("availability: the .con's window as fallback, later starts and open ends kept", function()
	local av = logic.availability
	local function same(a, from, to) T.eq(a.yearFrom, from); T.eq(a.yearTo, to) end
	same(av({ yearFrom = 1900, yearTo = 1940 }), 1970, 1970)
	same(av({ yearFrom = 1940, yearTo = 1980 }), 1970, 1980)
	same(av({ yearFrom = 1980, yearTo = 0 }), 1980, 0)
	same(av({ yearFrom = 1900, yearTo = 1970 }), 1970, 1970)
	same(av({ yearFrom = 1990, yearTo = 2000 }), 1990, 2000)
	same(av(nil), 1970, 0)
	same(av({}), 1970, 0)
	same(av({ yearFrom = 0, yearTo = 0 }), 1970, 0)
	same(av(nil, { yearFrom = 1990 }), 1990, 0)
	same(av({ yearTo = 2000 }, { yearFrom = 1985, yearTo = 1995 }), 1985, 2000)
	same(av("x", "y"), 1970, 0)
end)

T.test("build menu: each item's builder params - standard without the mark, clean with it", function()
	installVanillaScripts()
	for kind, file in pairs(CON) do
		local v = VANILLA[kind]
		local d = apply({}, file, con(kind))
		for i = 1, 6 do
			local params = builderParams(d, i)
			local r = updateFn(d.updateScript.params, params)
			local e = r.subconstructions[1].metadata.emissions
			if i <= 3 then
				T.eq(params[logic.PARAM_KEY], nil, kind .. " " .. i)
				T.eq(e[1].pollution, v.idle[2], kind .. " standard " .. i)
				T.eq(r.maintenanceCost, v.upkeep)
			else
				T.truthy(params[logic.PARAM_KEY] ~= nil, kind .. " " .. i)
				T.near(e[1].pollution, v.idle[2] * 0.3, 1e-9, kind .. " clean " .. i)
				T.eq(r.maintenanceCost, v.upkeep * 3)
			end
		end
	end
	cleanup()
end)

T.test("icons: a badged 240x150 32-bit TGA per kind, stored as vanilla's are", function()
	for kind in pairs(CON) do
		T.eq(logic.icon(kind), "hummer_age_of_mobility::/features/clean_maintenance/" .. kind .. "_maint_station_clean.tga")
		local file = T.root .. "/content/features/clean_maintenance/" .. kind .. "_maint_station_clean@2x.tga"
		local h = io.open(file, "rb")
		T.truthy(h, file)
		local s = h:read("*a"); h:close()
		local b = { s:byte(1, 18) }
		T.eq(b[3], 2, kind .. " uncompressed true colour")
		T.eq(b[13] + b[14] * 256, 240, kind .. " width")
		T.eq(b[15] + b[16] * 256, 150, kind .. " height")
		T.eq(b[17], 32, kind .. " 32 bits")
		T.eq(b[18], 8, kind .. " 8 alpha bits, bottom-left origin (as vanilla)")
		T.truthy(#s >= 18 + 240 * 150 * 4, kind .. " size")
		local function px(x, yTop)
			local o = 18 + ((150 - 1 - yTop) * 240 + x) * 4
			local bl, g, r, a = s:byte(o + 1, o + 4)
			return r, g, bl, a
		end
		local r, g, bl, a = px(196, 112)
		T.truthy(g > r + 60 and g > bl + 60 and a == 255, kind .. " green leaf " .. r .. "," .. g .. "," .. bl .. "," .. a)
		local r2, g2, b2 = px(204, 136)
		T.truthy(r2 > 200 and g2 > 200 and b2 > 200, kind .. " light disc")
	end
end)

T.test("modifier: other params and the original updateScript params are kept", function()
	local radius = { key = "radius", values = { "a", "b" } }
	local d = apply({}, CON.road, con("road", {
		params = { radius },
		updateScript = { fileName = "road_maint_station.script@updateFn", params = { radius = 450, other = { 1 } } },
	}))
	T.eq(#d.params, 1)
	T.eq(d.params[1], radius, "the existing param, untouched")
	local cfg = d.updateScript.params[logic.MARKER]
	T.eq(cfg.originalParams.radius, 450)
	T.eq(cfg.originalParams.other[1], 1)
end)

T.test("modifier: a second pass (another mod, another load) adds no second set", function()
	local d = apply({}, CON.rail, con("rail"))
	d = apply({ clean_maintenance__maintenance = 3 }, CON.rail, d)
	T.eq(#d.constructionTemplates, 6)
	local cfg = d.updateScript.params[logic.MARKER]
	T.eq(cfg.original, SCRIPT.rail .. "@updateFn", "still the vanilla script, not the wrapper itself")
	T.eq(cfg.maintenance, 3, "the setting is the woodland type's")
	T.eq(d.constructionTemplates[6].description.attributes.maintenanceCost[1], VANILLA.rail.upkeep * 9 * 3, "rebuilt from the standard one")
	T.eq(d.constructionTemplates[4].availability.yearFrom, 1970)
end)

T.test("modifier: another updateScript (a mod's own) is the one wrapped", function()
	local d = apply({}, CON.water, con("water", { updateScript = { fileName = "other_mod::/x/water.script@updateFn" } }))
	T.eq(d.updateScript.params[logic.MARKER].original, "other_mod::/x/water.script@updateFn")
	T.eq(type(d.updateScript.params[logic.MARKER].originalParams), "table")
end)

T.test("modifier: other constructions, odd data and switched off are left alone", function()
	local depot = con("road")
	local before = depot.updateScript
	local d = apply({}, "::/depots/road/road_depot.con.lua", depot)
	T.eq(d.updateScript, before); T.eq(#d.constructionTemplates, 3)
	local off = apply({ clean_maintenance = 1 }, CON.road, con("road"))
	T.eq(#off.constructionTemplates, 3, "off: no clean item")
	T.eq(off.updateScript.fileName, "road_maint_station.script@updateFn", "off: vanilla updateScript")
	local noScript = apply({}, CON.road, { description = {}, constructionTemplates = con("road").constructionTemplates })
	T.eq(#noScript.constructionTemplates, 3, "no updateScript: nothing added")
	local w
	d, w = apply({}, CON.road, con("road", { constructionTemplates = {} }))
	T.eq(d.updateScript.fileName, "road_maint_station.script@updateFn", "no templates: nothing changed")
	T.truthy(w.logsWith("no construction templates") == 1, "said once")
	T.eq(apply({}, CON.road, nil), nil)
end)

-- runs the wrapper as the engine does: captureParams from the patched .con
local function run(kind, params, raw, conExtra)
	local d = apply(raw or {}, CON[kind], con(kind, conExtra))
	return updateFn(d.updateScript.params, params)
end

T.test("updateFn: standard = vanilla, for every kind, the old option at 0 / nil / 1 and a depot's mark", function()
	installVanillaScripts()
	for kind in pairs(CON) do
		local vanilla = vanillaUpdate(kind)({}, {})
		for _, params in ipairs({ { [logic.LEGACY_PARAM_KEY] = 1 }, { [logic.LEGACY_PARAM_KEY] = 0 }, {}, { year = 1950 },
			{ templateIndex = 2 }, { hummer_aom_clean_depot = 1 } }) do
			deepEq(run(kind, params), vanilla, kind)
		end
		deepEq(run(kind, nil), vanilla, kind .. " nil params")
	end
	cleanup()
end)

T.test("updateFn: clean type = pollution and noise x0.3 on both levels, upkeep x3, build cost vanilla", function()
	installVanillaScripts()
	for kind in pairs(CON) do
		local v = VANILLA[kind]
		-- the one value may arrive 1-based or 0-based
		for _, mark in ipairs({ 1, 0 }) do
		local r = run(kind, { [logic.PARAM_KEY] = mark })
		local e = r.subconstructions[1].metadata.emissions
		T.near(e[1].noise, v.idle[1] * 0.3, 1e-9, kind); T.near(e[1].pollution, v.idle[2] * 0.3, 1e-9, kind)
		T.near(e[2].noise, v.full[1] * 0.3, 1e-9, kind); T.near(e[2].pollution, v.full[2] * 0.3, 1e-9, kind)
		T.eq(r.maintenanceCost, v.upkeep * 3, kind)
		T.eq(r.cost, v.cost, kind .. " build cost")
		T.eq(r.subconstructions[1].depot.maintenancePool, v.pool, kind .. " pool")
		T.eq(r.snapPoint.kind, kind)
		end
	end
	cleanup()
end)

T.test("save: a building an older version built as the clean option stays clean, whatever the year", function()
	installVanillaScripts()
	for kind in pairs(CON) do
		local v = VANILLA[kind]
		-- built in 1930 with the option (no clean template then): the
		-- params the save keeps, standard template index and all
		for _, params in ipairs({ { [logic.LEGACY_PARAM_KEY] = 2 }, { [logic.LEGACY_PARAM_KEY] = 2, templateIndex = 0, year = 1930 },
			{ [logic.LEGACY_PARAM_KEY] = 2, year = 1965 } }) do
			local r = run(kind, params)
			T.near(r.subconstructions[1].metadata.emissions[1].pollution, v.idle[2] * 0.3, 1e-9, kind)
			T.near(r.subconstructions[1].metadata.emissions[2].noise, v.full[1] * 0.3, 1e-9, kind)
			T.eq(r.maintenanceCost, v.upkeep * 3, kind)
		end
	end
	cleanup()
end)

T.test("updateFn: the settings (x0.1, x5) change no clean building without a wood, the ship's included", function()
	installVanillaScripts()
	for kind, v in pairs(VANILLA) do
		local r = run(kind, { [logic.PARAM_KEY] = 1 }, { clean_maintenance__emissions = 4, clean_maintenance__maintenance = 3 })
		T.near(r.subconstructions[1].metadata.emissions[2].pollution, v.full[2] * 0.3, 1e-9, kind)
		T.eq(r.maintenanceCost, v.upkeep * 3, kind)
	end
	cleanup()
end)

T.test("updateFn: the original gets its own captureParams (road radius) and the construction params", function()
	installVanillaScripts()
	local params = { [logic.PARAM_KEY] = 1, year = 1930 }
	local r = run("road", params, {}, { updateScript = { fileName = "road_maint_station.script@updateFn", params = { radius = 450 } } })
	T.eq(r.subconstructions[1].depot.catchmentArea.radius, 450)
	local c = calls[#calls]
	T.eq(c.captureParams.radius, 450)
	T.eq(c.captureParams[logic.MARKER], nil, "the marker is not passed down")
	T.eq(c.params, params)
	cleanup()
end)

T.test("loadFunction: a script returning its table, one required before, a missing one", function()
	lib.reset()
	local path = "::/t/returns.script"
	package.loaded[path .. ".lua"] = nil
	package.preload[path .. ".lua"] = function() return { updateFn = function() return "ok" end } end
	T.eq(lib.loadFunction(path .. "@updateFn")(), "ok")
	-- required earlier in this state (require hands back true, data() not run again)
	lib.reset()
	local again = "::/t/again.script"
	local runs = 0
	package.preload[again .. ".lua"] = function()
		runs = runs + 1
		rawset(_G, "data", function() return { updateFn = function() return "again" end } end)
	end
	package.loaded[again .. ".lua"] = true
	T.eq(lib.loadFunction(again .. "@updateFn")(), "again")
	T.eq(runs, 1)
	-- cached per Lua state: no second require
	T.eq(lib.loadFunction(again .. "@updateFn")(), "again")
	T.eq(runs, 1)
	T.truthy(T.raises(function() lib.loadFunction("::/t/none.script@updateFn") end):find("cannot load", 1, true))
	T.truthy(T.raises(function() lib.loadFunction(path .. "@nope") end):find("not found", 1, true))
	T.truthy(T.raises(function() lib.loadFunction("no_at_sign") end):find("not a script reference", 1, true))
	package.preload[path .. ".lua"] = nil; package.loaded[path .. ".lua"] = nil
	package.preload[again .. ".lua"] = nil; package.loaded[again .. ".lua"] = nil
	cleanup()
end)

T.test("loadFunction: a data() global the game predeclared is restored", function()
	installVanillaScripts()
	local mine = function() return "mine" end
	rawset(_G, "data", mine)
	T.eq(type(lib.loadFunction(SCRIPT.road .. "@updateFn")), "function")
	T.eq(rawget(_G, "data"), mine)
	cleanup()
end)

T.test("updateFn: params without the marker raise (not silently vanilla)", function()
	T.truthy(T.raises(function() updateFn({}, {}) end):find("clean_maintenance", 1, true))
	T.truthy(T.raises(function() updateFn(nil, {}) end))
end)

T.test("updateFn: an original that cannot be loaded says which and how to get out", function()
	lib.reset()
	local err = T.raises(function()
		updateFn({ [logic.MARKER] = { original = "::/t/missing.script@updateFn", originalParams = {} } }, {})
	end)
	T.truthy(err:find("::/t/missing.script@updateFn", 1, true) and err:find("switch clean_maintenance off", 1, true), err)
end)

T.test("modifier: our wrapper without its params (another mod replaced them) is left alone", function()
	local d = apply({}, CON.road, con("road", { updateScript = { fileName = logic.WRAPPER, params = { x = 1 } } }))
	T.eq(d.updateScript.params.x, 1)
	T.eq(d.updateScript.params[logic.MARKER], nil, "not pointed at itself")
	T.eq(#d.constructionTemplates, 3)
	local n = apply({}, CON.road, con("road", { updateScript = { fileName = logic.WRAPPER } }))
	T.eq(n.updateScript.params, nil)
end)

T.test("apply: odd results are passed on", function()
	local fac = { emissions = 0.3, maintenance = 3 }
	local clean = { [logic.PARAM_KEY] = 1 }
	T.eq(lib.apply(nil, clean, fac), nil)
	local r = { subconstructions = { {}, { metadata = {} }, { metadata = { emissions = { { noise = 10 }, "x" } } } } }
	lib.apply(r, clean, fac)
	T.near(r.subconstructions[3].metadata.emissions[1].noise, 3, 1e-9)
	T.eq(r.subconstructions[3].metadata.emissions[1].pollution, nil)
	T.eq(r.subconstructions[3].metadata.emissions[2], "x")
	T.eq(r.maintenanceCost, nil)
	local s = { maintenanceCost = 7 }
	T.eq(lib.apply(s, clean, nil).maintenanceCost, 7, "no factors: as it is")
	-- the original's metadata table is not changed in place (vanilla could
	-- share one between calls)
	local shared = { emissions = { { noise = 20, pollution = 40 } } }
	local r2 = { subconstructions = { { metadata = shared } } }
	lib.apply(r2, clean, fac)
	T.eq(shared.emissions[1].pollution, 40)
	T.near(r2.subconstructions[1].metadata.emissions[1].pollution, 12, 1e-9)
end)

T.test("AoM window: the road and rail row names the chosen factor, the ship's its fixed one, whatever is set", function()
	local line = tabs.rowsOf("clean_maintenance")
	T.truthy(line, "listed")
	T.eq(line.tab, "pollution"); T.eq(#line.rows, 2)
	local land, ship = line.rows[1], line.rows[2]
	T.eq(land.option[1], "clean_maintenance"); T.eq(land.option[2], "emissions"); T.eq(land.values, nil)
	T.eq(ship.option, nil, "no setting reaches the ship's")
	for _, r in ipairs(line.rows) do
		T.truthy(r.res.ja:find("{1}", 1, true) and r.res.en:find("{1}", 1, true))
		T.eq(r.res.ja:find("%d%.%d"), nil, "no factor written out")
	end
	T.eq(ship.values("ja")[1], "×0.3"); T.eq(ship.values("en")[1], "x0.3"); T.eq(ship.values("de")[1], "×0,3")
	T.eq(ship.values("ko")[1], "×0.3"); T.eq(ship.values("zh_TW")[1], "×0.3"); T.eq(ship.values(nil)[1], "x0.3")
	-- the constant, not a copy of it
	local saved = logic.CLEAN_FACTORS.emissions
	logic.CLEAN_FACTORS.emissions = 0.25
	local moved = ship.values("en")[1]
	logic.CLEAN_FACTORS.emissions = saved
	T.eq(moved, "x0.25")
	-- as the window shows them, for each value of the setting
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local tab
	for _, t in ipairs(tabs.TABS) do if t.key == "pollution" then tab = t end end
	for _, isOn in ipairs({ true, false }) do
		for _, v in ipairs(T.feature("clean_maintenance").params[1].values) do
			local rows = {}
			for _, b in ipairs(view.ruleTab({ lang = "ja", isOn = function() return isOn end, optionLabel = function() return v.ja end,
				tr = function(_, _, fb) return type(fb) == "table" and fb.ja or fb end }, function(k) return k end, tab, {}, "")) do
				if b.kind == "rule" and b.needs[1] == "clean_maintenance" then rows[#rows + 1] = b.res end
			end
			T.eq(#rows, 2)
			T.truthy(rows[1]:find("標準型の " .. v.ja .. " です", 1, true), rows[1])
			T.truthy(rows[2]:find("標準型の ×0.3 で", 1, true), rows[2])
		end
	end
end)

T.test("texts: 'clean type' is the only name; the tooltips say the ship's fixed factors", function()
	local F = T.feature("clean_maintenance")
	T.eq(F.strings.woodland_name, nil, "the ship's template_name serves all three")
	T.eq(F.params[1].name.ja, "低公害型の公害・騒音"); T.eq(F.params[1].name.en, "Clean type: pollution and noise")
	T.eq(F.params[2].name.ja, "低公害型の維持費"); T.eq(F.params[2].name.en, "Clean type: upkeep")
	T.truthy(F.params[1].tooltip.ja:find("×" .. logic.CLEAN_FACTORS.emissions .. "で変わらない", 1, true))
	T.truthy(F.params[1].tooltip.en:find("stays at x" .. logic.CLEAN_FACTORS.emissions .. ".", 1, true))
	T.truthy(F.params[2].tooltip.ja:find("×" .. logic.CLEAN_FACTORS.maintenance .. "で変わらない", 1, true))
	T.truthy(F.params[2].tooltip.en:find("stays at x" .. logic.CLEAN_FACTORS.maintenance .. ".", 1, true))
	-- what the player reads, in all 13 languages, and this version's changes
	local function clean(name, s)
		T.eq(s:lower():find("woodland", 1, true), nil, name); T.eq(s:find("緑地付き", 1, true), nil, name)
	end
	local function read(path)
		local f = assert(io.open(T.root .. "/" .. path, "rb"))
		local s = f:read("*a")
		f:close()
		return s
	end
	-- the texts, not their keys (woodland_description)
	local n = 0
	for key, s in read("strings.json"):gmatch('\n\t\t"([^"]+)": ("[^\n]*)') do n = n + 1; clean(key, s) end
	T.truthy(n > 13 * 1000, "every language read: " .. n)
	clean("CHANGELOG.md", (read("CHANGELOG.md"):match("\n## %[.-\n## %[")))
end)

------------------------------------------------------------------------
-- the woodland type (road, rail): constructions of its own
------------------------------------------------------------------------

local layout = require "hummer_age_of_mobility::/features/clean_maintenance/woodland_layout.lua"
local DIR = T.root .. "/content/features/clean_maintenance/"
local WOOD = {
	road = "hummer_age_of_mobility::/features/clean_maintenance/road_maint_woodland.con.lua",
	rail = "hummer_age_of_mobility::/features/clean_maintenance/rail_maint_woodland.con.lua",
}
local WOOD_KINDS = { "road", "rail" }

-- a content file's data(), read the way the game reads it. The con files
-- name base's texts by key: tr stands for the game's _ there
local function loadData(file, tr)
	local saved = rawget(_G, "_")
	rawset(_G, "_", tr or function(k) return k end)
	local ok, d = pcall(function()
		assert(loadfile(DIR .. file, "t", _G))()
		return rawget(_G, "data")()
	end)
	rawset(_G, "data", nil)
	rawset(_G, "_", saved)
	if not ok then error(d, 0) end
	return d
end

local wood = loadData("woodland.script.lua")

local function woodCon(kind) return loadData(kind .. "_maint_woodland.con.lua") end

-- the vanilla buildings as the woodland script reads them: a pad levelled
-- by an EQUAL with its two grades, a model and a ground face named
-- relative to the vanilla folder, the snapPoint of each
local PAD_FRONT = { road = -16, rail = -7 }
local function woodVanilla(kind)
	local base = vanillaUpdate(kind)
	return function(captureParams, params)
		local r = base(captureParams, params)
		local depot = r.subconstructions[1]
		depot.models = { { id = "a.mdl" }, { id = "/assets/b.mdl" }, { id = "::/assets/c.mdl" } }
		depot.groundFaces = { { face = {}, modes = { { type = "FILL", key = kind .. "_maint_station.gtex" } } } }
		depot.terrainAlignmentLists = {
			{ type = "EQUAL", triangles = { { { -12, -12, 0 }, { 12, -12, 0 }, { 12, 12, 0 } } }, optional = false },
			{ type = "GREATER", triangles = { { { 1, 1, 1 } } }, optional = true },
			{ type = "LESS", triangles = { { { 2, 2, 2 } } }, optional = true },
		}
		r.snapPoint = { transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, PAD_FRONT[kind], 0, 1 } }
		return r
	end
end

local function withWoodVanilla(fn)
	installVanillaScripts()
	wood.lib.reset()
	for kind, path in pairs(SCRIPT) do
		if WOOD[kind] then
			package.preload[path .. ".lua"] = function()
				rawset(_G, "data", function() return { updateFn = woodVanilla(kind) } end)
			end
		end
	end
	local ok, err = xpcall(fn, debug.traceback)
	wood.lib.reset()
	cleanup()
	if not ok then error(err, 0) end
end

local function buildWood(kind, raw, params, climate)
	local d, w = apply(raw or {}, WOOD[kind], woodCon(kind), climate)
	return wood.updateFn(d.updateScript.params, params or { year = 1970 }), d, w
end

T.test("woodland: the constants and files its script, .con files and logic.lua name", function()
	T.eq(wood.lib.MARKER, logic.MARKER)
	for _, kind in ipairs(WOOD_KINDS) do
		T.eq(logic.woodlandKindOf(WOOD[kind]), kind)
		T.eq(logic.woodlandKindOf((WOOD[kind]:gsub("%.lua$", ""))), kind, "without .lua")
		T.eq(logic.kindOf(WOOD[kind]), nil, "not a vanilla building")
		local d = woodCon(kind)
		T.eq(d.updateScript.fileName, "hummer_age_of_mobility::/features/clean_maintenance/woodland.script@updateFn")
		T.eq(d.updateScript.params.kind, kind)
		T.eq(d.createTemplateScript.fileName, "hummer_age_of_mobility::/features/clean_maintenance/woodland.script@createTemplateFn")
	end
	for _, x in ipairs({ CON.road, "::/x/road_maint_woodland.con", "hummer_age_of_mobility::/features/clean_maintenance/water_maint_woodland.con",
		"hummer_age_of_mobility::/features/clean_maintenance/road_maint_woodland.con.bak" }) do T.eq(logic.woodlandKindOf(x), nil, x) end
	T.eq(logic.woodlandKindOf(nil), nil); T.eq(logic.woodlandKindOf(5), nil)
	T.eq(type(wood.createTemplateFn()), "table")
end)

T.test("woodland, build menu: one item each next to the standard one from 1970, none before", function()
	for _, kind in ipairs(WOOD_KINDS) do
		local v = VANILLA[kind]
		local d, w = apply({}, WOOD[kind], woodCon(kind))
		T.eq(#d.constructionTemplates, 2, kind)
		for _, year in ipairs({ 1900, 1939, 1940, 1969 }) do T.eq(#cleanInMenu(d, year), 0, kind .. " " .. year) end
		for _, year in ipairs({ 1970, 1979, 1980, 2050 }) do
			local list = cleanInMenu(d, year)
			T.eq(#list, 1, kind .. " " .. year)
			local era = year < 1980 and 3 or 9
			local t = list[1]
			local a = t.description.attributes
			T.near(a.noise[1], v.idle[1] * 0.2, 1e-9); T.near(a.pollution[1], v.idle[2] * 0.2, 1e-9)
			T.eq(a.maintenanceCost[1], v.upkeep * era * 2); T.eq(a.cost[1], v.cost * era)
			T.eq(t.menuCategory.categories[1].category, MENU[kind][1])
			T.eq(t.menuCategory.categories[1].order, MENU[kind][2] + 1, "right after the standard one")
			T.eq(t.description.icon, logic.icon(kind), "the leaf badge")
			T.eq(t.type, "DYNAMIC")
			T.eq(t.configureHudIconsScript.params.depotType, kind == "road" and "ROAD" or "RAIL")
			T.eq(t.description.previewIcon, "::/depots/" .. kind .. "/" .. kind .. "_maint_station_preview.tga")
			local p = ourParam(t)
			T.truthy(p.tooltip:find("0.2", 1, true) and not p.tooltip:find("{", 1, true), p.tooltip)
		end
		T.eq(w.logsWith("woodland"), 1, "said once")
	end
end)

T.test("woodland, texts: named as the ship's clean type, the factors as set, not 'looks like the standard one'; English without a translation", function()
	local function first(lang, raw)
		local t
		T.inLanguage(lang, function() t = apply(raw or {}, WOOD.road, woodCon("road")).constructionTemplates[1] end)
		return t.description
	end
	local NAME, DESC = "DEPOTS_ROAD_MAINT_STATION_NAME", "DEPOTS_ROAD_MAINT_STATION_DESCRIPTION"
	local en = first("en")
	T.eq(en.name, NAME .. " (clean)")
	T.eq(en.description, DESC .. "\n\nClean type: 0.2 times the standard type's pollution and noise for 2 times its upkeep. The trees around it cut nearby pollution a little.")
	local ja = first("ja")
	T.eq(ja.name, NAME .. "（低公害型）")
	T.eq(ja.description, DESC .. "\n\n低公害型：公害と騒音が標準型の0.2倍、維持費が2倍。周りの森が、近くの公害も少し減らす。")
	T.truthy(first("en", { clean_maintenance__emissions = 4, clean_maintenance__maintenance = 3 }).description:find("0.1 times the standard type's pollution and noise for 5 times", 1, true))
	-- no translation yet: the English, or a translation once there is one
	for _, lang in ipairs(require("hummer_age_of_mobility::/core/l10n.lua").LANGS) do
		local d = first(lang)
		T.truthy(d.name:find(NAME, 1, true) and d.name ~= NAME, lang .. ": " .. d.name)
		T.truthy(d.description:find(DESC, 1, true) and not d.description:find("{", 1, true) and not d.description:find("hummer_", 1, true), lang .. ": " .. d.description)
	end
end)

T.test("woodland: the settings reach the menu and the building; the ship keeps x0.3 and x3 and its texts", function()
	local raw = { clean_maintenance__emissions = 1, clean_maintenance__maintenance = 3 }
	withWoodVanilla(function()
		for _, kind in ipairs(WOOD_KINDS) do
			local v = VANILLA[kind]
			local r, d = buildWood(kind, raw)
			T.near(r.subconstructions[1].metadata.emissions[1].pollution, v.idle[2] * 0.5, 1e-9)
			T.eq(r.maintenanceCost, v.upkeep * 5)
			T.near(d.constructionTemplates[1].description.attributes.noise[1], v.idle[1] * 0.5, 1e-9)
			-- another load with other settings: no second set, the new factors
			d = apply({}, WOOD[kind], d)
			T.eq(#d.constructionTemplates, 2)
			T.eq(d.updateScript.params[logic.MARKER].maintenance, 2)
			T.eq(d.constructionTemplates[1].menuCategory.categories[1].order, MENU[kind][2] + 1)
		end
	end)
	local ship = apply(raw, CON.water, con("water"))
	T.eq(ship.updateScript.params[logic.MARKER].emissions, 0.3)
	T.eq(ship.updateScript.params[logic.MARKER].maintenance, 3)
	local t = ship.constructionTemplates[5]
	T.eq(t.description.name, "water maintenance (clean)")
	T.eq(t.description.description, "water maintenance text\n\nClean type: 0.3 times the standard type's pollution and noise for 3 times its upkeep. It looks and works like the standard one.")
	T.truthy(ourParam(t).tooltip:find("0.3 times", 1, true) and ourParam(t).tooltip:find("3 times its upkeep", 1, true), ourParam(t).tooltip)
	T.near(t.description.attributes.maintenanceCost[1], VANILLA.water.upkeep * 3 * 3, 1e-9)
end)

T.test("woodland, updateFn: x0.2 and x2, the maintenance work vanilla's, the trees' own emission left to the engine", function()
	withWoodVanilla(function()
		for _, kind in ipairs(WOOD_KINDS) do
			local v = VANILLA[kind]
			local r = buildWood(kind)
			T.eq(#r.subconstructions, 2)
			local depot, green = r.subconstructions[1], r.subconstructions[2]
			local e = depot.metadata.emissions
			T.near(e[1].noise, v.idle[1] * 0.2, 1e-9); T.near(e[1].pollution, v.idle[2] * 0.2, 1e-9)
			T.near(e[2].noise, v.full[1] * 0.2, 1e-9); T.near(e[2].pollution, v.full[2] * 0.2, 1e-9)
			T.eq(r.maintenanceCost, v.upkeep * 2); T.eq(r.cost, v.cost)
			T.eq(depot.depot.maintenancePool, v.pool); T.eq(depot.depot.catchmentArea.radius, v.radius)
			-- vanilla's relative names, named in full from here
			T.eq(depot.models[1].id, "::/depots/" .. kind .. "/a.mdl")
			T.eq(depot.models[2].id, "::/assets/b.mdl"); T.eq(depot.models[3].id, "::/assets/c.mdl")
			T.eq(depot.groundFaces[1].modes[1].key, "::/depots/" .. kind .. "/" .. kind .. "_maint_station.gtex")
			-- the green: no word on emissions (a written 0 won over the trees'
			-- own -0.1 each, measured), an empty metadata for the build menu
			T.eq(green.depot, nil); T.eq(green.emissionEmitter, nil)
			T.eq(type(green.metadata), "table"); T.eq(next(green.metadata), nil)
			T.eq(#green.models, kind == "road" and 131 or 145, kind .. " trees and shrubs: -0.1 each")
			for _, m in ipairs(green.models) do T.truthy(m.id:find("^::/assets/vegetation/trees/([%w_]+)/%1%.mdl$"), m.id) end
			-- the ground: Follow. An empty EQUAL leaves the terrain alone
			T.eq(green.alignToTerrain, true); T.eq(green.laneLists, nil)
			T.eq(#green.terrainAlignmentLists, 1); T.eq(#green.terrainAlignmentLists[1].faces, 0)
			-- the pad: levelled by a GREATER and a LESS, one small EQUAL
			local by = {}
			for _, l in ipairs(depot.terrainAlignmentLists) do by[l.type] = (by[l.type] or 0) + 1 end
			T.eq(by.EQUAL, 1); T.eq(by.GREATER, 2); T.eq(by.LESS, 2)
			-- the snapPoint as far before the site's front as vanilla's was before the pad's
			local pad, s = layout.KINDS[kind].pad, layout.site(kind)
			T.near(s[2] - r.snapPoint.transf[14], pad[2] - PAD_FRONT[kind], 1e-9)
		end
	end)
end)

local TREES = dofile(T.root .. "/tests/features/vanilla_trees.lua")
local CLIMATES = { "temperate", "subarctic", "tropical", "dry" }
local function clima(name) return "::/climates/" .. name .. "/" .. name .. ".clima" end

T.test("woodland, layout: 75 m square, the building in its middle, everything off the building, the path and the road, in every climate", function()
	for _, kind in ipairs(WOOD_KINDS) do for _, climate in ipairs(CLIMATES) do
		local s, pad, path = layout.site(kind), layout.KINDS[kind].pad, layout.PATH
		T.near(s[3] - s[1], 75, 1e-9); T.near(s[4] - s[2], 75, 1e-9)
		T.near(s[1] + s[3], pad[1] + pad[3], 1e-9); T.near(s[2] + s[4], pad[2] + pad[4], 1e-9)
		local trees, shrubs = 0, 0
		for _, p in ipairs(layout.plants(kind, climate)) do
			if p.shrub then shrubs = shrubs + 1 else trees = trees + 1 end
			T.truthy(p.x - p.r >= s[1] and p.x + p.r <= s[3] and p.y + p.r <= s[4] and p.y - p.r >= s[2] + layout.FRONT_SETBACK, "inside the site")
			T.truthy(p.x + p.r <= pad[1] or p.x - p.r >= pad[3] or p.y - p.r >= pad[4] or p.y + p.r <= pad[2], "off the building")
			T.truthy(p.y - p.r >= pad[2] or p.x + p.r <= path[1] or p.x - p.r >= path[2], "off the path")
		end
		-- as approved (D-20261227-06, addition 1)
		T.eq(trees, kind == "road" and 93 or 102); T.eq(shrubs, kind == "road" and 38 or 43)
		local pads = layout.KINDS[kind].pad
		for _, b in ipairs(layout.blocks(kind)) do
			T.truthy(b[3] < pads[1] or b[1] > pads[3] or b[2] > pads[4] or b[4] < pads[2], "colliders apart")
		end
	end end
	T.truthy(layout.summary("road"):find("trees 93, shrubs 38", 1, true), layout.summary("road"))
end)

-- the temperate wood as it was before the other climates came: every id,
-- spot, size and turn, in one number
T.test("woodland, trees: the temperate wood is the approved one, tree by tree", function()
	local want = { road = 497241179, rail = 227643573 }
	for _, kind in ipairs(WOOD_KINDS) do
		for _, climate in ipairs({ "temperate", false, "mars" }) do
			local h = 0
			for _, p in ipairs(layout.plants(kind, climate or nil)) do
				local line = string.format("%s %.4f %.4f %.4f %.4f %.4f %s;", p.id, p.x, p.y, p.scale, p.turn, p.r, tostring(p.shrub))
				for i = 1, #line do h = (h * 31 + line:byte(i)) % 2147483647 end
			end
			T.eq(h, want[kind], kind .. " " .. tostring(climate))
		end
	end
end)

T.test("woodland, trees: another climate changes the kinds only, each with its climate's mark", function()
	for _, kind in ipairs(WOOD_KINDS) do
		local base = layout.plants(kind)
		for _, climate in ipairs(CLIMATES) do
			local plants, count, trees, cacti = layout.plants(kind, climate), {}, 0, 0
			T.eq(#plants, #base)
			for i, p in ipairs(plants) do
				local b, m = base[i], TREES[p.id]
				T.eq(p.x, b.x); T.eq(p.y, b.y); T.eq(p.scale, b.scale); T.eq(p.turn, b.turn); T.eq(p.shrub, b.shrub)
				T.truthy(m, p.id .. " is a vanilla tree")
				-- shgl_oak_01 is marked for no climate, yet drawn as a part of this
				-- building on a temperate map (seen in the game)
				if climate ~= "temperate" then T.truthy(m.climates[climate], p.id .. " in " .. climate)
				else T.truthy(m.climates.temperate or p.id == "shgl_oak_01", p.id) end
				T.truthy(p.r >= m.r * p.scale - 1e-9 and p.r < (m.r + 0.02) * p.scale, p.id .. " crown")
				if not p.shrub then trees = trees + 1; count[p.id] = (count[p.id] or 0) + 1 end
				if p.id:find("^cts_") then cacti = cacti + 1 end
			end
			local kinds = 0
			for id, n in pairs(count) do
				kinds = kinds + 1
				T.truthy(n <= trees * 0.5, climate .. ": mostly " .. id)
			end
			T.truthy(kinds >= 3, climate .. " " .. kinds)
			if climate == "dry" then T.truthy(cacti >= 1 and cacti <= 6, "a few cacti: " .. cacti) else T.eq(cacti, 0) end
			if climate == "tropical" then
				local palms = 0
				for id, n in pairs(count) do if id:find("plm") or id == "plmt_01" then palms = palms + n end end
				T.truthy(palms > trees * 0.1 and palms < trees * 0.5, "palms " .. palms)
			end
		end
	end
end)

T.test("woodland, trees: from any side the crowns leave no gap but the path, in every climate", function()
	for _, kind in ipairs(WOOD_KINDS) do for _, climate in ipairs(CLIMATES) do
		local s, pad, path = layout.site(kind), layout.KINDS[kind].pad, layout.PATH
		-- { along, across, from, to }: the strip between the edge and the building
		for name, side in pairs({ left = { "y", "x", s[1], pad[1] }, right = { "y", "x", pad[3], s[3] },
			back = { "x", "y", pad[4], s[4] }, front = { "x", "y", s[2], pad[2] } }) do
			local axis = side[1]
			local lo = axis == "x" and s[1] + 4 or s[2] + layout.FRONT_SETBACK + 4
			for at = lo, (axis == "x" and s[3] or s[4]) - 4, 0.25 do
				local n = 0
				for _, p in ipairs(layout.plants(kind, climate)) do
					-- a crown is narrower than its model's bounding circle
					if not p.shrub and p[side[2]] > side[3] and p[side[2]] < side[4] and math.abs(p[axis] - at) < p.r * 0.75 then n = n + 1 break end
				end
				T.truthy(n > 0 or (name == "front" and at > path[1] - 2.5 and at < path[2] + 2.5), string.format("%s %s %s: open at %.2f", kind, climate, name, at))
			end
		end
	end end
end)

T.test("woodland, climate: the config dict's reaches the building, an unknown or missing one is temperate and said once", function()
	T.eq(layout.climateOf(clima("dry")), "dry"); T.eq(layout.climateOf("m::/x/Tropical.clima.lua"), "tropical")
	for _, x in ipairs({ "", "::/x/mars.clima", "dry_old", 5, {} }) do
		local name, known = layout.climateOf(x)
		T.eq(name, "temperate"); T.eq(known, false)
	end
	T.eq(select(2, layout.climateOf(nil)), false); T.eq(select(2, layout.climateOf(clima("temperate"))), true)
	withWoodVanilla(function()
		for _, kind in ipairs(WOOD_KINDS) do
			for _, climate in ipairs(CLIMATES) do
				local r, d, w = buildWood(kind, {}, nil, clima(climate))
				T.eq(d.updateScript.params[logic.MARKER].climate, climate)
				local green = r.subconstructions[2]
				for i, p in ipairs(layout.plants(kind, climate)) do T.eq(green.models[i].id, layout.modelRef(p.id)) end
				T.eq(#green.models, kind == "road" and 131 or 145, "-0.1 each")
				T.eq(w.logsWith(climate .. " trees (config dict: " .. clima(climate) .. ")"), 1)
				T.eq(w.logsWith("no trees for the climate"), 0)
				T.eq(d.params, nil, "nothing to choose")
			end
			for _, climate in ipairs({ false, "my_mod::/climates/mars.clima" }) do
				local _, d, w = buildWood(kind, {}, nil, climate)
				T.eq(d.updateScript.params[logic.MARKER].climate, "temperate")
				T.eq(w.logsWith("no trees for the climate " .. tostring(climate or nil)), 1)
			end
		end
	end)
end)

T.test("woodland, climate: with the feature off the building asks the game, and is temperate without an answer", function()
	withWoodVanilla(function()
		local d = woodCon("road")
		local function firstOf(climate) return layout.modelRef(layout.plants("road", climate)[1].id), layout.modelRef(layout.plants("road", climate)[2].id) end
		local function built() local m = wood.updateFn(d.updateScript.params, {}).subconstructions[2].models return m[1].id, m[2].id end
		local saved = rawget(_G, "api")
		local ok, err = pcall(function()
			rawset(_G, "api", { res = { getBaseConfig = function() return { climate = clima("dry") } end } })
			local a, b = built(); local x, y = firstOf("dry")
			T.eq(a, x); T.eq(b, y)
			rawset(_G, "api", nil)
			a, b = built(); x, y = firstOf("temperate")
			T.eq(a, x); T.eq(b, y)
		end)
		rawset(_G, "api", saved)
		if not ok then error(err, 0) end
	end)
end)

T.test("woodland: what the .con files and the wood name of base's: texts, sounds, ground", function()
	for kind, want in pairs({
		road = { "DEPOTS_ROAD_MAINT_STATION", "sound/truckdepot.snd", "sound/selected_road_maint_station.wav" },
		rail = { "DEPOTS_RAIL_MAINT_STATION", "sound/raildepot.snd", "sound/selected_traindepot3.wav" },
	}) do
		local d = woodCon(kind)
		T.eq(d.description.name, want[1] .. "_NAME"); T.eq(d.description.description, want[1] .. "_DESCRIPTION")
		T.eq(d.namePrefix, "{townName} Maintenance Building")
		T.eq(d.soundConfig.soundSet.name, "::/depots/" .. kind .. "/" .. want[2])
		T.eq(#d.soundConfig.effects.select, 1); T.eq(d.soundConfig.effects.select[1], "::/depots/" .. kind .. "/" .. want[3])
		T.eq(d.soundConfig.builderAudioRes, "::/gui/construction/sound/buildoze_construction_small.builder_audio")
	end
	withWoodVanilla(function()
		for _, kind in ipairs(WOOD_KINDS) do
			local ground = {}
			for i, g in ipairs(buildWood(kind).subconstructions[2].groundFaces) do ground[i] = g.modes[1].key end
			T.eq(#ground, 6)
			for i = 1, 5 do T.eq(ground[i], "::/industries/shared/gtex/forest_ground.gtex") end
			T.eq(ground[6], "::/terrain/materials/gravel_03/gravel_03.gtex")
		end
	end)
end)

T.test("woodland, updateFn: the same building every time, whatever math.random did", function()
	withWoodVanilla(function()
		local a = buildWood("rail")
		math.random()
		deepEq(buildWood("rail"), a)
	end)
end)

T.test("woodland, feature off: no menu item, a built one still builds, at the standard values", function()
	withWoodVanilla(function()
		for _, kind in ipairs(WOOD_KINDS) do
			local v = VANILLA[kind]
			local r, d = buildWood(kind, { clean_maintenance = 1 }, { year = 1975, [logic.PARAM_KEY] = 1, templateIndex = 1 })
			T.eq(d.constructionTemplates, nil); T.eq(d.menuCategory, nil)
			T.eq(d.updateScript.params[logic.MARKER], nil)
			T.eq(#r.subconstructions, 2)
			T.eq(r.subconstructions[1].metadata.emissions[1].pollution, v.idle[2])
			T.eq(r.maintenanceCost, v.upkeep)
		end
	end)
end)

T.test("woodland: odd data is left alone, a vanilla script that cannot be loaded says so", function()
	T.eq(apply({}, WOOD.road, nil), nil)
	local d, w = apply({}, WOOD.road, { description = {} })
	T.eq(d.constructionTemplates, nil); T.eq(w.logsWith("left as it is"), 1)
	wood.lib.reset()
	local err = T.raises(function() wood.updateFn({ kind = "road" }, {}) end)
	T.truthy(err:find("clean_maintenance", 1, true) and err:find("road_maint_station.script", 1, true), err)
	T.truthy(T.raises(function() wood.updateFn({}, {}) end):find("clean_maintenance", 1, true))
end)
