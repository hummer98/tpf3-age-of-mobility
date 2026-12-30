-- The display's second effect: the reputation of the town nearest to it
-- comes back one and a half times as fast.
--
-- Vanilla gives back a sixth in 3 x 120 s, 1/2160 a second of game time
-- (towns.script.tl), so half of that is added: 1/4320 a second. It goes as
-- an event with a positive amount, every 120 s (measured 2026-12-27: 0.500
-- against 0.333 after 720 s). During a marketing campaign vanilla's part is
-- three times as large and this one is not: 3.5 times in all.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

M.EVERY_MS = 120 * 1000
-- the most one event makes up for: the time the feature was switched off,
-- or the town could not be read, is not given back afterwards
M.MAX_MS = 2 * M.EVERY_MS
M.FULL_S = 4320

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- last: the game time (ms) of the last event, nil before the first; now: the
-- game time. Returns the new last, and the amount to send (nil: none now).
function M.step(last, now)
	if not finite(now) then return last, nil end
	if not finite(last) or now < last then return now, nil end
	local elapsed = now - last
	if elapsed < M.EVERY_MS then return last, nil end
	return now, math.min(elapsed, M.MAX_MS) / 1000 / M.FULL_S
end

-- whether a construction's file name is the display's
function M.ours(fileName)
	return fileName:find("/heritage_train/display/heritage_display", 1, true) ~= nil
end

-- What entity is now: "there" (a display), "gone" (it was removed, or its id
-- is something else's by now), nil when it cannot be told. This is the one
-- test for a removed display. By the construction component and its .con: for
-- a sold vehicle entityExists stayed true, only the component was gone
-- (measured 2026-12-27; not seen with a building yet). Reading a component of
-- a gone entity can also raise ("Invalid entity"); entityExists false then
-- tells it from a read that failed.
function M.look(entity)
	if not finite(entity) or entity < 0 then return nil end
	local ok, con = pcall(function() return api.engine.getComponent(entity, api.type.ComponentType.CONSTRUCTION) end)
	if not ok then
		local okE, exists = pcall(function() return api.engine.entityExists(entity) end)
		return okE and exists == false and "gone" or nil
	end
	if con == nil then return "gone" end
	local okN, ours = pcall(function() return M.ours(con.fileName) end)
	if not okN then return nil end
	return ours and "there" or "gone"
end

-- the town the display counts for, as vanilla finds the one for its
-- experience (landmark_util.tl); nil when there is none
function M.town(entity)
	local ok, town = pcall(function() return api.engine.system.streetConnectorSystem.getConstructionClosestTown(entity) end)
	if ok and finite(town) and town >= 0 then return town end
	return nil
end

-- For the game script's update: entity (the display), last as this gave it
-- the time before. Returns the last to keep and what happened: "sent" (with
-- the town and the amount), "gone" (the display was removed: nothing to
-- keep), nil (not yet, or something could not be read: asked again at the
-- next update, and MAX_MS keeps the wait from adding up). The town is read
-- for each event: a new one may have become the nearest.
function M.tick(entity, last)
	local newLast, amount = M.step(last, engine.gameTime())
	if not amount then return newLast, nil end
	local now = M.look(entity)
	if now == "gone" then return nil, "gone" end
	local town = now and M.town(entity)
	if not town then return last, nil end
	local ok = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "decreaseReputation", { townEntity = town, amount = amount }))
	end)
	if not ok then return last, nil end
	return newLast, "sent", town, amount
end

return M
