local core = require "hummer_age_of_mobility::/core/core.lua"

local function say(msg)
	local f = log and log.message or print
	f("[AgeOfMobility] " .. msg)
end

-- The modifier side keeps the core it first required for the whole app
-- session (a reload does not refresh it; mechanics probe, 2026-11-15), so
-- after an update the old core can lack a new function or behave the old
-- way, and so can every feature file and the index. This file is read
-- fresh, so it holds the build id of the files it was generated with
-- (tools/generate.lua; a hash, never edited by hand).
local BUILD = "f1b068b5"

-- everything this file calls in the core
local NEEDED = { "loadFeatures", "options", "modParamsFrom", "loadConfigDict", "installModifiers", "runPreRun", "runPostRun", "describe" }

local function staleCore()
	local missing = {}
	for _, name in ipairs(NEEDED) do
		if type(core[name]) ~= "function" then missing[#missing + 1] = name end
	end
	if core.BUILD ~= BUILD then
		missing[#missing + 1] = "build " .. tostring(core.BUILD) .. " (want " .. BUILD .. ")"
	end
	return missing
end

-- The load-time result for the game script and the GUI (other Lua states,
-- which start with the new files and would otherwise only see their own
-- "running ... =on"): core/aom_load_marker.res, read by core/load_marker.lua.
-- Written here and not through the core, which may be the stale one. In
-- postRunFn only: genericRep from runFn froze the simulation (2026-11-15).
-- The load's runFn and postRunFn run in the same long-lived Lua states, so
-- a stale runFn comes with a stale postRunFn.
local MARKER = "hummer_age_of_mobility::/core/aom_load_marker.res"
local MARKER_NEEDLE = "aom_load_marker.res"

local function findMarker(rep)
	local ok, id = pcall(function() return rep.find(MARKER) end)
	if ok and type(id) == "number" and id >= 0 then return id end
	-- getName may spell it differently from what find takes (core/res.lua)
	local found
	pcall(function()
		local ids = rep.getAllOfType("game_script_config", true)
		for i = 1, #ids do
			local okN, n = pcall(rep.getName, ids[i])
			if okN and n ~= nil and tostring(n):find(MARKER_NEEDLE, 1, true) then found = ids[i] break end
		end
	end)
	return found
end

local function writeMarker(status, failed)
	local rep = api and api.res and api.res.genericRep
	if rep == nil then return end
	local ok, err = pcall(function()
		local id = findMarker(rep)
		if id == nil then error("not found", 0) end
		-- the load's measured times (core/perf.lua), for the GUI and the telemetry
		local perf = nil
		if status == "applied" and type(core.perfLoadReport) == "function" then
			local okP, r = pcall(core.perfLoadReport)
			if okP and type(r) == "table" then perf = r end
		end
		rep.get(id):setData({
			status = status, build = BUILD, core = tostring(core.BUILD), failed = failed or 0, perf = perf,
			-- one id per load: the game script reports each load once
			stamp = string.format("%d-%d", os.time(), math.random(1, 1000000000)),
		})
	end)
	if not ok then say("load marker not written (" .. tostring(err) .. "): the game script cannot tell whether load-time features applied") end
end

-- nil when the core is stale (logged once per call site)
local function prepare(where, second, third)
	local missing = staleCore()
	if #missing > 0 then
		-- nothing patched rather than half the features on an old core
		say("core is from before the last update (" .. table.concat(missing, ", ") ..
			"): restart the game. Nothing applied at " .. where .. ".")
		if where == "postRunFn" then writeMarker("stale") end
		return nil
	end
	local r = core.loadFeatures()
	for _, e in ipairs(r.errors) do say("feature skipped: " .. e) end
	return r.list, core.options(r.list, core.modParamsFrom(second, third))
end

-- preRunFn's arguments: base declares (captureParams, configDict,
-- allModParams, baseConfig), Timetables 6037864 (configDict, allModParams,
-- baseConfig). So they are told apart by what they hold: the base config
-- has the fields base's preRunFn fills, the params table is keyed by mod
-- id (base's settings under "", this mod's under its id).
local CONFIG_FIELDS = { "treeCostYearMultipliers", "costs", "advancedOptions" }

local function readable(t, k)
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

local function preRunArgs(...)
	local args = { ... }
	local baseConfig, allParams
	for i = 4, 1, -1 do
		local a = args[i]
		if baseConfig == nil and (type(a) == "table" or type(a) == "userdata") then
			for _, k in ipairs(CONFIG_FIELDS) do
				if readable(a, k) ~= nil then baseConfig = a break end
			end
		end
		if allParams == nil and type(a) == "table" and (type(a[""]) == "table" or type(a[core.MOD_ID]) == "table") then allParams = a end
	end
	return baseConfig, allParams
end

function data()
	return {
		-- the base config can only be written here (core/dispatch.lua
		-- runPreRun); quiet unless something failed
		preRunFn = function(...)
			local baseConfig, allParams = preRunArgs(...)
			-- without the params every feature would run on its defaults,
			-- also one the player switched off
			if allParams == nil or baseConfig == nil then
				say("preRunFn: no " .. (allParams == nil and "mod params" or "base config") .. " among the arguments, nothing applied at preRunFn")
				return
			end
			local features, opts = prepare("preRunFn", allParams, nil)
			if not features then return end
			local _, failed = core.runPreRun(features, opts, baseConfig, allParams and allParams[""] or {})
			for _, e in ipairs(failed) do say("preRunFn failed: " .. e) end
		end,
		runFn = function(_captureParams, second, third)
			local features, opts = prepare("runFn", second, third)
			if not features then return end
			say("running v" .. tostring(core.VERSION) .. " (build " .. BUILD .. "): " .. core.describe(features, opts))
			-- the config dict (nameList, climate) for features that decide at
			-- load what the game script decides later (ctx.configDict)
			local load = { configDict = core.loadConfigDict(second, third) }
			local n, failed = core.installModifiers(features, opts, addModifier, load)
			for _, e in ipairs(failed) do say("addModifier failed: " .. e) end
			if n > 0 then say(n .. " modifier kind(s) added") end
		end,
		-- config rewrites (config_util, genericRep) go here, never in runFn:
		-- from runFn they froze the simulation (2026-11-15)
		postRunFn = function(_captureParams, second, third)
			-- before the features and whatever they are set to: a heritage
			-- train's display in a save needs its models. Caught here, not in
			-- there: after an update that file may be an old one too
			local ok, err = pcall(function()
				require("hummer_age_of_mobility::/features/heritage_train/display/variants.lua").run()
			end)
			if not ok then say("heritage train display models not ready: " .. tostring(err)) end
			local features, opts = prepare("postRunFn", second, third)
			if not features then return end
			local _, failed = core.runPostRun(features, opts, { configDict = core.loadConfigDict(second, third) })
			for _, e in ipairs(failed) do say("postRunFn failed: " .. e) end
			writeMarker("applied", #failed)
		end,
	}
end
