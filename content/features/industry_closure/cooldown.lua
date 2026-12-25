-- Vanilla's marketing campaign's wait, and the calendar's spans. The flat
-- wait between attractions (D-20261117-10) is gone (D-20261128-07,
-- pace.lua); its 5 default years stay as the next attraction's time
-- limit (pace.CAP_MS = M.MS).
--
-- Vanilla's marketing campaign (gui/construction/tools/
-- marketing_campaign_tool.script.tl) consumes a company permit
-- (game_mechanics/company/permitKeys/marketing.res.lua: cooldownInSeconds
-- = 5 * 4 * 365.25, "5 years").
-- The spans (M.spans) turn a wait into the current calendar's days (the
-- dialog's "30-45 days", job.shownDays).
local M = {}

-- vanilla's marketing permit cooldown, game seconds
M.VANILLA_SECONDS = 5 * 4 * 365.25

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the wait in game-time ms: 5 default-calendar years
M.MS = math.floor(M.VANILLA_SECONDS * 1000 + 0.5)

-- the calendar's spans in ms: year, month, day. mpd = the current
-- millisPerDay (GAME_SPEED), yearOf / monthOf = api.util.getYearDuration /
-- getMonthDuration, defaultYear = api.util.getDefaultYearDuration(); any
-- of them may be missing (the defaults then: 365.25 days a year, 12 months)
function M.spans(mpd, yearOf, monthOf, defaultYear)
	mpd = num(mpd)
	local year, month
	if mpd and mpd > 0 then
		if yearOf then local ok, v = pcall(yearOf, mpd); year = ok and num(v) or nil end
		if monthOf then local ok, v = pcall(monthOf, mpd); month = ok and num(v) or nil end
		year = year and year > 0 and year or mpd * 365.25
	else
		year = num(defaultYear)
		if not year or year <= 0 then year = 4000 * 365.25 end
		mpd = year / 365.25
	end
	month = month and month > 0 and month or year / 12
	return { year = year, month = month, day = mpd }
end

return M
