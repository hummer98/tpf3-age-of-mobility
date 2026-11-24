-- The GUI's clock: seconds of application time, for the features' GUI
-- ticks and caches (a card read again every 2 s, a count kept 30 s).
--
-- Read as base's GUI reads it: api.util.getApplicationTime (the game's
-- api/tealdef/api/util.d.tl; base's gui code never asks api.gui.util). Not
-- api.gui.util: the type definitions have no util under api.gui, and a
-- feature that asked only there read nil every time, so its tick never
-- fired by time (express_fare's line card, in game 2026-11-23). Not
-- os.clock: on Linux it is the process's CPU time, of every thread, not
-- the time passed. Not a stopwatch either: the time stays the same for
-- the whole frame (core/perf.lua measures with api.type.Clock).
--
-- Where: gui.update, handleEvent and the callbacks base runs on the main
-- thread (a tool's hover or select, react.enqueueJoin). Never in a
-- recipe's body: react runs it on worker threads too, and the call there
-- crashed the game right after a load (2026-11-15). Its steps are kept
-- clear too, though only the body was seen to crash.
local M = {}

-- seconds, nil when the clock cannot be read (no api.util, or it raised)
function M.now()
	local ok, t = pcall(function() return api.util.getApplicationTime() end)
	if ok and type(t) == "number" then return t end
	return nil
end

-- A tick every `seconds` of the clock; every `frames` calls while the
-- clock cannot be read, so a card left open still reads again. Returns
-- a function, called once a frame (gui.update): true when due now, and
-- the time read (nil without a clock). By the clock it is due on the
-- first call and when the time went back (a load); by frames on the
-- frames-th call, or with opts.firstFrame on the first and every
-- frames-th after. One per GUI Lua state (a module local).
function M.ticker(seconds, frames, opts)
	local first = type(opts) == "table" and opts.firstFrame == true
	local last, count = nil, 0
	return function()
		local t = M.now()
		if t then
			if last and t >= last and t - last < seconds then return false, t end
			last = t
			return true, t
		end
		count = count + 1
		if first then return count % frames == 1, nil end
		if count < frames then return false, nil end
		count = 0
		return true, nil
	end
end

return M
