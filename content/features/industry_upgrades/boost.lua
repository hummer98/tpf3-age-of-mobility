-- The output boost upgrade (増産, D-20261115-55): a vanilla booster rule
-- fitted to the industry by a rebuild, on the same base as pollution
-- control (recipe.apply adds its input stocks and rule). While the booster
-- consumes its cargo, vanilla multiplies the production by
-- (1 + boostFactor) and lifts the pollution by one step (boostFromRule);
-- the level's own pollution replaces that step (recipe.factor,
-- D-20261117-51). When the
-- cargo runs out the industry is back to its vanilla output, nothing worse
-- (D-20261115-29, -43). Money: the fitting and the upkeep only.
--
-- Only taken step by step from what the player has carried away from the
-- industry (D-20261116-69, bank.lua; storage left it, D-20261118-15): the player
-- backs the owner's growth and is not its owner, so no boost for a works
-- the moment it appears. The vanilla boosters raw industries are built
-- with (tools at a coal mine, fertilizer at a farm) are not touched and
-- have no gate (D-20261116-50: what the owner wanted from the start); this
-- boost comes on top of them and is the transport company's business, so
-- the gate and the money are the player's.
--
-- Provisional values (tuned in a test game), reasons:
--   seven levels (D-20261117-51): boost, the pollution it brings and the
--     cargo share by level are at M.STEPS. The pollution is the level's
--     whole (recipe.factor takes vanilla's booster step back out, unless
--     the industry's own booster runs), on emission_factors' factor, so
--     noise follows it too. Older saves: the param holds the level's
--     number, so a works fitted with the 3 levels of before reads as the
--     new level 1 to 3 (their boosters, 0.15 / 0.30 / 0.45 without the
--     mark, are still told apart: M.LEGACY) and gets the new level's
--     rule, cargo and upkeep at its next rebuild; the upkeep follows the
--     new level from the first month.
--   cargo a year: the level's unit x the cargo's weight by tier x the
--     production capacity (D-20261120-26 item 5, recipe.needs): the unit
--     is set so the reference group (B) asks the level's share in all
--     (vanilla's coal mine asks 52 tools a year for 320 coal, 16% of its
--     output): a real customer for the supplier. A group of lower tiers
--     asks more (D's seventh level 155% against B's 72%).
--     The capacity is the construction resource's rules (as pollution
--     control's amount), not x the industry's level: a high-level works
--     asks relatively less (docs: check the balance in a test game).
--   cargo by group (D-20261120-26, replacing D-20261117-54's and -56's
--     one list): one, one, two, two, three, three and four types, by the
--     group's list (M.STEPS); a cargo the works stocks itself is left
--     out, never replaced (no substitutes since D-20261120-26 item 3);
--     at levels 3 to 6 its share goes to the cargo left (M.REASSIGN,
--     D-20261210-12 addendum 1).
--     Four at most, so an industry of four stocks (a steel mill, a
--     refinery) still takes the seventh level within recipe.MAX_STOCKS.
--   money (D-20261116-74): the upkeep a month is 40% of the fare of the
--     extra output carried 2 km, 0.4 x capacity x boostFactor x 3.8 x
--     2000 / 12 = 253.3 x capacity x boostFactor (pollution.lua's
--     PER_CAPACITY_MONTH); the inputs a processing industry needs more of
--     are not counted (another industry's business, not every works has
--     them), nor the boost's own cargo, nor the pollution step it lifts.
--     The fitting cost is in proportion to the capacity too (the steps'
--     cost for a coal mine's 320 a year).
-- Pure data and functions: no game API.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"

local M = {}

M.ID = "boost"
M.PARAM_KEY = "hummer_aom_upg_boost"
M.NEEDS_INPUT = true
M.NEEDS_FACTORS = false
M.GATED = true
-- one level up at a time, any level down (D-20261116-69)
M.ONE_STEP = true
-- a cargo never asks less than at a lower level (recipe.needs,
-- D-20261128-04: 「前のレベルの資材は減らさない」)
M.KEEPS_LOWER = true

-- Our booster is told apart by a mark in its boostFactor: the level's
-- boost plus MARK, an odd ten-thousandth no vanilla booster has (vanilla's
-- are round: 0.5 to 1.5, industryutil), nor pollution control's 0.011 nor
-- Industry Upgrades' order booster 0.001. The levels reach +4.00 now, so a
-- range of its own (0.1..0.5 before) would take vanilla's in. Industry
-- Upgrades' booster upgrade multiplies every boostFactor: a multiplied one
-- loses the mark and is not recognised (the boost still works; the card,
-- the factor and the upkeep then miss it, as before).
M.MARK = 0.00137
-- the boostFactors of the three levels before D-20261117-51, without a
-- mark: an industry fitted then still runs one until its next rebuild
M.LEGACY = { 0.15, 0.30, 0.45 }

local cargo = pollution.cargo

-- The cargo by group (D-20261120-26, the plan's table; groups.lua tells an
-- industry's group). Each level asks what fits its name for that kind of
-- works, the same within a group (no works but its own cargo set apart):
--   A, C  levels 1-2 a building material (M.MATERIAL: the first of
--         M.MATERIALS the works does not stock itself), B planks,
--         D chemicals (the machine works make the tools and machines
--         the others are asked for)
--   3-4   the same and coal, the power of the age (no fuel with it)
--   5-6   fuel, tools and machines (D: fuel, chemicals and glass), the
--         same for every processing group, as the names are
--   7     and vehicles (D: and dyes), the lights-out factory
-- A works is never asked a cargo it stocks itself (its inputs, outputs,
-- a vanilla booster's): a building material goes on to the next
-- candidate, any other is left out, nothing in its place (a refinery's
-- fuel, a steel mill's coal: the plan's "自前"). At levels 3 to 6 the
-- others are asked its share, by their own amounts' ratio (M.REASSIGN),
-- else not more. The amount is the cargo's own, by its tier
-- (recipe.needs).
-- raw: workers and food (raw_boost.lua, U6, D-20261120-26 item 8) when
-- the construction's params say so (raw_boost.MODE_KEY); else the bridge
-- of before U6, B's lists (an older save's, until its level changes).
-- Another mod's works (not in groups.lua's table, with inputs: groups.of's
-- "inputs"): A's lists (M.OTHER), a building material at the first
-- levels as A and C, not B's fixed planks (a mod's works may well make
-- planks itself, and the material goes on to the next candidate).
-- cargo (the flat list): B's, the reference group the amounts are set by
-- (M.referenceWeight), for the readers that show one list per level.
M.MATERIAL = "building_material"
-- the lists of another mod's works (M.groupOf)
M.OTHER = "other"
-- the building materials, the first a works can take (D-20261120-26's order,
-- one for every climate: bricks temperate/dry/tropical, cement
-- subarctic, planks everywhere, then sand, chemicals last: every new map
-- makes them, for a tropical saw mill with none of the others,
-- 「開始時にある貨物から並べ直す」)
M.MATERIALS = { cargo("bricks"), cargo("cement"), cargo("planks"), cargo("sand"), cargo("chemicals") }

local MAT = M.MATERIAL
local early = { A = { MAT }, B = { cargo("planks") }, C = { MAT }, D = { cargo("chemicals") } }
local function plus(t, extra)
	local out = {}
	for g, list in pairs(t) do
		local l = {}
		for _, c in ipairs(list) do l[#l + 1] = c end
		local add = type(extra) == "table" and (extra[g] or {}) or { extra }
		for _, c in ipairs(add) do l[#l + 1] = c end
		out[g] = l
	end
	out.raw = out.B
	return out
end
local function same(list, d)
	return { A = list, B = list, C = list, D = d }
end
early.raw = early.B
local coal = plus(early, cargo("coal"))
local auto = plus(same({ cargo("fuel"), cargo("tools"), cargo("machines") }, { cargo("fuel"), cargo("chemicals"), cargo("glass") }), {})
local lightsOut = plus(auto, { A = { cargo("vehicles") }, B = { cargo("vehicles") }, C = { cargo("vehicles") }, D = { cargo("dyes") } })

-- Seven levels (D-20261117-51; provisional, tuned in a test game).
-- year: from when it can be fitted (D-20261120-26 item 6, to the levels'
-- names: coal 1920-1955, fuel from 1955; pollution control's years stay
-- as they were). boost: production x (1 + boost) while it works.
-- pollution: the industry's whole pollution then, against producing
-- without any booster (vanilla's own step for a booster included, see
-- recipe.factor). share: the yearly cargo of the reference group (B)
-- against the production capacity: vanilla's boosters ask about 16% of
-- the output for +100% (coal mine 52 tools a year for 320 coal); the even
-- levels ask at that rate (+50% 8%, +100% 16%, +150% 24%), the first of
-- each pair half its second (a new technique starts lean), and the
-- seventh three times the sixth (72% for +300%: half again vanilla's
-- rate, the endgame's price). Another group's share follows from its
-- cargo's tiers (recipe.needs: a lower tier asks more). (The shares were
-- set against D-20261117-51's boosts; D-20261210-12 raised the boosts and
-- kept them, so a level pays better than vanilla's rate, as meant;
-- level 5 sets its own amounts, shares below.)
-- aName: group A's name of a level whose B, C and D name does not fit
-- furnace works (D-20261120-26 item 7, chosen 2026-11-20 from
-- aom-text's list: 「1.A」): the first, second and fourth (the third,
-- mechanisation, fits every group). view.stepKey shows it to group A;
-- another mod's works take A's cargo but the plain names (groups.of tells
-- them B, a name that fits any works).
-- rawName: the raw industries' name of every level (chosen 2026-11-23
-- from aom-text's options, 「案A」): their boost works through more
-- workers fed with food (raw_boost.lua, U6), so the factory names do not
-- fit; the names follow the workers' housing and welfare as they grow.
-- view.stepKey shows them to group raw only, as pollution control's.
-- Keys stay where their meaning went: boost_tools on the first level,
-- boost_mech on mechanisation (3), boost_auto on automation (5); the
-- params hold the level's number, not its key (see boost.lua's notes
-- on older saves).
-- boost (D-20261210-12, replacing D-20261117-51's 0.25 .. 3.00): +33%,
-- +66%, +100%, +150%, +200%, +250%, +400%. Many small deliveries of
-- several cargos are much work, and the old boosts did not pay for it
-- (「全般的にボーナスが手間のわりにあわない」); the pollution by level stays
-- as it was (「公害はそのまま」), and the raw industries' workers boost
-- reads the same column (raw_boost.productivity: one table for both).
-- shares (D-20261210-12): a level's own yearly share of the production
-- capacity by cargo (short name) and group, in place of share / the
-- reference weight x the cargo's weight (recipe.yearly). Level 5's
-- formula gave fuel 8%, tools 2%, machines 2% (12% in all) after level
-- 4's 18.7%: the cargo asked less for more boost (「増産するのに必要資源数が
-- 減るというのはどうも違和感」). Level 5 asks fuel 12%, tools and machines
-- 6% each (24%) of every processing group but D (D's fuel, chemicals and
-- glass stay the formula's, aom-design); level 6 keeps the formula (its
-- tools and machines stay at 6% through KEEPS_LOWER, fuel 16%).
local autoShare = { fuel = 0.12, tools = 0.06, machines = 0.06 }
-- The levels at which the share of a cargo the works stocks itself goes to
-- the cargo left, by their own amounts' ratio (D-20261210-12 addendum 1,
-- 「B」): a refinery's fifth asked 11.7% after its fourth's 18.7%, as its
-- fuel was left out; now every works asks a level's whole share, as one
-- that stocks none of it. Not the seventh (aom-design: the endgame's list
-- of four), nor the first two, whose building material goes on to the next
-- candidate instead; the raw industries' are their food (raw_boost.lua),
-- or the bridge of before U6 (an older save's), left as they were.
M.REASSIGN = { [3] = true, [4] = true, [5] = true, [6] = true }
local autoShares = { A = autoShare, B = autoShare, C = autoShare, raw = autoShare }
autoShares[M.OTHER] = autoShare
M.STEPS = {
	{ key = "boost_tools", year = 1900, boost = 0.33, pollution = 1.75, share = 0.04,
		name = { ja = "作業場の増築", en = "Workshop extension" },
		rawName = { ja = "作業員小屋", en = "Workers' huts" },
		aName = { ja = "炉の増設", en = "Extra furnaces" },
		groups = early, cost = 300000 },
	{ key = "boost_hall", year = 1910, boost = 0.66, pollution = 2.75, share = 0.08,
		name = { ja = "工場棟の増築", en = "New factory hall" },
		rawName = { ja = "宿舎", en = "Bunkhouses" },
		aName = { ja = "炉の大型化", en = "Larger furnaces" },
		groups = early, cost = 450000 },
	{ key = "boost_mech", year = 1920, boost = 1.00, pollution = 3.50, share = 0.08,
		name = { ja = "機械化", en = "Mechanisation" },
		rawName = { ja = "食堂", en = "Canteen" },
		groups = coal, cost = 600000 },
	{ key = "boost_lines", year = 1935, boost = 1.50, pollution = 4.50, share = 0.16,
		name = { ja = "流れ作業の機械化", en = "Mechanised lines" },
		rawName = { ja = "社宅", en = "Company housing" },
		aName = { ja = "連続式設備への転換", en = "Continuous processes" },
		groups = coal, cost = 900000 },
	{ key = "boost_auto", year = 1955, boost = 2.00, pollution = 5.25, share = 0.12, shares = autoShares,
		name = { ja = "自動化", en = "Automation" },
		rawName = { ja = "診療所", en = "Works clinic" },
		groups = auto, cost = 1200000 },
	{ key = "boost_robots", year = 1980, boost = 2.50, pollution = 6.00, share = 0.24,
		name = { ja = "ロボット化", en = "Robotisation" },
		rawName = { ja = "福利厚生センター", en = "Staff welfare centre" },
		groups = auto, cost = 1800000 },
	{ key = "boost_lightsout", year = 2030, boost = 4.00, pollution = 12.0, share = 0.72,
		name = { ja = "無人工場", en = "Lights-out factory" },
		rawName = { ja = "職住一体の街", en = "Live-work district" },
		groups = lightsOut, cost = 4800000 },
}
-- (the lists are shared between the levels of a pair and the groups of a
-- level: read only, never changed in place)
for _, s in ipairs(M.STEPS) do s.groups[M.OTHER] = s.groups.A end
-- The flat list (B's) for readers that show one list per level; the AoM
-- window shows a table per group from s.groups (D-20261120-26, U9)
for _, s in ipairs(M.STEPS) do s.cargo = s.groups.B end

function M.step(params)
	local v = type(params) == "table" and tonumber(params[M.PARAM_KEY]) or nil
	if not v then return 0 end
	v = math.floor(v) - 1
	return math.max(0, math.min(#M.STEPS, v))
end

function M.paramValue(step)
	return math.max(0, math.min(#M.STEPS, math.floor(tonumber(step) or 0))) + 1
end

function M.unlocked(year)
	year = tonumber(year)
	if not year then return 0 end
	local n = 0
	for i, s in ipairs(M.STEPS) do
		if year >= s.year then n = i end
	end
	return n
end

-- the boostFactor the rule is built with: the level's boost and the mark
function M.boostFactor(step)
	local s = M.STEPS[tonumber(step) or 0]
	return s and (s.boost + M.MARK) or nil
end

-- the industry's whole pollution while the level works, against producing
-- without a booster (recipe.factor); 1 for none
function M.pollution(step)
	local s = M.STEPS[tonumber(step) or 0]
	return s and s.pollution or 1
end

function M.share(step)
	local s = M.STEPS[tonumber(step) or 0]
	return s and s.share or 0
end

-- a level's own shares by cargo for a group (M.STEPS' shares,
-- D-20261210-12): { [short name] = share }, nil where the formula holds
function M.sharesFor(step, group)
	local s = M.STEPS[tonumber(step) or 0]
	return s and type(s.shares) == "table" and s.shares[group] or nil
end

-- production x this while it works
function M.effect(step)
	local s = M.STEPS[tonumber(step) or 0]
	return 1 + (s and s.boost or 0)
end

-- facts: { capacity, pollution } of the industry (pollution.capacityOf)
function M.cost(step, index, facts)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 0 end
	return pollution.scaled(s.cost * pollution.capacityOf(facts) / pollution.REFERENCE_CAPACITY, index)
end

function M.upkeep(step, index, facts)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 0 end
	return pollution.scaled(pollution.PER_CAPACITY_MONTH * pollution.capacityOf(facts) * s.boost, index)
end

-- The building material of a works with these stocks: the first of
-- M.MATERIALS it does not stock itself and some industry on the map makes
-- (made(c): true when made; nil when that cannot be told, then the first
-- it does not stock). None made: the first it does not stock, and a
-- second value true (asked, the card greys it). nil when none is left.
-- opts (optional): kept, the short name chosen before (taken as it is
-- while it is a candidate the works does not stock and exclude does not
-- hold, whatever the map makes); exclude, a set or function of short
-- names never taken (what pollution control keeps, choice.lua); allowed,
-- the only candidates a fresh choice may take (the construction script's
-- candidates of every climate).
function M.chooseMaterial(stocks, made, opts)
	opts = type(opts) == "table" and opts or {}
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then own[pollution.short(st.cargoType)] = true end
	end
	local function holds(set, k)
		if type(set) == "function" then return set(k) == true end
		return type(set) == "table" and set[k] == true
	end
	local function allowed(k) return opts.allowed == nil or holds(opts.allowed, k) end
	if type(made) ~= "function" then made = nil end
	local kept = opts.kept
	for _, c in ipairs(M.MATERIALS) do
		local k = pollution.short(c)
		if type(kept) == "string" and k == kept and not own[k] and not holds(opts.exclude, k) then return c, false end
	end
	local free
	for _, c in ipairs(M.MATERIALS) do
		local k = pollution.short(c)
		if not own[k] and not holds(opts.exclude, k) and allowed(k) then
			free = free or c
			if made == nil or made(c) == true then return c, false end
		end
	end
	return free, free ~= nil and made ~= nil
end

-- the building material a level asks of a works (choice.build: the one
-- kept in params, else chosen without the map). stocks: the works' own;
-- params, ctx: what cargoFor was handed; step: the level built
function M.materialFor(stocks, params, ctx, step)
	local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
	local k = choice.build(params, stocks, ctx, { boost = tonumber(step) or 1 }).material
	return k and cargo(k) or nil
end

-- The group whose lists a works is asked by (groups.of): ctx.industry its
-- original script or file, or { original, con }, ctx.stocks / ctx.rules
-- its own before any upgrade (else these stocks, no rules); another mod's
-- works M.OTHER
function M.groupOf(stocks, ctx)
	ctx = type(ctx) == "table" and ctx or {}
	local g, how = groups.of(ctx.industry, ctx.stocks or stocks, ctx.rules)
	if how == "inputs" then return M.OTHER end
	return g
end

-- the cargo list a level asks of a group, M.MATERIAL unresolved; B's for
-- a group it has none for
function M.listFor(step, group)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return {} end
	return s.groups[group] or s.groups.B
end

-- The cargo of a level for a works with these stocks ({ cargoType }
-- tables, cargoType a resource name): its group's list, the building
-- material as choice.build has it (kept in params, else chosen without the
-- map, by the works' own stocks), a cargo stocked already left out (the
-- stocks handed in, and ctx.stocks, the works' own). ctx: { industry,
-- stocks, rules } (recipe.apply / recipe.plan); without it the group is
-- told by these stocks. No second value: every cargo is asked its own
-- amount (recipe.needs, by its tier), none in another's place. Third:
-- { shares } where the level sets the group's amounts itself
-- (M.sharesFor, D-20261210-12) or a cargo of the list was left out as the
-- works' own at a level of M.REASSIGN (the others' shares raised by its,
-- M.reassigned), else nil.
function M.cargoFor(step, stocks, params, ctx)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return {} end
	-- a raw industry's boost through workers and food (U6): any one of the
	-- foods it does not make (an "or"), each its own amount by the workers
	-- the level wants (raw_boost.foodPerYear, D-20261126-26), and the
	-- level's person capacity (recipe.apply); only the foods the map shows
	-- (raw_boost.allowedFoods: the game script's key)
	if rawBoost.builds(M.groupOf(stocks, ctx), params) then
		local own = {}
		for _, list in ipairs({ type(stocks) == "table" and stocks or {}, type(ctx) == "table" and type(ctx.stocks) == "table" and ctx.stocks or {} }) do
			for _, st in ipairs(list) do own[#own + 1] = st end
		end
		return rawBoost.foods(own, rawBoost.allowedFoods(params)), nil,
			{ any = true, workers = true, perYear = function(c) return rawBoost.foodPerYear(step, c) end }
	end
	local own = {}
	for _, list in ipairs({ type(stocks) == "table" and stocks or {}, type(ctx) == "table" and type(ctx.stocks) == "table" and ctx.stocks or {} }) do
		for _, st in ipairs(list) do
			if type(st) == "table" and st.cargoType ~= nil then own[pollution.short(st.cargoType)] = true end
		end
	end
	local out, taken, dropped = {}, {}, {}
	local group = M.groupOf(stocks, ctx)
	for _, c in ipairs(M.listFor(step, group)) do
		if c == M.MATERIAL then c = M.materialFor(stocks, params, ctx, step) end
		local k = c and pollution.short(c)
		if k and not taken[k] then
			if own[k] then dropped[#dropped + 1] = c else out[#out + 1] = c end
			taken[k] = true
		end
	end
	-- the level's own shares for the group (D-20261210-12), recipe.yearly
	local shares = M.sharesFor(step, group)
	if #dropped > 0 and M.REASSIGN[step] and group ~= groups.RAW then
		shares = M.reassigned(step, out, dropped, shares)
	end
	return out, nil, shares and { shares = shares } or nil
end

-- A cargo's yearly share of the production at a level, as recipe.yearly
-- takes it: the level's own (shares) or the unit x the cargo's weight
-- (another mod's cargo tier 1's, recipe.UNKNOWN_WEIGHT)
local function baseShare(step, c, shares)
	local own = shares and tonumber(shares[pollution.short(c)]) or nil
	if own then return own end
	local ref = M.referenceWeight(step)
	if not ref or ref <= 0 then return 0 end
	return M.share(step) / ref * (groups.weight(c) or groups.WEIGHTS[1])
end

-- The shares of the cargo kept (kept) when dropped, the works' own, are
-- left out (M.REASSIGN, D-20261210-12 addendum 1): each its own share x
-- (all / kept), so the level asks in all what it asks of a works that
-- stocks none of it, the kept ones in the ratio they had. shares: the
-- level's own (M.sharesFor) or nil. nil when none is kept (nothing asked).
function M.reassigned(step, kept, dropped, shares)
	local all, left = 0, 0
	local mine = {}
	for _, c in ipairs(kept) do
		local v = baseShare(step, c, shares)
		mine[pollution.short(c)] = v
		left = left + v
	end
	all = left
	for _, c in ipairs(dropped) do all = all + baseShare(step, c, shares) end
	if left <= 0 then return shares end
	local out = {}
	for k, v in pairs(mine) do out[k] = v * all / left end
	return out
end

-- whether a group's levels ask a building material (A, C, another mod's)
function M.usesMaterial(group)
	for i in ipairs(M.STEPS) do
		for _, c in ipairs(M.listFor(i, group)) do
			if c == M.MATERIAL then return true end
		end
	end
	return false
end

-- Every level's cargo of a group as short names (a set), the building
-- material taken as material (a short name or resource name; nil: none),
-- the works' own (stocks) left out: what pollution control's slots pass
-- over (choice.lua). workers: a raw industry's boost through workers and
-- food (raw_boost.builds): its foods, not the bridge's lists.
function M.allCargo(group, stocks, material, workers)
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then own[pollution.short(st.cargoType)] = true end
	end
	local out = {}
	if workers and group == groups.RAW then
		for _, c in ipairs(rawBoost.foods(stocks)) do out[pollution.short(c)] = true end
		return out
	end
	for i in ipairs(M.STEPS) do
		for _, c in ipairs(M.listFor(i, group)) do
			if c == M.MATERIAL then c = material end
			local k = type(c) == "string" and pollution.short(c) or nil
			if k and not own[k] then out[k] = true end
		end
	end
	return out
end

-- The weight of the reference group's cargo of a level (B's, the plan's
-- base: 8, 8, 24, 24, 12, 12, 13), against which the share is set:
-- recipe.needs takes share / this as the level's unit
function M.referenceWeight(step)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return nil end
	local w = 0
	for _, c in ipairs(s.groups.B) do w = w + (groups.weight(c) or 0) end
	return w
end

-- the engine may hand the boostFactor back as a 32-bit float (its assert
-- reads "boostFactor > .0f"): 3.00137 comes back about 5e-6 off, so the
-- mark is matched within this, well under the 0.0028 by which Industry
-- Upgrades' x1.25 or a round vanilla value miss it
local TOLERANCE = 1e-5

-- the level of before (1..3) a boostFactor is, nil for none
function M.legacyLevel(b)
	b = tonumber(b)
	if b == nil then return nil end
	for i, v in ipairs(M.LEGACY) do
		if math.abs(b - v) < TOLERANCE then return i end
	end
	return nil
end

-- whether a rule is our boost's booster: the mark in its boostFactor
-- (any level), or one of the three levels of before
function M.isOurs(rule)
	if type(rule) ~= "table" or not rule.booster then return false end
	local b = tonumber(rule.boostFactor)
	if b == nil or b ~= b then return false end
	local k = math.floor((b - M.MARK) * 100 + 0.5)
	if k >= 1 and math.abs(b - (k / 100 + M.MARK)) < TOLERANCE then return true end
	return M.legacyLevel(b) ~= nil
end

-- a works still running a booster of before (until its next rebuild) is
-- billed and counted as that level was: its production x (1 + the old
-- boost), the old upkeep, vanilla's pollution step (recipe.factor)
function M.legacyEffect(i) return 1 + (M.LEGACY[i] or 0) end
function M.legacyUpkeep(i, index, facts)
	local b = M.LEGACY[tonumber(i) or 0]
	if not b then return 0 end
	return pollution.scaled(pollution.PER_CAPACITY_MONTH * pollution.capacityOf(facts) * b, index)
end

-- The boost's steps no longer tell pollution control when a cargo can be
-- asked for (pollution.fromYear): the boost replaces nothing any more
-- (D-20261120-26 item 3), and its cargo by group is not one list.

return M
