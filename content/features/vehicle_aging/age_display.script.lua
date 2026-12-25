-- The GUI side of age_display.lua (age_display.res.lua): vanilla's
-- vehicle_util is read here, inside the guard, so a base without it (or
-- without the function) leaves the ages as vanilla shows them, with one
-- line in the log. No recipe of our own is registered.
local display = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"
local partsReader = require "hummer_age_of_mobility::/features/vehicle_aging/parts.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local FEATURE = "vehicle_aging"
-- AoM's game script as the engine names it (vehicle_aging/readout.lua)
local AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"

local function say(line)
	local f = log and log.message or print
	f(line)
end

-- the switch from the settings, as the core reads them; nil when the
-- params or AoM's entry in them cannot be read (getModParams was missing
-- in a react state once, 2026-11-18, and readable in a replacement's hook
-- another time, 2026-12-09: TF3ナレッジ gui.md)
local function fromParams()
	local okP, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okP and type(all) == "table" and all[registry.MOD_ID] or nil
	-- an empty entry is not the player's settings: read as the defaults it
	-- would switch the feature on in a game where it may be off
	if type(raw) ~= "table" or next(raw) == nil then return nil end
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	if not okF or type(f) ~= "table" then return nil end
	local okO, opts = pcall(registry.options, { f }, raw)
	if not okO or type(opts) ~= "table" or type(opts[f.id]) ~= "table" then return nil end
	return opts[f.id].enabled == true
end

-- the second way: the game script's record of its switches in AoM's saved
-- state (read as readout.lua reads it); nil when not there
local function fromGameState()
	local ok, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(AOM_GS)
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		local t = c.state
		if type(t) ~= "table" then
			local n = c.state_native
			t = n ~= nil and n:asTable() or nil
		end
		return t
	end)
	if not ok then return nil end
	return display.onFromGameState(st)
end

-- on, and where it was read ("params", "saved state"); nil when neither
-- can tell (then prepare wraps with the switch open and the wrapped
-- function calls this again later: age_display.lua RETRY_CALLS)
local function readEnabled()
	local on = fromParams()
	if on ~= nil then return on, "params" end
	on = fromGameState()
	if on ~= nil then return on, "saved state" end
	return nil
end

local function prepare(_replacementApi)
	local ok, err = pcall(function()
		local util = ug_require "::/gui/line_vehicle_mgmt/vehicle_util.tl"
		local on, source = readEnabled()
		display.install({
			util = util,
			enabled = on,
			source = source,
			readEnabled = readEnabled,
			parts = partsReader.new(),
			model = model,
		}, say)
	end)
	if not ok then say(display.PREFIX .. "vanilla's vehicle ages left as vanilla's: " .. tostring(err)) end
end

function data()
	return { prepare = prepare }
end
