-- The read-only readout of the company's records for the remote probe's
-- eval (D-20261130-15; how to call it: docs/extra_editions_ingame.md):
-- nothing is written and no event is sent, so it also works in a player's
-- game. Everything comes from the game script's saved state, where the
-- workers put what they found (company_look.lua).
--
--   readout() -> { speed, service (the two records; speed with from, to
--     where the two stations are known), marks, runs (the
--     trains followed toward a milestone), editions (the keys with an
--     edition, in their order), seen (the events and editions closed),
--     look = { at, trains, candidates, read (trains read in that look),
--     limit, looks, lastMs, meanMs, maxMs (these two with the writing back),
--     since (the game time the figures were set to zero) }, rated, why (why the state
--     could not be read) }
local company = require "hummer_age_of_mobility::/features/aom_window/company.lua"
local look = require "hummer_age_of_mobility::/features/aom_window/company_look.lua"
local statsReadout = require "hummer_age_of_mobility::/features/aom_window/stats_readout.lua"

local M = {}

function M.readout()
	local st, why = statsReadout.root()
	local own = st and type(st.f) == "table" and st.f.aom_window or nil
	own = type(own) == "table" and own or {}
	local c = company.clean(own.company)
	local editions = {}
	for i, e in ipairs(company.editions(c, true)) do editions[i] = e.key end
	local figures = c.look
	if figures then figures.us, figures.limit = nil, look.PER_LOOK end
	return { speed = c.speed, service = c.service, marks = c.marks, runs = c.runs, editions = editions,
		seen = own.events, look = figures, rated = c.rated, why = why }
end

return M
