-- The read-only readout of the heritage train for the remote probe's eval
-- (D-20261130-15; how to call it: docs/heritage_train_ingame.md): nothing
-- is written and no event is sent, so it also works in a player's game.
--
--   readout()                   everything
--   readout({ trains = false }) without reading the trains
--
-- What it returns is in the docs.
local logic = require "hummer_age_of_mobility::/features/heritage_train/logic.lua"
local petition = require "hummer_age_of_mobility::/features/heritage_train/petition.lua"
local placing = require "hummer_age_of_mobility::/features/heritage_train/placing.lua"
local recovery = require "hummer_age_of_mobility::/features/heritage_train/display/recovery.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local world = require "hummer_age_of_mobility::/features/heritage_train/world.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local statsReadout = require "hummer_age_of_mobility::/features/aom_window/stats_readout.lua"

local M = {}

-- every railway vehicle as it is now: why is what the next look would say
-- (nil: the month would count)
local function trains(s)
	local out = {}
	for i, id in ipairs(world.trains() or {}) do
		local e = logic.find(s.next, id) or logic.find(s.months, id)
		local months = e and e.months or nil
		local t = world.train(id)
		local _, why = logic.month(e, t)
		out[i] = { id = id, months = months, why = why, line = t and t.line or nil }
	end
	return out
end

-- the display: what the game script keeps of it beside what stands on the
-- map now, and the last proposal the GUI script saw
local function place(s)
	local out = { due = logic.display(s), proposal = placing.lastProposal(), displays = {} }
	for i, id in ipairs(placing.displays() or {}) do
		local vehicles = placing.built(id)
		out.displays[i] = { id = id, vehicles = vehicles, noVehicles = vehicles == nil, town = recovery.town(id) }
	end
	local b = s.built
	if type(b) == "table" then
		out.entity, out.last, out.sent, out.now = b.entity, b.last, b.sent, recovery.look(b.entity) or "unreadable"
	end
	return out
end

-- the petition's window as the GUI script last heard of it (open; what it
-- was last given to show, while it is open), whether a press waits to be
-- done, how many were refused, whether the town's reputation can fall as
-- each side reads it (gui: nil until the window was first read for; game:
-- what the window tells), and the row of the AoM window's era tab
local function window(s)
	local w = perf.shared().heritageWindow
	w = type(w) == "table" and w or {}
	local open = w.open == true
	return { open = open, shown = open and w.shown or nil, asked = s.ask, refused = s.refusals,
		falls = { gui = w.falls, game = s.falls }, row = petition.row(s, text.language()) }
end

function M.readout(opts)
	local root, why = statsReadout.root()
	local s = root and type(root.f) == "table" and root.f.heritage_train or nil
	if type(s) ~= "table" then return { why = why or "nothing saved: the feature has not run in this game" } end
	local out = { phase = s.phase, month = s.month, waits = s.waits, waitsFrom = s.waitsFrom, given = s.given }
	local f = type(s.look) == "table" and s.look or {}
	if tonumber(f.n) and f.n > 0 then
		out.look = { n = f.n, meanMs = f.us / f.n / 1000, maxMs = f.maxUs / 1000, lastMs = f.lastUs / 1000 }
	end
	if type(s.train) == "table" then
		local h = {}
		for k, v in pairs(s.train) do h[k] = v end
		if s.phase == "named" then h.now = logic.fate(s.train, world.train(h.id)) or "unreadable" end
		h.parts = logic.parts(h.parts)
		h.years = logic.years(h)
		out.train = h
	end
	out.place = place(s)
	out.window = window(s)
	if s.phase == "watch" then
		out.left = s.todo and #logic.take(s.todo, math.huge) or 0
		if not (type(opts) == "table" and opts.trains == false) then out.trains = trains(s) end
	end
	return out
end

return M
