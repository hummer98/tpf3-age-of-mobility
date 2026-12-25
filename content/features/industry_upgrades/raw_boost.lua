-- The raw industries' output boost (U6, D-20261120-26 item 8, opt「4. b」):
-- a mine, farm or well does not take a works' cargo for its boost. The
-- level raises the number of workers it takes (its person capacity) and
-- adds a booster that consumes food, any one of fish, meat, vegetables,
-- tinned food and beverages it does not make itself; the extra output
-- comes only while it eats, on top of vanilla's worker bonus, by its
-- workers (M.productivity): the arrivals by line in the last two years,
-- vanilla's bonus from 10 of them at any level and the boost growing with
-- every one over 10, full at half the larger capacity (D-20261214-05; it
-- wanted half the capacity for both before). The workers have to come by
-- passenger lines, so a bus every half hour no longer gives the whole
-- boost (the plan's aim, boost_material_proposal2_by_climate .html).
-- Vanilla's record keeps 20 arrivals at most, which would leave a
-- capacity over 40 short of its full boost for good: AoM's copy of the
-- workers script (workers_script.lua, put in by the loadGameScript
-- modifier) keeps as many as the capacity (M.historyCap).
--
-- What the game has not shown yet (the e2e, aom-probe's test rebuild), as
-- switches here so a result changes one line (M.PREMISES lists them):
--   capacity  the industry's subconstruction carries personCapacity
--             (industryutil.lua: params.industrialCapacity or the .con's
--             20, written into the result) [source]; that a rebuild with a
--             larger one gives the engine's PersonCapacity that number,
--             and what happens to workers over a smaller one, are not seen
--             [guess]. M.SET_CAPACITY false leaves it vanilla's.
--   any food  a rule's input is a list of sets, every set an "or" (the
--             base's loader walks rule.input as orInput,
--             base/mod.script.tl:567; engine Rule input {{integer}}) [source];
--             that the engine runs a booster on any one set is not seen
--             [guess], and vanilla's window reads the first set only
--             (industry_util.tl:69). M.FOOD_OR "rules" (one rule a food, the
--             way the food factory writes its two recipes) or "sets" (one
--             rule, one set a food; the e2e's form before D-20261126-26).
--             "rules" lets every food eat one unit a cycle at a rate of its
--             own (M.foodPerYear); two foods in stock then both run down,
--             and the boost is still one (the workers script asks only
--             whether any of them runs, M.productivity), the food's own
--             +1.1% twice [source: industry_util.tl getIndustryBoost
--             multiplies the boosters; the engine's the same, guess].
--   factor    vanilla's worker bonus multiplies production by the
--             construction's persistentMetadata.workersBoostFactor, else
--             1.5 + a random number by the seed (industry_productivity_util
--             .tl:58-72; the cleanup facility writes result.metadata
--             .workersBoostFactor) [source]; read only when the bonus
--             starts. M.WORKERS_BOOST_FACTOR nil leaves vanilla's; a number
--             is written into the result's metadata [guess: persisted].
--   history   the workers script's KeepHistoryCount (20) is a local of
--             industry_workers.script.tl [source]; AoM's copy keeps
--             max(20, capacity) (M.HISTORY "capacity"), "vanilla" keeps 20.
--             The loadGameScript modifier points the base's
--             industries/industry_workers.gs at the copy, as
--             emission_factors does with the emissions script (seen to
--             work there) [source]; that the workers script's name the
--             modifier is handed ends so, and that the copy runs, is not
--             seen [guess].
-- Provisional numbers (D-20261120-26: 「まだ仮」, set again after the e2e):
-- the capacities, the boost (the works' levels, boost.STEPS), the food's
-- amount, no trade volume gate (M.GATED), the pollution (boost.pollution).
--
-- Older saves: a raw industry fitted before U6 runs the bridge (group B's
-- cargo, boost.lua, with the trade volume) until its boost's level is
-- changed. Its params do not say M.WORKERS (M.MODE_KEY), so the
-- construction script builds the bridge for it as before, and the game
-- script keeps it so (M.mode) through the other upgrades' rebuilds; a
-- level up or down, or fitting it again, builds this boost. A boost
-- fitted from the build menu has no key either: the bridge too (free play
-- only; changing its level moves it here).
-- Pure: no game API.
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local M = {}

local function cargo(name) return "::/cargos/" .. name .. "/" .. name .. ".cargo" end
local function short(c)
	if type(c) ~= "string" then return nil end
	return c:match("([^/]+)%.cargo$") or c
end

-- the construction param saying how a raw industry's boost is built
-- (undeclared, as choice.KEYS: it travels with every rebuild): M.WORKERS
-- this boost, anything else (nil, M.BRIDGE) the bridge of before
M.MODE_KEY = "hummer_aom_upg_boost_raw"
M.WORKERS = "workers"
M.BRIDGE = "bridge"

-- seconds between two looks of the workers script at the food of the
-- industries it counts (the food stops and starts without an arrival)
M.RAW_CHECK_S = 2

-- Both food and workers carry the extra output (D-20261120-26, the
-- addition of 2026-11-21: 「食料だけでは変わりません」): the food's booster
-- only marks that food is eaten, with a boostFactor too small to count
-- (FOOD_FACTOR), and AoM's copy of the workers script multiplies vanilla's
-- worker bonus by the level's boost while that booster runs
-- (M.productivity). So: workers and food, the bonus x the boost; workers
-- only, the bonus; no workers, neither (the food's +1.1% aside, as
-- pollution control's 0.011 shows: a booster's boostFactor must be over
-- 0, and under 0.01 Industry Upgrades takes it for its delivery order).
-- FOOD_FACTOR is boost.lua's mark on a level of 0.01 (boost.MARK
-- 0.00137), so boost.isOurs knows the rule (recipe.live checks it before
-- pollution control's range).
M.FOOD_FACTOR = 0.01137

-- How many of its own cycles a food's booster counts as running after its
-- last apply (D-20261127-07: 「1.もいれておきましょう」). Vanilla's test
-- (one cycle: time + interval >= now) left fish alone at Lv7 a margin of
-- 30 ms before the next apply in the e2e of 2026-11-27 (interval
-- 3746 ms): a slow frame or a faster game speed could find the
-- food stopped while it is in stock, and the boost would flicker. Two
-- cycles keep it on then; food really gone stops the boost about one
-- cycle later (fish at Lv7 ~4 s, tinned food at Lv1 ~3 min of game time).
M.FOOD_GRACE_CYCLES = 2

-- Whether a food's booster runs: its applyHistory's last apply (a list of
-- { time, interval }, plain tables or the engine's entries) is less than
-- M.FOOD_GRACE_CYCLES of its own interval ago. now: game time (ms). The
-- workers script's multiplied bonus and world.live's boostRunning (the
-- card, pollution, the shipments) both ask this, so they agree.
function M.foodRunning(history, now)
	local last = type(history) == "table" and history[#history] or nil
	if last == nil or tonumber(now) == nil then return false end
	local ok, t, iv = pcall(function() return tonumber(last.time), tonumber(last.interval) end)
	if not ok or t == nil or iv == nil then return false end
	return t + iv * M.FOOD_GRACE_CYCLES >= tonumber(now)
end

-- The workers counted by the head (D-20261214-05: 「バニラのブースト基準を
-- 満たせてなければ0はわかりやすいのでは？それ以上は食料ボーナスがつく」,
-- 「50%を満額でいいのでは（バニラと同じ）」): vanilla's bonus wants
-- M.FOOD_FREE_WORKERS arrivals at every level (the number vanilla's own
-- 20 places want; shared with the food's amount, so the two never part),
-- and the boost grows with every one over them, in full at the level's
-- M.fullWorkers (half its capacity). One worker fewer then takes away one
-- worker's share, not the bonus and the boost both, as half the larger
-- capacity did before.

-- the arrivals at which a level's boost is full: half its capacity
-- (15, 20, 25, 30, 40, 50, 75); nil for no level
function M.fullWorkers(step)
	return M.workersNeeded(M.capacity(step))
end

-- The share of a level's boost the arrivals give: 0 up to
-- M.FOOD_FREE_WORKERS, 1 from M.fullWorkers(step), in between by the head
-- (not rounded: the productivity is sent as it is). 0 when the level or
-- the arrivals cannot be read.
function M.workersShare(arrived, step)
	local n, full = tonumber(arrived), M.fullWorkers(step)
	if not n or not full then return 0 end
	local free = M.FOOD_FREE_WORKERS
	-- (a level full at no more than the free ones: all or nothing)
	if full <= free then return n >= free and 1 or 0 end
	return math.max(0, math.min(1, (n - free) / (full - free)))
end

-- The productivity AoM's workers script gives an industry: 1.0 with fewer
-- than M.FOOD_FREE_WORKERS arrived; from them on vanilla's worker bonus
-- (vanillaBoost, 1.5..2.5 by seed or the construction's
-- workersBoostFactor), times (1 + the level's boost x M.workersShare)
-- while the food's booster runs as well. arrived: the arrivals counted
-- (the workers script's lastVisitors); step: the boost's level; boost:
-- the level's boost (boost.STEPS[i].boost), nil or 0 for none.
function M.productivity(arrived, step, vanillaBoost, foodRunning, boost)
	local n = tonumber(arrived)
	if not n or n < M.FOOD_FREE_WORKERS then return 1.0 end
	local v = tonumber(vanillaBoost) or 1.0
	local b = tonumber(boost) or 0
	if foodRunning and b > 0 then return v * (1 + b * M.workersShare(n, step)) end
	return v
end

-- Whether AoM's productivity is seen on a raw industry of U6 (world.live's
-- boostApplied, which the card and the pollution read): above vanilla's
-- bonus (potential), as before; or exactly at it with M.FOOD_FREE_WORKERS
-- arrived and the food running, where the boost's share is 0 and the
-- bonus alone is what AoM sends. Any other productivity at the bonus is
-- not ours (another mod's workers script), so that case stays told apart.
-- nil when the productivity or the bonus cannot be read.
function M.applied(p, potential, arrived, foodRunning)
	p, potential = tonumber(p), tonumber(potential)
	if not p or not potential then return nil end
	if p > potential + 1e-6 then return true end
	return foodRunning == true and tonumber(arrived) == M.FOOD_FREE_WORKERS and math.abs(p - potential) <= 1e-6
end

-- the switches of what the game has not shown yet (see the head)
M.SET_CAPACITY = true
M.FOOD_OR = "rules"
M.WORKERS_BOOST_FACTOR = nil
M.HISTORY = "capacity"
-- no trade volume for a raw industry's boost (the plan's proposal
-- 「取引量の門を外す」, provisional: workers and food already gate it)
M.GATED = false

-- the person capacity by level (the plan's provisional 30 .. 150), and
-- vanilla's (every base .con: industrialCapacity = 20)
M.CAPACITY = { 30, 40, 50, 60, 80, 100, 150 }
M.VANILLA_CAPACITY = 20
-- vanilla's share of the capacity that must arrive for the bonus
-- (industry_productivity_util.tl RequiredWorkersFractionForBoost)
M.WORKERS_FRACTION = 0.5

-- the foods, any one of which feeds the boost (D-20261120-26 item 8: fish,
-- meat, cabbage (vegetables), tinned food; beverages D-20261202-08, so a
-- subarctic fishing ground has a second processed food beside tinned food,
-- not meat alone as a raw one's partner). Not every climate has all of
-- them: a cargo's categoryList names its economies, and the base's postRun
-- hides the others (base/mod.script.tl: cargoTypeRep.setVisible) [source]:
-- fish is not of the dry economy, vegetables not of the subarctic,
-- beverages not of the tropical (beverages.cargo.lua: temperate, dry,
-- subarctic) [source]. A stock
-- of a hidden cargo in a rebuild ends the game (create_proposal_data.cpp:
-- 1047, "stk.m_cargoTypeRep->IsVisible(stock.cargoType)", a subarctic crop
-- farm's Workers' huts on 2026-11-26) [measured], so the game script sends
-- the foods this map shows (M.FOODS_KEY) and the construction script takes
-- only those.
M.FOODS = { cargo("fish"), cargo("meat"), cargo("vegetables"), cargo("tinned_food"), cargo("beverages") }
-- The construction param holding the foods the map shows (short names,
-- "," between; "" for none), undeclared as M.MODE_KEY: the game script
-- writes it with every rebuild of a raw industry (choice.params), as only
-- it can read the cargo's visibility for sure
M.FOODS_KEY = "hummer_aom_upg_boost_foods"
-- the foods of every base economy (each cargo's categoryList), taken when
-- the params hold no M.FOODS_KEY (a rebuild not of ours); beverages are
-- not of the tropical one
M.EVERY_CLIMATE_FOODS = { meat = true, tinned_food = true }
-- The food's amount (D-20261126-26, replacing the share of the production
-- and the lots' floor of before): the workers the level wants (half its
-- capacity, M.workersNeeded) over the FOOD_FREE_WORKERS vanilla's bonus
-- wants anyway, FOOD_PER_WORKER meat a year each (Lv1 to Lv7: 15, 30, 45,
-- 60, 90, 120, 195). The workers eat whatever the industry makes, so the
-- amount follows them, not the output. A food of another weight by its
-- tier against meat's (groups.WEIGHTS, D-20261120-26 item 5): fish and
-- vegetables twice, tinned food and beverages half (both tier 2: no
-- weight of their own, D-20261202-08).
-- FOOD_PER_WORKER is provisional (「年3でバランスを見ます」): the test play
-- sets it again (and the decided table in the raw boost test with it)
M.FOOD_PER_WORKER = 3
-- the arrivals vanilla's bonus wants at its own capacity
-- (M.workersNeeded(M.VANILLA_CAPACITY)): food is asked only for the workers
-- beyond them, and a raw industry of U6 has vanilla's bonus from them on,
-- the boost by the workers beyond them (M.productivity, D-20261214-05)
M.FOOD_FREE_WORKERS = 10
M.REFERENCE_WEIGHT = groups.WEIGHTS[1]

-- what to look at in the game, one line each (the e2e's list)
M.PREMISES = {
	"capacity: a rebuild with personCapacity 30..150 gives the industry that many workplaces (PERSON_CAPACITY.capacity), and a level down to fewer leaves no harm",
	"any food: one booster rule per food, one unit a cycle at its own rate (FOOD_OR rules, up to 390 cycles a year): the rebuild goes through, each runs on its food alone, two foods in stock both run down and the boost is not doubled; else FOOD_OR sets",
	"food rate: a year's drop of a food stock near its rule's cycles (Lv7 fish 390, meat 195; Lv1 tinned food 8), not held to the production's cycles",
	"food running: with fish alone at Lv7 and tinned food alone at Lv1 the workers script's look every RAW_CHECK_S never finds the food stopped between two cycles (productivity steady); M.FOOD_GRACE_CYCLES gives it a second cycle (fish alone at Lv7 had 30 ms to spare)",
	"productivity: stockList.modifiers.productivity above vanilla's 2.5 (bonus x (1 + boost), up to x12.5 at level 7) multiplies the output as vanilla's bonus does; the window and the production card read it",
	"food read: the workers script reads the food's booster running from STOCK_LIST ruleDatas' applyHistory (as world.live does) and the boost's level from the construction's params; the change shows within RAW_CHECK_S",
	"food without workers: the engine still runs the food's booster and consumes the food (no way to stop it short of a rebuild); production only +1.1% (FOOD_FACTOR) then, and the food only runs down (the card says so: food_rule, view.lua)",
	"factor: vanilla's worker bonus (workersBoostFactor, 1.5..2.5 by seed) stays the same through the rebuild; a number in WORKERS_BOOST_FACTOR reaches persistentMetadata",
	"workers script copy runs: history: the log says 'wrapped ...industry_workers.gs' at load, the base's game script runs AoM's copy (no second workers script, its state the base's: getIndustryWorkersState finds it), ug_require of the base's modules by \"::/\" works from it, and a capacity over 40 gets its bonus with half of it arriving",
	"after a rebuild: the workers' record goes on (the industry entity kept, or found again); if it is lost every rebuild drops the bonus until two years of arrivals come back",
	"switched off: onDisable sets the raw industries' productivity to vanilla's verdict at vanilla's capacity (down from the multiplied bonus, up from 1.0 when the arrivals reach half of 20; vanilla's script looks again only at an arrival); the mod removed without switching off leaves the multiplied bonus until the bonus goes once",
	"Industry Upgrades with its own workers script: loaded after AoM it takes the script without AoM seeing it; the card then says the boost is not applied (world.live boostApplied) and no pollution or effect is counted. Its booster upgrade multiplying boostFactor hides the food (FOOD_FACTOR not matched): worker bonus only",
	"bonus at the larger capacity: how many workers a town and a line bring to 30..150 places (the plan's 'one bus line is not enough' aim)",
}

function M.capacity(step)
	return M.CAPACITY[math.floor(tonumber(step) or 0)]
end

-- the arrivals vanilla's bonus wants at a capacity
function M.workersNeeded(capacity)
	local c = tonumber(capacity)
	if not c or c ~= c or c <= 0 then return nil end
	return math.ceil(c * M.WORKERS_FRACTION - 1e-9)
end

-- The food a level asks a year (D-20261126-26, see M.FOOD_PER_WORKER):
-- meat's amount by the workers wanted beyond vanilla's, times the food's
-- weight against meat's (cargo: a resource or short name; another mod's
-- cargo weighs as meat), rounded half up (tinned food's 7.5 at Lv1 is 8).
-- With M.FOOD_OR "rules" it is the cycles a year of the food's rule, one
-- unit each. At least 1 for a level that asks any (a rule of no cycles
-- would never run); nil for no level.
function M.foodPerYear(step, c)
	local cap = M.capacity(step)
	if not cap then return nil end
	local over = math.max(0, (M.workersNeeded(cap) or 0) - M.FOOD_FREE_WORKERS)
	local w = groups.weight(c) or M.REFERENCE_WEIGHT
	return math.max(1, math.floor(over * M.FOOD_PER_WORKER * w / M.REFERENCE_WEIGHT + 0.5))
end

-- whether an industry of this group with these params builds this boost
-- (a raw one whose params say so)
function M.builds(group, params)
	return group == groups.RAW and type(params) == "table" and params[M.MODE_KEY] == M.WORKERS
end

-- whether a raw industry's boost asks the trade volume (M.GATED); any
-- other group's does (boost.GATED)
function M.gated(group)
	if group == groups.RAW then return M.GATED == true end
	return true
end

-- The foods a raw industry is offered: every one it does not stock itself
-- (stocks: its own, { cargoType } tables; a fishing ground makes fish) and
-- allowed takes (nil: every one; a function or set of short names: the
-- game script's cargo with a type in this game). Resource names.
function M.foods(stocks, allowed)
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then
			local k = short(st.cargoType)
			if k then own[k] = true end
		end
	end
	local out = {}
	for _, c in ipairs(M.FOODS) do
		local k = short(c)
		local ok = allowed == nil or (type(allowed) == "function" and allowed(k) == true) or (type(allowed) == "table" and allowed[k] == true)
		if not own[k] and ok then out[#out + 1] = c end
	end
	return out
end

-- M.FOODS_KEY's value: the short names of the foods allowed takes (a
-- function or set of short names, as M.foods; nil: every one), in
-- M.FOODS' order
function M.foodsValue(allowed)
	local out = {}
	for _, c in ipairs(M.foods(nil, allowed)) do out[#out + 1] = short(c) end
	return table.concat(out, ",")
end

-- The foods a construction's params allow (a set of short names, for
-- M.foods): M.FOODS_KEY's, else M.EVERY_CLIMATE_FOODS
function M.allowedFoods(params)
	local v = type(params) == "table" and params[M.FOODS_KEY] or nil
	if type(v) ~= "string" then return M.EVERY_CLIMATE_FOODS end
	local out = {}
	for k in v:gmatch("[^,]+") do out[k] = true end
	return out
end

-- whether a cargo (resource or short name) is one of the foods
function M.isFood(c)
	local k = short(c)
	for _, f in ipairs(M.FOODS) do
		if short(f) == k then return true end
	end
	return false
end

-- The params' mode a rebuild of ours carries for a raw industry (the game
-- script, choiceParams): M.WORKERS when its boost is not fitted after the
-- rebuild or this rebuild changes the boost's level (the bridge leaves
-- with it), else as kept: M.WORKERS when the params say so, M.BRIDGE for a
-- boost fitted before U6 (no key, or the bridge's). target: the boost's
-- level after the rebuild, current: before it.
function M.mode(params, target, current)
	target, current = tonumber(target) or 0, tonumber(current) or 0
	if target == 0 or target ~= current then return M.WORKERS end
	if type(params) == "table" and params[M.MODE_KEY] == M.WORKERS then return M.WORKERS end
	return M.BRIDGE
end

-- Sets the industry subconstruction's person capacity to the level's (in
-- place; never below what the original built). sub: recipe.industrySub's.
-- Returns the capacity set, nil when none (no personCapacity: an
-- industry without workers, or M.SET_CAPACITY off).
function M.applyCapacity(sub, step)
	if not M.SET_CAPACITY or type(sub) ~= "table" or type(sub.personCapacity) ~= "table" then return nil end
	local want = M.capacity(step)
	if not want then return nil end
	local pc = {}
	for k, v in pairs(sub.personCapacity) do pc[k] = v end
	pc.capacity = math.max(tonumber(pc.capacity) or 0, want)
	sub.personCapacity = pc
	return pc.capacity
end

-- the vanilla worker bonus' factor written into the result's metadata
-- (M.WORKERS_BOOST_FACTOR; nothing while it is nil). Returns it.
function M.applyFactor(result)
	local f = tonumber(M.WORKERS_BOOST_FACTOR)
	if not f or type(result) ~= "table" then return nil end
	local md = {}
	for k, v in pairs(type(result.metadata) == "table" and result.metadata or {}) do md[k] = v end
	md.workersBoostFactor = f
	result.metadata = md
	return f
end

-- The arrivals the workers script keeps for an industry of this capacity
-- (KeepHistoryCount: vanilla's 20, at least the capacity with M.HISTORY
-- "capacity"): the bonus counts min(arrivals, this) against half the
-- capacity, so it is never out of reach, and an industry of vanilla's 20
-- counts exactly as vanilla
M.VANILLA_HISTORY = 20
function M.historyCap(capacity)
	if M.HISTORY ~= "capacity" then return M.VANILLA_HISTORY end
	local c = math.floor(tonumber(capacity) or 0)
	return math.max(M.VANILLA_HISTORY, c)
end

return M
