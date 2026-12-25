-- The PCC event's year and factor (D-20261130-10): the 1945 window
-- (aom_window/events.lua) opens from a feature's saved slice, so this keeps
-- the game year in vehicle_emissions' slice, the way ship_rework/event.lua
-- does for the container yard. vehicle_emissions.lua calls M.look from its
-- game script's update; M.introduced is the window's test, M.noise the
-- PCC factor the window's and the AoM window's {1} show.
--
-- Once per save is aom_window's (its s.events mark), not this slice's: the
-- slice only says which year the game is in. Off: vehicle_emissions'
-- switch (aom_window asks it, so no window; the game script does not run).
-- A game started after 1945 gets the window at the first update, as the
-- super express does in a game started after 1981.
-- New games only (D-20261121-03, D-20261122-09).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"

local M = {}

-- the year of the window: the first PCC model of the table, Pittsburgh's
-- 1643 (1945); the factor applies from the models' own years
M.YEAR = 1945

-- the year is looked at once per this much game time (ms): a year lasts
-- minutes of game time, so the window is at most this late
M.CHECK_EVERY_MS = 2000

local function readable(t) return type(t) == "table" end

-- The PCC exception's noise factor (model.lua M.EXCEPTIONS, id "pcc"), so
-- the texts follow a playtest change of the table; nil when it is not
-- there or not one number.
function M.noise(exceptions)
	for _, e in ipairs(readable(exceptions) and exceptions or model.EXCEPTIONS) do
		if readable(e) and e.id == "pcc" then
			return readable(e.mult) and type(e.mult.noise) == "number" and e.mult.noise or nil
		end
	end
	return nil
end

-- The window's test on vehicle_emissions' slice s: the game is in M.YEAR
-- or later. nil, an empty slice (never looked) or an odd one is false.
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
-- cached: the slice is read at every look, so a save loaded in this Lua
-- state gets its year at this worker's next look
local lastLook = nil

-- One look from the game script's update: the year into the slice, written
-- only when it changes (the slice's other field, warned, region_check.lua's,
-- is kept).
function M.look(ctx)
	local ok, now = pcall(engine.gameTime)
	now = ok and now or nil
	if now ~= nil and lastLook ~= nil and now >= lastLook and now - lastLook < M.CHECK_EVERY_MS then return end
	lastLook = now
	local y = year()
	if not y then return end
	local s = ctx.state:get()
	-- nothing written here would be kept: look again next time
	if ctx.state:broken() or not readable(s) then return end
	if tonumber(s.year) ~= y then
		s.year = y
		ctx.state:set(s)
	end
end

-- for the tests: a new worker's locals
function M._resetForTests()
	lastLook = nil
end

return M
