-- What a pollution control step adds to an industry's construction result,
-- and how the running industry is read back. Pure: tables in, tables out
-- (the engine's lists are read into tables by world.lua first).
--
-- The step's cargo goes into input stocks of their own, right behind the
-- industry's input stocks (every vanilla industry lists its inputs first,
-- and a rule's input j is the j-th input stock: Industry Upgrades' notes,
-- create_proposal_data.cpp asserts one amount per input stock in every
-- input set). One booster rule consumes them, all together (an input set
-- is AND), RATE cycles a year:
--   - a booster only starts a cycle while the industry produces (Industry
--     Upgrades, verified), and runs at its own rate: the yearly amount can
--     be a few percent of the production (D-20261115-28), which a plain
--     rule cannot do - an industry runs one plain rule at a time, so a
--     plain rule's lot comes with every production cycle (at least one
--     unit per cargo per cycle: a glass works' 2 glass a cycle would cost
--     5 units of cargo at the last step) and it would stop production
--     while it runs;
--   - it is vanilla's "consume while in stock" (machines at a forest,
--     fertilizer at a farm): the step works while its cycle runs, and a
--     stock that runs dry ends it at the end of the cycle (D-20261115-43).
-- Its boostFactor is tiny (0 asserts "slr.boostFactor > .0f", Industry
-- Upgrades): production x 1.011. But any running booster sets vanilla's
-- boostFromRule, which lifts the emission index by one (emissions.script:
-- producing and boostFromRule -> +1, e.g. a works' 250 -> 375 pollution and
-- 20 -> 40 noise from build 40459), so where ours is the only booster that
-- runs, emission_factors hides that step from the vanilla update
-- (emission_factors/swap.lua) and the factor is f itself; where that cannot
-- work, the factor takes the step back out by a ratio of the levels
-- (M.factor, the stricter of pollution's and noise's). The small boostFactor (M.BOOST) also tells our
-- rule apart: vanilla boosters have 0.5 and more, Industry Upgrades' order
-- booster 0.001.
-- The output boost (boost.lua) uses the same stocks and rule with its own
-- boostFactor and amount; storage (storage.lua) changes the stocks instead
-- (its applyTo). M.plan builds every kind's step on a copy, as the wrapper
-- would, to check a request before its rebuild.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"

local M = {}

-- 0.011 (production x1.011): above Industry Upgrades' 0.01, under which it
-- takes a booster for its own delivery order (core.isOrderRule), and
-- recognised up to 0.05, as Industry Upgrades' booster upgrade multiplies
-- every booster's boostFactor (vanilla's are 0.5 and more)
M.BOOST = 0.011
M.BOOST_MIN, M.BOOST_MAX = 0.01, 0.05
-- cycles a year of our booster: vanilla's boosters run 4 (coal mine tools)
M.RATE = 4
-- the yearly cargo of a step against the industry's yearly production,
-- split evenly over the step's cargo types (at least one unit per type
-- and cycle)
M.SHARE = 0.04
-- an input stock's size, fixed by level (D-20261117-58): 100 for levels
-- 1 to 4, as every vanilla booster stock holds (base/content/industries/
-- *.con.lua, booster = true), and 200 from level 5, where a step asks for
-- three cargo types and more of each. Not sized by the amount a step uses
-- any more: a stock of a few years of a small industry's use held as
-- little as 8, too few to deliver a load to.
M.STOCK_SIZE = 100
M.STOCK_SIZE_LATE = 200
M.STOCK_LATE_FROM = 5

-- the input stock size of a level (the same for every kind: pollution
-- control's steps and the boost's levels are counted alike), never under
-- one cycle's lot, as a booster only starts with a whole lot in stock
-- (a production of some 4400 a year and more at level 7, 5000 at level
-- 4: then the stock holds one cycle and wants a delivery every cycle)
function M.stockSize(step, lot)
	local size = (tonumber(step) or 0) >= M.STOCK_LATE_FROM and M.STOCK_SIZE_LATE or M.STOCK_SIZE
	return math.max(size, math.floor(tonumber(lot) or 0))
end

-- no more stocks than this per industry. Vanilla's industryutil asserts 5
-- for its own, but the engine takes more: the stock limit test
-- (stock_test.lua, D-20261117-54) padded an oil refinery to 12, 14, 16,
-- 18 and 19 stocks in a test game (2026-11-17) and none crashed, the
-- rebuild went through, the window held and the stocks survived a save
-- and load (19 only because the map had no more cargo types). Only the
-- oil refinery was tried, one industry of the four with four stocks. 16
-- stays a little under what was seen and leaves room for both sevenths
-- on a four-stock industry (4 + 4 + 4 = 12).
M.MAX_STOCKS = 16

function M.isInputStock(stock, inputEnum)
	if type(stock) ~= "table" then return false end
	if stock.type == "INPUT_STOCK" then return true end
	return inputEnum ~= nil and stock.type == inputEnum
end

-- every output a year of the busiest production rule (boosters left out;
-- an industry runs one production rule at a time, so not the sum)
function M.productionPerYear(rules)
	local best = 0
	for _, r in ipairs(type(rules) == "table" and rules or {}) do
		if type(r) == "table" and not r.booster then
			local out = 0
			for _, n in pairs(type(r.output) == "table" and r.output or {}) do out = out + (tonumber(n) or 0) end
			local y = out * (tonumber(r.capacity) or 0) * (tonumber(r.consumptionFactor) or 1)
			if y > best then best = y end
		end
	end
	return best
end

-- A construction resource's rules (world.resource: the .con's
-- stockListConfig.rules, which carry no consumptionFactor) as vanilla's
-- industryutil builds them for these params: every production rule with
-- consumptionFactor = params.sizeFactor, the boosters none. The card plans
-- (M.plan) from the resource, the rebuild (M.apply) from the built rules:
-- without this a smaller industry's card promised the full size's cargo
-- (sizeFactor 0.538: 52 a year shown, 28 built; e2e 2026-12-09). When the
-- params have no sizeFactor, the rules as they are. An industry whose own
-- updateFn does not use industryutil may build no consumptionFactor even
-- with a sizeFactor in its params: there the card may still differ from
-- the rebuild. Copies: the resource's rules are cached (world.resource)
-- and shared.
function M.sizedRules(rules, params)
	local f = type(params) == "table" and tonumber(params.sizeFactor) or nil
	local out = {}
	for i, r in ipairs(type(rules) == "table" and rules or {}) do
		if f and type(r) == "table" then
			local c = {}
			for k, v in pairs(r) do c[k] = v end
			c.consumptionFactor = (not c.booster) and f or nil
			out[i] = c
		else
			out[i] = r
		end
	end
	return out
end

-- The weight of the reference cargo of a kind's step (D-20261120-26 item
-- 5): the step's share is what that reference asks in all, so the step's
-- unit is share / this, and a cargo asks unit x its weight (groups.lua:
-- 16 raw .. 1 vehicles). The kind's referenceWeight(step) when it has one
-- (the boost: its group B's cargo), else its REFERENCE_WEIGHTS by step
-- (pollution control's, kept with its tables in pollution.lua). A kind
-- with neither splits the share evenly over its cargo, as before.
-- the weight of a cargo not in groups.TIERS (another mod's): tier 1's
M.UNKNOWN_WEIGHT = groups.WEIGHTS[1]

function M.referenceWeight(kind, step)
	local w
	if type(kind) == "table" and kind.referenceWeight then w = kind.referenceWeight(step) end
	if w == nil and type(kind) == "table" and type(kind.REFERENCE_WEIGHTS) == "table" then
		w = kind.REFERENCE_WEIGHTS[tonumber(step) or 0]
	end
	w = tonumber(w)
	if not w or w ~= w or w <= 0 or w == math.huge then return nil end
	return w
end

-- The cargo a step of an upgrade kind (default: pollution control) asks of
-- an industry with these stocks and rules: { { cargo, lot, capacity,
-- perYear, rate }, ... } (lot: per cycle of our rule, rate: its cycles a
-- year, M.RATE but for a food's own rule). params: the construction's
-- (the chosen cargo, choice.lua).
-- ctx: { industry (its original script or file, groups.of), stocks and
-- rules (its own, before any upgrade) } handed to the kind's cargoFor.
-- A year: the step's unit (M.referenceWeight) x the cargo's weight x the
-- yearly production; at least one unit a cycle.
-- A kind's cargoFor may hand a third value, opts: { any (the cargo is an
-- "or": any one of it feeds the rule, each need marked any), referenceWeight
-- (in place of the kind's), workers (the level sets the person capacity
-- too, recipe.apply), perYear (function(cargo): the year's amount itself,
-- not by the production: a raw industry's food, raw_boost.foodPerYear),
-- shares ({ [short name] = share }: a cargo's own yearly share of the
-- production, in place of the unit x its weight, M.yearly; the boost's
-- level 5, D-20261210-12) }; returned as the second value.
-- With perYear and the food's own rules (an "or" under raw_boost.FOOD_OR
-- "rules", M.oneRuleEach) a need is one unit a cycle, perYear cycles a
-- year (D-20261126-26: 「消費は1個ずつ」); with one rule of sets the
-- cycles are M.RATE, and the lot the year's amount over them.
function M.oneRuleEach(opts)
	return type(opts) == "table" and opts.any == true and rawBoost.FOOD_OR == "rules"
end

-- the year's amount of every cargo of a step's list by the production
-- (M.needs), before any factor and the lot: { [i] = perYear }
function M.yearly(k, step, list, opts, rules)
	local share = k.share and k.share(step) or M.SHARE
	local ref = tonumber(type(opts) == "table" and opts.referenceWeight) or M.referenceWeight(k, step)
	local production = M.productionPerYear(rules)
	local shares = type(opts) == "table" and type(opts.shares) == "table" and opts.shares or nil
	local out = {}
	for i, c in ipairs(list) do
		-- a level that sets a cargo's amount itself (D-20261210-12): the
		-- formula's weights would ask fewer tools than the level before
		local own = shares and tonumber(shares[groups.short(c)]) or nil
		if own then
			out[i] = own * production
		elseif ref then
			out[i] = share / ref * (groups.weight(c) or M.UNKNOWN_WEIGHT) * production
		else
			out[i] = share * production / #list
		end
	end
	return out
end

function M.needs(step, stocks, rules, kind, params, ctx)
	local k = kind or pollution
	local list, factors, opts = k.cargoFor(step, stocks, params, ctx)
	opts = type(opts) == "table" and opts or {}
	local n = #list
	if n == 0 then return {}, opts end
	local out = {}
	if type(opts.perYear) == "function" then
		local each = M.oneRuleEach(opts)
		for i, c in ipairs(list) do
			local want = math.max(1, math.floor((tonumber(opts.perYear(c)) or 1) + 0.5))
			local lot, rate = 1, want
			if not each then lot, rate = math.max(1, math.floor(want / M.RATE + 0.5)), M.RATE end
			out[i] = { cargo = c, lot = lot, rate = rate, capacity = M.stockSize(step, lot), perYear = lot * rate, any = opts.any and true or nil }
		end
		return out, opts
	end
	local years = M.yearly(k, step, list, opts, rules)
	-- a kind with KEEPS_LOWER (the boost, D-20261128-04; pollution control,
	-- D-20261207-09): a cargo never asks less than it did at a lower level
	-- of the same industry. A level that adds a cargo (the boost's coal from
	-- level 3, pollution control's second slot from step 3) raises the
	-- reference weight, which would shrink the cargo the lower levels asked
	-- (planks 8% -> 2.7%, clay 4% -> 2.7%); the new cargo keeps its own
	-- amount, so the whole grows. Compared a year, before the lot: the
	-- rounding below keeps the order.
	-- A kind with STEP_UP (pollution control, D-20261209-02): a step that
	-- adds no slot (k.slots) asks STEP_UP times what the step below asked of
	-- the newest slot's cargo - the cargo not asked before the step that
	-- added that slot - so every step asks more, not only every other one.
	-- Cargo by cargo as KEEPS_LOWER, which carries the raise up; so the
	-- steps are walked from the first, each as it is asked.
	local up = tonumber(k.STEP_UP)
	if up and not (up > 0 and up < math.huge) then up = nil end
	if k.KEEPS_LOWER or up then
		local top = math.floor(tonumber(step) or 0)
		-- (a kind without slots adds none it can tell: STEP_UP does nothing there)
		local function addsSlot(s)
			return type(k.slots) ~= "function" or (tonumber(k.slots(s)) or 0) > (tonumber(k.slots(s - 1)) or 0)
		end
		-- lower: the most a step below asked of a cargo; before: what the
		-- step below asked; older: the cargo asked before the newest slot
		local lower, before, asked, older = {}, {}, {}, {}
		for s = 1, top do
			local l, y = list, years
			if s < top then
				local o
				l, _, o = k.cargoFor(s, stocks, params, ctx)
				o = type(o) == "table" and o or {}
				-- (a raw industry's food asks by its own year, never by the share)
				y = nil
				if type(l) == "table" and type(o.perYear) ~= "function" then y = M.yearly(k, s, l, o, rules) end
			end
			if up and addsSlot(s) then older = asked end
			local now, set = {}, {}
			for i, c in ipairs(type(l) == "table" and l or {}) do
				set[c] = true
				if y then
					local v = y[i]
					if k.KEEPS_LOWER and lower[c] and lower[c] > v then v = lower[c] end
					if up and not addsSlot(s) and not older[c] and before[c] and before[c] * up > v then v = before[c] * up end
					y[i], now[c] = v, v
				end
			end
			for c, v in pairs(now) do
				if v > (lower[c] or 0) then lower[c] = v end
			end
			before, asked = now, set
		end
	end
	for i, c in ipairs(list) do
		local perYear = years[i]
		-- a replaced cargo (pollution control's substitutes): its share of
		-- the original's amount (what a plant makes of each, D-20261117-49)
		local f = type(factors) == "table" and tonumber(factors[i]) or 1
		local lot = math.max(1, math.floor(perYear * f / M.RATE + 0.5))
		local cap = M.stockSize(step, lot)
		out[i] = { cargo = c, lot = lot, rate = M.RATE, capacity = cap, perYear = lot * M.RATE, any = opts.any and true or nil }
	end
	return out, opts
end

-- Every input set of a rule as a new table with exactly count amounts
-- (missing ones 0). New tables: the original script hands out the shared
-- configuration (stockListConfig.rules[i].input).
function M.padInputs(input, count)
	local out = {}
	for set, amounts in ipairs(type(input) == "table" and input or {}) do
		out[set] = {}
		for i = 1, count do out[set][i] = (type(amounts) == "table" and tonumber(amounts[i])) or 0 end
	end
	if #out == 0 then
		out[1] = {}
		for i = 1, count do out[1][i] = 0 end
	end
	return out
end

-- the industry's subconstruction of a construction result
function M.industrySub(result)
	for _, sub in ipairs(type(result) == "table" and type(result.subconstructions) == "table" and result.subconstructions or {}) do
		if type(sub) == "table" and sub.industry ~= nil then return sub end
	end
	return nil
end

-- Adds the stocks and rule of a kind's step (default: pollution control)
-- to a construction result (in place). Returns result, the needs added; or
-- result, nil and why nothing was added ("no industry", "no cargo", "too
-- many stocks"). params, ctx: the construction's and the industry's
-- (M.needs).
function M.apply(result, step, kind, params, ctx)
	kind = kind or pollution
	-- (storage: it passes over the stocks our rules alone take, which are
	-- sized with its level when added, below)
	if kind.applyTo then return kind.applyTo(result, step, M.isAnyOurs) end
	local sub = M.industrySub(result)
	if not sub then return result, nil, "no industry" end
	sub.stocks = type(sub.stocks) == "table" and sub.stocks or {}
	sub.rules = type(sub.rules) == "table" and sub.rules or {}
	local needs, opts = M.needs(step, sub.stocks, sub.rules, kind, params, ctx)
	-- a cargo the map's economy hides (ctx.visible false: the construction
	-- script's own look, wrap.cargoVisible) is never stocked: the engine
	-- asserts on it and the game ends (create_proposal_data.cpp:1047, a
	-- subarctic crop farm's vegetables on 2026-11-26). The game script asks
	-- for none (its choices and raw_boost.FOODS_KEY); this is the last guard
	if type(ctx) == "table" and type(ctx.visible) == "function" then
		local shown = {}
		for _, n in ipairs(needs) do
			if ctx.visible(n.cargo) ~= false then shown[#shown + 1] = n end
		end
		needs = shown
	end
	if #needs == 0 then return result, nil, "no cargo" end
	if #sub.stocks + #needs > M.MAX_STOCKS then return result, nil, "too many stocks" end
	-- storage's level enlarges these stocks too (D-20261126-27: every stock
	-- of the industry), whether storage is applied before or after this
	-- kind: storage.applyTo passes over them
	local m = storage.multiplier(storage.step(params))
	if m > 1 then
		for _, need in ipairs(needs) do need.capacity = math.floor((tonumber(need.capacity) or 0) * m + 0.5) end
	end
	local factor = kind.boostFactor and kind.boostFactor(step) or M.BOOST
	-- a raw industry's food only marks that it is eaten: the boost itself
	-- is the workers script's, on top of the worker bonus (raw_boost.lua)
	if opts.workers then factor = rawBoost.FOOD_FACTOR end
	-- any one of the cargo (a raw industry's food): one rule a cargo, each
	-- at its need's rate (raw_boost.FOOD_OR "rules"), or one rule of one
	-- input set a cargo ("sets")
	local how = nil
	if opts.any then how = M.oneRuleEach(opts) and true or "or" end
	M.addInputs(sub, needs, factor, how)
	if opts.workers then
		rawBoost.applyCapacity(sub, step)
		rawBoost.applyFactor(result)
	end
	return result, needs
end

-- Adds input stocks for needs ({ cargo, lot, capacity }) right behind the
-- industry's input stocks, pads every rule to the new number of inputs and
-- adds booster rules of boostFactor factor consuming them: one for all
-- (an input set is AND), one per stock with each = true (the stock
-- test, stock_test.lua; a raw industry's food), its cycles a year the
-- need's rate (M.RATE without one), or with each = "or" one rule whose input sets
-- are one a stock (a set is an "or" of the rule, base/mod.script.tl's
-- orInput: any one stock feeds it, raw_boost.lua). No limit on the number of stocks: the caller's
-- (M.apply checks M.MAX_STOCKS). sub: the industry's subconstruction, its
-- stocks and rules tables.
function M.addInputs(sub, needs, factor, each)
	local own = 0
	for _, st in ipairs(sub.stocks) do
		if M.isInputStock(st) then own = own + 1 end
	end
	local inputs = own + #needs
	for i, rule in ipairs(sub.rules) do
		if type(rule) == "table" then
			-- a copy of the rule too: it may be shared configuration
			local copy = {}
			for k, v in pairs(rule) do copy[k] = v end
			copy.input = M.padInputs(rule.input, inputs)
			sub.rules[i] = copy
		end
	end
	local input = M.padInputs(nil, inputs)
	local sets = {}
	for i, need in ipairs(needs) do
		table.insert(sub.stocks, own + i, { type = "INPUT_STOCK", cargoType = need.cargo, capacity = need.capacity, decayRateFactor = 0 })
		if each == "or" then
			local one = M.padInputs(nil, inputs)[1]
			one[own + i] = need.lot
			sets[#sets + 1] = one
		elseif each then
			local one = M.padInputs(nil, inputs)
			one[1][own + i] = need.lot
			sub.rules[#sub.rules + 1] = { input = one, output = {}, capacity = tonumber(need.rate) or M.RATE, booster = true, boostFactor = factor }
		else
			input[1][own + i] = need.lot
		end
	end
	if each == "or" then
		sub.rules[#sub.rules + 1] = { input = sets, output = {}, capacity = M.RATE, booster = true, boostFactor = factor }
	elseif not each then
		sub.rules[#sub.rules + 1] = { input = input, output = {}, capacity = M.RATE, booster = true, boostFactor = factor }
	end
end

-- The industry an upgrade is built on, as the kinds' cargoFor take it:
-- { industry (its original script or file), stocks, rules (copies of the
-- lists of the industry's subconstruction sub as they are now: its own,
-- before any kind adds to them) }
function M.context(industry, sub)
	local stocks, rules = {}, {}
	for i, st in ipairs(type(sub) == "table" and type(sub.stocks) == "table" and sub.stocks or {}) do stocks[i] = st end
	for i, r in ipairs(type(sub) == "table" and type(sub.rules) == "table" and sub.rules or {}) do rules[i] = r end
	return { industry = industry, stocks = stocks, rules = rules }
end

-- Every kind's step (steps: { [kind id] = step }) built on a copy of a
-- construction's stocks and rules, in the wrapper's order (kinds.APPLY).
-- Returns { [kind id] = { needs = { ... }, why = nil or why nothing was
-- added } } for the kinds with a step. params: the construction's as the
-- rebuild would carry them (M.needs), nil for none. industry: its original
-- script or file, or { original, con } (groups.of; the stocks and rules handed in are taken as
-- its own, as wrap.run takes the original's result).
function M.plan(stocks, rules, steps, params, industry)
	local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
	local sub = { industry = {}, stocks = {}, rules = {} }
	for i, st in ipairs(type(stocks) == "table" and stocks or {}) do
		local c = {}
		for k, v in pairs(type(st) == "table" and st or {}) do c[k] = v end
		sub.stocks[i] = c
	end
	for i, r in ipairs(type(rules) == "table" and rules or {}) do sub.rules[i] = r end
	local result = { subconstructions = { sub } }
	local ctx = M.context(industry, sub)
	-- the params as the rebuild would carry them: every kind's step the
	-- one planned (the choice of one kind's cargo looks at whether the
	-- other is fitted, choice.lua)
	local p = {}
	for k, v in pairs(type(params) == "table" and params or {}) do p[k] = v end
	for _, kind in ipairs(kinds.APPLY) do p[kind.PARAM_KEY] = kind.paramValue(tonumber(type(steps) == "table" and steps[kind.ID]) or 0) end
	local out = {}
	for _, kind in ipairs(kinds.APPLY) do
		local step = tonumber(type(steps) == "table" and steps[kind.ID]) or 0
		if step > 0 then
			local _, added, why = M.apply(result, step, kind, p, ctx)
			out[kind.ID] = { needs = type(added) == "table" and added or {}, why = added == nil and (why or "nothing added") or nil }
		end
	end
	return out
end

------------------------------------------------------------------------
-- the running industry (engine lists already read into tables)
------------------------------------------------------------------------

function M.isOurs(rule)
	if type(rule) ~= "table" or not rule.booster then return false end
	local b = tonumber(rule.boostFactor)
	return b ~= nil and b > M.BOOST_MIN and b < M.BOOST_MAX
end

-- a rule of any of ours: pollution control's or the boost's (its mark, a
-- raw industry's food, a level of before)
function M.isAnyOurs(rule)
	return M.isOurs(rule) or boost.isOurs(rule)
end

-- whether a rule's last cycle is not over yet (as vanilla's window tells
-- a running booster: industry_util getIndustryBoost)
function M.running(history, now)
	local last = type(history) == "table" and history[#history] or nil
	if type(last) ~= "table" or now == nil then return false end
	local t, i = tonumber(last.time), tonumber(last.interval)
	return t ~= nil and i ~= nil and t + i >= now
end

-- rules: { { booster, boostFactor, input = { { n... } } } }, histories:
-- { [rule index] = applyHistory }. Returns { ours = rule index or nil,
-- running = ours runs, other = another booster runs (the output boost's
-- too), vanilla = a booster not ours runs (the industry's own: its step
-- stays, M.factor), inputs = { input position = lot } of ours, rates =
-- { input position = cycles a year of the rule taking it }, boost = the
-- output boost's rule index or nil, boostRunning, boostInputs, boostRates,
-- boostLegacy (its level of before, boost.legacyLevel) }.
-- (every input set: a rule of an "or", the raw industries' food, has a
-- set a stock.) The rates: a raw industry's food runs a rule a food at
-- its own rate (raw_boost.FOOD_OR "rules"), so a stock's year is its lot
-- x its rule's cycles, not x M.RATE (world.live, the card)
local function inputsOf(r, rates)
	local out = {}
	local rate = tonumber(r.capacity)
	for _, set in ipairs(type(r.input) == "table" and r.input or {}) do
		for j, n in ipairs(type(set) == "table" and set or {}) do
			if (tonumber(n) or 0) > 0 and out[j] == nil then
				out[j] = tonumber(n)
				if rates and rates[j] == nil then rates[j] = rate end
			end
		end
	end
	return out
end

function M.live(rules, histories, now)
	local out = { running = false, other = false, inputs = {}, rates = {}, boostRunning = false, boostInputs = {}, boostRates = {} }
	for i, r in ipairs(type(rules) == "table" and rules or {}) do
		-- the boost's first: a raw industry's food (raw_boost.FOOD_FACTOR,
		-- 0.01137) is in pollution control's range too
		if boost.isOurs(r) then
			-- a food's rule with its grace (raw_boost.foodRunning, as the
			-- workers script asks it: the card's "applied" and the bonus
			-- the script sets do not part), every other booster vanilla's
			local food = math.abs((tonumber(r.boostFactor) or 0) - rawBoost.FOOD_FACTOR) < 1e-5
			local run
			if food then run = rawBoost.foodRunning(histories and histories[i], now)
			else run = M.running(histories and histories[i], now) end
			if not out.boost then
				out.boost = i
				out.boostRunning = run
				out.boostInputs = inputsOf(r, out.boostRates)
				-- a booster of before: billed and counted as its old level
				out.boostLegacy = boost.legacyLevel(r.boostFactor)
				-- a raw industry's food: its boost is the workers script's
				out.boostFood = food or nil
			else
				-- one rule a food (raw_boost.FOOD_OR "rules"): any running
				-- is the boost running, every rule's stocks its stocks
				if run then out.boostRunning = true end
				for j, n in pairs(inputsOf(r, out.boostRates)) do
					if out.boostInputs[j] == nil then out.boostInputs[j] = n end
				end
			end
			if run then out.other = true end
		elseif M.isOurs(r) then
			if not out.ours then
				out.ours = i
				out.running = M.running(histories and histories[i], now)
				out.inputs = inputsOf(r, out.rates)
			end
		elseif type(r) == "table" and r.booster and M.running(histories and histories[i], now) then
			-- a booster that is not ours (a raw industry's tools, ...):
			-- vanilla's step is its own (recipe.factor keeps it)
			out.other = true
			out.vanilla = true
		end
	end
	return out
end

-- vanilla's emission levels of a 4-entry table (idle, producing, boosted
-- x1, x2) when none is given: the ratios every vanilla industry has
-- (250 / 500 / 750, 10 / 20 / 30)
M.DEFAULT_LEVELS = { 1, 2, 4, 6 }

-- vanilla's emission at an index (emissions.script.tl: the entry at
-- floor(index), clamped, lerped towards the next one by the fraction)
function M.emissionAt(levels, idx)
	local n = #levels
	local start = math.max(1, math.min(n, math.floor(idx)))
	local frac = idx % 1
	local a = tonumber(levels[start])
	if not a then return nil end
	local nxt = math.max(1, math.min(n, start + 1))
	local b = tonumber(levels[nxt])
	if frac ~= 0 and nxt ~= start and b then return a + (b - a) * frac end
	return a
end

-- What takes our booster's emission step back out: P(index without it) /
-- P(index with it), the index as vanilla computes it (1 + producing +
-- boost + workers, x0.5 with the output stocks full), from the industry's
-- pollution levels (emissionConfig.main pollution, idle first). Only while
-- ours runs and no other booster runs (then the step is the other
-- booster's: vanilla's boost and its pollution stay as they are). The
-- industry is taken as producing whatever the flag said at the last look
-- (it flips often, and an idle industry's step is small either way: taken
-- back too much there, never too little while producing).
function M.compensation(levels, info)
	if type(info) ~= "table" or not info.running or info.other then return 1 end
	local lv = (type(levels) == "table" and #levels >= 2) and levels or M.DEFAULT_LEVELS
	local base = 2 + (info.workers and 1 or 0)
	local scale = info.full and 0.5 or 1
	local with = M.emissionAt(lv, (base + 1) * scale)
	local without = M.emissionAt(lv, base * scale)
	if not with or not without or with <= 0 or without < 0 then return 1 end
	return math.min(1, without / with)
end

-- the step ratio of one kind of levels: E(index without our step) /
-- E(index with it), never above 1 (a mod's industry whose levels fall with
-- the index), 1 when it cannot be told
local function stepBack(lv, base, scale, vanilla)
	local with = M.emissionAt(lv, (base + 1) * scale)
	local without = M.emissionAt(lv, (base + (vanilla and 1 or 0)) * scale)
	if with and without and with > 0 and without >= 0 then return math.min(1, without / with) end
	return 1
end

-- The factor handed to emission_factors for one industry (D-20261117-51),
-- nil (vanilla) while none of ours runs. step: pollution control's,
-- boostStep: the boost's level (nil or 0: none); levels, noise: the
-- industry's main emission levels (pollution, noise; idle first).
-- Any running booster lifts vanilla's emission one step, however many run
-- (emissions.script: producing and boostFromRule -> +1). The boost's level
-- sets the whole pollution against producing without a booster
-- (boost.pollution: x1.75 .. x12), and pollution control's f applies to
-- all of it, the boost's share included (the measure cleans the works'
-- exhaust whatever it makes): f = the level's x B. Returns three values:
--   1. the factor where the step stays: f x the step taken back out
--      (E without it / E with it), the stricter of pollution's and noise's
--      (from build 40459 the step lifts pollution x1.5 and noise x2, and
--      one factor scales both: noise never above the aim, pollution then
--      below it; with no noise levels, pollution's alone) - unless a
--      booster of the industry's own (a raw industry's tools) runs too,
--      whose step it is: then nothing is taken out;
--   2. f itself, for where emission_factors hides our step from the update
--      (factors.SWAP_KEY, swap.lua);
--   3. whether that is so: ours runs and no booster of the industry's own.
-- info.vanilla: a booster not ours runs (older callers: other without the
-- boost running). A raw industry's boost (info.boostFood) pollutes by the
-- share of the level its workers give the production: B' = 1 + (B - 1) x
-- raw_boost.workersShare(info.boostArrived, boostStep), none at 10
-- arrivals, B at the level's full number (D-20261215-05); B where the
-- arrivals are not in the info (older callers).
function M.factor(step, levels, info, boostStep, noise)
	if type(info) ~= "table" then return nil end
	local pol = (tonumber(step) or 0) > 0 and info.running == true
	local bst = (tonumber(boostStep) or 0) > 0 and info.boostRunning == true
	-- a raw industry's food running without its workers (raw_boost.lua):
	-- no boost, so none of its pollution; the food's booster step is still
	-- taken back out (ours runs)
	local idle = false
	-- (boostApplied: AoM's multiplied bonus seen, world.live; when it is
	-- known it decides, else the workers' bonus does)
	local applied = info.boostApplied
	if applied == nil then applied = info.workersOn == true end
	if bst and info.boostFood and not applied then bst, idle = false, true end
	local vanilla = info.vanilla
	if vanilla == nil then vanilla = info.other == true and not info.boostRunning end
	-- a booster of before runs as it did: vanilla's step is its pollution
	-- (no level's whole), as a booster of the industry's own
	if bst and info.boostLegacy then bst, vanilla = false, true end
	-- not producing: vanilla's booster step is not there, nor the boost's
	-- pollution (pollution control's own step is taken as producing, as
	-- before: an idle works' step is small either way)
	if info.producing == false then bst, idle = false, false end
	if not pol and not bst and not idle then return nil end
	local lv = (type(levels) == "table" and #levels >= 2) and levels or M.DEFAULT_LEVELS
	local base = 2 + (info.workers and 1 or 0)
	local scale = info.full and 0.5 or 1
	local ratio = stepBack(lv, base, scale, vanilla)
	if type(noise) == "table" and #noise >= 2 then ratio = math.min(ratio, stepBack(noise, base, scale, vanilla)) end
	local bp = bst and boost.pollution(boostStep) or 1
	local arrived = tonumber(info.boostArrived)
	if bst and info.boostFood and arrived then bp = 1 + (bp - 1) * rawBoost.workersShare(arrived, boostStep) end
	local f = (pol and pollution.factor(step) or 1) * bp
	return f * ratio, f, not vanilla
end

return M
