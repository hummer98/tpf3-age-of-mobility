-- updateScript of the vanilla maintenance buildings while clean_maintenance
-- is on (clean_maintenance/logic.lua patchCon puts it there): runs the
-- original updateFn with its own params, then scales the result for the
-- clean type (a clean template's param, or the build option of the
-- versions before). Loaded by the engine through its fileName reference, so the
-- feature's options are not here: the factors travel in the updateScript
-- params, fixed when the .con was loaded.
--
-- Self-contained on purpose (no require of this mod's modules): it runs in
-- the Lua states that build constructions, and every maintenance building -
-- standard ones and those already in a save too - goes through it, so one
-- failing require would break them all. Nothing in this mod has required
-- its own modules from such a state yet; requiring the vanilla script is
-- what Drive-in Warehouses (mod.io 6432550) did there before 1.4. The
-- constants must match logic.lua (the tests check it).
local PARAM_KEY = "hummer_aom_clean_maint_item"
local LEGACY_PARAM_KEY = "hummer_aom_maint_type"
local LEGACY_CLEAN = 2
local MARKER = "hummer_aom_clean_maint"

local function copy(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end

-- A clean template adds PARAM_KEY; its one value may arrive as 0 or 1, so
-- any value marks a clean building. A building that an older version
-- built as the clean option keeps that option's param: 1-based (vanilla
-- param_util: catenary defaultIndex = 2 is "Yes"), 2 = clean; nil, 0 (no
-- button pressed yet) and 1 are the standard type. It stays clean.
local function isClean(params)
	return type(params) == "table" and (params[PARAM_KEY] ~= nil or params[LEGACY_PARAM_KEY] == LEGACY_CLEAN)
end

-- Scales an updateFn result in place for the clean type: every emission
-- level of every subconstruction (noise and pollution; radius untouched)
-- and result.maintenanceCost. The build cost stays vanilla. The metadata
-- tables are copied, not changed: the original may share them.
local function apply(result, params, factors)
	if type(result) ~= "table" or not isClean(params) or type(factors) ~= "table" then return result end
	local e = tonumber(factors.emissions) or 1
	local m = tonumber(factors.maintenance) or 1
	for _, sub in ipairs(type(result.subconstructions) == "table" and result.subconstructions or {}) do
		local levels = type(sub) == "table" and type(sub.metadata) == "table" and sub.metadata.emissions
		if type(levels) == "table" then
			local scaled = {}
			for i, lv in ipairs(levels) do
				if type(lv) == "table" then
					lv = copy(lv)
					if type(lv.noise) == "number" then lv.noise = lv.noise * e end
					if type(lv.pollution) == "number" then lv.pollution = lv.pollution * e end
				end
				scaled[i] = lv
			end
			sub.metadata = copy(sub.metadata)
			sub.metadata.emissions = scaled
		end
	end
	if type(result.maintenanceCost) == "number" then
		result.maintenanceCost = result.maintenanceCost * m
	end
	return result
end

-- "<path>.script@fn" -> the function. util.useFn needs loaderHelper, which
-- is not there while constructions are built (Drive-in Warehouses found
-- that out), so the file is required. A script file defines the global
-- data(); data is predeclared by the game and assigning to an existing
-- global is allowed while creating one is not, so it is restored and never
-- set to nil. A file this Lua state required before hands back its cached
-- value without running again, so that entry is dropped and the file read
-- once more. Cached per Lua state (may be rebuilt any time).
local loaded = {}

local function requireOnce(path)
	local saved = data
	if saved ~= nil then data = false end
	local ok, mod = pcall(require, path)
	local dataFn = data
	if saved ~= nil then data = saved end
	if not ok then error("cannot load " .. path .. ": " .. tostring(mod), 0) end
	if type(mod) ~= "table" and type(dataFn) == "function" then mod = dataFn() end
	return mod
end

local function loadFunction(ref)
	local fn = loaded[ref]
	if fn then return fn end
	local path, name = tostring(ref):match("^(.-)@(.+)$")
	if not path then error("not a script reference: " .. tostring(ref), 0) end
	path = path .. ".lua"
	local mod = requireOnce(path)
	if type(mod) ~= "table" and type(package) == "table" and type(package.loaded) == "table" then
		package.loaded[path] = nil
		mod = requireOnce(path)
	end
	fn = type(mod) == "table" and mod[name] or nil
	if type(fn) ~= "function" then error(tostring(ref) .. " not found", 0) end
	loaded[ref] = fn
	return fn
end

local function updateFn(captureParams, params, ...)
	local cfg = type(captureParams) == "table" and captureParams[MARKER] or nil
	if type(cfg) ~= "table" then
		error("[AgeOfMobility] clean_maintenance: updateScript params without " .. MARKER, 0)
	end
	local ok, original = pcall(loadFunction, cfg.original)
	if not ok then
		error("[AgeOfMobility] clean_maintenance: the original updateFn " .. tostring(cfg.original) ..
			" could not be loaded (switch clean_maintenance off to build maintenance buildings): " .. tostring(original), 0)
	end
	local result = original(cfg.originalParams or {}, params, ...)
	return apply(result, params, cfg)
end

function data()
	return {
		updateFn = updateFn,
		-- for the tests
		lib = {
			PARAM_KEY = PARAM_KEY, LEGACY_PARAM_KEY = LEGACY_PARAM_KEY, LEGACY_CLEAN = LEGACY_CLEAN, MARKER = MARKER,
			isClean = isClean, apply = apply, loadFunction = loadFunction,
			reset = function() loaded = {} end,
		},
	}
end
