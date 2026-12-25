-- Pure helpers of exposure_pollution_rating: no api here, so the numbers can
-- be tested apart from the engine. (The file keeps its name from when the
-- feature rated what homes breathe; it holds the region / era table now.)
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"

local M = {}

-- The region / era factor of a town's pollution sensitivity, per region a
-- list of { from = first year, value } (latest first): how much a society
-- minds pollution, as a share of the modern level (1, the same in every
-- region). Plan A of the pollution sensitivity table (v2),
-- approved as D-20261117-03: 25 % in 1900 (vanilla's "low" difficulty, a
-- town next to a working plant still rates best), and a decade rises only
-- as far as the industry's pollution controls released up to the decade
-- before can take back, counted from 1900: an industry fitted with the
-- newest measure of an earlier decade pollutes its homes no worse than a
-- 1900 one without. Since D-20261215-01 (level 4 x0.36, not x0.35) this
-- holds but for the 1980s and 1990s: 0.70 x 0.36 = 0.252, a little over
-- 0.25; left so on purpose, the test play to show whether it matters
-- (D-20261215-01 addendum 1). Each decade's step hits every town in the same month (unlike a
-- region switch, region.TRANSITION_YEARS): the era introduction announces
-- it, which the approved table takes as enough. The region shows in when it
-- rises (Europe after the 1952 London smog, North America with the EPA in
-- 1970, Japan with the 1970 "Pollution Diet"). Per decade (from = a round
-- year); the era introductions announce each change (era_and_region
-- texts.sensitivityLines reads this table).
M.REGION_ERA_FACTOR = {
	europe = { { from = 2010, value = 1.00 }, { from = 2000, value = 0.85 }, { from = 1980, value = 0.70 }, { from = 1960, value = 0.50 }, { from = 1950, value = 0.38 }, { from = 1930, value = 0.30 }, { from = 1920, value = 0.28 }, { from = 0, value = 0.25 } },
	north_america = { { from = 2000, value = 1.00 }, { from = 1980, value = 0.70 }, { from = 1970, value = 0.50 }, { from = 1960, value = 0.38 }, { from = 1950, value = 0.35 }, { from = 1940, value = 0.33 }, { from = 1930, value = 0.30 }, { from = 1920, value = 0.28 }, { from = 0, value = 0.25 } },
	japan = { { from = 2000, value = 1.00 }, { from = 1980, value = 0.70 }, { from = 1970, value = 0.50 }, { from = 1960, value = 0.30 }, { from = 0, value = 0.25 } },
}

-- the factor of one region in a year; nil year = the earliest entry
function M.factorOf(r, year)
	local list = M.REGION_ERA_FACTOR[r] or M.REGION_ERA_FACTOR[region.DEFAULT]
	local y = tonumber(year)
	local v
	if y ~= nil then
		for _, e in ipairs(list or {}) do
			if y >= (tonumber(e.from) or 0) then v = e.value; break end
		end
	end
	if v == nil and list and #list > 0 then v = list[#list].value end
	v = tonumber(v)
	return (v and v > 0 and v < math.huge) and v or 1
end

-- The factor for era_and_region's saved slice (ctx.peek; nil = nothing
-- recorded, the default region) in a year: blended over a region switch
-- the way region.mix phases it in. Always a positive finite number.
function M.regionEraFactor(slice, year)
	local to, from, t = region.mix(slice, year)
	local a, b = M.factorOf(from, year), M.factorOf(to, year)
	local v = a + (b - a) * t
	return (v == v and v > 0 and v < math.huge) and v or 1
end

-- the engine refuses nothing, so a stray value would sit in the save: keep
-- the sensitivity within what the vanilla formula can use sensibly
M.MIN_SENSITIVITY, M.MAX_SENSITIVITY = 0.001, 1000

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
M.finite = finite

-- The sensitivity sent: difficulty x factor (region / era, default 1).
-- It replaces the difficulty value (town_util getRatingSensitivity), so
-- the difficulty is multiplied in; the rating itself is vanilla's,
-- mapClamp(areaDB + 10*log10(s), 60, 74) over the town's area
-- (D-20261118-01). nil when it cannot be computed; clamped otherwise
-- (second result: clamped or not).
function M.sensitivity(difficulty, factor)
	if factor == nil then factor = 1 end
	if not (finite(difficulty) and finite(factor)) or difficulty <= 0 or factor <= 0 then
		return nil
	end
	local raw = difficulty * factor
	if not finite(raw) then return M.MAX_SENSITIVITY, true end
	local s = math.max(M.MIN_SENSITIVITY, math.min(M.MAX_SENSITIVITY, raw))
	return s, s ~= raw
end

-- Within 0.1 dB (about 2.3 % of the sensitivity, under 0.01 of rating):
-- not worth a command (each one makes the town recompute its ratings).
-- Natural logs: the game's Lua 5.2 has no math.log10 (every town failed
-- each month after the first send, 2026-11-15).
local SAME_LN = 0.01 * math.log(10)
function M.same(a, b)
	if not (finite(a) and finite(b)) or a <= 0 or b <= 0 then return false end
	return math.abs(math.log(a) - math.log(b)) <= SAME_LN
end

return M
