-- industry_upgrades (D-20261120-26): the boost's cargo by group (U1), the
-- amounts by the cargo's tiers (U3) and the boost's new years (U4).
local T = ...

T.fresh()
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"

local function C(name) return "::/cargos/" .. name .. "/" .. name .. ".cargo" end
local function names(list)
	local out = {}
	for i, c in ipairs(list or {}) do out[i] = pollution.short(type(c) == "table" and c.cargo or c) end
	return table.concat(out, ",")
end
local function stocks(ins, outs)
	local out = {}
	for _, c in ipairs(ins or {}) do out[#out + 1] = { type = "INPUT_STOCK", cargoType = C(c) } end
	for _, c in ipairs(outs or {}) do out[#out + 1] = { type = "OUTPUT_STOCK", cargoType = C(c) } end
	return out
end
-- the base game's industries (base/content/industries/*.con.lua, the
-- cargo they take and make)
local IND = {
	oil_refinery = stocks({ "crude_oil" }, { "fuel", "chemicals", "fertilizer" }),
	steel_mill = stocks({ "iron_ore", "coal" }, { "steel", "sheet_metal" }),
	bricks_works = stocks({ "clay" }, { "bricks" }),
	cement_plant = stocks({ "stone" }, { "cement" }),
	glass_works = stocks({ "sand" }, { "glass" }),
	chemical_plant = stocks({ "chemicals" }, { "dyes", "plastic" }),
	food_factory = stocks({ "fish", "meat", "sheet_metal" }, { "tinned_food" }),
	saw_mill = stocks({ "logs" }, { "planks" }),
	furniture_factory = stocks({ "planks" }, { "furniture" }),
	tool_factory = stocks({ "steel", "planks" }, { "tools" }),
	machine_factory = stocks({ "steel", "plastic" }, { "machines" }),
	vehicle_factory = stocks({ "tires", "sheet_metal", "machines" }, { "vehicles" }),
	coal_mine = { { type = "INPUT_STOCK", cargoType = C("tools") }, { type = "OUTPUT_STOCK", cargoType = C("coal") } },
}
-- params: the construction's (the material the game script chose, choice.lua);
-- nil: none kept, the construction script chooses without the map
local function cargoOf(stem, step, params)
	return names(boost.cargoFor(step, IND[stem], params, { industry = "industry/" .. stem .. ".con", stocks = IND[stem] }))
end
local function mat(k) return { [choice.MATERIAL_KEY] = k } end

T.test("boost groups: the plan's lists by level (A, B, C, D), the building material unresolved", function()
	local M = boost.MATERIAL
	local function list(step, g)
		local out = {}
		for i, c in ipairs(boost.listFor(step, g)) do out[i] = c == M and "MAT" or pollution.short(c) end
		return table.concat(out, ",")
	end
	local want = {
		A = { "MAT", "MAT", "MAT,coal", "MAT,coal", "fuel,tools,machines", "fuel,tools,machines", "fuel,tools,machines,vehicles" },
		B = { "planks", "planks", "planks,coal", "planks,coal", "fuel,tools,machines", "fuel,tools,machines", "fuel,tools,machines,vehicles" },
		C = { "MAT", "MAT", "MAT,coal", "MAT,coal", "fuel,tools,machines", "fuel,tools,machines", "fuel,tools,machines,vehicles" },
		D = { "chemicals", "chemicals", "chemicals,coal", "chemicals,coal", "fuel,chemicals,glass", "fuel,chemicals,glass", "fuel,chemicals,glass,dyes" },
	}
	for g, levels in pairs(want) do
		for i, w in ipairs(levels) do T.eq(list(i, g), w, g .. " level " .. i) end
	end
	-- raw (for now, TODO the workers' boost) and an unknown group: B's
	for i = 1, 7 do
		T.eq(list(i, "raw"), want.B[i], "raw " .. i)
		T.eq(list(i, "Z"), want.B[i], "unknown group " .. i)
	end
	T.eq(#boost.listFor(0, "A"), 0); T.eq(#boost.listFor(8, "A"), 0); T.eq(#boost.listFor(nil, "A"), 0)
	-- the flat list is the reference group's
	for i, s in ipairs(boost.STEPS) do T.eq(s.cargo, s.groups.B, "level " .. i) end
	T.eq(names(boost.MATERIALS), "bricks,cement,planks,sand,chemicals", "the candidates' order (chemicals last, D-20261120-26: the tropical saw mill's)")
	-- the lists are not shared between levels (a change to one stays there)
	T.truthy(boost.STEPS[3].groups.A ~= boost.STEPS[1].groups.A)
end)

T.test("boost groups: the industries' cargo, their own left out and not replaced", function()
	-- A: the building material the game script chose (kept in params)
	T.eq(cargoOf("glass_works", 1, mat("bricks")), "bricks"); T.eq(cargoOf("glass_works", 3, mat("bricks")), "bricks,coal")
	T.eq(cargoOf("bricks_works", 1, mat("cement")), "cement")
	T.eq(cargoOf("bricks_works", 3, mat("bricks")), "planks,coal", "its own bricks never kept: chosen again (without the map)")
	T.eq(cargoOf("cement_plant", 1, mat("bricks")), "bricks")
	-- none kept: the construction script cannot see the map, so it takes
	-- the first candidate of every climate the works does not stock
	-- (planks, else chemicals, which every new map makes from the start,
	-- pollution.START_MADE: sand of every climate but made by no map at
	-- the start is passed over; bricks are no subarctic cargo, cement none
	-- of the others)
	T.eq(cargoOf("glass_works", 1), "planks"); T.eq(cargoOf("bricks_works", 3), "planks,coal")
	T.eq(cargoOf("steel_mill", 3), "planks", "coal its own: left out")
	T.eq(cargoOf("steel_mill", 5), "fuel,tools,machines")
	T.eq(cargoOf("oil_refinery", 5), "tools,machines", "fuel its own: left out")
	T.eq(cargoOf("oil_refinery", 7), "tools,machines,vehicles")
	T.eq(cargoOf("chemical_plant", 7), "fuel,tools,machines,vehicles")
	-- B
	T.eq(cargoOf("food_factory", 1), "planks"); T.eq(cargoOf("food_factory", 4), "planks,coal")
	T.eq(cargoOf("food_factory", 6), "fuel,tools,machines")
	-- C (planks their own or their input: chemicals without the map, sand
	-- passed over as made by no map at the start)
	T.eq(cargoOf("saw_mill", 1), "chemicals"); T.eq(cargoOf("furniture_factory", 3), "chemicals,coal")
	T.eq(cargoOf("saw_mill", 1, mat("bricks")), "bricks"); T.eq(cargoOf("saw_mill", 1, mat("planks")), "chemicals", "its own planks: not kept")
	T.eq(cargoOf("saw_mill", 1, mat("sand")), "sand", "kept sand stays, made or not")
	-- D
	T.eq(cargoOf("tool_factory", 1), "chemicals"); T.eq(cargoOf("tool_factory", 3), "chemicals,coal")
	T.eq(cargoOf("machine_factory", 5), "fuel,chemicals,glass")
	T.eq(cargoOf("vehicle_factory", 7), "fuel,chemicals,glass,dyes")
	-- raw, its vanilla booster's tools left out
	T.eq(cargoOf("coal_mine", 1), "planks"); T.eq(cargoOf("coal_mine", 3), "planks", "its own coal")
	T.eq(cargoOf("coal_mine", 5), "fuel,machines")
	-- no step, a step past the last: nothing
	T.eq(cargoOf("glass_works", 0), ""); T.eq(cargoOf("glass_works", 8), ""); T.eq(names(boost.cargoFor(nil, {})), "")
end)

T.test("boost groups: another mod's industry and missing facts", function()
	local mod = stocks({ "logs" }, { "furniture" })
	-- with input stocks: A's lists (U2: a building material, not B's
	-- planks), the first of every climate without the map
	T.eq(boost.groupOf(mod, { industry = "othermod::/industries/x/x.script@updateFn", stocks = mod }), boost.OTHER)
	T.eq(names(boost.cargoFor(1, mod, nil, { industry = "othermod::/industries/x/x.script@updateFn", stocks = mod })), "planks")
	T.eq(names(boost.cargoFor(3, mod, mat("bricks"), { industry = "othermod::/industries/x/x.script@updateFn", stocks = mod })), "bricks,coal")
	T.eq(names(boost.cargoFor(5, mod, nil, { industry = "othermod::/industries/x/x.script@updateFn", stocks = mod })), "fuel,tools,machines")
	-- without (a raw one): B's list for now
	local raw = stocks({}, { "logs" })
	T.eq(names(boost.cargoFor(3, raw, nil, { industry = "othermod::/industries/y/y.con", stocks = raw })), "planks,coal")
	-- a mod's planks maker: its own planks passed over for the next
	-- building material (chemicals without the map, bricks as chosen on it)
	local planks = stocks({ "logs" }, { "planks" })
	T.eq(names(boost.cargoFor(1, planks, nil, { industry = "othermod::/industries/z/z.con" })), "chemicals")
	T.eq(names(boost.cargoFor(1, planks, mat("bricks"), { industry = "othermod::/industries/z/z.con" })), "bricks")
	-- no ctx, nil stocks, odd stocks
	T.eq(names(boost.cargoFor(1, nil)), "planks", "nothing known: raw, B's list")
	T.eq(names(boost.cargoFor(1, {}, nil, {})), "planks")
	T.eq(names(boost.cargoFor(1, { false, 3, { type = "INPUT_STOCK" } }, nil, "not a table")), "planks")
	-- ctx.stocks the industry's own (U2: the choice by them only), the
	-- stocks handed in (another upgrade's added) left out too: no cargo
	-- stocked twice, nothing in its place (a memory that disagrees with
	-- what was built before)
	local gw = IND.glass_works
	local now = { gw[1], { type = "INPUT_STOCK", cargoType = C("bricks") }, gw[2] }
	T.eq(names(boost.cargoFor(1, now, mat("bricks"), { industry = "industry/glass_works.con", stocks = gw })), "",
		"bricks stocked already: left out")
end)

T.test("boost groups: chooseMaterial - its own skipped, the map's makers, none made, all its own", function()
	T.eq(pollution.short(boost.chooseMaterial(nil)), "bricks")
	T.eq(pollution.short(boost.chooseMaterial(IND.bricks_works)), "cement")
	local made = function(c) return pollution.short(c) == "planks" end
	T.eq(pollution.short(boost.chooseMaterial({}, made)), "planks", "bricks and cement not made: planks")
	T.eq(pollution.short(boost.chooseMaterial(IND.saw_mill, function() return false end)), "bricks", "none made: the first not its own")
	local all = stocks({ "bricks", "cement", "planks", "sand", "chemicals" })
	T.eq(boost.chooseMaterial(all), nil, "every candidate its own")
	T.eq(names(boost.cargoFor(1, all, nil, { industry = "industry/glass_works.con" })), "", "a slot left empty, no error")
	-- U2's options: a kept one stays while it is a candidate not its own
	-- and not excluded, whatever the map makes; exclude and allowed
	local none = function() return false end
	T.eq(pollution.short(boost.chooseMaterial({}, none, { kept = "cement" })), "cement", "kept, made or not")
	local c, unmade = boost.chooseMaterial({}, none, { kept = "cement", exclude = { cement = true } })
	T.eq(pollution.short(c), "bricks", "kept but excluded: chosen afresh"); T.eq(unmade, true, "none made: flagged")
	T.eq(pollution.short(boost.chooseMaterial(IND.cement_plant, nil, { kept = "cement" })), "bricks", "its own: not kept")
	T.eq(pollution.short(boost.chooseMaterial({}, nil, { kept = "steel" })), "bricks", "no candidate: not kept")
	T.eq(pollution.short(boost.chooseMaterial({}, nil, { exclude = function(k) return k == "bricks" end })), "cement")
	T.eq(pollution.short(boost.chooseMaterial({}, nil, { allowed = pollution.EVERY_CLIMATE })), "planks")
	T.eq(pollution.short(boost.chooseMaterial(stocks({ "planks", "sand" }), nil, { allowed = pollution.EVERY_CLIMATE })), "chemicals", "the last candidate")
	T.eq(boost.chooseMaterial(stocks({ "planks", "sand", "chemicals" }), nil, { allowed = pollution.EVERY_CLIMATE }), nil, "allowed gives no way")
	T.eq(select(2, boost.chooseMaterial({}, nil)), false, "no map: nothing flagged")
	-- materialFor: the construction script's (the kept one, else without the map)
	T.eq(pollution.short(boost.materialFor(IND.saw_mill, {}, {})), "chemicals", "planks its own, sand made by no new map")
	T.eq(pollution.short(boost.materialFor(IND.saw_mill, mat("cement"), {})), "cement")
end)

-- a production of n a year: one rule, n outputs a cycle, one cycle a year
local function production(n) return { { input = { { 0 } }, output = { x = n }, capacity = 1 } } end
local function shares(needs, n)
	local out = {}
	for _, x in ipairs(needs) do out[pollution.short(x.cargo)] = x.perYear / n end
	return out
end

T.test("amounts (U3): the level's unit x the cargo's weight, set by the reference group", function()
	-- the reference weights: B's (8, 8, 24, 24, 12, 12, 13) and pollution
	-- control's (16, 16, 24, 24, 28, 28, 36)
	local bw, pw = {}, {}
	for i = 1, 7 do bw[i] = boost.referenceWeight(i); pw[i] = recipe.referenceWeight(pollution, i) end
	T.eq(table.concat(bw, ","), "8,8,24,24,12,12,13")
	T.eq(table.concat(pw, ","), "16,16,24,24,28,28,36")
	T.eq(boost.referenceWeight(0), nil); T.eq(recipe.referenceWeight(pollution, 8), nil)
	T.eq(recipe.referenceWeight(nil, 1), nil); T.eq(recipe.referenceWeight({ ID = "x" }, 1), nil)
	local n = 400000
	local rules = production(n)
	-- B's seventh: the plan's 44% fuel, 11% tools and machines, 5.5% vehicles
	local b7 = shares(recipe.needs(7, IND.food_factory, rules, boost, nil, { industry = "industry/food_factory.con" }), n)
	T.near(b7.fuel, 0.72 / 13 * 8, 1e-4); T.near(b7.fuel, 0.443, 1e-3)
	T.near(b7.tools, 0.111, 1e-3); T.near(b7.machines, 0.111, 1e-3); T.near(b7.vehicles, 0.0554, 1e-3)
	local total = 0
	for _, v in pairs(b7) do total = total + v end
	T.near(total, 0.72, 1e-3, "the reference group asks the level's share")
	-- D's seventh: 155% in all (fuel, chemicals, glass 44% each, dyes 22%)
	local d7 = shares(recipe.needs(7, IND.tool_factory, rules, boost, nil, { industry = "industry/tool_factory.con" }), n)
	total = 0
	for _, v in pairs(d7) do total = total + v end
	T.near(total, 1.55, 2e-3); T.near(d7.dyes, 0.222, 1e-3); T.near(d7.chemicals, 0.443, 1e-3)
	-- B's level 3: planks 2.7%, coal 5.3%
	local b3 = shares(recipe.needs(3, IND.food_factory, rules, boost, nil, { industry = "industry/food_factory.con" }), n)
	T.near(b3.planks, 0.0267, 1e-3); T.near(b3.coal, 0.0533, 1e-3)
	-- a steel mill's level 3: its coal left out, the bricks not asked more
	local s3 = shares(recipe.needs(3, IND.steel_mill, rules, boost, mat("bricks"), { industry = "industry/steel_mill.con" }), n)
	T.near(s3.bricks, 0.0267, 1e-3); T.eq(s3.coal, nil)
	-- a refinery's fifth: tools and machines 2% each, no fuel, none added
	local r5 = shares(recipe.needs(5, IND.oil_refinery, rules, boost, nil, { industry = "industry/oil_refinery.con" }), n)
	T.near(r5.tools, 0.02, 1e-3); T.near(r5.machines, 0.02, 1e-3); T.eq(r5.fuel, nil)
	-- pollution control's seventh at the plan's reference: sand 5.3%
	local sand = { ID = pollution.ID, cargoFor = function() return { C("sand"), C("chemicals"), C("plastic"), C("sheet_metal") } end, share = pollution.share,
		REFERENCE_WEIGHTS = pollution.REFERENCE_WEIGHTS }
	local p7 = shares(recipe.needs(7, {}, rules, sand), n)
	T.near(p7.sand, 0.0533, 1e-3); T.near(p7.chemicals, 0.0267, 1e-3); T.near(p7.plastic, 0.0133, 1e-3)
	total = 0
	for _, v in pairs(p7) do total = total + v end
	T.near(total, 0.12, 1e-3)
end)

T.test("amounts (U3): at least one a cycle, 4 cycles a year; unknown cargo; a kind without a reference", function()
	-- a tiny producer: every lot at least 1, perYear = lot x RATE
	for _, x in ipairs(recipe.needs(7, IND.food_factory, production(10), boost)) do
		T.eq(x.lot, 1); T.eq(x.perYear, recipe.RATE)
	end
	T.eq(recipe.RATE, 4)
	-- another mod's cargo: the weight of tier 1
	local odd = { ID = "boost", cargoFor = function() return { "othermod::/cargos/copper/copper.cargo" } end, share = function() return 0.08 end,
		referenceWeight = function() return 8 end }
	T.eq(recipe.UNKNOWN_WEIGHT, 8)
	T.eq(recipe.needs(1, {}, production(4000), odd)[1].perYear, 320, "0.08 / 8 x 8 x 4000")
	-- a kind with no reference: the share split evenly, as before
	local even = { ID = "x", cargoFor = function() return { C("sand"), C("tools") } end, share = function() return 0.1 end }
	local ns = recipe.needs(1, {}, production(4000), even)
	T.eq(ns[1].perYear, 200); T.eq(ns[2].perYear, 200)
	-- a bad reference weight counts as none
	even.referenceWeight = function() return 0 end
	T.eq(recipe.needs(1, {}, production(4000), even)[1].perYear, 200)
	even.referenceWeight = function() return 0 / 0 end
	T.eq(recipe.needs(1, {}, production(4000), even)[1].perYear, 200)
	-- nothing to ask: nothing
	T.eq(#recipe.needs(1, {}, production(4000), { cargoFor = function() return {} end }), 0)
end)

T.test("years (U4): the boost's levels 1900 .. 2030, pollution control's as they were", function()
	local by, py = {}, {}
	for i, s in ipairs(boost.STEPS) do by[i] = s.year end
	for i, s in ipairs(pollution.STEPS) do py[i] = s.year end
	T.eq(table.concat(by, ","), "1900,1910,1920,1935,1955,1980,2030")
	T.eq(table.concat(py, ","), "1900,1920,1950,1970,1990,2010,2030")
	for _, c in ipairs({ { 1899, 0 }, { 1900, 1 }, { 1909, 1 }, { 1910, 2 }, { 1920, 3 }, { 1934, 3 }, { 1935, 4 },
		{ 1954, 4 }, { 1955, 5 }, { 1979, 5 }, { 1980, 6 }, { 2029, 6 }, { 2030, 7 } }) do
		T.eq(boost.unlocked(c[1]), c[2], tostring(c[1]))
	end
	-- coal with the levels 3-4 (1920-1955), fuel from level 5 (1955), never both
	for i, s in ipairs(boost.STEPS) do
		for g, list in pairs(s.groups) do
			local has = {}
			for _, c in ipairs(list) do has[pollution.short(c)] = true end
			T.truthy(not (has.coal and has.fuel), "level " .. i .. " " .. g)
			T.eq(has.coal == true, i == 3 or i == 4, "coal at level " .. i .. " " .. g)
		end
	end
end)

T.test("build order: storage, the boost, pollution control; the wrapper tells the industry by its original script", function()
	T.eq(kinds.APPLY[1].ID, "storage"); T.eq(kinds.APPLY[2].ID, "boost"); T.eq(kinds.APPLY[3].ID, "pollution")
	-- a tool factory wrapped: its first level asks chemicals (D), not
	-- planks (B, what its stocks alone would say)
	local cfg = {
		stocks = { { type = "INPUT_STOCK", cargoType = C("steel"), capacity = 100 }, { type = "INPUT_STOCK", cargoType = C("planks"), capacity = 100 },
			{ type = "OUTPUT_STOCK", cargoType = C("tools"), capacity = 100 } },
		rules = { { input = { { 2, 2 } }, output = { [C("tools")] = 2 }, capacity = 365 } },
	}
	local d = { isIndustry = true, params = {}, updateScript = { fileName = "tool_factory.script@updateFn", params = { stockListConfig = cfg } } }
	wrap.reset()
	wrap.useFnImpl = function() return function(c)
		local sub = { industry = {}, stocks = {}, rules = {} }
		for i, s in ipairs(c.stockListConfig.stocks) do sub.stocks[i] = { type = s.type, cargoType = s.cargoType, capacity = s.capacity } end
		for i, r in ipairs(c.stockListConfig.rules) do sub.rules[i] = r end
		return { subconstructions = { sub } }
	end end
	local ok, err = pcall(function()
		T.eq(wrap.patchCon("::/industries/tool_factory/tool_factory.con", d, {}), "wrapped")
		local res = wrap.run(d.updateScript.params, { [boost.PARAM_KEY] = boost.paramValue(1), [pollution.PARAM_KEY] = pollution.paramValue(1),
			[choice.SLOT_KEYS[1]] = "chemicals" })
		local sub = recipe.industrySub(res)
		T.eq(sub.stocks[3].cargoType, C("chemicals"), "the boost's, built first")
		-- pollution control's kept chemicals are the boost's already: never
		-- kept, chosen again
		T.truthy(sub.stocks[4].cargoType ~= C("chemicals"), "no cargo stocked twice")
		T.eq(sub.stocks[4].type, "INPUT_STOCK")
		T.truthy(boost.isOurs(sub.rules[2])); T.truthy(recipe.isOurs(sub.rules[3]))
	end)
	wrap.useFnImpl = nil
	wrap.reset()
	if not ok then error(err, 0) end
end)

T.test("recipe.context: copies of the lists, the industry kept; odd input", function()
	local sub = { stocks = { { cargoType = C("logs") } }, rules = { { input = {} } } }
	local ctx = recipe.context("industry/saw_mill.con", sub)
	T.eq(ctx.industry, "industry/saw_mill.con")
	T.truthy(ctx.stocks ~= sub.stocks); T.eq(ctx.stocks[1], sub.stocks[1]); T.eq(#ctx.rules, 1)
	sub.stocks[2] = { cargoType = C("bricks") }
	T.eq(#ctx.stocks, 1, "a stock added later is not the industry's own")
	local empty = recipe.context(nil, nil)
	T.eq(empty.industry, nil); T.eq(#empty.stocks, 0); T.eq(#empty.rules, 0)
	-- the plan hands its industry on
	local plan = recipe.plan(IND.saw_mill, production(730), { boost = 1 }, nil, "industry/saw_mill.con")
	T.eq(names(plan.boost.needs), "chemicals", "group C, its own planks passed over (without the map: chemicals, made on every new map)")
	plan = recipe.plan(IND.saw_mill, production(730), { boost = 1 })
	T.eq(plan.boost.why, "no cargo", "without its file: told by its stocks and rules (no input used: raw, B's planks), its own planks left out")
end)

T.test("another wrapper first (Industry Upgrades): the group from the construction file; the card's plan as the wrapper builds", function()
	local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
	local IU = "stardorn_industry_upgrades::/industry_upgrades/construction.script@update"
	T.eq(groups.known({ original = IU, con = "::/industries/tool_factory/tool_factory.con" }), "D")
	T.eq(groups.known({ original = "::/industries/saw_mill/saw_mill.script@updateFn", con = "x/tool_factory.con" }), "C", "the original first")
	T.eq(groups.known({ original = IU }), nil)
	T.eq(groups.of({ original = IU, con = "industry/glass_works.con" }), "A")
	local cfg = {
		stocks = { { type = "INPUT_STOCK", cargoType = C("steel"), capacity = 100 }, { type = "INPUT_STOCK", cargoType = C("planks"), capacity = 100 },
			{ type = "OUTPUT_STOCK", cargoType = C("tools"), capacity = 100 } },
		rules = { { input = { { 2, 2 } }, output = { [C("tools")] = 2 }, capacity = 365 } },
	}
	-- the industry as Industry Upgrades leaves it: its own script, our
	-- params kept at the top
	local d = { isIndustry = true, params = {}, updateScript = { fileName = IU, params = { stockListConfig = cfg, industryUpgrades = {} } } }
	wrap.reset()
	wrap.useFnImpl = function() return function(c)
		local sub = { industry = {}, stocks = {}, rules = {} }
		for i, s in ipairs(c.stockListConfig.stocks) do sub.stocks[i] = { type = s.type, cargoType = s.cargoType, capacity = s.capacity } end
		for i, r in ipairs(c.stockListConfig.rules) do sub.rules[i] = r end
		return { subconstructions = { sub } }
	end end
	local ok, err = pcall(function()
		local file = "::/industries/tool_factory/tool_factory.con"
		T.eq(wrap.patchCon(file, d, {}), "wrapped")
		local e = wrap.entry(d.updateScript)
		T.eq(e.original, IU); T.eq(e.con, file)
		-- loaded again: the file kept (refreshed)
		T.eq(wrap.patchCon(file, d, {}), "again"); T.eq(wrap.entry(d.updateScript).con, file)
		for _, step in ipairs({ 1, 3, 5, 7 }) do
			local res = wrap.run(d.updateScript.params, { [boost.PARAM_KEY] = boost.paramValue(step) })
			local sub = recipe.industrySub(res)
			-- what the card reckons (game script: the resource's original and
			-- the construction's file)
			local plan = recipe.plan(cfg.stocks, cfg.rules, { boost = step }, nil, { original = e.original, con = file })
			local built = {}
			for i = 3, 2 + #plan.boost.needs do built[#built + 1] = pollution.short(sub.stocks[i].cargoType) end
			T.eq(table.concat(built, ","), names(plan.boost.needs), "level " .. step)
			local rule = sub.rules[#sub.rules]
			for i, n in ipairs(plan.boost.needs) do T.eq(rule.input[1][2 + i], n.lot, "level " .. step .. " lot " .. i) end
		end
		T.eq(names(recipe.plan(cfg.stocks, cfg.rules, { boost = 1 }, nil, { original = e.original, con = file }).boost.needs), "chemicals", "group D")
	end)
	wrap.useFnImpl = nil
	wrap.reset()
	if not ok then error(err, 0) end
end)
