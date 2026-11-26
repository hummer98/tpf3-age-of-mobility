-- industry_upgrades: the raw industries' output boost through workers and
-- food (U6, D-20261120-26 item 8, raw_boost.lua): the level's person
-- capacity, any one food it does not make (an "or" rule), no trade volume,
-- the older saves' bridge kept until the level changes, and the workers
-- script keeping as many arrivals as the capacity.
local T = ...

T.fresh()
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local workers = require "hummer_age_of_mobility::/features/industry_upgrades/workers_script.lua"

local C = pollution.cargo
local function names(list)
	local out = {}
	for i, c in ipairs(list or {}) do out[i] = pollution.short(type(c) == "table" and c.cargo or c) end
	return table.concat(out, ",")
end
-- the params of a U6 rebuild as the game script sends them on a map that
-- shows all four foods (temperate, tropical: raw_boost.FOODS_KEY)
local W = { [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = "fish,meat,vegetables,tinned_food" }

-- the base's raw industries as industryutil builds them (stocks, rules,
-- personCapacity 20), reduced to what the upgrades touch
local function rawResult(stem, ins, outs, personCapacity)
	local stocks, rules = {}, {}
	for _, c in ipairs(ins or {}) do stocks[#stocks + 1] = { type = "INPUT_STOCK", cargoType = C(c), capacity = 100 } end
	for _, c in ipairs(outs or {}) do stocks[#stocks + 1] = { type = "OUTPUT_STOCK", cargoType = C(c), capacity = 400 } end
	local out = {}
	for _, c in ipairs(outs or {}) do out[C(c)] = 16 end
	local zeros = {}
	for i = 1, #(ins or {}) do zeros[i] = 0 end
	rules[1] = { input = { zeros }, output = out, capacity = 20 }
	if #(ins or {}) > 0 then
		local b = {}
		for i = 1, #ins do b[i] = 13 end
		rules[2] = { input = { b }, output = {}, capacity = 4, booster = true, boostFactor = 1 }
	end
	local sub = { industry = { productionLevel = 1 }, stocks = stocks, rules = rules, metadata = {} }
	if personCapacity ~= false then
		sub.personCapacity = { type = "INDUSTRIAL", capacity = personCapacity or 20, destinationWeight = 2.0, disallowedMoveModes = { "WALK", "DRIVE" } }
	end
	return { subconstructions = { { models = {} }, sub } }, { industry = "::/industries/" .. stem .. "/" .. stem .. ".script@updateFn" }
end
local function apply(stem, ins, outs, step, params, pc)
	local r, ind = rawResult(stem, ins, outs, pc)
	local sub = recipe.industrySub(r)
	local ctx = recipe.context(ind.industry, sub)
	local _, needs, why = recipe.apply(r, step, boost, params, ctx)
	return r, recipe.industrySub(r), needs, why
end

------------------------------------------------------------------------
-- the numbers and the pure rules
------------------------------------------------------------------------

T.test("raw boost: the capacity by level (Lv1 30, Lv7 150) and the arrivals vanilla's bonus wants (half)", function()
	T.eq(rawBoost.capacity(1), 30); T.eq(rawBoost.capacity(7), 150)
	T.eq(rawBoost.capacity(0), nil); T.eq(rawBoost.capacity(8), nil); T.eq(rawBoost.capacity(nil), nil); T.eq(rawBoost.capacity("x"), nil)
	T.eq(#rawBoost.CAPACITY, #boost.STEPS, "one capacity a level")
	T.eq(rawBoost.workersNeeded(30), 15); T.eq(rawBoost.workersNeeded(150), 75); T.eq(rawBoost.workersNeeded(20), 10)
	T.eq(rawBoost.workersNeeded(25), 13, "rounded up, as vanilla's >= capacity x 0.5")
	T.eq(rawBoost.workersNeeded(nil), nil); T.eq(rawBoost.workersNeeded(0), nil); T.eq(rawBoost.workersNeeded(0 / 0), nil)
end)

T.test("raw boost: the foods - every one it does not make (a fishing ground no fish, a farm no vegetables); nil and empty stocks: all four", function()
	T.eq(names(rawBoost.foods(nil)), "fish,meat,vegetables,tinned_food")
	T.eq(names(rawBoost.foods({})), "fish,meat,vegetables,tinned_food")
	T.eq(names(rawBoost.foods({ { cargoType = C("tools") }, { cargoType = C("fish") } })), "meat,vegetables,tinned_food")
	T.eq(names(rawBoost.foods({ { cargoType = C("fertilizer") }, { cargoType = C("vegetables") }, { cargoType = C("grain") } })), "fish,meat,tinned_food")
	-- odd entries are passed over
	T.eq(names(rawBoost.foods({ "x", {}, { cargoType = 5 } })), "fish,meat,vegetables,tinned_food")
	-- only the allowed (the game script's typed cargo)
	T.eq(names(rawBoost.foods(nil, function(k) return k ~= "meat" end)), "fish,vegetables,tinned_food")
	T.eq(names(rawBoost.foods(nil, { fish = true })), "fish")
	T.truthy(rawBoost.isFood(C("tinned_food"))); T.truthy(rawBoost.isFood("fish")); T.eq(rawBoost.isFood(C("planks")), false); T.eq(rawBoost.isFood(nil), false)
end)

T.test("raw boost: builds only for a raw industry whose params say so; the mode a rebuild carries (an older save's bridge kept while its level stays)", function()
	T.eq(rawBoost.builds(groups.RAW, W), true)
	T.eq(rawBoost.builds(groups.RAW, {}), false, "no key: the bridge")
	T.eq(rawBoost.builds(groups.RAW, { [rawBoost.MODE_KEY] = rawBoost.BRIDGE }), false)
	T.eq(rawBoost.builds(groups.RAW, nil), false)
	T.eq(rawBoost.builds(groups.B, W), false, "a works never")
	T.eq(rawBoost.builds(nil, W), false)
	-- mode(params, target, current)
	T.eq(rawBoost.mode(nil, 0, 0), rawBoost.WORKERS, "nothing fitted: the next fitting is U6's")
	T.eq(rawBoost.mode({}, 1, 0), rawBoost.WORKERS, "fitted now")
	T.eq(rawBoost.mode({}, 2, 2), rawBoost.BRIDGE, "an older save's, its level kept")
	T.eq(rawBoost.mode({ [rawBoost.MODE_KEY] = rawBoost.BRIDGE }, 2, 2), rawBoost.BRIDGE)
	T.eq(rawBoost.mode(W, 2, 2), rawBoost.WORKERS)
	T.eq(rawBoost.mode({}, 3, 2), rawBoost.WORKERS, "a level up leaves the bridge")
	T.eq(rawBoost.mode({}, 1, 2), rawBoost.WORKERS, "a level down too")
	T.eq(rawBoost.mode({}, 0, 2), rawBoost.WORKERS, "removed")
	T.eq(rawBoost.mode({}, nil, nil), rawBoost.WORKERS)
	-- the gate: a raw industry's boost asks no trade volume (GATED off), a works' does
	T.eq(rawBoost.gated(groups.RAW), false); T.eq(rawBoost.gated(groups.A), true); T.eq(rawBoost.gated(nil), true)
end)

------------------------------------------------------------------------
-- the construction script: what the rebuild builds
------------------------------------------------------------------------

T.test("raw boost: a coal mine at level 1 - four food stocks, one booster a food (FOOD_OR rules), one unit a cycle at the food's yearly amount, capacity 30", function()
	T.eq(rawBoost.FOOD_OR, "rules", "D-20261126-26: a rule a food")
	local r, sub, needs = apply("coal_mine", { "tools" }, { "coal" }, 1, W)
	T.eq(names(needs), "fish,meat,vegetables,tinned_food")
	for _, n in ipairs(needs) do T.eq(n.any, true) end
	-- the stocks right behind its own input (tools), before the output
	local st = {}
	for i, s in ipairs(sub.stocks) do st[i] = pollution.short(s.cargoType) end
	T.eq(table.concat(st, ","), "tools,fish,meat,vegetables,tinned_food,coal")
	local ours = {}
	for _, rule in ipairs(sub.rules) do if boost.isOurs(rule) then ours[#ours + 1] = rule end end
	T.eq(#ours, 4, "one rule a food")
	local want = { 30, 15, 30, 8 }
	for j, rule in ipairs(ours) do
		-- the food's booster only marks the food eaten: the boost is the workers script's
		T.near(rule.boostFactor, rawBoost.FOOD_FACTOR, 1e-12)
		T.eq(rule.booster, true)
		T.eq(#rule.input, 1, "one set")
		T.eq(#rule.input[1], 5, "padded to the five inputs")
		for k = 1, 5 do
			T.eq(rule.input[1][k], k == j + 1 and 1 or 0, "rule " .. j .. " input " .. k .. ": one unit of its own food")
		end
		T.eq(rule.capacity, want[j], "cycles a year = the food's amount")
		T.eq(needs[j].lot, 1); T.eq(needs[j].rate, want[j]); T.eq(needs[j].perYear, want[j])
		T.eq(needs[j].capacity, 100, "the stock as before (Lv1-4: 100)")
	end
	T.near(rawBoost.FOOD_FACTOR, 0.01 + boost.MARK, 1e-12, "boost.lua's mark on a level of 0.01")
	-- the vanilla tools booster untouched but padded
	T.eq(sub.rules[2].booster, true); T.eq(#sub.rules[2].input[1], 5); T.eq(sub.rules[2].input[1][1], 13)
	T.eq(sub.personCapacity.capacity, 30)
	T.eq(sub.personCapacity.type, "INDUSTRIAL", "the rest kept")
	T.eq(r.metadata, nil, "no worker factor written while WORKERS_BOOST_FACTOR is nil")
end)

T.test("raw boost: level 7 - capacity 150; the food's amount by its tier (fish and vegetables twice meat, tinned food half), stock 200", function()
	local _, sub, needs = apply("coal_mine", { "tools" }, { "coal" }, 7, W)
	T.eq(sub.personCapacity.capacity, 150)
	local per = {}
	for _, n in ipairs(needs) do per[pollution.short(n.cargo)] = n.perYear; T.eq(n.capacity, 200) end
	-- 75 workers wanted, 65 over vanilla's 10, 3 meat each
	T.eq(per.meat, 195)
	T.eq(per.fish, 390); T.eq(per.vegetables, 390); T.eq(per.tinned_food, 98)
end)

-- the table of D-20261126-26 (meat 15 .. 195; fish and vegetables twice,
-- tinned food half, rounded half up), by the constants
local TABLE = {
	meat = { 15, 30, 45, 60, 90, 120, 195 },
	fish = { 30, 60, 90, 120, 180, 240, 390 },
	vegetables = { 30, 60, 90, 120, 180, 240, 390 },
	tinned_food = { 8, 15, 23, 30, 45, 60, 98 },
}
T.test("raw boost: the food a year by level and food (D-20261126-26) - the workers wanted over 10, 3 meat each; the same for any production", function()
	T.eq(rawBoost.FOOD_PER_WORKER, 3); T.eq(rawBoost.FOOD_FREE_WORKERS, 10)
	T.eq(rawBoost.FOOD_FREE_WORKERS, rawBoost.workersNeeded(rawBoost.VANILLA_CAPACITY), "vanilla's bonus' 10")
	local workers = {}
	for lv = 1, 7 do workers[lv] = rawBoost.workersNeeded(rawBoost.capacity(lv)) end
	T.eq(table.concat(workers, ","), "15,20,25,30,40,50,75")
	for k, row in pairs(TABLE) do
		for lv = 1, 7 do
			T.eq(rawBoost.foodPerYear(lv, k), row[lv], k .. " Lv" .. lv)
			T.eq(rawBoost.foodPerYear(lv, C(k)), row[lv], "by resource name")
		end
	end
	-- what the rebuild builds, for a small and a large industry alike
	for _, P in ipairs({ 1, 137.5, 320, 5000 }) do
		for lv = 1, 7 do
			local rules = { { input = { { 0 } }, output = { [C("coal")] = 1 }, capacity = P } }
			local plan = recipe.plan({ { type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 } },
				rules, { [boost.ID] = lv }, W, "::/industries/coal_mine/coal_mine.script@updateFn")
			for _, n in ipairs(plan[boost.ID].needs) do
				local k = pollution.short(n.cargo)
				T.eq(n.lot, 1, k .. " one a cycle"); T.eq(n.perYear, TABLE[k][lv], k .. " P " .. P .. " Lv" .. lv)
			end
		end
	end
	-- odd levels: none
	T.eq(rawBoost.foodPerYear(0, "meat"), nil); T.eq(rawBoost.foodPerYear(8, "meat"), nil); T.eq(rawBoost.foodPerYear(nil, "meat"), nil)
	-- another mod's cargo weighs as meat
	T.eq(rawBoost.foodPerYear(1, "othermod_food"), 15)
end)

-- the AoM window's industry table (tabs.lua): the raw industries' rows
-- after the draft of 2026-11-26 (aom-text), the food row's meat a year the
-- very numbers the section is handed and shows (recipe.plan's needs, as
-- view.lua counts them), not ones written by hand
T.test("raw boost: the AoM window's food row shows the section's meat a year by level; the raw rows in the draft's order", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local boostRows
	local function walk(t, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if t.steps == "boost" and type(t.rows) == "table" then boostRows = t.rows end
		for _, v in pairs(t) do walk(v, seen) end
	end
	walk(tabs, {})
	T.truthy(boostRows, "the boost's table")
	local conds, at = {}, {}
	for i, r in ipairs(boostRows) do conds[i] = r.cond.ja; at[r.cond.ja] = i end
	local all = table.concat(conds, "\n")
	local a, b, c, cap = at["原料産業"], at["原料産業で、増産が効く条件"], at["原料産業の食料"], at["原料産業の定員"]
	T.truthy(a and b and c and cap, all)
	T.eq(b, a + 1, all); T.eq(c, a + 2, all); T.eq(cap, a + 3, all)
	for _, i in ipairs({ a, b, c }) do
		T.eq(table.concat(boostRows[i].needs, ","), "industry_upgrades")
		T.truthy(boostRows[i].res.en and boostRows[i].res.ja)
	end
	T.eq(boostRows[c].cond.en, "Raw industries' food")
	-- the meat a year the section shows at each level (a coal mine, any size)
	local shown = {}
	for lv = 1, #rawBoost.CAPACITY do
		local rules = { { input = { { 0 } }, output = { [C("coal")] = 1 }, capacity = 320 } }
		local plan = recipe.plan({ { type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 } },
			rules, { [boost.ID] = lv }, W, "::/industries/coal_mine/coal_mine.script@updateFn")
		for _, n in ipairs(plan[boost.ID].needs) do
			if pollution.short(n.cargo) == "meat" then shown[lv] = (view.money(n.perYear):gsub("^%$", "")) end
		end
	end
	T.eq(#shown, 7)
	T.eq(table.concat(shown, ","), "15,30,45,60,90,120,195", "D-20261126-26's table")
	local res = boostRows[c].res
	T.truthy(res.ja:find("レベル1〜7で年 " .. table.concat(shown, "・") .. "。", 1, true), res.ja)
	T.truthy(res.en:find("Meat: " .. table.concat(shown, ", ") .. " a year at levels 1 to 7;", 1, true), res.en)
	T.eq(res.ja:find("{", 1, true), nil); T.eq(res.en:find("{", 1, true), nil)
	T.eq(#rawBoost.CAPACITY, 7, "the rows say levels 1 to 7")
	-- the shares the row names (twice for fish and vegetables, half for tinned food)
	for lv = 1, 7 do
		local m = rawBoost.foodPerYear(lv, "meat")
		T.eq(rawBoost.foodPerYear(lv, "fish"), 2 * m); T.eq(rawBoost.foodPerYear(lv, "vegetables"), 2 * m)
		T.eq(rawBoost.foodPerYear(lv, "tinned_food"), math.floor(m / 2 + 0.5))
	end
	-- the 2a row says the vanilla boosters work as before (not that their stock stays)
	T.truthy(boostRows[a].res.ja:find("もともと持つバニラのブースター（炭鉱の道具など）も、そのまま効きます", 1, true), boostRows[a].res.ja)
	T.truthy(boostRows[a].res.en:find("work as before", 1, true), boostRows[a].res.en)
end)

T.test("raw boost: the constants move the table - 4 a worker, 20 free (an edge: a level wanting no more than the free ones still asks 1 a year)", function()
	local saved = { rawBoost.FOOD_PER_WORKER, rawBoost.FOOD_FREE_WORKERS }
	local ok, err = pcall(function()
		rawBoost.FOOD_PER_WORKER = 4
		T.eq(rawBoost.foodPerYear(7, "meat"), 260); T.eq(rawBoost.foodPerYear(1, "fish"), 40)
		rawBoost.FOOD_FREE_WORKERS = 20
		T.eq(rawBoost.foodPerYear(1, "meat"), 1, "15 wanted, none over 20: still one a year")
		T.eq(rawBoost.foodPerYear(2, "meat"), 1, "20 wanted")
		T.eq(rawBoost.foodPerYear(3, "meat"), 20)
		local _, _, needs = apply("coal_mine", { "tools" }, { "coal" }, 3, W)
		T.eq(needs[2].perYear, 20)
	end)
	rawBoost.FOOD_PER_WORKER, rawBoost.FOOD_FREE_WORKERS = saved[1], saved[2]
	assert(ok, err)
end)

-- a small raw industry (P a year) and a small works, as recipe.plan reads them for the card
local function smallPlan(P, steps, raw)
	local rules = { { input = { { 0 } }, output = { [C(raw and "coal" or "food")] = 1 }, capacity = P } }
	if raw then
		return recipe.plan({ { type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 } },
			rules, steps, W, "::/industries/coal_mine/coal_mine.script@updateFn")
	end
	return recipe.plan({ { type = "INPUT_STOCK", cargoType = C("grain"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("food"), capacity = 400 } },
		rules, steps, {}, "::/industries/food_processing_plant/food_processing_plant.script@updateFn")
end
local function lots(needs)
	local out = {}
	for i, n in ipairs(needs or {}) do out[i] = pollution.short(n.cargo) .. "=" .. n.lot end
	return table.concat(out, ",")
end

T.test("raw boost: a works' boost and pollution control keep their lots by the production (max(1, ...), M.RATE cycles); a kind's perYear only where it hands one", function()
	for _, P in ipairs({ 137.5, 150 }) do
		for lv = 1, 3 do
			local plan = smallPlan(P, { [boost.ID] = lv, [pollution.ID] = lv }, false)
			local want = ({ [1] = "chemicals=1", [2] = "chemicals=1", [3] = "chemicals=1,logs=1" })[lv]
			T.eq(lots(plan[pollution.ID].needs), want, "pollution control P " .. P .. " Lv" .. lv)
			local wantB = ({ [1] = P == 150 and "planks=2" or "planks=1", [2] = "planks=3", [3] = "planks=1,coal=2" })[lv]
			T.eq(lots(plan[boost.ID].needs), wantB, "boost P " .. P .. " Lv" .. lv)
		end
	end
	-- a works' need: M.RATE cycles
	T.eq(smallPlan(150, { [boost.ID] = 1 }, false)[boost.ID].needs[1].rate, recipe.RATE)
	-- edge: a kind handing workers without perYear: by the production, at least 1 (no floor by the level any more)
	local kind = { cargoFor = function() return { C("meat") }, nil, { workers = true } end }
	local rules = { { input = { { 0 } }, output = { [C("coal")] = 1 }, capacity = 1 } }
	for _, st in ipairs({ "x", 0, 0.5, -2 }) do
		T.eq(recipe.needs(st, {}, rules, kind, {}, nil)[1].lot, 1, tostring(st))
	end
	T.eq(recipe.needs(nil, {}, rules, kind, {}, nil)[1].lot, 1, "nil")
	T.eq(recipe.needs(4, {}, {}, { cargoFor = kind.cargoFor, share = boost.share }, {}, nil)[1].lot, 1, "no production: 1, the share's floor gone")
	-- an empty list and no rules at all
	T.eq(#recipe.needs(2, {}, {}, { cargoFor = function() return {}, nil, { workers = true } end }, {}, nil), 0)
	-- perYear odd values (nil, a string, 0, negative, a fraction): at least 1, rounded
	for v, want in pairs({ x = 1, [0] = 1, [-5] = 1, [2.4] = 2, [2.5] = 3 }) do
		local pk = { cargoFor = function() return { C("meat") }, nil, { any = true, perYear = function() return v end } end }
		local n = recipe.needs(1, {}, rules, pk, {}, nil)[1]
		T.eq(n.rate, want, tostring(v)); T.eq(n.lot, 1)
	end
	local pnil = { cargoFor = function() return { C("meat") }, nil, { any = true, perYear = function() return nil end } end }
	T.eq(recipe.needs(1, {}, rules, pnil, {}, nil)[1].perYear, 1, "nil")
end)

T.test("raw boost card: a small industry's Lv1 and Lv2 options show the tinned food's 8 and 15 a year (the rule's cycles)", function()
	local function opt(step)
		local out = {}
		for i, n in ipairs(smallPlan(137.5, { [boost.ID] = step }, true)[boost.ID].needs) do
			out[i] = { name = pollution.short(n.cargo), perYear = n.perYear }
		end
		return { step = step, cost = 5, upkeep = 1, needs = out, any = true, capacity = rawBoost.capacity(step) }
	end
	local d = { status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 0, any = true, upkeep = 0, options = { opt(1), opt(2) } } } }
	local function tr(k) return view.STRINGS[k] and view.STRINGS[k].en or k end
	local all = view.texts(view.model(d, tr))
	T.truthy(all:find("tinned_food 8", 1, true), all)
	T.truthy(all:find("tinned_food 15", 1, true), all)
	T.truthy(all:find("meat 30", 1, true), all)
end)

T.test("raw boost: a fishing ground takes no fish, a farm no vegetables (its own); the capacity never lowered; none without a personCapacity", function()
	local _, sub, needs = apply("fishing_grounds", { "tools" }, { "fish" }, 2, W)
	T.eq(names(needs), "meat,vegetables,tinned_food")
	T.eq(sub.personCapacity.capacity, 40)
	local _, _, n2 = apply("farm", { "fertilizer" }, { "vegetables", "grain" }, 1, W)
	T.eq(names(n2), "fish,meat,tinned_food")
	-- an original with more places than the level's keeps them
	local _, big = apply("coal_mine", { "tools" }, { "coal" }, 1, W, 200)
	T.eq(big.personCapacity.capacity, 200)
	-- no workers at all (another mod's well): the food all the same, no capacity made up
	local _, none, n3, why = apply("coal_mine", { "tools" }, { "coal" }, 3, W, false)
	T.eq(why, nil); T.eq(#n3, 4); T.eq(none.personCapacity, nil)
end)

T.test("raw boost: another mod's raw industry (no inputs a rule uses) - the same food and capacity", function()
	local r, _ = rawResult("my_mine", {}, { "stone" })
	local sub = recipe.industrySub(r)
	local ctx = recipe.context("othermod::/industries/my_mine/my_mine.script@updateFn", sub)
	T.eq(boost.groupOf(sub.stocks, ctx), groups.RAW)
	local _, needs = recipe.apply(r, 4, boost, W, ctx)
	T.eq(names(needs), "fish,meat,vegetables,tinned_food")
	T.eq(recipe.industrySub(r).personCapacity.capacity, 60)
end)

T.test("raw boost: without the key (an older save, a menu placement) the bridge of before - group B's cargo, the capacity left vanilla's", function()
	local _, sub, needs = apply("coal_mine", { "tools" }, { "coal" }, 3, {})
	T.eq(names(needs), "planks")
	T.eq(sub.personCapacity.capacity, 20)
	local _, sub2, n2 = apply("coal_mine", { "tools" }, { "coal" }, 3, { [rawBoost.MODE_KEY] = rawBoost.BRIDGE })
	T.eq(names(n2), "planks"); T.eq(sub2.personCapacity.capacity, 20)
	local _, sub3, n3 = apply("coal_mine", { "tools" }, { "coal" }, 3, nil)
	T.eq(names(n3), "planks"); T.eq(sub3.personCapacity.capacity, 20)
	-- a works with the key is a works
	local works = { { type = "INPUT_STOCK", cargoType = C("logs") }, { type = "OUTPUT_STOCK", cargoType = C("planks") } }
	-- (its building material as the construction script chooses it without the map)
	T.eq(names(boost.cargoFor(1, works, W, { industry = "industry/saw_mill.con", stocks = works })), "chemicals")
end)

T.test("raw boost: the switches - FOOD_OR sets (one rule, a set a food, M.RATE cycles), SET_CAPACITY off, WORKERS_BOOST_FACTOR into the result's metadata", function()
	local saved = { rawBoost.FOOD_OR, rawBoost.SET_CAPACITY, rawBoost.WORKERS_BOOST_FACTOR }
	local ok, err = pcall(function()
		rawBoost.FOOD_OR = "sets"
		local _, sub, needs = apply("coal_mine", { "tools" }, { "coal" }, 2, W)
		local n, ours = 0, nil
		for _, rule in ipairs(sub.rules) do
			if boost.isOurs(rule) then n = n + 1; ours = rule end
		end
		T.eq(n, 1, "one rule")
		T.eq(#ours.input, 4, "a set a food")
		T.eq(ours.capacity, recipe.RATE)
		-- the year's amount over M.RATE cycles: meat 30 -> 8 a cycle (32), tinned 15 -> 4 (16)
		local lots = {}
		for i, nd in ipairs(needs) do lots[i] = nd.lot .. "x" .. nd.rate; T.eq(ours.input[i][i + 1], nd.lot) end
		T.eq(table.concat(lots, ","), "15x4,8x4,15x4,4x4")
		rawBoost.SET_CAPACITY = false
		local _, sub2 = apply("coal_mine", { "tools" }, { "coal" }, 2, W)
		T.eq(sub2.personCapacity.capacity, 20)
		rawBoost.SET_CAPACITY = true
		rawBoost.WORKERS_BOOST_FACTOR = 2
		local r3 = apply("coal_mine", { "tools" }, { "coal" }, 2, W)
		T.eq(r3.metadata.workersBoostFactor, 2)
	end)
	rawBoost.FOOD_OR, rawBoost.SET_CAPACITY, rawBoost.WORKERS_BOOST_FACTOR = saved[1], saved[2], saved[3]
	assert(ok, err)
end)

T.test("raw boost: the running industry - our rules a food read as one boost, every food stock its stocks, each its rule's rate; running on any one; the sets form too", function()
	local _, sub = apply("coal_mine", { "tools" }, { "coal" }, 1, W)
	local ours = {}
	for i, rule in ipairs(sub.rules) do if boost.isOurs(rule) then ours[#ours + 1] = i end end
	local now = 1000
	-- the second food's rule alone running (one food delivered) is the boost running
	local live = recipe.live(sub.rules, { [ours[2]] = { { time = 900, interval = 200 } } }, now)
	T.eq(live.boost, ours[1]); T.eq(live.boostRunning, true); T.eq(live.boostFood, true)
	local pos = {}
	for j, lot in pairs(live.boostInputs) do pos[#pos + 1] = j .. "=" .. lot .. "x" .. tostring(live.boostRates[j]) end
	table.sort(pos)
	T.eq(table.concat(pos, ","), "2=1x30,3=1x15,4=1x30,5=1x8", "every food's input position, one a cycle at its rate")
	T.eq(live.vanilla, nil, "the tools booster not running")
	-- none running: not running
	T.eq(recipe.live(sub.rules, {}, now).boostRunning, false)
	-- the sets form: one rule, every set a food, M.RATE cycles
	local saved = rawBoost.FOOD_OR
	rawBoost.FOOD_OR = "sets"
	local _, sub2 = apply("coal_mine", { "tools" }, { "coal" }, 1, W)
	rawBoost.FOOD_OR = saved
	local idx
	for i, rule in ipairs(sub2.rules) do if boost.isOurs(rule) then T.eq(idx, nil, "one rule"); idx = i end end
	local l2 = recipe.live(sub2.rules, { [idx] = { { time = 900, interval = 200 } } }, now)
	T.eq(l2.boost, idx); T.eq(l2.boostRunning, true)
	local n = 0
	for j in pairs(l2.boostInputs) do n = n + 1; T.eq(l2.boostRates[j], recipe.RATE) end
	T.eq(n, 4)
end)

T.test("raw boost: two foods in stock and running - the boost once (the workers script's productivity is not doubled), each food at its own rate", function()
	-- the workers script asks only whether any food rule runs (rawBoostOf: food = true)
	T.near(rawBoost.productivity(true, 2, true, boost.STEPS[3].boost), 2 * 1.75, 1e-12)
	local _, sub = apply("coal_mine", { "tools" }, { "coal" }, 3, W)
	local ours = {}
	for i, rule in ipairs(sub.rules) do if boost.isOurs(rule) then ours[#ours + 1] = i end end
	local both = recipe.live(sub.rules, { [ours[1]] = { { time = 900, interval = 200 } }, [ours[2]] = { { time = 950, interval = 200 } } }, 1000)
	local one = recipe.live(sub.rules, { [ours[2]] = { { time = 950, interval = 200 } } }, 1000)
	T.eq(both.boostRunning, true); T.eq(one.boostRunning, true)
	-- the pollution factor of the level the same, one food or two
	local lv = { 10, 250, 500, 750 }
	both.workersOn, one.workersOn = true, true
	T.near(recipe.factor(0, lv, both, 3), recipe.factor(0, lv, one, 3), 1e-12)
	-- the rates differ by food: fish 90 and meat 45 cycles a year at Lv3
	T.eq(sub.rules[ours[1]].capacity, 90); T.eq(sub.rules[ours[2]].capacity, 45)
end)

T.test("raw boost: pollution control passes over the foods, not the bridge's planks, when the boost is U6's", function()
	-- a forest (logs): slot 2's candidates logs, sawdust, planks, fertilizer
	local own = { { type = "INPUT_STOCK", cargoType = C("machines") }, { type = "OUTPUT_STOCK", cargoType = C("logs") } }
	local made = function(c) return pollution.short(c) == "planks" or pollution.short(c) == "clay" end
	local function slot2(workersOn)
		return choice.resolve({ group = groups.RAW, listGroup = groups.RAW, stocks = own, boost = 1, pollution = 3, made = made, workers = workersOn }).slots[2]
	end
	T.eq(slot2(true), "planks", "free under U6")
	T.truthy(slot2(false) ~= "planks", "the bridge asks planks itself")
	-- the construction script tells it by the params
	local p = { [boost.PARAM_KEY] = boost.paramValue(1), [pollution.PARAM_KEY] = pollution.paramValue(3), [rawBoost.MODE_KEY] = rawBoost.WORKERS }
	local built = choice.build(p, own, { industry = "industry/forest.con", stocks = own }, {})
	T.truthy(built.slots[2] ~= nil)
	-- the mode goes with the rebuild's params, only when there is one
	T.eq(choice.params({ rawMode = rawBoost.WORKERS })[rawBoost.MODE_KEY], rawBoost.WORKERS)
	T.eq(choice.params({})[rawBoost.MODE_KEY], nil)
end)

------------------------------------------------------------------------
-- the card
------------------------------------------------------------------------

local function tr(k) return view.STRINGS[k] and view.STRINGS[k].en or k end

T.test("raw boost card: no workers line of its own, a level's workers needed and the food's rule, no trade volume bar; a short of every food says 'no food'", function()
	local food = { { name = "Fish", perYear = 12 }, { name = "Meat", perYear = 6 } }
	local d = { status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10,
			live = { running = false, stocks = { { name = "Fish", count = 0, capacity = 100, lot = 3 }, { name = "Meat", count = 0, capacity = 100, lot = 2 } } },
			workers = { capacity = 30, visitors = 12, need = 15 },
			options = { { step = 2, cost = 5, upkeep = 1, needs = food, any = true, capacity = 40 } } } } }
	local m = view.model(d, tr)
	local all = view.texts(m)
	-- the arrivals are vanilla's workers row: no line of ours for them
	T.eq(all:find("arrived in the last two years", 1, true), nil, all)
	T.eq(view.STRINGS.workers_now, nil); T.eq(view.STRINGS.workers_short_food, nil); T.eq(view.STRINGS.any_food, nil)
	T.truthy(all:find("Not enough workers (20 needed at this level).", 1, true), all)
	T.truthy(all:find("Not working: no food delivered (any one of Fish, Meat).", 1, true), all)
	T.eq(all:find("Required trade volume", 1, true), nil, "no gate bar")
	-- the how: workers and food
	local card = m.cards[1]
	T.eq(card.how[1], view.STRINGS.gated_how_boost_raw.en); T.eq(card.how[2], view.STRINGS.gated_how_workers.en)
	-- the level up is open with no bank at all
	local b
	for _, x in ipairs(view.buttons(m)) do if x.step == 2 then b = x end end
	T.eq(b.enabled, true, tostring(b.tip))
end)

T.test("raw boost card: an older save's bridge note; workers unreadable or missing - no line, nothing raises, no food rule", function()
	local d = { status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 2, bridge = true, upkeep = 10, live = { running = true, stocks = {} },
			workers = { capacity = nil, visitors = 3 }, options = {} } } }
	local all = view.texts(view.model(d, tr))
	T.truthy(all:find(view.STRINGS.raw_bridge.en, 1, true), all)
	T.eq(all:find("arrived in the last two years", 1, true), nil)
	-- the bridge's cargo is no food: no food rule
	T.eq(all:find(view.STRINGS.food_rule.en, 1, true), nil, all)
	d.sections[1].workers = { capacity = 50 }
	all = view.texts(view.model(d, tr))
	T.eq(all:find("arrived in the last two years", 1, true), nil, all)
	d.sections[1].workers = "x"
	view.model(d, tr)
	d.sections[1].workers = T.mock.userdata({ visitors = 1 })
	view.model(d, tr)
	-- a works' card has none of it
	local works = view.texts(view.model({ status = "ok", construction = 1, group = groups.B, balance = 1e9,
		sections = { { kind = "boost", status = "ok", step = 0, options = {} } } }, tr))
	T.eq(works:find("arrived in the last two years", 1, true), nil)
	-- nor a works' level up with any cargo (no capacity, no "or"): no
	-- workers line, no food rule
	works = view.texts(view.model({ status = "ok", construction = 1, group = groups.B, balance = 1e9,
		sections = { { kind = "boost", status = "ok", step = 1, upkeep = 10, live = { running = true, stocks = { { name = "Coal", count = 5, capacity = 10 } } },
			options = { { step = 2, cost = 5, upkeep = 1, needs = { { name = "Coal", perYear = 3 }, { name = "Iron", perYear = 2 } } } } } } }, tr))
	T.eq(works:find(view.STRINGS.food_rule.en, 1, true), nil, works)
	T.eq(works:find("This level needs", 1, true), nil, works); T.eq(works:find("Not enough workers", 1, true), nil, works)
end)

-- the buy section of a raw industry's boost: one level offered (40 places,
-- 20 needed) with these arrivals
local function buyModel(visitors, needs, any)
	needs = needs or { { name = "Fish", perYear = 12 }, { name = "Meat", perYear = 6 } }
	if any == nil then any = true end
	return view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 0,
			workers = { capacity = 20, visitors = visitors, need = 10 },
			options = { { step = 1, cost = 5, upkeep = 1, needs = needs, any = any, capacity = 40 } } } } }, tr)
end
local function buyItem(m)
	for _, part in ipairs(m.cards[1].parts) do for _, b in ipairs(part) do if b.t == "buy" then return b.items[1] end end end
end

T.test("raw boost card: a level to buy says its workers - white while the arrivals reach it (or are unreadable), yellow when short; the button stays", function()
	local need = rawBoost.workersNeeded(40)
	T.eq(need, 20)
	local white = "This level needs 20 workers."
	local yellow = "Not enough workers (20 needed at this level)."
	for _, v in ipairs({ 25, 20, false }) do
		local it = buyItem(buyModel(v or nil))
		T.eq(it.workers.text, white, tostring(v)); T.eq(it.workers.warn, nil, tostring(v))
		T.eq(it.button.enabled, true)
	end
	for _, v in ipairs({ 19, 0 }) do
		local it = buyItem(buyModel(v))
		T.eq(it.workers.text, yellow, tostring(v)); T.eq(it.workers.warn, true)
		-- not a reason in the tooltip: buying ahead of the workers is allowed
		T.eq(it.button.enabled, true); T.eq(tostring(it.button.tip or ""):find("workers", 1, true), nil)
	end
	-- odd arrivals read as unreadable: white
	T.eq(buyItem(buyModel("x")).workers.warn, nil)
	-- ja
	local function trJa(k) return view.STRINGS[k] and view.STRINGS[k].ja or k end
	local m = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 0, workers = { capacity = 20, visitors = 3 },
			options = { { step = 1, cost = 5, upkeep = 1, needs = {}, capacity = 40 } } } } }, trJa)
	T.eq(buyItem(m).workers.text, "労働者が足りません（このレベルには 20人が要ります）。")
	T.eq(view.STRINGS.workers_level.ja, "このレベルには労働者が {1}人要ります。")
end)

T.test("raw boost card: the food's rule under a level to buy only with an 'or' of more than one food", function()
	T.eq(buyItem(buyModel(30)).food, view.STRINGS.food_rule.en)
	T.eq(buyItem(buyModel(30, { { name = "Fish", perYear = 12 } })).food, nil, "one food")
	T.eq(buyItem(buyModel(30, nil, false)).food, nil, "no 'or'")
	-- in reading order: the workers line, then the rule
	local all = view.texts(buyModel(5))
	local a, b = all:find("Not enough workers", 1, true), all:find(view.STRINGS.food_rule.en, 1, true)
	T.truthy(a and b and a < b, all)
end)

T.test("raw boost card widgets: a level's short workers drawn as the trade volume's short (text alone, annotation and warning, no icon), enough as a white annotation, then the food's rule", function()
	local function drawn(m)
		local B = T.mock.builtin()
		local found, icons = {}, 0
		local function walk(t, warnBox)
			if type(t) ~= "table" then return end
			local inWarn = warnBox or (t.meta and tostring(t.meta.class) == "aom-upg-warn")
			if t.w == "TextView" then found[#found + 1] = { text = t.text, class = tostring(t.meta and t.meta.class), warn = inWarn } end
			if t.w == "ImageView" and t.path == view.ICONS.warning then icons = icons + 1 end
			for k, v in pairs(t) do if k ~= "meta" and type(v) == "table" then walk(v, inWarn) end end
		end
		for _, c in ipairs(view.cards(B.b, m, {})) do for _, ch in ipairs(c.children) do walk(B.tree(ch)) end end
		local by = {}
		for _, f in ipairs(found) do by[f.text] = f end
		return by, icons
	end
	local by, icons = drawn(buyModel(5))
	local w = by["Not enough workers (20 needed at this level)."]
	T.truthy(w and not w.warn, "not in a warning box")
	T.eq(icons, 0, "no warning icon")
	-- (the walk sees the icon where the card has one: the fitted boost short of workers)
	local _, fittedIcons = drawn(view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = true, stocks = {} },
			workers = { capacity = 30, visitors = 3, need = 15 }, options = {} } } }, tr))
	T.eq(fittedIcons, 1, "the fitted warning's icon")
	T.truthy(w.class:find("font-scale-annotation", 1, true), w.class); T.truthy(w.class:find("warning", 1, true), w.class)
	local f = by[view.STRINGS.food_rule.en]
	T.truthy(f and not f.warn, "the rule drawn, not a warning")
	T.truthy(f.class:find("font-scale-annotation", 1, true)); T.eq(f.class:find("aom-note", 1, true), nil, "white, not grey")
	T.eq(f.class:find("warning", 1, true), nil)
	by = drawn(buyModel(30))
	w = by["This level needs 20 workers."]
	T.truthy(w and not w.warn, "not a warning")
	T.truthy(w.class:find("font-scale-annotation", 1, true)); T.eq(w.class:find("warning", 1, true), nil); T.eq(w.class:find("aom-note", 1, true), nil)
end)

------------------------------------------------------------------------
-- the game script (the mock world: a farm, a raw industry by its file)
------------------------------------------------------------------------

local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local ALL = { "emission_factors", "industry_upgrades" }
local MODULES = { "hummer_age_of_mobility::/features/industry_upgrades/world.lua" }
local FARM = "industries/farm/farm.con"
local function readAll(w, ind)
	local s = T.worker(ALL, w, { modules = MODULES })
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
end
local function applyKind(w, c, kind, step)
	T.worker(ALL, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY, { construction = c, kind = kind, step = step })
end
local function send(w) T.worker(ALL, w, { modules = MODULES }).update(nil, w.state, 1) end
local function sectionOf(w, ind, id)
	local cards = readAll(w, ind).cards
	for _, c in ipairs(cards) do if c.id == id then return c end end
end

T.test("raw boost game script: a farm's level up asks no trade volume, carries the mode 'workers'; a works' is still held by its bank", function()
	local w = H.world2()
	w.industry(600, 500, 0, { fileName = FARM })
	-- no food made on the map: refused, every food named (an "or": held
	-- back only when none is made)
	applyKind(w, 500, "boost", 1)
	T.eq(w.logsWith("no industry on the map makes N:fish, N:meat, N:vegetables, N:tinned_food"), 1)
	-- one of them made (tinned food) is enough
	w.makerOut[C("tinned_food")] = 1
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, "sent without any trade volume: " .. table.concat(w.logs or {}, " | "))
	local p = w.rebuilds[1].params
	T.eq(boost.step(p), 1)
	T.eq(p[rawBoost.MODE_KEY], rawBoost.WORKERS)
	w.build()
	send(w)
	T.eq(w.logsWith("shipping spent"), 0, "no bank spent")
	-- a chemical plant (a works): refused for its trade volume
	w.industry(700, 650, 0)
	applyKind(w, 650, "boost", 1)
	T.eq(w.logsWith("not enough shipped"), 1)
	-- the card: no gate bar, the workers line asked (nothing readable here: none shown)
	local card = sectionOf(w, 600, "boost")
	for _, part in ipairs(card.parts) do for _, b in ipairs(part) do T.truthy(b.t ~= "gate", "no gate bar") end end
	T.eq(card.how[1], view.STRINGS.gated_how_boost_raw.en)
end)

T.test("raw boost game script: an older save's bridge (no key) kept through storage's rebuild, moved to U6 by the boost's level up", function()
	local w = H.world2()
	w.year = 1925
	w.makerOut[C("fish")] = 1
	w.industry(600, 500, 0, { fileName = FARM, boost = 2, choices = { [choice.MATERIAL_KEY] = choice.NONE } })
	local card = sectionOf(w, 600, "boost")
	T.truthy(view.texts({ cards = { card } }):find(view.STRINGS.raw_bridge.en, 1, true), "the card says it")
	applyKind(w, 500, "storage", 1)
	send(w)
	T.eq(#w.rebuilds, 1)
	T.eq(w.rebuilds[1].params[rawBoost.MODE_KEY], rawBoost.BRIDGE, "kept as it was built")
	w.build()
	send(w)
	-- the boost's level up: U6's, no trade volume
	applyKind(w, 500, "boost", 3)
	send(w)
	T.eq(#w.rebuilds, 2, "the level up sent")
	T.eq(w.rebuilds[2].params[rawBoost.MODE_KEY], rawBoost.WORKERS)
	T.eq(boost.step(w.rebuilds[2].params), 3)
end)

-- the clock the game script reads (os.time), as industry_upgrades_test.lua
local realTime, clock = os.time, 1000
local function withClock(fn)
	os.time = function() return clock end
	local ok, err = pcall(fn)
	os.time = realTime
	if not ok then error(err, 0) end
end
local function month(w, t) clock = clock + 2; w.gameTime = t; send(w) end

T.test("raw boost game script: the month's trade volume - a raw industry's bank neither filled nor cut (an older save's kept), a works' saves on", function()
	withClock(function()
		local w = H.world2()
		w.industry(600, 500, 0, { fileName = FARM, boost = 2 })
		w.industry(700, 650, 0)
		w.state.data = { core = {}, f = { industry_upgrades = { emissionFactors = {}, known = {}, jobs = {}, bank = { ["500"] = { years = 9, seed = 5000 } } } }, v = { industry_upgrades = 1 } }
		send(w)
		w.shipped[600] = { [C("dyes")] = 10000 }
		w.shipped[700] = { [C("dyes")] = 10000 }
		month(w, 100)
		local b = w.state.data.f.industry_upgrades.bank
		T.near(b["500"].years, 9, 1e-9, "the raw one untouched (not cut to a cap of 0)")
		T.truthy(b["650"] and b["650"].years > 0, "the works saves")
		T.eq(w.logsWith("trade volume of"), 0, "no cut said")
	end)
end)

T.test("raw boost game script: removing an older save's bridge, and a bridge's level down - U6's mode, the move in the request's line", function()
	local w = H.world2()
	w.year = 1925
	w.makerOut[C("fish")] = 1
	w.industry(600, 500, 0, { fileName = FARM, boost = 2 })
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1)
	T.eq(w.rebuilds[1].params[rawBoost.MODE_KEY], rawBoost.WORKERS, "a level down leaves the bridge")
	T.eq(w.logsWith("raw boost workers (was bridge)"), 1)
	local w2 = H.world2()
	w2.industry(600, 500, 0, { fileName = FARM, boost = 2 })
	applyKind(w2, 500, "boost", 0)
	send(w2)
	T.eq(#w2.rebuilds, 1)
	T.eq(w2.rebuilds[1].params[rawBoost.MODE_KEY], rawBoost.WORKERS, "removed: the next fitting is U6's")
	T.eq(boost.step(w2.rebuilds[1].params), 0)
end)

T.test("raw boost game script: GATED on (the switch) - a raw industry's level up waits for its trade volume again, its card shows the bar", function()
	local saved = rawBoost.GATED
	rawBoost.GATED = true
	local ok, err = pcall(function()
		local w = H.world2()
		w.makerOut[C("fish")] = 1
		w.industry(600, 500, 0, { fileName = FARM })
		applyKind(w, 500, "boost", 1)
		T.eq(w.logsWith("not enough shipped"), 1)
		local card = sectionOf(w, 600, "boost")
		local gate = false
		for _, part in ipairs(card.parts) do for _, b in ipairs(part) do if b.t == "gate" then gate = true end end end
		T.truthy(gate, "the gate bar")
		T.eq(card.how[3], view.STRINGS.gated_how_gate.en)
	end)
	rawBoost.GATED = saved
	assert(ok, err)
end)

T.test("raw boost: the table of 2026-11-21 - workers and food: bonus x boost; workers only: bonus; no workers: neither (food or not)", function()
	T.near(rawBoost.productivity(true, 2, true, 0.25), 2.5, 1e-12)
	T.near(rawBoost.productivity(true, 1.7, true, 3.0), 6.8, 1e-12, "level 7")
	T.eq(rawBoost.productivity(true, 2, false, 0.25), 2)
	T.eq(rawBoost.productivity(false, 2, true, 0.25), 1.0)
	T.eq(rawBoost.productivity(false, 2, false, 0.25), 1.0)
	-- odd inputs
	T.eq(rawBoost.productivity(true, nil, true, 0.5), 1.5)
	T.eq(rawBoost.productivity(true, 2, true, nil), 2)
	T.eq(rawBoost.productivity(true, 2, true, 0), 2)
end)

T.test("raw boost: the running food read as the boost's (before pollution control's range), its pollution only with the workers", function()
	local _, sub = apply("coal_mine", { "tools" }, { "coal" }, 2, W)
	local idx
	for i, rule in ipairs(sub.rules) do if boost.isOurs(rule) and not idx then idx = i end end
	local live = recipe.live(sub.rules, { [idx] = { { time = 900, interval = 200 } } }, 1000)
	T.eq(live.boost, idx); T.eq(live.boostFood, true); T.eq(live.ours, nil, "not pollution control's")
	local lv = { 10, 250, 500, 750 }
	-- with the workers: the level's pollution, vanilla's booster step out
	live.workersOn = true
	T.near(recipe.factor(0, lv, live, 2), boost.pollution(2) * 0.5, 1e-9)
	-- food without workers: no boost, so the step the food's booster lifts is taken out alone
	live.workersOn = false
	T.near(recipe.factor(0, lv, live, 2), 0.5, 1e-9)
	-- nothing running: vanilla
	local idle = recipe.live(sub.rules, {}, 1000)
	T.eq(recipe.factor(0, lv, idle, 2), nil)
	-- a works' boost is not food
	T.eq(recipe.live({ { booster = true, boostFactor = boost.boostFactor(2), input = { { 1 } } } }, {}, 1).boostFood, nil)
end)

T.test("raw boost card: the workers short - the boost 'not working' with a yellow line, the food line too when none came; the food's rule under the rows always", function()
	local function model(visitors, running, counts)
		local stocks = {}
		for i, n in ipairs({ "Fish", "Meat" }) do stocks[i] = { name = n, count = counts[i], capacity = 100, lot = 2 } end
		return view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
			{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = running, stocks = stocks },
				workers = { capacity = 30, visitors = visitors, need = 15 }, options = {} } } }, tr)
	end
	local function on(m)
		for _, part in ipairs(m.cards[1].parts) do for _, b in ipairs(part) do if b.t == "boosters" then return b.on end end end
	end
	-- the food's rule: a white annotation right after the booster rows,
	-- before the upkeep
	local function rulePlace(m)
		local part = m.cards[1].parts[#m.cards[1].parts]
		local rows, rule, up
		for i, b in ipairs(part) do
			if b.t == "boosters" then rows = i end
			if b.t == "text" and b.text == view.STRINGS.food_rule.en then rule = i; T.eq(b.class, "ann"); T.eq(b.muted, nil) end
			if b.t == "upkeep" then up = up or i end
		end
		return rows, rule, up
	end
	-- workers short, food eaten: not working, the line (the need alone), the rule
	local m = model(12, true, { 50, 0 })
	local all = view.texts(m)
	T.eq(on(m), false)
	T.truthy(all:find("Not working: not enough workers (15 needed).", 1, true), all)
	T.eq(all:find("arrived in the last two years", 1, true), nil)
	T.eq(all:find("no food delivered", 1, true), nil)
	local rows, rule, up = rulePlace(m)
	T.truthy(rows and rule == rows + 1 and up == rule + 1, tostring(rows) .. " " .. tostring(rule) .. " " .. tostring(up))
	T.eq(view.STRINGS.workers_short.ja, "労働者が足りないため、効いていません（{1}人が要ります）。")
	-- both short: both lines, the rule still
	all = view.texts(model(3, false, { 0, 0 }))
	T.truthy(all:find("not enough workers", 1, true)); T.truthy(all:find("no food delivered (any one of Fish, Meat)", 1, true))
	T.truthy(all:find(view.STRINGS.food_rule.en, 1, true))
	-- workers enough, no food: the food line alone
	all = view.texts(model(20, false, { 0, 0 }))
	T.eq(all:find("not enough workers", 1, true), nil); T.truthy(all:find("no food delivered", 1, true))
	-- both there: working, no warning
	m = model(20, true, { 50, 0 })
	T.eq(on(m), true); T.eq(view.texts(m):find("Not working", 1, true), nil); T.eq(view.texts(m):find("not enough workers", 1, true), nil)
	T.truthy(select(2, rulePlace(m)), "the rule while working too")
	-- no rows of food drawn: no rule (the booster gone, or one food alone)
	m = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = false, missing = true, stocks = {} },
			workers = { capacity = 30, visitors = 20, need = 15 }, options = {} } } }, tr)
	T.eq(view.texts(m):find(view.STRINGS.food_rule.en, 1, true), nil, "missing")
	m = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = true, stocks = { { name = "Fish", count = 50, capacity = 100, lot = 2 } } },
			workers = { capacity = 30, visitors = 20, need = 15 }, options = {} } } }, tr)
	T.eq(view.texts(m):find(view.STRINGS.food_rule.en, 1, true), nil, "one food row")
	-- the arrivals unreadable: not taken as short
	m = model(nil, true, { 50, 0 })
	T.eq(on(m), true)
end)

------------------------------------------------------------------------
-- the workers script: vanilla's, keeping as many arrivals as the capacity
------------------------------------------------------------------------

T.test("workers history: max(20, capacity) - vanilla's 20 kept for 20 places, 150 for 150, nil 20; HISTORY vanilla always 20", function()
	T.eq(rawBoost.historyCap(20), 20); T.eq(rawBoost.historyCap(150), 150); T.eq(rawBoost.historyCap(10), 20)
	T.eq(rawBoost.historyCap(nil), 20); T.eq(rawBoost.historyCap("x"), 20)
	local saved = rawBoost.HISTORY
	rawBoost.HISTORY = "vanilla"
	T.eq(rawBoost.historyCap(150), 20)
	rawBoost.HISTORY = saved
end)

-- a world for the workers script: industries with a person capacity, the
-- state a table, vanilla's productivity util as the base has it
local function workersWorld(caps)
	local comps = {}
	for e, cap in pairs(caps) do comps[e] = { PERSON_CAPACITY = { capacity = cap }, STOCK_LIST = { modifiers = { productivity = 1.0 } } } end
	comps[0] = { GAME_TIME = { gameTime = 100000 } }
	local sent = {}
	local fakeApi = {
		type = { ComponentType = { PERSON_CAPACITY = "PERSON_CAPACITY", TOWN_BUILDING = "TOWN_BUILDING", GAME_TIME = "GAME_TIME", STOCK_LIST = "STOCK_LIST", SIM_PERSON = "SIM_PERSON" },
			StockList = { Modifiers = { new = function() return {} end } }, enum = { MoveMode = { LINES = 3 } } },
		engine = {
			getComponent = function(e, t) return comps[e] and comps[e][t] or nil end,
			entityExists = function(e) return comps[e] ~= nil end,
			util = { getWorld = function() return 0 end },
		},
		cmd = { makeStockListSetModifiersCmd = function(e, m) return { e = e, p = m.productivity } end, sendCommand = function(c) sent[#sent + 1] = c end },
	}
	local util = { workersTimeIntervalMax = 50000 }
	function util.isIndustryWorkersBoosted(e, n)
		if n == 0 then return false end
		return n >= comps[e].PERSON_CAPACITY.capacity * 0.5
	end
	function util.getIndustryProductivity(e) return comps[e].STOCK_LIST.modifiers.productivity end
	function util.getPersonCapacityPotentialBoost() return 2 end
	local deps = { api = fakeApi, productivity = util, entityUtil = { entityEquals = function(a, b) return a.id == b.id end, makeEntityAndRevision = function(e) return { id = e } end } }
	local data = { industriesState = {} }
	local state = { subs = {} }
	function state:hasEventSubscriptions() return #self.subs > 0 end
	function state:subscribeToEvent(n) self.subs[#self.subs + 1] = n end
	function state:get() return data end
	function state:set(v) data = v end
	return { deps = deps, state = state, data = function() return data end, sent = sent, comps = comps }
end
local function visitors(from, n, t)
	local out = {}
	for i = 1, n do out[i] = { time = t or 90000, entity = { id = from + i } } end
	return out
end

T.test("workers script: 20 places count as vanilla (5 new + 15 of the 30 kept); 100 places keep all 35 and get the bonus at 50", function()
	local x = workersWorld({ [10] = 20, [11] = 100 })
	local d = x.data()
	d.industriesState[10] = { lastVisitors = visitors(0, 30, 95000), pendingVisitors = visitors(1000, 5, 99000) }
	d.industriesState[11] = { lastVisitors = visitors(0, 30, 95000), pendingVisitors = visitors(1000, 5, 99000) }
	workers.update(nil, x.state, 1, x.deps)
	T.eq(#x.data().industriesState[10].lastVisitors, 20, "vanilla's KeepHistoryCount at 20 places")
	T.eq(#x.data().industriesState[11].lastVisitors, 35)
	-- 20 places: 20 >= 10 boosted; 100: 35 < 50 not
	local by = {}
	for _, c in ipairs(x.sent) do by[c.e] = c.p end
	T.eq(by[10], 2); T.eq(by[11], nil)
	-- 20 more arrive at the large one: 55 kept, the bonus at 50
	x.data().industriesState[11].pendingVisitors = visitors(2000, 20, 99500)
	workers.update(nil, x.state, 1, x.deps)
	T.eq(#x.data().industriesState[11].lastVisitors, 55)
	T.eq(x.sent[#x.sent].e, 11); T.eq(x.sent[#x.sent].p, 2)
	T.eq(x.state.subs[1], "OnToArriveAtDestination")
end)

T.test("workers script: old arrivals cut by the two years; a returning worker counted once; dt 0, no state, a gone industry; arrivals only by line", function()
	local x = workersWorld({ [10] = 100 })
	local d = x.data()
	-- 10 within the window, 10 older than it (cutoff 50000), one of the new is an old one again
	local last = visitors(0, 10, 60000)
	for _, v in ipairs(visitors(100, 10, 40000)) do last[#last + 1] = v end
	d.industriesState[10] = { lastVisitors = last, pendingVisitors = { { time = 99000, entity = { id = 3 } } } }
	d.industriesState[99] = { lastVisitors = {}, pendingVisitors = {} }
	workers.update(nil, x.state, 0, x.deps)
	T.eq(#x.data().industriesState[10].lastVisitors, 20, "dt 0: nothing done")
	workers.update(nil, x.state, 1, x.deps)
	T.eq(#x.data().industriesState[10].lastVisitors, 10, "1 new (id 3, the old one dropped) + 9 within the window")
	T.eq(x.data().industriesState[99], nil, "a gone industry forgotten")
	-- no state at all
	local y = workersWorld({})
	y.state.get = function() return nil end
	workers.update(nil, y.state, 1, y.deps)
	-- an arrival by line at an industry, one on foot, one at a town building
	local z = workersWorld({ [10] = 30, [12] = 30 })
	z.comps[12].TOWN_BUILDING = {}
	z.comps[501] = { SIM_PERSON = { targetOrAtEntity = 10, lastMoveMode = 3 } }
	z.comps[502] = { SIM_PERSON = { targetOrAtEntity = 10, lastMoveMode = 0 } }
	z.comps[503] = { SIM_PERSON = { targetOrAtEntity = 12, lastMoveMode = 3 } }
	workers.handleEvent(nil, z.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = { 501, 502, 503 } }, z.deps)
	local st = z.data().industriesState
	T.eq(#st[10].pendingVisitors, 1); T.eq(st[10].pendingVisitors[1].entity.id, 501)
	T.eq(st[12], nil)
	-- another event leaves the state alone
	workers.handleEvent(nil, z.state, "", "Other", "x", {}, z.deps)
end)

T.test("workers script modifier: the base's industry_workers.gs pointed at AoM's copy; ours again; another mod's left alone; other scripts untouched", function()
	local function gs() return { updateScript = { fileName = "industry_workers.script@update" }, handleEventScript = { fileName = "industry_workers.script@handleEvent" } } end
	local out, what = workers.patch("::/industries/industry_workers.gs", gs())
	T.eq(what, "wrapped")
	T.eq(out.updateScript.fileName, workers.OWN.update); T.eq(out.handleEventScript.fileName, workers.OWN.handleEvent)
	T.eq(select(2, workers.patch("::/industries/industry_workers.gs", out)), "again")
	T.eq(select(2, workers.patch("industries/industry_workers.gs.lua", gs())), "wrapped")
	-- absolute base references too
	local abs = { updateScript = { fileName = "::/industries/industry_workers.script@update" }, handleEventScript = { fileName = "::/industries/industry_workers.script@handleEvent" } }
	T.eq(select(2, workers.patch("::/industries/industry_workers.gs", abs)), "wrapped")
	-- Industry Upgrades' own worker script: left alone, both
	local iu = gs()
	iu.updateScript.fileName = "industry_upgrades::/workers.script@update"
	local o2, w2, ref = workers.patch("::/industries/industry_workers.gs", iu)
	T.eq(w2, "foreign"); T.eq(ref, "industry_upgrades::/workers.script@update")
	T.eq(o2.handleEventScript.fileName, "industry_workers.script@handleEvent", "not split")
	-- swapped references are another's too
	local sw = { updateScript = { fileName = "industry_workers.script@handleEvent" }, handleEventScript = { fileName = "industry_workers.script@handleEvent" } }
	T.eq(select(2, workers.patch("::/industries/industry_workers.gs", sw)), "foreign")
	-- not the workers script
	T.eq(select(2, workers.patch("::/game_mechanics/emission/emissions.gs", gs())), nil)
	T.eq(select(2, workers.patch("::/myindustries/industry_workers.gs", gs())), nil)
	T.eq(select(2, workers.patch(nil, gs())), nil); T.eq(workers.patch("::/industries/industry_workers.gs", nil), nil)
	-- no entries at all: ours put in
	local e, we = workers.patch("::/industries/industry_workers.gs", {})
	T.eq(we, "wrapped"); T.eq(e.updateScript.fileName, workers.OWN.update)
	-- the script file exports both
	local chunk = assert(loadfile(T.root .. "/content/features/industry_upgrades/workers.script.lua"))
	chunk()
	local fns = data()
	T.eq(type(fns.update), "function"); T.eq(type(fns.handleEvent), "function")
	T.eq(workers.OWN.update, "hummer_age_of_mobility::/features/industry_upgrades/workers.script@update")
end)

T.test("workers script modifier: installed by industry_upgrades (one log line), not while it is off", function()
	local f = T.feature("industry_upgrades")
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	local gs = { updateScript = { fileName = "industry_workers.script@update" }, handleEventScript = { fileName = "industry_workers.script@handleEvent" } }
	local out = w.applyModifiers("loadGameScript", "::/industries/industry_workers.gs", gs)
	T.eq(out.updateScript.fileName, workers.OWN.update)
	T.eq(w.logsWith("wrapped ::/industries/industry_workers.gs"), 1)
	local w2 = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, { industry_upgrades = 1 }), addModifier)
	local gs2 = { updateScript = { fileName = "industry_workers.script@update" } }
	local o2 = w2.applyModifiers("loadGameScript", "::/industries/industry_workers.gs", gs2)
	T.eq((o2 or gs2).updateScript.fileName, "industry_workers.script@update", "off: vanilla's")
end)

T.test("workers script: a raw industry of U6 - bonus x boost with food, the bonus without, 1.0 without workers; looked at again for the food; a removed boost back to vanilla's bonus", function()
	local x = workersWorld({ [10] = 30 })
	local api = x.deps.api
	api.type.ComponentType.CONSTRUCTION = "CONSTRUCTION"
	local params = { [boost.PARAM_KEY] = boost.paramValue(1), [rawBoost.MODE_KEY] = rawBoost.WORKERS }
	x.comps[90] = { CONSTRUCTION = { params = params } }
	api.engine.system = { streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e) return e == 10 and 90 or -1 end } }
	local hist = {}
	x.comps[10].STOCK_LIST.rules = { { booster = false }, { booster = true, boostFactor = rawBoost.FOOD_FACTOR } }
	x.comps[10].STOCK_LIST.ruleDatas = { { applyHistory = {} }, { applyHistory = hist } }
	-- productivity follows what is sent (the engine's)
	api.cmd.sendCommand = function(c) x.sent[#x.sent + 1] = c; x.comps[c.e].STOCK_LIST.modifiers.productivity = c.p end
	local d = x.data()
	-- 15 arrived (half of 30), food eaten now (game time 100000)
	hist[1] = { time = 99900, interval = 500 }
	d.industriesState[10] = { lastVisitors = {}, pendingVisitors = visitors(0, 15, 99000) }
	workers.reset()
	workers.update(nil, x.state, 1, x.deps)
	T.near(x.comps[10].STOCK_LIST.modifiers.productivity, 2 * 1.25, 1e-9, "workers and food")
	-- the food stops: within RAW_CHECK_S, the bonus alone (no arrival needed)
	hist[1] = { time = 90000, interval = 500 }
	local realTime = os.time
	local t = 5000
	os.time = function() return t end
	local ok, err = pcall(function()
		workers.reset()
		workers.update(nil, x.state, 1, x.deps)
		T.near(x.comps[10].STOCK_LIST.modifiers.productivity, 2, 1e-9, "workers only")
		-- food again, but too few workers: neither
		hist[1] = { time = 99900, interval = 500 }
		x.data().industriesState[10].lastVisitors = visitors(0, 10, 99000)
		t = t + rawBoost.RAW_CHECK_S
		workers.update(nil, x.state, 1, x.deps)
		T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 1.0, "no workers")
		-- the boost taken out (params without it) with the workers back: vanilla's bonus
		x.data().industriesState[10].lastVisitors = visitors(0, 15, 99000)
		t = t + rawBoost.RAW_CHECK_S
		workers.update(nil, x.state, 1, x.deps)
		T.near(x.comps[10].STOCK_LIST.modifiers.productivity, 2.5, 1e-9)
		params[boost.PARAM_KEY] = boost.paramValue(0)
		x.data().industriesState[10].pendingVisitors = visitors(500, 1, 99500)
		workers.update(nil, x.state, 1, x.deps)
		T.near(x.comps[10].STOCK_LIST.modifiers.productivity, 2, 1e-9, "back to vanilla's bonus")
		-- the bridge (no key): vanilla's bonus as vanilla sets it
		params[boost.PARAM_KEY] = boost.paramValue(2)
		params[rawBoost.MODE_KEY] = nil
		t = t + rawBoost.RAW_CHECK_S
		local n = #x.sent
		workers.update(nil, x.state, 1, x.deps)
		T.eq(#x.sent, n, "nothing sent for the bridge")
	end)
	os.time = realTime
	assert(ok, err)
end)

T.test("raw boost: the multiplied bonus not seen (another mod's workers script) - no boost pollution, the card says the boost is not applied", function()
	local _, sub = apply("coal_mine", { "tools" }, { "coal" }, 2, W)
	local idx
	for i, rule in ipairs(sub.rules) do if boost.isOurs(rule) then idx = i end end
	local live = recipe.live(sub.rules, { [idx] = { { time = 900, interval = 200 } } }, 1000)
	local lv = { 10, 250, 500, 750 }
	live.workersOn, live.boostApplied = true, false
	T.near(recipe.factor(0, lv, live, 2), 0.5, 1e-9, "the food's step out, no level's pollution")
	live.boostApplied = true
	T.near(recipe.factor(0, lv, live, 2), boost.pollution(2) * 0.5, 1e-9)
	-- the card
	local stocks = { { name = "Fish", count = 50, capacity = 100, lot = 2 } }
	local m = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = true, applied = false, stocks = stocks },
			workers = { capacity = 30, visitors = 20, need = 15 }, options = {} } } }, tr)
	T.truthy(view.texts(m):find(view.STRINGS.boost_not_applied.en, 1, true), view.texts(m))
	-- a grey note (aom-note), not a yellow warning
	local found
	for _, part in ipairs(m.cards[1].parts) do for _, b in ipairs(part) do if b.text == view.STRINGS.boost_not_applied.en then found = b end end end
	T.eq(found.t, "text"); T.eq(found.muted, true)
	-- applied unknown (nil): as working
	m = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 1, any = true, upkeep = 10, live = { running = true, stocks = stocks },
			workers = { capacity = 30, visitors = 20, need = 15 }, options = {} } } }, tr)
	T.eq(view.texts(m):find(view.STRINGS.boost_not_applied.en, 1, true), nil)
end)

T.test("workers script restore: an AoM industry above vanilla's bonus back to it; with both (U6's) up to a bonus held back too; at it, or another mod's industry, untouched", function()
	local x = workersWorld({ [10] = 30, [11] = 30 })
	local api = x.deps.api
	api.type.ComponentType.CONSTRUCTION = "CONSTRUCTION"
	api.engine.system = { streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e) return e == 10 and 90 or (e == 11 and 91 or -1) end } }
	x.comps[90] = { CONSTRUCTION = { params = { [boost.PARAM_KEY] = boost.paramValue(0) } } }
	x.comps[91] = { CONSTRUCTION = { params = { other = 1 } } }
	api.cmd.sendCommand = function(c) x.sent[#x.sent + 1] = c; x.comps[c.e].STOCK_LIST.modifiers.productivity = c.p end
	x.comps[10].STOCK_LIST.modifiers.productivity = 2.5
	x.comps[11].STOCK_LIST.modifiers.productivity = 2.5
	T.eq(workers.restore(x.deps, 10, true), true); T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 2)
	T.eq(workers.restore(x.deps, 10, true), false, "at the bonus: nothing")
	x.comps[10].STOCK_LIST.modifiers.productivity = 2.5
	T.eq(workers.restore(x.deps, 10, false), true); T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 1.0)
	-- the other way (both: one of U6's): a bonus the larger capacity held
	-- back (the boost taken out, 20 places again) comes back without
	-- waiting for an arrival; without both, never raised
	T.eq(workers.restore(x.deps, 10, true), false, "1.0: not raised without both")
	T.eq(workers.restore(x.deps, 10, true, true), true); T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 2)
	T.eq(workers.restore(x.deps, 10, false, true), true); T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 1.0)
	T.eq(workers.restore(x.deps, 10, false, true), false, "1.0 and not boosted: nothing")
	-- the loop of RAW_CHECK_S: a processing industry of AoM's (no U6 mode)
	-- at 1.0 with enough arrivals is left to vanilla's script (another
	-- mod may have set it); U6's taken out (the mode kept) is raised
	x.comps[10].PERSON_CAPACITY.capacity = 20
	x.data().industriesState[10] = { lastVisitors = visitors(0, 13, 99000), pendingVisitors = {} }
	workers.reset()
	workers.update(nil, x.state, 1, x.deps)
	T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 1.0, "not U6's: not raised")
	x.comps[90].CONSTRUCTION.params[rawBoost.MODE_KEY] = rawBoost.WORKERS
	workers.reset()
	workers.update(nil, x.state, 1, x.deps)
	T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 2, "13 of 20 places, U6 taken out: raised")
	x.comps[90].CONSTRUCTION.params[rawBoost.MODE_KEY] = nil
	x.comps[10].PERSON_CAPACITY.capacity = 30
	x.data().industriesState[10] = nil
	-- the arrival path: an AoM industry corrected, another mod's (no boost key) left as it is
	local d = x.data()
	x.comps[10].STOCK_LIST.modifiers.productivity = 2.5
	d.industriesState[10] = { lastVisitors = {}, pendingVisitors = visitors(0, 15, 99000) }
	d.industriesState[11] = { lastVisitors = {}, pendingVisitors = visitors(100, 15, 99000) }
	workers.reset()
	workers.update(nil, x.state, 1, x.deps)
	T.eq(x.comps[10].STOCK_LIST.modifiers.productivity, 2)
	T.eq(x.comps[11].STOCK_LIST.modifiers.productivity, 2.5, "not ours: vanilla's rule only")
	-- odd: no util values
	local y = workersWorld({ [12] = 20 })
	y.deps.productivity.getPersonCapacityPotentialBoost = function() error("x") end
	T.eq(workers.restore(y.deps, 12, true), false)
end)

-- the base's productivity util for the game world (ug_require), as the
-- workers script and world.lua read it: a bonus of 2, the stock list's
-- modifiers as the industry's
local function withUtil(w, fn)
	local saved = rawget(_G, "ug_require")
	local util = {
		getPersonCapacityPotentialBoost = function() return 2 end,
		getIndustryProductivity = function(e) return w.components[e].STOCK_LIST.modifiers.productivity end,
		isIndustryWorkersBoosted = function() return true end,
		workersTimeIntervalMax = 1000,
	}
	-- the workers script's record (state_native's lastVisitors), as
	-- vanilla's getVisitors hands it: w.visitors[industry]
	w.visitors = w.visitors or {}
	util.getVisitors = function(e) return w.visitors[e] or {} end
	_G.ug_require = function(path)
		if path:find("industry_productivity_util", 1, true) then return util end
		if path:find("entity_util", 1, true) then return { entityEquals = function(a, b) return a == b end, makeEntityAndRevision = function(e) return e end } end
		error("no " .. path)
	end
	api.type.StockList = { Modifiers = { new = function() return {} end } }
	api.cmd.makeStockListSetModifiersCmd = function(e, m) return { kind = "modifiers", e = e, p = m.productivity } end
	local sendCmd = api.cmd.sendCommand
	api.cmd.sendCommand = function(c)
		if c.kind == "modifiers" then w.components[c.e].STOCK_LIST.modifiers.productivity = c.p end
		return sendCmd(c)
	end
	local ok, err = pcall(fn)
	_G.ug_require = saved
	api.cmd.sendCommand = sendCmd
	if not ok then error(err, 0) end
end

T.test("raw boost card through the game script: food and workers, the bonus not multiplied - the warning; multiplied - working", function()
	local w = H.world2()
	w.makerOut[C("fish")] = 1
	w.industry(600, 500, 0, { fileName = FARM, boost = 1, choices = { [rawBoost.MODE_KEY] = rawBoost.WORKERS } })
	w.boost(600, false, false, true)
	withUtil(w, function()
		w.components[600].STOCK_LIST.modifiers = { productivity = 2 }
		local all = view.texts({ cards = { sectionOf(w, 600, "boost") } })
		T.truthy(all:find(view.STRINGS.boost_not_applied.en, 1, true), all)
		w.components[600].STOCK_LIST.modifiers = { productivity = 2.5 }
		all = view.texts({ cards = { sectionOf(w, 600, "boost") } })
		T.eq(all:find(view.STRINGS.boost_not_applied.en, 1, true), nil, all)
		T.eq(all:find("Not working", 1, true), nil, all)
	end)
end)

T.test("raw boost switched off: the raw industry's multiplied bonus back to vanilla's, said in the line; a works' left alone", function()
	local w = H.world2()
	w.makerOut[C("fish")] = 1
	w.industry(600, 500, 0, { fileName = FARM, boost = 1, choices = { [rawBoost.MODE_KEY] = rawBoost.WORKERS } })
	w.industry(700, 650, 0, { boost = 1 })
	withUtil(w, function()
		w.components[600].STOCK_LIST.modifiers = { productivity = 2.5 }
		w.components[700].STOCK_LIST.modifiers = { productivity = 2.5 }
		-- 20 arrivals: the bonus at vanilla's 20 places as well
		w.visitors[600] = visitors(0, 20, w.gameTime)
		send(w)
		w.modParams = { industry_upgrades = 1 }
		send(w)
		T.eq(w.logsWith("1 raw industries' worker bonus back to vanilla's"), 1, table.concat(w.logs, " | "))
		T.eq(w.components[600].STOCK_LIST.modifiers.productivity, 2)
		T.eq(w.components[700].STOCK_LIST.modifiers.productivity, 2.5, "not a raw boost")
	end)
end)

-- The e2e of 2026-11-21 (8b-7b): a forest at 30 places with 13 arrivals
-- (under the 15 its bonus wanted) had 1.0; switched off, its rebuild gives
-- it vanilla's 20 places, where 13 is over the 10 vanilla's bonus wants,
-- but vanilla's script looks again only at the next arrival. onDisable
-- sets it now, by vanilla's count at vanilla's capacity (not the 30 the
-- engine still says before the rebuild), at most 20 arrivals, the last
-- two years only.
T.test("raw boost switched off: a bonus the larger capacity held back (13 of 30, productivity 1.0) comes back at vanilla's 20; too few or too old stay 1.0", function()
	local function run(list, prod, cap, extraParams, resCap, noDeps)
		local w = H.world2()
		w.makerOut[C("fish")] = 1
		if resCap then
			-- the farm's resource with its own capacity
			local get = api.res.constructionRep.get
			api.res.constructionRep.get = function(name)
				local d = get(name)
				if name == FARM then d.updateScript.params.stockListConfig.industrialCapacity = resCap end
				return d
			end
		end
		w.gameTime = 5000
		local choices = { [rawBoost.MODE_KEY] = rawBoost.WORKERS }
		w.industry(600, 500, 0, { fileName = FARM, boost = 2, choices = choices, extra = extraParams })
		w.components[600].PERSON_CAPACITY = { capacity = cap or 40 }
		local logs
		withUtil(w, function()
			-- what the engine says before the rebuild: the larger capacity
			w.components[600].STOCK_LIST.modifiers = { productivity = prod }
			w.visitors[600] = list
			send(w)
			w.modParams = { industry_upgrades = 1 }
			if noDeps then
				local u = _G.ug_require
				_G.ug_require = function() error("no util") end
				send(w)
				_G.ug_require = u
			else
				send(w)
			end
			logs = table.concat(w.logs, " | ")
		end)
		return w.components[600].STOCK_LIST.modifiers.productivity, logs, w
	end
	local p, logs = run(visitors(0, 13, 4900), 1.0)
	T.eq(p, 2, "13 >= 10: vanilla's bonus now")
	T.truthy(logs:find("1 raw industries' worker bonus back to vanilla's", 1, true), logs)
	p = run(visitors(0, 9, 4900), 1.0)
	T.eq(p, 1.0, "9 < 10: none")
	p = run(visitors(0, 9, 4900), 2.5)
	T.eq(p, 1.0, "the multiplied bonus with too few for vanilla's: 1.0")
	-- 13 arrivals, all older than the two years (workersTimeIntervalMax 1000)
	p = run(visitors(0, 13, 3000), 1.0)
	T.eq(p, 1.0, "expired arrivals do not count")
	-- 40 kept by AoM's copy: vanilla counts 20 of them, still the bonus
	p = run(visitors(0, 40, 4900), 3.0)
	T.eq(p, 2)
	-- the construction's own capacity (params.industrialCapacity 30): 13 < 15
	p = run(visitors(0, 13, 4900), 1.0, 40, { industrialCapacity = 30 })
	T.eq(p, 1.0, "the params' capacity, not vanilla's 20")
	-- the resource's capacity (30): 13 < 15
	p = run(visitors(0, 13, 4900), 1.0, 40, nil, 30)
	T.eq(p, 1.0, "the resource's capacity")
	p = run(visitors(0, 15, 4900), 1.0, 40, nil, 30)
	T.eq(p, 2)
	-- no record at all: nothing raised
	p = run({}, 1.0)
	T.eq(p, 1.0)
	-- the base's util unreadable: said in a line, the rebuild still sent
	p, logs = run(visitors(0, 13, 4900), 1.0, 40, nil, nil, true)
	T.eq(p, 1.0)
	T.truthy(logs:find("worker bonus not set back", 1, true), logs)
	T.truthy(logs:find("switched off: 1 fitted industries rebuilt", 1, true), logs)
end)

T.test("world.personCapacity: as industryutil - commercial (params, else resource) before industrial; nil without either", function()
	local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	T.eq(world.personCapacity({ industrialCapacity = 30 }, { industrialCapacity = 20 }), 30)
	T.eq(world.personCapacity({}, { industrialCapacity = 20 }), 20)
	T.eq(world.personCapacity({ industrialCapacity = 30 }, { commercialCapacity = 12 }), 12, "commercial first")
	T.eq(world.personCapacity({ commercialCapacity = 8 }, { commercialCapacity = 12 }), 8)
	T.eq(world.personCapacity(nil, nil), nil); T.eq(world.personCapacity({}, {}), nil)
end)

------------------------------------------------------------------------
-- the level the construction script builds after a rebuild (the e2e of
-- 2026-11-21, 8b-3: Lv2 in 1915 built as Lv1, capacity 30 and Lv1's food)
------------------------------------------------------------------------

local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"

-- forest.con as the loadConstruction modifier wraps it; its original hands
-- back what industryutil builds (machines booster, logs, personCapacity 20)
local FOREST = "::/industries/forest/forest.con"
local function forestCon()
	local d = { isIndustry = true, params = {}, updateScript = { fileName = "forest.script@updateFn",
		params = { stockListConfig = { industrialCapacity = 20 } } } }
	T.eq(wrap.patchCon(FOREST, d, {}), "wrapped")
	return d
end
local function runForest(params)
	wrap.reset()
	wrap.useFnImpl = function() return function() return (rawResult("forest", { "machines" }, { "logs" })) end end
	local ok, res = pcall(function() return recipe.industrySub(wrap.run(forestCon().updateScript.params, params)) end)
	wrap.useFnImpl = nil
	wrap.reset()
	if not ok then error(res, 0) end
	return res
end
-- the food rules' cycles a year (one unit each), in the food stocks' order
local function foodLots(sub)
	local out = {}
	for _, rule in ipairs(sub.rules) do
		if boost.isOurs(rule) then out[#out + 1] = rule.capacity end
	end
	return table.concat(out, ",")
end
local function lv(step, extra)
	local p = { [boost.PARAM_KEY] = boost.paramValue(step), [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = W[rawBoost.FOODS_KEY], seed = 5 }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end

T.test("construction script: a forest first built in 1900 (params.year 1900, upgrade true, as the engine keeps them) builds the level it is given - Lv2 capacity 40 and Lv2's food", function()
	local _, _, want2 = apply("forest", { "machines" }, { "logs" }, 2, W)
	local _, _, want1 = apply("forest", { "machines" }, { "logs" }, 1, W)
	local l2 = {}
	for i, n in ipairs(want2) do l2[i] = n.rate end
	local l1 = {}
	for i, n in ipairs(want1) do l1[i] = n.rate end
	T.truthy(table.concat(l1, ",") ~= table.concat(l2, ","), "Lv2's food differs from Lv1's")
	-- the shape of the e2e's forest: a replace (upgrade) of a construction of 1900
	local sub = runForest(lv(2, { year = 1900, upgrade = true }))
	T.eq(sub.personCapacity.capacity, 40, "Lv2's capacity, not Lv1's 30")
	T.eq(foodLots(sub), table.concat(l2, ","), "Lv2's food")
	-- the game script's rebuild: the year it wrote caps, not params.year
	sub = runForest(lv(2, { year = 1900, upgrade = true, [wrap.YEAR_KEY] = 1915 }))
	T.eq(sub.personCapacity.capacity, 40)
	sub = runForest(lv(2, { year = 1900, [wrap.YEAR_KEY] = 1915 }))
	T.eq(sub.personCapacity.capacity, 40, "the key without upgrade")
	-- the key still guards: Lv2 (1910) in a rebuild of 1905 is Lv1
	sub = runForest(lv(2, { year = 1900, upgrade = true, [wrap.YEAR_KEY] = 1905 }))
	T.eq(sub.personCapacity.capacity, 30)
	T.eq(foodLots(sub), table.concat(l1, ","))
	-- placed from the build menu (no upgrade, no key): its year caps (D-20261115-28)
	sub = runForest(lv(2, { year = 1905 }))
	T.eq(sub.personCapacity.capacity, 30, "the build menu in 1905: Lv1")
	sub = runForest(lv(2, { year = 1910 }))
	T.eq(sub.personCapacity.capacity, 40)
	-- odd: no year at all, a year that is no number
	T.eq(runForest(lv(2)).personCapacity.capacity, 40)
	T.eq(runForest(lv(2, { year = "x" })).personCapacity.capacity, 40)
	T.eq(wrap.capYear(nil), nil); T.eq(wrap.capYear({}), nil)
	T.eq(wrap.capYear({ year = 1900, upgrade = true }), nil); T.eq(wrap.capYear({ year = 1900 }), 1900)
	T.eq(wrap.capYear({ year = 1900, upgrade = true, [wrap.YEAR_KEY] = 1915 }), 1915)
end)

T.test("game script: the rebuild writes its year (params.year, the year first built, carried as it is); the construction script then builds Lv2 of 1910 in 1915", function()
	local w = H.world2()
	w.year = 1915
	w.makerOut[C("fish")] = 1
	w.industry(600, 500, 0, { fileName = FARM, boost = 1, choices = { [rawBoost.MODE_KEY] = rawBoost.WORKERS },
		extra = { year = 1900, upgrade = true } })
	applyKind(w, 500, "boost", 2)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	local p = w.rebuilds[1].params
	T.eq(boost.step(p), 2)
	T.eq(p.year, 1900, "the construction's own year left alone (industryutil's street style reads it)")
	T.eq(p[wrap.YEAR_KEY], 1915)
	T.eq(runForest(p).personCapacity.capacity, 40)
	-- the year unreadable: the key of the last rebuild kept
	local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	local getYear = api.engine.util.getYear
	w.components[500].CONSTRUCTION.params[wrap.YEAR_KEY] = 1912
	api.engine.util.getYear = function() error("no year") end
	local ok, err = pcall(function()
		T.eq(world.rebuild(500, {}), true)
		T.eq(w.rebuilds[#w.rebuilds].params[wrap.YEAR_KEY], 1912)
	end)
	api.engine.util.getYear = getYear
	assert(ok, err)
end)

T.test("raw boost: world.live reads each food stock's year as its lot x its rule's cycles (the card's amount), a works' as x recipe.RATE", function()
	local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	local function liveOf(sub)
		local saved = api
		local ok, res = pcall(function()
			api = {
				type = { ComponentType = { STOCK_LIST = "STOCK_LIST" }, enum = { StockListType = { InputStock = "INPUT_STOCK", OutputStock = "OUTPUT_STOCK" } } },
				engine = {
					getComponent = function(e, k) if e == 7 and k == "STOCK_LIST" then return { rules = sub.rules, ruleDatas = {}, stocks = sub.stocks, modifiers = { productivity = 1 } } end end,
					util = { industry = { getIndustryProductivityInfo = function() return { producing = true } end } },
					system = { simEntityAtStockSystem = { getStockCount = function() return 10 end } },
				},
			}
			return world.live(7, 1000)
		end)
		api = saved
		assert(ok, res)
		return res
	end
	local _, sub = apply("coal_mine", { "tools" }, { "coal" }, 7, W)
	local live = liveOf(sub)
	local per = {}
	for _, st in ipairs(live.boostStocks) do per[#per + 1] = st.lot .. "/" .. st.perYear end
	T.eq(table.concat(per, ","), "1/390,1/195,1/390,1/98")
	-- a works' boost: its lot x 4
	local works = { industry = {}, stocks = { { type = "INPUT_STOCK", cargoType = C("grain"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("food"), capacity = 400 } },
		rules = { { input = { { 1 } }, output = { [C("food")] = 1 }, capacity = 150 } } }
	local r = { subconstructions = { works } }
	recipe.apply(r, 2, boost, {}, recipe.context("::/industries/food_processing_plant/food_processing_plant.script@updateFn", works))
	local wl = liveOf(works)
	T.eq(#wl.boostStocks, 1)
	T.eq(wl.boostStocks[1].perYear, wl.boostStocks[1].lot * recipe.RATE)
end)

T.test("raw boost game script: the built farm's card shows each food's year as its rule builds it (Lv2: fish 60, meat 30, tinned food 15)", function()
	local w = H.world2()
	w.makerOut[C("tinned_food")] = 1
	w.industry(600, 500, 0, { fileName = FARM })
	applyKind(w, 500, "boost", 1)
	send(w)
	w.build()
	send(w)
	applyKind(w, 500, "boost", 2)
	send(w)
	T.eq(#w.rebuilds, 2, table.concat(w.logs or {}, " | "))
	w.build()
	send(w)
	local all = view.texts({ cards = { sectionOf(w, 600, "boost") } })
	-- the fitted level's rows (name, count/capacity, a year): read from the
	-- built rules (world.live), not lot x recipe.RATE
	T.truthy(all:find("N:meat\n0/100\n30\n", 1, true), all)
	T.truthy(all:find("N:tinned_food\n0/100\n15\n", 1, true), all)
	T.truthy(all:find("N:fish\n0/100\n60\n", 1, true), all)
	-- the next level's option: the plan's amounts
	T.truthy(all:find("N:meat 45", 1, true), all); T.truthy(all:find("N:tinned_food 23", 1, true), all)
end)

T.test("storage on a raw industry (D-20261126-27): food, the vanilla booster's tools, pollution control's cargo and the output all x the level, either order; none without storage", function()
	local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
	local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"
	local function build(order, sStep, bStep, pStep)
		local r, ind = rawResult("coal_mine", { "tools" }, { "coal" })
		local ctx = recipe.context(ind.industry, recipe.industrySub(r))
		local p = { [storage.PARAM_KEY] = storage.paramValue(sStep), [boost.PARAM_KEY] = boost.paramValue(bStep),
			[pollution.PARAM_KEY] = pollution.paramValue(pStep), [pollution.GROUP_KEY] = groups.RAW }
		for k, v in pairs(W) do p[k] = v end
		local steps = { storage = sStep, boost = bStep, pollution = pStep }
		for _, kind in ipairs(order) do
			if steps[kind.ID] > 0 then recipe.apply(r, steps[kind.ID], kind, p, ctx) end
		end
		local out = {}
		for _, st in ipairs(recipe.industrySub(r).stocks) do out[pollution.short(st.cargoType)] = st.capacity end
		return out
	end
	local reverse = {}
	for i = #kinds.APPLY, 1, -1 do reverse[#reverse + 1] = kinds.APPLY[i] end
	for _, bStep in ipairs({ 1, 5 }) do
		local food = bStep >= 5 and 200 or 100
		for sStep = 0, 3 do
			local m = storage.multiplier(sStep)
			local a = build(kinds.APPLY, sStep, bStep, 1)
			local b = build(reverse, sStep, bStep, 1)
			local function line(t)
				local keys = {}
				for k, v in pairs(t) do keys[#keys + 1] = k .. "=" .. v end
				table.sort(keys)
				return table.concat(keys, ",")
			end
			T.eq(line(b), line(a), "order: boost " .. bStep .. " storage " .. sStep)
			T.eq(a.tools, math.floor(100 * m + 0.5), "the vanilla booster's tools")
			T.eq(a.coal, math.floor(400 * m + 0.5), "the output")
			for _, f in ipairs({ "fish", "meat", "vegetables", "tinned_food" }) do T.eq(a[f], math.floor(food * m + 0.5), f) end
			-- pollution control's cargo (level 1: 100)
			local extra = 0
			for k, v in pairs(a) do
				if k ~= "tools" and k ~= "coal" and not rawBoost.isFood(k) then extra = extra + 1; T.eq(v, math.floor(100 * m + 0.5), "pollution control's " .. k) end
			end
			T.truthy(extra >= 1, "pollution control's stock found")
		end
	end
end)

T.test("workers script: two food rules running at once (FOOD_OR rules) give the same productivity as one - the boost once, not twice", function()
	local function run(histories)
		local x = workersWorld({ [10] = 30 })
		local api = x.deps.api
		api.type.ComponentType.CONSTRUCTION = "CONSTRUCTION"
		local params = { [boost.PARAM_KEY] = boost.paramValue(1), [rawBoost.MODE_KEY] = rawBoost.WORKERS }
		x.comps[90] = { CONSTRUCTION = { params = params } }
		api.engine.system = { streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e) return e == 10 and 90 or -1 end } }
		-- the production rule, then a food rule each (fish, meat), as recipe.addInputs builds them
		x.comps[10].STOCK_LIST.rules = { { booster = false }, { booster = true, boostFactor = rawBoost.FOOD_FACTOR, capacity = 30 },
			{ booster = true, boostFactor = rawBoost.FOOD_FACTOR, capacity = 15 } }
		x.comps[10].STOCK_LIST.ruleDatas = { { applyHistory = {} }, { applyHistory = histories[1] }, { applyHistory = histories[2] } }
		api.cmd.sendCommand = function(c) x.sent[#x.sent + 1] = c; x.comps[c.e].STOCK_LIST.modifiers.productivity = c.p end
		local d = x.data()
		d.industriesState[10] = { lastVisitors = {}, pendingVisitors = visitors(0, 15, 99000) }
		workers.reset()
		workers.update(nil, x.state, 1, x.deps)
		local rb = workers.rawBoostOf(x.deps, 10, 100000)
		return x.comps[10].STOCK_LIST.modifiers.productivity, rb
	end
	local now = { { time = 99900, interval = 500 } }
	local both, rbBoth = run({ now, { { time = 99950, interval = 500 } } })
	local one, rbOne = run({ {}, now })
	local none = run({ {}, {} })
	T.near(both, 2 * 1.25, 1e-9, "two foods: bonus x (1 + Lv1's boost) once")
	T.near(one, both, 1e-12, "the second food alone: the same")
	T.near(none, 2, 1e-9, "no food: the bonus alone")
	T.eq(rbBoth.food, true); T.eq(rbOne.food, true)
end)
