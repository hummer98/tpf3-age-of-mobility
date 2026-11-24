-- Wraps the vanilla emissions game script (emissions.gs: updateScript
-- emissions.script@update, handleEventScript emissions.script@handleEvent).
-- At load, the loadGameScript modifier points updateScript at
-- emissions.script.lua of this feature (M.patch); that update calls the
-- vanilla one with a state whose get() answers the mod's factors instead
-- of the vanilla greenify records (M.update). handleEvent stays vanilla:
-- MakeGreen still writes its record, the update just never sees it.
-- No base file is overwritten, so a game update to emissions.script.tl is
-- picked up as it is (docs/emission_factors_ingame.md: what to compare).
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local test = require "hummer_age_of_mobility::/features/emission_factors/test_setting.lua"

local M = {}

M.ID = "emission_factors"

-- the base game script, as the modifier's fileName ends (any prefix: the
-- engine's form of the name is not pinned down, a mod's replacement under
-- the same path is meant too)
M.GS_PATH = "game_mechanics/emission/emissions.gs"
-- emissions.gs.lua's updateScript, made absolute
M.VANILLA_DIR = "::/game_mechanics/emission/"
M.VANILLA_UPDATE = M.VANILLA_DIR .. "emissions.script@update"
-- our update, content/features/emission_factors/emissions.script.lua
M.OWN_UPDATE = "hummer_age_of_mobility::/features/emission_factors/emissions.script@update"
-- the same module loaded directly: the .tl file ends in `return ret`
-- (the table with update), used when util.useFn cannot resolve the ref
M.VANILLA_MODULE = M.VANILLA_DIR .. "emissions.script.tl"
-- a worker that could not load the vanilla update tries again this often
-- (seconds): util.useFn logs an error of its own on every failed call
M.RETRY_S = 60

-- a worker rebuilds the mod's ecoLevels at most this often (seconds,
-- os.time): each build copies the mod's whole saved table out of the
-- GAME_SCRIPT component, and the vanilla update runs every tick. A factor
-- changed in game shows within this time.
M.REFRESH_S = 10

-- a log line when the mod hands the update more industries than this
-- (each one costs a revision read per refresh)
M.MANY_FACTORS = 1000

function M.isEmissionsGs(fileName)
	if type(fileName) ~= "string" then return false end
	local name = fileName:gsub("\\", "/")
	local s, e = name:find(M.GS_PATH, 1, true)
	if not s then return false end
	-- a whole path segment: "xgame_mechanics/..." is another file
	local before = name:sub(s - 1, s - 1)
	if before ~= "" and before ~= "/" and before ~= ":" then return false end
	local rest = name:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- The loadGameScript step: updateScript -> ours. Returns the script and
-- what happened: "wrapped", "again" (ours already), "foreign" (another mod
-- replaced the vanilla update: left alone, as wrapping it would drop that
-- mod's update) or nil (not the emissions script).
-- No params are added: no base .gs passes any to its update, and whether
-- the engine accepts them there is unknown; the update we wrap is always
-- the vanilla one (M.VANILLA_UPDATE).
function M.patch(fileName, script)
	if type(script) ~= "table" or not M.isEmissionsGs(fileName) then return script, nil end
	local us = type(script.updateScript) == "table" and script.updateScript or {}
	local ref = us.fileName
	if ref == M.OWN_UPDATE then return script, "again" end
	if ref ~= nil and ref ~= "emissions.script@update" and ref ~= M.VANILLA_UPDATE then
		return script, "foreign", ref
	end
	us.fileName = M.OWN_UPDATE
	script.updateScript = us
	return script, "wrapped"
end

------------------------------------------------------------------------
-- the game script side (emissions.script.lua's update)
------------------------------------------------------------------------

-- Per worker, all of it rebuildable (update runs in whichever worker the
-- engine picks): resolved functions, options, the last view and the
-- warnings already given.
local cache = {}

-- tests and a new load start clean
function M.reset()
	cache = {}
end

local function warnOnce(key, msg)
	cache.warned = cache.warned or {}
	if cache.warned[key] then return end
	cache.warned[key] = true
	logs.say(M.ID .. ": WARNING " .. msg)
end

-- util.useFn is how the base resolves "file@fn" (scripts/util.tl);
-- useFnImpl: tests inject one
M.useFnImpl = nil

-- The vanilla update, resolved once per worker. A failure is kept for
-- RETRY_S seconds: util.useFn logs its own error on every failed call, and
-- the update runs every tick.
local function resolve()
	if cache.fn then return cache.fn end
	local now = os.time()
	if cache.failedAt and now - cache.failedAt < M.RETRY_S then return nil end
	local errs = {}
	local ok, res = pcall(function()
		local useFn = M.useFnImpl
		if not useFn then useFn = ug_require("::/scripts/util.tl").useFn end
		return useFn(M.VANILLA_UPDATE)
	end)
	if ok and type(res) == "function" then
		cache.fn = res
		return res
	end
	errs[#errs + 1] = "useFn: " .. (ok and "not a function" or tostring(res))
	local ok2, mod = pcall(function()
		local req = M.requireImpl or ug_require
		return req(M.VANILLA_MODULE)
	end)
	if ok2 and type(mod) == "table" and type(mod.update) == "function" then
		cache.fn = mod.update
		return mod.update
	end
	errs[#errs + 1] = "ug_require: " .. (ok2 and "no update" or tostring(mod))
	cache.failedAt = now
	warnOnce("resolve", "cannot load the vanilla emissions update " .. M.VANILLA_UPDATE .. " (" ..
		table.concat(errs, "; ") .. "): emissions are not updated in this Lua state; retried every " .. M.RETRY_S .. " s")
	return nil
end

-- the feature's options (enabled, test_factor, test digits) and whether
-- the development test tools are on (the test setting's other switch);
-- params only change with a load, so one successful read per worker
function M.options()
	if cache.opts then return cache.opts, cache.dev end
	local f = require "hummer_age_of_mobility::/features/emission_factors.lua"
	local dev = require "hummer_age_of_mobility::/features/dev_tests.lua"
	local ok, all = pcall(api.engine.config.getModParams)
	if not ok or type(all) ~= "table" then
		-- unreadable (right after a load): the defaults, not cached. Passing
		-- the real state instead would send greenified industries to x0.2
		-- and back. The wrapper is only installed when the feature is on.
		warnOnce("params", "mod params unreadable: defaults until they can be read")
		return registry.options({ f }, {})[M.ID], false
	end
	local o = registry.options({ f, dev }, all[registry.MOD_ID])
	cache.opts, cache.dev = o[M.ID], o[dev.id].enabled == true
	return cache.opts, cache.dev
end

local function perLevel()
	if cache.perLevel then return cache.perLevel end
	local ok, cfg = pcall(ug_require, "::/game_mechanics/emission/emission_config.tl")
	local r = ok and type(cfg) == "table" and tonumber(cfg.emissionReductionPerEcoLevel) or nil
	if r == nil or r <= 0 then r = factors.REDUCTION_PER_LEVEL end
	cache.perLevel = r
	return r
end
M.perLevel = perLevel

-- The industries and factors the mod hands the update: every feature's
-- factors (factors.combine over the mod's saved table) and the test
-- setting (dev: the development test tools on). Returns the map and nil,
-- or nil and why the table could not be read.
function M.collect(opts, dev)
	local extra = test.factors(opts, dev)
	-- nothing can be there: skip the copy of the mod's saved table (and the
	-- read of another game script's state from this worker)
	if #factors.SOURCES == 0 and next(extra) == nil then return {}, nil end
	local root, why = factors.readScriptState(factors.AOM_GS)
	local map = factors.combine(root, extra)
	return map, root == nil and why or nil
end

local function buildView(opts, dev)
	local map, why = M.collect(opts, dev)
	if why then
		-- no factors this time; greenify is still ignored
		warnOnce("aom state", "cannot read the mod's saved data (" .. tostring(why) .. "): factors left out in this Lua state until it can")
	end
	local levels = factors.ecoLevels(map, perLevel())
	local n = 0
	for _ in pairs(levels) do n = n + 1 end
	if n > M.MANY_FACTORS and not cache.manyLogged then
		cache.manyLogged = true
		logs.over(M.ID .. ": industries with a factor", n, M.MANY_FACTORS, "each costs a revision read every " .. M.REFRESH_S .. " s per Lua state")
	end
	return factors.view(levels)
end

local function currentView(opts, dev)
	local now = os.time()
	if cache.view == nil or cache.viewAt == nil or now - cache.viewAt >= M.REFRESH_S then
		cache.view = buildView(opts, dev)
		cache.viewAt = now
	end
	return cache.view
end

-- The update the engine calls. Switched off (or paused: vanilla returns
-- before it reads the state when dt is 0), the vanilla update gets the
-- real state: greenified industries stay green.
function M.update(userParams, state, dt)
	local fn = resolve()
	if not fn then return nil end
	local opts, dev = M.options()
	if dt == 0 or not opts.enabled then return fn(userParams, state, dt) end
	return fn(userParams, factors.proxy(state, currentView(opts, dev)), dt)
end

return M
