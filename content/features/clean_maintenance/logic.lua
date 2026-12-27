-- Clean maintenance buildings: the vanilla road / rail / water maintenance
-- building gets a clean variant (less pollution and noise, higher upkeep)
-- as a build menu item of its own, next to the standard one, with the
-- vanilla icon plus a green leaf badge, as clean_depot's depots. Decision
-- 2026-11-16: no cargo input, no change to how pollution is computed.
--
-- The road and rail items are the woodland type (decision D-20261227-06):
-- constructions of this mod (woodland_con.lua, woodland.script.lua), the
-- vanilla building in the middle of a 75 m square of trees. The clean type
-- they had until then, the vanilla building with scaled numbers, is what
-- the ship building's still is; for road and rail its templates stay on
-- the .con but are never shown, and the wrapper stays, so that those built
-- before load and stay clean. The settings are the woodland type's; the
-- others keep CLEAN_FACTORS.
--
-- From 1970 only (decision D-20261119-10). Until then the type was a build
-- option ("type": standard / clean) on the one menu item. A param's single
-- choices cannot be hidden by year (only the whole param, by its yearFrom /
-- yearTo), and refusing "clean" in updateFn would need the year there and
-- would also refuse rebuilding an old clean building, so the clean type
-- became an item of its own like the clean depots: a template's
-- availability is what the build menu already hides by year (no error
-- while building, nothing to explain in a tooltip), and the menu looks the
-- same for depots and maintenance buildings. Buildings an older save built
-- as the clean option keep that param (LEGACY_PARAM_KEY = LEGACY_CLEAN)
-- and stay clean, whatever the year.
--
-- Where the numbers come from (base build 40444, depots/*.zip):
--   <kind>_maint_station.script.lua updateFn sets depot.metadata.emissions
--   (two levels: idle / full maintenance pool) and result.maintenanceCost.
--   emissions.script.tl reads that subconstruction metadata for the vehicle
--   depot (emission_metadata.subconstructionInstance, interpolated by the
--   share of the pool in use, ecoFactor fixed at 1): the models' metadata
--   is only read for entities without a subconstruction, so no model copy
--   is needed - scaling the updateFn result is enough.
--   The build menu shows noise / pollution / upkeep from the same updateFn
--   result for the template's params (construction.tl
--   getConstructionResult); the clean templates' static attributes (the
--   fallback) are scaled as well.
--
-- Each .con gets a copy of each of its construction templates (one per
-- era) with the badged icon, a name and description of its own, the scaled
-- static attributes, an availability from YEAR_FROM and one extra template
-- param (PARAM_KEY). The build menu adds a template's data.params to the
-- builder's params (construction_react_util.tl), and params are kept with
-- the construction, so the param marks a clean building for good. The
-- construction itself stays the vanilla .con.
--
-- The .con keeps its updateScript reference only as data: the modifier
-- points updateScript at maint.script@updateFn, which calls the original
-- (with its own params, e.g. the road building's radius) and then scales
-- the result. Pure Lua. The run-time half (scaling, loading the original)
-- is in maint.script.lua, self-contained: see there.
local M = {}

-- construction param key of a clean template; namespaced, construction
-- params of all mods share one table. Its value is never read (present =
-- clean), as clean_depot's. Not MARKER's string: the two live in different
-- tables, but one name for both would make every building clean the day
-- the engine mixed them.
M.PARAM_KEY = "hummer_aom_clean_maint_item"
-- the build option of the versions before D-20261119-10, still in the
-- params of the buildings saves hold: 1-based (vanilla param_util:
-- catenary defaultIndex = 2 is "Yes"), 2 = clean; nil, 0 and 1 standard
M.LEGACY_PARAM_KEY = "hummer_aom_maint_type"
M.LEGACY_CLEAN = 2

-- in the updateScript params: the original script and the factors
M.MARKER = "hummer_aom_clean_maint"
M.WRAPPER = "hummer_age_of_mobility::/features/clean_maintenance/maint.script@updateFn"

M.KINDS = { "road", "rail", "water" }

-- the clean type without a wood (ship; road and rail built before the
-- woodland type): fixed, the settings do not reach it
M.CLEAN_FACTORS = { emissions = 0.3, maintenance = 3 }

-- the kinds the woodland type took the clean type's place for
M.WOODLAND = { road = true, rail = true }

-- the badged icons beside this file (the game loads <name>@2x.tga for
-- <name>.tga, as for the vanilla icons); made by tools/clean_depot_icons.sh
function M.icon(kind)
	return "hummer_age_of_mobility::/features/clean_maintenance/" .. kind .. "_maint_station_clean.tga"
end

-- a clean item sits right after its standard one in the menu
M.ORDER_STEP = 1

-- the first year a clean building can be built (D-20261119-10: with the
-- era's anti-pollution laws and the pollution control step of 1970; the
-- same year as clean_depot's, the tests check it)
M.YEAR_FROM = 1970

-- A clean copy's availability: its era's window, from YEAR_FROM at the
-- earliest. The build menu shows a template while yearFrom <= year <
-- yearTo (0 = no bound; construction.tl), so a window that ends by
-- YEAR_FROM becomes { YEAR_FROM, YEAR_FROM }: never shown, but kept, so
-- every clean copy sits at the same place in the list whatever the year
-- (as clean_depot does). conAv: the .con's own availability, which the
-- menu falls back to field by field (construction_react_util.tl).
function M.availability(av, conAv)
	av = type(av) == "table" and av or {}
	conAv = type(conAv) == "table" and conAv or {}
	local from = tonumber(av.yearFrom) or tonumber(conAv.yearFrom) or 0
	local to = tonumber(av.yearTo) or tonumber(conAv.yearTo) or 0
	if from < M.YEAR_FROM then from = M.YEAR_FROM end
	if to ~= 0 and to < from then to = from end
	return { yearFrom = from, yearTo = to }
end

-- "road" / "rail" / "water" for a vanilla maintenance building's .con (or a
-- mod's replacement under the same name), nil for anything else. Anchored
-- at the end, so road_maint_station_v2.con is left alone.
function M.kindOf(fileName)
	if type(fileName) ~= "string" then return nil end
	local kind, rest = fileName:match("([%a]+)_maint_station%.con(.*)$")
	if not kind or (rest ~= "" and rest ~= ".lua") then return nil end
	local before = fileName:sub(1, #fileName - #rest - #(kind .. "_maint_station.con"))
	if before ~= "" and not before:find("[/:]$") then return nil end
	for _, k in ipairs(M.KINDS) do
		if k == kind then return kind end
	end
	return nil
end

-- "road" / "rail" for this mod's own woodland .con, nil for anything else
function M.woodlandKindOf(fileName)
	if type(fileName) ~= "string" then return nil end
	local kind, rest = fileName:match("^hummer_age_of_mobility::/features/clean_maintenance/(%a+)_maint_woodland%.con(.*)$")
	if not kind or not M.WOODLAND[kind] or (rest ~= "" and rest ~= ".lua") then return nil end
	return kind
end

-- Script references: "::/dir/x.script@fn" or "mod::/dir/x.script@fn" stay,
-- "/dir/x.script@fn" is in the construction's own mod (or base),
-- "x.script@fn" is relative to the construction's directory.
function M.resolveScript(conFileName, ref)
	if type(ref) ~= "string" then return nil end
	if ref:find("::", 1, true) then return ref end
	if ref:sub(1, 1) == "/" then
		return (conFileName:match("^(.-::)") or "::") .. ref
	end
	return (conFileName:match("^(.*/)") or "::/") .. ref
end

local function deepCopy(t, seen)
	if type(t) ~= "table" then return t end
	seen = seen or {}
	if seen[t] then return seen[t] end
	local out = {}
	seen[t] = out
	for k, v in pairs(t) do out[deepCopy(k, seen)] = deepCopy(v, seen) end
	return out
end

-- texts: { paramName, value, tooltip } (already translated)
function M.param(texts)
	return {
		key = M.PARAM_KEY,
		name = texts.paramName,
		values = { texts.value },
		tooltip = texts.tooltip,
		defaultIndex = 1,
		displayMode = "Horizontal",
		-- fixed when building: the Configure tab lists only
		-- postConstructionModifiable params
		postConstructionModifiable = false,
	}
end

local function scaleAttribute(attr, f)
	if type(attr) ~= "table" then return attr end
	local out = {}
	for i, v in pairs(attr) do
		-- { value, max }: -1 is "no max", left as it is
		out[i] = (type(v) == "number" and v > 0) and v * f or v
	end
	return out
end

-- The clean copy of a standard template. texts: { name(std), description(std)
-- -> string, paramName, value, tooltip }. conAv: the .con's availability.
function M.cleanTemplate(template, kind, factors, texts, conAv)
	local t = deepCopy(template)
	local desc = type(t.description) == "table" and t.description or {}
	t.description = desc
	desc.icon = M.icon(kind)
	desc.name = texts.name(desc.name)
	desc.description = texts.description(desc.description)
	if type(desc.attributes) == "table" then
		local a = desc.attributes
		a.noise = scaleAttribute(a.noise, factors.emissions)
		a.pollution = scaleAttribute(a.pollution, factors.emissions)
		a.maintenanceCost = scaleAttribute(a.maintenanceCost, factors.maintenance)
	end
	t.availability = M.availability(t.availability, conAv)
	t.data = type(t.data) == "table" and t.data or {}
	-- a list of params (one param table instead of a list, as vanilla's
	-- tram depot writes it, gives way to the list)
	local params = t.data.params
	if type(params) ~= "table" or (params[1] == nil and next(params) ~= nil) then
		params = {}
	end
	params[#params + 1] = M.param(texts)
	t.data.params = params
	if type(t.menuCategory) == "table" and type(t.menuCategory.categories) == "table" then
		for _, c in ipairs(t.menuCategory.categories) do
			if type(c) == "table" and type(c.order) == "number" then c.order = c.order + M.ORDER_STEP end
		end
	end
	return t
end

local function isOurs(template)
	local params = type(template) == "table" and type(template.data) == "table" and template.data.params
	if type(params) ~= "table" then return false end
	for _, p in ipairs(params) do
		if type(p) == "table" and p.key == M.PARAM_KEY then return true end
	end
	return false
end
M.isOurs = isOurs

-- Adds the clean templates and points updateScript at the wrapper; the
-- templates of a kind the woodland type took over are never shown (an
-- empty window, as M.availability's). factors: CLEAN_FACTORS. Returns kind, original ref and the
-- number of clean templates added, or nil (and a reason) when the .con is
-- not one of ours or cannot take them. Run again on the same table
-- (another load, another mod), it rebuilds the clean templates from the
-- standard ones and refreshes the factors.
function M.patchCon(fileName, data, factors, texts)
	local kind = M.kindOf(fileName)
	if not kind or type(data) ~= "table" then return nil end
	local script = data.updateScript
	if type(script) ~= "table" or type(script.fileName) ~= "string" then return nil, "no updateScript" end
	local templates = data.constructionTemplates
	if type(templates) ~= "table" or #templates == 0 then return nil, "no construction templates" end
	local cfg = type(script.params) == "table" and script.params[M.MARKER] or nil
	if script.fileName == M.WRAPPER and type(cfg) ~= "table" then
		-- our wrapper without its params (another mod replaced them): the
		-- original is unknown, wrapping again would point it at itself
		return nil, "wrapper without its params"
	end
	-- the standard templates: all but our own clean ones (a second pass)
	local standard = {}
	for _, t in ipairs(templates) do
		if not isOurs(t) then standard[#standard + 1] = t end
	end
	if #standard == 0 then return nil, "no standard templates" end
	local list = {}
	for i, t in ipairs(standard) do list[i] = t end
	for _, t in ipairs(standard) do
		local clean = M.cleanTemplate(t, kind, factors, texts, data.availability)
		if M.WOODLAND[kind] then clean.availability = { yearFrom = M.YEAR_FROM, yearTo = M.YEAR_FROM } end
		list[#list + 1] = clean
	end
	data.constructionTemplates = list
	local original
	if script.fileName == M.WRAPPER then
		original = cfg.original
		script.params[M.MARKER] = {
			original = original, originalParams = cfg.originalParams,
			emissions = factors.emissions, maintenance = factors.maintenance,
		}
	else
		original = M.resolveScript(fileName, script.fileName)
		data.updateScript = {
			fileName = M.WRAPPER,
			params = { [M.MARKER] = {
				original = original,
				originalParams = type(script.params) == "table" and script.params or {},
				emissions = factors.emissions, maintenance = factors.maintenance,
			} },
		}
	end
	return kind, original, #standard
end

-- Puts a woodland .con into the build menu and hands its script the
-- factors as set and the climate (a name of woodland_layout.climateOf), as
-- the script runs in Lua states that get neither.
-- standard: woodland_con.templates(kind, description).
-- Returns kind and the number of templates, or nil (and a reason). Run
-- again on the same table, it writes both anew.
function M.patchWoodland(fileName, data, factors, texts, standard, climate)
	local kind = M.woodlandKindOf(fileName)
	if not kind or type(data) ~= "table" then return nil end
	local script = data.updateScript
	if type(script) ~= "table" or type(script.params) ~= "table" then return nil, "no updateScript" end
	local list = {}
	for i, t in ipairs(standard) do list[i] = M.cleanTemplate(t, kind, factors, texts, data.availability) end
	data.constructionTemplates = list
	script.params[M.MARKER] = { emissions = factors.emissions, maintenance = factors.maintenance, climate = climate }
	return kind, #list
end

return M
