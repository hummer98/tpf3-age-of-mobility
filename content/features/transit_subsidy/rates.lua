-- The subsidy rates of transit_subsidy by region and decade, and the era
-- introduction's line for a decade where a region's rate changes. Pure Lua
-- (no api): the game script, the GUI, era_and_region's texts and the tests
-- all load it.
--
-- The rates are provisional (D-20261117-04, left to the coordinator: "the
-- subsidy is not an important factor"), loosely after the real trends:
-- Europe treats public transport as a public service and pays a large part
-- of its running costs from public money, the United States gave federal
-- operating aid from 1974 on (after the Urban Mass Transportation Act of
-- 1964), and Japan's private railways live on their fares, with public aid
-- for loss-making rural buses from 1972. The setting scales them (x0 .. x2).
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.FIRST_DECADE = 1900
-- era_and_region's texts end in the 2030s (D-20261116-68)
M.LAST_DECADE = 2030

-- { [region] = { [first decade of a rate] = share } }: a decade not listed
-- keeps the last listed rate before it; 0 before the first entry
M.TABLE = {
	europe = { [1900] = 0, [1960] = 0.10, [1970] = 0.25, [1980] = 0.40 },
	north_america = { [1900] = 0, [1970] = 0.20 },
	japan = { [1900] = 0, [1970] = 0.05 },
}

-- the region a table is read for: an unknown one (or nil) reads Europe's,
-- as era_and_region's texts borrow Europe's (texts.FALLBACK)
local function tableOf(r)
	return M.TABLE[r] or M.TABLE[region.DEFAULT]
end

-- the rate of region r in the decade of year (before the setting), 0..1
function M.rateOf(r, year)
	local y = tonumber(year)
	if not y then return 0 end
	local d = math.floor(y / 10) * 10
	local t = tableOf(r)
	local best, rate = nil, 0
	for from, v in pairs(t) do
		if from <= d and (best == nil or from > best) then best, rate = from, v end
	end
	return rate
end

-- The rate in force in year for era_and_region's saved slice (nil: the
-- default region), blended over a region switch as region.mix says (5
-- years), before the setting.
function M.rate(eraSlice, year)
	local values = {}
	for _, r in ipairs(region.REGIONS) do values[r] = M.rateOf(r, year) end
	return region.blend(eraSlice, year, values) or 0
end

------------------------------------------------------------------------
-- the era introduction's line
------------------------------------------------------------------------

M.ID = "transit_subsidy"

local function why(ja, en) return { ja = ja, en = en } end

M.LABEL = { ja = "公共交通への補助", en = "Public transport subsidy" }
-- one per decade where a region's rate changes (the tests ask for each);
-- short, the era's mood more than the history
M.REASONS = {
	europe = {
		[1960] = why("車に客を取られた路線を、自治体が支えはじめます。", "As cars take the riders, towns begin to prop up their lines."),
		[1970] = why("公共交通は公共サービスとされ、運行費を公費で賄う国が増えます。", "Public transport becomes a public service, and more countries pay its running costs from public money."),
		[1980] = why("運輸連合と公費の負担が当たり前になります。", "Transport authorities and public funding become the norm."),
	},
	north_america = {
		[1970] = why("1974年の法律で、連邦の補助が運行費にも出るようになります。", "From 1974 federal aid covers transit running costs too."),
	},
	japan = {
		[1970] = why("1972年から、赤字の地方バス路線に国と県の補助が出ます。", "From 1972 the state and prefectures support loss-making rural bus routes."),
	},
}

-- whole percent, one decimal when the share has a fraction (x0.5 of
-- Japan's 5% is 2.5%, not "3%")
local function pct(v, lang)
	return number.percent(number.short(math.floor(v * 1000 + 0.5) / 10, 1, lang), lang)
end
M.pct = pct

-- The change in decade for region at the setting's factor mult (nil: 1):
-- { from, to } (shares after mult) or nil when the rate is the decade
-- before's, or mult is 0.
function M.change(r, decade, mult)
	local d = tonumber(decade)
	if not d then return nil end
	d = math.max(M.FIRST_DECADE, math.min(M.LAST_DECADE, math.floor(d / 10) * 10))
	local k = tonumber(mult) or 1
	if k <= 0 then return nil end
	local to = M.rateOf(r, d) * k
	if d <= M.FIRST_DECADE then return nil end
	local from = M.rateOf(r, d - 10) * k
	if pct(from) == pct(to) then return nil end
	return { from = from, to = to, decade = d }
end

-- The line of a decade for region ({ ja = {lines}, en = {lines} } and
-- lang's (core/l10n.lua langsOf), empty when the rate does not
-- change): "公共交通への補助 10% → 25%： reason", the way era_and_region's
-- pollution sensitivity line reads. No space after 。 (the window wraps
-- with textAutoWrap; texts.sentences). The pieces are this feature's
-- run-time texts (M.runtimeStrings).
function M.lines(r, decade, mult, lang)
	local langs = l10n.langsOf(lang)
	local out = {}
	for _, l in ipairs(langs) do out[l] = {} end
	local c = M.change(r, decade, mult)
	if not c then return out end
	local rr = M.REASONS[r] and r or region.DEFAULT
	local own = M.REASONS[rr] or {}
	local reason = own[c.decade]
	for _, l in ipairs(langs) do
		local line = text.runtime(M.ID, "label", M.LABEL, l) .. " " .. pct(c.from, l) .. " → " .. pct(c.to, l)
		if reason then line = line .. text.punct(l, "colon") .. text.runtime(M.ID, "why_" .. rr .. "_" .. c.decade, reason, l) end
		out[l][1] = line
	end
	return out
end

-- the texts above as { key = { ja, en } } for the feature's F.runtimeStrings
function M.runtimeStrings()
	local out = { label = M.LABEL }
	for r, byDecade in pairs(M.REASONS) do
		for d, t in pairs(byDecade) do out["why_" .. r .. "_" .. d] = t end
	end
	return out
end

return M
