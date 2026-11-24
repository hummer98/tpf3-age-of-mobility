-- Clean depots (decision D-20261119-03): each vanilla vehicle depot (road =
-- bus and truck, tram, rail, water) gets a clean variant as a build menu item
-- of its own, next to the standard one, with the vanilla icon plus a green
-- leaf badge. Same model, less pollution and noise, higher upkeep; the
-- factors work as clean_maintenance's do. Aircraft have no depot building of
-- their own (the hangar is an airport / airfield module), so there is none.
--
-- Where the numbers come from (base build 40444, depots/*.zip):
--   <kind>_depot.script.lua updateFn sets depot.metadata.emissions (two
--   levels: idle / the whole maintenance pool in use) and
--   result.maintenanceCost. emissions.script.tl reads that subconstruction
--   metadata for every VEHICLE_DEPOT entity (emission_metadata.
--   subconstructionInstance, interpolated by the share of the pool in use,
--   ecoFactor fixed at 1); the models' metadata is only read for entities
--   without a subconstruction. So scaling the updateFn result is enough, and
--   it holds whatever vehicles the depot looks after: they only move the
--   point between the two scaled levels.
--
-- A separate item, not a "type" option on the standard one (the decision
-- asks for a badge on the icon in the build menu; clean_maintenance, first
-- built as such an option, now works this way too): each .con gets a copy of each of
-- its construction templates (one per era) with the badged icon, a name and
-- description of its own, the scaled static attributes and one extra
-- template param (PARAM_KEY). The build menu adds a template's data.params
-- to the builder's params (construction_react_util.tl), and params are kept
-- with the construction like any other (catenary, track type), so the param
-- marks a clean depot for good. The construction itself stays the vanilla
-- .con: a save's depots are the same constructions, and those built before
-- (no param) are standard.
--
-- From 1970 only (decision D-20261119-10): a clean copy keeps its era's
-- window but starts no earlier than YEAR_FROM, so the 1940-1980 one is
-- 1970-1980. The 1900-1940 one stays in the list, never available (its
-- window is empty), so the clean items keep their places in the list:
-- depots built from them before keep their template index. Clean depots
-- already built before 1970 stay clean (the param is what marks them).
--
-- updateScript points at depot.script@updateFn, which calls the original
-- updateFn (with its own params) and scales the result when the param is
-- there. Pure Lua; the run-time half is depot.script.lua, self-contained.
local M = {}

-- construction param key; namespaced, construction params of all mods share
-- one table. Its value is never read: a clean template is the only place
-- that adds it, and whether the engine stores the one value as 0 or 1 is
-- not known, so present = clean.
M.PARAM_KEY = "hummer_aom_clean_depot"

-- in the updateScript params: the original script, its params and the
-- factors. Not params.templateIndex: vanilla reads it only in
-- createTemplateFn, and another mod's templates could shift it.
M.MARKER = "hummer_aom_clean_depot"
M.WRAPPER = "hummer_age_of_mobility::/features/clean_depot/depot.script@updateFn"

M.KINDS = { "road", "tram", "rail", "water" }

-- the badged icons beside this file (the game loads <name>@2x.tga for
-- <name>.tga, as for the vanilla depot icons)
function M.icon(kind)
	return "hummer_age_of_mobility::/features/clean_depot/" .. kind .. "_depot_clean.tga"
end

-- a clean item sits right after its standard one in the menu
M.ORDER_STEP = 1

-- the first year a clean depot can be built (D-20261119-10: with the
-- era's anti-pollution laws and the pollution control step of 1970)
M.YEAR_FROM = 1970

-- A clean copy's availability: its era's window, from YEAR_FROM at the
-- earliest. The build menu shows a template while yearFrom <= year <
-- yearTo (0 = no bound; construction.tl), so a window that ends by
-- YEAR_FROM becomes { YEAR_FROM, YEAR_FROM }: never shown. conAv: the
-- .con's own availability, which the menu falls back to field by field
-- (construction_react_util.tl).
function M.availability(av, conAv)
	av = type(av) == "table" and av or {}
	conAv = type(conAv) == "table" and conAv or {}
	local from = tonumber(av.yearFrom) or tonumber(conAv.yearFrom) or 0
	local to = tonumber(av.yearTo) or tonumber(conAv.yearTo) or 0
	if from < M.YEAR_FROM then from = M.YEAR_FROM end
	if to ~= 0 and to < from then to = from end
	return { yearFrom = from, yearTo = to }
end

-- "road" / "tram" / "rail" / "water" for a vanilla depot's .con (or a mod's
-- replacement under the same name), nil for anything else. Anchored at the
-- end, so road_depot_v2.con is left alone.
function M.kindOf(fileName)
	if type(fileName) ~= "string" then return nil end
	local kind, rest = fileName:match("([%a]+)_depot%.con(.*)$")
	if not kind or (rest ~= "" and rest ~= ".lua") then return nil end
	local before = fileName:sub(1, #fileName - #rest - #(kind .. "_depot.con"))
	if before ~= "" and not before:find("[/:]$") then return nil end
	for _, k in ipairs(M.KINDS) do
		if k == kind then return kind end
	end
	return nil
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
M.deepCopy = deepCopy

-- texts: { value, tooltip } (already translated)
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
	-- a list of params; vanilla's tram depot gives its template one param
	-- table instead of a list (the catenary param, which its .con lists
	-- again where it counts), so that one is replaced by the list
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

-- Adds the clean templates and points updateScript at the wrapper. factors:
-- { emissions = 0.3, maintenance = 3 }. Returns kind, original ref and the
-- number of clean templates added, or nil (and a reason) when the .con is not one
-- of ours or cannot take them. Run again on the same table (another load,
-- another mod), it rebuilds the clean templates from the standard ones and
-- refreshes the factors.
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
	for _, t in ipairs(standard) do list[#list + 1] = M.cleanTemplate(t, kind, factors, texts, data.availability) end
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

return M
