-- The read-only readout of the AoM window's pictures (values_view.lua) for
-- the remote probe's eval (D-20261130-15; how to call it:
-- docs/aom_window_values_ingame.md): nothing is written, no event is sent,
-- so it also works in a player's game.
--
--   readout()                    what the window's last snapshot said
--                                (nil before it was first opened) and the
--                                game's values it is made from, read now
--   readout({ source = false })  only the first
local M = {}

M.KEY = "__hummer_aom_values"
-- AoM's game script as the engine names it (as stats_readout.lua)
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"

-- one table per Lua state on the string library table (as stats_live.lua's):
-- the eval may run in another environment of the GUI's Lua state, with its
-- own copy of this module
local function shared()
	local ok, t = pcall(function()
		if type(string[M.KEY]) ~= "table" then string[M.KEY] = {} end
		return string[M.KEY]
	end)
	return ok and type(t) == "table" and t or {}
end

-- shown: values_view.shown of a snapshot the window took; at: the
-- application time
function M.setShown(shown, at)
	local s = shared()
	s.shown, s.shownAt = shown, at
end

-- the towns as the window reads them, and the saved slices it reads
local function source()
	local out = { towns = require("hummer_age_of_mobility::/features/aom_window/live.lua").rows() }
	local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.AOM_GS)
	local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
	local st = c.state
	if type(st) ~= "table" then st = c.state_native:asTable() end
	local f = type(st.f) == "table" and st.f or {}
	local u = type(f.industry_unlock) == "table" and f.industry_unlock or nil
	out.unlock = u and { height = u.height, done = u.done, month = u.month, next = u.next, allDone = u.allDone } or nil
	out.speed = type(f.passenger_speed_xp) == "table" and f.passenger_speed_xp.hist or nil
	out.prosperity = type(f.prosperity_xp) == "table" and f.prosperity_xp.towns or nil
	out.inflation = require("hummer_age_of_mobility::/core/price_index.lua").currentRates()
	return out
end

-- { shown = { index, unlock, towns, trips } (each nil when its tab lacks it),
--   shownAt, source, why (the source could not be read) }
function M.readout(arg)
	local s = shared()
	local out = { shown = s.shown, shownAt = s.shownAt }
	if type(arg) == "table" and arg.source == false then return out end
	local ok, r = pcall(source)
	if ok then out.source = r else out.why = tostring(r) end
	return out
end

return M
