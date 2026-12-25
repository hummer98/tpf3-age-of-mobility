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

local function apply(raw, fileName, data)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, raw), addModifier)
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


T.test("options: on by default, clean = pollution / noise x0.3, upkeep x3", function()
	local o = T.options({ f }, {})
	T.eq(o.clean_maintenance.enabled, true)
	T.eq(o.clean_maintenance.emissions, 0.3)
	T.eq(o.clean_maintenance.maintenance, 3)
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

T.test("year: no clean item in 1969, one from 1970 (1970-1979 the 1940s model, 1980 on the 1980 one)", function()
	T.eq(logic.YEAR_FROM, 1970)
	for kind, file in pairs(CON) do
		local d = apply({}, file, con(kind))
		for _, year in ipairs({ 1900, 1939, 1940, 1950, 1969 }) do
			T.eq(#cleanInMenu(d, year), 0, kind .. " " .. year)
		end
		for _, year in ipairs({ 1970, 1975, 1979, 1980, 2050 }) do
			local list = cleanInMenu(d, year)
			T.eq(#list, 1, kind .. " " .. year)
			T.eq(list[1], d.constructionTemplates[year < 1980 and 5 or 6], kind .. " " .. year)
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

T.test("modifier: a second pass (another mod, another load) adds no second set, the factors refreshed", function()
	local d = apply({}, CON.rail, con("rail"))
	d = apply({ clean_maintenance__maintenance = 3 }, CON.rail, d)
	T.eq(#d.constructionTemplates, 6)
	local cfg = d.updateScript.params[logic.MARKER]
	T.eq(cfg.original, SCRIPT.rail .. "@updateFn", "still the vanilla script, not the wrapper itself")
	T.eq(cfg.maintenance, 5, "factors refreshed")
	T.eq(d.constructionTemplates[6].description.attributes.maintenanceCost[1], VANILLA.rail.upkeep * 9 * 5, "rebuilt from the standard one")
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

T.test("updateFn: the factors from the settings (x0.1, x5)", function()
	installVanillaScripts()
	local r = run("rail", { [logic.PARAM_KEY] = 1 }, { clean_maintenance__emissions = 4, clean_maintenance__maintenance = 3 })
	T.near(r.subconstructions[1].metadata.emissions[2].pollution, 10, 1e-9)
	T.eq(r.maintenanceCost, 200000)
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

T.test("AoM window: a line in the pollution tab naming the chosen factor", function()
	local line = tabs.rowsOf("clean_maintenance")
	T.truthy(line, "listed")
	T.eq(line.tab, "pollution")
	local found
	for _, r in ipairs(line.rows) do if r.option then found = r end end
	T.eq(found.option[1], "clean_maintenance"); T.eq(found.option[2], "emissions")
	T.truthy(found.res.ja:find("{1}", 1, true) and found.res.en:find("{1}", 1, true))
end)
