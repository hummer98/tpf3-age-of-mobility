-- The read-only readout of the big events for an outside tool's eval (how to
-- call it: docs/expo_ingame.md): nothing is written and no event is sent, so
-- it also works in a player's game.
--
--   readout()                      every kind, by its id
--   readout({ stations = false })  without going through the stations
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local logic = require "hummer_age_of_mobility::/features/expo/logic.lua"
local placing = require "hummer_age_of_mobility::/features/expo/placing.lua"
local status = require "hummer_age_of_mobility::/features/expo/status.lua"
local world = require "hummer_age_of_mobility::/features/expo/world.lua"
local statsReadout = require "hummer_age_of_mobility::/features/aom_window/stats_readout.lua"

local M = {}

-- the hall as status.lua wants it. For the row of the AoM window too
function M.live(k, rec, stations)
	local live = { levelName = world.levelName }
	if not rec or not rec.town or rec.phase == "offer" then return live end
	local hall = world.hallFor(k, rec)
	live.hall = hall
	if not hall then return live end
	live.progress = world.progress(k, hall.con)
	-- (every station of the map: only where a stop there still matters)
	if stations ~= false and (rec.phase == "prep" or rec.phase == "open") then live.stop = world.stopNear(k, hall.con) end
	return live
end

-- the arrivals' handling (expo.lua newCost); usPerPerson: without the writes
local function cost(c)
	if type(c) ~= "table" or not logic.finite(c.events) then return nil end
	local people, writeUs = c.people, c.writeUs or 0
	return { events = c.events, people = people, maxPeople = c.maxPeople, peoplePerEvent = c.events > 0 and people / c.events or nil,
		usPerPerson = people > 0 and (c.us - writeUs) / people or nil, writes = c.writes, writeMs = writeUs / 1000,
		totalMs = c.us / 1000, maxMs = c.maxUs / 1000 }
end

-- Where the visitors stop, when none come in: arrivals of anybody have been
-- seen (events, people), some of them at the hall (found), and it was
-- written so long ago. written false: the events' side has written nothing
-- since the opening
local function arrivals(rec)
	if rec.phase ~= "open" and rec.phase ~= "closed" then return nil end
	local c, now = type(rec.cost) == "table" and rec.cost or {}, engine.gameTime()
	return { written = logic.finite(c.at), secondsAgo = now and logic.finite(c.at) and (now - c.at) / 1000 or nil,
		events = c.events or 0, people = c.people or 0, found = c.found or 0, visitors = rec.visitors }
end

function M.readout(opts)
	local root, why = statsReadout.root()
	local slice = root and type(root.f) == "table" and root.f.expo or nil
	if type(slice) ~= "table" then return { why = why or "nothing saved: the feature has not run in this game" } end
	local stations = not (type(opts) == "table" and opts.stations == false)
	-- windows: the offers' (expo.lua), by kind
	local out = { proposal = placing.lastProposal(), windows = perf.shared().expoWindows }
	for _, k in ipairs(kinds.LIST) do
		local rec = logic.clean(type(slice.kinds) == "table" and slice.kinds[k.id] or nil)
		if rec then
			local live = M.live(k, rec, stations)
			local e = { saved = rec, status = status.of(k, rec, live), hall = live.hall, progress = live.progress, stop = live.stop,
				halls = world.halls(k), wants = logic.wants(rec), cost = cost(rec.cost), arrivals = arrivals(rec), offerAt = logic.ym(rec.offerAt) }
			if live.hall then e.places = world.placesNow(live.hall.con) end
			if rec.town then
				local xp = world.experience(rec.town)
				e.town = { experience = xp, level = world.level(xp), reputation = world.reputation(rec.town), falls = world.falls(rec.town) }
			end
			out[k.id] = e
		end
	end
	return out
end

return M
