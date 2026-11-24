-- What mod.script and the game script use from the core, in one table.
-- mod.script checks these names (NEEDED there) before using any of them.
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local dispatch = require "hummer_age_of_mobility::/core/dispatch.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local M = {}

-- The version string ("0.9.0", core/version.lua, raised by tools/release.py);
-- logged at load as "[AgeOfMobility] running v0.9.0 (build ...)" by
-- mod.script, the game script and the GUI, and what a GUI page shows as the
-- mod's version (with BUILD). Stale code is caught by BUILD instead
-- (mod.script.lua): a hash of the content files that tools/generate.lua
-- writes, so a feature commit changes it without anyone touching a number.
M.VERSION = require "hummer_age_of_mobility::/core/version.lua"
M.BUILD = require "hummer_age_of_mobility::/core/build.lua"

M.MOD_ID = registry.MOD_ID
M.say = logs.say

-- { list, byId, errors } from features/index.lua
function M.loadFeatures()
	return registry.loadIndex()
end

function M.options(features, raw)
	return registry.options(features, raw)
end

M.modParamsFrom = registry.modParamsFrom
M.configDictFrom = registry.configDictFrom
M.loadConfigDict = registry.loadConfigDict
M.enabled = registry.enabled
M.installModifiers = dispatch.installModifiers
M.runPreRun = dispatch.runPreRun
M.runPostRun = dispatch.runPostRun
-- the load's modifier / preRunFn / postRunFn times for the load marker
-- (mod.script.lua; not in its NEEDED: an old core only loses this report)
M.perfLoadReport = perf.loadReport
M.perfDescribe = perf.describe

-- "id=on/off ..." for the load line
function M.describe(features, opts)
	local parts = {}
	for _, f in ipairs(features or {}) do
		parts[#parts + 1] = f.id .. "=" .. ((opts[f.id] and opts[f.id].enabled) and "on" or "off")
	end
	return #parts > 0 and table.concat(parts, " ") or "(no features)"
end

return M
