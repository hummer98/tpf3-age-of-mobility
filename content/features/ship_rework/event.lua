-- The container event's year (ship rework stage 2): the 1966 window
-- (aom_window/events.lua) opens from a feature's saved slice, and the ship
-- rework had none. This keeps the game year in ship_rework's slice so the
-- window can tell 1966 has come, the way express_fare's th.year opens the
-- super express. ship_rework.lua hands M.gameScript on as its F.gameScript;
-- M.introduced is the window's test. Plain data and the year call, no
-- other state.
--
-- Once per save is aom_window's (its s.events mark), not this slice's: the
-- slice only says which year the game is in. Off: ship_rework's switch;
-- the slice is emptied (onDisable), so no window, and switched on again it
-- reads the year afresh. A game started after 1966 gets the window at the
-- first update, as the super express does in a game started after 1981.
-- New games only (D-20261121-03, D-20261122-09).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"

local M = {}

-- the year the container yard and the Tora come (spec stage 2, ch. 4):
-- the ship table's yard row (ship_rework/table.lua), so the window, the
-- yard and the Tora keep one year
M.YEAR = tbl.YARD.yearFrom

-- the year is looked at once per this much game time (ms): a year lasts
-- minutes of game time, so the window is at most this late
M.CHECK_EVERY_MS = 2000

local function readable(t) return type(t) == "table" end

-- The window's test on ship_rework's slice s: the game is in M.YEAR or
-- later. nil, an empty slice (never looked, or switched off) or an odd one
-- is false.
function M.introduced(s)
	if not readable(s) then return false end
	local y = tonumber(s.year)
	return y ~= nil and y >= M.YEAR
end

local function year()
	if not (api and api.engine and api.engine.util and api.engine.util.getYear) then return nil end
	local ok, y = pcall(api.engine.util.getYear)
	y = ok and tonumber(y) or nil
	return y and math.floor(y) or nil
end

-- per worker, only to space the looks: the game time this worker last
-- looked at (a load that turns the clock back looks at once). No year is
-- cached: the slice is read at every look (a small table, every
-- CHECK_EVERY_MS), so a slice emptied by another worker's onDisable, or a
-- save loaded in this Lua state, gets its year at this worker's next look
local lastLook = nil

M.gameScript = {
	-- year: the game year last seen (M.introduced reads it). Nothing else
	stateVersion = 1,
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		if now ~= nil and lastLook ~= nil and now >= lastLook and now - lastLook < M.CHECK_EVERY_MS then return end
		lastLook = now
		local y = year()
		if not y then return end
		local s = ctx.state:get()
		-- nothing written here would be kept: look again next time
		if ctx.state:broken() then return end
		if tonumber(s.year) ~= y then
			s.year = y
			ctx.state:set(s)
		end
	end,
	-- the year goes: off, the window does not open (aom_window asks the
	-- switch too); on again, the next update writes it
	onDisable = function(ctx)
		ctx.state:set({})
		lastLook = nil
	end,
}

-- for the tests: a new worker's locals
function M._resetForTests()
	lastLook = nil
end

return M
