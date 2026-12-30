-- The price index and the wage index: how much a unit of money and a
-- crew's pay are worth against the mod's base year (decisions
-- D-20261115-41, D-20261116-08/09). They scale every amount of money the
-- mod sets or changes (D-20261115-41: the whole income, not one feature's),
-- so they live in the core and not in a feature: a fare feature switched
-- off must not take the index away from the others.
--
-- price: fares, freight income, building cost and upkeep, track / road /
--   signal upkeep, vehicle running and maintenance costs (the running
--   costs written into the models, the maintenance following them:
--   D-20261124-05), the catalogue
--   prices of vehicles (D-20261116-54: bought at indexed prices) and the
--   builds of tracks, roads, bridges, tunnels and level crossings
--   (D-20261116-55: the difference billed after each build).
--   1.5% a year, about x6 from 1900 to 2020: vanilla's year cost table for
--   buildings ends on 6.0 in 2020, and a real-world x30 would push
--   everything far beyond vanilla's balance (the design notes,
--   ch. 9, kept outside the mod).
-- wage: the fixed cost of a crew per vehicle (2.5% a year: real wages
--   outgrew prices by 1-2% a year). Faster than prices, so a small vehicle
--   that paid its way in 1900 stops paying later, and big vehicles, long
--   trains and full loads pay off.
-- Both rates are provisional and tuned in a test game (D-20261116-09).
--
-- One value per calendar year, compounded: (1 + rate)^(year - 1900), 1
-- before 1900. Not smooth within the year, because the engine's own year
-- table for buildings (baseConfig.treeCostYearMultipliers through
-- getCostMultiplierForYear) is a step per entry (1934 charged the 1920
-- entry, verified in game 2026-11-15); with one entry per year from this
-- index, a station's upkeep, a ride and a monthly bill of the same year all
-- use the same number, and a month's bill has one index to show.
--
-- The price_index feature switches both on; while it is off (or not in the
-- index) both are 1. M.source is the price index the money features read
-- (the tests replace it); M.value never hands out a value that breaks a
-- price.
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.FEATURE_ID = "price_index"
M.BASE_YEAR = 1900
M.PRICE_GROWTH = 0.015
M.WAGE_GROWTH = 0.025
-- The last year the indices grow in: later years keep that year's values.
-- nil (the default): no cap. A ready switch for option A of the late-game
-- economy (cap the indices around 2020), to be set only if the 1900 test
-- game shows the late economy too heavy (decision 2026-11-16: measure
-- with C first, then A if needed). Caps both indices and so all
-- the money they scale: fares and freight income (M.value, city_flat_fare),
-- the monthly bill and crew cost, and through yearTable the buildings'
-- year table.
M.CAP_YEAR = nil

-- Vanilla's gameplay setting "Inflation" (advancedOptions.inflationFactor;
-- base mod.script / difficulty_util: levels 1..5 = none, low, normal,
-- high, very high; normal is the Medium preset). Vanilla feeds it into the
-- company-rank fare cut, which rank_fare_off sets to 1, so the setting was
-- free; AoM reads it as the speed of both indices (D-20261115-72,
-- D-20261117-05: both by the same factor, the player told so in the
-- texts, since vanilla's settings screen cannot be changed from a mod).
-- While rank_fare_off is off, vanilla still applies it to the rank cut as
-- well, so it acts twice (told in rank_fare_off's text).
M.SETTING_KEY = "advancedOptions.inflationFactor"
M.NORMAL_LEVEL = 3

-- The factor on both yearly rates per level, with vanilla's labels (base.mo
-- inflationFactor\004None ...: ja なし / 低い / 普通 / 高い / とても高い).
-- Five levels in vanilla's order, from no inflation up:
--   none 0: vanilla's own text for it is "prices do not change", so
--     neither index grows (both stay 1).
--   low 0.5: half the standard, halfway between none and normal.
--   normal 1: the standard rates (unchanged).
--   high 1.2, very high 1.4: smaller steps above normal, because the
--     rates compound for 146 years to 2046 and the wage index outgrows
--     the price index more with every step. In 2046 (price / wage / wage
--     over price): normal 8.8 / 36.8 / 4.2, high 13.5 / 74.9 / 5.5, very
--     high 20.8 / 151.8 / 7.3; at 1.6 and 2 (vanilla's own spacing of
--     the rank cut, 0-10-25-40-50%) the wage index reached 307 and 1241
--     and a crew cost 10 to 17 times its 1900 worth in fares, against 4
--     at normal. Very high keeps that under twice
--     normal's. Low: 3.0 / 6.1 / 2.1. The rates stay tidy too (0.75%,
--     1.8%, 2.1% for prices).
-- Provisional like the rates (D-20261116-09).
M.LEVELS = {
	{ factor = 0, ja = "なし", en = "None" },
	{ factor = 0.5, ja = "低い", en = "Low" },
	{ factor = 1, ja = "普通", en = "Normal" },
	{ factor = 1.2, ja = "高い", en = "High" },
	{ factor = 1.4, ja = "とても高い", en = "Very High" },
}

-- The inflation setting's level (1..5) from a params table keyed by mod id
-- (allModParams of preRunFn, api.engine.config.getModParams()); base's
-- settings are under "". nil when it cannot be read.
function M.level(allParams)
	if type(allParams) ~= "table" then return nil end
	local base = allParams[""]
	if type(base) ~= "table" then return nil end
	local v = tonumber(base[M.SETTING_KEY])
	if not v or v ~= math.floor(v) or v < 1 or v > #M.LEVELS then return nil end
	return v
end

-- The yearly growth of each index for a setting level: the standard rates
-- x the level's factor, the same factor on both (D-20261117-05). A level
-- that is nil or not one of M.LEVELS (unreadable) counts as normal: the
-- game must not lose its inflation because a setting could not be read.
-- level is handed back as read (nil when unreadable) so a log and the
-- texts can show it; factor is what was used.
function M.rates(level)
	local l = M.LEVELS[level]
	local f = l and l.factor or M.LEVELS[M.NORMAL_LEVEL].factor
	return { price = M.PRICE_GROWTH * f, wage = M.WAGE_GROWTH * f, level = l and level or nil, factor = f }
end

-- A rate as the player reads it: percent, at most two decimals, no
-- trailing zeros ("1.5%", "0.75%", "0%"), in lang (nil: the logs').
function M.percent(rate, lang)
	return number.percent(number.short(100 * (tonumber(rate) or 0), 2, lang), lang)
end

-- What AoM does with vanilla's setting, in the player's words
-- (D-20261117-05). Shown nowhere now: price_index's tooltip had it last and
-- has shorter lines of its own (D-20261229-01), as the AoM window and the
-- mod.io page have theirs. Kept with its translations. The setting's name
-- as vanilla's screen shows it (base.mo: tab ゲームプレイ設定 / Gameplay
-- Settings, group 経済 / Economy, ja インフレ, en Inflation). Vanilla's
-- difficulty presets set it (difficulty_util: easy low, medium normal, hard
-- high, very hard very high), so most players pick it through the
-- difficulty.
M.EXPLAIN = {
	ja = "AoM ではバニラのゲームプレイ設定「インフレ」（「経済」の欄。難易度を選ぶと、それに合わせて決まります）を、物価と賃金の上がる速さとして使います（バニラのランクによる運賃の減額は AoM が止めています）。",
	en = "AoM uses vanilla's gameplay setting \"Inflation\" (under Economy; choosing a difficulty sets it too) as the speed at which prices and wages rise (AoM stops vanilla's rank-based fare cut).",
}

-- The indices are worked out from 1900 each time, with no memory of the
-- years played: a level changed when a save is loaded replaces them at
-- once with what that level gives from 1900. Shown nowhere: a change
-- mid-game is not told to the player (D-20261126-16).
M.CHANGE_NOTE = {
	ja = "指数は毎回1900年から計算するので、セーブの途中で設定を変えると、物価と賃金はその設定で1900年から上がってきた値にすぐ置き換わります。",
	en = "The indices are worked out from 1900, so changing the level in a running save replaces prices and wages at once with what that level gives from 1900.",
}

-- The run-time texts of the core's index (not in strings.json: the core
-- has no F.strings), read through core/text.lua under id "core" so a
-- translation file can give them in any language. {1} the level's name,
-- {2} / {3} the yearly growth of prices / wages.
M.TEXT = {
	level = { ja = "「{1}」（物価 年{2}、賃金 年{3}）", en = "\"{1}\" (prices {2} a year, wages {3} a year)" },
	unread = { ja = "（設定が読めないので「普通」として扱っています）", en = " (the setting could not be read, taken as \"Normal\")" },
	-- every level in the list of M.levelsText, and the list around them
	levels_item = { ja = "「{1}」物価 年{2}・賃金 年{3}", en = "{1} {2} / {3}" },
	levels_sep = { ja = "、", en = ", " },
	levels_all = { ja = "{1}", en = "{1} (prices / wages a year)" },
}

-- s, the core's run-time text key, in lang
local function tr(key, t, lang)
	return text.runtime("core", "price_" .. key, t, lang)
end

-- a level's name (M.LEVELS[i]) in lang
local function levelName(i, lang)
	local l = M.LEVELS[i]
	return tr("level_name_" .. i, { ja = l.ja, en = l.en }, lang)
end
M.levelName = levelName

-- M.EXPLAIN in lang
function M.explain(lang)
	return tr("explain", M.EXPLAIN, lang)
end

-- M.CHANGE_NOTE in lang
function M.changeNote(lang)
	return tr("change_note", M.CHANGE_NOTE, lang)
end

-- One level as "普通（物価 年1.5%、賃金 年2.5%）" / "Normal (prices 1.5% a
-- year, wages 2.5% a year)"; level nil or unknown: normal, said so.
-- lang: one of core/l10n.lua's languages (en for anything else).
function M.levelText(level, lang)
	local r = M.rates(level)
	local s = text.fill(tr("level", M.TEXT.level, lang), levelName(r.level or M.NORMAL_LEVEL, lang), M.percent(r.price, lang), M.percent(r.wage, lang))
	if not r.level then s = s .. tr("unread", M.TEXT.unread, lang) end
	return s
end

-- Every level in order, "「なし」物価 年0%・賃金 年0%、…" style. Shown
-- nowhere now: price_index's tooltip lists the levels a line each, its
-- numbers held to M.rates by price_index_test.lua (D-20261229-01).
function M.levelsText(lang)
	local parts = {}
	for i in ipairs(M.LEVELS) do
		local r = M.rates(i)
		parts[#parts + 1] = text.fill(tr("levels_item", M.TEXT.levels_item, lang), levelName(i, lang), M.percent(r.price, lang), M.percent(r.wage, lang))
	end
	return text.fill(tr("levels_all", M.TEXT.levels_all, lang), table.concat(parts, tr("levels_sep", M.TEXT.levels_sep, lang)))
end

-- the texts above as { key = { ja, en } } under id "core" (registry
-- runtimeKey), for tools/generate.lua's catalogue of run-time texts
function M.runtimeStrings()
	local out = {}
	for k, t in pairs(M.TEXT) do out["price_" .. k] = t end
	for i, l in ipairs(M.LEVELS) do out["price_level_name_" .. i] = { ja = l.ja, en = l.en } end
	out.price_explain, out.price_change_note = M.EXPLAIN, M.CHANGE_NOTE
	return out
end

local function compound(rate, year)
	year = tonumber(year)
	if not year or year ~= year then return 1 end
	year = math.floor(year)
	local cap = tonumber(M.CAP_YEAR)
	if cap and year > cap then year = math.floor(cap) end
	if year <= M.BASE_YEAR then return 1 end
	return (1 + rate) ^ (year - M.BASE_YEAR)
end

function M.priceAt(year, rates)
	return compound((rates or M.rates()).price, year)
end

function M.wageAt(year, rates)
	return compound((rates or M.rates()).wage, year)
end

-- The price index year by year, from..to (default 1850..2150), for
-- baseConfig.treeCostYearMultipliers: getCostMultiplierForYear takes the
-- last entry at or before the year, so one entry per year makes it this
-- index (before 1900: 1; after the last year: the last value).
M.TABLE_FROM = 1850
M.TABLE_TO = 2150
function M.yearTable(rates, from, to)
	local out = {}
	for y = from or M.TABLE_FROM, to or M.TABLE_TO do out[y] = M.priceAt(y, rates) end
	return out
end

-- The calendar year of the running game, nil when it cannot be read (load
-- time has no api.engine: price probe, 2026-11-16).
function M.year()
	if not (api and api.engine and api.engine.util and api.engine.util.getYear) then return nil end
	local ok, y = pcall(api.engine.util.getYear)
	return ok and tonumber(y) or nil
end

-- The rates of the running game, the setting read once per Lua state, and
-- only kept once the level itself could be read (the params may not be
-- ready at first, or come without base's settings): a normal kept from an
-- unread setting would leave fares and bills at normal while preRunFn's
-- building table, read from baseParams, has the real level. A cache any
-- worker may rebuild.
local cachedRates = nil
function M.currentRates()
	if cachedRates then return cachedRates end
	local all = nil
	if api and api.engine and api.engine.config and api.engine.config.getModParams then
		local ok, r = pcall(api.engine.config.getModParams)
		if ok then all = r end
	end
	if type(all) ~= "table" then return M.rates(nil) end
	local r = M.rates(M.level(all))
	if r.level then cachedRates = r end
	return r
end

function M._resetForTests() cachedRates = nil end

local function on(ctx)
	if type(ctx) ~= "table" or type(ctx.isOn) ~= "function" then return false end
	local ok, v = pcall(ctx.isOn, M.FEATURE_ID)
	return ok and v == true
end

-- ctx: the calling hook's ctx. Without one nobody can tell whether the
-- feature is on, so 1. The tests replace it.
function M.source(ctx)
	if not on(ctx) then return 1 end
	local y = M.year()
	if not y then return 1 end
	return M.priceAt(y, M.currentRates())
end

-- The wage index, read like M.source.
function M.wage(ctx)
	if not on(ctx) then return 1 end
	local y = M.year()
	if not y then return 1 end
	return M.wageAt(y, M.currentRates())
end

-- The crew's factor by carrier (D-20261216-09, the player's "A": buses and
-- trucks pay less; D-20261216-17 set three steps: buses and trucks x0.4,
-- trams x0.7, the rest x1; D-20261116-08's "per vehicle, whatever its
-- size" kept). A bus or a truck carries a driver, a train or a ship a crew
-- of several, so one amount for every vehicle weighed hardest on the small
-- road vehicles; a tram sits between (the player: heavier than a bus,
-- lighter than a train). The carriers are price_index/bill.lua's CARRIERS
-- (TRAM is its own, though the finance table books it under ROAD; anything
-- on ROAD, a trolleybus too, is x0.4). One table here, in the core,
-- because the bill, the statistics tab and transit_subsidy all read this
-- file already and none of them owns the others. The values are to be
-- tuned in test play, not fixed; no setting for them. The texts that name
-- them (price_index's tooltip and description, the economy tab, mod.io,
-- the summary) are checked against this table by a unit test.
M.CREW_FACTOR = { ROAD = 0.4, TRAM = 0.7 }

-- A carrier's crew factor: 1 for a carrier not in the table, nil, or
-- anything that is not a carrier's name.
function M.crewFactor(carrier)
	local f = type(carrier) == "string" and tonumber(M.CREW_FACTOR[carrier]) or nil
	return f or 1
end

-- One vehicle's crew a year in today's money: the setting's amount
-- (base-year money) x the wage index x the carrier's factor. Every place
-- that shows or bills the crew works it out here, so the amounts agree.
-- nil when the amount or the index is not a number.
function M.crewYear(fixedYear, wage, carrier)
	fixedYear, wage = tonumber(fixedYear), tonumber(wage)
	if not fixedYear or not wage then return nil end
	return fixedYear * wage * M.crewFactor(carrier)
end

-- The index, never anything that would break a price: a source that fails
-- or answers something other than a positive finite number gives 1.
function M.value(ctx)
	local ok, v = pcall(M.source, ctx)
	v = ok and tonumber(v) or nil
	if not v or v ~= v or v <= 0 or v == math.huge then return 1 end
	return v
end

return M
