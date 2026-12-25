local T = ...

local f = T.feature("clean_depot")
local logic = require "hummer_age_of_mobility::/features/clean_depot/logic.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

-- the wrapper script read the way the game reads it: in the shared globals
-- (its data() global and the vanilla script's are one variable, which the
-- loader saves and restores), then data() taken out of _G again
local script
do
	local chunk = assert(loadfile(T.root .. "/content/features/clean_depot/depot.script.lua", "t", _G))
	chunk()
	script = rawget(_G, "data")()
	rawset(_G, "data", nil)
end
local updateFn, lib = script.updateFn, script.lib

-- the resource names as the game hands them to loadConstruction
-- (base build 40444: depots/road.zip, rail.zip, water.zip)
local CON = {
	road = "::/depots/road/road_depot/road_depot.con.lua",
	tram = "::/depots/road/tram_depot/tram_depot.con.lua",
	rail = "::/depots/rail/rail_depot.con.lua",
	water = "::/depots/water/water_depot.con.lua",
}
local SCRIPT = {
	road = "::/depots/road/road_depot/road_depot.script",
	tram = "::/depots/road/tram_depot/tram_depot.script",
	rail = "::/depots/rail/rail_depot.script",
	water = "::/depots/water/water_depot.script",
}

-- vanilla numbers (base build 40444, <kind>_depot.script.lua updateFn and
-- the .con templates: attributes at era A, menu category and order)
local VANILLA = {
	road = { idle = { 40, 80 }, full = { 80, 100 }, upkeep = 30000, attrUpkeep = 30000, attrCost = 180000, pool = 12,
		category = "road_buildings", order = 6000, depotType = "ROAD" },
	tram = { idle = { 40, 80 }, full = { 80, 100 }, upkeep = 60000, attrUpkeep = 20000, attrCost = 120000, pool = 12,
		category = "road_buildings", order = 7000, depotType = "TRAM" },
	rail = { idle = { 50, 100 }, full = { 100, 120 }, upkeep = 100000, attrUpkeep = 100000, attrCost = 600000, pool = 6,
		category = "rail_buildings", order = 5000, depotType = "RAIL" },
	water = { idle = { 40, 80 }, full = { 80, 100 }, upkeep = 100000, attrUpkeep = 100000, attrCost = 600000, pool = 8,
		category = "water_buildings", order = 10000, depotType = "WATER" },
}

local ERAS = { { 1900, 1940, 1 }, { 1940, 1980, 3 }, { 1980, 0, 9 } }

-- the parts of the vanilla .con this feature reads or must keep: three
-- templates (one per era), the tram's template params as vanilla writes
-- them (one param table, not a list), the rail's empty list
local function con(kind, extra)
	local v = VANILLA[kind]
	local templates = {}
	for i, era in ipairs(ERAS) do
		local params = {}
		if kind == "tram" then params = { key = "tramCatenary", values = { "No", "Yes" }, defaultIndex = 2 } end
		templates[i] = {
			type = "DYNAMIC",
			configureHudIconsScript = {
				fileName = "::/gui/construction/construction_desc_hud_icons.script@configureDepotHudIconsFn",
				params = { depotType = v.depotType },
			},
			availability = { yearFrom = era[1], yearTo = era[2] },
			description = {
				name = kind .. " depot", description = kind .. " depot text",
				icon = kind .. "_depot.tga", previewIcon = kind .. "_depot_preview.tga",
				attributes = {
					noise = { v.idle[1], -1 }, pollution = { v.idle[2], -1 },
					maintenanceCost = { v.attrUpkeep * era[3], -1 }, cost = { v.attrCost * era[3], -1 },
				},
			},
			data = { params = params },
			menuCategory = { categories = { { category = v.category, order = v.order } } },
		}
	end
	local d = {
		description = { name = kind .. " depot", icon = kind .. "_depot.tga", attributes = { noise = { v.idle[1], -1 } } },
		params = kind == "tram" and { { key = "tramCatenary", values = { "No", "Yes" }, defaultIndex = 2 } } or {},
		updateScript = { fileName = kind .. "_depot.script@updateFn", params = {} },
		createTemplateScript = { fileName = kind .. "_depot.script@createTemplateFn", params = {} },
		upgradeScript = { fileName = kind .. "_depot.script@upgradeFn", params = {} },
		constructionTemplates = templates,
	}
	for k, x in pairs(extra or {}) do d[k] = x end
	return d
end

-- a vanilla-like updateFn: what the engine gets from the real one, reduced
-- to the fields that matter here
local calls = {}
local function vanillaUpdate(kind)
	return function(captureParams, params)
		calls[#calls + 1] = { kind = kind, captureParams = captureParams, params = params }
		local v = VANILLA[kind]
		local depot = {
			depot = { capacity = 10, maintenancePool = v.pool, catchmentArea = { radius = 400 } },
			metadata = { emissions = {
				{ noise = v.idle[1], pollution = v.idle[2] },
				{ noise = v.full[1], pollution = v.full[2] },
			} },
			emissionEmitter = {},
		}
		return { subconstructions = { depot }, maintenanceCost = v.upkeep, cost = v.upkeep * 6, snapPoint = { kind = kind } }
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

local function deepEq(a, b, path)
	path = path or "result"
	if type(a) ~= "table" or type(b) ~= "table" then
		T.eq(a, b, path)
		return
	end
	for k, v in pairs(a) do deepEq(v, b[k], path .. "." .. tostring(k)) end
	for k in pairs(b) do T.truthy(a[k] ~= nil, path .. "." .. tostring(k) .. " missing") end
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
-- data.params), with each param at its default, as the player sees it
-- before touching anything; values 1-based, as vanilla's scripts read them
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


T.test("options: on by default, clean = pollution / noise x0.3, upkeep x3 (as clean_maintenance)", function()
	local o = T.options({ f }, {})
	T.eq(o.clean_depot.enabled, true)
	T.eq(o.clean_depot.emissions, 0.3)
	T.eq(o.clean_depot.maintenance, 3)
	T.eq(T.options({ f }, { clean_depot__emissions = 4 }).clean_depot.emissions, 0.1)
	T.eq(T.options({ f }, { clean_depot__maintenance = 3 }).clean_depot.maintenance, 5)
	-- the same choices and defaults as the maintenance buildings
	local cm = T.feature("clean_maintenance")
	for i, p in ipairs(f.params) do
		T.eq(p.key, cm.params[i].key)
		T.eq(p.default, cm.params[i].default, p.key)
		T.eq(#p.values, #cm.params[i].values, p.key)
		for j, v in ipairs(p.values) do T.eq(v.value, cm.params[i].values[j].value, p.key .. " " .. j) end
	end
end)

T.test("the wrapper's constants are logic.lua's, and not clean_maintenance's", function()
	T.eq(lib.PARAM_KEY, logic.PARAM_KEY)
	T.eq(lib.MARKER, logic.MARKER)
	T.eq(logic.WRAPPER, "hummer_age_of_mobility::/features/clean_depot/depot.script@updateFn")
	T.truthy(io.open(T.root .. "/content/features/clean_depot/depot.script.lua"), "the file WRAPPER names")
	local cm = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
	T.truthy(logic.PARAM_KEY ~= cm.PARAM_KEY and logic.MARKER ~= cm.MARKER, "own keys")
end)

T.test("the wrapper requires none of this mod's modules (it runs where that is untried)", function()
	local src = io.open(T.root .. "/content/features/clean_depot/depot.script.lua"):read("*a")
	T.eq(src:find("require%s*%(?%s*[\"']hummer_age_of_mobility"), nil)
end)

T.test("kindOf: the four vanilla depots only (no maintenance buildings, no airport hangars)", function()
	for kind, file in pairs(CON) do
		T.eq(logic.kindOf(file), kind)
		T.eq(logic.kindOf((file:gsub("%.lua$", ""))), kind, "without .lua")
	end
	T.eq(logic.kindOf("road_depot.con"), "road")
	T.eq(logic.kindOf("::/depots/road/road_maint_station.con.lua"), nil)
	T.eq(logic.kindOf("::/depots/road/road_depot_v2.con.lua"), nil)
	T.eq(logic.kindOf("::/depots/road/road_depot.con.lua.bak"), nil)
	T.eq(logic.kindOf("::/stations/air/airport.con.lua"), nil)
	T.eq(logic.kindOf("::/x/air_depot.con.lua"), nil)
	T.eq(logic.kindOf("::/x/myroad_depot.con.lua"), nil)
	T.eq(logic.kindOf("::/x/my_road_depot.con.lua"), nil)
	T.eq(logic.kindOf(nil), nil)
	T.eq(logic.kindOf(5), nil)
end)

T.test("resolveScript: relative, mod-absolute and full references", function()
	T.eq(logic.resolveScript(CON.road, "road_depot.script@updateFn"), SCRIPT.road .. "@updateFn")
	T.eq(logic.resolveScript("other_mod::/depots/rail/rail_depot.con", "/s/x.script@updateFn"), "other_mod::/s/x.script@updateFn")
	T.eq(logic.resolveScript(CON.rail, "m::/s/x.script@updateFn"), "m::/s/x.script@updateFn")
	T.eq(logic.resolveScript(CON.rail, nil), nil)
end)

T.test("build menu: every kind gets one clean item per era, after the standard ones", function()
	for kind, file in pairs(CON) do
		local v = VANILLA[kind]
		local original = con(kind)
		local d = apply({}, file, con(kind))
		T.eq(#d.constructionTemplates, 6, kind)
		for i = 1, 3 do
			local std, clean = d.constructionTemplates[i], d.constructionTemplates[i + 3]
			-- the standard ones are vanilla's, untouched
			deepEq(std, original.constructionTemplates[i], kind .. " standard " .. i)
			T.eq(ourParam(std), nil, kind .. " standard has no clean param")
			-- the clean one: its era's window from 1970 (the 1900-1940 one
			-- empty), the badged icon, its own name
			local from = math.max(ERAS[i][1], 1970)
			local to = (ERAS[i][2] ~= 0 and ERAS[i][2] < from) and from or ERAS[i][2]
			T.eq(clean.availability.yearFrom, from, kind); T.eq(clean.availability.yearTo, to, kind)
			T.eq(clean.description.icon, logic.icon(kind))
			T.eq(clean.description.previewIcon, kind .. "_depot_preview.tga", "the same model, the same picture")
			T.truthy(clean.description.name:find(kind .. " depot", 1, true) and clean.description.name ~= std.description.name, clean.description.name)
			T.truthy(clean.description.description:find(kind .. " depot text", 1, true), "vanilla text kept")
			T.truthy(clean.description.description:find("0.3", 1, true) and clean.description.description:find("3", 1, true)
				and not clean.description.description:find("{", 1, true), clean.description.description)
			T.eq(clean.menuCategory.categories[1].category, v.category)
			T.eq(clean.menuCategory.categories[1].order, v.order + 1, "right after the standard one")
			T.eq(std.menuCategory.categories[1].order, v.order)
			T.eq(clean.configureHudIconsScript.params.depotType, v.depotType)
			T.eq(clean.type, "DYNAMIC")
			-- static attributes (the menu's fallback): x0.3 and x3, build cost as vanilla
			local a = clean.description.attributes
			T.near(a.noise[1], v.idle[1] * 0.3, 1e-9, kind); T.near(a.pollution[1], v.idle[2] * 0.3, 1e-9, kind)
			T.eq(a.noise[2], -1); T.eq(a.pollution[2], -1)
			T.eq(a.maintenanceCost[1], v.attrUpkeep * ERAS[i][3] * 3, kind)
			T.eq(a.cost[1], v.attrCost * ERAS[i][3], kind .. " build cost")
			-- the param that marks it
			local p = ourParam(clean)
			T.truthy(p, kind .. " clean param")
			T.eq(#p.values, 1)
			T.eq(p.defaultIndex, 1)
			T.eq(p.postConstructionModifiable, false, "fixed once built")
			T.truthy(p.values[1] == "Clean (higher upkeep)" or p.values[1] == "低公害（維持費が高い）", p.values[1])
			T.truthy(p.tooltip:find("0.3", 1, true) and not p.tooltip:find("{", 1, true), p.tooltip)
			-- not shared with the standard template
			T.truthy(clean.description ~= std.description and clean.menuCategory ~= std.menuCategory and clean.data ~= std.data)
		end
		-- the .con itself: vanilla's own params and scripts kept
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
		T.eq(d.createTemplateScript.fileName, kind .. "_depot.script@createTemplateFn")
		T.eq(d.upgradeScript.fileName, kind .. "_depot.script@upgradeFn")
		deepEq(d.params, original.params, kind .. " params")
		deepEq(d.description, original.description, kind .. " description")
	end
end)

-- the build menu's own test of a template's year (construction.tl:
-- yearFrom <= year < yearTo, 0 = no bound), with the .con's availability
-- as the fallback field by field (construction_react_util.tl)
local function inMenu(d, template, year)
	local av, c = template.availability or {}, d.availability or {}
	local from = av.yearFrom or c.yearFrom or 0
	local to = av.yearTo or c.yearTo or 0
	return (from == 0 or from <= year) and (to == 0 or to > year)
end

T.test("year: no clean depot in 1969, one from 1970 (1970-1979 the 1940s model, 1980 on the 1980 one)", function()
	T.eq(logic.YEAR_FROM, 1970)
	T.eq(logic.YEAR_FROM, require("hummer_age_of_mobility::/features/clean_maintenance/logic.lua").YEAR_FROM,
		"the same year as the maintenance buildings")
	for kind, file in pairs(CON) do
		local d = apply({}, file, con(kind))
		local function clean(year)
			local out = {}
			for _, t in ipairs(d.constructionTemplates) do
				if ourParam(t) and inMenu(d, t, year) then out[#out + 1] = t end
			end
			return out
		end
		for _, year in ipairs({ 1900, 1939, 1940, 1950, 1969 }) do T.eq(#clean(year), 0, kind .. " " .. year) end
		for _, year in ipairs({ 1970, 1979, 1980, 2050 }) do
			local list = clean(year)
			T.eq(#list, 1, kind .. " " .. year)
			T.eq(list[1], d.constructionTemplates[year < 1980 and 5 or 6], kind .. " " .. year)
		end
		for _, year in ipairs({ 1900, 1969, 1970, 1980 }) do
			local n = 0
			for i = 1, 3 do if inMenu(d, d.constructionTemplates[i], year) then n = n + 1 end end
			T.eq(n, 1, kind .. " standard " .. year)
		end
	end
	-- the .con's own window is the fallback for a template without one
	local d = con("road")
	d.availability = { yearFrom = 1990 }
	d.constructionTemplates = { d.constructionTemplates[1] }
	d.constructionTemplates[1].availability = nil
	d = apply({}, CON.road, d)
	T.eq(d.constructionTemplates[2].availability.yearFrom, 1990)
	T.eq(d.constructionTemplates[2].availability.yearTo, 0)
end)

T.test("save: a clean depot built before 1970 stays clean (its template is still in the list)", function()
	installVanillaScripts()
	for kind in pairs(CON) do
		local v = VANILLA[kind]
		local d = apply({}, CON[kind], con(kind))
		-- built in 1930 from the 1900-1940 clean item: index 3 (0-based)
		-- still names the 1900-1940 clean copy, the mark is kept
		T.truthy(ourParam(d.constructionTemplates[4]), kind)
		local params = { [logic.PARAM_KEY] = 0, templateIndex = 3, year = 1930 }
		local r = updateFn(d.updateScript.params, params)
		T.near(r.subconstructions[1].metadata.emissions[1].pollution, v.idle[2] * 0.3, 1e-9, kind)
		T.eq(r.maintenanceCost, v.upkeep * 3, kind)
	end
	cleanup()
end)

T.test("build menu: the tram's template param (one table, not a list) gives way to a list", function()
	local d = apply({}, CON.tram, con("tram"))
	local params = d.constructionTemplates[4].data.params
	T.eq(#params, 1)
	T.eq(params[1].key, logic.PARAM_KEY)
	T.eq(d.constructionTemplates[1].data.params.key, "tramCatenary", "the standard one as vanilla wrote it")
	-- a template list with other params keeps them, ours last
	local rail = con("rail")
	rail.constructionTemplates[1].data.params = { { key = "trackType", values = { "a" } } }
	d = apply({}, CON.rail, rail)
	T.eq(d.constructionTemplates[4].data.params[1].key, "trackType")
	T.eq(d.constructionTemplates[4].data.params[2].key, logic.PARAM_KEY)
	T.eq(#d.constructionTemplates[1].data.params, 1)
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
		local path = logic.icon(kind)
		T.eq(path, "hummer_age_of_mobility::/features/clean_depot/" .. kind .. "_depot_clean.tga")
		local file = T.root .. "/content/features/clean_depot/" .. kind .. "_depot_clean@2x.tga"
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
		-- the badge: the leaf's green near its centre (204, 114 from the top)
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

T.test("modifier: a second pass (another load) adds no second set, the factors refreshed", function()
	local d = apply({}, CON.rail, con("rail"))
	d = apply({ clean_depot__emissions = 4, clean_depot__maintenance = 3 }, CON.rail, d)
	T.eq(#d.constructionTemplates, 6)
	local cfg = d.updateScript.params[logic.MARKER]
	T.eq(cfg.original, SCRIPT.rail .. "@updateFn", "still the vanilla script, not the wrapper itself")
	T.eq(cfg.emissions, 0.1); T.eq(cfg.maintenance, 5)
	T.near(d.constructionTemplates[4].description.attributes.pollution[1], 10, 1e-9, "rebuilt from the standard one")
	T.eq(d.constructionTemplates[4].description.attributes.maintenanceCost[1], 500000)
	T.eq(ourParam(d.constructionTemplates[1]), nil)
end)

T.test("modifier: another mod's extra template gets its clean twin too", function()
	local d = con("road")
	d.constructionTemplates[4] = { type = "DYNAMIC", description = { name = "big road depot", icon = "big.tga" },
		data = { params = {} }, menuCategory = { categories = { { category = "road_buildings", order = 6500 } } } }
	d = apply({}, CON.road, d)
	T.eq(#d.constructionTemplates, 8)
	T.eq(d.constructionTemplates[4].description.name, "big road depot")
	T.truthy(d.constructionTemplates[8].description.name:find("big road depot", 1, true))
	T.eq(d.constructionTemplates[8].menuCategory.categories[1].order, 6501)
end)

T.test("modifier: other constructions, odd data and switched off are left alone", function()
	local maint = con("road")
	local before = maint.updateScript
	local d = apply({}, "::/depots/road/road_maint_station.con.lua", maint)
	T.eq(d.updateScript, before); T.eq(#d.constructionTemplates, 3)
	local off = apply({ clean_depot = 1 }, CON.road, con("road"))
	T.eq(#off.constructionTemplates, 3, "off: no clean item")
	T.eq(off.updateScript.fileName, "road_depot.script@updateFn", "off: vanilla updateScript")
	local w
	d, w = apply({}, CON.road, con("road", { constructionTemplates = {} }))
	T.eq(d.updateScript.fileName, "road_depot.script@updateFn", "no templates: nothing changed")
	T.truthy(w.logsWith("no construction templates") == 1, "said once")
	d = apply({}, CON.road, { description = {}, constructionTemplates = con("road").constructionTemplates })
	T.eq(#d.constructionTemplates, 3, "no updateScript: nothing added")
	T.eq(apply({}, CON.road, nil), nil)
end)

T.test("modifier: our wrapper without its params (another mod replaced them) is left alone", function()
	local d = apply({}, CON.road, con("road", { updateScript = { fileName = logic.WRAPPER, params = { x = 1 } } }))
	T.eq(d.updateScript.params.x, 1)
	T.eq(d.updateScript.params[logic.MARKER], nil, "not pointed at itself")
	T.eq(#d.constructionTemplates, 3)
end)

-- runs the wrapper as the engine does: captureParams from the patched .con
local function run(kind, params, raw)
	local d = apply(raw or {}, CON[kind], con(kind))
	return updateFn(d.updateScript.params, params)
end

T.test("save: a depot built before (or from the standard item) stays vanilla", function()
	installVanillaScripts()
	for kind in pairs(CON) do
		local vanilla = vanillaUpdate(kind)({}, {})
		-- an old save's params: no mark, any template index or none; the
		-- maintenance buildings' type param does not count here
		for _, params in ipairs({ {}, { templateIndex = 0 }, { templateIndex = 2 }, { templateIndex = 5 }, { year = 1950, catenary = 2 },
			{ hummer_aom_maint_type = 2 } }) do
			deepEq(run(kind, params), vanilla, kind)
		end
		deepEq(run(kind, nil), vanilla, kind .. " nil params")
	end
	cleanup()
end)

T.test("updateFn: a clean depot = pollution and noise x0.3 on both levels, upkeep x3, the rest vanilla", function()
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
			T.eq(r.cost, v.upkeep * 6, kind .. " build cost")
			T.eq(r.subconstructions[1].depot.maintenancePool, v.pool, kind .. " pool")
			T.eq(r.subconstructions[1].depot.capacity, 10, kind .. " capacity")
			T.eq(r.snapPoint.kind, kind)
		end
	end
	cleanup()
end)

T.test("updateFn: the factors from the settings (x0.1, x5)", function()
	installVanillaScripts()
	local r = run("water", { [logic.PARAM_KEY] = 1 }, { clean_depot__emissions = 4, clean_depot__maintenance = 3 })
	T.near(r.subconstructions[1].metadata.emissions[2].pollution, 10, 1e-9)
	T.eq(r.maintenanceCost, 500000)
	cleanup()
end)

-- emissions.script.tl: between the two levels by the share of the
-- maintenance pool in use (emissionIndex = 1 + share), ecoFactor 1
T.test("emissions: whatever share of the pool is in use, a clean depot emits x0.3", function()
	installVanillaScripts()
	local std = run("road", {})
	local clean = run("road", { [logic.PARAM_KEY] = 1 })
	local function at(levels, index)
		local s = math.floor(index)
		local frac = index - s
		local a, b = levels[s], levels[math.min(s + 1, #levels)]
		return a.noise + (b.noise - a.noise) * frac, a.pollution + (b.pollution - a.pollution) * frac
	end
	for _, share in ipairs({ 0, 0.25, 0.5, 1 }) do
		local n0, p0 = at(std.subconstructions[1].metadata.emissions, 1 + share)
		local n1, p1 = at(clean.subconstructions[1].metadata.emissions, 1 + share)
		T.near(n1, n0 * 0.3, 1e-9, "noise at " .. share); T.near(p1, p0 * 0.3, 1e-9, "pollution at " .. share)
	end
	cleanup()
end)

T.test("updateFn: the original gets its own captureParams and the construction params", function()
	installVanillaScripts()
	local params = { [logic.PARAM_KEY] = 1, year = 1930 }
	local d = apply({}, CON.rail, con("rail", { updateScript = { fileName = "rail_depot.script@updateFn", params = { x = 4 } } }))
	updateFn(d.updateScript.params, params)
	local c = calls[#calls]
	T.eq(c.captureParams.x, 4)
	T.eq(c.captureParams[logic.MARKER], nil, "the marker is not passed down")
	T.eq(c.params, params)
	cleanup()
end)

T.test("updateFn: params without the marker raise; an original that cannot be loaded says how to get out", function()
	T.truthy(T.raises(function() updateFn({}, {}) end):find("clean_depot", 1, true))
	T.truthy(T.raises(function() updateFn(nil, {}) end))
	lib.reset()
	local err = T.raises(function()
		updateFn({ [logic.MARKER] = { original = "::/t/missing.script@updateFn", originalParams = {} } }, {})
	end)
	T.truthy(err:find("::/t/missing.script@updateFn", 1, true) and err:find("switch clean_depot off", 1, true), err)
end)

T.test("apply: odd results are passed on, shared metadata not changed in place", function()
	local fac = { emissions = 0.3, maintenance = 3 }
	local clean = { [logic.PARAM_KEY] = 1 }
	T.eq(lib.apply(nil, clean, fac), nil)
	local r = { subconstructions = { {}, { metadata = {} }, { metadata = { emissions = { { noise = 10 }, "x" } } } } }
	lib.apply(r, clean, fac)
	T.near(r.subconstructions[3].metadata.emissions[1].noise, 3, 1e-9)
	T.eq(r.subconstructions[3].metadata.emissions[2], "x")
	T.eq(lib.apply({ maintenanceCost = 7 }, clean, nil).maintenanceCost, 7, "no factors: as it is")
	local shared = { emissions = { { noise = 40, pollution = 80 } } }
	local r2 = { subconstructions = { { metadata = shared } } }
	lib.apply(r2, clean, fac)
	T.eq(shared.emissions[1].pollution, 80)
	T.near(r2.subconstructions[1].metadata.emissions[1].pollution, 24, 1e-9)
end)

T.test("texts: a % or a {n} in a vanilla name stays as written", function()
	local d = con("road")
	d.constructionTemplates[1].description.name = "Depot 100% {2}"
	d = apply({}, CON.road, d)
	T.truthy(d.constructionTemplates[4].description.name:find("Depot 100% {2}", 1, true), d.constructionTemplates[4].description.name)
end)

T.test("AoM window: lines in the pollution tab naming the chosen factor", function()
	local line = tabs.rowsOf("clean_depot")
	T.truthy(line, "listed")
	T.eq(line.tab, "pollution")
	local found
	for _, r in ipairs(line.rows) do if r.option then found = r end end
	T.eq(found.option[1], "clean_depot"); T.eq(found.option[2], "emissions")
	T.truthy(found.res.ja:find("{1}", 1, true) and found.res.en:find("{1}", 1, true))
end)

-- nothing made and left behind: the scripts the tests installed and the
-- wrapper's data() global are gone
T.test("tests leave nothing behind", function()
	cleanup()
	for _, path in pairs(SCRIPT) do
		T.eq(package.preload[path .. ".lua"], nil); T.eq(package.loaded[path .. ".lua"], nil)
	end
	T.eq(rawget(_G, "data"), nil)
end)
