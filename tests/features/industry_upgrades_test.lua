-- industry_upgrades: the industry constructions' wrap, pollution control's
-- steps (cargo, factor, era), the stocks and booster rule it adds, the
-- factor while the booster runs, the rebuild queue (request, send, confirm,
-- give up, costs), the monthly upkeep and line, switching off, and the
-- industry window card (model, widgets, recipe).
local T = ...

local f = T.feature("industry_upgrades")
local ef = T.feature("emission_factors")
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"
local stockTest = require "hummer_age_of_mobility::/features/industry_upgrades/stock_test.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local C = pollution.cargo
-- the money facts of the test world's chemical plant (capacity of its
-- rules, pollution 250 while producing): filled in below its config
local CHEM
local MODULES = {
	"hummer_age_of_mobility::/features/industry_upgrades/world.lua",
}

------------------------------------------------------------------------
-- vanilla-like construction data
------------------------------------------------------------------------

-- (the construction data and the game world: industry_upgrades/game_world.lua,
-- shared with the test files of later changes)
local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local chemicalConfig, coalConfig, EMISSIONS, con, result = H.chemicalConfig, H.coalConfig, H.EMISSIONS, H.con, H.result
CHEM = H.CHEM

------------------------------------------------------------------------
-- pollution control: steps, cargo, era
------------------------------------------------------------------------

T.test("options: on by default, no settings", function()
	local o = T.options({ f }, {}).industry_upgrades
	T.eq(o.enabled, true)
	T.eq(f.params, nil)
end)

T.test("steps: seven, by era, stronger and with more cargo types the later (D-20261115-28, the seventh D-20261117-51)", function()
	T.eq(#pollution.STEPS, 7)
	local years = { 1910, 1930, 1950, 1970, 1990, 2010, 2030 }
	-- 1, 1, 2, 2, 3, 3, 4 (D-20261117-54): an industry of four stocks
	-- still takes the seventh within recipe.MAX_STOCKS
	local types = { 1, 1, 2, 2, 3, 3, 4 }
	local fs = { 0.7, 0.6, 0.4, 0.36, 0.18, 0.12, 0.03 }
	for i, s in ipairs(pollution.STEPS) do
		T.eq(s.year, years[i], "year of step " .. i)
		T.eq(#s.cargo, types[i], "cargo types of step " .. i)
		T.near(pollution.factor(i), fs[i], 1e-9, "f of step " .. i)
		if i > 1 then
			T.truthy(s.f < pollution.STEPS[i - 1].f, "stronger than the step before")
			T.truthy(#s.cargo >= #pollution.STEPS[i - 1].cargo, "no fewer types than the step before")
			T.truthy(s.upkeep > pollution.STEPS[i - 1].upkeep, "dearer to keep")
		end
	end
	T.eq(pollution.factor(0), 1); T.eq(pollution.factor(nil), 1); T.eq(pollution.factor(8), 1)
	-- a level's money is the step up to it (D-20261201-11, 「段は差額でOK」):
	-- 20, 20, 40, 70, 100, 150 and 400 x 10,000, summing up to what a step
	-- cost when it was fitted outright (20, 40, 80, 150, 250, 400, 800)
	local each = { 200000, 200000, 400000, 700000, 1000000, 1500000, 4000000 }
	local outright = { 200000, 400000, 800000, 1500000, 2500000, 4000000, 8000000 }
	local sum = 0
	for i = 1, #pollution.STEPS do
		T.eq(pollution.cost(i, 1), each[i], "the step up to " .. i)
		sum = sum + pollution.cost(i, 1)
		T.eq(sum, outright[i], "levels 1 to " .. i .. " together")
	end
	-- times the price index, each step alone; nothing for none or odd steps
	T.eq(pollution.cost(3, 2.44), math.floor(400000 * 2.44 + 0.5))
	for _, v in ipairs({ 0, 8, -1 }) do T.eq(pollution.cost(v, 1), 0, tostring(v)) end
	T.eq(pollution.cost(nil, 1), 0); T.eq(pollution.cost({}, 1), 0); T.eq(pollution.cost("x", 1), 0)
	T.eq(pollution.cost(1, nil), 200000, "no index: x1"); T.eq(pollution.cost(1, {}), 200000)
	-- the cargo by step (D-20261117-56, the processing table of
	-- D-20261120-26): built up a cargo a pair, each slot's first candidate
	-- when nothing is passed over (the industry's own: M.select, below);
	-- from the orders (pollution.ORDERS), which may still be swapped
	local O = pollution.ORDERS.processing
	local want = {}
	for i, n in ipairs({ 1, 1, 2, 2, 3, 3, 4 }) do
		want[i] = {}
		for k = 1, n do want[i][k] = O[k][1] end
	end
	for i, s in ipairs(pollution.STEPS) do
		local got = {}
		for j, c in ipairs(s.cargo) do got[j] = pollution.short(c) end
		T.eq(table.concat(got, ","), table.concat(want[i], ","), "cargo of step " .. i)
	end
	-- each pair keeps the cargo of the pair before (D-20261117-56)
	for i = 2, 7 do
		for _, c in ipairs(pollution.STEPS[i - 1].cargo) do
			local found = false
			for _, x in ipairs(pollution.STEPS[i].cargo) do if x == c then found = true end end
			T.truthy(found, "step " .. i .. " keeps " .. c)
		end
	end
	-- the first slot's candidates, in their order: every step goes on
	-- with the first slot (D-20261120-26), stone last
	local cand = {}
	for j, c in ipairs(pollution.STEPS[1].candidates) do cand[j] = pollution.short(c) end
	T.eq(table.concat(cand, ","), table.concat(pollution.ORDERS.processing[1], ","))
	for i = 2, 7 do T.eq(pollution.STEPS[i].candidates, pollution.STEPS[1].candidates, "step " .. i) end
	T.eq(pollution.STEPS[1].cargo[1], pollution.CANDIDATES[1], "the first candidate when none is chosen")
	-- the seventh: three times the amount, twice the upkeep
	local s6, s7 = pollution.STEPS[6], pollution.STEPS[7]
	for _, c in ipairs(s6.cargo) do
		local found = false
		for _, x in ipairs(s7.cargo) do if x == c then found = true end end
		T.truthy(found, "step 7 keeps " .. c)
	end
	T.eq(s7.upkeep, 2 * s6.upkeep)
	T.near(pollution.share(7), 3 * pollution.share(6), 1e-9)
	T.eq(pollution.share(6), recipe.SHARE, "the others recipe's share")
	T.near(pollution.share(7), 0.12, 1e-9)
	T.eq(s7.name.ja, "ゼロエミッション設備")
end)

T.test("steps: the defaults each slot's first candidate (clay first, the start's), substitutes only cargo of every climate, the candidates chosen where made (rubber, the tropics')", function()
	-- (sand is a cargo of every climate: every climate's list in the plan)
	local allClimates = { steel = true, machines = true, glass = true, chemicals = true, sheet_metal = true, plastic = true, tools = true, planks = true, fuel = true, sand = true }
	-- the defaults (the AoM window's table, pollution.fromYear) are each
	-- slot's first candidate: clay leads the first since the orders went to
	-- what the maps make from the start (D-20261120-26); not of every
	-- climate, so never built as they are: the construction script chooses
	-- from the candidates of every climate (choice.build)
	for i, s in ipairs(pollution.STEPS) do
		for k, c in ipairs(s.cargo) do T.eq(c, pollution.TABLES.processing[k].candidates[1], "pollution step " .. i .. " slot " .. k) end
	end
	T.eq(pollution.EVERY_CLIMATE.clay, nil, "clay is temperate and dry only")
	-- a substitute is put in by the construction script, which cannot
	-- tell the climate: every climate's only
	for _, c in ipairs(pollution.SUBSTITUTES) do T.truthy(allClimates[pollution.short(c)], "pollution substitute " .. c) end
	-- the boost (D-20261120-26): every group's cargo of every climate
	-- (coal, vehicles and dyes too), but the building material, chosen
	-- from its candidates
	local boostClimates = { coal = true, vehicles = true, dyes = true }
	for k in pairs(allClimates) do boostClimates[k] = true end
	for i, s in ipairs(boost.STEPS) do
		for g, list in pairs(s.groups) do
			for _, c in ipairs(list) do
				T.truthy(c == boost.MATERIAL or boostClimates[pollution.short(c)], "boost step " .. i .. " " .. g .. ": " .. c)
			end
		end
	end
	T.eq(boost.SUBSTITUTES, nil, "no substitutes (D-20261120-26)")
	-- the resource names vanilla uses (base/content/cargos)
	T.eq(pollution.STEPS[1].cargo[1], "::/cargos/clay/clay.cargo")
	T.eq(pollution.CANDIDATES[2], "::/cargos/stone/stone.cargo")
	T.eq(pollution.CANDIDATES[3], "::/cargos/logs/logs.cargo")
	T.eq(pollution.TABLES.raw[4].candidates[1], "::/cargos/rubber/rubber.cargo")
	T.eq(boost.STEPS[1].cargo[1], "::/cargos/planks/planks.cargo", "the boost's first level: planks (D-20261117-49)")
	T.eq(#pollution.STEPS[1].cargo, 1); T.eq(#boost.STEPS[1].cargo, 1)
end)

T.test("era: a step can be fitted from its year on, nothing before 1910 or without a year (D-20261215-01)", function()
	T.eq(pollution.unlocked(1899), 0)
	T.eq(pollution.unlocked(1900), 0, "level 1 from 1910")
	T.eq(pollution.unlocked(1909), 0)
	T.eq(pollution.unlocked(1910), 1)
	T.eq(pollution.unlocked(1929), 1, "level 2 from 1930")
	T.eq(pollution.unlocked(1930), 2)
	T.eq(pollution.unlocked(1949), 2)
	T.eq(pollution.unlocked(1950), 3)
	T.eq(pollution.unlocked(1989), 4)
	T.eq(pollution.unlocked(2029), 6)
	T.eq(pollution.unlocked(2050), 7)
	T.eq(pollution.unlocked(nil), 0)
	T.eq(pollution.unlocked("x"), 0)
end)

T.test("param: 1-based like every construction param, out of range clamped", function()
	T.eq(pollution.step(nil), 0)
	T.eq(pollution.step({}), 0)
	T.eq(pollution.step({ [pollution.PARAM_KEY] = 0 }), 0, "0 (no button pressed) is none")
	T.eq(pollution.step({ [pollution.PARAM_KEY] = 1 }), 0)
	T.eq(pollution.step({ [pollution.PARAM_KEY] = 3 }), 2)
	T.eq(pollution.step({ [pollution.PARAM_KEY] = 99 }), 7)
	for s = 0, 7 do T.eq(pollution.step({ [pollution.PARAM_KEY] = pollution.paramValue(s) }), s) end
end)

T.test("money: base amounts x the price index, a bad index counts as 1", function()
	T.eq(pollution.cost(1, 1), 200000)
	T.eq(pollution.cost(1, 2), 400000)
	T.eq(pollution.upkeep(6, 1.5), 120000)
	T.eq(pollution.cost(1, 0 / 0), 200000)
	T.eq(pollution.cost(1, -1), 200000)
	T.eq(pollution.cost(0, 2), 0)
	T.eq(pollution.upkeep(nil), 0)
end)

T.test("cargo: what the industry already stocks is passed over for the slot's next candidate, the number of types kept", function()
	-- a steel mill (group A) makes steel and sheet metal: its seventh
	-- step's sheet metal goes to the slot's next candidate. Without the map
	-- (the construction script, no choice kept) the candidates of every
	-- climate, those every new map makes counted as made
	-- (pollution.START_MADE): clay is no cargo of every climate, stone not
	-- made from the start, so logs; the fourth slot's dyes is not made from
	-- the start either, so fertilizer
	local A = { [pollution.GROUP_KEY] = "A" }
	local mill = { { cargoType = C("iron_ore") }, { cargoType = C("coal") }, { cargoType = C("steel") }, { cargoType = C("sheet_metal") } }
	local c1, f1 = pollution.cargoFor(1, mill, A)
	T.eq(#c1, 1); T.eq(c1[1], C("logs"), "no choice kept: the first candidate every start map makes"); T.eq(f1[1], 1)
	local c3 = pollution.cargoFor(3, mill, A)
	T.eq(#c3, 2); T.eq(c3[1], C("logs")); T.eq(c3[2], C("chemicals"))
	local c7, f7 = pollution.cargoFor(7, mill, A)
	T.eq(#c7, 4); T.eq(table.concat({ pollution.short(c7[1]), pollution.short(c7[2]), pollution.short(c7[3]), pollution.short(c7[4]) }, ","),
		"logs,chemicals,plastic,fertilizer", "sheet metal the mill's own: the next candidate (plastic: none of the third made from the start, the first)")
	for i = 1, 4 do T.eq(f7[i], 1, "nothing replaced, nothing scaled") end
	-- the coal mine's tools booster: its cargo is not asked for again (the
	-- boost's fifth level asks tools)
	local mine = { { cargoType = C("tools") }, { cargoType = C("coal") } }
	-- (D-20261120-26: left out, nothing in its place)
	local b5 = boost.cargoFor(5, mine)
	T.eq(#b5, 2)
	for _, c in ipairs(b5) do T.truthy(c ~= C("tools"), "tools is the mine's booster cargo") end
	T.eq(b5[1], C("fuel")); T.eq(b5[2], C("machines"), "tools left out, not replaced")
	-- every candidate of a slot taken: the slot asks nothing (fewer types)
	local all = {}
	for _, c in ipairs(pollution.TABLES.raw[1].candidates) do all[#all + 1] = { cargoType = c } end
	T.eq(#pollution.cargoFor(1, all, { [pollution.GROUP_KEY] = "raw" }), 0)
	T.eq(#pollution.cargoFor(3, all, { [pollution.GROUP_KEY] = "raw" }), 1, "the second slot still asks logs")
	T.eq(#pollution.cargoFor(0, mine), 0)
	T.eq(#pollution.cargoFor(1, nil), 1)
	-- short names: a bare name or any prefix
	T.eq(#pollution.cargoFor(1, { { cargoType = "steel" } }), 1)
	T.eq(pollution.cargoFor(1, { { cargoType = "sand" } })[1], C("chemicals"), "sand its own: the next candidate of every climate (clay is not)")
end)

T.test("cargo (D-20261117-49): the first year a cargo can be asked; a replacement only from the step's year, else planks, else fuel; its amount by what a plant makes, at most 1", function()
	-- the first step (of either kind) asking it; planks and fuel from the start
	T.eq(pollution.fromYear(C("planks")), -math.huge); T.eq(pollution.fromYear(C("fuel")), -math.huge)
	-- (D-20261120-26: a candidate of a pollution control slot from the
	-- year of the step adding the slot, either table, whichever one a
	-- map's industry takes; the boost's levels count no more, it replaces
	-- nothing: tools, machines, steel and bricks asked by no step)
	T.eq(pollution.fromYear(C("chemicals")), 1910); T.eq(pollution.fromYear(C("sand")), 1910)
	T.eq(pollution.fromYear(C("clay")), 1910); T.eq(pollution.fromYear(C("stone")), 1910, "a candidate of the first slot")
	T.eq(pollution.fromYear(C("logs")), 1910, "the processing table's first slot (the raw one's second: 1950)")
	T.eq(pollution.fromYear(C("fertilizer")), 1910, "the processing table's first slot, last")
	T.eq(pollution.fromYear(C("cement")), nil, "no candidate since the orders went to the start's cargo")
	T.eq(pollution.fromYear(C("glass")), 1950, "the processing table's second slot")
	T.eq(pollution.fromYear(C("sheet_metal")), 1950)
	T.eq(pollution.fromYear(C("rubber")), 1990, "the processing table's third slot (the raw one's fourth: 2030)")
	T.eq(pollution.fromYear(C("plastic")), 1990, "the processing table's third slot")
	T.eq(pollution.fromYear(C("tools")), nil); T.eq(pollution.fromYear(C("machines")), nil, "no pollution control's any more, nor the boost's")
	T.eq(pollution.fromYear(C("steel")), nil); T.eq(pollution.fromYear(C("bricks")), nil, "no candidate any more")
	T.eq(pollution.fromYear(C("coal")), nil, "asked by no step")
	-- a refinery (chemicals its own) with no choice kept (no map: the
	-- candidates of every climate, those of every start map counted as
	-- made, pollution.START_MADE): logs (clay of no every climate, stone
	-- not made from the start), then glass in the second slot (chemicals
	-- its own, none of the rest made from the start, planks the boost's
	-- lists'), nothing scaled
	local A = { [pollution.GROUP_KEY] = "A" }
	local refinery = { { cargoType = C("crude_oil") }, { cargoType = C("fuel") }, { cargoType = C("chemicals") }, { cargoType = C("fertilizer") } }
	local list, f = pollution.cargoFor(3, refinery, A)
	T.eq(list[1], C("logs")); T.eq(list[2], C("glass")); T.eq(f[2], 1, "a candidate, not a replacement")
	-- a saw mill (planks its own; D-20261120-26: group C): the boost's
	-- first level asks a building material, the first of every climate it
	-- does not stock and every start map makes (chemicals, the last
	-- candidate: sand is made on no start map; the map is not known here,
	-- nothing kept), no substitute and no factors
	local saw = { { cargoType = C("logs") }, { cargoType = C("planks") } }
	list, f = boost.cargoFor(1, saw, nil, { industry = "industry/saw_mill.con" })
	T.eq(#list, 1); T.eq(list[1], C("chemicals")); T.eq(f, nil)
	-- the same saw mill's fifth boost level: fuel, tools, machines
	list, f = boost.cargoFor(5, saw, nil, { industry = "industry/saw_mill.con" })
	T.eq(list[1], C("fuel")); T.eq(list[2], C("tools")); T.eq(list[3], C("machines")); T.eq(f, nil)
	-- a glass works (sand its own) at the electrostatic step: clay not of
	-- every climate, stone made on no start map (no map, no choice), so
	-- logs, then chemicals (planks, the boost's building material, U2:
	-- its cargo of every level passed over)
	local gw = { { cargoType = C("sand") }, { cargoType = C("glass") } }
	list, f = pollution.cargoFor(3, gw, A, { industry = "industry/glass_works.con", stocks = gw })
	T.eq(list[1], C("logs")); T.eq(list[2], C("chemicals")); T.eq(f[1], 1)
	-- a chemical plant at the fifth step: logs, glass (chemicals its own,
	-- none of the second slot's made from the start, planks the boost's
	-- lists'), and nothing in the third: plastic and dyes its own, logs
	-- taken, clay, rubber, paper and sawdust not of every climate (fewer
	-- types, not a cargo of another climate)
	local chem = { { cargoType = C("chemicals") }, { cargoType = C("dyes") }, { cargoType = C("plastic") } }
	list = pollution.cargoFor(5, chem, A)
	T.eq(#list, 2)
	T.eq(table.concat({ pollution.short(list[1]), pollution.short(list[2]) }, ","), "logs,glass")
	-- a machine factory (D) at the fifth step: machines are no candidate
	-- any more, plastic its own, logs the first slot's -> dyes (none made
	-- from the start, the first free one)
	local mf = { { cargoType = C("steel") }, { cargoType = C("plastic") }, { cargoType = C("machines") } }
	list = pollution.cargoFor(5, mf, { [pollution.GROUP_KEY] = "D" })
	T.eq(#list, 3); T.eq(list[3], C("dyes"))
	-- a tool factory at the seventh: nothing of its own asked (the fourth
	-- slot's fertilizer, made on every start map)
	local tf = { { cargoType = C("steel") }, { cargoType = C("planks") }, { cargoType = C("tools") } }
	list = pollution.cargoFor(7, tf, { [pollution.GROUP_KEY] = "D" })
	T.eq(#list, 4); T.eq(list[4], C("fertilizer"))
	-- the factor itself
	T.near(pollution.factorFor(C("steel"), C("machines")), 319 / 365, 1e-9)
	T.eq(pollution.factorFor(C("machines"), C("steel")), 1, "never above 1")
	T.eq(pollution.factorFor(C("coal"), C("steel")), 1, "unknown: 1")
	T.near(pollution.factorFor(C("chemicals"), C("fuel")), 365 / 730, 1e-9, "the refinery's chemicals")
	-- the amounts: a candidate passed over for the next is not scaled (a
	-- sand-taking works asks as much of the next as another asks sand)
	local cfg = { stocks = { { type = "INPUT_STOCK", cargoType = C("sand") }, { type = "OUTPUT_STOCK", cargoType = C("glass") } },
		rules = { { input = { { 4 } }, output = { [C("glass")] = 2 }, capacity = 730 } } }
	local plain = recipe.needs(1, { { type = "INPUT_STOCK", cargoType = C("logs") } }, cfg.rules)
	local next = recipe.needs(1, cfg.stocks, cfg.rules)
	-- (without the map: the logs works passes its logs over for chemicals,
	-- the sand works takes logs, stone made on no start map)
	T.eq(plain[1].cargo, C("chemicals")); T.eq(next[1].cargo, C("logs"))
	-- (D-20261120-26 item 5: each its own tier's amount, chemicals half of
	-- logs: 1460 x 4% / 16 x 8 / 4 = 7.3 -> 7, x 16 = 14.6 -> 15)
	T.eq(plain[1].lot, 7); T.eq(next[1].lot, 15, "its own weight, not scaled as a replacement")
end)

T.test("cargo (D-20261117-49 review): a saw mill and a refinery take both first steps; no year: every substitute counts", function()
	-- regression: with an industry's own cargo asked by both first steps,
	-- the boost must still find one beside pollution control's
	local saw = { stocks = { { type = "INPUT_STOCK", cargoType = C("logs") }, { type = "OUTPUT_STOCK", cargoType = C("planks") } },
		rules = { { input = { { 4 } }, output = { [C("planks")] = 2 }, capacity = 730 } } }
	-- (D-20261120-26: the boost is built first, by its group, C for a saw
	-- mill: a building material; pollution control keeps clear of it.
	-- Nothing kept: chosen without the map, candidates of every climate,
	-- those every start map makes first: as the plan's tropical saw mill)
	local plan = recipe.plan(saw.stocks, saw.rules, { pollution = 1, boost = 1 }, nil, "industry/saw_mill.con")
	T.eq(plan.pollution.why, nil); T.eq(plan.boost.why, nil, "the boost fits too")
	T.eq(plan.boost.needs[1].cargo, C("chemicals"), "planks its own, sand made on no start map: chemicals, the last building material")
	T.eq(plan.pollution.needs[1].cargo, C("fertilizer"), "logs its own, chemicals the boost's, stone and sand made on no start map: fertilizer")
	local refinery = { stocks = { { type = "INPUT_STOCK", cargoType = C("crude_oil") }, { type = "OUTPUT_STOCK", cargoType = C("fuel") },
		{ type = "OUTPUT_STOCK", cargoType = C("chemicals") } },
		rules = { { input = { { 4 } }, output = { [C("fuel")] = 2, [C("chemicals")] = 4 }, capacity = 182.5 } } }
	-- (as the game script chose them on a map making everything)
	plan = recipe.plan(refinery.stocks, refinery.rules, { pollution = 1, boost = 1 },
		{ [choice.MATERIAL_KEY] = "bricks", [choice.SLOT_KEYS[1]] = "sand" }, "industry/oil_refinery.con")
	T.eq(plan.pollution.why, nil); T.eq(plan.boost.why, nil)
	T.eq(plan.boost.needs[1].cargo, C("bricks"), "group A: the first building material")
	T.eq(plan.pollution.needs[1].cargo, C("sand"), "the slot's cargo as kept (sand, a candidate though not the first)")
	-- pick without a year: every substitute in order
	local list = pollution.pick({ C("chemicals") }, { { cargoType = C("chemicals") } }, pollution.SUBSTITUTES)
	T.eq(list[1], C("glass"), "no year: the list's first free one")
	list = pollution.pick({ C("steel") }, { { cargoType = C("steel") } }, pollution.SUBSTITUTES, 1950)
	T.eq(list[1], C("chemicals"), "steel (no step's any more) replaced as any cargo")
end)

-- a map making these cargo (short names): pollution.select's made
local function makes(...)
	local set = {}
	for _, n in ipairs({ ... }) do set[n] = true end
	return function(c) return set[pollution.short(c)] == true end
end

T.test("choice (D-20261117-56, the tables of D-20261120-26): the first slot's cargo is the first candidate the map makes, the industry's own skipped", function()
	-- the first slot alone (pollution.select; group nil: told from the stocks)
	local function choose(st, made, group)
		if group == nil then group = groups.of(nil, st) end
		return pollution.select(group, 1, { stocks = st, made = made })[1]
	end
	local function stocks(...)
		local out = {}
		for _, n in ipairs({ ... }) do out[#out + 1] = { cargoType = C(n) } end
		return out
	end
	local mill = stocks("iron_ore", "coal", "steel", "sheet_metal")
	-- a works (processing table, the start's cargo first, D-20261120-26):
	-- clay where a clay pit is, then stone, logs, chemicals, sand,
	-- fertilizer last
	T.eq(choose(mill, makes("clay", "stone", "logs"), "A"), "clay")
	T.eq(choose(mill, makes("stone", "logs", "chemicals"), "A"), "stone", "no clay made: the subarctic's quarries")
	T.eq(choose(mill, makes("logs", "chemicals", "fertilizer"), "A"), "logs", "neither clay nor stone: the tropics")
	T.eq(choose(mill, makes("chemicals", "sand"), "A"), "chemicals")
	T.eq(choose(mill, makes("sand", "fertilizer"), "A"), "sand")
	T.eq(choose(mill, makes("fertilizer"), "A"), "fertilizer", "the last only when nothing else is made")
	-- nothing made (an empty map): clay, which the card holds back
	T.eq(choose(mill, makes(), "A"), "clay", "none made: the first")
	-- made unknown (the map unreadable): the first the industry does not stock
	T.eq(choose(mill, nil, "A"), "clay")
	T.eq(choose(stocks("clay", "bricks"), nil, "A"), "stone", "a brickworks: not its own clay")
	-- the candidates' own makers: what they make themselves is skipped at
	-- the candidate stage (the next candidate, not a replacement)
	local all = makes("clay", "stone", "logs", "chemicals", "sand", "fertilizer")
	T.eq(choose(stocks("clay", "bricks"), all, "A"), "stone")
	T.eq(choose(stocks("stone", "cement"), makes("stone", "logs", "chemicals"), "A"), "logs", "a cement plant: not its own stone")
	T.eq(choose(stocks("logs", "planks", "sawdust"), makes("logs", "chemicals"), "A"), "chemicals", "a saw mill: not its own logs")
	-- a raw industry (the raw table): clay, stone, sand, chemicals
	T.eq(choose(stocks("coal"), all, "raw"), "clay")
	T.eq(choose(stocks("tools", "clay"), all, "raw"), "stone", "a clay pit: stone")
	T.eq(choose(stocks("clay"), makes("clay", "sand"), "raw"), "sand")
	T.eq(choose(stocks("clay"), makes("clay"), "raw"), "stone", "none made but its own: the first it does not stock")
	-- no group: told from the stocks (none of them an input stock: raw)
	T.eq(choose(stocks("clay"), all), "stone")
	T.eq(choose({ { type = "INPUT_STOCK", cargoType = C("clay") } }, makes("clay", "logs")), "logs", "an input: a works (logs is no raw candidate)")
	-- nil and empty stocks
	T.eq(choose(nil, all), "clay"); T.eq(choose({}, makes("chemicals")), "chemicals")
	T.eq(choose({ 1, "x", {} }, makes("clay"), "A"), "clay", "odd entries ignored")
	-- every candidate its own: the slot asks nothing
	T.eq(choose(stocks("clay", "stone", "sand", "chemicals"), all, "raw"), nil)
end)

T.test("choice (D-20261117-56, U2's keys): kept in the params, built while a cargo of the base game (an older save's too, not only the slot's candidates); every step builds on it", function()
	-- (U2: a key per slot and the boost's material, choice.lua; the key of
	-- before never read)
	T.eq(pollution.OLD_CHOICE_KEY, "hummer_aom_upg_pollution_cargo")
	T.eq(pollution.CHOICE_KEY, nil); T.eq(pollution.choiceOf, nil)
	local function first(params, group, st)
		local p = {}
		for k, v in pairs(params) do p[k] = v end
		p[pollution.GROUP_KEY] = group
		return pollution.short(pollution.cargoFor(1, st or {}, p)[1])
	end
	-- (D-20261120-26, 「古い貨物のまま残す」: what the keys keep is built
	-- as it is while it is a cargo of the base game, groups.TIERS, a
	-- candidate of the slot or not: an older save's cargo the game script
	-- keeps, one an order swapped since dropped. Anything else is chosen
	-- afresh, without the map: logs, the first of every climate every start
	-- map makes)
	T.eq(first({ [choice.SLOT_KEYS[1]] = "cement" }, "A"), "cement", "no candidate any more: kept")
	T.eq(first({ [choice.SLOT_KEYS[1]] = "cement" }, "raw"), "cement", "not a raw candidate: kept")
	T.eq(first({ [choice.SLOT_KEYS[1]] = "bricks" }, "A"), "bricks", "never a candidate: kept")
	T.eq(first({ [choice.SLOT_KEYS[1]] = "steel" }, "A"), "steel", "an older save's substitute: kept")
	T.eq(first({ [choice.SLOT_KEYS[1]] = "no_such_cargo" }, "A"), "logs", "no cargo of the base game: chosen afresh")
	T.eq(first({ [choice.SLOT_KEYS[1]] = "" }, "A"), "logs", "nothing kept (choice.NONE)")
	T.eq(first({ [choice.SLOT_KEYS[1]] = 3 }, "A"), "logs")
	T.eq(first({ [choice.SLOT_KEYS[1]] = C("cement") }, "A"), "logs", "the short name only")
	T.eq(first({ [pollution.OLD_CHOICE_KEY] = "cement" }, "A"), "logs", "the key of before is not read")
	for i = 1, 7 do T.truthy(pollution.chooses(i), "step " .. i) end
	for _, i in ipairs({ 0, 8, 1.5 }) do T.eq(pollution.chooses(i), false, "step " .. i) end
	T.eq(pollution.chooses(nil), false)
	local A = { [pollution.GROUP_KEY] = "A", [choice.SLOT_KEYS[1]] = "cement" }
	local mill = { { cargoType = C("iron_ore") }, { cargoType = C("coal") }, { cargoType = C("steel") }, { cargoType = C("sheet_metal") } }
	T.eq(pollution.cargoFor(1, mill, A)[1], C("cement")); T.eq(pollution.cargoFor(2, mill, A)[1], C("cement"))
	T.eq(#pollution.cargoFor(1, mill, A), 1)
	-- the later steps keep the first slot's choice and add their slots
	local c3 = pollution.cargoFor(3, mill, A)
	T.eq(c3[1], C("cement")); T.eq(c3[2], C("chemicals")); T.eq(#c3, 2)
	-- a choice that became the industry's own: the slot's first free one
	local gw = { { cargoType = C("sand") }, { cargoType = C("glass") } }
	local list, f = pollution.cargoFor(1, gw, { [pollution.GROUP_KEY] = "A", [choice.SLOT_KEYS[1]] = "sand" }, { industry = "industry/glass_works.con" })
	T.eq(list[1], C("logs"), "clay of no every climate, stone made on no start map"); T.eq(f[1], 1)
	-- the boost takes no slot's choice (its material has a key of its own)
	T.eq(boost.cargoFor(1, mill, A, { industry = "industry/steel_mill.con" })[1], C("planks"))
	T.eq(boost.cargoFor(1, mill, { [choice.MATERIAL_KEY] = "bricks" }, { industry = "industry/steel_mill.con" })[1], C("bricks"))
	-- the wrapper builds the chosen cargo from the construction's params,
	-- the group told from the original (chemical plant: A)
	wrap.reset()
	wrap.useFnImpl = function() return function(c) return result(c.stockListConfig) end end
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	local res = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = pollution.paramValue(1), [choice.SLOT_KEYS[1]] = "cement" })
	T.eq(recipe.industrySub(res).stocks[2].cargoType, C("cement"), "right behind the input")
	-- none kept (a construction fitted before the choice): the first
	-- candidate of every climate every start map makes
	res = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = pollution.paramValue(1) })
	T.eq(recipe.industrySub(res).stocks[2].cargoType, C("logs"))
	-- a later step: the choice kept, the plant's own chemicals passed over
	res = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = pollution.paramValue(3), [choice.SLOT_KEYS[1]] = "cement" })
	T.eq(recipe.industrySub(res).stocks[2].cargoType, C("cement")); T.eq(recipe.industrySub(res).stocks[3].cargoType, C("glass"))
	wrap.useFnImpl = nil
end)

------------------------------------------------------------------------
-- the stocks and rule a step adds
------------------------------------------------------------------------

T.test("needs: a few percent of the yearly production, split over the types, at least one a cycle", function()
	local cfg = chemicalConfig()
	-- 7 a cycle x 121.67 cycles = 852 a year
	T.near(recipe.productionPerYear(cfg.rules), 7 * 30.41666667 * 4, 1e-6)
	-- (planks chosen: the plant's own chemicals would be replaced and scaled)
	local n1 = recipe.needs(1, cfg.stocks, cfg.rules, nil, { [choice.SLOT_KEYS[1]] = "planks" })
	T.eq(#n1, 1)
	-- (D-20261120-26: the step's unit is 4% / 16, the reference's sand;
	-- planks weigh 8, half of it)
	T.eq(n1[1].lot, 4, "852 x 4% / 16 x 8 / 4 cycles")
	T.eq(n1[1].perYear, 16)
	T.eq(n1[1].capacity, 100, "level 1: the fixed 100 (D-20261117-58)")
	local total = 0
	for _, n in ipairs(recipe.needs(6, cfg.stocks, cfg.rules)) do total = total + n.perYear end
	-- (the lower steps' cargo kept at their amount, D-20261207-09, and the
	-- newest slot raised 1.5 times at steps 2, 4 and 6, D-20261209-02:
	-- under 9%, the reference's 8.9%)
	T.truthy(total / 852 < 0.09, "the last step stays near 4-9% (" .. total .. ")")
	-- a small producer (glass works, 365 a year): at least one unit a cycle
	local glass = { { input = { { 4 } }, output = { [C("glass")] = 2 }, capacity = 22.8125 * 8 } }
	-- (without the map: logs, chemicals, plastic; logs, raw, weigh 16, kept
	-- at step 2's 1.5 x step 1's 365 x 4% / 16 x 16 = 21.9 a year, 5 a
	-- cycle (D-20261207-09, D-20261209-02; by step 6's share alone 8.3, 2 a
	-- cycle); chemicals raised at step 4, 1.5 x 4.9 = 7.3 a year, 2 a
	-- cycle; plastic rounds to 0 and is lifted to 1)
	local small = recipe.needs(6, { { type = "INPUT_STOCK", cargoType = C("sand") } }, glass)
	T.eq(#small, 3)
	for _, n in ipairs(small) do
		T.eq(n.lot, ({ [C("logs")] = 5, [C("chemicals")] = 2 })[n.cargo] or 1, pollution.short(n.cargo)); T.eq(n.capacity, 200, "level 6: 200, not the 8 of before")
	end
	-- boosters and an unknown production: still one a cycle
	T.eq(recipe.productionPerYear(coalConfig().rules), 320, "the booster is not production")
	T.eq(recipe.needs(1, {}, nil)[1].lot, 1)
	T.eq(#recipe.needs(0, {}, {}), 0)
end)

-- one cargo at a share of 1: the step takes the whole production a year
local function oneCargo()
	return { cargoFor = function() return { C("tools") } end, share = function() return 1 end }
end
local function perYear(n) return { { input = { { 0 } }, output = { [C("coal")] = n }, capacity = 4 } } end

T.test("needs: the stock size is fixed by level, 100 to level 4 and 200 from 5 (D-20261117-58)", function()
	T.eq(recipe.MIN_STOCK, nil, "no least size any more"); T.eq(recipe.STOCK_YEARS, nil, "not sized by years")
	-- both kinds, levels 1, 4, 5, 7, a small and a coal mine's production:
	-- the size follows the level only, the lot the amount as before
	local small = { { input = { { 0 } }, output = { [C("glass")] = 2 }, capacity = 22.8125 * 8 } }
	local sand = { { type = "INPUT_STOCK", cargoType = C("sand") } }
	for _, kind in ipairs({ pollution, boost }) do
		for _, case in ipairs({ { 1, 100 }, { 4, 100 }, { 5, 200 }, { 7, 200 } }) do
			local step, size = case[1], case[2]
			for _, rules in ipairs({ small, perYear(13) }) do
				local needs = recipe.needs(step, sand, rules, kind)
				T.truthy(#needs > 0, kind.ID .. " " .. step)
				for _, n in ipairs(needs) do
					T.eq(n.capacity, size, kind.ID .. " level " .. step .. " " .. tostring(n.cargo))
					T.eq(n.perYear, n.lot * recipe.RATE)
				end
			end
		end
	end
	-- the lot is what it was: the coal mine's 13 a cycle, the least 1
	local n = recipe.needs(1, {}, perYear(13), oneCargo())[1]
	T.eq(n.lot, 13); T.eq(n.perYear, 52); T.eq(n.capacity, 100, "the coal mine's tools hold 100 in vanilla too")
	-- a small industry that held 8 before (1 a cycle) now holds 100 / 200
	local least = recipe.needs(1, {}, perYear(1), oneCargo())[1]
	T.eq(least.lot, 1); T.eq(least.capacity, 100)
	T.eq(recipe.needs(5, {}, perYear(1), oneCargo())[1].capacity, 200)
	-- nothing known of the production: one a cycle, the level's size
	T.eq(recipe.needs(1, {}, nil, oneCargo())[1].capacity, 100)
	T.eq(recipe.needs(7, {}, {}, oneCargo())[1].capacity, 200)
	-- a lot over the size (a huge production): the stock still holds one
	-- cycle, or the booster could never start
	local huge = recipe.needs(4, {}, perYear(150), oneCargo())[1]
	T.eq(huge.lot, 150); T.eq(huge.capacity, 150)
	T.eq(recipe.needs(7, {}, perYear(150), oneCargo())[1].capacity, 200)
	-- stockSize: nil / 0 / odd input stay safe
	T.eq(recipe.stockSize(nil), 100); T.eq(recipe.stockSize(0, nil), 100); T.eq(recipe.stockSize("5"), 200)
	T.eq(recipe.stockSize(5, 250.6), 250)
end)

T.test("needs: storage enlarges the stocks a step adds as the industry's own (D-20261126-27), whichever is applied first", function()
	local kinds = require("hummer_age_of_mobility::/features/industry_upgrades/kinds.lua")
	for _, case in ipairs({ { 1, 100 }, { 5, 200 } }) do
		for sStep = 0, 3 do
			local m = storage.multiplier(sStep)
			local cfg = chemicalConfig()
			local params = { [choice.SLOT_KEYS[1]] = "planks", [storage.PARAM_KEY] = storage.paramValue(sStep),
				[pollution.PARAM_KEY] = pollution.paramValue(case[1]), [boost.PARAM_KEY] = boost.paramValue(case[1]) }
			local plan = recipe.plan(cfg.stocks, cfg.rules, { storage = sStep, pollution = case[1], boost = case[1] }, params)
			for _, id in ipairs({ "pollution", "boost" }) do
				T.truthy(#plan[id].needs > 0, id)
				for _, nd in ipairs(plan[id].needs) do T.eq(nd.capacity, math.floor(case[2] * m + 0.5), id .. " " .. case[1] .. " with storage " .. sStep) end
			end
			-- through a result in the wrapper's order and in the reverse: the same stocks
			local function build(order)
				local r = result(chemicalConfig())
				for _, kind in ipairs(order) do
					local step = kind.ID == "storage" and sStep or case[1]
					if step > 0 then recipe.apply(r, step, kind, params) end
				end
				local out = {}
				for i, st in ipairs(r.subconstructions[2].stocks) do out[i] = pollution.short(st.cargoType) .. "=" .. st.capacity end
				-- (by cargo: the boost's and pollution control's stocks swap
				-- places with the order, their sizes must not change)
				table.sort(out)
				return table.concat(out, ","), r.subconstructions[2]
			end
			local reverse = {}
			for i = #kinds.APPLY, 1, -1 do reverse[#reverse + 1] = kinds.APPLY[i] end
			local a, sub = build(kinds.APPLY)
			local b = build(reverse)
			T.eq(b, a, "storage last gives what storage first gives (case " .. case[1] .. ", storage " .. sStep .. ")")
			T.eq(sub.stocks[1].capacity, math.floor(chemicalConfig().stocks[1].capacity * m + 0.5))
			local seen = 0
			for _, st in ipairs(sub.stocks) do
				if st.decayRateFactor == 0 then seen = seen + 1; T.eq(st.capacity, math.floor(case[2] * m + 0.5)) end
			end
			T.truthy(seen >= 2, "both kinds' stocks found (" .. seen .. ")")
		end
	end
end)

T.test("stock test: its stocks keep their own size, not the upgrades'", function()
	T.eq(stockTest.CAPACITY, 8)
	local cfg = chemicalConfig()
	local r = result(cfg)
	local had = #r.subconstructions[2].stocks
	local out, info = stockTest.apply(r, { [stockTest.PARAM_TOTAL] = had + 3 })
	T.truthy(info and #info.added == 3, "three stocks added")
	local seen = 0
	for _, st in ipairs(out.subconstructions[2].stocks) do
		if st.decayRateFactor == 0 then seen = seen + 1; T.eq(st.capacity, 8) end
	end
	T.eq(seen, 3)
end)

T.test("apply: stocks right behind the inputs, every rule padded, one booster with the marker", function()
	local cfg = chemicalConfig()
	local r = result(cfg)
	local sharedInput = r.subconstructions[2].rules[1].input
	local out, needs = recipe.apply(r, 3)
	T.eq(#needs, 2)
	local sub = out.subconstructions[2]
	T.eq(#sub.stocks, 5)
	T.eq(sub.stocks[1].cargoType, C("chemicals"))
	-- (no choice kept, no map: logs, the first every start map makes)
	T.eq(sub.stocks[2].cargoType, C("logs")); T.eq(sub.stocks[2].type, "INPUT_STOCK")
	T.eq(sub.stocks[3].cargoType, C("glass"), "chemicals its own: the second slot's next candidate")
	T.eq(sub.stocks[4].cargoType, C("dyes"), "outputs move back")
	T.eq(sub.stocks[2].decayRateFactor, 0)
	T.eq(#sub.rules, 2)
	local prod = sub.rules[1]
	T.eq(#prod.input, 1); T.eq(#prod.input[1], 3, "one amount per input stock")
	T.eq(prod.input[1][1], 6); T.eq(prod.input[1][2], 0); T.eq(prod.input[1][3], 0)
	T.eq(#sharedInput[1], 1, "the original's shared configuration is not changed")
	local ours = sub.rules[2]
	T.truthy(recipe.isOurs(ours))
	T.eq(ours.booster, true); T.eq(ours.capacity, recipe.RATE)
	T.eq(next(ours.output), nil, "no output")
	T.eq(ours.input[1][1], 0, "not the industry's own input")
	T.eq(ours.input[1][2], needs[1].lot); T.eq(ours.input[1][3], needs[2].lot)
	T.truthy(ours.boostFactor > 0.01 and ours.boostFactor < 0.02, "0 asserts in the engine; above Industry Upgrades' order range")
end)

T.test("apply: a raw industry's vanilla booster stays as it is, only padded (D-20261116-50)", function()
	local r = result(coalConfig())
	recipe.apply(r, 3)
	local sub = r.subconstructions[2]
	T.eq(sub.stocks[1].cargoType, C("tools")); T.eq(sub.stocks[1].capacity, 100)
	local vb = sub.rules[2]
	T.eq(vb.booster, true); T.eq(vb.boostFactor, 1); T.eq(vb.capacity, 4)
	T.eq(vb.input[1][1], 13, "its tools amount"); T.eq(vb.input[1][2], 0); T.eq(vb.input[1][3], 0)
	T.eq(#vb.input[1], 3)
	T.truthy(not recipe.isOurs(vb))
	T.truthy(recipe.isOurs(sub.rules[3]))
end)

T.test("apply: nothing added without an industry, without cargo, or over the stock limit", function()
	local _, n, why = recipe.apply({ subconstructions = { { models = {} } } }, 1)
	T.eq(n, nil); T.eq(why, "no industry")
	_, n, why = recipe.apply(nil, 1)
	T.eq(why, "no industry")
	local full = { stocks = {}, rules = {} }
	-- 14 + 3 (step 5) = 17, over recipe.MAX_STOCKS (16)
	for i = 1, 14 do full.stocks[i] = { type = "INPUT_STOCK", cargoType = C("x" .. i) } end
	local r = result(full)
	_, n, why = recipe.apply(r, 5)
	T.eq(why, "too many stocks"); T.eq(#r.subconstructions[2].stocks, 14, "left alone")
	-- 13 + 3 = 16, at the limit: taken
	local edge = { stocks = {}, rules = {} }
	for i = 1, 13 do edge.stocks[i] = { type = "INPUT_STOCK", cargoType = C("x" .. i) } end
	local re = result(edge)
	_, n, why = recipe.apply(re, 5)
	T.eq(why, nil); T.eq(#re.subconstructions[2].stocks, 16, "16 stocks, the limit")
	-- every candidate of the first slot its own (a raw industry: no input)
	local all = { stocks = {}, rules = {} }
	for _, c in ipairs(pollution.TABLES.raw[1].candidates) do all.stocks[#all.stocks + 1] = { type = "OUTPUT_STOCK", cargoType = c } end
	_, n, why = recipe.apply(result(all), 1)
	T.eq(why, "no cargo")
end)

T.test("live: ours found by its marker, running by its last cycle, other boosters apart", function()
	local rules = {
		{ input = { { 0, 0 } }, output = { x = 1 } },
		{ booster = true, boostFactor = 1, input = { { 13, 0 } } },
		{ booster = true, boostFactor = recipe.BOOST, input = { { 0, 3 } } },
		-- Industry Upgrades' order booster (0.001) is not ours
		{ booster = true, boostFactor = 0.001, input = { { 0, 0 } } },
	}
	local hist = { [3] = { { time = 0, interval = 100 }, { time = 500, interval = 300 } } }
	local l = recipe.live(rules, hist, 700)
	T.eq(l.ours, 3); T.eq(l.running, true); T.eq(l.other, false)
	T.eq(l.inputs[2], 3); T.eq(l.inputs[1], nil)
	T.eq(recipe.live(rules, hist, 801).running, false, "its cycle is over")
	hist[2] = { { time = 650, interval = 100 } }
	T.eq(recipe.live(rules, hist, 700).other, true, "the vanilla booster runs")
	T.eq(recipe.live({}, {}, 1).ours, nil)
	T.eq(recipe.live(nil, nil, nil).running, false)
	T.eq(recipe.running({ { time = 1 } }, 0), false, "no interval")
end)

T.test("factor: in every state of the industry, never more pollution than vanilla", function()
	-- vanilla's emission (emissions.script.tl) by state, with and without our booster
	local lv = { 10, 250, 500, 750 }
	for _, step in ipairs({ 1, 3, 6 }) do
		for _, workers in ipairs({ false, true }) do
			for _, full in ipairs({ false, true }) do
				for _, other in ipairs({ false, true }) do
					local info = { running = true, workers = workers, full = full, other = other, producing = true }
					local scale = full and 0.5 or 1
					local base = 2 + (workers and 1 or 0)
					local vanilla = recipe.emissionAt(lv, (base + (other and 1 or 0)) * scale)
					local ours = recipe.emissionAt(lv, (base + 1) * scale) * recipe.factor(step, lv, info)
					T.truthy(ours <= vanilla * pollution.factor(step) + 1e-6, string.format("step %d workers %s full %s other %s: %g > %g", step,
						tostring(workers), tostring(full), tostring(other), ours, vanilla * pollution.factor(step)))
					T.near(ours, vanilla * pollution.factor(step), 1e-6, "exactly f x vanilla")
				end
			end
		end
	end
end)

T.test("live: Industry Upgrades' order booster (0.001) and ours multiplied by its booster upgrade", function()
	T.truthy(not recipe.isOurs({ booster = true, boostFactor = 0.001 }))
	T.truthy(recipe.isOurs({ booster = true, boostFactor = recipe.BOOST * 1.25 }))
	T.truthy(recipe.isOurs({ booster = true, boostFactor = recipe.BOOST * 3 }))
	T.truthy(not recipe.isOurs({ booster = true, boostFactor = 0.5 }))
	T.truthy(not recipe.isOurs({ booster = false, boostFactor = recipe.BOOST }))
end)

T.test("factor: f while ours runs, the boost step taken back out; vanilla (nil) when it does not", function()
	local lv = { 10, 250, 500, 750 }
	T.eq(recipe.factor(3, lv, { running = false, producing = true }), nil, "not consuming: vanilla")
	T.eq(recipe.factor(0, lv, { running = true, producing = true }), nil, "nothing fitted")
	-- producing, ours the only booster: 500 would be emitted, 250 is meant
	T.near(recipe.factor(3, lv, { running = true, producing = true }), 0.4 * 0.5, 1e-9)
	-- with the worker boost: 750 for 500
	T.near(recipe.factor(3, lv, { running = true, producing = true, workers = true }), 0.4 * 500 / 750, 1e-9)
	-- another booster runs: its step is its own
	T.near(recipe.factor(3, lv, { running = true, producing = true, other = true }), 0.4, 1e-9)
	-- the producing flag is not trusted (it flips between looks): taken
	-- back as if producing, never too little
	T.near(recipe.factor(3, lv, { running = true, producing = false }), 0.2, 1e-9)
	-- output stocks full: vanilla halves the index, 1.5 (130) with ours, 1.0 (10) without
	T.near(recipe.factor(1, lv, { running = true, full = true }), 0.7 * 10 / 130, 1e-9)
	T.near(recipe.factor(1, lv, { running = true, full = true, workers = true }), 0.7 * 130 / 250, 1e-9)
	-- no levels known: vanilla's ratios
	T.near(recipe.factor(1, nil, { running = true, producing = true }), 0.7 * 0.5, 1e-9)
	T.near(recipe.compensation({ 0, 0, 0, 0 }, { running = true, producing = true }), 1, 1e-9, "no division by 0")
	T.near(recipe.compensation({ 2, 10 }, { running = true, producing = true }), 1, 1e-9, "a table without boost levels")
	T.near(recipe.emissionAt(lv, 1.5), 130, 1e-9)
	T.near(recipe.emissionAt(lv, 9), 750, 1e-9, "clamped")
	T.near(recipe.emissionAt(lv, 0.5), 130, 1e-9, "as vanilla: clamped to 1, lerped by the fraction")
end)

------------------------------------------------------------------------
-- the construction wrap
------------------------------------------------------------------------

local TEXTS = { pollution = { name = "Pollution control", tooltip = "t", none = "None", steps = { "a", "b", "c", "d", "e", "f" } } }

T.test("wrap: an industry's updateScript -> ours, the original and its params kept, the step param added", function()
	local d = con()
	local params = d.updateScript.params
	local what, original = wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	T.eq(what, "wrapped")
	T.eq(original, "::/industries/chemical_plant/chemical_plant.script@updateFn")
	T.eq(d.updateScript.fileName, wrap.WRAPPER)
	T.eq(d.updateScript.params.stockListConfig, params.stockListConfig, "top level kept for vanilla's postRun")
	T.eq(d.updateScript.params[wrap.MARKER].original, original)
	T.truthy(wrap.entry(d.updateScript))
	local p
	for _, x in ipairs(d.params) do if x.key == pollution.PARAM_KEY then p = x end end
	T.eq(p.key, pollution.PARAM_KEY)
	T.eq(#p.values, 8); T.eq(p.values[1], "None"); T.eq(p.values[7], "f")
	T.eq(p.defaultIndex, 1); T.eq(p.postConstructionModifiable, false)
	T.eq(d.params[1].key, "inputEnabled", "vanilla's params stay")
end)

T.test("wrap: never twice - again on the same data, or inside another mod's wrapper", function()
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	local what = wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	T.eq(what, "again")
	T.eq(d.updateScript.fileName, wrap.WRAPPER)
	local n = 0
	for _, p in ipairs(d.params) do if p.key == pollution.PARAM_KEY then n = n + 1 end end
	T.eq(n, 1, "one step param")
	-- Industry Upgrades wrapped after us: its wrapper outside, our entry in its params
	local iu = { isIndustry = true, updateScript = { fileName = "stardorn_industry_upgrades::/industry_upgrades/construction.script@update",
		params = { industryUpgrades = { mod = "stardorn_industry_upgrades" }, [wrap.MARKER] = d.updateScript.params[wrap.MARKER] } } }
	T.eq(wrap.patchCon("x.con", iu, TEXTS), "again")
	T.eq(iu.updateScript.fileName, "stardorn_industry_upgrades::/industry_upgrades/construction.script@update", "theirs stays outside")
	-- Industry Upgrades wrapped first: we wrap it, theirs is our original
	local first = { isIndustry = true, updateScript = { fileName = "stardorn_industry_upgrades::/industry_upgrades/construction.script@update",
		params = { industryUpgrades = { mod = "stardorn_industry_upgrades" }, stockListConfig = chemicalConfig() } } }
	local w2, orig = wrap.patchCon("::/industries/x/x.con", first, TEXTS)
	T.eq(w2, "wrapped")
	T.eq(orig, "stardorn_industry_upgrades::/industry_upgrades/construction.script@update")
	T.truthy(first.updateScript.params.industryUpgrades, "their entry handed on")
	-- our wrapper without our entry: refused (it would call itself)
	local lost = { isIndustry = true, updateScript = { fileName = wrap.WRAPPER, params = {} } }
	T.eq(wrap.patchCon("x.con", lost, TEXTS), nil)
	-- another mod's entry under our key without our mod id is not ours
	local fake = { isIndustry = true, updateScript = { fileName = "a.script@f", params = { [wrap.MARKER] = { original = "z" } } } }
	T.eq(wrap.patchCon("x.con", fake, TEXTS), "wrapped")
end)

T.test("wrap: not an industry, Export Hub, no updateScript: left alone", function()
	local station = { updateScript = { fileName = "s.script@f", params = {} } }
	T.eq(wrap.patchCon("x.con", station, TEXTS), nil)
	T.eq(station.updateScript.fileName, "s.script@f")
	local hub = { isIndustry = true, metadata = { haryExportHub = true }, updateScript = { fileName = "h.script@f" } }
	local what, why = wrap.patchCon("x.con", hub, TEXTS)
	T.eq(what, nil); T.eq(why, "export hub")
	T.eq(select(2, wrap.patchCon("x.con", { isIndustry = true }, TEXTS)), "no updateScript")
	T.eq(select(2, wrap.patchCon("x.con", { isIndustry = true, updateScript = { fileName = "" } }, TEXTS)), "no updateScript")
	T.eq(wrap.patchCon("x.con", nil, TEXTS), nil)
end)

T.test("absoluteRef: relative to the .con's directory, absolute and other mods' refs kept", function()
	T.eq(wrap.absoluteRef("a.script@f", "::/industries/x/x.con"), "::/industries/x/a.script@f")
	T.eq(wrap.absoluteRef("/industries/a.script@f", "m::/x/y.con"), "m::/industries/a.script@f")
	T.eq(wrap.absoluteRef("m::/a.script@f", "::/x.con"), "m::/a.script@f")
	T.eq(wrap.absoluteRef("a.script@f", "x.con"), "::/a.script@f")
	T.eq(wrap.absoluteRef(nil, "x.con"), nil)
end)

T.test("run: the original with its own params, then the step's stocks; step 0 or input off: untouched", function()
	wrap.reset()
	local seen
	wrap.useFnImpl = function(ref)
		T.eq(ref, "::/industries/chemical_plant/chemical_plant.script@updateFn")
		return function(capture, params)
			seen = { capture = capture, params = params }
			return result(capture.stockListConfig)
		end
	end
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	local capture = d.updateScript.params
	local r = wrap.run(capture, { [pollution.PARAM_KEY] = 2, seed = 7 })
	T.eq(seen.capture[wrap.MARKER], nil, "the original does not see our entry")
	T.truthy(seen.capture.stockListConfig)
	T.eq(seen.params.seed, 7)
	T.eq(#r.subconstructions[2].stocks, 4, "one stock for step 1")
	T.truthy(recipe.isOurs(r.subconstructions[2].rules[2]))
	T.eq(capture[wrap.MARKER] ~= nil, true, "our entry stays in the shared params")
	r = wrap.run(capture, { seed = 7 })
	T.eq(#r.subconstructions[2].stocks, 3, "no step")
	r = wrap.run(capture, { [pollution.PARAM_KEY] = 7, inputEnabled = 1 })
	T.eq(#r.subconstructions[2].stocks, 3, "input off")
	r = wrap.run(capture, { [pollution.PARAM_KEY] = 7, inputEnabled = 2 })
	-- (step 6 asks three slots; without the map the third has nothing for
	-- a chemical plant: plastic and dyes its own, logs the first slot's,
	-- clay, rubber, paper and sawdust of some climates only: two types)
	T.eq(#r.subconstructions[2].stocks, 5, "input on: step 6 (two cargo types without the map)")
	T.raises(function() wrap.run({}, {}) end)
	wrap.useFnImpl = nil
end)

T.test("run: a failing step hands back the original's result, one line per Lua state", function()
	wrap.reset()
	local lines = {}
	wrap.sayImpl = function(m) lines[#lines + 1] = m end
	local original = result(chemicalConfig())
	wrap.useFnImpl = function() return function() return original end end
	local realApply = recipe.apply
	recipe.apply = function() error("boom") end
	local cap = { [wrap.MARKER] = { original = "o.script@f", mod = wrap.MOD_ID } }
	local r = wrap.run(cap, { [pollution.PARAM_KEY] = 2 })
	T.eq(r, original, "the original result")
	wrap.run(cap, { [pollution.PARAM_KEY] = 2 })
	T.eq(#lines, 1)
	T.truthy(lines[1]:find("pollution not added", 1, true) and lines[1]:find("boom", 1, true), lines[1])
	recipe.apply = realApply
	-- nothing to add (every candidate of the first slot stocked, an
	-- unknown original without inputs: raw): one line too, result kept
	lines = {}
	local all = { stocks = {}, rules = {} }
	for _, c in ipairs(pollution.TABLES.raw[1].candidates) do all.stocks[#all.stocks + 1] = { type = "OUTPUT_STOCK", cargoType = c } end
	original = result(all)
	T.eq(wrap.run(cap, { [pollution.PARAM_KEY] = 2 }), original)
	T.truthy(lines[1]:find("no cargo", 1, true))
	wrap.useFnImpl, wrap.sayImpl = nil, nil
	wrap.reset()
end)

T.test("construction.script: data().updateFn is wrap.run", function()
	wrap.useFnImpl = function() return function(c) return result(c.stockListConfig) end end
	local fn = T.mock.useFn("hummer_age_of_mobility::/features/industry_upgrades/construction.script@updateFn")
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	T.eq(#fn(d.updateScript.params, { [pollution.PARAM_KEY] = 2 }).subconstructions[2].stocks, 4)
	wrap.useFnImpl = nil
end)

T.test("modifier: industries wrapped, others passed on; one line for the first", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ ef, f }, T.options({ ef, f }, {}), addModifier)
	local a = w.applyModifiers("loadConstruction", "::/industries/chemical_plant/chemical_plant.con", con())
	T.eq(a.updateScript.fileName, wrap.WRAPPER)
	local b = w.applyModifiers("loadConstruction", "::/industries/coal_mine/coal_mine.con", con(coalConfig()))
	T.eq(b.updateScript.fileName, wrap.WRAPPER)
	-- the construction menu's tooltips: the factors in the player's language
	for _, c in ipairs({ { "chemical_plant", con }, { "coal_mine", function() return con(coalConfig()) end } }) do
		for lang, want in pairs({ en = "1.75", de = "1,75" }) do
			T.inLanguage(lang, function()
				local d = w.applyModifiers("loadConstruction", "::/industries/" .. c[1] .. "/" .. c[1] .. ".con", c[2]())
				local tip
				for _, p in ipairs(d.params) do if p.key == boost.PARAM_KEY then tip = p.tooltip end end
				T.truthy(tip and tip:find(want, 1, true), c[1] .. " " .. lang .. ": " .. tostring(tip))
			end)
		end
	end
	local s = w.applyModifiers("loadConstruction", "station.con", { updateScript = { fileName = "s@f" } })
	T.eq(s.updateScript.fileName, "s@f")
	T.eq(w.logsWith("industry_upgrades: wrapped"), 1)
	T.eq(wrap.entry(a.updateScript).noPollution, nil, "factors on: pollution control built in")
	-- pollution factors off or not in the index: wrapped for the boost and
	-- storage, but marked so pollution control is not built in (its booster
	-- would only add vanilla's boost step), one line
	for _, case in ipairs({ { list = { f }, raw = {} }, { list = { ef, f }, raw = { emission_factors = 1 } } }) do
		local w3 = T.mock.world()
		T.dispatch.installModifiers(case.list, T.options(case.list, case.raw), addModifier)
		local c = w3.applyModifiers("loadConstruction", "::/industries/chemical_plant/chemical_plant.con", con())
		T.eq(c.updateScript.fileName, wrap.WRAPPER)
		T.eq(wrap.entry(c.updateScript).noPollution, true)
		w3.applyModifiers("loadConstruction", "::/industries/coal_mine/coal_mine.con", con(coalConfig()))
		T.eq(w3.logsWith("pollution control not built in: \"Pollution factors\""), 1)
	end
	-- switched off: no modifier at all
	local w2 = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, { industry_upgrades = 1 }), addModifier)
	T.eq(w2.modifiers.loadConstruction, nil)
end)

------------------------------------------------------------------------
-- the game: a world with industries
------------------------------------------------------------------------

local FILE = H.FILE
local OUR_BOOST = recipe.BOOST

-- a world where industries can be built, rebuilt and read (game_world.lua)
local world2 = H.world2

-- the clock the game script reads: os.time, under the test's control
local realTime = os.time
local clock = 1000
local function tick(s) clock = clock + (s or 1) end
local function withClock(fn)
	os.time = function() return clock end
	local ok, err = pcall(fn)
	os.time = realTime
	if not ok then error(err, 0) end
end

-- one update of a new worker (fresh module locals: no look skipped)
local BOTH = { "emission_factors", "industry_upgrades" }

local function update(w)
	local s = T.worker(BOTH, w, { modules = MODULES })
	world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	s.update(nil, w.state, 1)
end

-- as the card sends it, in this world's year
local function applyNow(w, c, step)
	T.worker(BOTH, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY,
		{ construction = c, kind = "pollution", step = step })
end

-- a step of a later year is not out yet: the rebuild tests ask for a
-- level in the year it comes, then go back to theirs (one level up at a
-- time, D-20261201-11: each starts from the level below)
local function apply(w, c, step)
	local s = pollution.STEPS[tonumber(step) or 0]
	local year = w.year
	if s and type(c) == "number" then w.year = s.year end
	applyNow(w, c, step)
	w.year = year
end

local function slice(w) return w.state.data and w.state.data.f.industry_upgrades or nil end

T.test("game: request -> rebuild sent (no callback) -> the same construction with the new step -> fitting cost booked", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 2)
		update(w) -- the first month: the upkeep only
		w.journal = {}
		apply(w, 400, 3)
		T.truthy(slice(w).jobs["400"], table.concat(w.logs, "\n"))
		T.eq(slice(w).jobs["400"].step, 3)
		T.eq(slice(w).jobs["400"].cost, pollution.cost(3, 1), "price index off: x1")
		T.eq(w.logsWith("requested e500"), 1)
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		T.eq(w.rebuilds[1].construction, 400)
		T.eq(w.rebuilds[1].params[pollution.PARAM_KEY], 4, "step 3, 1-based")
		T.eq(w.rebuilds[1].params.seed, 4000, "the other params kept")
		T.eq(w.logsWith("rebuild sent: e500"), 1)
		T.eq(#w.journal, 0, "nothing charged before the rebuild shows")
		tick(); update(w)
		T.eq(#w.rebuilds, 1, "sent once")
		w.build()
		tick(); update(w)
		T.eq(#w.journal, 1)
		T.eq(w.journal[1], -pollution.cost(3, 1))
		T.eq(w.logsWith("rebuilt e500: pollution step 2 -> 3 (construction 400 -> 400, industry 500 -> 500)"), 1)
		T.eq(slice(w).jobs["400"], nil)
		T.eq(slice(w).known["400"].step, 3)
	end)
end)

T.test("game: a rebuild that makes a new construction is found by its seed", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		update(w)
		w.journal = {}
		apply(w, 400, 2)
		tick(); update(w)
		w.build(700, 600)
		tick(); update(w)
		T.eq(w.logsWith("(construction 400 -> 600, industry 500 -> 700)"), 1)
		T.eq(slice(w).known["400"], nil)
		T.eq(slice(w).known["600"].industry, 700)
		T.eq(#w.journal, 1, "a step up costs its fitting")
	end)
end)

T.test("game: a rebuild that does not show within 60 s is given up, nothing charged", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, 1)
		tick(); update(w)
		tick(30); update(w)
		T.truthy(slice(w).jobs["400"], "still waiting")
		tick(31); update(w)
		T.eq(slice(w).jobs["400"], nil)
		T.eq(#w.journal, 0)
		T.eq(w.logsWith("not seen after 60 s: given up, nothing charged"), 1)
	end)
end)

T.test("game: a level down and removing cost nothing; a step of a later era is refused (D-20261201-11)", function()
	withClock(function()
		local w = world2()
		w.year = 1925
		w.industry(500, 400, 2)
		update(w)
		applyNow(w, 400, 3)
		T.eq(next(slice(w).jobs), nil, "nothing saved")
		T.eq(w.logsWith("step 3 not available before 1950"), 1)
		-- an older level is built again (no newest-only rule any more)
		applyNow(w, 400, 1)
		T.eq(slice(w).jobs["400"].step, 1, "a level down")
		T.eq(slice(w).jobs["400"].cost, 0, "a level down is free")
		T.eq(w.logsWith("only the newest"), 0)
		applyNow(w, 400, 0)
		T.eq(slice(w).jobs["400"].step, 0, "removing is free")
		T.eq(slice(w).jobs["400"].cost, 0)
		applyNow(w, 400, 9)
		applyNow(w, 400, 1.5)
		applyNow(w, "x", 1)
		T.eq(w.logsWith("bad parameters"), 3)
		applyNow(w, 999, 1)
		T.eq(w.logsWith("no such industry"), 1)
	end)
end)

T.test("game: an unwrapped industry or one with its input off is refused", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { fileName = "other.con" })
		w.industry(510, 410, 0, { inputOff = true })
		update(w)
		apply(w, 400, 1)
		apply(w, 410, 1)
		T.eq(w.logsWith("industry not wrapped (other.con)"), 1)
		T.eq(w.logsWith("its input is off"), 1)
		T.eq(next(slice(w).jobs), nil)
	end)
end)

T.test("game: no rebuild while a build is going on (pre without post), at most 30 s", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, 1)
		local s = T.worker(BOTH, w)
		s.handleEvent(nil, w.state, "", "", "onPreBuildProposal", {})
		tick(); update(w)
		T.eq(#w.rebuilds, 0, "held back")
		s.handleEvent(nil, w.state, "", "", "onPostBuildProposal", {})
		tick(); update(w)
		T.eq(#w.rebuilds, 1, "sent after the post")
		apply(w, 400, 1)
		w.rebuilds = {}
		slice(w).jobs["400"].sentAt = nil
		s.handleEvent(nil, w.state, "", "", "onPreBuildProposal", {})
		tick(31); update(w)
		T.eq(#w.rebuilds, 1, "a pre without its post holds 30 s only")
	end)
end)

T.test("factors: f x the boost step back while the booster runs, 1 when it stops (D-20261115-43)", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 3)
		update(w)
		T.eq(slice(w).known["400"].step, 3, "the monthly scan finds the fitted industry")
		T.eq(next(slice(w).emissionFactors), nil, "not consuming: vanilla")
		w.boost(500, true)
		tick(6); update(w)
		T.near(slice(w).emissionFactors["500"], 0.4 * 250 / 500, 1e-9)
		T.eq(slice(w).working, 1)
		-- emission_factors reads it from this slice
		factors.SOURCES = { "industry_upgrades" }
		local map = factors.combine(w.state.data)
		T.near(map[500], 0.2, 1e-9)
		-- with the worker boost: 750 for 500
		w.prod[500] = { producing = true, boostFromPersonCapacity = true }
		tick(6); update(w)
		T.near(slice(w).emissionFactors["500"], 0.4 * 500 / 750, 1e-9)
		-- output stocks full: vanilla halves the index
		w.prod[500] = nil
		w.counts[500] = { [3] = 300, [4] = 700 }
		tick(6); update(w)
		T.near(slice(w).emissionFactors["500"], 0.4 * 10 / 130, 1e-9)
		w.counts[500] = nil
		-- the cargo ran out: its cycle ends
		w.boost(500, false)
		tick(6); update(w)
		T.eq(slice(w).emissionFactors["500"], nil)
		T.eq(slice(w).working, 0)
	end)
end)

------------------------------------------------------------------------
-- the booster step swap (emission_factors swap.lua, D-20261214-10): the
-- factor with the step ratio (the stricter of pollution's and noise's) for
-- where the swap cannot work, f itself (x the boost's B) for the swap, and
-- whether the swap is for this industry
------------------------------------------------------------------------

-- bricks_works.con.lua's main levels, pollution and noise
local P40461, N40461 = { 10, 250, 375, 500 }, { 2, 20, 40, 60 }
local P40444, N40444 = { 10, 250, 500, 750 }, { 2, 20, 40, 60 }
local RUNS = { running = true, producing = true }

T.test("U4: the factor with the ratio takes the stricter step: 40461 Lv1 as pollution 0.525 and noise 0.7 at step 3; 40444 as before", function()
	local fb, f, target = recipe.factor(1, P40461, RUNS, nil, N40461)
	T.near(fb, 0.7 * 0.5, 1e-9, "min(250/375, 20/40)")
	T.near(f, 0.7, 1e-9); T.eq(target, true)
	T.near(375 * fb / 250, 0.525, 1e-9, "pollution against producing")
	T.near(40 * fb / 20, 0.7, 1e-9, "noise against producing")
	-- 40444: both steps x2, the same factor as with pollution's alone
	local fb44 = recipe.factor(1, P40444, RUNS, nil, N40444)
	T.near(fb44, recipe.factor(1, P40444, RUNS), 1e-12)
	T.near(fb44, 0.35, 1e-9)
	-- with the workers (step 3 -> 4): 40461 min(375/500, 40/60)
	T.near(recipe.factor(1, P40461, { running = true, producing = true, workers = true }, nil, N40461), 0.7 * 40 / 60, 1e-9)
	-- every level of D-20261117-51: noise never above the level's aim at
	-- step 3, pollution never above it either
	for step = 1, #pollution.STEPS do
		local a, b = recipe.factor(step, P40461, RUNS, nil, N40461)
		T.truthy(375 * a / 250 <= b + 1e-9 and 40 * a / 20 <= b + 1e-9, "step " .. step)
	end
	-- no noise levels known: pollution's ratio alone (as before)
	T.near(recipe.factor(1, P40461, RUNS), 0.7 * 250 / 375, 1e-9)
	-- noise levels that do not rise (a field's 0/0): pollution's
	T.near(recipe.factor(1, P40461, RUNS, nil, { 0, 0, 0, 0 }), 0.7 * 250 / 375, 1e-9)
end)

T.test("U2: the swap is for an industry where only AoM's booster runs: pollution control (f), the boost alone (f x B), both", function()
	local _, f, target = recipe.factor(3, P40461, RUNS, nil, N40461)
	T.near(f, 0.4, 1e-9); T.eq(target, true)
	-- the output boost alone (level 1, B 1.75)
	local fb, fB, t2 = recipe.factor(0, P40461, { boostRunning = true, other = true, producing = true }, 1, N40461)
	T.near(fB, boost.pollution(1), 1e-9); T.eq(t2, true)
	T.near(fb, boost.pollution(1) * 0.5, 1e-9)
	-- both: f x B
	local _, fBoth, t3 = recipe.factor(2, P40461, { running = true, boostRunning = true, other = true, producing = true }, 3, N40461)
	T.near(fBoth, pollution.factor(2) * boost.pollution(3), 1e-9); T.eq(t3, true)
	-- a raw industry's food running without its workers: no boost, f 1,
	-- the step still AoM's (the swap takes it out)
	local fb4, f4, t4 = recipe.factor(0, P40461, { boostRunning = true, other = true, producing = true, boostFood = true, boostApplied = false }, 1, N40461)
	T.near(f4, 1, 1e-9); T.eq(t4, true)
	T.near(fb4, 0.5, 1e-9)
end)

T.test("U5: a booster of the industry's own runs, a booster of before, or ours stopped: not for the swap", function()
	local fb, f, target = recipe.factor(1, P40461, { running = true, producing = true, other = true, vanilla = true }, nil, N40461)
	T.near(fb, 0.7, 1e-9, "its step is its own: ratio 1"); T.near(f, 0.7, 1e-9); T.eq(target, false)
	-- the boost of before (a legacy boostFactor) runs as vanilla's
	local _, _, tl = recipe.factor(1, P40461, { running = true, boostRunning = true, other = true, boostLegacy = 2, producing = true }, 2, N40461)
	T.eq(tl, false)
	-- ours not consuming: vanilla
	T.eq(recipe.factor(1, P40461, { running = false, producing = true }, nil, N40461), nil)
	T.eq(select("#", recipe.factor(1, P40461, { running = false, producing = true }, nil, N40461)), 1)
end)

T.test("factors: the swapped f kept beside the factor with the ratio while ours runs; none once it stops (D-20261214-10)", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 3)
		update(w)
		T.eq(slice(w)[factors.SWAP_KEY], nil, "not consuming: nothing")
		w.boost(500, true)
		tick(6); update(w)
		-- the test world's levels: 250/500, 20/40
		T.near(slice(w).emissionFactors["500"], 0.4 * 0.5, 1e-9)
		T.near(slice(w)[factors.SWAP_KEY]["500"], 0.4, 1e-9, "f itself")
		factors.SOURCES = { "industry_upgrades" }
		local map, targets = factors.combine(w.state.data, nil, nil, true)
		T.near(map[500], 0.4, 1e-9); T.eq(targets[500], true)
		-- (a booster of the industry's own: recipe.factor's third value, U5)
		-- the cargo ran out: neither
		w.boost(500, false)
		tick(6); update(w)
		T.eq(slice(w).emissionFactors["500"], nil)
		T.eq(slice(w)[factors.SWAP_KEY], nil)
	end)
end)

T.test("world.resource: the main noise levels beside pollution's", function()
	world2()
	local res = world.resource(FILE)
	T.eq(#res.noiseLevels, 4)
	T.eq(res.noiseLevels[2], 20); T.eq(res.noiseLevels[3], 40)
	T.eq(res.levels[3], 500)
end)

T.test("factors: an industry gone (bulldozed, closed) drops out at the next monthly scan", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 2)
		update(w)
		w.boost(500, true)
		tick(6); update(w)
		T.truthy(slice(w).emissionFactors["500"])
		w.entities[500], w.entities[400] = nil, nil
		w.byType.INDUSTRY[500] = nil
		tick(6); update(w)
		T.eq(slice(w).emissionFactors["500"], nil, "gone: no factor")
		w.gameTime = 100
		tick(); update(w)
		T.eq(slice(w).known["400"], nil)
	end)
end)

T.test("monthly: upkeep of every fitted industry that is not closing, one line; not in the first month", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		w.industry(510, 410, 6)
		w.industry(520, 420, 2, { closing = true })
		w.industry(530, 430, 0)
		update(w)
		T.eq(#w.journal, 0, "the first month after switching on")
		T.eq(w.logsWith("month 0-01: fitted industries 3 (steps 1:1 2:1 6:1), working 0, rebuilds waiting 0, upkeep none"), 1)
		w.gameTime = 100
		tick(); update(w)
		T.eq(#w.journal, 1)
		T.eq(w.journal[1], -(pollution.upkeep(1, 1) + pollution.upkeep(6, 1)))
		T.eq(w.logsWith("month 0-02: fitted industries 3"), 1)
		-- the bill ring (U2 of the statistics tab's plan): the upkeep, no
		-- carrier, in column 1 (the mock's month is 100 ms)
		local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
		local r = w.state.data.core.ring
		T.eq(ring.at(r, 1, nil, "upgrades"), w.journal[1])
		T.eq(ring.at(r, 1, "OTHER"), w.journal[1])
		T.eq(ring.sum(r, 0, 1), w.journal[1], "nothing else in the ring")
		-- the line's numbers in the state for the telemetry recorder
		local ms = slice(w).month_summary
		T.eq(ms.month, 1)
		T.eq(ms.v.fitted, 3); T.eq(ms.v.working, 0); T.eq(ms.v.rebuilds, 0); T.eq(ms.v.booked, 1)
		T.eq(ms.v.upkeep, pollution.upkeep(1, 1) + pollution.upkeep(6, 1))
		T.eq(ms.v.pollution_n, 3); T.eq(ms.v.pollution_s1, 1); T.eq(ms.v.pollution_s2, 1); T.eq(ms.v.pollution_s6, 1)
		T.eq(ms.v.pollution_s3, nil); T.eq(ms.v.boost_n, 0); T.eq(ms.v.storage_n, 0)
		T.eq(ms.v.bank, 0); T.eq(ms.v.bank_years, 0); T.eq(ms.v.saving, 0)
		for k, x in pairs(ms.v) do T.eq(type(x), "number", k) end
		tick(); update(w)
		T.eq(#w.journal, 1, "once a month")
		-- a new worker of the same month: nothing again
		w.gameTime = 150
		tick(); update(w)
		T.eq(#w.journal, 1)
	end)
end)

T.test("scan: no engine call inside the entity walk", function()
	withClock(function()
		local w = world2()
		for i = 1, 5 do w.industry(500 + 10 * i, 400 + 10 * i, i % 3) end
		-- the mock fails every engine call made while iterating
		update(w)
		local n = 0
		for _ in pairs(slice(w).known) do n = n + 1 end
		T.eq(n, 4, "steps 1, 2, 0, 1, 2")
	end)
end)

T.test("switched off: the fitted industries rebuilt without their measure, the factors cleared", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 2)
		w.industry(510, 410, 0)
		update(w)
		w.boost(500, true)
		tick(6); update(w)
		T.truthy(slice(w).emissionFactors["500"])
		w.modParams = { industry_upgrades = 1 }
		w.rebuilds = {}
		tick(); update(w)
		T.eq(#w.rebuilds, 1, "only the fitted one")
		T.eq(w.rebuilds[1].construction, 400)
		T.eq(pollution.step(w.rebuilds[1].params), 0)
		T.eq(next(slice(w).emissionFactors), nil)
		T.eq(next(slice(w).known), nil)
		T.eq(w.logsWith("switched off: 1 fitted industries rebuilt"), 1)
		-- off: nothing more happens
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
	end)
end)

T.test("state: a slice with bad tables from an older save is mended", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		w.state.data = { core = {}, f = { industry_upgrades = { jobs = "bad", known = 3 } }, v = { industry_upgrades = 1 } }
		update(w)
		T.eq(type(slice(w).jobs), "table")
		T.eq(slice(w).known["400"].step, 1)
	end)
end)

T.test("game: a second request while the rebuild is under way is ignored (no second rebuild, the cost kept)", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		update(w)
		apply(w, 400, 2)
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		apply(w, 400, 2)
		apply(w, 400, 1)
		T.eq(w.logsWith("its rebuild is under way"), 2)
		T.truthy(slice(w).jobs["400"].sentAt, "the sent job stays")
		T.eq(slice(w).jobs["400"].cost, pollution.cost(2, 1))
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
	end)
end)

T.test("game: a rebuild that shows the step but not its rule costs nothing and pays no upkeep", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, 1)
		tick(); update(w)
		-- the engine rebuilt it with the param, but the wrapper added nothing
		w.industry(500, 400, 0, { seed = 4000 })
		w.components[400].CONSTRUCTION.params[pollution.PARAM_KEY] = pollution.paramValue(1)
		tick(); update(w)
		T.eq(#w.journal, 0, "no fitting cost")
		T.eq(w.logsWith("without its stocks and rule"), 1)
		w.gameTime = 100
		tick(); update(w)
		T.eq(#w.journal, 0, "no upkeep without the rule")
	end)
end)

T.test("game: requests the wrapper could not build are refused (no cargo left, too many stocks)", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 2)
		update(w)
		local real = recipe.MAX_STOCKS
		recipe.MAX_STOCKS = 4
		apply(w, 400, 3)
		recipe.MAX_STOCKS = real
		T.eq(w.logsWith("too many stocks"), 1)
		local realNeeds = recipe.needs
		recipe.needs = function() return {} end
		apply(w, 400, 1)
		recipe.needs = realNeeds
		T.eq(w.logsWith("no cargo left to ask for"), 1)
		T.eq(next(slice(w).jobs), nil)
	end)
end)

T.test("game: pollution factors off - requests refused, fitted measures removed at the next month (no cost)", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 2)
		update(w)
		w.modParams = { emission_factors = 1 }
		apply(w, 400, 3)
		T.eq(w.logsWith("pollution factors are off"), 1)
		w.gameTime = 100
		tick(); update(w)
		T.eq(w.logsWith("pollution factors off: the measure of e500"), 1)
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		T.eq(pollution.step(w.rebuilds[1].params), 0)
		w.build()
		tick(); update(w)
		T.eq(#w.journal, 1, "only the month's upkeep, no fitting cost")
		T.eq(next(slice(w).known), nil)
	end)
end)

T.test("switched off on an unreadable state: fails, so the core tries again", function()
	local ctx = { state = { get = function() return {} end, broken = function() return true end, set = function() error("not here") end },
		log = { info = function() end, warn = function() end }, isOn = function() return true end, options = { enabled = false } }
	T.truthy(T.raises(function() f.gameScript.onDisable(ctx) end):find("unreadable", 1, true))
end)

T.test("switched off: industries fitted since the last monthly scan are rebuilt too", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		update(w)
		-- placed from the build menu with a step after the monthly scan
		w.industry(510, 410, 1)
		w.modParams = { industry_upgrades = 1 }
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		T.eq(w.rebuilds[1].construction, 410)
	end)
end)

T.test("run: a step of a later era from the build menu is cut to the year's", function()
	wrap.reset()
	wrap.useFnImpl = function() return function(c) return result(c.stockListConfig) end end
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	local r = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = 7, year = 1955 })
	T.eq(#r.subconstructions[2].stocks, 5, "step 3 (two cargo types) in 1955")
	r = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = 7, year = 1850 })
	T.eq(#r.subconstructions[2].stocks, 3, "nothing before 1900")
	r = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = 2 })
	T.eq(#r.subconstructions[2].stocks, 4, "no year: the param")
	wrap.useFnImpl = nil
end)

------------------------------------------------------------------------
-- the card
------------------------------------------------------------------------

local function tr(k) return view.STRINGS[k] and view.STRINGS[k].en or ("<" .. k .. ">") end

local function read(w, ind)
	local s = T.worker(BOTH, w, { modules = MODULES })
	world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
end

local function texts(model) return view.texts(model) end

-- a model's card by id ("pollution", "boost", "storage"), its blocks of one type
local function cardOf(model, id)
	for _, c in ipairs(model.cards or {}) do if c.id == id then return c end end
	return nil
end
local function blocksOf(model, id, t)
	local out = {}
	for _, part in ipairs((cardOf(model, id) or {}).parts or {}) do
		for _, b in ipairs(part) do if b.t == t then out[#out + 1] = b end end
	end
	return out
end

T.test("card: nothing fitted in 1960 - the first level to pick (one level at a time, D-20261201-11), the next one's year, costs and cargo", function()
	local w = world2()
	w.industry(500, 400, 0)
	local m = read(w, 500)
	T.eq(m.cards[1].id, "pollution"); T.eq(m.cards[1].title, "Pollution control")
	-- three cards (D-20261118-15)
	T.eq(m.cards[2].id, "boost"); T.eq(m.cards[2].title, "Output boost")
	T.eq(m.cards[3].id, "storage"); T.eq(m.cards[3].title, "Storage"); T.eq(#m.cards, 3)
	local t = texts(m)
	T.truthy(t:find("Fitted: none", 1, true), t)
	-- the buy area (aom_card_spec.md 1.4): heading, name, effect as icon + %
	local buy = blocksOf(m, "pollution", "buy")[1]
	T.eq(buy.heading, "Upgrades to buy", "the boost's heading (buy_latest gone)")
	T.eq(#buy.items, 1, "the first level only: one level up at a time")
	local it = buy.items[1]
	-- by level as the boost (D-20261201-11, 「Aで」): no year
	T.eq(it.name, "Settling tanks and filters (level 1)")
	T.eq(it.effect.label, view.percent(1 - pollution.factor(1), "-"))
	T.eq(it.effect.icons[1], view.ICONS.pollution); T.eq(#it.effect.icons, 1, "one icon as on the canvas")
	T.eq(it.effect.tip, "Pollution and noise")
	T.eq(t:find("Cyclone", 1, true), nil, "the second level not before the first")
	T.eq(t:find("Electrostatic", 1, true), nil, "nor the year's newest")
	T.eq(t:find("%(%d%d%d%d%-%)"), nil, "no start year on a level out")
	-- cargo as icon and number, the name in the tooltip
	-- (the map makes everything: the first candidate, clay; one type)
	T.eq(it.needs[1].name, "N:clay"); T.eq(it.needs[1].icon, "I:clay"); T.truthy(tonumber((it.needs[1].perYear:gsub(",", ""))) > 0)
	T.eq(#it.needs, 1)
	-- the amounts in the player's language, the $ in front as vanilla's
	T.truthy(it.button.label:find("%$%d+,%d%d%d"), it.button.label)
	T.inLanguage("de", function()
		local de = blocksOf(read(w, 500), "pollution", "buy")[1].items[1]
		T.truthy(de.button.label:find("$" .. it.button.label:match("%$([%d,]+)"):gsub(",", "."), 1, true), de.button.label)
	end)
	-- the year on the line of the next level not out yet only
	T.truthy(t:find("Next technology: Flue-gas desulphurisation (from 1970)", 1, true), t)
	T.eq(t:find("Remove", 1, true), nil)
	local bs = view.buttons(m)
	local pol = {}
	for _, b in ipairs(bs) do if b.kind == "pollution" then pol[#pol + 1] = b end end
	T.eq(#pol, 1)
	T.eq(pol[1].step, 1); T.eq(pol[1].construction, 400); T.eq(pol[1].enabled, true); T.eq(pol[1].primary, true)
	T.eq(pol[1].label, "Install for $200,000", "the first level's own money")
	T.eq(t:find("fitting $", 1, true), nil, "the fitting cost is on the button only")
	T.eq(#blocksOf(m, "pollution", "upkeep"), 0, "nothing fitted: no upkeep line of its own")
	T.eq(it.upkeep.text, view.money(12 * pollution.upkeep(1, 1, { pollution = 250 })) .. "/year")
end)

T.test("card: fitted and working - booster rows (cargo, count, bar, effect, tick), upkeep, the next level, a level down and remove", function()
	local w = world2()
	w.industry(500, 400, 2, { choice = "cement" })
	w.boost(500, true)
	w.counts[500] = { [1] = 7 }
	local m = read(w, 500)
	local part = cardOf(m, "pollution").parts[1]
	-- fitted -> upkeep -> buy (aom_card_spec.md 1)
	local order = {}
	for _, b in ipairs(part) do order[#order + 1] = b.t end
	T.eq(table.concat(order, ","), "fitted,boosters,upkeep,buy,text")
	T.eq(part[1].text, "Cyclone dust collectors (level 2)")
	T.eq(part[1].button.step, 0); T.eq(part[1].button.label, "Remove"); T.eq(part[1].button.primary, false)
	-- one level down beside remove, as the boost's (D-20261201-11)
	T.eq(part[1].down.step, 1); T.eq(part[1].down.label, "Down to level 1"); T.eq(part[1].down.primary, false)
	T.eq(part[1].button.tip, "It can be removed at any time (the fitting cost is not refunded).")
	local bst = part[2]
	T.eq(bst.on, true, "working: base's boosted look")
	T.eq(#bst.rows, 1, "the cyclone takes the one cargo chosen for it (D-20261117-56)")
	T.eq(bst.rows[1].name, "N:cement"); T.eq(bst.rows[1].icon, "I:cement"); T.eq(bst.rows[1].count, 7)
	-- (level 2: 1.5 x level 1's 16, D-20261209-02)
	T.eq(bst.rows[1].perYear, "24", "the built rule's amounts, a year (cement weighs half the reference's sand, D-20261120-26)")
	T.near(bst.rows[1].fill, 7 / bst.rows[1].capacity, 1e-9)
	T.eq(bst.rows[1].lot, nil, "the lot stays in the model's input")
	T.eq(bst.effect.label, "-40%"); T.eq(bst.effect.tip, "Pollution and noise")
	T.eq(bst.annualTip, "Annual Maximum Consumption")
	T.eq(part[3].text, "$120,000/year"); T.eq(part[3].tip, "Upkeep")
	T.eq(#part[4].items, 1, "the next level only")
	T.eq(part[4].items[1].button.step, 3)
	T.eq(part[4].items[1].name, "Electrostatic precipitators (level 3)")
	T.eq(part[4].items[1].button.label, "Install for $400,000", "the step up's own money, not level 3's whole")
	-- the third level's new slot: glass (the chemical plant's own chemicals
	-- passed over), after the kept cement
	T.eq(#part[4].items[1].needs, 2)
	T.eq(part[4].items[1].needs[1].name, "N:cement"); T.eq(part[4].items[1].needs[2].name, "N:glass")
	local pol = {}
	for _, b in ipairs(view.buttons(m)) do if b.kind == "pollution" then pol[#pol + 1] = b.step end end
	T.eq(table.concat(pol, ","), "1,0,3", "down and remove with the fitted one, then the buy")
	-- not working while its cargo is in stock (a lot is 9): the industry stands
	w.boost(500, false)
	w.counts[500] = { [1] = 16 }
	m = read(w, 500)
	part = cardOf(m, "pollution").parts[1]
	T.eq(part[1].t, "warn"); T.eq(part[1].text, "Not working while the industry is not producing.")
	T.eq(part[3].on, false)
	T.eq(part[3].effect.label, "0%", "what it does now")
	T.eq(part[3].effect.tip, "Pollution and noise (when the control works: -40%)")
	-- a cargo short of a cycle's lot: named
	w.counts[500] = { [1] = 3 }
	part = cardOf(read(w, 500), "pollution").parts[1]
	T.eq(part[1].text, "Not working: no N:cement delivered.")
end)

-- one level at a time up to the year's (D-20261201-11): the limit at an
-- era's turn, no two levels at once, a level down free and paid again
-- going back up; the first level from 1910, the second from 1930
-- (D-20261215-01)
T.test("game: up to the level out by the year, at the turn of an era (1949 / 1950); 1910's first level from nothing, 1930's second", function()
	T.eq(pollution.unlocked(1949), 2); T.eq(pollution.unlocked(1950), 3)
	T.eq(pollution.unlocked(1909), 0); T.eq(pollution.unlocked(1910), 1)
	T.eq(pollution.unlocked(1929), 1); T.eq(pollution.unlocked(1930), 2)
	T.eq(pollution.unlocked(1900), 0); T.eq(pollution.unlocked(2030), 7)
	-- before the first year, or none to read: nothing out
	T.eq(pollution.unlocked(1899), 0); T.eq(pollution.unlocked(nil), 0); T.eq(pollution.unlocked("x"), 0); T.eq(pollution.unlocked({}), 0)
	withClock(function()
		local w = world2()
		w.year = 1949
		w.industry(500, 400, 2)
		update(w)
		applyNow(w, 400, 3)
		T.eq(next(slice(w).jobs), nil, "not out in 1949")
		T.eq(w.logsWith("step 3 not available before 1950"), 1)
		-- the card: nothing to buy, the next level's year on its line
		local m = read(w, 500)
		T.eq(#blocksOf(m, "pollution", "buy"), 0)
		T.truthy(texts(m):find("Next technology: Electrostatic precipitators (from 1950)", 1, true), texts(m))
		w.year = 1950
		m = read(w, 500)
		local buy = blocksOf(m, "pollution", "buy")[1]
		T.eq(#buy.items, 1); T.eq(buy.items[1].name, "Electrostatic precipitators (level 3)")
		T.eq(buy.items[1].button.step, 3)
		applyNow(w, 400, 3)
		T.eq(slice(w).jobs["400"].step, 3, "out in 1950")
		T.eq(slice(w).jobs["400"].cost, pollution.cost(3, 1))
	end)
	-- 1909: level 1 not out yet, refused; the card buys nothing and
	-- names the year
	withClock(function()
		local w = world2()
		w.year = 1909
		w.industry(500, 400, 0)
		update(w)
		T.eq(#blocksOf(read(w, 500), "pollution", "buy"), 0)
		T.truthy(texts(read(w, 500)):find("Pollution control can be fitted from 1910.", 1, true))
		applyNow(w, 400, 1)
		T.eq(next(slice(w).jobs), nil, "the first not out in 1909")
		T.eq(w.logsWith("step 1 not available before 1910"), 1)
	end)
	withClock(function()
		local w = world2()
		w.year = 1910
		w.industry(500, 400, 0)
		update(w)
		local buy = blocksOf(read(w, 500), "pollution", "buy")[1]
		T.eq(#buy.items, 1); T.eq(buy.items[1].name, "Settling tanks and filters (level 1)")
		applyNow(w, 400, 2)
		T.eq(next(slice(w).jobs), nil, "the second not out in 1910")
		applyNow(w, 400, 1)
		T.eq(slice(w).jobs["400"].step, 1); T.eq(slice(w).jobs["400"].cost, 200000)
	end)
	-- 1929 / 1930: level 2 from 1930
	withClock(function()
		local w = world2()
		w.year = 1929
		w.industry(500, 400, 1)
		update(w)
		T.eq(#blocksOf(read(w, 500), "pollution", "buy"), 0)
		T.truthy(texts(read(w, 500)):find("Next technology: Cyclone dust collectors (from 1930)", 1, true), texts(read(w, 500)))
		applyNow(w, 400, 2)
		T.eq(next(slice(w).jobs), nil, "the second not out in 1929")
		T.eq(w.logsWith("step 2 not available before 1930"), 1)
		w.year = 1930
		local buy = blocksOf(read(w, 500), "pollution", "buy")[1]
		T.eq(#buy.items, 1); T.eq(buy.items[1].name, "Cyclone dust collectors (level 2)")
		applyNow(w, 400, 2)
		T.eq(slice(w).jobs["400"].step, 2, "out in 1930")
	end)
end)

T.test("game: one level up at a time - two at once refused, from nothing too", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		update(w)
		applyNow(w, 400, 3)
		T.eq(next(slice(w).jobs), nil, "nothing saved")
		T.eq(w.logsWith("one step at a time (fitted 1)"), 1)
		-- the card offers the next level alone, and no button for two up
		local pol = {}
		for _, b in ipairs(view.buttons(read(w, 500))) do if b.kind == "pollution" then pol[#pol + 1] = b.step end end
		T.eq(table.concat(pol, ","), "0,2", "remove (no level below 1 to go down to), then level 2")
		local w2 = world2()
		w2.industry(500, 400, 0)
		update(w2)
		applyNow(w2, 400, 2)
		T.eq(next(slice(w2).jobs), nil)
		T.eq(w2.logsWith("one step at a time (fitted 0)"), 1)
	end)
end)

T.test("game: a level down and removing are free; going back up pays that level's money again; the levels' sum is the outright fitting", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 3)
		update(w)
		w.journal = {}
		applyNow(w, 400, 2)
		T.eq(slice(w).jobs["400"].cost, 0)
		tick(); update(w); w.build(); tick(); update(w)
		T.eq(w.logsWith("rebuilt e500: pollution step 3 -> 2"), 1)
		T.eq(#w.journal, 0, "nothing booked for a level down")
		applyNow(w, 400, 3)
		T.eq(slice(w).jobs["400"].cost, 400000, "level 3's money again")
		tick(); update(w); w.build(); tick(); update(w)
		T.eq(#w.journal, 1); T.eq(w.journal[1], -400000)
		applyNow(w, 400, 0)
		T.eq(slice(w).jobs["400"].cost, 0)
		tick(); update(w); w.build(); tick(); update(w)
		T.eq(#w.journal, 1, "removing books nothing")
		-- from nothing up to the third, one level a time: what the third
		-- cost outright before (800,000)
		local paid = 0
		for step = 1, 3 do
			applyNow(w, 400, step)
			paid = paid + slice(w).jobs["400"].cost
			tick(); update(w); w.build(); tick(); update(w)
		end
		T.eq(paid, 800000)
		T.eq(#w.journal, 4)
		T.eq(w.journal[2] + w.journal[3] + w.journal[4], -800000)
	end)
end)

T.test("readout (D-20261130-15): the fitted level, the year's top, the next level's year and money, read without changing anything", function()
	local function params(step) return { [pollution.PARAM_KEY] = pollution.paramValue(step) } end
	local r = pollution.readout(params(2), 1960)
	T.eq(r.step, 2); T.eq(r.top, 3); T.eq(r.next, 3); T.eq(r.nextYear, 1950); T.eq(r.nextOut, true); T.eq(r.nextCost, 400000)
	r = pollution.readout(params(2), 1949, 2)
	T.eq(r.top, 2); T.eq(r.nextOut, false, "not out yet"); T.eq(r.nextCost, 800000, "x the index")
	r = pollution.readout(params(7), 2040)
	T.eq(r.step, 7); T.eq(r.top, 7); T.eq(r.next, nil); T.eq(r.nextYear, nil); T.eq(r.nextOut, false); T.eq(r.nextCost, nil)
	-- nothing fitted, odd params and years: none fitted, nothing out, no raise
	for _, p in ipairs({ {}, false, "x", { [pollution.PARAM_KEY] = "y" } }) do
		r = pollution.readout(p, nil)
		T.eq(r.step, 0); T.eq(r.top, 0); T.eq(r.next, 1); T.eq(r.nextYear, 1910); T.eq(r.nextOut, false); T.eq(r.nextCost, 200000)
	end
	-- level 1 from 1910 (D-20261215-01)
	r = pollution.readout(nil, 1909)
	T.eq(r.step, 0); T.eq(r.top, 0); T.eq(r.nextOut, false)
	r = pollution.readout(nil, 1910)
	T.eq(r.step, 0); T.eq(r.top, 1); T.eq(r.nextOut, true)
	-- by entity in the running game: its names too; gone: nil
	local w = world2()
	w.year = 1960
	w.industry(500, 400, 2)
	local W = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	r = W.readout(500)
	T.eq(r.industry, 500); T.eq(r.construction, 400); T.eq(r.name, "e500")
	T.eq(r.step, 2); T.eq(r.top, 3); T.eq(r.next, 3); T.eq(r.nextCost, 400000)
	T.eq(W.readout(999), nil)
	T.eq(#w.rebuilds, 0, "nothing sent"); T.eq(#w.journal, 0)
end)

T.test("readout: nextCost is the card's buy button at the same price index (from none, and the next level up)", function()
	local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
	local old = priceIndex.source
	local ok, err = pcall(function()
		for _, case in ipairs({ { 0, 1 }, { 2, 1.7 } }) do
			local step, index = case[1], case[2]
			priceIndex.source = function() return index end
			local w = world2()
			w.year = 1960
			w.industry(500, 400, step, step > 0 and { choice = "cement" } or nil)
			local m = read(w, 500)
			local label
			for _, b in ipairs(view.buttons(m)) do
				if b.kind == "pollution" and b.step == step + 1 then label = b.label end
			end
			T.truthy(label, "a buy button for level " .. (step + 1) .. ": " .. texts(m))
			local W = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
			local r = W.readout(500, index)
			T.eq(r.next, step + 1)
			T.eq(label, "Install for " .. view.money(r.nextCost), "index " .. index)
			-- the index really counts: not the amount before it
			if index ~= 1 then T.truthy(r.nextCost ~= pollution.cost(step + 1, 1)) end
		end
	end)
	priceIndex.source = old
	if not ok then error(err, 0) end
end)

T.test("card: emission_factors off or not in the index - no measure can be fitted, said so", function()
	local w = world2()
	w.industry(500, 400, 1)
	local function readWith(features)
		local list = {}
		for i, id in ipairs(features) do
			package.loaded[T.registry.modulePath(id)] = nil
			list[i] = T.feature(id)
		end
		return T.gameScript(list, w).guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = 500 })
	end
	local m = readWith({ "industry_upgrades" })
	T.truthy(texts(m):find("Cannot be fitted to this industry: \"Pollution factors\" is off", 1, true), "not in the index")
	-- a state the player cannot change by an action: a muted (grey) text
	local cannot = cardOf(m, "pollution").parts[1][1]
	T.eq(cannot.t, "text"); T.eq(cannot.muted, true)
	for _, b in ipairs(view.buttons(m)) do T.truthy(b.kind ~= "pollution", "no pollution control button") end
	T.eq(#cardOf(m, "pollution").how, 0, "nothing to explain on a card that cannot be used")
	w.modParams = { emission_factors = 1 }
	T.truthy(texts(readWith({ "emission_factors", "industry_upgrades" })):find("\"Pollution factors\" is off", 1, true), "off")
	w.modParams = {}
	T.eq(texts(readWith({ "emission_factors", "industry_upgrades" })):find("\"Pollution factors\" is off", 1, true), nil, "on")
end)

T.test("card: a rebuild waiting - no buttons; before 1910 nothing yet; unwrapped, input off, gone", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		update(w)
		apply(w, 400, 2)
		local m = read(w, 500)
		-- no "waiting for the rebuild" line (aom_card_spec.md 2): the buttons
		-- are there, none can be pressed
		T.eq(texts(m):find("Waiting", 1, true), nil)
		T.truthy(#view.buttons(m) > 0)
		for _, b in ipairs(view.buttons(m)) do T.eq(b.enabled, false, b.kind .. ":" .. b.step) end
	end)
	local w = world2()
	-- (the last year before level 1, D-20261215-01)
	w.year = 1909
	w.industry(500, 400, 0)
	local t = texts(read(w, 500))
	T.truthy(t:find("Pollution control can be fitted from 1910.", 1, true), t)
	w.industry(510, 410, 0, { fileName = "other.con" })
	T.truthy(texts(read(w, 510)):find("Cannot be fitted to this industry: not an AoM", 1, true))
	w.industry(520, 420, 0, { inputOff = true })
	T.truthy(texts(read(w, 520)):find("its input is switched off", 1, true))
	T.truthy(texts(read(w, 9999)):find("industry not found", 1, true))
	T.truthy(texts(read(w, nil)):find("industry not found", 1, true))
	-- other GUI events: not ours
	local s = T.worker("industry_upgrades", w)
	T.eq(s.guiHandleEvent(nil, w.state, w.guiState, "", "", "aom_window.read", {}), nil)
end)

T.test("card: GUI update fires a TICK every 2 s", function()
	local w = world2()
	local fired = {}
	api.util.getApplicationTime = function() return w.app end
	api.gui = { fireReactEvent = function(n) fired[#fired + 1] = n end }
	w.app = 10
	local s = T.worker("industry_upgrades", w)
	s.guiUpdate(nil, w.state, w.guiState)
	s.guiUpdate(nil, w.state, w.guiState)
	w.app = 12.5
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 2)
	T.eq(fired[1], view.EV_TICK)
	api.gui = nil
end)

-- a builtin recorder as base's builtin in the game (tests/mock_api.lua
-- builtin): every widget a node id, its fields not readable by view.lua;
-- the tests read the recorded params through cardsOf
local recorders = {}
local function recorder()
	local R = T.mock.builtin()
	recorders[R.b] = R
	return R.b
end
-- base's parts recorded the same way
local function partRecorders(b)
	local out = {}
	for _, n in ipairs({ "ProgressDisplay", "IconLabelIndicator", "IconAndLabelWidget" }) do out[n] = recorders[b].recipe(n) end
	return out
end
-- view.cards with the node ids resolved to { w = widget, <params> }
local function cardsOf(b, ...)
	return recorders[b].tree(view.cards(b, ...))
end
-- every node of a tree with this w (depth first)
local function findAll(t, w, out)
	out = out or {}
	if type(t) ~= "table" then return out end
	if t.w == w then out[#out + 1] = t end
	for k, v in pairs(t) do if k ~= "onClick" and type(v) == "table" then findAll(v, w, out) end end
	return out
end

T.test("widgets: one card per model card, its parts as Components; buttons call back, disabled ones do not", function()
	local b = recorder()
	local clicked
	local btn = { label = "go", kind = "pollution", step = 2, construction = 4, enabled = true, primary = true }
	local off = { label = "no", kind = "boost", step = 1, construction = 4, enabled = false, primary = true }
	local rm = { label = "rm", kind = "pollution", step = 0, construction = 4, enabled = true, tip = "any time" }
	local model = { cards = {
		{ id = "pollution", title = "P", howLink = "How", how = { "h1" }, parts = { {
			{ t = "fitted", text = "f", button = rm, down = { label = "dn", kind = "pollution", step = 1, construction = 4, enabled = true, primary = false } },
			{ t = "buy", heading = "Buy", items = { { name = "n", effect = { icons = { "a", "b" }, label = "-50%", tip = "t" }, needs = {}, upkeep = { text = "$1/year", tip = "Upkeep" }, button = btn } } },
		} } },
		{ id = "gated", title = "G", howLink = "How", how = {}, parts = { { { t = "text", text = "x" } }, { { t = "buy", heading = "Buy", items = { { name = "m", effect = { icons = { "c" }, label = "+15%", tip = "u" }, needs = {}, upkeep = { text = "$2/year", tip = "Upkeep" }, button = off } } } } } },
	} }
	local cards = cardsOf(b, model, { onApply = function(x) clicked = x end })
	T.eq(#cards, 2)
	T.eq(cards[1].title, "P"); T.eq(cards[1].id, "pollution")
	T.eq(#cards[1].children, 1); T.eq(#cards[2].children, 2, "two parts: base's separator between them")
	for _, c in ipairs(cards[2].children) do T.eq(c.w, "Component"); T.eq(c.meta.class, "aom-upg-part"); T.eq(c.layout.w, "BoxLayout") end
	local buttons = findAll(cards, "Button")
	local byLabel = {}
	for _, x in ipairs(buttons) do if x.content and x.content.text then byLabel[x.content.text] = x end end
	T.eq(byLabel.go.meta.class, "primary"); T.eq(byLabel.rm.meta.class, "secondary"); T.eq(byLabel.rm.meta.tooltip, "any time")
	T.eq(byLabel.dn.meta.class, "secondary", "a level down: secondary, beside remove")
	local row = cards[1].children[1].layout.children[1].layout
	T.eq(table.concat(row.columnWeights, ","), "50,-1,-1"); T.eq(#row.rows[1].cells, 3)
	T.eq(byLabel.no.meta.enabled, false)
	byLabel.no.onClick()
	T.eq(clicked, nil, "a disabled button does nothing")
	byLabel.go.onClick()
	T.eq(clicked.step, 2)
	-- the pollution effect: both icons on one base IconLabelIndicator (the stand-in here)
	T.eq(#cardsOf(b, nil), 0, "nothing read: no card")
	T.eq(#cardsOf(b, { cards = {} }), 0)
	T.eq(texts(view.model(nil, tr)), "Upgrades\nCannot be fitted to this industry: industry not found")
	T.eq(view.money(1234567), "$1,234,567"); T.eq(view.number(0.65), "0.65"); T.eq(view.number(0.5), "0.5")
	T.eq(view.percent(0.35, "-"), "-35%"); T.eq(view.percent(0.3), "30%"); T.eq(view.percent(0), "0%"); T.eq(view.percent(nil), "0%")
end)

T.test("widgets: base's parts - booster rows in booster-widget (boosted or not), the stock bar, icon + % indicators", function()
	local b = recorder()
	local P = partRecorders(b)
	local function boosters(on)
		return { cards = { { id = "pollution", title = "P", howLink = "How", how = {}, parts = { {
			{ t = "boosters", on = on, annualTip = "Annual", effect = { icons = { "pol", "noise" }, label = "-50%", tip = "t" }, rows = {
				{ icon = "I:steel", name = "Steel", count = 12, capacity = 16, perYear = "8", fill = 0.75 },
				{ icon = "I:glass", name = "Glass", count = 0, capacity = 16, perYear = "8", fill = 0 } } },
			{ t = "effect", on = on, effect = { icons = { "cargo" }, label = "+50%", tip = "s" } },
			{ t = "gate", label = "L", value = 0.6, text = "65/108", short = "43 more" },
			{ t = "upkeep", text = "$5/year", tip = "Upkeep" },
			{ t = "warn", text = "w" },
			{ t = "text", text = "n", muted = true },
			{ t = "text", text = "p" },
		} } } } }
	end
	for _, on in ipairs({ true, false }) do
		local cards = cardsOf(b, boosters(on), {}, P)
		local part = cards[1].children[1].layout.children
		-- base's booster table (industry_eow.script.tl CargoBoosterRow)
		local tbl = part[1]
		T.eq(tbl.w, "Component"); T.eq(tbl.meta.class, "booster-widget")
		T.eq(tbl.layout.w, "TableLayout"); T.eq(table.concat(tbl.layout.columnWeights, ","), "-1,50,-1,10")
		local rows = tbl.layout.rows
		T.eq(#rows, 2)
		for _, c in ipairs(rows[1].cells) do T.eq(c.meta.class, on and "boosted" or "", "every cell of the row") end
		local cargo = rows[1].cells[1].layout.children[1]
		T.eq(cargo.w, "IconAndLabelWidget"); T.eq(cargo.icon, "I:steel"); T.eq(cargo.iconTooltip, "Steel")
		T.eq(cargo.count, "12/16"); T.eq(cargo.annualCount, "8"); T.eq(cargo.annualCountTooltip, "Annual")
		local bar = rows[1].cells[2].layout.children[1]
		T.eq(bar.w, "ProgressDisplay")
		-- boosted: base's main bar (green); waiting: the extra one (grey)
		T.eq(bar.value, on and 0.75 or 0); T.eq(bar.extraValue, on and 0 or 0.75)
		local eff = rows[1].cells[3].layout.children[1]
		T.eq(eff.w, "IconLabelIndicator"); T.eq(eff.meta.class, "boost-factor-indicator")
		T.eq(eff.iconPath[1], "pol"); T.eq(eff.iconPath[2], "noise"); T.eq(eff.label, "-50%"); T.eq(eff.tooltip, "t")
		local tick = rows[1].cells[4].layout.children[1]
		T.eq(tick.path, view.ICONS.check); T.eq(tick.meta.class, "boost-tick-icon")
		T.eq(rows[2].cells[3].layout.children[1], nil, "effect and tick on the first row only")
		-- the effect alone (storage): the indicator and the tick
		local alone = part[2].layout.rows[1].cells
		T.eq(alone[2].layout.children[1].iconPath, "cargo", "one icon: a path, not a list")
		T.eq(alone[3].layout.children[1].meta.class, "boost-tick-icon")
		-- the trade volume: the stock bar, the count beside it as a headline
		local gate = part[3].children
		-- the label alone: the boost's own bank, no "shared" note (D-20261118-15)
		T.eq(gate[1].meta.class, "aom-upg-gate-head")
		T.eq(gate[1].layout.children[1].text, "L"); T.eq(gate[1].layout.children[2], nil, "no note")
		local grid = gate[2].layout.rows[1].cells
		-- every cell a Component around a layout, as base's tables hold them
		for _, c in ipairs(grid) do T.eq(c.w, "Component"); T.eq(c.layout.w, "BoxLayout") end
		local bar, num = grid[1].layout.children[1], grid[2].layout.children[1]
		T.eq(bar.meta.class, "aom-upg-gate-bar"); T.eq(bar.layout.children[1].w, "ProgressDisplay"); T.eq(bar.layout.children[1].value, 0.6)
		T.eq(num.text, "65/108"); T.eq(num.meta.class, "font-scale-headline")
		T.eq(gate[3].text, "43 more"); T.eq(gate[3].meta.class, "font-scale-annotation, warning")
		-- the upkeep: base's MaintenanceBar icon, the name in its tooltip
		local up = part[4].children
		T.eq(up[1].path, view.UPKEEP_ICON); T.eq(up[1].meta.tooltip, "Upkeep"); T.eq(up[1].meta.class, "aom-upkeep-icon"); T.eq(up[2].text, "$5/year")
		-- the warning: base's exclamation icon and the warning colour
		local warn = part[5]
		T.eq(warn.layout.children[1].path, view.ICONS.warning); T.eq(warn.layout.children[1].meta.class, "warning")
		T.truthy(warn.layout.children[2].meta.class:find("warning", 1, true))
		-- a muted text (cannot be fitted, not yet this year): grey, no icon
		local note = part[6]
		T.eq(note.w, "TextView"); T.eq(note.text, "n")
		T.truthy(note.meta.class:find("aom-note", 1, true)); T.eq(note.meta.class:find("warning", 1, true), nil)
		T.eq(part[7].meta.class:find("aom-note", 1, true), nil, "a plain text stays white")
	end
	-- without base's parts: plain builtin widgets, the card still shows
	local cards = cardsOf(b, boosters(true), {})
	T.eq(cards[1].children[1].layout.children[1].layout.rows[1].cells[2].layout.children[1].w, "BoxLayout")
end)

T.test("widgets: how it works opens and closes under the last part, with base's card arrows", function()
	local b = recorder()
	local model = { cards = { { id = "gated", title = "G", howLink = "How it works", how = { "a", "b" }, parts = { { { t = "text", text = "x" } }, { { t = "text", text = "y" } } } } } }
	local asked
	local closed = cardsOf(b, model, { onHow = function(id) asked = id end })[1]
	local last = closed.children[2].layout.children
	T.eq(#last, 2, "the text and the link")
	T.eq(last[2].w, "Button"); T.eq(last[2].meta.class, "aom-upg-how")
	T.eq(last[2].content.w, "Component", "a button holds a component")
	T.eq(last[2].content.layout.children[1].text, "How it works")
	T.eq(last[2].content.layout.children[2].path, view.ICONS.open)
	last[2].onClick()
	T.eq(asked, "gated")
	local open = cardsOf(b, model, { howOpen = { gated = true } })[1].children[2].layout.children
	T.eq(#open, 4); T.eq(open[2].content.layout.children[2].path, view.ICONS.close)
	T.eq(open[3].text, "a"); T.eq(open[4].text, "b"); T.eq(open[3].meta.class, "font-scale-annotation, aom-upg-wrap")
	-- nothing to explain: no link
	model.cards[1].how = {}
	T.eq(#cardsOf(b, model)[1].children[2].layout.children, 1)
end)

T.test("card recipe: reads on mount and TICK, no card until read, a click sends the request after it", function()
	local recipes, joins, handlers, sent = {}, {}, {}, {}
	-- the recipe's states in hook order: the model, then the open "how"s
	local states, n = {}, 0
	local react = {
		RegisterPluginRecipe = function(_ep, name, fn) recipes[name] = fn; return name end,
		useState = function(v)
			n = n + 1
			local k = n
			if states[k] == nil then states[k] = { v = v } end
			return { old = function() return states[k].v end, set = function(_, x) states[k].v = x end }
		end,
		onMount = function(fn) handlers.mount = fn end,
		onEvent = function(name, fn) handlers[name] = fn end,
		enqueueJoin = function(fn) joins[#joins + 1] = fn end,
	}
	-- base's builtin as in the game: node ids (tests/mock_api.lua builtin)
	local B = T.mock.builtin()
	local contentCard = B.recipe("ContentCard")
	local w = T.mock.world()
	w.modules["/gui/main/react.lua"] = react
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return contentCard({ p = p }) end }
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "ep" }
	local answer = nil
	api.gui = { fireGuiScriptEvent = function(id, name, p)
		T.eq(id, "hummer_age_of_mobility"); T.eq(name, view.EV_READ); T.eq(p.industry, 500)
		return answer
	end }
	api.cmd.makeScriptingSendEventCmd = function(src, id, name, p) return { id = id, name = name, p = p } end
	api.cmd.sendCommand = function(c) sent[#sent + 1] = c end
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/card.script.lua", "t", env))()
	local exported = env.data()
	local render0 = recipes[exported.UpgradesCard]
	local function render(p) n = 0; return B.tree(render0(p)) end
	local tree = render({ entityId = 500, gameCtx = {} })
	T.eq(#tree.children, 0, "nothing read yet: no card")
	handlers.mount()
	T.eq(states[1].v, nil, "no answer (feature off): still no card")
	-- an answer of the old shape (lines, buttons) is not a model: no card
	answer = { title = "Upgrades", lines = { { text = "x" } }, buttons = {} }
	handlers[view.EV_TICK]()
	T.eq(states[1].v, nil, "an old-shaped answer is not taken")
	local btn = { label = "go", kind = "pollution", step = 1, construction = 400, enabled = true, primary = true }
	answer = { cards = {
		{ id = "pollution", title = "Pollution control", howLink = "How", how = { "h" }, parts = { { { t = "fitted", text = "x", button = btn } } } },
		{ id = "boost", title = "Output boost", howLink = "How", how = {}, parts = { { { t = "text", text = "g" } }, { { t = "text", text = "s" } } } },
	} }
	handlers[view.EV_TICK]()
	tree = render({ entityId = 500, gameCtx = {} })
	T.eq(#tree.children, 2, "one card a model card")
	-- the title with the AoM tag above each card (logo.lua cardHeading):
	-- ContentCard's own title is a string only
	local box = tree.children[1]
	T.eq(box.children[1].meta.class, "aom-card-heading")
	T.eq(box.children[1].layout.children[1].text, "Pollution control")
	T.eq(tree.children[2].children[1].layout.children[1].text, "Output boost")
	T.eq(box.children[2].w, "ContentCard")
	T.eq(box.children[2].p.title, nil, "no second title")
	T.eq(box.children[2].p.separatorBetweenExtraChildren, true, "base's separator between the parts")
	T.eq(#tree.children[2].children[2].p.extraChildrenPermanent, 2)
	T.truthy(box.children[2].p.meta.localKey ~= tree.children[2].children[2].p.meta.localKey, "a key of its own each")
	local part = box.children[2].p.extraChildrenPermanent[1].layout
	-- the fitted row: a table, the button in its second cell
	local button = part.children[1].layout.rows[1].cells[2].layout.children[1]
	button.onClick()
	T.eq(#sent, 0, "not inside the click")
	joins[1]()
	T.eq(#sent, 1)
	T.eq(sent[1].name, view.EV_APPLY)
	T.eq(sent[1].p.construction, 400); T.eq(sent[1].p.step, 1); T.eq(sent[1].p.kind, "pollution")
	T.truthy(exported._testing.same(answer, answer))
	-- how it works: the link opens it on that card only, in the recipe's state
	local link = part.children[2]
	T.eq(link.meta.class, "aom-upg-how")
	link.onClick()
	T.eq(states[2].v.pollution, true)
	tree = render({ entityId = 500, gameCtx = {} })
	part = tree.children[1].children[2].p.extraChildrenPermanent[1].layout
	T.eq(part.children[3].text, "h", "opened")
	part.children[2].onClick()
	T.eq(states[2].v.pollution, nil, "closed again")
	-- without gameCtx: the parts in a plain layout
	tree = render({ entityId = 500 })
	T.eq(tree.children[1].children[2].w, "BoxLayout")
	T.eq(#tree.children[1].children[2].children, 1)
	api.gui = nil
end)

T.test("kinds: pollution control on the shared base; strings for every step", function()
	T.eq(kinds.LIST[1], pollution)
	T.eq(kinds.BY_ID.pollution, pollution)
	for i in ipairs(pollution.STEPS) do
		T.truthy(f.strings[view.stepKey(i)].ja ~= nil and f.strings[view.stepKey(i)].en ~= nil)
	end
	for k, v in pairs(f.strings) do
		T.truthy(not tostring(v.ja):find("本体", 1, true), k .. ": vanilla, not 本体 (D-20261116-16)")
	end
end)

T.test("emission_factors: industry_upgrades is a source of factors", function()
	package.loaded["hummer_age_of_mobility::/features/emission_factors/factors.lua"] = nil
	local fresh = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
	local has = false
	for _, id in ipairs(fresh.SOURCES) do if id == "industry_upgrades" then has = true end end
	T.truthy(has)
	T.truthy(ef)
end)

------------------------------------------------------------------------
-- the output boost (D-20261115-55, -27) and storage (D-20261115-44)
------------------------------------------------------------------------

local ALL = BOTH

local function updateAll(w)
	local s = T.worker(ALL, w, { modules = MODULES })
	world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	s.update(nil, w.state, 1)
end

local function applyKind(w, c, kind, step)
	T.worker(ALL, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY,
		{ construction = c, kind = kind, step = step })
end

local function readAll(w, ind)
	local s = T.worker(ALL, w, { modules = MODULES })
	world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
end

-- the shipping bank of a construction, as the game script saves it
local function setBank(w, con, years, seed)
	w.state.data = w.state.data or { core = {}, f = {}, v = {} }
	local sl = w.state.data.f.industry_upgrades or { emissionFactors = {}, known = {}, jobs = {} }
	sl.bank = sl.bank or {}
	sl.bank[tostring(con)] = years and { years = years, seed = seed or con * 10 } or nil
	w.state.data.f.industry_upgrades = sl
	w.state.data.v.industry_upgrades = 1
end

T.test("boost steps: seven, by era (D-20261117-51, boosts D-20261210-12), two a cargo set, the second twice the first, the seventh far stronger; told apart by its mark", function()
	T.eq(#boost.STEPS, 7)
	-- the years to the levels' names (D-20261120-26 item 6)
	local years = { 1900, 1910, 1920, 1935, 1955, 1980, 2030 }
	-- D-20261210-12: +33% .. +400% (0.25 .. 3.00 before); pollution unchanged
	local boosts = { 0.33, 0.66, 1.0, 1.5, 2.0, 2.5, 4.0 }
	local pols = { 1.75, 2.75, 3.5, 4.5, 5.25, 6.0, 12.0 }
	local allClimates = { machines = true, tools = true, planks = true, fuel = true, coal = true, vehicles = true }
	for i, s in ipairs(boost.STEPS) do
		T.eq(s.year, years[i], "year " .. i); T.near(s.boost, boosts[i], 1e-9); T.near(boost.pollution(i), pols[i], 1e-9)
		local bf = boost.boostFactor(i)
		T.near(bf, boosts[i] + boost.MARK, 1e-12, "the mark on the level's boost")
		T.truthy(boost.isOurs({ booster = true, boostFactor = bf }) and not recipe.isOurs({ booster = true, boostFactor = bf }), "level " .. i .. " recognised")
		T.near(boost.effect(i), 1 + boosts[i], 1e-9, "the effect without the mark")
		for _, c in ipairs(s.cargo) do T.truthy(allClimates[pollution.short(c)], "step " .. i .. ": " .. c) end
		if i > 1 then
			local p = boost.STEPS[i - 1]
			T.truthy(s.year > p.year and s.boost > p.boost and s.cost > p.cost and boost.upkeep(i, 1) > boost.upkeep(i - 1, 1) and #s.cargo >= #p.cargo)
		end
	end
	-- two levels a cargo set, the second twice the first; the seventh three
	-- times the sixth; each pair the last's with one more (D-20261117-56)
	for _, pair in ipairs({ { 1, 2 }, { 3, 4 }, { 5, 6 } }) do
		local a, b = boost.STEPS[pair[1]], boost.STEPS[pair[2]]
		T.eq(table.concat(a.cargo, ","), table.concat(b.cargo, ","), "same cargo " .. pair[1] .. "/" .. pair[2])
		T.near(b.share, 2 * a.share, 1e-9)
	end
	T.near(boost.STEPS[7].share, 3 * boost.STEPS[6].share, 1e-9)
	T.eq(#boost.STEPS[7].cargo, 4)
	-- the cargo by level (D-20261120-26: the reference group B's, the
	-- flat list); the shares as before
	local want = { "planks", "planks", "planks,coal", "planks,coal", "fuel,tools,machines",
		"fuel,tools,machines", "fuel,tools,machines,vehicles" }
	local shares = { 0.04, 0.08, 0.08, 0.16, 0.12, 0.24, 0.72 }
	for i, s in ipairs(boost.STEPS) do
		local got = {}
		for j, c in ipairs(s.cargo) do got[j] = pollution.short(c) end
		T.eq(table.concat(got, ","), want[i], "cargo of level " .. i)
		T.near(s.share, shares[i], 1e-9, "share of level " .. i)
	end
	-- level 5 sets its own amounts (D-20261210-12): fuel 12%, tools and
	-- machines 6% each, not the weights' 8, 2, 2 of 12%
	local prod = { { input = { { 0 } }, output = { x = 1 }, capacity = 1200 } }
	local n5 = recipe.needs(5, {}, prod, boost)
	T.eq(#n5, 3)
	T.eq(n5[1].perYear, 144, "fuel 0.12 x 1200"); T.eq(n5[2].perYear, 72); T.eq(n5[3].perYear, 72)
	-- the share by the types' weights (D-20261120-26 item 5) where a level
	-- sets none: level 6's unit 0.24 / 12, fuel 8 (tools and machines 2
	-- each, kept at level 5's 6% by KEEPS_LOWER)
	local n6 = recipe.needs(6, {}, prod, boost)
	T.eq(n6[1].perYear, 192, "fuel 0.02 x 8 x 1200"); T.eq(n6[2].perYear, 72); T.eq(n6[3].perYear, 72)
	T.eq(recipe.needs(2, {}, prod, boost)[1].perYear, 96, "level 2: the whole 0.08 in planks")
	-- the even levels at vanilla's booster rate or better (16% of the output
	-- for +100%): D-20261210-12 raised the boosts and kept the shares
	for _, i in ipairs({ 2, 4, 6 }) do T.truthy(boost.STEPS[i].share < 0.16 * boost.STEPS[i].boost, "level " .. i) end
	-- the keys stay where their meaning went (strings, saves)
	T.eq(boost.STEPS[1].key, "boost_tools"); T.eq(boost.STEPS[3].key, "boost_mech"); T.eq(boost.STEPS[5].key, "boost_auto")
	T.truthy(not boost.isOurs({ booster = true, boostFactor = recipe.BOOST }), "pollution control's is not the boost")
	for _, v in ipairs({ 0.5, 1, 1.5, 0.25, 3, 0.75 }) do
		T.truthy(not boost.isOurs({ booster = true, boostFactor = v }), "a round vanilla value " .. v)
	end
	T.truthy(not boost.isOurs({ booster = true, boostFactor = 0.001 }), "Industry Upgrades' order booster")
	T.truthy(not boost.isOurs({ booster = true, boostFactor = (0.75 + boost.MARK) * 1.25 }), "multiplied by Industry Upgrades: not ours (as before)")
	T.truthy(not boost.isOurs({ booster = false, boostFactor = boost.boostFactor(1) }), "not a booster")
	-- the three levels of before (no mark) still ours until rebuilt
	for _, v in ipairs({ 0.15, 0.30, 0.45 }) do T.truthy(boost.isOurs({ booster = true, boostFactor = v }), "legacy " .. v) end
	-- as the engine may hand them back, 32-bit floats
	for _, v in ipairs({ 0.25137001276, 0.75137001276, 1.00136995316, 3.00136995316, 0.15000000596, 0.30000001192, 0.44999998808,
		0.33136999607, 0.66136997938, 2.00136995316, 4.00136995316 }) do
		T.truthy(boost.isOurs({ booster = true, boostFactor = v }), "float32 " .. v)
	end
	T.eq(boost.legacyLevel(0.30000001192), 2); T.eq(boost.legacyLevel(0.25137), nil)
	T.near(boost.legacyEffect(3), 1.45, 1e-9); T.eq(boost.legacyUpkeep(1, 1), 12160, "the old level 1's upkeep")
	T.eq(boost.unlocked(1899), 0); T.eq(boost.unlocked(1909), 1); T.eq(boost.unlocked(1919), 2); T.eq(boost.unlocked(1960), 5); T.eq(boost.unlocked(2029), 6); T.eq(boost.unlocked(2030), 7); T.eq(boost.unlocked(nil), 0)
	T.eq(boost.cost(2, 2), 900000); T.eq(boost.upkeep(3, 1), 81067, "the coal mine's 320 a year x 1.00 x 253.3"); T.eq(boost.cost(0, 1), 0)
	T.eq(boost.upkeep(7, 1), 324267, "x 4.00: four times level 3's")
	T.eq(boost.step({ [boost.PARAM_KEY] = 3 }), 2); T.eq(boost.step({ [boost.PARAM_KEY] = 99 }), 7); T.eq(boost.step(nil), 0)
	T.truthy(boost.GATED, "the boost spends the shipping bank")
	T.truthy(not storage.GATED, "storage has no gate (D-20261118-15)")
	T.truthy(boost.ONE_STEP and storage.ONE_STEP, "both still go one level at a time")
	T.truthy(pollution.ONE_STEP and pollution.LATEST_ONLY == nil, "pollution control too, not the newest only (D-20261201-11)")
	T.truthy(not pollution.GATED, "pollution control has no gate (D-20261115-28)")
end)

T.test("factor (D-20261117-51): every era's best of both on a 250/500 industry; workers and full stocks; the seventh of each; legacy boosters", function()
	local lv = { 10, 250, 500, 750 }
	local both = { running = true, boostRunning = true, other = true }
	-- every era's highest level of both (one level at a time up to it,
	-- D-20261201-11): the whole
	-- against producing without a booster (the factor x 500, vanilla's
	-- emission with one booster step, / 250)
	local cases = { { 1, 1, 1.225 }, { 2, 2, 1.65 }, { 3, 3, 1.4 }, { 4, 4, 1.62 }, { 5, 5, 0.945 }, { 6, 6, 0.72 }, { 7, 7, 0.36 } }
	for _, c in ipairs(cases) do
		T.near(recipe.factor(c[1], lv, both, c[2]) * 500 / 250, c[3], 1e-9, "step " .. c[1] .. " + level " .. c[2])
	end
	-- the boost alone at level 7: x12; pollution control 7 alone: x0.03
	T.near(recipe.factor(0, lv, { boostRunning = true, other = true }, 7) * 500 / 250, 12, 1e-9)
	T.near(recipe.factor(7, lv, { running = true }) * 500 / 250, 0.03, 1e-9)
	-- workers there too: vanilla's index one higher (500 -> 750); the
	-- booster's step still taken back (750 -> 500)
	T.near(recipe.factor(0, lv, { boostRunning = true, workers = true }, 1), 1.75 * 500 / 750, 1e-9)
	-- full output stocks: the index halved, the step from it the same way
	T.near(recipe.factor(0, lv, { boostRunning = true, full = true }, 1), 1.75 * recipe.emissionAt(lv, 1) / recipe.emissionAt(lv, 1.5), 1e-9)
	-- a booster of before (0.30, no mark) is still ours in live
	local l = recipe.live({ { booster = true, boostFactor = 0.30, input = { { 2 } } } }, { [1] = { { time = 0, interval = 10 } } }, 5)
	T.eq(l.boost, 1); T.eq(l.boostRunning, true); T.eq(l.vanilla, nil)
	-- the seventh of both on a chemical plant (3 stocks): four types each
	-- (D-20261117-54) fit within recipe.MAX_STOCKS (16); the boost, built
	-- first (D-20261120-26), asks its group A's four, and pollution
	-- control keeps clear of them (its slots pass over the plant's own
	-- cargo and the boost's stocks for their next candidates)
	local function names(needs)
		local out = {}
		for i, n in ipairs(needs) do out[i] = pollution.short(n.cargo) end
		return table.concat(out, ",")
	end
	local cfg = chemicalConfig()
	-- (without the map, nothing kept: logs, glass, nothing in the third
	-- slot (plastic and dyes its own, logs taken, the rest of some
	-- climates only), fertilizer in the fourth (sheet metal and dyes made
	-- on no start map))
	local plan = recipe.plan(cfg.stocks, cfg.rules, { pollution = 7, boost = 7 }, nil, "industry/chemical_plant.con")
	T.eq(plan.pollution.why, nil); T.eq(plan.boost.why, nil)
	T.eq(names(plan.boost.needs), "fuel,tools,machines,vehicles", "group A's seventh")
	T.eq(names(plan.pollution.needs), "logs,glass,fertilizer", "chemicals and plastic its own: the slots' next candidates of every climate")
	-- as the game script chooses on a map making everything: four types
	plan = recipe.plan(cfg.stocks, cfg.rules, { pollution = 7, boost = 7 }, { [choice.MATERIAL_KEY] = "bricks",
		[choice.SLOT_KEYS[1]] = "clay", [choice.SLOT_KEYS[2]] = "glass", [choice.SLOT_KEYS[3]] = "rubber", [choice.SLOT_KEYS[4]] = "sheet_metal" },
		"industry/chemical_plant.con")
	T.eq(plan.pollution.why, nil); T.eq(plan.boost.why, nil)
	T.eq(names(plan.pollution.needs), "clay,glass,rubber,sheet_metal", "four types, as chosen")
	local both = {}
	for _, k in ipairs({ "pollution", "boost" }) do
		for _, n in ipairs(plan[k].needs) do
			local c = pollution.short(n.cargo)
			T.eq(both[c], nil, "no cargo stocked twice: " .. c)
			both[c] = true
		end
	end
	-- the four industries of four stocks (steel mill, oil refinery, food
	-- factory, vehicle factory, base/content/industries): the seventh of
	-- either kind alone fits (4 + 4 = 8, D-20261117-54), and both
	-- together too (12: a test game held 19 stocks, MAX_STOCKS 16)
	local function four(names)
		local st = {}
		for i, n in ipairs(names) do st[i] = { type = i <= names.inputs and "INPUT_STOCK" or "OUTPUT_STOCK", cargoType = C(n) } end
		return st
	end
	local rules = { { input = { { 1, 1, 1 } }, output = { x = 1 }, capacity = 365 } }
	-- both sevenths: exactly what each asks (D-20261120-26: the boost
	-- built first, its group's cargo, its own left out - the refinery's
	-- fuel; pollution control then keeps clear of it). Without the map:
	-- the candidates of every climate, those every start map makes first
	-- (logs, chemicals, planks, fertilizer; the vehicle works' chemicals
	-- and glass are its boost's, so planks)
	for _, ind in ipairs({
		{ "iron_ore", "coal", "steel", "sheet_metal", inputs = 2, file = "industry/steel_mill.con", boost = 4,
			both = { "logs,chemicals,plastic,fertilizer", "fuel,tools,machines,vehicles" } },
		{ "crude_oil", "fuel", "chemicals", "fertilizer", inputs = 1, file = "industry/oil_refinery.con", boost = 3,
			both = { "logs,glass,plastic,sheet_metal", "tools,machines,vehicles" } },
		{ "fish", "meat", "sheet_metal", "tinned_food", inputs = 3, file = "industry/food_factory.con", boost = 4,
			both = { "logs,chemicals,plastic,fertilizer", "fuel,tools,machines,vehicles" } },
		{ "tires", "sheet_metal", "machines", "vehicles", inputs = 3, file = "industry/vehicle_factory.con", boost = 4,
			both = { "logs,planks,plastic,fertilizer", "fuel,chemicals,glass,dyes" } },
	}) do
		local st = four(ind)
		local name = ind[1] .. "/" .. ind[4]
		local p7 = recipe.plan(st, rules, { pollution = 7 }, nil, ind.file).pollution
		T.eq(p7.why, nil, name .. ": pollution control 7 fits"); T.eq(#p7.needs, 4, name)
		local b7 = recipe.plan(st, rules, { boost = 7 }, nil, ind.file).boost
		T.eq(b7.why, nil, name .. ": boost 7 fits"); T.eq(#b7.needs, ind.boost, name)
		local pb = recipe.plan(st, rules, { pollution = 7, boost = 7 }, nil, ind.file)
		T.eq(pb.pollution.why, nil, name)
		T.eq(pb.boost.why, nil, name .. ": both sevenths fit")
		T.eq(names(pb.pollution.needs), ind.both[1], name .. ": pollution control 7 beside the boost")
		T.eq(names(pb.boost.needs), ind.both[2], name .. ": the boost 7 beside pollution control")
		local n = 4 + #pb.pollution.needs + #pb.boost.needs
		T.truthy(n <= 12 and n <= recipe.MAX_STOCKS, name .. ": " .. n .. " stocks, 12 at most")
		-- the sixths of both: 4 + 3 + 3 = 10
		local p6 = recipe.plan(st, rules, { pollution = 6, boost = 6 }, nil, ind.file)
		T.eq(p6.pollution.why, nil, name); T.eq(p6.boost.why, nil, name .. ": both sixths fit")
	end
	-- over 16 still refused: an industry of nine stocks takes the boost's
	-- seventh (13, built first), not pollution control's on top (17)
	local nine = {}
	for i = 1, 9 do nine[i] = { type = "INPUT_STOCK", cargoType = C("x" .. i) } end
	local p9 = recipe.plan(nine, rules, { pollution = 7, boost = 7 })
	T.eq(p9.boost.why, nil, "4 + 9 = 13")
	T.eq(p9.pollution.why, "too many stocks", "13 + 4 = 17, over 16")
end)

T.test("storage steps: x(1 + 0.5 x step), a fitting of two years' upkeep (D-20261118-15), available from the start, no gate", function()
	T.eq(#storage.STEPS, 3)
	T.eq(storage.multiplier(1), 1.5); T.eq(storage.multiplier(2), 2); T.eq(storage.multiplier(3), 2.5)
	T.eq(storage.multiplier(0), 1); T.eq(storage.multiplier(nil), 1)
	local facts = { capacity = 852 }
	for i in ipairs(storage.STEPS) do
		-- that level's monthly upkeep x 24, the price index and the
		-- industry's capacity through the upkeep
		T.eq(storage.cost(i, 3, facts), storage.upkeep(i, 3, facts) * 24, "level " .. i .. ": upkeep x 24")
		T.truthy(storage.cost(i, 3, facts) > 0)
		T.truthy(storage.upkeep(i, 1) > 0)
		T.truthy(storage.upkeep(i, 1) < boost.upkeep(i, 1), "below the boost's")
	end
	T.eq(storage.upkeep(2, 2), 16213, "12.67 x 320 x 2 x the index 2")
	T.eq(storage.unlocked(1850), 3)
	T.eq(#storage.cargoFor(1, {}), 0, "no cargo")
	T.truthy(not storage.GATED and storage.ONE_STEP and not storage.NEEDS_INPUT)
	-- twice the yearly upkeep (05's example: $26,340 a year -> about $52,680)
	T.eq(storage.cost(1, 2, facts), 2 * view.yearly(storage.upkeep(1, 2, facts)))
	T.eq(storage.cost(2, 2, { capacity = 320 }), 16213 * 24, "the coal mine's level 2 at the index 2: 24 x 16213")
	-- no level, an unknown one: nothing
	T.eq(storage.cost(0, 1, facts), 0); T.eq(storage.cost(4, 1, facts), 0); T.eq(storage.cost(nil, 1, facts), 0)
end)

T.test("boost apply: its booster with the step's factor, a third of the extra output in cargo, raw industry's vanilla booster untouched", function()
	local r = result(chemicalConfig())
	-- no industry handed: told by its stocks (an input: another mod's works,
	-- A's lists, U2), the building material without the map (planks) and
	-- coal (D-20261120-26)
	local _, needs = recipe.apply(r, 3, boost)
	local sub = r.subconstructions[2]
	T.eq(#needs, 2)
	T.eq(sub.stocks[2].cargoType, C("planks")); T.eq(sub.stocks[3].cargoType, C("coal"))
	-- by weight: planks as at level 2 (never less, D-20261128-04), 852 a
	-- year x 8% / 8 x 8 / 4 cycles = 17.04 -> 17; coal 852 x 8% / 24 x 16
	-- / 4 = 11.36 -> 11
	T.eq(needs[1].lot, 17); T.eq(needs[1].perYear, 68)
	T.eq(needs[2].lot, 11)
	-- the chemical plant by its file: group A, a building material (the
	-- one the game script chose, kept in params) and coal
	local ra = result(chemicalConfig())
	local _, na = recipe.apply(ra, 3, boost, { [choice.MATERIAL_KEY] = "bricks" },
		recipe.context("::/industries/chemical_plant/chemical_plant.script@updateFn", recipe.industrySub(ra)))
	T.eq(na[1].cargo, C("bricks")); T.eq(na[2].cargo, C("coal")); T.eq(#na, 2)
	local b = sub.rules[#sub.rules]
	T.near(b.boostFactor, 1.00 + boost.MARK, 1e-12)
	T.truthy(boost.isOurs(b) and not recipe.isOurs(b))
	-- the coal mine: its first level asks planks; the vanilla booster
	-- (tools) stays as it is (D-20261116-50)
	local coal = result(coalConfig())
	local _, cn = recipe.apply(coal, 1, boost)
	T.eq(cn[1].cargo, C("planks"))
	local vb = coal.subconstructions[2].rules[2]
	T.eq(vb.boostFactor, 1); T.eq(vb.capacity, 4); T.eq(vb.input[1][1], 13); T.eq(vb.input[1][2], 0)
	T.eq(coal.subconstructions[2].stocks[1].capacity, 100)
	T.truthy(not boost.isOurs(vb) and not recipe.isOurs(vb))
end)

T.test("storage apply: every stock x the step (copies), the stocks the others add too (D-20261126-27)", function()
	local cfg = chemicalConfig()
	local r = result(cfg)
	local shared = r.subconstructions[2].stocks[1]
	local _, n = recipe.apply(r, 1, storage)
	T.eq(n, 3)
	local sub = r.subconstructions[2]
	T.eq(sub.stocks[1].capacity, 1200); T.eq(sub.stocks[2].capacity, 450); T.eq(sub.stocks[3].capacity, 1050)
	T.eq(shared.capacity, 800, "the original's table not changed")
	T.eq(#sub.rules, 1, "no rule")
	-- through the wrapper: storage 2 with pollution control 1 and the boost 1
	wrap.reset()
	wrap.useFnImpl = function() return function(c) return result(c.stockListConfig) end end
	local d = con()
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS)
	local out = wrap.run(d.updateScript.params, { [storage.PARAM_KEY] = 3, [pollution.PARAM_KEY] = 2, [boost.PARAM_KEY] = 2,
		[choice.MATERIAL_KEY] = "bricks", [choice.SLOT_KEYS[1]] = "planks" })
	local s2 = out.subconstructions[2]
	T.eq(#s2.stocks, 5)
	T.eq(s2.stocks[1].capacity, 1600, "chemicals x2")
	-- the boost built first (D-20261120-26), the chemical plant told by
	-- its original script: group A, bricks; pollution control's planks
	-- behind it
	T.eq(s2.stocks[2].cargoType, C("bricks")); T.eq(s2.stocks[2].capacity, 200, "the boost's stock (level 1: 100) x2")
	T.eq(s2.stocks[3].cargoType, C("planks")); T.eq(s2.stocks[3].capacity, 200, "pollution control's stock (level 1: 100) x2")
	T.eq(s2.stocks[4].capacity, 600, "dyes x2")
	T.eq(#s2.rules, 3)
	T.truthy(boost.isOurs(s2.rules[2])); T.truthy(recipe.isOurs(s2.rules[3]))
	T.eq(#s2.rules[3].input[1], 3, "one amount per input stock")
	-- (param 2: level 1 of both) bricks 852 x 4% / 8 x 8 / 4 = 8.5 -> 9;
	-- planks 852 x 4% / 16 x 8 / 4 = 4.26 -> 4
	T.eq(s2.rules[2].input[1][2], 9); T.eq(s2.rules[3].input[1][3], 4)
	T.eq(#s2.rules[1].input[1], 3)
	-- storage's step as the wrapper builds it sizes the others' stocks: a
	-- step the year cuts leaves them unenlarged too (D-20261126-27; storage
	-- is out from 1850, so the cut is made up here)
	local realUnlocked = storage.unlocked
	storage.unlocked = function() return 0 end
	local okCut, cut = pcall(function()
		return wrap.run(d.updateScript.params, { [storage.PARAM_KEY] = 3, [pollution.PARAM_KEY] = 2, [boost.PARAM_KEY] = 2,
			[choice.MATERIAL_KEY] = "bricks", [choice.SLOT_KEYS[1]] = "planks", [wrap.YEAR_KEY] = 1950 }).subconstructions[2]
	end)
	storage.unlocked = realUnlocked
	assert(okCut, cut)
	T.eq(cut.stocks[1].capacity, 800, "storage cut: chemicals as built")
	local seenCut = 0
	for _, st in ipairs(cut.stocks) do
		if st.decayRateFactor == 0 then seenCut = seenCut + 1; T.eq(st.capacity, 100, "storage cut: " .. tostring(st.cargoType) .. " not enlarged") end
	end
	T.eq(seenCut, 2, "the boost's and pollution control's stocks")
	-- input off: storage still enlarges the outputs, the boost is not added
	out = wrap.run(d.updateScript.params, { [storage.PARAM_KEY] = 2, [boost.PARAM_KEY] = 2, inputEnabled = 1 })
	T.eq(#out.subconstructions[2].stocks, 3)
	T.eq(out.subconstructions[2].stocks[2].capacity, 450)
	-- pollution factors off (marked at load): pollution control is left out, the boost stays
	wrap.patchCon("::/industries/chemical_plant/chemical_plant.con", d, TEXTS, { noPollution = true })
	out = wrap.run(d.updateScript.params, { [pollution.PARAM_KEY] = 2, [boost.PARAM_KEY] = 2 })
	T.eq(#out.subconstructions[2].stocks, 4)
	T.eq(out.subconstructions[2].stocks[2].cargoType, C("planks"), "the boost alone: its group's building material, none kept: without the map")
	wrap.useFnImpl = nil
	-- the params: one per kind
	local keys = {}
	for _, p in ipairs(d.params) do keys[p.key] = (keys[p.key] or 0) + 1 end
	T.eq(keys[pollution.PARAM_KEY], 1); T.eq(keys[boost.PARAM_KEY], 1); T.eq(keys[storage.PARAM_KEY], 1)
end)

T.test("storage fitted: a live stock bigger than the resource's", function()
	local res = chemicalConfig().stocks
	T.eq(storage.fitted(res, { { cargo = C("chemicals"), capacity = 800 }, { cargo = C("dyes"), capacity = 300 } }), false)
	T.eq(storage.fitted(res, { { cargo = C("dyes"), capacity = 450 } }), true)
	T.eq(storage.fitted(nil, nil), false)
end)

T.test("live and factor (D-20261117-51): the boost's level sets the whole pollution, vanilla's step taken back unless the industry's own booster runs; f on all of it", function()
	local rules = {
		{ input = { { 0, 0, 0 } }, output = { x = 1 } },
		{ booster = true, boostFactor = recipe.BOOST, input = { { 0, 3, 0 } } },
		{ booster = true, boostFactor = boost.boostFactor(1), input = { { 0, 0, 5 } } },
	}
	local hist = { [2] = { { time = 500, interval = 300 } }, [3] = { { time = 500, interval = 300 } } }
	local l = recipe.live(rules, hist, 700)
	T.eq(l.ours, 2); T.eq(l.boost, 3); T.eq(l.boostRunning, true); T.eq(l.other, true)
	T.eq(l.boostInputs[3], 5); T.eq(l.inputs[3], nil)
	T.eq(l.vanilla, nil, "only ours run")
	local lv = { 10, 250, 500, 750 }
	-- both run, boost level 1: vanilla emits 500 (one step for a booster);
	-- the whole is 250 x 1.75 x f 0.4 -> 500 x 0.35
	T.near(recipe.factor(3, lv, l, 1), 0.4 * 1.75 * 250 / 500, 1e-9)
	T.near(recipe.factor(3, lv, l, 1) * 500, 250 * 1.75 * 0.4, 1e-9, "the measure on the boost's share too")
	-- without the boost's level: pollution control's own (the step taken back)
	T.near(recipe.factor(3, lv, l), 0.2, 1e-9)
	-- the boost alone: its level's whole, vanilla's step taken back
	hist[2] = nil
	l = recipe.live(rules, hist, 700)
	T.eq(l.running, false); T.eq(l.boostRunning, true)
	T.near(recipe.factor(0, lv, l, 1), 1.75 * 250 / 500, 1e-9)
	T.near(recipe.factor(0, lv, l, 7) * 500, 250 * 12, 1e-9, "level 7: x12 of producing")
	T.eq(recipe.factor(3, lv, l), nil, "no boost level given, pollution control not running: vanilla")
	-- with the industry's own booster running too (a raw industry's tools):
	-- its step stays, the boost's level on top of it
	local withVanilla = { rules[1], rules[2], rules[3], { booster = true, boostFactor = 1, input = { { 1, 0, 0 } } } }
	hist[4] = { { time = 500, interval = 300 } }
	l = recipe.live(withVanilla, hist, 700)
	T.eq(l.vanilla, true)
	T.near(recipe.factor(0, lv, l, 1), 1.75, 1e-9, "500 x 1.75: not taken back")
	hist[4] = nil
	-- a booster of before (0.15, no mark): billed and counted as it was,
	-- vanilla's step its pollution: alone no factor, with the measure f
	local old = { rules[1], rules[2], { booster = true, boostFactor = 0.15, input = { { 0, 0, 5 } } } }
	hist[2], hist[3] = { { time = 500, interval = 300 } }, { { time = 500, interval = 300 } }
	l = recipe.live(old, hist, 700)
	T.eq(l.boostLegacy, 1)
	T.near(recipe.factor(3, lv, l, 1), 0.4, 1e-9, "f on the boosted emission, as before")
	hist[2] = nil
	l = recipe.live(old, hist, 700)
	T.eq(recipe.factor(0, lv, l, 1), nil, "the old booster alone: vanilla")
	-- not producing: no boost pollution (vanilla adds no booster step then)
	l = recipe.live(rules, hist, 700)
	l.producing = false
	T.eq(recipe.factor(0, lv, l, 1), nil)
	-- the boost's cargo ran out: back to pollution control's own compensation
	hist[2], hist[3] = { { time = 500, interval = 300 } }, nil
	l = recipe.live(rules, hist, 700)
	T.eq(l.boostRunning, false); T.eq(l.other, false)
	T.near(recipe.factor(3, lv, l), 0.2, 1e-9)
end)

T.test("gate: the boost refused without enough shipping saved, taken with it; the step spends it, a step down gives nothing back", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		updateAll(w)
		applyKind(w, 400, "boost", 1)
		T.eq(w.logsWith("boost step 1: not enough shipped: 0.00 of 0.50 years"), 1, "nothing saved yet")
		setBank(w, 400, 0.3)
		applyKind(w, 400, "boost", 1)
		T.eq(w.logsWith("boost step 1: not enough shipped: 0.30 of 0.50 years"), 1)
		applyKind(w, 400, "boost", 2)
		T.eq(w.logsWith("boost step 2: one step at a time (fitted 0)"), 1, "no skipping (D-20261116-69)")
		T.eq(next(slice(w).jobs), nil)
		setBank(w, 400, 2.5)
		applyKind(w, 400, "boost", 3)
		T.eq(w.logsWith("boost step 3: one step at a time (fitted 0)"), 1, "0 -> 3 refused even with the bank")
		applyKind(w, 400, "boost", 1)
		T.eq(slice(w).jobs["400"].kind, "boost")
		T.eq(slice(w).jobs["400"].cost, boost.cost(1, 1, CHEM))
		T.eq(slice(w).bank["400"].years, 2.5, "not spent before the rebuild")
		tick(); updateAll(w)
		T.eq(#w.rebuilds, 1)
		T.eq(w.rebuilds[1].params[boost.PARAM_KEY], 2, "step 1, 1-based")
		T.eq(w.rebuilds[1].params[pollution.PARAM_KEY], 1, "pollution control's kept")
		w.build()
		tick(); updateAll(w)
		T.eq(w.journal[1], -boost.cost(1, 1, CHEM))
		T.eq(w.logsWith("0.50 years of shipping spent (2.00 left)"), 1)
		applyKind(w, 400, "boost", 2)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(w.logsWith("rebuilt e500: boost step 1 -> 2 (construction 400 -> 400"), 1)
		T.eq(w.logsWith("1.50 years of shipping spent (0.50 left)"), 1, "level 2: 1.5 years (D-20261218-07)")
		T.near(slice(w).bank["400"].years, 0.5, 1e-9)
		T.eq(slice(w).known["400"].steps.boost, 2)
		-- the third step needs 2.5 more
		applyKind(w, 400, "boost", 3)
		T.eq(w.logsWith("boost step 3: not enough shipped: 0.50 of 2.50 years"), 1)
		-- a step down and removing are free, and give nothing back
		applyKind(w, 400, "boost", 1)
		T.eq(slice(w).jobs["400"].cost, 0)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0.5, 1e-9, "not given back")
		T.eq(w.logsWith("years of shipping spent"), 2, "nothing spent on the way down")
	end)
end)

T.test("bank: the needs per step (D-20261218-07), credit by capacity, not capped at it, gaps", function()
	local bank = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
	-- 0.5, 1.5, 2.5, 4, 6, 9, 21 years a level (D-20261218-07)
	local want = { 0.5, 1.5, 2.5, 4, 6, 9, 21 }
	for i, y in ipairs(want) do T.eq(bank.need(i - 1, i), y, "level " .. i) end
	T.eq(bank.need(0, 3), 4.5); T.eq(bank.need(0, 6), 23.5); T.eq(bank.need(0, 7), 44.5)
	T.eq(bank.need(2, 1), 0, "a step down"); T.eq(bank.need(nil, 1), 0.5)
	T.eq(bank.need(7, 8), 21, "past the top: the last level's")
	T.near(bank.credit(852, 852, 1), 1 / 12, 1e-12, "a month at full shipping")
	T.near(bank.credit(426, 852, 1), 0.5 / 12, 1e-12, "half")
	T.near(bank.credit(852 * 1.45, 852, 1), 1.45 / 12, 1e-12, "what a boost adds counts too: no cap at the capacity")
	T.near(bank.credit(852 * 2.5 * 4, 852, 1), 10 / 12, 1e-12, "the workers' bonus times the boost: all of it")
	T.near(bank.credit(852 * 3, 852, 30), 3, 1e-12, "a gap of more than 12 months: 12 at most, over the capacity too")
	T.near(bank.credit(852, 852, 30), 1, 1e-12, "a gap counts 12 months at most")
	T.eq(bank.credit(0, 852, 1), 0); T.eq(bank.credit(nil, 852, 1), 0); T.eq(bank.credit(10, 0, 1), 0); T.eq(bank.credit(0 / 0, 1, 1), 0)
	local b = {}
	bank.add(b, 400, 1, 4000)
	T.eq(bank.add(b, 400, -5), 0, "never below 0")
	T.eq(b["400"].seed, 4000)
	bank.add(b, 400, 2)
	T.truthy(bank.move(b, 400, 600)); T.eq(b["400"], nil); T.eq(bank.years(b, 600), 2)
	T.eq(bank.move(b, 600, 600), false)
	-- monthly: a gone construction moves to its seed's new one, else goes; a busy one stays
	b = { ["1"] = { years = 1, seed = 11 }, ["2"] = { years = 2, seed = 22 }, ["3"] = { years = 3, seed = 33 }, ["4"] = { years = 4 } }
	local moved, dropped = bank.carry(b, { { construction = 9, seed = 11 }, { construction = 2, seed = 22 } }, { ["3"] = true })
	T.eq(moved, 1); T.eq(dropped, 1)
	T.eq(bank.years(b, 9), 1); T.eq(bank.years(b, 2), 2); T.eq(bank.years(b, 3), 3); T.eq(b["4"], nil)
end)

T.test("bank in the game: the month's shipping of every industry, output stocks only, by its capacity; kept over a rebuild to a new construction", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		w.industry(510, 410, 0)
		updateAll(w)
		T.eq(slice(w).bank["400"], nil, "the first month: no months to count")
		-- 851.7 a year capacity (7 x 121.7); e500 ships it all (and the tools
		-- of a boost are no output: not read), e510 a quarter
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		w.shipped[500] = { [C("dyes")] = cap * 0.3, [C("plastic")] = cap * 0.7, [C("tools")] = 99 }
		w.shipped[510] = { [C("dyes")] = cap / 4 }
		w.gameTime = 100
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 1 / 12, 1e-9, "only the outputs, summed")
		T.near(slice(w).bank["410"].years, 0.25 / 12, 1e-9)
		T.eq(w.logsWith("shipping saved for 2 (bank 2)"), 1)
		-- two months later (one not seen): both count
		w.gameTime = 300
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 3 / 12, 1e-9)
		-- six months of full shipping: the first step
		w.gameTime = 600
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0.5, 1e-9)
		applyKind(w, 400, "boost", 1)
		tick(); updateAll(w)
		-- the engine makes a new construction and industry: the bank goes along
		w.build(700, 600)
		w.shipped[700] = w.shipped[500]
		tick(); updateAll(w)
		T.eq(slice(w).bank["400"], nil)
		T.near(slice(w).bank["600"].years, 0, 1e-9, "moved and spent on the step")
		w.gameTime = 700
		tick(); updateAll(w)
		T.near(slice(w).bank["600"].years, 1 / 12, 1e-9, "the new industry saves on")
		-- gone without a rebuild of ours, found again by the seed at the month
		local seed = slice(w).bank["600"].seed
		T.eq(seed, 4000)
		w.entities[600], w.entities[700], w.entities[601] = nil, nil, nil
		w.byType.INDUSTRY[700] = nil
		w.conOf[700] = nil
		w.industry(800, 900, 0, { seed = 4000, storage = 1 })
		w.shipped[800] = {}
		w.gameTime = 800
		tick(); updateAll(w)
		T.eq(slice(w).bank["600"], nil)
		T.near(slice(w).bank["900"].years, 1 / 12, 1e-9)
	end)
end)

T.test("bank: the boost's alone (D-20261118-15), storage neither needs nor spends it; switching off keeps it", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		updateAll(w)
		setBank(w, 400, 0.5)
		applyKind(w, 400, "storage", 1)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(w.logsWith("rebuilt e500: storage step 0 -> 1"), 1)
		T.near(slice(w).bank["400"].years, 0.5, 1e-9, "storage spent nothing")
		T.eq(w.logsWith("years of shipping spent"), 0)
		applyKind(w, 400, "boost", 1)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0, 1e-9, "the boost spent it")
		-- an empty bank: storage's next level is taken all the same
		applyKind(w, 400, "storage", 2)
		T.eq(w.logsWith("not enough shipped"), 0)
		T.eq(slice(w).jobs["400"].kind, "storage"); T.eq(slice(w).jobs["400"].step, 2)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(w.logsWith("rebuilt e500: storage step 1 -> 2"), 1)
		T.near(slice(w).bank["400"].years, 0, 1e-9)
		-- pollution control: no gate
		applyKind(w, 400, "pollution", 1)
		T.eq(slice(w).jobs["400"].kind, "pollution")
		setBank(w, 400, 2)
		w.modParams = { industry_upgrades = 1 }
		tick(); updateAll(w)
		T.eq(slice(w).bank["400"].years, 2, "the shipping saved stays")
	end)
end)

T.test("storage: no gate (D-20261118-15), one step at a time; the fitting (two years' upkeep) booked after the rebuild, its upkeep monthly once the stocks are bigger", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { storage = 1 })
		updateAll(w)
		applyKind(w, 400, "storage", 3)
		T.eq(w.logsWith("storage step 3: one step at a time (fitted 1)"), 1)
		-- no bank at all: taken
		applyKind(w, 400, "storage", 2)
		T.eq(w.logsWith("not enough shipped"), 0)
		local cost = storage.cost(2, 1, CHEM)
		T.truthy(cost > 0)
		T.eq(cost, storage.upkeep(2, 1, CHEM) * 24)
		T.eq(slice(w).jobs["400"].cost, cost, "the level's upkeep x 24")
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(#w.journal, 1); T.eq(w.journal[1], -cost, "the fitting cost")
		T.eq(w.logsWith("rebuilt e500: storage step 1 -> 2"), 1)
		T.eq(w.logsWith("without its stocks and rule"), 0, "the bigger stocks are seen")
		T.eq(slice(w).bank["400"], nil, "no bank made or spent")
		w.gameTime = 100
		setBank(w, 400, 3)
		tick(); updateAll(w)
		T.eq(w.journal[2], -storage.upkeep(2, 1, CHEM))
		T.eq(w.logsWith("(storage 2:1)"), 1)
		-- the summary: the kind by name, and the bank's total years
		local ms = slice(w).month_summary
		T.eq(ms.v.storage_n, 1); T.eq(ms.v.storage_s2, 1)
		local years = 0
		for _, e in pairs(slice(w).bank) do years = years + e.years end
		T.near(ms.v.bank_years, years, 1e-9)
		T.eq(ms.v.bank, 1)
	end)
end)

T.test("boost in the game: upkeep monthly while built in; its level's pollution factor (D-20261117-51); pollution factors off do not stop it", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { boost = 1 })
		w.industry(510, 410, 2, { boost = 3 })
		updateAll(w)
		w.boost(500, false, false, true)
		w.boost(510, true, false, true)
		tick(6); updateAll(w)
		-- the boost alone: its level's whole (x1.75 of producing), vanilla's step taken back
		T.near(slice(w).emissionFactors["500"], 1.75 * 250 / 500, 1e-9)
		-- both: f on the boost's whole (x3.5 at level 3)
		T.near(slice(w).emissionFactors["510"], pollution.factor(2) * 3.5 * 250 / 500, 1e-9)
		w.gameTime = 100
		tick(); updateAll(w)
		T.eq(w.journal[1], -(boost.upkeep(1, 1, CHEM) + boost.upkeep(3, 1, CHEM) + pollution.upkeep(2, 1, CHEM)))
		T.eq(w.logsWith("month 0-02: fitted industries 2 (steps 2:1; boost 1:1 3:1)"), 1)
		T.eq(w.logsWith("boosts running 2"), 1)
		-- the cargo ran out: the boost's cycle ends, the pollution factor's compensation is back
		w.boost(510, true, false, false)
		tick(6); updateAll(w)
		T.near(slice(w).emissionFactors["510"], pollution.factor(2) * 250 / 500, 1e-9)
		-- pollution factors off: only pollution control comes out
		w.modParams = { emission_factors = 1 }
		applyKind(w, 400, "pollution", 1)
		T.eq(w.logsWith("pollution factors are off"), 1)
		setBank(w, 400, 3)
		applyKind(w, 400, "boost", 2)
		T.eq(slice(w).jobs["400"].kind, "boost", "the boost is still taken")
		w.gameTime = 200
		tick(); updateAll(w)
		T.eq(w.logsWith("pollution factors off: the measure of e510"), 1)
		T.eq(w.logsWith("pollution factors off: the measure of e500"), 0, "no measure there")
		T.eq(slice(w).jobs["410"].kind, "pollution")
	end)
end)

T.test("one rebuild at a time: another kind's waiting request is not replaced; the stock limit counts every kind", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		updateAll(w)
		setBank(w, 400, 3)
		applyKind(w, 400, "pollution", 1)
		applyKind(w, 400, "boost", 1)
		T.eq(w.logsWith("another upgrade (pollution) waits for its rebuild"), 1)
		T.eq(slice(w).jobs["400"].kind, "pollution")
		local w2 = world2()
		w2.industry(500, 400, 6, { boost = 2 })
		updateAll(w2)
		setBank(w2, 400, 3)
		local real = recipe.MAX_STOCKS
		recipe.MAX_STOCKS = 7
		-- 3 + 2 (boost 3, built first: planks and coal) + 3 (pollution 6) = 8:
		-- pollution control, built after the boost, no longer fits
		-- (D-20261120-26)
		applyKind(w2, 400, "boost", 3)
		T.eq(w2.logsWith("boost step 3: pollution would not fit any more: too many stocks"), 1)
		recipe.MAX_STOCKS = real
	end)
end)

T.test("switched off: every kind back to none in one rebuild", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { boost = 1, storage = 2 })
		updateAll(w)
		T.truthy(slice(w).known["400"], "a boost alone counts as fitted")
		w.modParams = { industry_upgrades = 1 }
		w.rebuilds = {}
		tick(); updateAll(w)
		T.eq(#w.rebuilds, 1)
		local p = w.rebuilds[1].params
		T.eq(pollution.step(p), 0); T.eq(boost.step(p), 0); T.eq(storage.step(p), 0)
	end)
end)

T.test("card: with industry_auto_extend_off's speed \"Stop\", one annotation line at the end of the last card (storage, else the boost)", function()
	local S = view.STRINGS
	-- params: this mod's raw params (nil: speed "Stop", the only one with the line)
	local function readWith(list, params)
		local w = world2()
		w.year = 1950
		w.modParams = params or { industry_auto_extend_off__speed = 4 }
		w.industry(500, 400, 0)
		local sc = T.worker(list, w, { modules = MODULES })
		world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
		return sc.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = 500 })
	end
	local function lines(m, id)
		local out = {}
		for _, part in ipairs((cardOf(m, id) or {}).parts or {}) do
			for _, bl in ipairs(part) do if bl.text == S.no_auto_extend.en then out[#out + 1] = bl end end
		end
		return out
	end
	-- off (not in the list): no line anywhere
	local m = readWith(BOTH)
	T.eq(#lines(m, "storage"), 0); T.eq(#lines(m, "boost"), 0); T.eq(#lines(m, "pollution"), 0)
	T.eq(texts(m):find(S.no_auto_extend.en, 1, true), nil)
	-- on at the other speeds (the default "Same as vanilla" among them) or
	-- switched off with "Stop": no line, the extension happens (D-20261118-23)
	local ALL = { "emission_factors", "industry_upgrades", "industry_auto_extend_off" }
	for _, params in ipairs({ {}, { industry_auto_extend_off__speed = 1 }, { industry_auto_extend_off__speed = 2 },
		{ industry_auto_extend_off__speed = 3 }, { industry_auto_extend_off = 1, industry_auto_extend_off__speed = 4 },
		{ industry_auto_extend_off = 2 } }) do
		m = readWith(ALL, params)
		T.eq(texts(m):find(S.no_auto_extend.en, 1, true), nil)
		T.truthy(cardOf(m, "storage"), "the card is there")
	end
	-- "Stop": once, on the last card (storage) only, the last block of its last
	-- part, as an annotation (D-20261118-15)
	m = readWith(ALL)
	T.eq(m.cards[#m.cards].id, "storage", "storage is the last card")
	local card = cardOf(m, "storage")
	local found = lines(m, "storage")
	T.eq(#found, 1); T.eq(#lines(m, "pollution"), 0); T.eq(#lines(m, "boost"), 0)
	local _, n = texts(m):gsub(S.no_auto_extend.en:gsub("%p", "%%%0"), "")
	T.eq(n, 1, "once in the whole model")
	local last = card.parts[#card.parts]
	T.eq(#last, 1, "a part of its own")
	T.eq(last[1], found[1], "at the card's end")
	T.eq(found[1].t, "text"); T.eq(found[1].class, "ann")
	-- drawn in the annotation font, before the "how it works" link
	local b = recorder()
	local cards = cardsOf(b, m, {}, partRecorders(b))
	local last
	for _, c in ipairs(cards) do if c.id == "storage" then last = c end end
	local nodes = last.children[#last.children].layout.children
	local at
	for i, n in ipairs(nodes) do if n.w == "TextView" and n.text == S.no_auto_extend.en then at = i end end
	T.truthy(at, "drawn")
	T.eq(nodes[at].meta.class, "font-scale-annotation, aom-upg-wrap")
	T.eq(nodes[at + 1].w, "Button", "the how link right after it")
	-- the model alone: only a true flag; any status of the kinds; not on the fallback card
	local function linesOf(d, id) return #lines(view.model(d, tr), id) end
	local secs = function() return { { kind = "boost", status = "input_off", step = 0 }, { kind = "storage", status = "ok", step = 0 } } end
	T.eq(linesOf({ status = "ok", construction = 1, sections = secs(), noAutoExtend = true }, "storage"), 1)
	T.eq(linesOf({ status = "ok", construction = 1, sections = secs(), noAutoExtend = true }, "boost"), 0)
	T.eq(linesOf({ status = "ok", construction = 1, sections = secs(), noAutoExtend = "yes" }, "storage"), 0)
	T.eq(linesOf({ status = "ok", construction = 1, sections = secs() }, "storage"), 0)
	-- no storage section: at the end of the boost's card
	local boostOnly = { status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 0 }, { kind = "boost", status = "ok", step = 0 } }, noAutoExtend = true }
	T.eq(linesOf(boostOnly, "boost"), 1); T.eq(linesOf(boostOnly, "pollution"), 0)
	local bc = cardOf(view.model(boostOnly, tr), "boost")
	T.eq(bc.parts[#bc.parts][1].text, S.no_auto_extend.en, "the boost card's last part")
	-- pollution control alone: no line (not about growing)
	T.eq(texts(view.model({ status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 0 } }, noAutoExtend = true }, tr)):find(S.no_auto_extend.en, 1, true), nil)
	local fallback = view.model({ status = "gone", noAutoExtend = true }, tr)
	T.eq(texts(fallback):find(S.no_auto_extend.en, 1, true), nil)
	-- the words (vanilla's terms, the card's names, nothing "as in vanilla")
	T.eq(S.no_auto_extend.ja, "この MOD の設定で、産業の自動拡張を止めています。育てるのは増産と在庫の増強です。")
	T.eq(S.no_auto_extend.ja:find("バニラのまま", 1, true), nil)
end)

T.test("card: the boost's and storage's cards (D-20261118-15) - the boost's bank and next need, storage without a bar; no step up the bank cannot pay for", function()
	local w = world2()
	w.year = 1950
	w.industry(500, 400, 0)
	setBank(w, 400, 0.2)
	local m = readAll(w, 500)
	T.eq(#m.cards, 3)
	T.eq(m.cards[1].id, "pollution"); T.eq(m.cards[2].id, "boost"); T.eq(m.cards[3].id, "storage")
	local card = cardOf(m, "boost")
	T.eq(card.title, "Output boost")
	-- the boost's trade volume first, then the boost (parts split by base's
	-- separator)
	T.eq(#card.parts, 2)
	local gate = card.parts[1][1]
	T.eq(gate.t, "gate"); T.eq(gate.label, "Required trade volume"); T.eq(gate.note, nil, "no \"shared\" note")
	T.eq(gate.text, "170/426"); T.near(gate.value, 170 / 426, 1e-9)
	T.eq(gate.short, "256 more to the required volume")
	local boostPart = card.parts[2]
	T.eq(boostPart[1].text, "Output boost: none")
	local bi = boostPart[2].items
	T.eq(boostPart[2].heading, "Upgrades to buy")
	T.eq(#bi, 1, "one level up at a time: level 2 not offered from none")
	-- (a steel mill: group A's name, D-20261120-26)
	T.eq(bi[1].name, "Extra furnaces (level 1)")
	T.eq(bi[1].effect.label, "+33%"); T.eq(bi[1].effect.icons[1], view.ICONS.industry)
	T.eq(bi[1].effect.tip, "Production Speed Boost (pollution x1.75)", "the level's whole pollution in the tooltip")
	T.eq(bi[1].upkeep.text, view.money(12 * boost.upkeep(1, 1, CHEM)) .. "/year")
	T.eq(bi[1].upkeep.text, "$854,388/year", "253.3 x 851.7 x 0.33 a month, x12")
	-- the test world's industry is a chemical plant by its file (group A,
	-- D-20261120-26): a building material, bricks, the card telling the
	-- group as the construction script does
	T.eq(bi[1].needs[1].name, "N:bricks"); T.eq(bi[1].needs[1].perYear, "36", "4% of 852 a year, the boost's cargo (bricks weigh as the reference's planks)")
	T.eq(bi[1].noCargo, nil, "the boost lists its cargo")
	T.eq(bi[1].button.enabled, false, "not enough shipped: shown, not pressable")
	T.eq(boostPart[3].text, "Next upgrade level: Automation (from 1955)", "D-20261120-26: levels 3 and 4 out by 1950")
	-- storage: a card of its own, no bar, its level to buy with the grey
	-- "no cargo" line where the boost's cargo is, pressable without a bank
	local sc = cardOf(m, "storage")
	T.eq(sc.title, "Storage")
	T.eq(#sc.parts, 1)
	for _, part in ipairs(sc.parts) do for _, bl in ipairs(part) do T.truthy(bl.t ~= "gate", "no trade volume bar on storage") end end
	local storagePart = sc.parts[1]
	T.eq(storagePart[1].text, "Storage: none")
	T.eq(storagePart[2].heading, "Upgrades to buy")
	local si = storagePart[2].items
	T.eq(si[1].name, "Bigger stores (level 1)"); T.eq(si[1].effect.label, "+50%"); T.eq(si[1].effect.icons[1], view.ICONS.cargo)
	T.eq(si[1].upkeep.text, "$129,456/year"); T.eq(#si[1].needs, 0, "storage takes no cargo")
	T.eq(si[1].noCargo, "No cargo needed"); T.eq(view.STRINGS.storage_no_cargo.ja, "貨物は要りません")
	T.eq(si[1].button.enabled, true, "no gate")
	T.eq(si[1].button.label, "Install for " .. view.money(storage.cost(1, 1, CHEM)))
	T.eq(si[1].button.label, "Install for $258,912", "two years of $129,456")
	T.truthy(texts(m):find("No cargo needed", 1, true))
	-- how it works, short (UI 05): the boost and its trade volume; storage alone
	T.eq(#card.how, 2)
	T.eq(card.how[1], view.STRINGS.gated_how_boost.en); T.eq(card.how[2], view.STRINGS.gated_how_gate.en)
	T.eq(#sc.how, 1); T.eq(sc.how[1], view.STRINGS.gated_how_storage.en)
	T.truthy(view.STRINGS.gated_how_boost.ja:find("公害も増えます", 1, true))
	T.truthy(view.STRINGS.gated_how_storage.ja:find("貨物も取引量も要りません", 1, true))
	T.truthy(view.STRINGS.gated_how_storage.ja:find("維持費の2年分", 1, true) and view.STRINGS.gated_how_storage.en:find("two years", 1, true))
	-- ペナルティ, not 罰, on the cards' how it works (decided 2026-11-18)
	for _, k in ipairs({ "how", "boost_how", "storage_how" }) do T.eq(view.STRINGS[k].ja:find("罰", 1, true), nil, k) end
	T.eq(#cardOf(m, "pollution").how, 1)
	-- 0.5 years: the boost's level 1; storage all along
	setBank(w, 400, 0.5)
	m = readAll(w, 500)
	local steps = {}
	for _, b in ipairs(view.buttons(m)) do
		if b.kind ~= "pollution" then steps[#steps + 1] = b.kind .. ":" .. b.step .. ":" .. tostring(b.enabled) end
		if b.kind == "boost" and b.step == 1 then T.eq(b.label, "Install for $798,438", "x851.7 / 320") end
	end
	T.eq(table.concat(steps, ","), "boost:1:true,storage:1:true")
	T.eq(cardOf(m, "boost").parts[1][1].short, nil, "enough: nothing missing")
	T.eq(cardOf(m, "boost").parts[1][1].text, "426/426")
	setBank(w, 400, 3)
	local byKind = {}
	for _, b in ipairs(view.buttons(readAll(w, 500))) do byKind[b.kind] = (byKind[b.kind] or 0) + 1 end
	T.eq(byKind.boost, 1, "the next level only (D-20261116-69)"); T.eq(byKind.storage, 1)
	-- nothing saved (no slice yet)
	w.state.data.f.industry_upgrades = nil
	T.eq(cardOf(readAll(w, 500), "boost").parts[1][1].text, "0/426")
	-- storage at its next levels, one at a time without any bank
	w.industry(505, 405, 0, { storage = 1 })
	local s1 = {}
	for _, b in ipairs(view.buttons(readAll(w, 505))) do if b.kind == "storage" then s1[#s1 + 1] = b.step .. ":" .. tostring(b.enabled) end end
	T.eq(table.concat(s1, ","), "0:true,2:true", "remove, level 2 (no level 3 from 1)")
	-- the top level of storage: the bar is the boost's
	w.industry(510, 410, 0, { storage = 3 })
	T.eq(cardOf(readAll(w, 510), "boost").parts[1][1].text, "0/426")
	-- both at the top (2030: the boost's last level): no bar, nothing left to take
	w.year = 2030
	w.industry(520, 420, 0, { storage = 3, boost = 7 })
	local mt = readAll(w, 520)
	local top = cardOf(mt, "boost")
	T.eq(top.parts[1][1].t ~= "gate", true, "no trade volume bar")
	T.eq(#top.parts, 1)
	T.eq(#blocksOf(mt, "storage", "buy"), 0, "storage: nothing to buy")
end)

T.test("widgets: storage's level to buy - name and effect, the grey 'no cargo' line where the boost's cargo is, upkeep, button (UI 05)", function()
	local d = { status = "ok", construction = 1, sections = {
		{ kind = "boost", status = "ok", step = 0, gate = { ok = true, have = 1, need = 0.5, capacity = 100 },
			options = { { step = 1, cost = 10, upkeep = 1, open = true, needs = { { name = "Planks", icon = "I:planks", perYear = 4 } } } } },
		{ kind = "storage", status = "ok", step = 0, options = { { step = 1, cost = 24, upkeep = 1, open = true, needs = {} } } },
	} }
	local m = view.model(d, tr)
	local b = recorder()
	local cards = cardsOf(b, m, {}, partRecorders(b))
	T.eq(#cards, 2); T.eq(cards[1].id, "boost"); T.eq(cards[2].id, "storage")
	local function buyOf(card)
		for _, part in ipairs(card.children) do
			for _, n in ipairs(part.layout.children) do if n.meta and n.meta.class == "aom-upg-buy" then return n.layout.children end end
		end
	end
	local sb = buyOf(cards[2])
	T.eq(sb[1].text, "Upgrades to buy")
	T.eq(sb[2].meta.class, "aom-upg-row", "name and effect")
	T.eq(sb[3].w, "TextView"); T.eq(sb[3].text, "No cargo needed")
	T.eq(sb[3].meta.class, "font-scale-annotation, aom-note, aom-upg-wrap", "grey, as a note")
	T.eq(sb[4].children[1].path, view.UPKEEP_ICON, "then the upkeep")
	T.eq(sb[5].w, "Button"); T.eq(#sb, 5)
	-- the boost: its cargo row in that place, no such line
	local bb = buyOf(cards[1])
	T.eq(bb[3].meta.class, "aom-upg-needs")
	for _, n in ipairs(bb) do T.truthy(n.text ~= "No cargo needed") end
	T.eq(cardOf(m, "boost").parts[2][2].items[1].noCargo, nil)
end)

T.test("card: a fitted boost working / stopped, storage fitted; a step down and removing without the record", function()
	local w = world2()
	w.year = 1970
	-- the material kept as our rebuild leaves it (without the key, an older
	-- save's, the card adds a line on what the next rebuild takes: U8)
	w.industry(500, 400, 0, { boost = 2, storage = 1, choices = { [choice.MATERIAL_KEY] = "planks" } })
	w.boost(500, false, false, true)
	w.counts[500] = { [1] = 9 }
	local m = readAll(w, 500)
	local bp, sp = cardOf(m, "boost").parts[2], cardOf(m, "storage").parts[1]
	T.eq(bp[1].t, "fitted"); T.eq(bp[1].text, "Output boost: Larger furnaces (level 2)", "group A's name")
	T.eq(bp[2].t, "boosters"); T.eq(bp[2].on, true)
	T.eq(bp[2].effect.label, "+66%"); T.eq(bp[2].effect.tip, "Production Speed Boost (pollution x2.75)")
	T.eq(bp[2].rows[1].name, "N:planks"); T.eq(bp[2].rows[1].count, 9)
	T.eq(bp[3].t, "upkeep"); T.eq(bp[3].text, view.money(12 * boost.upkeep(2, 1, CHEM)) .. "/year")
	T.eq(sp[1].text, "Storage: Bigger stores (level 1)")
	T.eq(sp[2].t, "effect"); T.eq(sp[2].on, true); T.eq(sp[2].effect.label, "+50%"); T.eq(sp[2].effect.tip, "Stocks")
	T.eq(sp[1].button.tip, "It can be removed at any time (the fitting cost is not refunded).", "storage has a fitting cost too (D-20261118-15)")
	-- a level down: the fitted row's secondary button, one level, no money
	-- (UI 05); not in the buy area
	T.eq(bp[1].down.step, 1); T.eq(bp[1].down.label, "Down to level 1"); T.eq(bp[1].down.primary, false); T.eq(bp[1].down.enabled, true)
	T.eq(bp[1].button.step, 0, "remove beside it")
	T.eq(sp[1].down, nil, "level 1: removing is the way down")
	for _, id in ipairs({ "boost", "storage" }) do
		for _, it in ipairs(blocksOf(m, id, "buy")[1] and blocksOf(m, id, "buy")[1].items or {}) do
			T.truthy(it.button.step > 1, "no level down in the buy area: " .. it.name)
		end
	end
	T.eq(texts(m):find("$0 で", 1, true), nil)
	-- level 3: down to 2 only, one level at a time; nothing below in the buy area
	w.industry(530, 430, 0, { boost = 3 })
	local m3 = readAll(w, 530)
	local fitted3
	for _, b in ipairs(cardOf(m3, "boost").parts[2]) do if b.t == "fitted" then fitted3 = b end end
	T.eq(fitted3.down.step, 2); T.eq(fitted3.down.label, "Down to level 2")
	local steps = {}
	for _, b in ipairs(view.buttons(m3)) do if b.kind == "boost" then steps[#steps + 1] = b.step end end
	T.eq(table.concat(steps, ","), "2,0,4", "down one, remove, level 4 (1970) to buy; no level 1")
	local labels = {}
	for _, b in ipairs(view.buttons(m)) do if b.kind ~= "pollution" then labels[#labels + 1] = b.kind .. ":" .. b.step end end
	local l = table.concat(labels, ",")
	T.truthy(l:find("boost:1", 1, true) and l:find("boost:0", 1, true) and l:find("storage:0", 1, true), l)
	for _, b in ipairs(view.buttons(m)) do
		if b.kind == "boost" and b.step == 3 then T.eq(b.enabled, false, "no level up without the record") end
		if b.kind == "boost" and b.step == 1 then T.eq(b.enabled, true, "a level down always") end
	end
	w.boost(500, false, false, false)
	w.counts[500] = { [1] = 99, [2] = 99 }
	T.eq(cardOf(readAll(w, 500), "boost").parts[2][1].text, "Not working while the industry is not producing.")
	w.counts[500] = { [1] = 0, [2] = 99 }
	T.eq(cardOf(readAll(w, 500), "boost").parts[2][1].text, "Not working: no N:planks delivered.")
	-- input off: the boost cannot be fitted, storage can
	w.industry(510, 410, 0, { inputOff = true })
	local t = texts(readAll(w, 510))
	T.truthy(t:find("Cannot be fitted to this industry: its input is switched off", 1, true))
	T.truthy(t:find("Bigger stores (level 1)", 1, true))
end)

T.test("card recipe: the button's kind goes with the request", function()
	local recipes, joins, handlers, sent = {}, {}, {}, {}
	-- the recipe's states in hook order: the model, then the open "how"s
	local states, n = {}, 0
	local react = {
		RegisterPluginRecipe = function(_ep, name, fn) recipes[name] = fn; return name end,
		useState = function(v)
			n = n + 1
			local k = n
			if states[k] == nil then states[k] = { v = v } end
			return { old = function() return states[k].v end, set = function(_, x) states[k].v = x end }
		end,
		onMount = function(fn) handlers.mount = fn end,
		onEvent = function(name, fn) handlers[name] = fn end,
		enqueueJoin = function(fn) joins[#joins + 1] = fn end,
	}
	-- base's builtin as in the game: node ids (tests/mock_api.lua builtin)
	local B = T.mock.builtin()
	local contentCard = B.recipe("ContentCard")
	local w = T.mock.world()
	w.modules["/gui/main/react.lua"] = react
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return contentCard({ p = p }) end }
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "ep" }
	local function model(kind)
		return { cards = { { id = "gated", title = "G", howLink = "How", how = {}, parts = { { { t = "buy", heading = "Buy", items = { { name = "n",
			effect = { icons = { "i" }, label = "+30%", tip = "t" }, needs = {}, upkeep = { text = "$1/year", tip = "Upkeep" },
			button = { label = "go", kind = kind, step = 2, construction = 400, enabled = true, primary = true } } } } } } } } }
	end
	local answer = model("boost")
	api.gui = { fireGuiScriptEvent = function() return answer end }
	api.cmd.makeScriptingSendEventCmd = function(_src, id, name, p) return { id = id, name = name, p = p } end
	api.cmd.sendCommand = function(c) sent[#sent + 1] = c end
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/card.script.lua", "t", env))()
	local exported = env.data()
	local render0 = recipes[exported.UpgradesCard]
	local function render(p) n = 0; return B.tree(render0(p)) end
	render({ entityId = 500, gameCtx = {} })
	handlers.mount()
	local tree = render({ entityId = 500, gameCtx = {} })
	-- the buy area's button: heading, name row, upkeep, button
	local buy = tree.children[1].children[2].p.extraChildrenPermanent[1].layout.children[1]
	T.eq(buy.meta.class, "aom-upg-buy")
	buy.layout.children[4].onClick()
	joins[1]()
	T.eq(sent[1].p.kind, "boost"); T.eq(sent[1].p.step, 2)
	T.eq(exported._testing.same(answer, model("storage")), false, "another kind is another model")
	T.truthy(exported._testing.same(answer, model("boost")), "the same model read again: no redraw")
	api.gui = nil
end)

T.test("kinds: three on the shared base, storage built first; strings for every step, no 本体", function()
	T.eq(kinds.LIST[1], pollution); T.eq(kinds.LIST[2], boost); T.eq(kinds.LIST[3], storage)
	T.eq(kinds.APPLY[1], storage)
	T.eq(kinds.BY_ID.boost, boost); T.eq(kinds.BY_ID.storage, storage)
	for _, kind in ipairs(kinds.LIST) do
		for i in ipairs(kind.STEPS) do
			local s = f.strings[view.stepKey(i, kind)]
			T.truthy(s and s.ja and s.en, kind.ID .. " step " .. i)
		end
		for _, key in pairs(view.KEYS[kind.ID]) do T.truthy(f.strings[key], kind.ID .. ": " .. key) end
	end
	T.eq(kinds.any({ pollution = 0, boost = 0 }), false); T.eq(kinds.any({ storage = 1 }), true); T.eq(kinds.any(nil), false)
	-- an entry saved before the boost (pollution control's step only) still counts
	T.eq(kinds.steps({ [boost.PARAM_KEY] = 2 }).boost, 1)
end)

T.test("storage fitted in the engine's shape: live CargoTypeIds against the resource's names (world.cargoId)", function()
	local w = world2()
	w.industry(500, 400, 0, { storage = 1 })
	local live = world.live(500, w.gameTime)
	T.eq(type(live.all[1].cargo), "number", "the mock holds ids like the engine")
	local res = world.resource(FILE)
	T.eq(type(res.stocks[1].cargoType), "string")
	T.eq(res.stocks[1].id, live.all[1].id)
	T.eq(storage.fitted(res.stocks, live.all), true)
	w.industry(510, 410, 0)
	T.eq(storage.fitted(res.stocks, world.live(510, w.gameTime).all), false)
	-- without ids on one side a number never matches a name
	T.eq(storage.fitted({ { cargoType = C("dyes"), capacity = 300 } }, { { cargo = 7, capacity = 450 } }), false)
	T.eq(world.cargoId(5), 5)
end)

T.test("old save: a job without its kind is pollution control's; a known entry without steps counts", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		w.state.data = { core = {}, f = { industry_upgrades = { emissionFactors = {}, known = { ["400"] = { industry = 500, step = 0 } },
			jobs = { ["400"] = { step = 2, from = 0, seed = 4000, cost = 5, name = "e500", industry = 500 } } } }, v = { industry_upgrades = 1 } }
		updateAll(w)
		T.eq(#w.rebuilds, 1)
		T.eq(pollution.step(w.rebuilds[1].params), 2)
		T.eq(boost.step(w.rebuilds[1].params), 0, "every kind's param written")
		T.truthy(w.rebuilds[1].params[storage.PARAM_KEY] ~= nil)
		w.build()
		tick(); updateAll(w)
		T.eq(w.logsWith("rebuilt e500: pollution step 0 -> 2"), 1)
	end)
end)

T.test("input off with a step left: the remove button, and the request is taken", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { inputOff = true, boost = 1 })
		updateAll(w)
		local m = readAll(w, 500)
		local found
		for _, b in ipairs(view.buttons(m)) do if b.kind == "boost" then found = b end end
		T.truthy(found and found.step == 0 and found.enabled, "remove the boost")
		local bc = cardOf(m, "boost")
		local bp = bc.parts[#bc.parts]
		T.eq(bp[1].text, "Cannot be fitted to this industry: its input is switched off")
		T.eq(bp[2].t, "fitted"); T.eq(bp[2].text, "Output boost: Extra furnaces (level 1)", "group A's name")
		applyKind(w, 400, "boost", 0)
		T.eq(slice(w).jobs["400"].step, 0)
		applyKind(w, 400, "boost", 1)
		T.eq(w.logsWith("boost step 1: its input is off"), 1, "a step up still refused")
		T.eq(slice(w).jobs["400"].step, 0, "the waiting removal stays")
	end)
end)

T.test("storage on a raw industry: its vanilla booster's cargo stock grows with the output (D-20261126-27, replacing D-20261116-70); the booster rule untouched; a processing industry's inputs grow", function()
	local coal = result(coalConfig())
	local _, n = recipe.apply(coal, 2, storage)
	local sub = coal.subconstructions[2]
	T.eq(n, 2)
	T.eq(sub.stocks[1].cargoType, C("tools")); T.eq(sub.stocks[1].capacity, 200, "the tools booster's stock x2")
	T.eq(sub.stocks[2].capacity, 800, "coal x2")
	T.eq(sub.rules[2].boostFactor, 1); T.eq(sub.rules[2].input[1][1], 13, "the booster rule untouched")
	local chem = result(chemicalConfig())
	recipe.apply(chem, 2, storage)
	T.eq(chem.subconstructions[2].stocks[1].capacity, 1600, "the chemicals a works makes its goods from x2")
	-- a booster-only input and a shared one: both enlarged
	local both = { stocks = { { type = "INPUT_STOCK", cargoType = C("a"), capacity = 10 }, { type = "INPUT_STOCK", cargoType = C("b"), capacity = 10 },
		{ type = "OUTPUT_STOCK", cargoType = C("c"), capacity = 10 } },
		rules = { { input = { { 1, 0 } }, output = { [C("c")] = 1 }, capacity = 1 }, { input = { { 1, 2 } }, output = {}, capacity = 4, booster = true } } }
	local r = result(both)
	recipe.apply(r, 1, storage)
	local st = r.subconstructions[2].stocks
	T.eq(st[1].capacity, 15); T.eq(st[2].capacity, 15); T.eq(st[3].capacity, 15)
	-- boosterOnlyInputs still tells them apart (for its readers)
	local only = storage.boosterOnlyInputs(both.rules)
	T.eq(only[2], true); T.eq(only[1], nil)
	T.eq(next(storage.boosterOnlyInputs(nil)), nil)
	-- oursOnlyInputs: the positions our rules alone take; none without isOurs
	T.eq(next(storage.oursOnlyInputs(both.rules, nil)), nil)
	T.eq(next(storage.oursOnlyInputs(both.rules, recipe.isAnyOurs)), nil, "a vanilla booster is not ours")
	-- the coal mine still reads as fitted (its output is bigger)
	T.eq(storage.fitted(coalConfig().stocks, sub.stocks), true)
	-- storage off (no step): every stock as it was
	local plain = result(coalConfig())
	local _, n0, why = recipe.apply(plain, 0, storage)
	T.eq(n0, nil); T.eq(why, "no stocks")
	T.eq(plain.subconstructions[2].stocks[1].capacity, 100); T.eq(plain.subconstructions[2].stocks[2].capacity, 400)
end)

T.test("storage: the upkeep and the fitting cost as before D-20261126-27 (by the production capacity, not the stocks it now enlarges)", function()
	-- the amounts the code gave before the change (0229197)
	local before = {
		[320] = { [1] = { { 4053, 97272 }, { 8107, 194568 }, { 12160, 291840 } }, [2.5] = { { 10133, 243192 }, { 20267, 486408 }, { 30400, 729600 } } },
		[1600] = { [1] = { { 20267, 486408 }, { 40533, 972792 }, { 60800, 1459200 } }, [2.5] = { { 50667, 1216008 }, { 101333, 2431992 }, { 152000, 3648000 } } },
	}
	for cap, byIndex in pairs(before) do
		for idx, rows in pairs(byIndex) do
			for st, want in ipairs(rows) do
				T.near(storage.upkeep(st, idx, { capacity = cap }), want[1], 1e-6, cap .. " " .. idx .. " " .. st)
				T.near(storage.cost(st, idx, { capacity = cap }), want[2], 1e-6, cap .. " " .. idx .. " " .. st)
			end
		end
	end
	T.eq(storage.upkeep(0, 1, { capacity = 320 }), 0); T.eq(#storage.STEPS, 3); T.eq(storage.GATED, false)
	-- the capacity the money is read from (the production rules) is the same with storage built in
	local coal = result(coalConfig())
	local before = recipe.productionPerYear(coal.subconstructions[2].rules)
	recipe.apply(coal, 3, storage)
	T.eq(recipe.productionPerYear(coal.subconstructions[2].rules), before)
end)

T.test("bank review fixes: the boost's share counted in full (D-20261218-07), the industry's own capacity, merging, an id given to another industry", function()
	withClock(function()
		local w = world2()
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		-- the boost at level 3 (x2.0) and its level 4 out (1970), so the
		-- month saves for it (4 years: no cap reached)
		w.year = 1970
		w.industry(500, 400, 0, { boost = 3 })
		w.industry(510, 410, 0)
		updateAll(w)
		w.boost(500, false, false, true)
		T.near(boost.effect(3), 2.0, 1e-9)
		-- the capacity x2.0 shipped with the boost running: all of it
		-- counts, 2/12 a month (not divided by the factor any more)
		w.shipped[500] = { [C("dyes")] = cap * 2.0 }
		-- e510 built smaller (fields it could not place): its own rules, 60%
		w.rulesOf[510][1].capacity = w.rulesOf[510][1].capacity * 0.6
		T.near(world.capacity(510), cap * 0.6, 1e-6)
		w.shipped[510] = { [C("dyes")] = cap * 0.6 }
		w.gameTime = 100
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 2 / 12, 1e-9, "the boost's share counted, not divided by its factor")
		T.near(slice(w).bank["410"].years, 1 / 12, 1e-9, "full shipping of what it can make")
		-- the boost stopped: the shipment counts as it is, the same way
		w.boost(500, false, false, false)
		w.shipped[500] = { [C("dyes")] = cap * 0.665 }
		w.gameTime = 200
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 2 / 12 + 0.665 / 12, 1e-9)
	end)
	local bank = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
	-- the new construction saved already (a rebuild given up): added together, not lost
	local b = { ["1"] = { years = 2, seed = 11 }, ["9"] = { years = 0.1, seed = 11 } }
	bank.carry(b, { { construction = 9, seed = 11 } }, {})
	T.near(bank.years(b, 9), 2.1, 1e-9); T.eq(b["1"], nil)
	-- an id now another industry's (another seed): its bank does not stay there
	b = { ["5"] = { years = 1, seed = 55 }, ["6"] = { years = 1, seed = 66 } }
	bank.carry(b, { { construction = 5, seed = 77 }, { construction = 8, seed = 55 } }, {})
	T.eq(bank.years(b, 5), 0); T.eq(bank.years(b, 8), 1); T.eq(b["6"], nil)
	-- the card: saved rounded down, missing rounded up
	T.eq(view.years(0.4951), "0.49"); T.eq(view.years(0.0049, true), "0.01"); T.eq(view.years(0.5), "0.5"); T.eq(view.years(-1), "0")
end)

T.test("card: no 'not enough' line when there is no step up to take", function()
	local w = world2()
	w.year = 1905
	w.industry(500, 400, 0, { boost = 1 })
	local m = readAll(w, 500)
	-- the boost's level 2 comes in 1910: the bar is its need (1.5 years of
	-- 851.7, 1,278; D-20261218-07),
	-- nothing missing named; storage's level 1 is on offer but takes no
	-- trade volume (D-20261118-15)
	local gate = cardOf(m, "boost").parts[1][1]
	T.eq(gate.text, "0/1,278")
	T.eq(gate.short, nil, "level 2 comes in 1910")
	T.eq(texts(m):find("more to the required volume", 1, true), nil)
	local open
	for _, b in ipairs(view.buttons(m)) do if b.kind == "storage" and b.step == 1 then open = b.enabled end end
	T.eq(open, true, "storage's level 1 without any bank")
	-- part saved by an older save: shown as the month leaves it (nothing
	-- saved before level 2 is out, D-20261119-11), still nothing missing
	setBank(w, 400, 0.3)
	gate = cardOf(readAll(w, 500), "boost").parts[1][1]
	T.eq(gate.text, "0/1,278"); T.eq(gate.short, nil)
	-- in 1910 the boost's level 2 is offered: missing named once
	w.year = 1910
	m = readAll(w, 500)
	gate = cardOf(m, "boost").parts[1][1]
	T.eq(gate.text, "255/1,278"); T.eq(gate.short, "1,023 more to the required volume")
	local again = 0
	for _ in texts(m):gmatch("more to the required volume") do again = again + 1 end
	T.eq(again, 1, "in one place only")
end)

T.test("bank: the boost's cargo delivered into its input stocks is never saved (D-20261116-71 review)", function()
	withClock(function()
		local w = world2()
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		w.industry(500, 400, 0, { boost = 2 })
		updateAll(w)
		w.boost(500, false, false, true)
		-- a full year of the boost's planks delivered, the engine's
		-- delivered figure too; nothing of the works' own goods shipped
		w.shipped[500] = { [C("planks")] = cap }
		local delivered = 0
		api.engine.util.stock.getCargoTypeDeliveredPerYear = function() delivered = delivered + 1; return cap end
		api.engine.util.stock.getCargoDeliveredPerYear = function() delivered = delivered + 1; return cap end
		w.gameTime = 100
		tick(); updateAll(w)
		T.eq(slice(w).bank["400"], nil, "nothing saved")
		T.eq(delivered, 0, "deliveries are not read")
		-- the same month with its goods shipped: only those count (all of
		-- them, the boost's share too, D-20261218-07)
		w.shipped[500] = { [C("planks")] = cap, [C("dyes")] = cap * 0.5 * 1.66 }
		w.gameTime = 200
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0.83 / 12, 1e-9)
	end)
end)

T.test("bank: saved up to the next level's need at most (D-20261116-81), the boost's (storage left the bank, D-20261118-15); an older save cut once", function()
	local bankM = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
	T.eq(bankM.cap({ { step = 0, max = 3 }, { step = 0, max = 3 } }), 0.5)
	T.eq(bankM.cap({ { step = 2, max = 3 }, { step = 0, max = 3 } }), 2.5, "the larger need of the two")
	T.eq(bankM.cap({ { step = 3, max = 3 }, { step = 1, max = 3 } }), 1.5, "one at its top: the other still saves")
	T.eq(bankM.cap({ { step = 3, max = 3 }, { step = 3, max = 3 } }), 0, "both at the top: nothing saved")
	T.eq(bankM.cap(nil), 0)
	local b = { ["1"] = { years = 2 } }
	T.eq(bankM.clamp(b, 1, 0.5), 1.5); T.eq(b["1"].years, 0.5)
	T.eq(bankM.clamp(b, 1, 0.5), 0); T.eq(bankM.clamp(b, 9, 0.5), 0, "no entry")
	withClock(function()
		local w = world2()
		w.year = 1960
		w.industry(500, 400, 0)
		updateAll(w)
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		w.shipped[500] = { [C("dyes")] = cap }
		-- a full year of full shipping: stops at 0.5
		for m = 1, 12 do w.gameTime = m * 100; tick(); updateAll(w) end
		T.near(slice(w).bank["400"].years, 0.5, 1e-9, "not over the first level's need")
		applyKind(w, 400, "boost", 1)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0, 1e-9, "spent: the next is saved from 0")
		-- boost 1 -> 2 needs 1.5 (D-20261218-07): the cap is 1.5 (storage needs none)
		for m = 13, 40 do w.gameTime = m * 100; tick(); updateAll(w) end
		T.near(slice(w).bank["400"].years, 1.5, 1e-9, "the boost's next need")
		-- an older save with more: cut at the next month, said once
		setBank(w, 400, 4, 4000)
		w.gameTime = 4100; tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 1.5, 1e-9)
		T.eq(w.logsWith("trade volume of e500 (construction 400) cut to 1.50 years (2.50 over"), 1)
		-- the month summary counts the bank after the cut, not the old 4
		T.near(slice(w).month_summary.v.bank_years, 1.5, 1e-9)
		w.gameTime = 4200; tick(); updateAll(w)
		T.eq(w.logsWith("cut to"), 1, "once")
	end)
end)

T.test("older saves (D-20261118-15): storage fitted and a bank from before; a storage rebuild requested before, still at no cost", function()
	withClock(function()
		local w = world2()
		w.year = 2030
		-- the boost at its top and storage at 1: the bank used to save up
		-- to storage's level 2 (1 year); now nothing is to be saved
		w.industry(500, 400, 0, { boost = 7, storage = 1 })
		w.industry(510, 410, 0)
		updateAll(w)
		setBank(w, 400, 1, 4000)
		w.gameTime = 100; tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0, 1e-9, "cut to the boost's (none left to take)")
		T.eq(w.logsWith("trade volume of e500 (construction 400) cut to 0.00 years (1.00 over what the next level needs, an older save)"), 1)
		-- the fitted level stays; the card: no bar, storage's next level open
		local m = readAll(w, 500)
		T.eq(#blocksOf(m, "boost", "gate"), 0); T.eq(#blocksOf(m, "storage", "gate"), 0)
		local fitted = blocksOf(m, "storage", "fitted")[1]
		T.eq(fitted.text, "Storage: Bigger stores (level 1)")
		local it = blocksOf(m, "storage", "buy")[1].items[1]
		T.eq(it.button.step, 2); T.eq(it.button.enabled, true)
		T.eq(it.button.label, "Install for " .. view.money(storage.cost(2, 1, CHEM)))
		-- a storage rebuild queued by an older version (its cost 0 then,
		-- the bank to be spent at the rebuild): built as it was asked,
		-- nothing billed or spent
		setBank(w, 410, 0.5, 4100)
		-- the job as the older version wrote it (cost 0, the bank to spend)
		slice(w).jobs["410"] = { kind = "storage", step = 1, from = 0, seed = 4100, cost = 0, name = "e510", industry = 510 }
		local booked = #w.journal
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(w.logsWith("rebuilt e510: storage step 0 -> 1"), 1)
		T.eq(w.logsWith("years of shipping spent"), 0)
		T.eq(#w.journal, booked, "no fitting billed")
		T.near(slice(w).bank["410"].years, 0.5, 1e-9, "the bank kept for the boost")
	end)
end)

T.test("bank (D-20261119-11): nothing saved while the next level is not out; it starts in that year; the top level saves nothing", function()
	local bankM = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
	-- the cap as saveUp asks it: the max cut to the year's levels
	T.eq(bankM.cap({ { step = 1, max = boost.unlocked(1905) } }), 0, "1905: level 2 not out")
	T.eq(bankM.cap({ { step = 0, max = boost.unlocked(1905) } }), 0.5, "level 1 is out")
	T.eq(bankM.cap({ { step = 1, max = boost.unlocked(1910) } }), 1.5)
	T.eq(bankM.cap({ { step = 6, max = boost.unlocked(2029) } }), 0)
	T.eq(bankM.cap({ { step = 6, max = boost.unlocked(2030) } }), 21, "the 7th from 2030")
	T.eq(bankM.cap({ { step = 7, max = boost.unlocked(2030) } }), 0, "at the top")
	withClock(function()
		local w = world2()
		w.year = 1905
		w.industry(500, 400, 0, { boost = 1 })
		w.industry(510, 410, 0)
		updateAll(w)
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		w.shipped[500] = { [C("dyes")] = cap }
		w.shipped[510] = { [C("dyes")] = cap }
		for m = 1, 12 do w.gameTime = m * 100; tick(); updateAll(w) end
		T.eq(bankM.years(slice(w).bank, 400), 0, "level 2 comes in 1910: nothing saved")
		T.near(slice(w).bank["410"].years, 0.5, 1e-9, "level 1 is out: saved up to its need")
		T.eq(w.logsWith("cut to"), 0, "nothing to cut: it never saved")
		-- 1910: level 2 is out, the bank fills from that month on
		w.year = 1910
		w.gameTime = 1300; tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 1 / 12, 1e-9, "a month of full shipping")
		for m = 14, 30 do w.gameTime = m * 100; tick(); updateAll(w) end
		T.near(slice(w).bank["400"].years, 1.5, 1e-9, "up to level 2's need (1.5 years)")
		T.eq(w.logsWith("cut to"), 0)
		-- the year not readable: no limit and no cut (an old bank is not
		-- thrown away on a failed read)
		w.year = nil
		setBank(w, 410, 0.5, 4100)
		w.gameTime = 3100; tick(); updateAll(w)
		T.near(slice(w).bank["410"].years, 0.5, 1e-9)
		T.eq(w.logsWith("cut to"), 0)
	end)
	-- the 6th level fitted: saves for the 7th only from 2030; the 7th saves nothing
	withClock(function()
		local w = world2()
		w.year = 2020
		w.industry(500, 400, 0, { boost = 6 })
		w.industry(510, 410, 0, { boost = 7 })
		updateAll(w)
		local cap = recipe.productionPerYear(chemicalConfig().rules)
		w.shipped[500] = { [C("dyes")] = cap }
		w.shipped[510] = { [C("dyes")] = cap }
		w.gameTime = 100; tick(); updateAll(w)
		T.eq(bankM.years(slice(w).bank, 400), 0)
		w.year = 2030
		w.gameTime = 200; tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 1 / 12, 1e-9, "2030: the 7th is out")
		T.eq(bankM.years(slice(w).bank, 410), 0, "the top level: nothing to save for")
	end)
end)

T.test("older saves (D-20261119-11): a bank saved before the next level came is cut once, said in the log; a level of an earlier year keeps its need", function()
	withClock(function()
		local w = world2()
		w.year = 1905
		w.industry(500, 400, 0, { boost = 1 })
		w.industry(510, 410, 0)
		w.industry(520, 420, 0, { boost = 2 })
		updateAll(w)
		-- saved full by the version before: level 2's need at level 1, and
		-- level 1's at none (level 1 is out: kept)
		setBank(w, 400, 1, 4000)
		setBank(w, 410, 0.5, 4100)
		setBank(w, 420, 1.5, 4200)
		w.gameTime = 100; tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0, 1e-9, "cut: level 2 not out before 1910")
		T.eq(w.logsWith("trade volume of e500 (construction 400) cut to 0.00 years (1.00 over, the next level not out before 1910, an older save)"), 1)
		T.near(slice(w).bank["410"].years, 0.5, 1e-9, "level 1 is out: kept")
		-- a level past the year's (a save from a game with other years):
		-- level 3 is not out either
		T.near(slice(w).bank["420"].years, 0, 1e-9)
		T.eq(w.logsWith("(construction 420) cut to 0.00 years (1.50 over, the next level not out before 1920, an older save)"), 1)
		w.gameTime = 200; tick(); updateAll(w)
		T.eq(w.logsWith("cut to"), 2, "once each")
		-- level 2 asked for anyway: refused for its year, not for the bank
		applyKind(w, 400, "boost", 2)
		T.eq(w.logsWith("request ignored: construction 400 boost step 2: step 2 not available before 1910"), 1)
		-- the month summary counts the bank after the cut
		T.near(slice(w).month_summary.v.bank_years, 0.5, 1e-9)
	end)
	-- a level down whose next level is not out (1915: 3 -> 2, level 3
	-- from 1920, D-20261120-26; a level 3 from a game of other years): cut to 0 with the
	-- rebuild
	withClock(function()
		local w = world2()
		w.year = 1915
		w.industry(500, 400, 0, { boost = 3 })
		updateAll(w)
		setBank(w, 400, 0.5, 4000)
		applyKind(w, 400, "boost", 2)
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.near(slice(w).bank["400"].years, 0, 1e-9)
		T.eq(w.logsWith("trade volume cut to 0.00 years with the level down (0.50 over)"), 1)
	end)
	-- before 1900: none fitted, level 1 not out, nothing saved
	withClock(function()
		local w = world2()
		w.year = 1890
		w.industry(500, 400, 0)
		updateAll(w)
		w.shipped[500] = { [C("dyes")] = recipe.productionPerYear(chemicalConfig().rules) }
		for m = 1, 3 do w.gameTime = m * 100; tick(); updateAll(w) end
		local bankM = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
		T.eq(bankM.years(slice(w).bank, 400), 0)
	end)
end)

T.test("card (D-20261119-11): before the next level is out, the bar at what is saved against its need and a grey line from when it saves; gone once it is out", function()
	local w = world2()
	w.year = 1905
	w.industry(500, 400, 0, { boost = 1 })
	local m = readAll(w, 500)
	local gate = cardOf(m, "boost").parts[1][1]
	T.eq(gate.t, "gate")
	T.eq(gate.text, "0/1,278", "level 2's need: 1.5 years of 851.7")
	T.eq(gate.value, 0)
	T.eq(gate.short, nil, "no level up offered: no \"more to\" line")
	T.eq(gate.later, "Trade volume builds up from 1910, when the next level comes out.")
	local texts = view.texts(m)
	T.truthy(texts:find("Next upgrade level: [^\n]+ %(from 1910%)"), texts)
	T.eq(#blocksOf(m, "boost", "buy"), 0, "nothing to buy")
	-- out: no grey line, the shortfall again
	w.year = 1910
	local g2 = cardOf(readAll(w, 500), "boost").parts[1][1]
	T.eq(g2.later, nil); T.eq(g2.short, "1,278 more to the required volume")
	-- an older save's bank not cut yet (the cut is at the month): the bar
	-- shows what the month leaves, not full beside the grey line
	w.year = 1905
	setBank(w, 400, 1)
	local g3 = cardOf(readAll(w, 500), "boost").parts[1][1]
	T.eq(g3.text, "0/1,278"); T.eq(g3.value, 0); T.truthy(g3.later)
	T.near(slice(w).bank["400"].years, 1, 1e-9, "display only")
	w.year = 1910
	T.eq(cardOf(readAll(w, 500), "boost").parts[1][1].text, "851/1,278", "out: the bank as it is")
	-- none fitted before 1900: level 1's year
	w.year = 1890
	w.industry(510, 410, 0)
	local m3 = readAll(w, 510)
	T.eq(cardOf(m3, "boost").parts[1][1].later, "Trade volume builds up from 1900, when the next level comes out.")
	T.truthy(view.texts(m3):find("The output boost can be fitted from 1900.", 1, true))
	-- the top level: no bar, no line
	w.year = 2040
	w.industry(520, 420, 0, { boost = 7 })
	T.eq(#blocksOf(readAll(w, 520), "boost", "gate"), 0)
	-- the widget: the line under the bar, grey as a note, not a warning
	local b = recorder()
	local cards = cardsOf(b, { cards = { { id = "boost", title = "B", howLink = "How", how = {}, parts = { {
		{ t = "gate", label = "L", value = 0, text = "0/852", later = "from 1910" } } } } } }, {}, partRecorders(b))
	local ch = cards[1].children[1].layout.children[1].children
	T.eq(#ch, 3)
	T.eq(ch[3].text, "from 1910"); T.eq(ch[3].meta.class, "font-scale-annotation, aom-note, aom-upg-wrap")
	-- the Japanese line
	T.eq(view.fill(view.STRINGS.gate_from.ja, 1910), "次のレベルが出る1910年から、取引量がたまります。")
	T.truthy(view.STRINGS.gate_how.ja:find("次のレベルが出る年までは、たまりません", 1, true))
end)

T.test("upkeep (D-20261116-74): the coal mine and the saw mill as in the table, in proportion to capacity and pollution", function()
	local coal = { capacity = recipe.productionPerYear(coalConfig().rules), pollution = 250 }
	-- saw_mill.con: logs 1 -> planks 3, 365 cycles a year
	local sawRules = { { input = { { 1 } }, output = { [C("planks")] = 3 }, capacity = 365 } }
	local saw = { capacity = recipe.productionPerYear(sawRules), pollution = 250 }
	T.eq(saw.capacity, 1095)
	T.eq(coal.capacity, 320)
	T.near(pollution.PER_CAPACITY_MONTH, 0.4 * 3.8 * 2000 / 12, 1e-9)
	-- the table's k = 0.4, 2 km column (unrounded)
	-- (the boost's levels of D-20261210-12: x boost 0.33 / 0.66 / 1.00 .. 4)
	T.eq(boost.upkeep(1, 1, coal), 26752); T.eq(boost.upkeep(2, 1, coal), 53504); T.eq(boost.upkeep(3, 1, coal), 81067)
	T.eq(boost.upkeep(7, 1, coal), 324267)
	T.eq(boost.upkeep(1, 1, saw), 91542); T.eq(boost.upkeep(2, 1, saw), 183084); T.eq(boost.upkeep(3, 1, saw), 277400)
	-- storage ~ 12.7 x capacity x step (the table rounds to 500: 4,000 / 8,000 / 12,000 and 14,000 / 27,500 / 41,500)
	T.eq(storage.upkeep(1, 1, coal), 4053); T.eq(storage.upkeep(3, 1, coal), 12160)
	T.eq(storage.upkeep(1, 1, saw), 13870); T.eq(storage.upkeep(3, 1, saw), 41610)
	-- storage's fitting: two years of the level's upkeep (D-20261118-15)
	T.eq(storage.cost(1, 1, coal), 4053 * 24); T.eq(storage.cost(3, 1, saw), 41610 * 24)
	T.eq(storage.cost(1, 2, coal), storage.upkeep(1, 2, coal) * 24, "x the price index through the upkeep")
	-- fitting in proportion to the capacity (the coal mine's are the steps' costs)
	T.eq(boost.cost(1, 1, coal), 300000); T.eq(boost.cost(3, 1, coal), 600000)
	T.eq(boost.cost(1, 1, saw), 1026563)
	-- x the price index
	T.eq(boost.upkeep(1, 2, coal), 53504)
	-- proportional: twice the capacity, twice the money
	local twice = { capacity = 640, pollution = 250 }
	T.near(boost.upkeep(2, 1, twice), 2 * boost.upkeep(2, 1, coal), 1, "rounded to the unit")
	T.near(storage.upkeep(2, 1, twice), 2 * storage.upkeep(2, 1, coal), 1, "rounded to the unit")
	T.near(boost.cost(2, 1, twice), 2 * boost.cost(2, 1, coal), 1, "rounded to the unit")
	-- pollution control: the earlier amounts at pollution 250, more the more the works pollutes
	for i, s in ipairs(pollution.STEPS) do
		T.eq(pollution.upkeep(i, 1, coal), s.upkeep, "step " .. i .. " at 250")
		T.eq(pollution.upkeep(i, 1, { pollution = 500 }), 2 * s.upkeep)
		T.truthy(pollution.upkeep(i, 1, { pollution = 355 }) > pollution.upkeep(i, 1, { pollution = 220 }))
	end
	T.near(pollution.unitPrice(1), 800, 1e-9); T.near(pollution.unitPrice(6), 960000 / 220, 1e-9)
	-- no facts (or bad ones): the reference industry
	T.eq(boost.upkeep(1, 1), 26752); T.eq(boost.upkeep(1, 1, { capacity = 0 / 0 }), 26752); T.eq(pollution.upkeep(1, 1, { pollution = -1 }), 5000)
end)

T.test("upkeep in the game: the industry's own capacity (built rules) and its pollution reach the card and the bill", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0, { boost = 1, storage = 1 })
		w.boost(500, false, false, true)
		w.rulesOf[500][1].capacity = w.rulesOf[500][1].capacity / 2
		local half = { capacity = CHEM.capacity / 2, pollution = 250 }
		local t = texts(readAll(w, 500))
		T.truthy(t:find("\n" .. view.money(12 * boost.upkeep(1, 1, half)) .. "/year\n", 1, true), t)
		updateAll(w)
		w.boost(500, false, false, true)
		w.rulesOf[500][1].capacity = w.rulesOf[500][1].capacity / 2
		w.gameTime = 100
		tick(); updateAll(w)
		T.eq(w.journal[1], -(boost.upkeep(1, 1, half) + storage.upkeep(1, 1, half)))
		-- the boost's lifted pollution is not added: the resource's producing value (250)
		w.industry(510, 410, 2)
		w.boost(510, true, false, false)
		T.truthy(texts(readAll(w, 510)):find("\n$120,000/year\n", 1, true))
	end)
end)

T.test("upkeep: a raw industry's fields are part of its pollution - the more fields, the dearer pollution control", function()
	withClock(function()
		local w = world2()
		local FARM = "industries/farm/farm.con"
		w.industry(500, 400, 1, { fileName = FARM, level = 20 })
		w.industry(510, 410, 1, { fileName = FARM, level = 10 })
		w.industry(520, 420, 1, { fileName = FARM })
		T.eq(world.fields(500), 20); T.eq(world.fields(520), 0, "no level: no fields"); T.eq(world.fields(9999), 0)
		local function upkeepOf(ind) return texts(readAll(w, ind)):match("\n(%$[%d,]+)/year\n") end
		-- 250 + 3 x 20 = 310 (vanilla's farm while producing), 280, 250
		T.eq(upkeepOf(500), view.money(12 * pollution.upkeep(1, 1, { pollution = 310 })))
		T.eq(upkeepOf(510), view.money(12 * pollution.upkeep(1, 1, { pollution = 280 })))
		T.eq(upkeepOf(520), view.money(12 * pollution.upkeep(1, 1, { pollution = 250 })))
		T.truthy(pollution.upkeep(1, 1, { pollution = 310 }) > pollution.upkeep(1, 1, { pollution = 280 }))
		-- a works without fields: its level does not count
		w.industry(530, 430, 1, { level = 5 })
		T.eq(upkeepOf(530), "$60,000")
		-- the bill too
		updateAll(w)
		w.gameTime = 100
		tick(); updateAll(w)
		T.eq(w.journal[1], -(pollution.upkeep(1, 1, { pollution = 310 }) + pollution.upkeep(1, 1, { pollution = 280 })
			+ pollution.upkeep(1, 1, { pollution = 250 }) + 5000))
	end)
end)

T.test("strings: the gate reads as trade volume, upgrades go by level (no 貯金 / 段)", function()
	local S = view.STRINGS
	T.eq(S.gate_label.ja, "必要取引量"); T.eq(S.gate_shared, nil, "the bank is the boost's alone (D-20261118-15)")
	T.eq(view.fill(S.gate_years.ja, "1.25", "2"), "1.25/2年分")
	T.eq(view.fill(S.gate_short.ja, "0.5"), "必要取引量まであと 0.5年分")
	T.eq(view.fill(S.gate_short_n.ja, "43"), "必要取引量まであと 43")
	T.truthy(S.gate_how.ja:find("取引量（増産のレベル）", 1, true))
	-- nothing says the boost and storage share it any more (D-20261118-15)
	for k, v in pairs(S) do
		T.eq(v.ja:find("共通", 1, true), nil, k); T.eq(v.en:find("shared", 1, true), nil, k)
		T.eq(v.ja:find("維持費だけ", 1, true), nil, k); T.eq(v.en:find("upkeep only", 1, true), nil, k)
	end
	T.eq(view.fill(S.gate_years.en, "1.25", "2"), "1.25/2 years")
	T.eq(view.fill(S.level.ja, "機械化", 2), "機械化（レベル2）")
	T.eq(view.fill(S.fitted_kind.ja, S.boost_label.ja, "機械化（レベル2）"), "増産　機械化（レベル2）")
	T.eq(S.pollution_none.ja, "設置中の対策: なし"); T.eq(S.boost_none.ja, "増産: なし"); T.eq(S.storage_none.ja, "在庫の増強: なし")
	T.eq(S.buy.ja, "購入できるアップグレード")
	T.eq(view.fill(S.short_cargo.ja, "ガラス"), "ガラスが届いていないため、効いていません。")
	T.eq(view.fill(S.storage_install.ja, view.money(52680)), "$52,680 で導入")
	T.eq(view.fill(S.install.ja, view.money(100000)), "$100,000 で導入")
	-- "導入" in every scene (first, level up, newer technology), never 建て替え (decided 2026-11-18)
	for _, k in ipairs({ "install", "boost_install", "storage_install" }) do
		T.eq(S[k].ja, "{1} で導入", k); T.eq(S[k].en, "Install for {1}", k)
	end
	-- pollution control by level too (D-20261201-11): no "(1950-)" key, no
	-- newest-only heading
	T.eq(view.fill(S.level.ja, "電気集塵機", 3), "電気集塵機（レベル3）")
	T.eq(S.tech, nil); T.eq(S.buy_latest, nil)
	T.truthy(S.gate_how.ja:find("必要取引量", 1, true))
	-- the card does not say "vanilla" to the player (it reads as the same thing twice)
	for _, k in ipairs({ "short_cargo", "idle", "how", "boost_how" }) do
		T.eq(S[k].ja:find("バニラのまま", 1, true), nil, k); T.eq(S[k].ja:find("バニラの公害に戻る", 1, true), nil, k)
		T.eq(S[k].ja:find("バニラの生産に戻る", 1, true), nil, k); T.eq(S[k].en:find("back to vanilla", 1, true), nil, k)
	end
	T.truthy(S.how.ja:find("対策のない状態に戻るだけ", 1, true))
	T.eq(view.fill(S.boost_tip_pollution.ja, "生産速度増加", "1.75"), "生産速度増加（公害 ×1.75）")
	for k, s in pairs(S) do
		T.eq(s.ja:find("貯金", 1, true), nil, k)
		T.eq(s.ja:find("段", 1, true), nil, k)
		T.eq(s.en:find("Shipping saved", 1, true), nil, k)
		T.eq(s.en:find("%f[%a]steps?%f[%A]"), nil, k)
	end
end)

T.test("strings: upkeep shown a year at a time, as vanilla's $x/year (still billed monthly)", function()
	local S = view.STRINGS
	T.eq(view.yearly(10000), 120000); T.eq(view.yearly(nil), 0)
	-- flows are a year everywhere in the game: no "(a year)" on the cargo
	-- (icon and number, the yearly amount's name in the tooltip)
	for k, s in pairs(S) do T.eq(s.ja:find("年に", 1, true), nil, k) end
	T.eq(S.annual_tip.ja, "年間最大消費量")
	T.eq(view.fill(S.upkeep.ja, view.money(view.yearly(10000))), "$120,000/年")
	T.eq(view.fill(S.upkeep.en, view.money(view.yearly(10000))), "$120,000/year")
	for k, s in pairs(S) do
		T.eq(s.ja:find("月 {", 1, true), nil, k)
		T.eq(s.en:find("} a month", 1, true), nil, k)
	end
end)

T.test("bank: the card shows at most the section's need; a level down cuts with the rebuild, logged apart from older saves", function()
	local w = world2()
	w.industry(500, 400, 0, { boost = 2 })
	setBank(w, 400, 3)
	local m = readAll(w, 500)
	-- one bar, against the larger need (the boost's level 3: 2.5 years, D-20261218-07)
	T.eq(cardOf(m, "boost").parts[1][1].text, "2,129/2,129")
	local ok = false
	for _, b in ipairs(view.buttons(m)) do if b.kind == "storage" and b.step == 1 and b.enabled then ok = true end end
	T.truthy(ok, "storage 1 can be taken")
	T.near(slice(w).bank["400"].years, 3, 1e-9, "display only")
	withClock(function()
		local w2 = world2()
		-- level 4 out (1970): the boost at 3 saves for it (D-20261119-11)
		w2.year = 1970
		w2.industry(500, 400, 0, { boost = 3, storage = 2 })
		updateAll(w2)
		setBank(w2, 400, 4)
		-- storage's level down spends nor cuts nothing (no gate, D-20261118-15)
		applyKind(w2, 400, "storage", 1)
		tick(); updateAll(w2)
		w2.build()
		tick(); updateAll(w2)
		T.eq(w2.logsWith("rebuilt e500: storage step 2 -> 1"), 1)
		T.near(slice(w2).bank["400"].years, 4, 1e-9, "the boost's level 4 needs 4 years")
		T.eq(w2.logsWith("trade volume cut"), 0)
		applyKind(w2, 400, "boost", 2)
		tick(); updateAll(w2)
		w2.build()
		tick(); updateAll(w2)
		T.near(slice(w2).bank["400"].years, 2.5, 1e-9, "the boost at 2: the cap is its level 3's 2.5")
		T.eq(w2.logsWith("trade volume cut to 2.50 years with the level down (1.50 over)"), 1)
		T.eq(w2.logsWith("an older save"), 0)
	end)
end)

T.test("card: the trade volume shown as items (years x capacity), years when the capacity cannot be read", function()
	local S = view.STRINGS
	local tr = function(k) return S[k] and S[k].ja or k end
	local function gate(g, open)
		local d = { status = "ok", construction = 1, sections = { { kind = "boost", status = "ok", step = 0, gate = g,
			options = { { step = 1, cost = 0, upkeep = 0, open = open or false } } } } }
		return cardOf(view.model(d, tr), "boost").parts[1][1]
	end
	local b = gate({ ok = false, have = 0, need = 0.5, capacity = 4000 })
	T.eq(b.text, "0/2,000"); T.eq(b.value, 0)
	b = gate({ ok = false, have = 0.3, need = 0.5, capacity = 4000 })
	T.eq(b.text, "1,200/2,000"); T.near(b.value, 0.6, 1e-9)
	T.eq(b.short, "必要取引量まであと 800")
	-- just short of the need never shows as much
	b = gate({ ok = false, have = 0.49999, need = 0.5, capacity = 4000 })
	T.eq(b.text, "1,999/2,000")
	-- more saved than the need (the other kind's): the need, full
	b = gate({ ok = true, have = 2, need = 0.5, capacity = 4000 }, true)
	T.eq(b.text, "2,000/2,000"); T.eq(b.value, 1); T.eq(b.short, nil)
	for _, cap in ipairs({ false, 0, 0 / 0 }) do
		b = gate({ ok = false, have = 0.3, need = 0.5, capacity = cap or nil })
		T.eq(b.text, "0.3/0.5年分")
		T.eq(b.short, "必要取引量まであと 0.2年分")
	end
	-- odd gates: nothing raises, a need of 0 is a full bar
	b = gate({ ok = true, have = 0, need = 0, capacity = 4000 }, true)
	T.eq(b.value, 1)
	b = gate({}, true)
	T.eq(b.t, "gate")
	T.eq(view.volume(0.3, 4000), "1,200"); T.eq(view.volume(0.3, nil), nil)
end)

T.test("card: money short - the fitting greyed, the shortfall in its tooltip (no warning line); the request refused in the game script", function()
	local w = world2()
	w.year = 2010
	-- level 5 fitted: the sixth is the level up (one at a time, D-20261201-11)
	w.industry(500, 400, 5)
	local cost = pollution.cost(6, 1, { pollution = 250 })
	api.engine.util.finance = { getPlayersBalance = function() return w.money end }
	local function buyItem(m)
		return blocksOf(m, "pollution", "buy")[1].items[1]
	end
	-- in debt, as in the game: greyed, the shortfall in its tooltip
	w.money = -789871521
	local m = readAll(w, 500)
	local it = buyItem(m)
	T.eq(it.button.enabled, false)
	T.eq(it.button.tip, "Not enough money (" .. view.money(cost + 789871521) .. " short)")
	T.eq(it.poor, nil, "no line of its own")
	T.eq(view.fill(view.STRINGS.poor.ja, "$5"), "所持金が足りません（$5 不足）")
	-- exactly the cost: enough
	w.money = cost
	it = buyItem(readAll(w, 500))
	T.eq(it.button.enabled, true); T.eq(it.button.tip, nil)
	-- no limit (nil) or unreadable: not held back here
	w.money = nil
	T.eq(buyItem(readAll(w, 500)).button.enabled, true)
	api.engine.util.finance = { getPlayersBalance = function() error("no finance") end }
	T.eq(buyItem(readAll(w, 500)).button.enabled, true, "unreadable")
	-- the finance util failing: the player's account component instead
	w.add(99, "ACCOUNT", { balance = -1 })
	T.eq(buyItem(readAll(w, 500)).button.enabled, false, "the account's balance")
	w.components[99] = nil
	-- a level down or removing is never short; storage has a fitting cost
	-- now (D-20261118-15), greyed with the shortfall like the others
	api.engine.util.finance = { getPlayersBalance = function() return -1 end }
	w.industry(510, 410, 0, { boost = 2 })
	setBank(w, 410, 3)
	m = readAll(w, 510)
	local seen = 0
	for _, b in ipairs(view.buttons(m)) do
		if b.step == 0 or (b.kind == "boost" and b.step == 1) then T.eq(b.enabled, true, b.kind .. ":" .. b.step) end
		if b.kind == "boost" and b.step == 3 then T.eq(b.enabled, false, "the boost costs money") end
		if b.kind == "storage" and b.step == 1 then
			seen = seen + 1
			T.eq(b.enabled, false, "storage costs money too")
			T.eq(b.tip, "Not enough money (" .. view.money(storage.cost(1, 1, CHEM) + 1) .. " short)")
		end
	end
	T.eq(seen, 1)
	-- the request from a stale card: refused, logged, no job
	withClock(function()
		local w2 = world2()
		w2.year = 2010
		w2.industry(500, 400, 5)
		api.engine.util.finance = { getPlayersBalance = function() return 100 end }
		applyKind(w2, 400, "pollution", 6)
		T.eq(slice(w2) and slice(w2).jobs and slice(w2).jobs["400"], nil, "no rebuild queued")
		T.eq(w2.logsWith("not enough money (balance $100"), 1)
		api.engine.util.finance = { getPlayersBalance = function() return cost end }
		applyKind(w2, 400, "pollution", 6)
		T.eq(slice(w2).jobs["400"].step, 6, "with the money: queued")
		-- storage too has a fitting cost now (D-20261118-15): refused short of it
		w2.industry(520, 420, 0)
		local sc = storage.cost(1, 1, CHEM)
		api.engine.util.finance = { getPlayersBalance = function() return sc - 1 end }
		applyKind(w2, 420, "storage", 1)
		T.eq(slice(w2).jobs["420"], nil, "storage: no rebuild queued")
		T.eq(w2.logsWith("storage step 1: not enough money"), 1)
		api.engine.util.finance = { getPlayersBalance = function() return sc end }
		applyKind(w2, 420, "storage", 1)
		T.eq(slice(w2).jobs["420"].cost, sc, "with the money: queued at upkeep x 24")
	end)
	-- a rebuild waiting and the money short: both reasons, one a line
	withClock(function()
		local w3 = world2()
		w3.year = 2010
		w3.industry(500, 400, 5, { storage = 1 })
		api.engine.util.finance = { getPlayersBalance = function() return 10 end }
		applyKind(w3, 400, "storage", 0)
		local m3 = readAll(w3, 500)
		local it3 = blocksOf(m3, "pollution", "buy")[1].items[1]
		T.eq(it3.button.enabled, false)
		T.eq(it3.button.tip, "- The industry is being rebuilt\n- Not enough money (" .. view.money(cost - 10) .. " short)")
		-- remove: greyed for the rebuild alone, that in its tooltip
		for _, x in ipairs(view.buttons(m3)) do
			if x.step == 0 then T.eq(x.enabled, false); T.eq(x.tip, "The industry is being rebuilt") end
		end
	end)
	-- the widget: the reasons on the greyed button, no warning line
	local b = recorder()
	local model = { cards = { { id = "pollution", title = "P", howLink = "How", how = {}, parts = { { { t = "buy", heading = "Buy", items = { { name = "n",
		effect = { icons = { "i" }, label = "-85%", tip = "t" }, needs = {}, upkeep = { text = "$1/year", tip = "Upkeep" },
		button = { label = "go", kind = "pollution", step = 6, construction = 4, enabled = false, primary = true, tip = "・a\n・b" } } } } } } } } }
	local area = cardsOf(b, model, {})[1].children[1].layout.children[1].layout.children
	T.eq(area[#area].w, "Button"); T.eq(area[#area].meta.enabled, true, "enabled for its tooltip"); T.eq(area[#area].meta.tooltip, "・a\n・b")
	T.truthy(tostring(area[#area].meta.class):find("disabled", 1, true), "greyed by the class disabled")
	for _, n in ipairs(findAll(area, "TextView")) do T.eq(tostring(n.meta and n.meta.class):find("warning", 1, true), nil, n.text) end
	api.engine.util.finance = nil
end)

T.test("card: a cargo no industry on the map makes - greyed, why in the tooltip, every reason listed; counted again; the request refused; storage never held back", function()
	local w = world2()
	w.year = 2010
	-- level 2 fitted: the level up (one at a time, D-20261201-11) is the
	-- third, which adds slot 2
	w.industry(500, 400, 2)
	local function buyBtn(m, kind)
		for _, bl in ipairs(blocksOf(m, kind, "buy")) do
			for _, it in ipairs(bl.items) do if it.button.kind == kind then return it.button end end
		end
	end
	-- the third level's new slot chooses what the map makes (U2): a slot
	-- none of whose candidates is made asks its first free one, greyed.
	-- Slot 2 none made: glass (the chemical plant's own chemicals passed
	-- over); slot 1 takes cement then (sand and clay are slot 2's and 3's)
	local function unmakeSlot(k)
		for _, c in ipairs(pollution.TABLES.processing[k].candidates) do w.makerOut[c] = nil end
	end
	unmakeSlot(2)
	-- (each readAll is a fresh GUI state: counted anew)
	local m = readAll(w, 500)
	local b = buyBtn(m, "pollution")
	T.eq(b.enabled, false); T.eq(b.tip, "No industry on the map makes N:glass yet")
	-- a later slot unmade too: not this level's (one level adds one slot
	-- at most)
	unmakeSlot(3)
	b = buyBtn(readAll(w, 500), "pollution")
	T.eq(b.tip, "No industry on the map makes N:glass yet")
	-- the first slot's cargo unmade as well (the level up asks it too): two
	-- missing, named together in one reason; with the money short, both
	-- reasons, one a line
	local saved = {}
	for _, c in ipairs(pollution.TABLES.processing[1].candidates) do saved[c] = w.makerOut[c] end
	unmakeSlot(1)
	b = buyBtn(readAll(w, 500), "pollution")
	-- (slot 1 none made: its first free candidate, logs)
	local two = "N:logs, N:glass"
	T.eq(b.tip, "No industry on the map makes " .. two .. " yet")
	api.engine.util.finance = { getPlayersBalance = function() return 0 end }
	b = buyBtn(readAll(w, 500), "pollution")
	T.eq(b.tip, "- Not enough money (" .. view.money(pollution.cost(3, 1, { pollution = 250 })) .. " short)\n- No industry on the map makes " .. two .. " yet")
	api.engine.util.finance = nil
	for c, v in pairs(saved) do w.makerOut[c] = v end
	-- one GUI state: the count kept 30 s of application time, whatever
	-- card reads it; by 15 reads where the time cannot be read
	do
		w.industry(520, 420, 2)
		local savedGui = api.gui
		api.util.getApplicationTime = function() return w.app end
		w.app = 100
		local g = T.worker(ALL, w, { modules = MODULES })
		local function rd(ind) return g.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind }) end
		T.eq(buyBtn(rd(500), "pollution").enabled, false)
		w.makerOut[C("glass")] = 1; w.makerOut[C("logs")] = 1
		w.app = 129
		T.eq(buyBtn(rd(500), "pollution").enabled, false, "kept within 30 s")
		T.eq(buyBtn(rd(520), "pollution").enabled, false, "another card: the same count")
		w.app = 130
		T.eq(buyBtn(rd(500), "pollution").enabled, true, "counted again after 30 s")
		-- no clock: by reads
		api.util.getApplicationTime = nil
		local g2 = T.worker(ALL, w, { modules = MODULES })
		local function rd2() return g2.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = 500 }) end
		T.eq(buyBtn(rd2(), "pollution").enabled, true)
		w.unmake("glass")
		for _ = 1, 14 do T.eq(buyBtn(rd2(), "pollution").enabled, true, "kept for 15 reads") end
		T.eq(buyBtn(rd2(), "pollution").enabled, false, "counted again on the 16th")
		w.makerOut[C("glass")] = 1
		api.gui = savedGui
	end
	-- made again: counted afresh, the button back
	w.makerOut[C("glass")] = 1; w.makerOut[C("logs")] = 1
	T.eq(buyBtn(readAll(w, 500), "pollution").enabled, true, "counted again")
	-- the boost's building material (group A): none made, bricks greyed;
	-- the trade volume short as well
	local function materials(on)
		for _, c in ipairs(boost.MATERIALS) do w.makerOut[c] = on end
	end
	materials(nil)
	m = readAll(w, 500)
	local boostB = buyBtn(m, "boost")
	T.eq(boostB.enabled, false)
	T.truthy(boostB.tip:find("Not enough trade volume (", 1, true), boostB.tip)
	T.truthy(boostB.tip:find("N:bricks", 1, true), boostB.tip)
	materials(1)
	-- storage takes no cargo nor trade volume (D-20261118-15): nothing holds it back
	local st = buyBtn(m, "storage")
	T.eq(st.enabled, true); T.eq(st.tip, nil)
	setBank(w, 400, 3)
	T.eq(buyBtn(readAll(w, 500), "storage").enabled, true, "storage is never held back by a cargo")
	-- a cargo the industry itself stocks is passed over for the next
	-- candidate: nobody making it does not hold the step back
	w.makerOut[C("logs")] = 1; w.makerOut[C("planks")] = 1
	w.unmake("chemicals")
	local pb = buyBtn(readAll(w, 500), "pollution")
	T.eq(pb.enabled, true, "chemicals are the chemical plant's own: passed over: " .. tostring(pb.tip))
	w.makerOut[C("chemicals")] = 1
	-- world.makers: none of the industries readable is not "nothing made"
	local savedIO = api.engine.util.stock.getInputsOutputsFromRules
	api.engine.util.stock.getInputsOutputsFromRules = function() error("std::exception") end
	T.eq(world.makers(), nil, "none readable: nothing held back")
	T.eq(buyBtn(readAll(w, 500), "pollution").enabled, true)
	api.engine.util.stock.getInputsOutputsFromRules = savedIO
	-- a step that would switch another kind's cargo: that cargo is asked
	-- too. U2: nothing switches any more - pollution control keeps clear
	-- of every level of the boost and keeps what it was fitted with, the
	-- boost passes over what pollution control keeps - so what holds the
	-- boost's level back is its own cargo alone, and pollution control's
	-- sand stays (sand is a building material too: passed over)
	do
		w.year = 1910
		w.industry(540, 440, 1, { choice = "sand" })
		setBank(w, 440, 3)
		local before = readAll(w, 540)
		T.eq(buyBtn(before, "boost").enabled, true, tostring(buyBtn(before, "boost").tip))
		w.unmake("glass")
		T.eq(buyBtn(readAll(w, 540), "boost").enabled, true, "nothing switches to glass")
		materials(nil)
		local b2 = buyBtn(readAll(w, 540), "boost")
		T.eq(b2.enabled, false, "no building material made")
		T.truthy(b2.tip:find("N:bricks", 1, true), b2.tip)
		T.eq(b2.tip:find("N:sand", 1, true), nil, "pollution control's sand is not the boost's: " .. b2.tip)
		w.makerOut[C("glass")] = 1; materials(1)
		w.year = 2010
	end
	-- the request: refused while nobody makes it, logged
	withClock(function()
		local w2 = world2()
		w2.year = 2010
		w2.industry(500, 400, 2)
		for _, c in ipairs(pollution.TABLES.processing[2].candidates) do w2.makerOut[c] = nil end
		applyKind(w2, 400, "pollution", 3)
		T.eq(slice(w2) and slice(w2).jobs and slice(w2).jobs["400"], nil)
		T.eq(w2.logsWith("no industry on the map makes N:glass"), 1)
		w2.makerOut[C("glass")] = 1
		applyKind(w2, 400, "pollution", 3)
		T.eq(slice(w2).jobs["400"].step, 3, "made somewhere: taken")
		-- storage: nothing to make, never refused for it
		local w3 = world2()
		w3.industry(500, 400, 0)
		for c in pairs(w3.makerOut) do w3.makerOut[c] = nil end
		setBank(w3, 400, 1)
		applyKind(w3, 400, "storage", 1)
		T.eq(slice(w3).jobs["400"].step, 1)
	end)
	-- world.makers: a mod's own cargo counts by the same rule; unlistable: nil
	local made = world.makers()
	T.truthy(made[w.cargoId(C("dyes"))], "the chemical plant's own output counts")
	local saved = api.engine.forEachEntityWithComponent
	api.engine.forEachEntityWithComponent = function() error("std::exception") end
	T.eq(world.makers(), nil, "unreadable: nothing held back")
	api.engine.forEachEntityWithComponent = saved
end)

T.test("card: pollution factors off - the boost's tooltip without the level's multiplier (vanilla's step is its pollution then)", function()
	local tr = function(k) return view.STRINGS[k] and view.STRINGS[k].en or k end
	local function tipOf(factorsOn)
		local d = { status = "ok", construction = 1, factorsOn = factorsOn, sections = { { kind = "boost", status = "ok", step = 0,
			options = { { step = 1, cost = 0, upkeep = 0 } } } } }
		return blocksOf(view.model(d, tr), "boost", "buy")[1].items[1].effect.tip
	end
	T.eq(tipOf(true), "Production Speed Boost (pollution x1.75)")
	T.eq(tipOf(nil), "Production Speed Boost (pollution x1.75)", "unknown: as on")
	T.eq(tipOf(false), "Production Speed Boost")
end)

T.test("card_ui.why: every reason that holds, one alone as itself, none as nil", function()
	local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"
	T.eq(ui.why({}), nil); T.eq(ui.why(nil), nil); T.eq(ui.why({ "", 5 }), nil)
	T.eq(ui.why({ "a" }), "a")
	T.eq(ui.why({ "a", "", "b" }, "ja"), "・a\n・b")
	T.eq(ui.why({ "a", "b", "c" }, "ja"), "・a\n・b\n・c")
	-- English (and any other language): ASCII, the game's English font
	-- has no "・"
	T.eq(ui.why({ "a", "b" }, "en"), "- a\n- b")
	T.eq(ui.why({ "a", "b" }, "de"), "- a\n- b")
	-- no language given: the player's (none readable here: English)
	T.eq(ui.why({ "a", "b" }), "- a\n- b")
end)

T.test("card: edge cases - no sections, odd sections, a step unknown, no live data: the cards still come, nothing raises", function()
	local tr = function(k) return view.STRINGS[k] and view.STRINGS[k].en or k end
	T.eq(#view.model({ status = "ok", sections = {} }, tr).cards, 0, "nothing to show")
	T.eq(#view.model({ status = "ok" }, tr).cards, 0)
	T.eq(#view.model({ status = "ok", sections = { "x", 5, { kind = "nope" } } }, tr).cards, 0, "unknown kinds left out")
	for _, st in ipairs({ "gone", "not_wrapped" }) do
		local m = view.model({ status = st }, tr)
		T.eq(#m.cards, 1); T.eq(#view.buttons(m), 0)
	end
	T.eq(#view.model("x", tr).cards, 1, "not a table: gone")
	-- fitted, no live data at all: not working, the effect alone
	local m = view.model({ status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 1, upkeep = 1 } } }, tr)
	local part = cardOf(m, "pollution").parts[1]
	T.eq(part[1].text, "Not working while the industry is not producing.")
	T.eq(part[3].t, "effect"); T.eq(part[3].effect.label, "0%")
	-- the rebuild did not add the rule: said so, no effect shown
	m = view.model({ status = "ok", construction = 1, sections = { { kind = "boost", status = "ok", step = 1, upkeep = 1, live = { missing = true, stocks = {} } } } }, tr)
	part = cardOf(m, "boost").parts[1]
	T.eq(part[1].t, "warn"); T.eq(part[1].text, view.STRINGS.boost_missing.en)
	T.eq(view.STRINGS.boost_missing.ja, "建て替えが反映されていないため、効いていません（維持費はかかりません）。")
	T.eq(view.STRINGS.missing.ja, view.STRINGS.storage_missing.ja)
	T.eq(part[3].t, "upkeep")
	-- a stock without a count, capacity or name
	m = view.model({ status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 2,
		live = { running = true, stocks = { {} } }, needs = {} } } }, tr)
	local row = cardOf(m, "pollution").parts[1][2].rows[1]
	T.eq(row.fill, 0); T.eq(row.name, ""); T.eq(row.perYear, nil)
	T.eq(row.icon, view.ICONS.cargo, "no cargo icon read: base's cargo symbol")
	-- not working with a count that could not be read: not called missing
	m = view.model({ status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 2,
		live = { running = false, stocks = { { name = "Steel", capacity = 16, lot = 4 } } },
		options = { { step = 3, cost = 1, upkeep = 1, needs = { { name = "Glass", perYear = 8 } } } } } } }, tr)
	local part = cardOf(m, "pollution").parts[1]
	T.eq(part[1].text, "Not working while the industry is not producing.")
	T.eq(blocksOf(m, "pollution", "buy")[1].items[1].needs[1].icon, view.ICONS.cargo)
	local b = recorder()
	T.truthy(#cardsOf(b, m, nil, partRecorders(b)) == 1)
	-- an option whose step is not a step: left out
	m = view.model({ status = "ok", construction = 1, sections = { { kind = "storage", status = "ok", step = 0, options = { { step = 9 } } } } }, tr)
	T.eq(#blocksOf(m, "storage", "buy"), 0)
	-- an old-shaped storage section with a gate (a stale reader): no bar on storage
	m = view.model({ status = "ok", construction = 1, sections = { { kind = "storage", status = "ok", step = 0,
		gate = { ok = false, have = 0, need = 0.5, capacity = 100 }, options = { { step = 1, cost = 5, upkeep = 1 } } } } }, tr)
	T.eq(#blocksOf(m, "storage", "gate"), 0)
	T.eq(blocksOf(m, "storage", "buy")[1].items[1].noCargo, "No cargo needed")
end)

T.test("card: the upkeep as vanilla's MaintenanceBar - the dollar-and-gear icon with the name as its tooltip, then $x/year", function()
	local S = view.STRINGS
	local b = recorder()
	local function card(lang, vanillaTr)
		local saved = _
		_ = vanillaTr
		local d = { status = "ok", construction = 1, sections = { { kind = "pollution", status = "ok", step = 1, upkeep = 10000,
			live = { running = true, effect = 0.9, stocks = {} }, options = { { step = 2, cost = 0, upkeep = 20000 } } } } }
		local m = view.model(d, function(k) return S[k] and S[k][lang] or k end)
		_ = saved
		return m, cardsOf(b, m, {}, partRecorders(b))
	end
	for _, c in ipairs({ { "ja", nil, "$120,000/年", "$240,000/年", "維持費" }, { "en", nil, "$120,000/year", "$240,000/year", "Upkeep" },
		-- the game's own translation of "{cost}/year" and "Upkeep" when there is one
		{ "en", function(k) return ({ ["{cost}/year"] = "{cost}/年", Upkeep = "維持費" })[k] or k end, "$120,000/年", "$240,000/年", "維持費" },
		-- a game without the translation hands the key back: ours, not English in a Japanese game
		{ "ja", function(k) return k end, "$120,000/年", "$240,000/年", "維持費" } }) do
		local m, cards = card(c[1], c[2])
		local all = texts(m)
		-- the name is in the tooltip only (the how text may still speak of it)
		T.eq(all:find("維持費：", 1, true), nil, all); T.eq(all:find("維持費: ", 1, true), nil, all)
		T.eq(all:find("Upkeep: ", 1, true), nil, all); T.eq(all:find("upkeep $", 1, true), nil, all)
		local icons = {}
		for _, img in ipairs(findAll(cards, "ImageView")) do if img.path == view.UPKEEP_ICON then icons[#icons + 1] = img end end
		T.eq(#icons, 2, "the fitted upkeep and the option's")
		for _, img in ipairs(icons) do
			T.eq(img.meta.tooltip, c[5]); T.eq(img.meta.class, "aom-upkeep-icon"); T.eq(img.scaling, "fit")
		end
		local part = cards[1].children[1].layout.children
		-- fitted -> upkeep -> buy: the fitted upkeep's row right under the effect
		local row = part[3]
		T.eq(row.w, "BoxLayout"); T.eq(row.orientation, "h")
		T.eq(row.children[1].path, view.UPKEEP_ICON); T.eq(row.children[2].text, c[3]); T.eq(row.children[2].meta.class, "font-scale-body")
		local buy = part[4]
		T.eq(buy.meta.class, "aom-upg-buy")
		T.eq(buy.layout.children[3].children[2].text, c[4], "the option's upkeep before its button")
		T.eq(buy.layout.children[4].w, "Button")
	end
end)

T.test("card: same() redraws on any change, a tooltip alone too; the upkeep icon's rule in logo.css.lua; the card's own css", function()
	local b = recorder()
	local env = setmetatable({}, { __index = _G })
	local mods = {
		["::/gui/main/react.lua"] = { RegisterPluginRecipe = function() return {} end },
		["::/gui/main/builtin.lua"] = b,
		["::/gui/main/content_card.tl"] = {},
		["::/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = {} },
	}
	local logs = {}
	env.log = { message = function(m) logs[#logs + 1] = m end }
	env.ug_require = function(n) if mods[n] == nil then error("not found " .. n) end return mods[n] end
	assert(loadfile(T.root .. "/content/features/industry_upgrades/card.script.lua", "t", env))()
	local same = env.data()._testing.same
	-- base's parts missing: one line each, the card still made of plain widgets
	T.eq(#logs, 3, table.concat(logs, "\n"))
	T.truthy(logs[1]:find("base part ProgressDisplay not found", 1, true))
	local function m(tip) return { cards = { { id = "pollution", title = "U", parts = { { { t = "upkeep", text = "$1/year", tip = tip } } }, how = {} } } } end
	T.truthy(same(m("Upkeep"), m("Upkeep")))
	T.eq(same(m("Upkeep"), m("維持費")), false)
	T.eq(same(m("Upkeep"), nil), false); T.truthy(same(nil, nil))
	local longer = m("Upkeep"); longer.cards[2] = { id = "gated" }
	T.eq(same(m("Upkeep"), longer), false, "a card more")
	T.eq(same(longer, m("Upkeep")), false, "a card less")
	-- logo.css.lua: base's R::MaintenanceBar ImageView size and padding
	local function rulesOf(file)
		local rules = {}
		local cenv = setmetatable({}, { __index = _G })
		cenv.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
			end
			return require(name)
		end
		assert(loadfile(T.root .. file, "t", cenv))()
		cenv.data()
		return rules
	end
	local r = rulesOf("/content/features/aom_window/logo.css.lua")["ImageView!aom-upkeep-icon"]
	T.truthy(r, "the rule is there")
	T.eq(r.size[1], 20); T.eq(r.size[2], 20)
	T.eq(table.concat(r.padding, ","), "2,10,2,2")
	-- card.css.lua: the classes the widgets use, with base's colours (the
	-- guideline's values when the colour resources cannot be read)
	local cr = rulesOf("/content/features/industry_upgrades/card.css.lua")
	local buy = cr["!aom-upg-buy"]
	T.truthy(buy, "the buy area's ground")
	T.near(buy.backgroundColor1[1], 0x1d / 255, 1e-9, "BaseDark")
	T.eq(buy.backgroundImage1.fileName, "::/gui/entity_window/design/card_surface.tga")
	T.eq(table.concat(buy.padding, ","), "6,10,6,10")
	T.eq(table.concat(cr["!aom-upg-buy Button!primary"].gravity, ","), "-1,0", "the buy button across the area")
	T.eq(table.concat(cr["!aom-upg-gate-head > BoxLayout"].innerSpacing, ","), "8,0", "the gate head keeps base's gap")
	T.eq(cr["TextView!aom-upg-note"], nil, "no note beside the label any more (D-20261118-15)")
	local bar
	for sel, props in pairs(cr) do
		if sel:find("aom-upg-gate-bar R::ProgressDisplay ProgressBar!extra-progress", 1, true) then bar = props end
	end
	T.truthy(bar, "the stock bar's ground")
	T.near(bar.backgroundColor1[1], 0x2e / 255, 1e-9, "BaseLightMedium")
	local wrap, buyText
	for sel, props in pairs(cr) do
		if sel:find("R::EntityWindowContent R::ContentCard TextView!aom-upg-wrap", 1, true) then wrap = props end
		if sel:find("!aom-upg-buy TextView", 1, true) then buyText = props end
	end
	T.truthy(wrap.textAutoWrap, "scoped as base's card text rule, so ours applies")
	T.eq(wrap.maxSize[1], 400, "base's inner card width")
	T.eq(buyText.maxSize[1], 380, "inside the buy area's padding")
end)

-- the fitted row's name beside its buttons (U6 e2e 2026-11-21: at the
-- medium and large font the name ran under the buttons)
local function cssRules(file)
	local rules = {}
	local cenv = setmetatable({}, { __index = _G })
	cenv.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. file, "t", cenv))()
	cenv.data()
	return rules
end

T.test("fitted name: the buttons' room estimated from their labels, in half ems; nil, empty and odd values", function()
	T.eq(view.labelEm("撤去"), 2, "full width: 1 em each")
	T.near(view.labelEm("Remove"), 3.9, 1e-9, "ASCII 0.65")
	T.near(view.labelEm("レベル1 に下げる"), 7.95, 1e-9, "7 wide, a digit, a space")
	T.near(view.labelEm("Down to level 1"), 12 * 0.65 + 3 * 0.3, 1e-9)
	T.eq(view.labelEm(nil), 0); T.eq(view.labelEm(""), 0)
	T.eq(view.nameRoom({ { label = "撤去" } }), 6, "(2 + 0.75) x 2 = 5.5, rounded up")
	T.eq(view.nameRoom({ { label = "レベル1 に下げる" }, { label = "撤去" } }), 23, "(7.95 + 0.75 + 2.75) x 2 = 22.9")
	T.eq(view.nameRoom({ { label = "Down to level 1" }, { label = "Remove" } }), 29, "(8.7 + 0.75 + 3.9 + 0.75) x 2 = 28.2")
	T.eq(view.nameRoom(nil), 0); T.eq(view.nameRoom({}), 0); T.eq(view.nameRoom("x"), 0)
	T.eq(view.nameRoom({ {} }), 2, "a button without a label: its edges")
	T.eq(view.nameRoom({ { label = string.rep("撤", 100) } }), view.NAME_ROOM_MAX, "at most the largest class")
	-- the U6 row as measured in the game (2026-11-21 r5, in UI units):
	-- "レベル1 に下げる" + "撤去" 118 + 37 wide at the small font, 140 + 41
	-- at the medium, 154 + 49 at the large; the estimate is never narrower
	local room = view.nameRoom({ { label = "レベル1 に下げる" }, { label = "撤去" } })
	for _, m in ipairs({ { 14, 155 }, { 17, 181 }, { 19, 203 } }) do
		T.truthy(room * m[1] / 2 >= m[2], m[1] .. " px: " .. room * m[1] / 2 .. " >= " .. m[2])
	end
end)

T.test("fitted name: two buttons and one - the name's class carries the buttons' room, every cell to the top", function()
	local b = recorder()
	local rm = { label = "撤去", kind = "boost", step = 0, construction = 4, enabled = true }
	local dn = { label = "レベル1 に下げる", kind = "boost", step = 1, construction = 4, enabled = true }
	local function rowOf(bl)
		return cardsOf(b, { cards = { { id = "boost", title = "B", how = {}, parts = { { bl } } } } })[1].children[1].layout.children[1]
	end
	local two = rowOf({ t = "fitted", text = "増産　工場棟の増築（レベル2）", button = rm, down = dn })
	T.eq(two.meta.class, "aom-upg-row, aom-upg-fitted")
	T.eq(two.layout.w, "TableLayout"); T.eq(table.concat(two.layout.columnWeights, ","), "50,-1,-1")
	local cells = two.layout.rows[1].cells
	T.eq(#cells, 3)
	for _, c in ipairs(cells) do T.eq(c.w, "Component"); T.eq(c.meta.class, "aom-upg-fitted-cell"); T.eq(c.layout.w, "BoxLayout") end
	local name = cells[1].layout.children[1]
	T.eq(name.w, "TextView"); T.eq(name.text, "増産　工場棟の増築（レベル2）")
	T.eq(name.meta.class, "font-scale-body, aom-upg-name, aom-upg-name-23")
	T.eq(cells[2].layout.children[1].content.text, "レベル1 に下げる", "the level down first, as before")
	T.eq(cells[3].layout.children[1].content.text, "撤去")
	local one = rowOf({ t = "fitted", text = "沈殿池（1900-）", button = rm })
	T.eq(table.concat(one.layout.columnWeights, ","), "50,-1")
	T.eq(#one.layout.rows[1].cells, 2)
	T.eq(one.layout.rows[1].cells[1].layout.children[1].meta.class, "font-scale-body, aom-upg-name, aom-upg-name-6")
	T.eq(one.layout.rows[1].cells[2].layout.children[1].content.text, "撤去")
	-- a nil name: an empty text, still the class
	local blank = rowOf({ t = "fitted", button = { label = "Remove" } })
	T.eq(blank.layout.rows[1].cells[1].layout.children[1].text, "")
	T.eq(blank.layout.rows[1].cells[1].layout.children[1].meta.class, "font-scale-body, aom-upg-name, aom-upg-name-10")
end)

T.test("fitted name: card.css.lua gives every room its width at each font size, wrapping; the row to the top", function()
	local cr = cssRules("/content/features/industry_upgrades/card.css.lua")
	local px = { ["font-small"] = 14, ["font-medium"] = 17, ["font-large"] = 19 }
	for n = 0, view.NAME_ROOM_MAX do
		local sel = "TextView!aom-upg-name-" .. n
		local plain = cr["R::EntityWindowContent R::ContentCard " .. sel .. ", " .. sel]
		T.truthy(plain, "the plain rule of " .. n)
		T.eq(plain.textAutoWrap, true)
		T.eq(plain.maxSize[1], math.max(100, 400 - math.ceil(n * 19 / 2) - 6), "no font class: the large font's")
		T.eq(plain.maxSize[2], -1)
		for f, p in pairs(px) do
			local r = cr["!" .. f .. " R::EntityWindowContent R::ContentCard " .. sel .. ", !" .. f .. " " .. sel]
			T.truthy(r, f .. " " .. n)
			T.eq(r.textAutoWrap, true)
			T.eq(r.maxSize[1], math.max(100, 400 - math.ceil(n * p / 2) - 6), f .. " " .. n)
		end
	end
	T.eq(cr["R::EntityWindowContent R::ContentCard TextView!aom-upg-name-" .. (view.NAME_ROOM_MAX + 1) .. ", TextView!aom-upg-name-" .. (view.NAME_ROOM_MAX + 1)], nil,
		"the same largest room as view.lua's")
	-- the U6 row: 233 / 198 / 175 left at the small / medium / large font
	T.eq(cr["!font-small R::EntityWindowContent R::ContentCard TextView!aom-upg-name-23, !font-small TextView!aom-upg-name-23"].maxSize[1], 233)
	T.eq(cr["!font-medium R::EntityWindowContent R::ContentCard TextView!aom-upg-name-23, !font-medium TextView!aom-upg-name-23"].maxSize[1], 198)
	T.eq(cr["!font-large R::EntityWindowContent R::ContentCard TextView!aom-upg-name-23, !font-large TextView!aom-upg-name-23"].maxSize[1], 175)
	-- a level 1 row's name as long as it was keeps one line (it fits in what
	-- its button leaves, at the large font)
	local w1 = cr["!font-large R::EntityWindowContent R::ContentCard TextView!aom-upg-name-6, !font-large TextView!aom-upg-name-6"].maxSize[1]
	T.truthy(view.labelEm("沈殿池（1900-）") * 19 <= w1)
	T.truthy(view.labelEm("増産　工場棟の増築（レベル1）") * 19 <= w1)
	-- the cells to the top, the name level with the buttons' labels (base's
	-- button padding above, 3)
	T.eq(table.concat(cr["!aom-upg-fitted !aom-upg-fitted-cell"].gravity, ","), "-1,0")
	T.eq(table.concat(cr["!aom-upg-fitted Button"].gravity, ","), "0,0")
	local nm = cr["!aom-upg-fitted TextView!aom-upg-name"]
	T.eq(table.concat(nm.gravity, ","), "0,0"); T.eq(table.concat(nm.margin, ","), "3,0,0,0")
	-- the other rows keep their rules
	T.eq(table.concat(cr["!aom-upg-row"].gravity, ","), "-1,0")
end)

T.test("strings: taking an upgrade off is 撤去, any time (the fitting cost not refunded)", function()
	local S = view.STRINGS
	for _, k in ipairs({ "remove", "boost_remove", "storage_remove" }) do T.eq(S[k].ja, "撤去", k) end
	T.truthy(S.how.ja:find("レベルを下げるのも撤去するのも、いつでもできます（設置費は戻りません）", 1, true))
	T.truthy(S.boost_how.ja:find("撤去はいつでもできます（設置費は戻りません）", 1, true))
	T.truthy(S.storage_how.ja:find("撤去はいつでもできます", 1, true))
	for k, s in pairs(S) do T.eq(s.ja:find("外す", 1, true), nil, k) end
end)

T.test("strings: cards say 貨物 like vanilla's Cargo, never 物資", function()
	-- base.mo translates Cargo as 貨物; the cards must use the same word
	local card = require "hummer_age_of_mobility::/features/prosperity_xp/card.lua"
	for _, S in ipairs({ view.STRINGS, card.STRINGS }) do
		for k, s in pairs(S) do
			if type(s) == "table" and type(s.ja) == "string" then T.eq(s.ja:find("物資", 1, true), nil, k) end
		end
	end
end)

------------------------------------------------------------------------
-- the stock limit test (stock_test.lua, D-20261117-54)
------------------------------------------------------------------------

-- steel_mill.con-like: four stocks (two inputs, two outputs)
local function steelConfig()
	return {
		stocks = {
			{ type = "INPUT_STOCK", cargoType = C("iron_ore"), capacity = 400 },
			{ type = "INPUT_STOCK", cargoType = C("coal"), capacity = 400 },
			{ type = "OUTPUT_STOCK", cargoType = C("steel"), capacity = 300 },
			{ type = "OUTPUT_STOCK", cargoType = C("sheet_metal"), capacity = 300 },
		},
		rules = { { input = { { 4, 4 } }, output = { [C("steel")] = 2, [C("sheet_metal")] = 2 }, capacity = 120 } },
	}
end

local function testRules(sub)
	local n = 0
	for _, r in ipairs(sub.rules) do if stockTest.isOurs(r) then n = n + 1 end end
	return n
end

-- every cargo of a stock list once
local function noDuplicates(sub)
	local seen = {}
	for _, st in ipairs(sub.stocks) do
		local k = pollution.short(st.cargoType)
		T.eq(seen[k], nil, "a second stock of " .. k)
		seen[k] = true
	end
end

T.test("stock test: its boostFactor is told apart from pollution control's, the boost's, vanilla's and Industry Upgrades' order", function()
	local mine = { booster = true, boostFactor = stockTest.BOOST }
	T.truthy(stockTest.isOurs(mine))
	T.eq(recipe.isOurs(mine), false)
	T.eq(boost.isOurs(mine), false)
	T.truthy(stockTest.BOOST > 0.01 and stockTest.BOOST < 0.5, "not Industry Upgrades' order booster (< 0.01), under vanilla's")
	T.eq(stockTest.isOurs({ booster = true, boostFactor = recipe.BOOST }), false)
	T.eq(stockTest.isOurs({ booster = true, boostFactor = boost.boostFactor(1) }), false)
	T.eq(stockTest.isOurs({ booster = false, boostFactor = stockTest.BOOST }), false)
	T.eq(stockTest.isOurs(nil), false)
end)

T.test("stock test: a four-stock industry padded to 12, 14, 16 - the upgrades' eight first, then other cargo, none twice", function()
	for _, total in ipairs({ 12, 14, 16 }) do
		local r = result(steelConfig())
		local params = stockTest.params(total, stockTest.candidates({ C("bricks"), C("steel"), C("cement"), C("passengers"), C("tires"), C("paper"), C("fuel"), C("wool") }), false, 1)
		local out, info = stockTest.apply(r, params)
		T.truthy(info, "added")
		local sub = out.subconstructions[2]
		T.eq(#sub.stocks, total, "stocks of " .. total)
		T.eq(info.had, 4); T.eq(info.total, total); T.eq(info.source, "params")
		noDuplicates(sub)
		-- the eight the steel mill lacks (steel and sheet metal are its own),
		-- in their order, then the map's in theirs
		local want = { "chemicals", "glass", "planks", "plastic", "tools", "machines", "bricks", "cement", "tires", "paper", "fuel", "wool" }
		for i = 1, total - 4 do T.eq(pollution.short(info.added[i]), want[i], "cargo " .. i .. " of " .. total) end
		-- inputs right behind the industry's own, the outputs last
		for i = 1, 2 + (total - 4) do T.eq(sub.stocks[i].type, "INPUT_STOCK", "input at " .. i) end
		T.eq(sub.stocks[total - 1].cargoType, C("steel")); T.eq(sub.stocks[total].cargoType, C("sheet_metal"))
		-- one booster a stock, each with one lot at its own input, every rule
		-- with an amount for every input stock
		T.eq(testRules(sub), total - 4)
		T.eq(#sub.rules, 1 + total - 4)
		for _, rule in ipairs(sub.rules) do T.eq(#rule.input[1], 2 + total - 4) end
		T.eq(sub.rules[1].input[1][1], 4, "the production rule keeps its own amounts")
		for i = 2, #sub.rules do
			local rule = sub.rules[i]
			T.eq(rule.booster, true); T.eq(rule.boostFactor, stockTest.BOOST); T.eq(rule.capacity, recipe.RATE)
			local sum = 0
			for j, v in ipairs(rule.input[1]) do
				sum = sum + v
				if v > 0 then T.eq(j, 2 + i - 1, "the booster's own stock") end
			end
			T.eq(sum, stockTest.LOT)
		end
	end
end)

T.test("stock test: one rule for all, the vanilla list without cargo in the params, short of cargo, already there, input off, bad totals", function()
	local r = result(steelConfig())
	local out, info = stockTest.apply(r, { [stockTest.PARAM_TOTAL] = 12, [stockTest.PARAM_ONE] = 1 })
	local sub = out.subconstructions[2]
	T.eq(#sub.stocks, 12); T.eq(#sub.rules, 2); T.eq(testRules(sub), 1)
	T.eq(info.source, "vanilla list"); T.eq(info.one, true)
	local sum = 0
	for _, v in ipairs(sub.rules[2].input[1]) do sum = sum + v end
	T.eq(sum, 8, "one lot of each added cargo")
	noDuplicates(sub)
	-- a list that runs out: what it has, no cargo twice
	r = result(steelConfig())
	out, info = stockTest.apply(r, stockTest.params(16, { C("steel"), C("glass"), C("glass"), C("tools") }, false, 1))
	T.eq(#out.subconstructions[2].stocks, 6); T.eq(stockTest.names(info.added), "glass, tools")
	noDuplicates(out.subconstructions[2])
	T.eq(select(3, stockTest.apply(result(steelConfig()), stockTest.params(12, { C("steel") }, false, 1))), "no cargo left")
	T.eq(select(3, stockTest.apply(result(steelConfig()), stockTest.params(4, nil, false, 1))), "already 4 stocks")
	local p = stockTest.params(12, nil, false, 1)
	p.inputEnabled = 1
	T.eq(select(3, stockTest.apply(result(steelConfig()), p)), "input off")
	p.inputEnabled = 2
	T.truthy(select(2, stockTest.apply(result(steelConfig()), p)), "input on")
	for _, bad in ipairs({ 0, -3, 12.5, stockTest.MAX_TOTAL + 1, "x", 0 / 0 }) do
		T.eq(stockTest.total({ [stockTest.PARAM_TOTAL] = bad }), 0, tostring(bad))
	end
	T.eq(stockTest.total(nil), 0)
	T.eq(select(3, stockTest.apply(result(steelConfig()), {})), "no test")
	T.eq(select(3, stockTest.apply({ subconstructions = {} }, stockTest.params(12, nil, false, 1))), "no industry")
	-- reset: no total, no cargo
	local reset = stockTest.params(0, { C("glass") }, true, 5)
	T.eq(stockTest.total(reset), 0); T.eq(stockTest.cargoList(reset), nil); T.eq(stockTest.run(reset), 5)
	-- candidates: passengers never, each once
	local c = stockTest.candidates({ C("passengers"), C("glass"), C("bricks"), C("bricks"), nil, C("x_pax") }, C("x_pax"))
	T.eq(#c, 9); T.eq(pollution.short(c[9]), "bricks")
	T.eq(#stockTest.VANILLA, 36)
	for _, v in ipairs(stockTest.VANILLA) do T.truthy(pollution.short(v) ~= "passengers") end
end)

local function wrapperStockTest()
	wrap.reset()
	local lines = {}
	wrap.sayImpl = function(m) lines[#lines + 1] = m end
	wrap.useFnImpl = function() return function(c) return result(c.stockListConfig) end end
	local d = con(steelConfig())
	wrap.patchCon("::/industries/steel_mill/steel_mill.con", d, TEXTS)
	local capture = d.updateScript.params
	-- the upgrades' own limit: with MAX_STOCKS at the industry's four, a
	-- step is refused - with the test's params too (the steps' cargo
	-- counts are not this test's: they change with the drafts)
	T.eq(recipe.MAX_STOCKS, 16)
	local realMax = recipe.MAX_STOCKS
	recipe.MAX_STOCKS = 4
	local alone = wrap.run(capture, { [pollution.PARAM_KEY] = pollution.paramValue(1) })
	T.eq(#alone.subconstructions[2].stocks, 4, "the step refused on four stocks")
	local params = stockTest.params(14, stockTest.candidates(stockTest.VANILLA), false, 1)
	params[pollution.PARAM_KEY] = pollution.paramValue(1)
	local r = wrap.run(capture, params)
	local sub = r.subconstructions[2]
	T.eq(#sub.stocks, 14, "the test pads past MAX_STOCKS")
	T.eq(testRules(sub), 10)
	local ours = 0
	for _, rule in ipairs(sub.rules) do if recipe.isOurs(rule) then ours = ours + 1 end end
	T.eq(ours, 0, "pollution control still refused")
	recipe.MAX_STOCKS = realMax
	-- a step that fits is built first, the test pads what it built (no
	-- cargo twice)
	local stepped = #wrap.run(capture, { [pollution.PARAM_KEY] = pollution.paramValue(3) }).subconstructions[2].stocks
	T.truthy(stepped > 4, "step 3 adds stocks")
	params = stockTest.params(14, stockTest.candidates(stockTest.VANILLA), false, 4)
	params[pollution.PARAM_KEY] = pollution.paramValue(3)
	r = wrap.run(capture, params)
	sub = r.subconstructions[2]
	T.eq(#sub.stocks, 14)
	ours = 0
	for _, rule in ipairs(sub.rules) do if recipe.isOurs(rule) then ours = ours + 1 end end
	T.eq(ours, 1, "pollution control built")
	T.eq(testRules(sub), 14 - stepped)
	noDuplicates(sub)
	for _, rule in ipairs(sub.rules) do T.eq(#rule.input[1], 12, "every rule has every input") end
	-- one line per original, total and cargo list
	local built = 0
	for _, l in ipairs(lines) do
		if l:find("[AgeOfMobility] stock_test: built ::/industries/steel_mill/", 1, true) then built = built + 1 end
	end
	T.eq(built, 2, "two requests, a line each: " .. table.concat(lines, "\n"))
	-- the same request again (a preview, another rebuild): no line
	local before = #lines
	wrap.run(capture, params)
	T.eq(#lines, before, "the same request: no second line")
	local first = 0
	for _, l in ipairs(lines) do
		if l:find("14 stocks (wanted 14, had 4), added 10: chemicals, glass, planks, plastic, tools, machines", 1, true) then first = first + 1 end
	end
	T.eq(first, 1, table.concat(lines, "\n"))
	-- the test off again: the industry's own
	T.eq(#wrap.run(capture, stockTest.params(0, nil, false, 2)).subconstructions[2].stocks, 4)
	-- a failure in the test: the result as the kinds built it, one line
	local realApply = stockTest.apply
	stockTest.apply = function() error("boom") end
	params = stockTest.params(12, nil, false, 3)
	T.eq(#wrap.run(capture, params).subconstructions[2].stocks, 4)
	T.truthy(lines[#lines]:find("stock_test: not added to", 1, true) and lines[#lines]:find("boom", 1, true), lines[#lines])
	stockTest.apply = realApply
	-- fewer than before: built afresh from the original, so fewer stocks
	-- (not "already"), and a new request logs again with the same total
	params = stockTest.params(16, stockTest.candidates(stockTest.VANILLA), false, 5)
	T.eq(#wrap.run(capture, params).subconstructions[2].stocks, 16)
	params = stockTest.params(12, stockTest.candidates(stockTest.VANILLA), false, 6)
	T.eq(#wrap.run(capture, params).subconstructions[2].stocks, 12)
	local n = #lines
	params = stockTest.params(12, stockTest.candidates(stockTest.VANILLA), true, 7)
	T.eq(testRules(wrap.run(capture, params).subconstructions[2]), 1)
	T.eq(#lines, n + 1, "one rule asked: its own line")
end

T.test("stock test in the wrapper: after every kind, past MAX_STOCKS; the upgrades' own limit unchanged", function()
	local realMax, realApply = recipe.MAX_STOCKS, stockTest.apply
	local ok, err = pcall(wrapperStockTest)
	-- put back whatever failed, so the later tests run as they would
	recipe.MAX_STOCKS, stockTest.apply = realMax, realApply
	wrap.useFnImpl, wrap.sayImpl = nil, nil
	wrap.reset()
	if not ok then error(err, 0) end
end)

-- more cargo made on the map than the upgrades ask for (world2 makes theirs)
local function moreMakers(w)
	for _, n in ipairs({ "bricks", "cement", "paper", "wool", "tires", "books", "clothes", "furniture" }) do w.makerOut[C(n)] = 1 end
end

-- The test event as the remote tool sends it, with the development test
-- tools on (dev_tests) unless w.devTests is false.
local function stockEvent(w, p)
	if w.devTests ~= false then
		w.modParams = w.modParams or {}
		if w.modParams.dev_tests == nil then w.modParams.dev_tests = 2 end
	end
	T.worker({ "emission_factors", "industry_upgrades", "dev_tests" }, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", stockTest.EV, p)
end

T.test("stock test in the game: refused while dev_tests is off (the default), one line; taken once on", function()
	require("hummer_age_of_mobility::/features/dev_tests/switch.lua")._reset()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		moreMakers(w)
		update(w)
		w.devTests = false
		stockEvent(w, { industry = 500, stocks = 12 })
		stockEvent(w, { industry = 500, stocks = 14 })
		tick(); update(w)
		T.eq(#w.rebuilds, 0, "no rebuild")
		T.eq(slice(w).stockTest, nil, "nothing asked")
		T.eq(w.logsWith("stock_test: requested"), 0)
		T.eq(w.logsWith("dev_tests: " .. stockTest.EV .. " ignored: the development test tools are off (mod setting dev_tests)"), 1, table.concat(w.logs, "\n"))
		w.devTests = nil
		stockEvent(w, { industry = 500, stocks = 12 })
		T.eq(w.logsWith("stock_test: requested e500"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
	end)
end)

T.test("stock test in the game: request -> rebuild with the test's params (steps kept) -> confirmed with the stocks counted; reset", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 1)
		moreMakers(w)
		update(w)
		stockEvent(w, { industry = 500, stocks = 12 })
		T.eq(w.logsWith("stock_test: requested e500 (construction 400, industry 500): 12 stocks (now 4 stocks)"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		local p = w.rebuilds[1].params
		T.eq(p[stockTest.PARAM_TOTAL], 12)
		T.eq(p[pollution.PARAM_KEY], pollution.paramValue(1), "the fitted step kept")
		T.eq(p.seed, 4000)
		T.truthy(p[stockTest.PARAM_CARGO]:find(C("machines"), 1, true), "the upgrades' cargo offered")
		T.truthy(p[stockTest.PARAM_CARGO]:find(C("dyes"), 1, true), "the map's other cargo offered")
		T.eq(p[stockTest.PARAM_CARGO]:find("passengers", 1, true), nil)
		T.eq(next(slice(w).jobs), nil, "not in the upgrades' queue")
		tick(); update(w)
		T.eq(#w.rebuilds, 1, "sent once")
		w.build()
		tick(); update(w)
		T.eq(w.logsWith("stock_test: rebuilt e500 (construction 400 -> 400, industry 500 -> 500): rebuild ok, 12 stocks (wanted 12, before 4), test stocks 8:"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("10 rules, 8 test boosters"), 1, table.concat(w.logs, "\n"))
		T.eq(#w.journal, 0, "nothing charged")
		T.eq(#w.components[500].STOCK_LIST.stocks, 12)
		-- an upgrade's rebuild keeps the test (the params travel), its own
		-- MAX_STOCKS check counting the industry's stocks without the test's
		tick(); apply(w, 400, 2)
		tick(); update(w)
		T.eq(#w.rebuilds, 2)
		T.eq(w.rebuilds[2].params[stockTest.PARAM_TOTAL], 12)
		w.build()
		tick(); update(w)
		T.eq(w.logsWith("rebuilt e500: pollution step 1 -> 2"), 1, table.concat(w.logs, "\n"))
		T.eq(#w.components[500].STOCK_LIST.stocks, 12)
		-- reset: back to the industry's own with the step
		tick(); stockEvent(w, { industry = 500, reset = true })
		tick(); update(w)
		T.eq(#w.rebuilds, 3)
		T.eq(w.rebuilds[3].params[stockTest.PARAM_TOTAL], 0)
		T.eq(w.rebuilds[3].params[stockTest.PARAM_CARGO], "")
		T.eq(w.rebuilds[3].params[pollution.PARAM_KEY], pollution.paramValue(2), "the step kept")
		w.build()
		tick(); update(w)
		local own = 3 + #pollution.cargoFor(2, chemicalConfig().stocks)
		T.eq(w.logsWith("rebuild ok, " .. own .. " stocks (reset, before 12), test stocks 0: none; 2 rules, 0 test boosters"), 1, table.concat(w.logs, "\n"))
	end)
end)

T.test("stock test in the game: a new construction is found by its seed; not seen in 60 s is given up; bad requests ignored", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		moreMakers(w)
		update(w)
		stockEvent(w, { industry = 500, stocks = 14, one = true })
		tick(); update(w)
		T.eq(w.rebuilds[1].params[stockTest.PARAM_ONE], 1)
		w.build(600, 410)
		tick(); update(w)
		T.eq(w.logsWith("rebuilt e500 (construction 400 -> 410, industry 500 -> 600): rebuild ok, 14 stocks (wanted 14, before 3)"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("1 test boosters"), 1)
		-- the same total again is a new request (its own mark), not taken as done
		tick(); stockEvent(w, { industry = 600, stocks = 14, one = true })
		tick(); update(w)
		T.eq(#w.rebuilds, 2)
		for _ = 1, 61 do tick() end
		update(w)
		T.eq(w.logsWith("stock_test: rebuild of e600 (construction 410, 14 stocks) not seen after 60 s"), 1, table.concat(w.logs, "\n"))
		-- bad requests: one line each, nothing sent
		stockEvent(w, nil)
		stockEvent(w, { stocks = 12 })
		stockEvent(w, { industry = 999, stocks = 12 })
		stockEvent(w, { industry = 600 })
		stockEvent(w, { industry = 600, stocks = 0 })
		stockEvent(w, { industry = 600, stocks = stockTest.MAX_TOTAL + 1 })
		stockEvent(w, { industry = 600, stocks = 12.5 })
		T.eq(w.logsWith("stock_test: ignored"), 7, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(#w.rebuilds, 2)
		-- input off, an upgrade waiting, a test under way
		w.industry(510, 420, 0, { inputOff = true })
		stockEvent(w, { industry = 510, stocks = 12 })
		T.eq(w.logsWith("ignored: its input is off"), 1)
		apply(w, 410, 1)
		stockEvent(w, { industry = 600, stocks = 12 })
		T.eq(w.logsWith("ignored: an upgrade waits for its rebuild"), 1)
		w.industry(520, 430, 0)
		stockEvent(w, { industry = 520, stocks = 12 })
		stockEvent(w, { industry = 520, stocks = 13 })
		T.eq(w.logsWith("ignored: the test rebuild of construction 430 is under way"), 1)
		-- and no upgrade of that construction meanwhile
		apply(w, 430, 1)
		T.eq(w.logsWith("request ignored: construction 430 pollution step 1: the stock test's rebuild is under way"), 1, table.concat(w.logs, "\n"))
	end)
end)

T.test("stock test: the card forwards it as a command from its own industry's window only", function()
	local joins, sent = {}, {}
	local react = {
		RegisterPluginRecipe = function(_ep, name) return name end,
		enqueueJoin = function(fn) joins[#joins + 1] = fn end,
	}
	local B = T.mock.builtin()
	local w = T.mock.world()
	w.modules["/gui/main/react.lua"] = react
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function() end }
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "ep" }
	api.cmd.makeScriptingSendEventCmd = function(_src, id, name, p) return { id = id, name = name, p = p } end
	api.cmd.sendCommand = function(c) sent[#sent + 1] = c end
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/card.script.lua", "t", env))()
	local fwd = env.data()._testing.forwardStockTest
	T.eq(fwd(500, { industry = 501, stocks = 12 }), false, "another industry's")
	T.eq(fwd(500, { stocks = 12 }), false, "no industry")
	T.eq(fwd(500, nil), false)
	T.eq(#joins, 0)
	T.eq(fwd(500, { industry = 500, stocks = 12, extra = { 1 } }), true)
	T.eq(#sent, 0, "after the event, not in it")
	joins[1]()
	T.eq(#sent, 1)
	T.eq(sent[1].id, "hummer_age_of_mobility"); T.eq(sent[1].name, stockTest.EV)
	T.eq(sent[1].p.industry, 500); T.eq(sent[1].p.stocks, 12); T.eq(sent[1].p.extra, nil, "plain values only")
	fwd(500, { industry = "500", reset = true })
	joins[2]()
	T.eq(sent[2].p.reset, true); T.eq(sent[2].p.industry, 500)
end)

T.test("stock test in the game: the map's cargo named as the upgrades name theirs; an upgrade's rebuild waits for the test's; switching off resets it", function()
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		moreMakers(w)
		-- the engine's name in another form: written as pollution.cargo
		local getName = api.res.cargoTypeRep.getName
		api.res.cargoTypeRep.getName = function(id)
			local n = getName(id)
			return n and n:gsub("^::/", "/") or nil
		end
		update(w)
		stockEvent(w, { industry = 500, stocks = 12 })
		T.eq(w.logsWith("cargo offered: chemicals, glass, planks"), 1, table.concat(w.logs, "\n"))
		-- a job as the monthly pass queues it (not through the request)
		slice(w).jobs["400"] = { kind = "pollution", step = 0, from = 0, seed = 4000, cost = 0, name = "e500", industry = 500 }
		tick(); update(w)
		T.eq(#w.rebuilds, 1, "the test's alone")
		T.truthy(w.rebuilds[1].params[stockTest.PARAM_TOTAL] == 12)
		T.truthy(w.rebuilds[1].params[stockTest.PARAM_CARGO]:find("::/cargos/bricks/bricks.cargo", 1, true), w.rebuilds[1].params[stockTest.PARAM_CARGO])
		T.eq(w.rebuilds[1].params[stockTest.PARAM_RUN], 1, "a small count")
		w.build()
		tick(); update(w)
		T.eq(w.logsWith("rebuild ok, 12 stocks"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(#w.rebuilds, 2, "the job goes after it")
		api.res.cargoTypeRep.getName = getName
	end)
	-- switched off: an industry with the test's stocks only is rebuilt with
	-- the test reset
	withClock(function()
		local w = world2()
		w.industry(500, 400, 0)
		moreMakers(w)
		updateAll(w)
		stockEvent(w, { industry = 500, stocks = 12 })
		tick(); updateAll(w)
		w.build()
		tick(); updateAll(w)
		T.eq(#w.components[500].STOCK_LIST.stocks, 12)
		w.modParams = { industry_upgrades = 1 }
		w.rebuilds = {}
		tick(); updateAll(w)
		T.eq(#w.rebuilds, 1, table.concat(w.logs, "\n"))
		T.eq(w.rebuilds[1].params[stockTest.PARAM_TOTAL], 0)
	end)
end)

------------------------------------------------------------------------
-- pollution control's first steps choose their cargo (D-20261117-56)
------------------------------------------------------------------------

-- world2 with more industry files: a steel mill, an oil refinery, a
-- brickworks, a cement plant and a glass works (their stocks as base's
-- .con, the rules reduced), read from the construction resource as the
-- choice reads them
local MILL, REFINERY, BRICKS, CEMENT, GLASS = "industries/steel_mill/steel_mill.con", "industries/oil_refinery/oil_refinery.con",
	"industries/bricks_works/bricks_works.con", "industries/cement_plant/cement_plant.con", "industries/glass_works/glass_works.con"
local function choiceWorld()
	local w = world2()
	-- the first year pollution control's level 1 is out (D-20261215-01)
	w.year = 1910
	local function two(input, output)
		return { stocks = { { type = "INPUT_STOCK", cargoType = C(input), capacity = 800 }, { type = "OUTPUT_STOCK", cargoType = C(output), capacity = 400 } },
			rules = { { input = { { 4 } }, output = { [C(output)] = 2 }, capacity = 182.5 } } }
	end
	local configs = {
		[MILL] = steelConfig(),
		[REFINERY] = { stocks = { { type = "INPUT_STOCK", cargoType = C("crude_oil"), capacity = 800 }, { type = "OUTPUT_STOCK", cargoType = C("fuel"), capacity = 400 },
			{ type = "OUTPUT_STOCK", cargoType = C("chemicals"), capacity = 800 }, { type = "OUTPUT_STOCK", cargoType = C("fertilizer"), capacity = 300 } },
			rules = { { input = { { 4 } }, output = { [C("fuel")] = 2, [C("chemicals")] = 4, [C("fertilizer")] = 1 }, capacity = 182.5 } } },
		[BRICKS] = two("clay", "bricks"), [CEMENT] = two("stone", "cement"), [GLASS] = two("sand", "glass"),
	}
	local get = api.res.constructionRep.get
	api.res.constructionRep.get = function(name)
		if configs[name] then
			return { updateScript = { fileName = wrap.WRAPPER, params = { [wrap.MARKER] = { original = "o", mod = wrap.MOD_ID },
				stockListConfig = configs[name], emissionConfig = EMISSIONS } } }
		end
		return get(name)
	end
	-- what the map makes, by short name (w.makerOut holds every cargo the
	-- upgrades ask for): only these
	function w.makesOnly(...)
		for c in pairs(w.makerOut) do w.makerOut[c] = nil end
		for _, n in ipairs({ ... }) do w.makerOut[C(n)] = 1 end
	end
	return w
end

local function pollutionNeeds(m)
	for _, bl in ipairs(blocksOf(m, "pollution", "buy")) do
		for _, it in ipairs(bl.items) do
			if it.button.kind == "pollution" then
				local out = {}
				for i, n in ipairs(it.needs) do out[i] = n.name end
				return table.concat(out, ","), it.button
			end
		end
	end
end

-- what a waiting job carries for a key of the choice (choice.lua)
local function jobChoice(w, con, key)
	local job = slice(w) and slice(w).jobs and slice(w).jobs[tostring(con)] or nil
	return job and job.choices and job.choices[key] or nil
end
local SLOT1, MAT = choice.SLOT_KEYS[1], choice.MATERIAL_KEY

T.test("choice in the game: the card shows and the request fits the first candidate the map makes; the rebuild carries it", function()
	withClock(function()
		local w = choiceWorld()
		w.industry(500, 400, 0, { fileName = MILL })
		update(w)
		-- a clay pit somewhere: clay (the processing table, a steel mill)
		w.makesOnly("clay", "stone", "logs", "chemicals", "sand", "fertilizer")
		local needs, btn = pollutionNeeds(readAll(w, 500))
		T.eq(needs, "N:clay"); T.eq(btn.enabled, true)
		-- no clay: stone, then logs, chemicals, sand, fertilizer last. U2:
		-- the boost's building material as it would be chosen now (bricks,
		-- else cement, planks, sand, chemicals) is passed over, though the
		-- boost is not fitted
		for _, case in ipairs({ { { "clay", "stone", "logs" }, "N:clay" }, { { "stone", "logs", "chemicals" }, "N:stone", "the subarctic's quarries; chemicals the boost's" },
			{ { "logs", "chemicals" }, "N:logs", "neither clay nor stone: the tropics" },
			{ { "chemicals", "sand" }, "N:chemicals", "sand the boost's" },
			{ { "bricks", "chemicals" }, "N:chemicals", "bricks the boost's" },
			{ { "planks", "sand" }, "N:sand", "planks the boost's" }, { { "sand", "fertilizer" }, "N:fertilizer", "sand the boost's: the last" } }) do
			-- (every name of the case: "table.unpack(x) or unpack(x)" kept
			-- only the first)
			w.makesOnly((table.unpack or unpack)(case[1]))
			needs, btn = pollutionNeeds(readAll(w, 500))
			T.eq(needs, case[2], case[3]); T.eq(btn.enabled, true, case[2])
		end
		-- nothing made (an empty map): clay, greyed with why
		w.makesOnly()
		needs, btn = pollutionNeeds(readAll(w, 500))
		T.eq(needs, "N:clay"); T.eq(btn.enabled, false); T.eq(btn.tip, "No industry on the map makes N:clay yet")
		applyKind(w, 400, "pollution", 1)
		T.eq(slice(w).jobs["400"], nil, "refused while nothing makes it")
		-- the request chooses as the card did, the rebuild carries every key
		-- (the choice only: the group is no param to keep)
		w.makesOnly("bricks", "stone", "glass")
		applyKind(w, 400, "pollution", 1)
		T.eq(jobChoice(w, 400, SLOT1), "stone")
		T.eq(jobChoice(w, 400, MAT), choice.NONE, "the boost not fitted: no material kept")
		T.eq(w.logsWith("cargo: slot 1 stone (chosen now)"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		T.eq(w.rebuilds[1].params[SLOT1], "stone")
		for k = 2, 4 do T.eq(w.rebuilds[1].params[choice.SLOT_KEYS[k]], choice.NONE, "slot " .. k .. " not asked yet") end
		T.eq(w.rebuilds[1].params[MAT], choice.NONE)
		T.eq(w.rebuilds[1].params[pollution.GROUP_KEY], nil, "the group not sent")
		T.eq(w.rebuilds[1].params[pollution.PARAM_KEY], pollution.paramValue(1))
		w.build()
		tick(); update(w)
		T.eq(w.logsWith("rebuilt e500: pollution step 0 -> 1"), 1)
		-- built in: the card's fitted row shows it
		local m = readAll(w, 500)
		T.truthy(texts(m):find("Settling tanks and filters (level 1)", 1, true), texts(m))
		T.truthy(texts(m):find("N:stone", 1, true), texts(m))
	end)
end)

T.test("choice in the game: kept through another kind's rebuild, a level up and a sand pit built later; chosen again when nobody makes it; older saves keep what they were built with", function()
	withClock(function()
		local w = choiceWorld()
		w.makesOnly("cement", "glass", "planks")
		w.industry(500, 400, 1, { fileName = MILL, choice = "cement" })
		update(w)
		-- a sand pit comes: the fitted cargo stays (the card's built row, and
		-- a boost's rebuild carries cement on); the boost's material chosen
		-- now, passing over what pollution control keeps
		w.makesOnly("sand", "cement", "glass", "planks", "bricks")
		T.truthy(texts(readAll(w, 500)):find("N:cement", 1, true))
		setBank(w, 400, 3)
		applyKind(w, 400, "boost", 1)
		T.eq(jobChoice(w, 400, SLOT1), "cement", "kept")
		T.eq(jobChoice(w, 400, MAT), "bricks")
		T.eq(w.logsWith("cargo: material bricks (chosen now), slot 1 cement (kept)"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(w.rebuilds[1].params[SLOT1], "cement")
		T.eq(w.rebuilds[1].params[MAT], "bricks")
		T.eq(w.rebuilds[1].params[boost.PARAM_KEY], boost.paramValue(1))
		w.build()
		tick(); update(w)
		-- the next step (1930, D-20261215-01), sand made now: the level up keeps cement
		-- (made, its supply running)
		w.year = 1930
		local needs = pollutionNeeds(readAll(w, 500))
		T.eq(needs, "N:cement", "the cyclone keeps the first slot's cargo")
		applyKind(w, 400, "pollution", 2)
		T.eq(jobChoice(w, 400, SLOT1), "cement")
		T.eq(w.logsWith("slot 1 cement (kept)"), 2)
		tick(); update(w)
		T.eq(w.rebuilds[#w.rebuilds].params[SLOT1], "cement")
		w.build()
		tick(); update(w)
		-- 1950: nobody makes cement any more: the level up chooses that slot
		-- again (clay), the new slot chemicals; the boost's bricks, unmade
		-- now too, stay (not its level up)
		w.year = 1950
		w.makesOnly("clay", "glass", "planks", "chemicals")
		applyKind(w, 400, "pollution", 3)
		T.eq(jobChoice(w, 400, SLOT1), "clay", "chosen again: no maker of cement")
		T.eq(jobChoice(w, 400, choice.SLOT_KEYS[2]), "chemicals")
		T.eq(jobChoice(w, 400, MAT), "bricks", "the other upgrade's kept")
		T.eq(w.logsWith("slot 1 clay (chosen now), slot 2 chemicals (chosen now)"), 1, table.concat(w.logs, "\n"))
		tick(); update(w)
		T.eq(w.rebuilds[#w.rebuilds].params[SLOT1], "clay")
		w.build()
		tick(); update(w)
		-- the boost's level up now: its bricks made nowhere, chosen again,
		-- passing over pollution control's clay and chemicals: planks
		setBank(w, 400, 3)
		applyKind(w, 400, "boost", 2)
		T.eq(jobChoice(w, 400, MAT), "planks")
		T.eq(jobChoice(w, 400, SLOT1), "clay", "pollution control's kept")
		tick(); update(w)
		w.build()
		tick(); update(w)
		-- removing: its slots forgotten (sent empty), the boost's kept
		applyKind(w, 400, "pollution", 0)
		for k = 1, 4 do T.eq(jobChoice(w, 400, choice.SLOT_KEYS[k]), choice.NONE, "slot " .. k) end
		T.eq(jobChoice(w, 400, MAT), "planks")
		-- an older save: step 1 fitted before the choice, no key (built by
		-- the construction script's own choice, logs); another kind's
		-- rebuild keeps what it was built with (D-20261120-26,
		-- 「古い貨物のまま残す」), though stone is made and logs is not, and
		-- carries it under the new key
		local w2 = choiceWorld()
		w2.makesOnly("bricks", "stone", "glass", "planks")
		w2.industry(510, 410, 1, { fileName = MILL })
		update(w2)
		setBank(w2, 410, 3)
		applyKind(w2, 410, "storage", 1)
		T.eq(jobChoice(w2, 410, SLOT1), "logs")
		T.eq(w2.logsWith("slot 1 logs (kept)"), 1, table.concat(w2.logs, "\n"))
		tick(); update(w2)
		T.eq(w2.rebuilds[1].params[SLOT1], "logs")
		T.eq(w2.rebuilds[1].params[pollution.PARAM_KEY], pollution.paramValue(1), "the step itself kept")
		-- an older save's choice under the key of before (D-20261117-56):
		-- never read (planks would be a cargo to keep), the stocks are
		local w3 = choiceWorld()
		w3.makesOnly("bricks", "stone", "glass", "planks")
		w3.industry(520, 420, 1, { fileName = MILL, extra = { [pollution.OLD_CHOICE_KEY] = "planks" } })
		update(w3)
		setBank(w3, 420, 3)
		applyKind(w3, 420, "storage", 1)
		T.eq(jobChoice(w3, 420, SLOT1), "logs")
		-- a kept choice that is no candidate (bricks), but a cargo of the
		-- base game: kept as it is (an order swapped since, or an older
		-- save's cargo carried on)
		local w4 = choiceWorld()
		w4.makesOnly("bricks", "stone", "glass", "planks")
		w4.industry(530, 430, 1, { fileName = MILL, choice = "bricks" })
		update(w4)
		setBank(w4, 430, 3)
		applyKind(w4, 430, "storage", 1)
		T.eq(jobChoice(w4, 430, SLOT1), "bricks")
		-- a choice left in the params of an upgrade taken out without ours
		-- (the feature switched off): not kept, fitted again it chooses afresh
		local w5 = choiceWorld()
		w5.makesOnly("bricks", "sand", "logs")
		w5.industry(540, 440, 0, { fileName = MILL, choices = { [SLOT1] = "stone", [MAT] = "cement" } })
		update(w5)
		applyKind(w5, 440, "pollution", 1)
		T.eq(jobChoice(w5, 440, SLOT1), "logs", "the leftover stone, made nowhere, not kept")
		T.eq(jobChoice(w5, 440, MAT), choice.NONE, "the boost not fitted: its leftover dropped too")
	end)
end)

T.test("log: a request names the step as the card does - a raw industry's pollution control and group A's boost by their own names", function()
	withClock(function()
		local w = choiceWorld()
		w.makesOnly("sand", "cement", "glass", "planks", "bricks", "clay", "stone", "logs", "chemicals", "fertilizer")
		w.industry(500, 400, 0, { fileName = "industries/farm/farm.con" })
		w.industry(510, 410, 0, { fileName = MILL })
		update(w)
		applyKind(w, 400, "pollution", 1)
		T.eq(w.logsWith("requested e500 (construction 400): pollution step 0 -> 1 (Settling ponds)"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("(Settling tanks and filters)"), 0, "not the processing industries' name")
		setBank(w, 410, 3)
		applyKind(w, 410, "boost", 1)
		T.eq(w.logsWith("requested e510 (construction 410): boost step 0 -> 1 (Extra furnaces)"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("(Workshop extension)"), 0, "not groups B-D's name")
	end)
end)

T.test("choice in the game: the candidates' own makers skip their own cargo; the map unreadable chooses without it", function()
	withClock(function()
		local w = choiceWorld()
		w.makesOnly("clay", "stone", "logs", "chemicals", "sand", "fertilizer")
		w.industry(500, 400, 0, { fileName = REFINERY })
		w.industry(520, 420, 0, { fileName = BRICKS })
		w.industry(540, 440, 0, { fileName = CEMENT })
		w.industry(560, 460, 0, { fileName = GLASS })
		update(w)
		T.eq(pollutionNeeds(readAll(w, 500)), "N:clay", "a refinery")
		T.eq(pollutionNeeds(readAll(w, 520)), "N:stone", "a brickworks with a quarry on the map: not its own clay")
		w.makesOnly("clay", "sand", "fertilizer")
		T.eq(pollutionNeeds(readAll(w, 520)), "N:fertilizer", "a brickworks without one: not its own clay, nor the boost's sand")
		w.makesOnly("bricks", "stone", "logs")
		T.eq(pollutionNeeds(readAll(w, 540)), "N:logs", "a cement plant: not its own stone")
		w.makesOnly("bricks", "sand", "fertilizer")
		T.eq(pollutionNeeds(readAll(w, 560)), "N:fertilizer", "a glass works: not its own sand")
		-- only its own made: the first candidate it does not stock, greyed
		-- while nobody makes that
		w.makesOnly("sand")
		local needs, btn = pollutionNeeds(readAll(w, 560))
		T.eq(needs, "N:clay"); T.eq(btn.enabled, false)
		-- what the map makes unreadable: the first candidate not its own,
		-- nothing held back (D-20261117-43)
		local savedIO = api.engine.util.stock.getInputsOutputsFromRules
		api.engine.util.stock.getInputsOutputsFromRules = function() error("std::exception") end
		needs, btn = pollutionNeeds(readAll(w, 560))
		T.eq(needs, "N:clay"); T.eq(btn.enabled, true)
		applyKind(w, 460, "pollution", 1)
		T.eq(jobChoice(w, 460, SLOT1), "clay")
		api.engine.util.stock.getInputsOutputsFromRules = savedIO
	end)
end)

T.test("choice in the game (review): a level up keeps a cargo still made, logged as kept; the stock test's rebuild gives an older save its choice", function()
	withClock(function()
		local w = choiceWorld()
		w.makesOnly("cement", "glass", "planks")
		w.industry(500, 400, 1, { fileName = MILL, choice = "cement" })
		update(w)
		w.year = 1930
		applyKind(w, 400, "pollution", 2)
		T.eq(jobChoice(w, 400, SLOT1), "cement")
		T.eq(w.logsWith("slot 1 cement (kept)"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("(chosen now)"), 0)
		-- the stock test on an industry fitted before the choice: its
		-- rebuild carries one under the new key (and not the group): the
		-- cargo it was built with (logs, the construction script's own
		-- choice), though clay is made (D-20261120-26, 「古い貨物のまま残す」);
		-- one kept stays
		local w2 = choiceWorld()
		w2.makesOnly("clay", "glass", "planks")
		w2.industry(510, 410, 1, { fileName = MILL })
		w2.industry(530, 430, 2, { fileName = MILL, choice = "cement" })
		update(w2)
		stockEvent(w2, { industry = 510, stocks = 8 })
		T.eq(slice(w2).stockTest.extra[SLOT1], "logs")
		T.eq(slice(w2).stockTest.extra[pollution.GROUP_KEY], nil, "the group is no param to keep")
		tick(); update(w2)
		T.eq(w2.rebuilds[1].params[SLOT1], "logs")
		T.eq(w2.rebuilds[1].params[stockTest.PARAM_TOTAL], 8)
		w2.build()
		tick(); update(w2)
		stockEvent(w2, { industry = 530, stocks = 8 })
		T.eq(slice(w2).stockTest.extra[SLOT1], "cement", "kept")
		-- nothing fitted: nothing kept (every key sent empty)
		local w3 = choiceWorld()
		w3.industry(520, 420, 0, { fileName = MILL })
		update(w3)
		stockEvent(w3, { industry = 520, stocks = 8 })
		T.eq(slice(w3).stockTest.extra[SLOT1], choice.NONE)
		T.eq(slice(w3).stockTest.extra[MAT], choice.NONE)
	end)
end)

T.test("choice in the game (D-20261120-26): a raw industry chooses from the raw table and its card names the raw steps", function()
	withClock(function()
		local FARM = "industries/farm/farm.con"
		local R = pollution.ORDERS.raw[1]
		local w = choiceWorld()
		-- the test farm's resource holds chemicals as its input (the test
		-- config), the raw table's own rule passes it over
		w.industry(500, 400, 0, { fileName = FARM })
		update(w)
		w.makesOnly(R[2], R[4])
		local m = readAll(w, 500)
		local needs, btn = pollutionNeeds(m)
		T.eq(needs, "N:" .. R[2], "the raw table's first made candidate"); T.eq(btn.enabled, true)
		local buy = blocksOf(m, "pollution", "buy")[1]
		T.eq(buy.items[1].name, pollution.STEPS[1].rawName.en .. " (level 1)", "the raw name on the card")
		T.truthy(texts(m):find(pollution.STEPS[2].rawName.en, 1, true), "the next step by its raw name: " .. texts(m))
		-- a value left in params while nothing is fitted (step 0) is no memory:
		-- chosen afresh from the raw table when the measure is fitted
		w.components[400].CONSTRUCTION.params[SLOT1] = "cement"
		applyKind(w, 400, "pollution", 1)
		T.eq(jobChoice(w, 400, SLOT1), R[2])
		tick(); update(w)
		T.eq(w.rebuilds[1].params[SLOT1], R[2])
		w.build()
		tick(); update(w)
		m = readAll(w, 500)
		T.truthy(texts(m):find(pollution.STEPS[1].rawName.en .. " (level 1)", 1, true), "fitted: " .. texts(m))
		-- a works on the same map keeps the processing names
		w.industry(520, 420, 0, { fileName = MILL })
		update(w)
		T.eq(blocksOf(readAll(w, 520), "pollution", "buy")[1].items[1].name, pollution.STEPS[1].name.en .. " (level 1)")
	end)
end)

T.test("choice in the game (review): a level up keeps a cargo nobody makes when no replacement is made either (the step held back for it); a job queued before U2 sends its choice under the new key", function()
	withClock(function()
		-- cement kept, nothing on the map: choosing again would only give an
		-- unmade sand; the kept cement stays (the card and the refusal name
		-- it: a step up asks its cargo made, D-20261117-43)
		local w = choiceWorld()
		w.industry(500, 400, 1, { fileName = MILL, choice = "cement" })
		update(w)
		w.makesOnly()
		w.year = 1930
		T.eq((pollutionNeeds(readAll(w, 500))), "N:cement")
		applyKind(w, 400, "pollution", 2)
		T.eq(slice(w).jobs["400"], nil)
		T.eq(w.logsWith("no industry on the map makes N:cement"), 1, table.concat(w.logs, "\n"))
		T.eq(w.logsWith("N:sand"), 0)
		-- with a made replacement it is chosen again
		local w2 = choiceWorld()
		w2.industry(510, 410, 1, { fileName = MILL, choice = "cement" })
		update(w2)
		w2.makesOnly("bricks", "sand")
		w2.year = 1930
		applyKind(w2, 410, "pollution", 2)
		T.eq(jobChoice(w2, 410, SLOT1), "sand")
		-- an older save's waiting job (job.choice, no choices)
		local w3 = choiceWorld()
		w3.industry(520, 420, 0, { fileName = MILL })
		update(w3)
		slice(w3).jobs["420"] = { kind = "pollution", step = 1, from = 0, seed = 4200, cost = 0, name = "e520", industry = 520, choice = "clay" }
		tick(); update(w3)
		T.eq(#w3.rebuilds, 1, table.concat(w3.logs, "\n"))
		T.eq(w3.rebuilds[1].params[SLOT1], "clay")
	end)
end)

T.test("choice in the game (U2): a level left with no cargo is shown greyed with why and refused", function()
	withClock(function()
		-- another mod's works making every building material (chemicals, the
		-- last since D-20261120-26's reorder, too): the boost's
		-- first levels have nothing left to ask
		local ODD = "othermod/industries/works/works.con"
		local w = choiceWorld()
		local cfg = { stocks = { { type = "INPUT_STOCK", cargoType = C("logs"), capacity = 400 }, { type = "OUTPUT_STOCK", cargoType = C("bricks"), capacity = 400 },
			{ type = "OUTPUT_STOCK", cargoType = C("cement"), capacity = 400 }, { type = "OUTPUT_STOCK", cargoType = C("planks"), capacity = 400 },
			{ type = "OUTPUT_STOCK", cargoType = C("sand"), capacity = 400 }, { type = "OUTPUT_STOCK", cargoType = C("chemicals"), capacity = 400 } },
			rules = { { input = { { 4 } }, output = { [C("bricks")] = 1, [C("cement")] = 1, [C("planks")] = 1, [C("sand")] = 1, [C("chemicals")] = 1 },
				capacity = 182.5 } } }
		local get = api.res.constructionRep.get
		api.res.constructionRep.get = function(name)
			if name == ODD then
				return { updateScript = { fileName = wrap.WRAPPER, params = { [wrap.MARKER] = { original = "othermod::/works.script@fn", mod = wrap.MOD_ID },
					stockListConfig = cfg, emissionConfig = EMISSIONS } } }
			end
			return get(name)
		end
		w.industry(500, 400, 0, { fileName = ODD })
		update(w)
		setBank(w, 400, 3)
		local m = readAll(w, 500)
		local item
		for _, bl in ipairs(blocksOf(m, "boost", "buy")) do item = bl.items[1] end
		T.truthy(item, "level 1 is shown")
		T.eq(item.button.step, 1)
		T.eq(item.button.enabled, false)
		T.truthy(tostring(item.button.tip):find(view.STRINGS.no_cargo_left.en, 1, true), tostring(item.button.tip))
		T.eq(#item.needs, 0)
		applyKind(w, 400, "boost", 1)
		T.eq(slice(w).jobs["400"], nil)
		T.eq(w.logsWith("no cargo left to ask for"), 1, table.concat(w.logs, "\n"))
		api.res.constructionRep.get = get
	end)
end)

------------------------------------------------------------------------
-- vanilla's "Boosters" card and production boost without our rules
-- (booster_rows.lua, rows.script.lua, D-20261119-01)
------------------------------------------------------------------------

local rows = require "hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"

-- a coal mine with its tools booster (vanilla, 1.0), the workers aside,
-- then pollution control's and the boost's rules as recipe.addInputs
-- appends them; engine lists (userdata)
local function minePlus(extra)
	local list = {
		{ booster = false, boostFactor = 0 },
		{ booster = true, boostFactor = 1.0 },
		{ booster = true, boostFactor = recipe.BOOST },
		{ booster = true, boostFactor = boost.boostFactor(1) },
	}
	for _, r in ipairs(extra or {}) do list[#list + 1] = r end
	local rules = {}
	for i, r in ipairs(list) do rules[i] = T.mock.userdata(r) end
	return { rules = T.mock.userdata(rules) }
end

-- base's react internals and modules as rows.install sees them: builtin.Row
-- (id 1), WorkplacesBoosterRow (10) and CargoBoosterRow (11) wrap it, a
-- recipe of another kind (12). makeRow: base's CargoBoosterRow, made of
-- the mock builtin's nodes.
local function rowsDeps(opts)
	opts = opts or {}
	local B = T.mock.builtin()
	local calls = {}
	local Row, Workplaces = {}, {}
	local ids = { [Row] = 1, [Workplaces] = 10 }
	local internals = {
		recipeMetas = { [10] = { innerRecipeId = 1 }, [11] = { innerRecipeId = 1 }, [12] = { innerRecipeId = 2 } },
		originalRecipeFn = {
			[10] = function() return "workers row" end,
			[11] = function(p)
				calls[#calls + 1] = p
				return B.b.Row{ cells = { B.b.Component{ meta = { class = p.isBoosted and "boosted" or "" } } } }
			end,
		},
		recipeReplace = {},
	}
	for k, v in pairs(opts.metas or {}) do internals.recipeMetas[k] = v end
	local sl = opts.stockList or minePlus()
	local util = { getIndustryBoost = opts.getIndustryBoost or function(e, countWorkplaces, max) return { boost = 1, ruleBoosts = {}, args = { e, countWorkplaces, max } } end }
	local deps = {
		react = { GetRecipeId = function(fn) return ids[fn] end },
		builtin = { Row = Row },
		industryReactUtil = { WorkplacesBoosterRow = Workplaces },
		industryEow = {},
		industryUtil = util,
		internals = internals,
		stockListOf = opts.stockListOf or function(e) return e == 500 and sl or nil end,
	}
	local lines = {}
	return deps, { B = B, calls = calls, internals = internals, lines = lines, say = function(l) lines[#lines + 1] = l end }
end

-- base's IndustryBoosters: one CargoBoosterRow call per booster rule; a
-- nil result is no row
local function boosterRows(internals, entity, indices)
	local out = {}
	local fn = internals.recipeReplace[11] or internals.originalRecipeFn[11]
	for _, i in ipairs(indices) do
		out[#out + 1] = fn({ entity = entity, ruleNumber = i, isBoosted = true, isIndustry = true })
	end
	return out
end

T.test("booster rows: our rules told apart (pollution control, every boost level, a boost of before), vanilla's and odd ones not", function()
	T.truthy(rows.isOurs({ booster = true, boostFactor = recipe.BOOST }), "pollution control")
	T.truthy(rows.isOurs({ booster = true, boostFactor = recipe.BOOST * 2 }), "pollution control x2 (Industry Upgrades' booster upgrade)")
	for k in ipairs(boost.STEPS) do
		T.truthy(rows.isOurs({ booster = true, boostFactor = boost.boostFactor(k) }), "boost level " .. k)
	end
	for _, b in ipairs(boost.LEGACY) do T.truthy(rows.isOurs({ booster = true, boostFactor = b }), "boost of before " .. b) end
	T.truthy(rows.isOurs(T.mock.userdata({ booster = true, boostFactor = recipe.BOOST })), "an engine rule (userdata)")
	for _, b in ipairs({ 0.5, 1.0, 1.5, 0.001 }) do
		T.eq(rows.isOurs({ booster = true, boostFactor = b }), false, "vanilla / Industry Upgrades' order " .. b)
	end
	T.eq(rows.isOurs({ booster = false, boostFactor = recipe.BOOST }), false, "not a booster")
	T.eq(rows.isOurs(nil), false)
	T.eq(rows.isOurs({}), false)
	T.eq(rows.isOurs("x"), false)
end)

T.test("booster rows: hidden for ours and for a rule that is gone; vanilla's tools stay; an unreadable stock list keeps vanilla's row", function()
	local sl = minePlus()
	local of = function(e) return e == 500 and sl or nil end
	T.eq(rows.hidden(of, 500, 2), false, "the mine's tools (vanilla)")
	T.eq(rows.hidden(of, 500, 1), false, "a production rule (not shown here anyway)")
	T.eq(rows.hidden(of, 500, 3), true, "pollution control")
	T.eq(rows.hidden(of, 500, 4), true, "the boost")
	T.eq(rows.hidden(of, 500, 5), true, "gone (the rule list of the step before)")
	T.eq(rows.hidden(of, 500, 0), true)
	T.eq(rows.hidden(of, 500, nil), true)
	T.eq(rows.hidden(of, 501, 3), false, "no stock list: vanilla's row")
	T.eq(rows.hidden(function() error("gone") end, 500, 3), false, "a failing read: vanilla's row")
	T.eq(rows.hidden(function() return { rules = T.mock.userdata({}) } end, 500, 1), true, "no rules at all: gone")
end)

T.test("booster rows: the replacement leaves our rows out with no node made, keeps vanilla's and the workers' row", function()
	local deps, h = rowsDeps()
	local done = rows.install(deps, h.say)
	T.eq(#done, 2, "both parts in")
	T.eq(#h.lines, 1, "one line")
	T.truthy(h.lines[1]:find("booster rows and production boost", 1, true), h.lines[1])
	T.eq(h.internals.recipeReplace[10], nil, "the workers' row untouched")
	T.eq(h.internals.recipeReplace[12], nil)
	local out = boosterRows(h.internals, 500, { 2, 3, 4 })
	T.eq(#out, 1, "only the tools row")
	T.eq(#h.calls, 1, "base's row recipe called for the tools only")
	T.eq(h.calls[1].ruleNumber, 2)
	T.eq(h.B.made, 2, "the tools row's nodes only")
	-- ours only, and right after a rebuild that removed one: nothing made
	h.B.made = 0
	T.eq(#boosterRows(h.internals, 500, { 3, 4, 7 }), 0)
	T.eq(h.B.made, 0, "no node made for a hidden row")
	-- another industry without a readable stock list: vanilla's rows
	T.eq(#boosterRows(h.internals, 501, { 3 }), 1)
end)

T.test("booster rows: another mod's replacement stays in the chain; a second install wraps nothing again", function()
	local deps, h = rowsDeps()
	local seen = {}
	h.internals.recipeReplace[11] = function(p) seen[#seen + 1] = p.ruleNumber; return "other mod's row" end
	rows.install(deps, h.say)
	local out = boosterRows(h.internals, 500, { 2, 3 })
	T.eq(#out, 1); T.eq(out[1], "other mod's row")
	T.eq(table.concat(seen, ","), "2", "the other mod sees vanilla's rows only")
	local before, get = h.internals.recipeReplace[11], deps.industryUtil.getIndustryBoost
	T.eq(#rows.install(deps, h.say), 0, "already in")
	T.eq(h.internals.recipeReplace[11], before)
	T.eq(deps.industryUtil.getIndustryBoost, get)
	T.eq(#h.lines, 1, "no second line")
	-- a mod wrapping ours afterwards (Industry Upgrades' order rule): both
	-- leave theirs out
	local ours = h.internals.recipeReplace[11]
	h.internals.recipeReplace[11] = function(p, ...) if p.ruleNumber == 2 then return nil end return ours(p, ...) end
	T.eq(#boosterRows(h.internals, 500, { 2, 3, 4 }), 0)
end)

T.test("booster rows: base not as expected leaves the card as vanilla made it (one line), the boost part still goes in", function()
	-- a second wrapper of builtin.Row (another mod's): which is the card's?
	local deps, h = rowsDeps({ metas = { [13] = { innerRecipeId = 1 } } })
	local done = rows.install(deps, h.say)
	T.eq(next(h.internals.recipeReplace), nil, "no replacement")
	T.eq(deps.industryEow[rows.ROWS_MARK], nil, "not marked: nothing put in")
	T.eq(#done, 1); T.eq(done[1], "production boost")
	T.eq(#h.lines, 2, "the failure and what went in")
	T.truthy(h.lines[1]:find("upgrades left in vanilla's booster rows: 2 candidates for CargoBoosterRow", 1, true), h.lines[1])
	T.eq(#boosterRows(h.internals, 500, { 2, 3, 4 }), 3, "every row as vanilla's")
	-- no react internals, no WorkplacesBoosterRow, no base function
	for _, broken in ipairs({
		function(d) d.internals = nil end,
		function(d) d.industryReactUtil = {} end,
		function(d) d.internals.originalRecipeFn[11] = nil end,
		function(d) d.industryEow = nil end,
	}) do
		local d2, h2 = rowsDeps()
		local keep = d2.internals
		broken(d2)
		rows.install(d2, h2.say)
		T.eq(next(keep.recipeReplace), nil, "nothing replaced")
		T.eq(#h2.lines, 2)
	end
	local d3, h3 = rowsDeps()
	d3.industryUtil = { getIndustryBoost = "x" }
	rows.install(d3, h3.say)
	T.eq(d3.industryUtil.getIndustryBoost, "x", "not a function: left")
	T.truthy(h3.lines[1]:find("upgrades left in vanilla's production boost", 1, true), h3.lines[1])
	T.truthy(d3.internals.recipeReplace[11] ~= nil, "the rows still hidden")
end)

T.test("production boost: pollution control's +1.1% taken out (no green), the boost's real increase, vanilla's and the workers' stay", function()
	local P, B1 = recipe.BOOST, boost.boostFactor(1)
	local function res(b, rbs) return { boost = b, ruleBoosts = rbs } end
	-- pollution control alone running: 1
	local r = rows.withoutPollutionBoost(res(1 + P, { [3] = { boosted = true, boostFactor = P } }))
	T.eq(r.boost, 1, "exactly 1: not above 1, not green")
	-- with the boost running: the boost's share stays
	r = rows.withoutPollutionBoost(res((1 + P) * (1 + B1), { [3] = { boosted = true, boostFactor = P }, [4] = { boosted = true, boostFactor = B1 } }))
	T.near(r.boost, 1 + B1, 1e-9, "the boost's increase stays")
	-- the mine's tools and the workers (countWorkplaces) stay
	r = rows.withoutPollutionBoost(res(1.5 * 2 * (1 + P), { [2] = { boosted = true, boostFactor = 1.0 }, [3] = { boosted = true, boostFactor = P } }))
	T.near(r.boost, 3, 1e-9, "workers x1.5 and tools x2")
	-- not running: nothing taken
	r = rows.withoutPollutionBoost(res(1, { [3] = { boosted = false, boostFactor = P } }))
	T.eq(r.boost, 1)
	-- Industry Upgrades' booster upgrade doubled our factor
	r = rows.withoutPollutionBoost(res(1 + 2 * P, { [3] = { boosted = true, boostFactor = 2 * P } }))
	T.eq(r.boost, 1)
	-- odd results come back as they came
	T.eq(rows.withoutPollutionBoost(nil), nil)
	T.eq(rows.withoutPollutionBoost("x"), "x")
	r = rows.withoutPollutionBoost(res(1 + P, nil)); T.eq(r.boost, 1 + P, "no ruleBoosts")
	r = rows.withoutPollutionBoost({ ruleBoosts = {} }); T.eq(r.boost, nil)
end)

T.test("production boost: the wrapped getIndustryBoost passes its arguments through and returns base's table", function()
	local P = recipe.BOOST
	local deps, h = rowsDeps({ getIndustryBoost = function(e, cw, max)
		return { boost = 1 + P, ruleBoosts = { [3] = { boosted = true, boostFactor = P } }, args = { e, cw, max } }
	end })
	rows.install(deps, h.say)
	local r = deps.industryUtil.getIndustryBoost(500, true, 4)
	T.eq(r.boost, 1)
	T.eq(r.args[1], 500); T.eq(r.args[2], true); T.eq(r.args[3], 4)
	T.eq(r.ruleBoosts[3].boostFactor, P, "ruleBoosts as base made them (the rows' +x% and ticks)")
	T.eq(deps.industryUtil[rows.BOOST_MARK], true)
end)

T.test("res: the replacement config loads rows.script's prepare, which reads base's modules and puts both parts in", function()
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/rows.res.lua", "t", env))()
	local r = env.data()
	T.eq(r.type, "react-replacement-config")
	T.eq(r.data.filePath, "hummer_age_of_mobility::/features/industry_upgrades/rows.script")
	T.eq(r.data.doReplaceFn, "prepare")
	local w = T.mock.world()
	local deps, h = rowsDeps()
	w.modules["/gui/main/react.lua"] = deps.react
	w.modules["/gui/main/builtin.lua"] = deps.builtin
	w.modules["/gui/entity_window/industry_react_util.tl"] = deps.industryReactUtil
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = deps.industryEow
	w.modules["/gui/main/industry_util.tl"] = deps.industryUtil
	local sl = minePlus()
	api.type.ComponentType = api.type.ComponentType or {}
	api.type.ComponentType.STOCK_LIST = "STOCK_LIST"
	api.engine.getComponent = function(e, t) return e == 500 and t == "STOCK_LIST" and sl or nil end
	local senv = setmetatable({ _react = h.internals }, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/rows.script.lua", "t", senv))()
	senv.data().prepare({})
	T.eq(w.logsWith("upgrades kept out of vanilla's industry window: booster rows and production boost"), 1)
	T.eq(#boosterRows(h.internals, 500, { 2, 3, 4 }), 1, "the engine's stock list read: the tools only")
	-- a base without industry_util: one line, nothing put in
	local w2 = T.mock.world()
	local d2, h2 = rowsDeps()
	w2.modules["/gui/main/react.lua"] = d2.react
	w2.modules["/gui/main/builtin.lua"] = d2.builtin
	w2.modules["/gui/entity_window/industry_react_util.tl"] = d2.industryReactUtil
	w2.modules["/gui/entity_window/industry/industry_eow.script.tl"] = d2.industryEow
	local senv2 = setmetatable({ _react = h2.internals }, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/rows.script.lua", "t", senv2))()
	senv2.data().prepare({})
	T.eq(next(h2.internals.recipeReplace), nil, "nothing replaced")
	T.eq(w2.logsWith("upgrades left in vanilla's industry window"), 1)
end)

T.test("booster rows: rules as recipe.addInputs builds them (vanilla's first, ours appended), float32 factors as the engine hands them back", function()
	local cfg = coalConfig()
	local sub = { stocks = cfg.stocks, rules = {} }
	for i, r in ipairs(cfg.rules) do sub.rules[i] = r end
	sub.rules[2].boostFactor = 1.0
	recipe.addInputs(sub, { { cargo = C("chemicals"), lot = 2, capacity = 100 } }, recipe.BOOST)
	recipe.addInputs(sub, { { cargo = C("planks"), lot = 3, capacity = 100 } }, boost.boostFactor(7))
	-- the engine keeps floats: what comes back is the float32 value
	local function f32(x) local m, e = math.frexp(x); return math.ldexp(math.floor(m * 2 ^ 24 + 0.5) / 2 ^ 24, e) end
	local list = {}
	for i, r in ipairs(sub.rules) do list[i] = T.mock.userdata({ booster = r.booster == true, boostFactor = r.boostFactor and f32(r.boostFactor) or 0 }) end
	local sl = { rules = T.mock.userdata(list) }
	local of = function() return sl end
	T.eq(#list, 4)
	T.eq(rows.hidden(of, 1, 1), false, "production")
	T.eq(rows.hidden(of, 1, 2), false, "the mine's tools keep their index and row")
	T.eq(rows.hidden(of, 1, 3), true, "pollution control (float32)")
	T.eq(rows.hidden(of, 1, 4), true, "the boost's seventh level (float32)")
	local P = f32(recipe.BOOST)
	local r = rows.withoutPollutionBoost({ boost = 1 + P, ruleBoosts = { [3] = { boosted = true, boostFactor = P } } })
	T.eq(r.boost, 1, "float32 factor divided out")
end)

T.test("booster rows: a failing stock list read is said once, vanilla's rows shown", function()
	package.loaded["hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"] = nil
	local fresh = require "hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"
	local lines = {}
	local say = function(l) lines[#lines + 1] = l end
	local bad = function() error("API is currently restricted") end
	T.eq(fresh.hidden(bad, 500, 3, say), false)
	T.eq(fresh.hidden(bad, 500, 4, say), false)
	T.eq(#lines, 1, "one line")
	T.truthy(lines[1]:find("stock list unreadable", 1, true), lines[1])
	T.eq(fresh.hidden(function() return nil end, 500, 3, say), false, "no stock list: no line")
	T.eq(#lines, 1)
end)

------------------------------------------------------------------------
-- the trade volume's tooltips (2026-12-18, text_tooltips_t1_t3): what the
-- number counts on the field (T1), that nothing comes back on a level
-- down or removing (T3); only where the boost spends trade volume
------------------------------------------------------------------------

-- a fitted kind at level 2 with level 1 and 3 offered (a level down there)
local function fittedSec(kind, gate)
	return { kind = kind, status = "ok", step = 2, upkeep = 1, live = { running = true, effect = 0.9, stocks = {} },
		gate = gate, options = { { step = 1, cost = 0, upkeep = 1 }, { step = 3, cost = 5, upkeep = 2, open = false } } }
end
local GATE = { ok = false, have = 0.3, need = 0.5, capacity = 100 }

T.test("T1: the trade volume field's heading, bar, number and 'N more' carry one tooltip; none at a raw industry", function()
	local S = view.STRINGS
	T.eq(S.gate_tip.ja, "取引量は、この産業から出荷した産物の数で、月に1回たまります。たまるのは、次のレベルに要る量（必要取引量）までです。")
	T.eq(S.gate_tip.en, "Trade volume is the number of items shipped from this industry, added once a month, up to what the next level needs (the required trade volume).")
	local m = view.model({ status = "ok", construction = 1, group = groups.A, balance = 1e9,
		sections = { { kind = "boost", status = "ok", step = 0, gate = GATE,
			options = { { step = 1, cost = 5, upkeep = 1, open = false } } } } }, tr)
	local g = blocksOf(m, "boost", "gate")[1]
	T.eq(g.tip, S.gate_tip.en)
	T.truthy(g.short, "the 'N more' line is there")
	-- base's ProgressDisplay and the builtin stand-in alike
	for _, withParts in ipairs({ true, false }) do
		local b = recorder()
		local cards = cardsOf(b, m, {}, withParts and partRecorders(b) or nil)
		local gate = cards[1].children[1].layout.children[1].children
		T.eq(gate[1].layout.children[1].meta.tooltip, S.gate_tip.en, "heading")
		local cells = gate[2].layout.rows[1].cells
		local bar = cells[1].layout.children[1].layout.children[1]
		if withParts then
			T.eq(bar.w, "ProgressDisplay"); T.eq(bar.tooltip, S.gate_tip.en, "bar")
		else
			T.eq(bar.w, "BoxLayout")
			for _, pb in ipairs(bar.children) do T.eq(pb.w, "ProgressBar"); T.eq(pb.meta.tooltip, S.gate_tip.en, "stand-in bar") end
		end
		T.eq(cells[2].layout.children[1].meta.tooltip, S.gate_tip.en, "number")
		T.eq(gate[3].text, g.short); T.eq(gate[3].meta.tooltip, S.gate_tip.en, "'N more'")
	end
	-- a raw industry's boost (raw_boost.GATED off): no field, the tooltip nowhere
	local raw = view.model({ status = "ok", construction = 1, group = groups.RAW, balance = 1e9,
		sections = { { kind = "boost", status = "ok", step = 0, options = { { step = 1, cost = 5, upkeep = 1, open = true } } } } }, tr)
	T.eq(#blocksOf(raw, "boost", "gate"), 0)
	local b = recorder()
	local tree = cardsOf(b, raw, {}, partRecorders(b))
	local function has(t)
		if type(t) ~= "table" then return t == S.gate_tip.en end
		for k, v in pairs(t) do if k ~= "onClick" and has(v) then return true end end
		return false
	end
	T.eq(has(tree), false, "no T1 tooltip at a raw industry")
end)

T.test("T3: the boost's level down and remove say the trade volume is not given back; the other kinds and a raw industry's as before", function()
	local S = view.STRINGS
	T.eq(S.level_down_tip_gate.ja, "下げても、使った取引量は戻りません。上げ直すときは、また取引量を使います。")
	T.eq(S.remove_tip_gate.ja, "撤去はいつでもできます。設置費も、使った取引量も戻りません。入れ直すときは、また取引量を使います。")
	T.eq(S.level_down_tip_gate.en, "Lowering it does not give back the trade volume spent. Raising it again spends the trade volume once more.")
	T.eq(S.remove_tip_gate.en, "It can be removed at any time. Neither the fitting cost nor the trade volume spent is refunded. Fitting it again spends the trade volume once more.")
	local function fitted(group, sec, extra)
		local d = { status = "ok", construction = 1, group = group, balance = 1e9, sections = { sec } }
		for k, v in pairs(extra or {}) do d[k] = v end
		local m = view.model(d, tr)
		return blocksOf(m, sec.kind, "fitted")[1], m
	end
	-- the boost at a works: both buttons, pressable, the new texts
	local f = fitted(groups.A, fittedSec("boost", GATE))
	T.eq(f.down.enabled, true); T.eq(f.down.tip, S.level_down_tip_gate.en)
	T.eq(f.button.enabled, true); T.eq(f.button.tip, S.remove_tip_gate.en)
	-- rendered: the buttons carry them
	local b = recorder()
	local _, m = fitted(groups.A, fittedSec("boost", GATE))
	local buttons = findAll(cardsOf(b, m, {}, partRecorders(b)), "Button")
	local tips = {}
	for _, btn in ipairs(buttons) do tips[btn.meta.tooltip or ""] = true end
	T.truthy(tips[S.level_down_tip_gate.en]); T.truthy(tips[S.remove_tip_gate.en])
	-- no group read (nil): as a works
	f = fitted(nil, fittedSec("boost", GATE))
	T.eq(f.down.tip, S.level_down_tip_gate.en); T.eq(f.button.tip, S.remove_tip_gate.en)
	-- input switched off with a level in: only remove, the gated text
	f = fitted(groups.A, { kind = "boost", status = "input_off", step = 2 })
	T.eq(f.button.tip, S.remove_tip_gate.en); T.eq(f.down, nil)
	-- a raw industry's boost (no trade volume), pollution control, storage: as before
	for _, c in ipairs({ { groups.RAW, "boost" }, { groups.A, "pollution" }, { groups.A, "storage" }, { groups.RAW, "pollution" } }) do
		f = fitted(c[1], fittedSec(c[2], nil))
		T.eq(f.button.tip, S.remove_tip.en, c[2] .. " " .. tostring(c[1]))
		T.truthy(f.down, c[2] .. ": a level down")
		T.eq(f.down.tip, nil, c[2] .. " " .. tostring(c[1]) .. ": no tooltip on the level down")
	end
	-- d.raw (the boost's lists) wins over the group
	f = fitted(groups.A, fittedSec("boost", nil), { raw = true })
	T.eq(f.button.tip, S.remove_tip.en); T.eq(f.down.tip, nil)
	-- while a rebuild waits: the reason first, in place of the text
	f = fitted(groups.A, fittedSec("boost", GATE), { pending = { step = 3 } })
	local why = require("hummer_age_of_mobility::/features/aom_window/card_ui.lua").why({ tr("rebuilding") })
	T.eq(f.down.enabled, false); T.eq(f.down.tip, why, "the reason, not the text")
	T.eq(f.button.enabled, false); T.eq(f.button.tip, why, "the reason, not the text")
end)

T.test("texts: the old trade volume words are gone from what the player sees (strings.json ja and en)", function()
	-- the attraction's own 運び出し (another rule, the boost's extra counted
	-- there all along) is not the trade volume's and not among these
	-- (増産で増えた分, the output it adds: also the AoM window's "Not
	-- counted" row, gone since the boost's extra counts)
	local gone = { "運び出した産物", "増産で増えた分", "carried away from the industry", "the output it adds", "6 for the 7th" }
	local lang
	local seen = { ja = 0, en = 0 }
	for l in assert(io.open(T.root .. "/strings.json", "r")):lines() do
		local top = l:match('^\t"([%w_]+)": {')
		if top then lang = top end
		if lang == "ja" or lang == "en" then
			seen[lang] = seen[lang] + 1
			for _, w in ipairs(gone) do T.eq(l:find(w, 1, true), nil, lang .. ": " .. w .. " in " .. l:sub(1, 80)) end
			-- level 7's old 6 years (not 16 or 21 years)
			T.eq(l:find("%f[%d]6年分"), nil, lang .. ": 6年分 in " .. l:sub(1, 80))
		end
	end
	T.truthy(seen.ja > 100 and seen.en > 100, "both languages read")
end)

T.test("regression (2026-12-18, D-20261117-45): a greyed \"$X で導入\", level down or remove keeps its reasons' tooltip (enabled, the class disabled, its text disabled); a press applies nothing; the pressable ones as before", function()
	local b = recorder()
	local applied = {}
	local buy = { label = "$1,857,101 で導入", kind = "boost", step = 2, construction = 4, enabled = false, primary = true, tip = "・a\n・b" }
	local rm = { label = "rm", kind = "pollution", step = 0, construction = 4, enabled = false, tip = "The industry is being rebuilt" }
	local dn = { label = "dn", kind = "pollution", step = 1, construction = 4, enabled = true, primary = false, tip = "down" }
	local go = { label = "go", kind = "storage", step = 1, construction = 4, enabled = true, primary = true }
	local model = { cards = { { id = "pollution", title = "P", howLink = "How", how = {}, parts = { {
		{ t = "fitted", text = "f", button = rm, down = dn },
		{ t = "buy", heading = "Buy", items = {
			{ name = "n", effect = { icons = { "i" }, label = "+30%", tip = "t" }, needs = {}, upkeep = { text = "$1/year", tip = "Upkeep" }, button = buy },
			{ name = "m", effect = { icons = { "i" }, label = "+30%", tip = "t" }, needs = {}, upkeep = { text = "$1/year", tip = "Upkeep" }, button = go } } },
	} } } } }
	local byLabel = {}
	for _, x in ipairs(findAll(cardsOf(b, model, { onApply = function(x) applied[#applied + 1] = x end }), "Button")) do
		byLabel[x.content.text] = x
	end
	local function hasClass(n, c)
		for part in tostring(n.meta.class):gmatch("[^,%s]+") do if part == c then return true end end
		return false
	end
	for label, tip in pairs({ ["$1,857,101 で導入"] = "・a\n・b", rm = "The industry is being rebuilt" }) do
		local x = byLabel[label]
		T.eq(x.meta.enabled, true, label .. ": enabled for its tooltip")
		T.eq(x.meta.tooltip, tip, label)
		T.truthy(hasClass(x, "disabled"), label)
		T.eq(x.content.meta.enabled, false, label .. ": its text greyed")
		T.eq(x.meta.forceFocusable, true, label)
		x.onClick()
	end
	T.truthy(hasClass(byLabel["$1,857,101 で導入"], "primary")); T.truthy(hasClass(byLabel.rm, "secondary"))
	T.eq(#applied, 0, "a greyed button applies nothing")
	-- the pressable ones: as before
	T.eq(byLabel.dn.meta.class, "secondary"); T.eq(byLabel.dn.meta.enabled, true); T.eq(byLabel.dn.meta.tooltip, "down")
	T.eq(byLabel.go.meta.class, "primary"); T.eq(byLabel.go.meta.tooltip, nil)
	T.eq(byLabel.go.content.meta.enabled, nil)
	byLabel.dn.onClick(); byLabel.go.onClick()
	T.eq(#applied, 2); T.eq(applied[1], dn); T.eq(applied[2], go)
end)
