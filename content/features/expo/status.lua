-- What the papers and the AoM window's row have to tell of an event, as
-- plain values: made of its saved record and of the hall as it stands. No
-- text in here, and no game call.
local logic = require "hummer_age_of_mobility::/features/expo/logic.lua"

local M = {}

-- live: { hall (world.hall; false: none, nil: could not be read), progress
-- (world.progress), stop (world.stopNear), levelName (world.levelName) }.
-- Returns
--   stage      the record's phase
--   town, townName
--   answerBy   { y, m } the last month to answer in (offer)
--   opens, closes  { y, m }
--   hall       { state = "none" / "building" / "complete" / "unreadable",
--              percent (building) }                         (prep, open)
--   noStop     true: a hall stands without a stop at its entrance (prep, open)
--   visitors, experience                                     (open, closed)
--   levels     { from, to }, the levels' names (the numbers when they
--              cannot be had), only when they differ         (closed)
--   closed     { y, m } the month it closed in               (closed)
--   removed    the hall was taken away while it was open     (closed)
--   reputation { from, to }, only when it was taken          (cancelled)
function M.of(k, rec, live)
	if not rec then return nil end
	live = live or {}
	local p = rec.phase
	local s = { stage = p, town = rec.town, townName = rec.townName, opens = logic.ym(rec.opensAt), closes = logic.ym(rec.closesAt) }
	if p == "offer" then s.answerBy = logic.ym(rec.offered + k.tuning.answerMonths - 1) end
	if p == "prep" or p == "open" then
		local h = live.hall
		if h == false then
			s.hall = { state = "none" }
		elseif not h or h.level == nil then
			s.hall = { state = "unreadable" }
		elseif h.complete then
			s.hall = { state = "complete" }
		else
			s.hall = { state = "building", percent = live.progress and math.floor(live.progress.share * 100) or nil }
		end
		s.noStop = h and live.stop == false or nil
	end
	if p == "open" or p == "closed" then
		s.visitors, s.experience = rec.visitors, rec.xp
	end
	if p == "closed" then
		s.closed = logic.ym(rec.closed)
		local name = live.levelName or function() return nil end
		local from, to = rec.levelFrom, rec.levelTo
		if from and to then
			local a, b = name(from), name(to)
			if a and b then from, to = a, b end
			if from ~= to then s.levels = { from = from, to = to } end
		end
		s.removed = rec.how == "removed" or nil
	end
	if p == "cancelled" and rec.fell then s.reputation = { from = rec.fell.from, to = rec.fell.to } end
	return s
end

return M
