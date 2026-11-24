-- The wait after an attraction (decision D-20261117-10: "as long as the
-- marketing campaign's"). Pure: the game time, the setting and the
-- calendar's spans come in, so the tests, the GUI's quote and the game
-- script's check compute the same wait.
--
-- Vanilla's marketing campaign (gui/construction/tools/
-- marketing_campaign_tool.script.tl) consumes a company permit
-- (game_mechanics/company/permitKeys/marketing.res.lua: cooldownInSeconds
-- = 5 * 4 * 365.25, "5 years"). The permit is the company's, not a
-- town's: game_mechanics/company/company.script.tl keeps the consumed
-- permits per company (consumedPermits[permitKey] = timestamps of game
-- time) and frees one once gameTime passes timestamp + cooldown * 1000;
-- so in a game with one player it is one wait for the whole map. There is
-- one campaign only (the tool's customParam "Small"; the medium and large
-- icons in gui/entity_window/icons are not used by any tool). The same
-- here: one wait for the whole map, from the last attraction that was
-- built, x the setting (0 = none). A failed or refused attraction (no
-- place, no money, nothing built) does not start it, as vanilla only
-- consumes the permit when the campaign goes.
--
-- The text: vanilla's disabled tool says "Cooldown: {remainingTime}"
-- (game_mechanics/company/company_util.tl getConstructionDisableReason),
-- the time as scripts/util.tl formatDurationWithCurrentCalenderSpeed
-- writes it without rounding: years, months and days of the current
-- calendar speed ("4 Years 11 Months 3 Days"), the parts that are 0 left
-- out. M.format does the same with the feature's own words. Two
-- differences on purpose: a stopped calendar (millisPerDay 0) is written
-- in the default speed's years and months, not as vanilla's
-- formatGameTime clock, and a wait under a day is written ("less than a
-- day") where vanilla writes nothing.
-- The attraction tool asks for the wait as the mouse moves over the map
-- (a quote kept half a second) and on every click; the menu's item text
-- gives the wait's length only.
local M = {}

-- vanilla's marketing permit cooldown, game seconds
M.VANILLA_SECONDS = 5 * 4 * 365.25

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the wait in game-time ms for a setting (the factor; nil = x1, below 0
-- or unreadable = x1, 0 = none)
function M.length(factor)
	factor = num(factor)
	if factor == nil or factor < 0 then factor = 1 end
	return math.floor(M.VANILLA_SECONDS * 1000 * factor + 0.5)
end

-- ms left of the wait: at = game time of the last attraction built (nil
-- in a save from before the wait, or none built yet), now = game time.
-- 0 when there is no wait; an unreadable now waits nothing (it cannot be
-- told, and the money check and the place still decide)
function M.remaining(at, now, factor)
	at, now = num(at), num(now)
	if at == nil or now == nil then return 0 end
	local left = at + M.length(factor) - now
	if left <= 0 then return 0 end
	-- a game time before the record (a save edited or the clock reset):
	-- no more than the whole wait
	return math.min(left, M.length(factor))
end

-- the share of the wait gone, 0..1 (vanilla's elapsedCooldownFraction)
function M.elapsed(left, factor)
	local len = M.length(factor)
	if len <= 0 then return 1 end
	return 1 - (num(left) or 0) / len
end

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

-- "4 Years 11 Months 3 Days" from ms: w = { year = {one, many}, month =
-- {...}, day = {...}, less } with {1} for the number; the parts that are 0
-- left out; less (vanilla's "less than a month" kind) when all are 0
function M.format(ms, spans, w)
	ms = math.max(0, num(ms) or 0)
	local function part(n, pair)
		if n == 0 or type(pair) ~= "table" then return nil end
		return (tostring(n == 1 and pair[1] or pair[2]):gsub("{1}", tostring(n)))
	end
	local years = math.floor(ms / spans.year)
	local rest = math.fmod(ms, spans.year)
	local months = math.floor(rest / spans.month)
	rest = math.fmod(rest, spans.month)
	local days = math.floor(rest / spans.day)
	local out = {}
	-- one at a time: a list of the three would end at the first nil
	local y, m, d = part(years, w.year), part(months, w.month), part(days, w.day)
	if y then out[#out + 1] = y end
	if m then out[#out + 1] = m end
	if d then out[#out + 1] = d end
	if #out == 0 then return w.less or "" end
	return table.concat(out, " ")
end

-- "Cooldown: 4 Years 11 Months 3 Days": M.format in vanilla's line for a
-- waiting tool, with the feature's labels t (cooldown, dur_year ...)
function M.text(ms, spans, t)
	t = t or {}
	local d = M.format(ms, spans, {
		year = { t.dur_year, t.dur_years }, month = { t.dur_month, t.dur_months }, day = { t.dur_day, t.dur_days }, less = t.dur_less,
	})
	return (tostring(t.cooldown or "{1}"):gsub("{1}", function() return d end))
end

return M
