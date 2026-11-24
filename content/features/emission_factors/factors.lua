-- The mod's per-industry pollution factors and the state the vanilla
-- emissions update is handed in their place (emission_factors.lua).
-- Pure functions apart from M.ecoLevels (revisions) and the readers at the
-- end; the wrapper (wrap.lua) and the feature's monthly line share them.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- emission_config.tl's emissionReductionPerEcoLevel (build 40444): the
-- vanilla update turns a level into ecoFactor = max(0, 1 - level * this)
M.REDUCTION_PER_LEVEL = 0.8

-- emission_legacy_util.currentVersion (build 40444); the update does not
-- read it, it is there so the view looks like a migrated state
M.STATE_VERSION = 2

-- a factor this close to 1 is 1: no entry, the vanilla ecoFactor of an
-- industry nobody greenified
M.EPS = 1e-6

-- Where a feature keeps its factors: a table under this key in its own
-- slice, { [tostring(industry)] = f }. Every feature's table is read and
-- multiplied (M.combine), so a future industry upgrade (pollution control,
-- picked in the industry window) writes its own slice and never another
-- feature's. A feature that is switched off clears its table in onDisable:
-- the reader does not know which features are on.
M.KEY = "emissionFactors"

-- the features that write such a table (their ids). While it is empty and
-- the test setting is off, the wrapper does not read the saved table at
-- all. An industry upgrade adds its id here: industry_upgrades (pollution
-- control, its factor while the measure consumes its cargo).
M.SOURCES = { "industry_upgrades" }

local function isOne(f)
	return math.abs(f - 1) <= M.EPS
end

-- The entry point for industry upgrades: sets industry's factor in a feature's own
-- slice (the caller saves it with ctx.state:set). f = 1 or nil removes the
-- entry; a negative or non-number f is refused (false). Returns true when
-- the slice changed.
function M.set(slice, industry, f)
	if type(slice) ~= "table" or industry == nil then return false end
	local key = tostring(industry)
	if f ~= nil and (type(f) ~= "number" or f ~= f or f < 0) then return false end
	local t = type(slice[M.KEY]) == "table" and slice[M.KEY] or {}
	slice[M.KEY] = t
	local new = (f ~= nil and not isOne(f)) and f or nil
	if t[key] == new then return false end
	t[key] = new
	return true
end

function M.get(slice, industry)
	local t = type(slice) == "table" and slice[M.KEY]
	local f = type(t) == "table" and tonumber(t[tostring(industry)]) or nil
	return f or 1
end

-- The factors of the features in sources (default M.SOURCES) in the mod's
-- saved table (root.f, see core/state.lua), multiplied per industry:
-- { [industry number] = f }, factors of 1 left out. extra: { [industry] = f }
-- on top (the test setting). Bad entries (no number key, negative f) are
-- skipped.
function M.combine(root, extra, sources)
	local out = {}
	local function mul(key, f)
		local e, x = tonumber(key), tonumber(f)
		if e == nil or x == nil or x ~= x or x < 0 then return end
		out[e] = (out[e] or 1) * x
	end
	local fs = type(root) == "table" and type(root.f) == "table" and root.f or {}
	for _, id in ipairs(sources or M.SOURCES) do
		local slice = fs[id]
		local t = type(slice) == "table" and slice[M.KEY]
		if type(t) == "table" then
			for key, f in pairs(t) do mul(key, f) end
		end
	end
	for key, f in pairs(type(extra) == "table" and extra or {}) do mul(key, f) end
	for e, f in pairs(out) do
		if isOne(f) then out[e] = nil end
	end
	return out
end

-- The vanilla eco level that gives ecoFactor = f: 1 - level * R = f.
-- f > 1 gives a negative level, which the vanilla formula turns into a
-- factor above 1 (its max(0, ...) only cuts below 0).
function M.level(f, perLevel)
	local r = tonumber(perLevel)
	if r == nil or r <= 0 then r = M.REDUCTION_PER_LEVEL end
	return (1 - f) / r
end

-- vanilla's ecoFactor for a level: how the update reads what we hand it
function M.ecoFactor(level, perLevel)
	local r = tonumber(perLevel)
	if r == nil or r <= 0 then r = M.REDUCTION_PER_LEVEL end
	return math.max(0, 1 - level * r)
end

-- entity_util.makeEntityAndRevision (build 40444), here so that the wrapper
-- needs no base module; nil when the entity is gone or unreadable. The
-- update compares entity and revision.num[1] (entity_util.entityEquals).
function M.entityAndRevision(entity)
	if not engine.exists(entity) then return nil end
	local ok, r = pcall(function()
		local rev = api.engine.getRevision(entity)
		return { entity = entity, revision = { num = { rev.num[1], rev.num[2], rev.num[3] } } }
	end)
	return ok and r or nil
end

-- ecoLevels as the vanilla update reads them, for the factors in map
-- ({ [industry] = f }): { [industry] = { entityAndRevision, level } }.
-- Engine calls (revisions) happen here, never inside the update's
-- forEachEntityWithComponent walk, where state:get() is called. Returns
-- the table and how many industries of map were gone.
function M.ecoLevels(map, perLevel)
	local out, gone = {}, 0
	for e, f in pairs(type(map) == "table" and map or {}) do
		local er = M.entityAndRevision(e)
		if er then
			out[e] = { er, M.level(f, perLevel) }
		else
			gone = gone + 1
		end
	end
	return out, gone
end

-- What the vanilla update gets from state:get(): only the mod's levels.
-- The vanilla greenify records (the real state's ecoLevels) are left out,
-- so a greenified industry emits as before it was greenified.
function M.view(ecoLevels)
	return { ecoLevels = ecoLevels or {}, version = M.STATE_VERSION }
end

-- The state handed to the vanilla update in place of the real one: get()
-- answers the view (the same table every call, no engine call: the update
-- calls it inside an entity walk), everything else (set,
-- hasEventSubscriptions, subscribeToEvent, ...) goes to the real state with
-- the real state as self.
function M.proxy(real, view)
	local methods = {}
	return setmetatable({}, {
		__index = function(_, k)
			if k == "get" then return function() return view end end
			local m = methods[k]
			if m then return m end
			local v = real[k]
			if type(v) ~= "function" then return v end
			m = function(_self, ...) return v(real, ...) end
			methods[k] = m
			return m
		end,
	})
end

------------------------------------------------------------------------
-- readers of saved game script states (the GAME_SCRIPT component)
------------------------------------------------------------------------

-- age_of_mobility.gs.lua as the engine names it (AAT reads its own state
-- the same way: "zhenya_auto_assign_terminals::/aat.gs")
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"
-- as the base industry window and greenification display read it
M.EMISSIONS_GS = "::/game_mechanics/emission/emissions.gs"

-- a game script's saved table, or nil and why
function M.readScriptState(name)
	local ok, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(name)
		if e == nil then return nil end
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		return c and c.state or nil
	end)
	if not ok then return nil, tostring(st) end
	if type(st) ~= "table" then return nil, "no state for " .. name end
	return st
end

-- Vanilla greenify records that are in force (entity and revision still
-- match, level > 0): what the mod now ignores. ecoLevels: the real
-- emissions state's table.
function M.countGreenified(ecoLevels)
	local n = 0
	for e, rec in pairs(type(ecoLevels) == "table" and ecoLevels or {}) do
		local entity = tonumber(e)
		if entity and type(rec) == "table" and type(rec[1]) == "table" and (tonumber(rec[2]) or 0) > 0 then
			local now = M.entityAndRevision(entity)
			local was = rec[1]
			local ok, same = pcall(function()
				return now ~= nil and was.entity == now.entity and was.revision.num[1] == now.revision.num[1]
			end)
			if ok and same then n = n + 1 end
		end
	end
	return n
end

return M
