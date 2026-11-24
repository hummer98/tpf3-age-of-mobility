-- The load-time result as the game script and the GUI see it. After an
-- update made while the game runs, the Lua states of the load (Load Game
-- Pool) keep the old core and mod.script applies nothing at runFn and
-- postRunFn, while the states made after the load (Sim Pool, GUI) read the
-- new files and their runFn says "running ... =on" (2026-11-15: a 12-month
-- check ran without loadModel / loadEconomy / postRunFn and nobody saw it).
-- mod.script's postRunFn therefore writes what it did into
-- core/aom_load_marker.res (a generic resource, readable from every Lua
-- state) and the game script and GUI report it once per load.
--
-- The writer lives in mod.script.lua, not here: on a stale core this
-- module may be the old one or missing, and the stale case is the one that
-- must be written.
local M = {}

-- keep in step with mod.script.lua (a test checks)
M.RES = "hummer_age_of_mobility::/core/aom_load_marker.res"
M.NEEDLE = "aom_load_marker.res"
M.NOTICE_TYPE = "hummer_age_of_mobility::/core/restart_notice.script"

-- data of the marker: { status = "applied" | "stale" | "none", build =
-- mod.script's BUILD, core = the BUILD of the core that ran, failed = number
-- of postRunFn failures, stamp = id of this load }; nil + reason when it
-- cannot be read. Every engine call in a pcall.
function M.read()
	local rep = api and api.res and api.res.genericRep
	if rep == nil then return nil, "no genericRep here" end
	local res = require "hummer_age_of_mobility::/core/res.lua"
	local id = res.find(rep, M.RES, M.NEEDLE)
	if id == nil then return nil, "marker resource not found" end
	local ok, d = pcall(function() return rep.get(id).data end)
	if not ok then return nil, "marker unreadable: " .. tostring(d) end
	if type(d) ~= "table" then return nil, "marker data is " .. type(d) end
	return d
end

-- kind ("applied", "skipped", "unknown") and the text after "load-time: ".
-- build: the BUILD of the core of the Lua state that asks. "skipped" is
-- also a load that ran another build than this state's: one side of the
-- two is stale either way.
function M.verdict(m, build, reason)
	if type(m) ~= "table" then
		return "unknown", "unknown (" .. tostring(reason or "no marker") .. ")"
	end
	if m.status == "stale" then
		return "skipped", "SKIPPED (stale core " .. tostring(m.core) .. ", want " .. tostring(m.build) .. ": restart the game)"
	end
	if m.status == "applied" then
		if m.build ~= build then
			return "skipped", "SKIPPED? (the load ran build " .. tostring(m.build) .. ", this Lua state has " .. tostring(build) .. ": restart the game)"
		end
		local n = tonumber(m.failed) or 0
		-- "at postRunFn": what the marker knows is the state that ran
		-- postRunFn; a modifier run in another, stale state would not show
		return "applied", "applied at postRunFn" .. (n > 0 and (" (" .. n .. " postRunFn failed, see the load log)") or "")
	end
	return "unknown", "unknown (postRunFn left no record: mod.script failed or did not run)"
end

-- the notification's params when the load-time side did not apply. param:
-- the key UI Overhaul's notification ridge groups by (type + param), as on
-- the other AoM notices; vanilla only hands params back to the notice script
function M.noticeParams(m, build)
	return { load = type(m) == "table" and tostring(m.build) or "?", core = type(m) == "table" and tostring(m.core) or "?", here = tostring(build),
		param = "restart" }
end

return M
