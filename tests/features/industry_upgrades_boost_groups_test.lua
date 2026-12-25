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
	-- B's level 3: planks kept at level 2's 8% (D-20261128-04), coal 5.3%
	local b3 = shares(recipe.needs(3, IND.food_factory, rules, boost, nil, { industry = "industry/food_factory.con" }), n)
	T.near(b3.planks, 0.08, 1e-3); T.near(b3.coal, 0.0533, 1e-3)
	-- a steel mill's level 3: its coal left out, nothing in its place; the
	-- bricks take the coal's share (D-20261210-12 addendum 1): 8% in all
	local s3 = shares(recipe.needs(3, IND.steel_mill, rules, boost, mat("bricks"), { industry = "industry/steel_mill.con" }), n)
	T.near(s3.bricks, 0.08, 1e-3); T.eq(s3.coal, nil)
	-- a refinery's fifth: no fuel, none added; tools and machines take its
	-- share (D-20261210-12: 6% each, addendum 1: 12% each)
	local r5 = shares(recipe.needs(5, IND.oil_refinery, rules, boost, nil, { industry = "industry/oil_refinery.con" }), n)
	T.near(r5.tools, 0.12, 1e-3); T.near(r5.machines, 0.12, 1e-3); T.eq(r5.fuel, nil)
	-- pollution control's seventh at the plan's reference: sand 5.3%
	local sand = { ID = pollution.ID, cargoFor = function() return { C("sand"), C("chemicals"), C("plastic"), C("sheet_metal") } end, share = pollution.share,
		REFERENCE_WEIGHTS = pollution.REFERENCE_WEIGHTS }
	local p7 = shares(recipe.needs(7, {}, rules, sand), n)
	T.near(p7.sand, 0.0533, 1e-3); T.near(p7.chemicals, 0.0267, 1e-3); T.near(p7.plastic, 0.0133, 1e-3)
	total = 0
	for _, v in pairs(p7) do total = total + v end
	T.near(total, 0.12, 1e-3)
end)

-- D-20261128-04: 「前のレベルの資材は減らさない。レベル3 はセメント 8% のままにして、
-- 石炭を足します。合計は増えます」 -> 「1で」
T.test("amounts (D-20261128-04): a cargo never asks less at a higher level", function()
	local stems = {}
	for stem in pairs(IND) do stems[#stems + 1] = stem end
	table.sort(stems)
	-- every group (A cement plant .. D tool factory, the coal mine's raw
	-- bridge), a large and a small producer (the lot's rounding)
	for _, n in ipairs({ 400000, 3000, 37 }) do
		for _, stem in ipairs(stems) do
			for _, p in ipairs({ false, true }) do
				local params = p and mat("bricks") or nil
				local ctx = { industry = "industry/" .. stem .. ".con", stocks = IND[stem] }
				local seen, seenLot = {}, {}
				for step = 1, #boost.STEPS do
					for _, x in ipairs(recipe.needs(step, IND[stem], production(n), boost, params, ctx)) do
						local k = pollution.short(x.cargo)
						local at = stem .. " " .. n .. " level " .. step .. " " .. k
						T.truthy(x.perYear >= (seen[k] or 0), at .. " perYear")
						T.truthy(x.lot * x.rate >= (seenLot[k] or 0), at .. " lot x rate")
						seen[k], seenLot[k] = x.perYear, x.lot * x.rate
					end
				end
			end
		end
	end
	-- the building material by name: level 2's 8% at levels 3 and 4 too
	-- (4 would be 5.3% by the share alone), coal its own 5.3% and 10.7%
	local n = 400000
	local ctx = { industry = "industry/glass_works.con", stocks = IND.glass_works }
	local s2 = shares(recipe.needs(2, IND.glass_works, production(n), boost, mat("cement"), ctx), n)
	local s3 = shares(recipe.needs(3, IND.glass_works, production(n), boost, mat("cement"), ctx), n)
	local s4 = shares(recipe.needs(4, IND.glass_works, production(n), boost, mat("cement"), ctx), n)
	T.near(s2.cement, 0.08, 1e-4); T.near(s3.cement, 0.08, 1e-4); T.near(s4.cement, 0.08, 1e-4)
	T.near(s3.coal, 0.0533, 1e-3); T.near(s4.coal, 0.1067, 1e-3)
	-- the lot, rounded from the kept year
	local l2 = recipe.needs(2, IND.glass_works, production(n), boost, mat("cement"), ctx)[1]
	local l3 = recipe.needs(3, IND.glass_works, production(n), boost, mat("cement"), ctx)[1]
	T.eq(l3.lot, l2.lot); T.eq(l3.perYear, l2.perYear)
	-- (pollution control has the same mark since D-20261207-09, below)
	T.eq(boost.KEEPS_LOWER, true)
end)

-- D-20261207-09: 「公害対策の消費物がLv2->3になるとき下がってしまいませんか？」
-- -> 「産業と同じように下の段を減らさないようにしたい」 -> 「決定」
T.test("amounts (D-20261207-09): pollution control's cargo never asks less at a higher step", function()
	T.eq(pollution.KEEPS_LOWER, true)
	-- the raw industries besides the coal mine (their stocks as in the
	-- base game: none taken, one made)
	local all = {}
	for stem, st in pairs(IND) do all[stem] = st end
	for stem, out in pairs({ forest = "logs", quarry = "stone", clay_pit = "clay", sand_pit = "sand",
		oil_well = "crude_oil", iron_ore_mine = "iron_ore", farm = "grain" }) do
		all[stem] = stocks(nil, { out })
	end
	local stems = {}
	for stem in pairs(all) do stems[#stems + 1] = stem end
	table.sort(stems)
	-- what the game script keeps: the reference slots (clay, chemicals,
	-- plastic, sheet metal) and the raw table's first candidates
	local function slots(list)
		local out = {}
		for k, v in ipairs(list) do out[choice.SLOT_KEYS[k]] = v end
		return out
	end
	local kept = { false, slots({ "clay", "chemicals", "plastic", "sheet_metal" }), slots({ "clay", "logs", "chemicals", "rubber" }) }
	-- every group and level 1 to 7 (the seventh's larger share asks more
	-- of every cargo anyway: its unit, 12% / 36, is above every lower
	-- step's), a large and a small producer (the lot's rounding)
	local groupsSeen = {}
	for _, n in ipairs({ 400000, 3000, 37 }) do
		for _, stem in ipairs(stems) do
			for _, params in ipairs(kept) do
				params = params or nil
				local ctx = { industry = "industry/" .. stem .. ".con", stocks = all[stem] }
				groupsSeen[pollution.groupOf(params, all[stem], ctx)] = true
				local seen, seenLot = {}, {}
				for step = 1, #pollution.STEPS do
					for _, x in ipairs(recipe.needs(step, all[stem], production(n), pollution, params, ctx)) do
						local k = pollution.short(x.cargo)
						local at = stem .. " " .. n .. " step " .. step .. " " .. k
						T.truthy(x.perYear >= (seen[k] or 0), at .. " perYear")
						T.truthy(x.lot * x.rate >= (seenLot[k] or 0), at .. " lot x rate")
						seen[k], seenLot[k] = x.perYear, x.lot * x.rate
					end
				end
			end
		end
	end
	for _, g in ipairs({ "A", "B", "C", "D", "raw" }) do T.truthy(groupsSeen[g], "group " .. g .. " tested") end

	-- the reference industry (a works that stocks none of the slots'
	-- cargo, the slots kept as the orders' first): the decision's figures
	local n = 400000
	local ref = slots({ "clay", "chemicals", "plastic", "sheet_metal" })
	local ctx = { industry = "industry/furniture_factory.con", stocks = IND.furniture_factory }
	local function at(step, kind)
		return shares(recipe.needs(step, IND.furniture_factory, production(n), kind, ref, ctx), n)
	end
	-- before: the share alone (the same kind without the mark); keep: the
	-- mark alone (D-20261209-02's STEP_UP, below, raises steps 2, 4 and 6
	-- on top of it)
	local before = setmetatable({ KEEPS_LOWER = false, STEP_UP = false }, { __index = pollution })
	local keep = setmetatable({ STEP_UP = false }, { __index = pollution })
	local b3, b5 = at(3, before), at(5, before)
	T.near(b3.clay, 0.0267, 1e-3); T.near(b3.chemicals, 0.0133, 1e-3)
	T.near(b5.clay, 0.0229, 1e-3); T.near(b5.chemicals, 0.0114, 1e-3); T.near(b5.plastic, 0.0057, 1e-3)
	-- the mark alone: Lv1-2 clay 4.0%; Lv3-4 clay 4.0% + chemicals 1.3% (5.3%);
	-- Lv5-6 clay 4.0% + chemicals 1.3% + plastic 0.6% (5.9%); Lv7 as it was
	local function total(s)
		local t = 0
		for _, v in pairs(s) do t = t + v end
		return t
	end
	for _, step in ipairs({ 1, 2 }) do
		local s = at(step, keep)
		T.near(s.clay, 0.04, 1e-4); T.near(total(s), 0.04, 1e-4)
	end
	for _, step in ipairs({ 3, 4 }) do
		local s = at(step, keep)
		T.near(s.clay, 0.04, 1e-4); T.near(s.chemicals, 0.0133, 1e-3); T.near(total(s), 0.0533, 1e-3)
	end
	for _, step in ipairs({ 5, 6 }) do
		local s = at(step, keep)
		T.near(s.clay, 0.04, 1e-4); T.near(s.chemicals, 0.0133, 1e-3); T.near(s.plastic, 0.0057, 1e-3)
		T.near(total(s), 0.0590, 1e-3)
	end
	local s7, b7 = at(7, keep), at(7, before)
	T.near(total(s7), 0.12, 1e-3)
	for k, v in pairs(b7) do T.eq(s7[k], v, "step 7 " .. k .. " unchanged") end
	-- the lot, rounded from the kept year: step 3's clay as step 2's
	local l2 = recipe.needs(2, IND.furniture_factory, production(n), pollution, ref, ctx)[1]
	local l3 = recipe.needs(3, IND.furniture_factory, production(n), pollution, ref, ctx)[1]
	T.eq(l3.cargo, C("clay")); T.eq(l3.lot, l2.lot); T.eq(l3.perYear, l2.perYear)
	-- the boost's amounts are its own: unchanged by pollution control's mark
	local g3 = shares(recipe.needs(3, IND.glass_works, production(n), boost, mat("cement"),
		{ industry = "industry/glass_works.con", stocks = IND.glass_works }), n)
	T.near(g3.cement, 0.08, 1e-4); T.near(g3.coal, 0.0533, 1e-3)
end)

-- D-20261209-02: 「AoMの加工産業の公害対策がLv1-3ぐらいまで同じ数な気がしたんですが気の所為？」
-- 「消費資源の数のことです（石）」 -> 「はい、段ごとに増やしたいです。」
-- 「1->2は1つめが上がり、Lv3以降は1つめは固定、というのはどう想いますが」 -> 「rec」
T.test("amounts (D-20261209-02): steps 2, 4 and 6 ask 1.5 times the newest slot's cargo", function()
	-- one constant; the shares, reference weights, factors and money stay
	T.eq(pollution.STEP_UP, 1.5)
	local sh, rw, ff, cost, upkeep = {}, {}, {}, {}, {}
	for i, s in ipairs(pollution.STEPS) do
		sh[i], rw[i], ff[i], cost[i], upkeep[i] = pollution.share(i), pollution.REFERENCE_WEIGHTS[i], s.f, s.cost, s.upkeep
	end
	T.eq(table.concat(sh, ","), "0.04,0.04,0.04,0.04,0.04,0.04,0.12")
	T.eq(table.concat(rw, ","), "16,16,24,24,28,28,36")
	T.eq(table.concat(ff, ","), "0.7,0.6,0.4,0.36,0.18,0.12,0.03")
	T.eq(table.concat(cost, ","), "200000,200000,400000,700000,1000000,1500000,4000000")
	T.eq(table.concat(upkeep, ","), "5000,10000,20000,35000,55000,80000,160000")

	local function slots(list)
		local out = {}
		for k, v in ipairs(list) do out[choice.SLOT_KEYS[k]] = v end
		return out
	end
	local function total(s)
		local t = 0
		for _, v in pairs(s) do t = t + v end
		return t
	end
	-- the reference industry: the decision's table, slot by slot
	local n = 400000
	local ref = slots({ "clay", "chemicals", "plastic", "sheet_metal" })
	local ctx = { industry = "industry/furniture_factory.con", stocks = IND.furniture_factory }
	local function at(step)
		return shares(recipe.needs(step, IND.furniture_factory, production(n), pollution, ref, ctx), n)
	end
	local want = {
		{ clay = 0.040 },
		{ clay = 0.060 },
		{ clay = 0.060, chemicals = 0.0133 },
		{ clay = 0.060, chemicals = 0.020 },
		{ clay = 0.060, chemicals = 0.020, plastic = 0.0057 },
		{ clay = 0.060, chemicals = 0.020, plastic = 0.0086 },
		{ clay = 0.060, chemicals = 0.0267, plastic = 0.0133, sheet_metal = 0.0267 },
	}
	local totals = { 0.040, 0.060, 0.0733, 0.080, 0.0857, 0.0886, 0.1267 }
	for step, w in ipairs(want) do
		local s = at(step)
		for k in pairs(s) do T.truthy(w[k] ~= nil, "step " .. step .. ": " .. k .. " not asked") end
		for k, v in pairs(w) do T.near(s[k] or 0, v, 1e-4, "step " .. step .. " " .. k) end
		T.near(total(s), totals[step], 1e-4, "step " .. step .. " in all")
		-- (the table's one decimal)
		T.eq(string.format("%.1f", total(s) * 100), ({ "4.0", "6.0", "7.3", "8.0", "8.6", "8.9", "12.7" })[step])
	end

	-- every industry, as the KEEPS_LOWER test: the raw ones, the slots the
	-- game script keeps or none (a slot passing its own cargo over takes
	-- the next candidate, M.select), large and small producers
	local all = {}
	for stem, st in pairs(IND) do all[stem] = st end
	for stem, out in pairs({ forest = "logs", quarry = "stone", clay_pit = "clay", sand_pit = "sand",
		oil_well = "crude_oil", iron_ore_mine = "iron_ore", farm = "grain" }) do
		all[stem] = stocks(nil, { out })
	end
	local stems = {}
	for stem in pairs(all) do stems[#stems + 1] = stem end
	table.sort(stems)
	local kept = { false, slots({ "clay", "chemicals", "plastic", "sheet_metal" }), slots({ "clay", "logs", "chemicals", "rubber" }) }
	-- a kind that replaces the cargo an industry stocks by a substitute,
	-- scaled by factorFor (M.pick, the boost's way): the raise goes by the
	-- substitute itself
	local replacing = setmetatable({
		cargoFor = function(step, st, params, c)
			-- (asked as if it stocked nothing, so its own cargo is in the list)
			local l = pollution.cargoFor(step, {}, params, { industry = type(c) == "table" and c.industry or nil })
			return pollution.pick(l, st, pollution.SUBSTITUTES, nil)
		end,
	}, { __index = pollution })
	local raisedSeen, groupsSeen, scaledSeen = 0, {}, 0
	for _, kind in ipairs({ pollution, replacing }) do
		for _, size in ipairs({ 400000, 3000, 37 }) do
			for _, stem in ipairs(stems) do
				for _, params in ipairs(kept) do
					params = params or nil
					local c = { industry = "industry/" .. stem .. ".con", stocks = all[stem] }
					groupsSeen[pollution.groupOf(params, all[stem], c)] = true
					local prev, prevLot, last, lists = {}, {}, {}, {}
					for step = 1, #pollution.STEPS do
						local list, factors = kind.cargoFor(step, all[stem], params, c)
						lists[step] = {}
						for _, x in ipairs(list) do lists[step][pollution.short(x)] = true end
						for _, f in ipairs(factors or {}) do if f < 1 then scaledSeen = scaledSeen + 1 end end
						local now, nowLot = {}, {}
						for _, x in ipairs(recipe.needs(step, all[stem], production(size), kind, params, c)) do
							local k = pollution.short(x.cargo)
							local where = (kind == replacing and "replacing " or "") .. stem .. " " .. size .. " step " .. step .. " " .. k
							-- never below a lower step, after the lot too
							T.truthy(x.perYear >= (prev[k] or 0), where .. " perYear")
							T.truthy(x.lot * x.rate >= (prevLot[k] or 0), where .. " lot x rate")
							-- the newest slot's cargo of steps 2, 4 and 6: 1.5 times
							-- step - 1's (the large producer, where the lot's
							-- rounding is below the tolerance)
							local before2 = step > 2 and lists[step - 2] or {}
							if step % 2 == 0 and step < 7 and not before2[k] and last[k] and size == 400000 then
								T.near(x.perYear / last[k], 1.5, 0.01, where .. " x1.5")
								raisedSeen = raisedSeen + 1
							elseif step < 7 and last[k] and size == 400000 then
								-- an older slot's cargo, and every cargo of the steps
								-- that add a slot (3 and 5), keeps what step - 1 asked
								T.near(x.perYear / last[k], 1, 0.01, where .. " kept")
							end
							now[k], nowLot[k] = x.perYear, x.lot * x.rate
						end
						last = now
						for k, v in pairs(now) do prev[k] = v end
						for k, v in pairs(nowLot) do prevLot[k] = v end
					end
				end
			end
		end
	end
	for _, g in ipairs({ "A", "B", "C", "D", "raw" }) do T.truthy(groupsSeen[g], "group " .. g .. " tested") end
	T.truthy(raisedSeen > 100, "raised cargo checked: " .. raisedSeen)
	T.truthy(scaledSeen > 0, "a substitute scaled by factorFor was checked")

	-- the lot after the raise (3000 a year: 120 at step 1, a lot of 30):
	-- step 2's lot is rounded from the raised year, step 3's first slot
	-- keeps it
	local mid = production(3000)
	local l1 = recipe.needs(1, IND.furniture_factory, mid, pollution, ref, ctx)[1]
	local l2 = recipe.needs(2, IND.furniture_factory, mid, pollution, ref, ctx)[1]
	local l3 = recipe.needs(3, IND.furniture_factory, mid, pollution, ref, ctx)[1]
	T.eq(l1.lot, 30); T.eq(l2.lot, 45); T.eq(l3.cargo, C("clay")); T.eq(l3.lot, 45)
	-- without the constant (STEP_UP false): D-20261207-09's figures, Lv2 = Lv1
	local flat = setmetatable({ STEP_UP = false }, { __index = pollution })
	local f1 = shares(recipe.needs(1, IND.furniture_factory, production(n), flat, ref, ctx), n)
	local f2 = shares(recipe.needs(2, IND.furniture_factory, production(n), flat, ref, ctx), n)
	T.eq(f2.clay, f1.clay)
	-- the boost keeps its own amounts (no STEP_UP; its figures are fixed by
	-- the tests above)
	T.eq(boost.STEP_UP, nil)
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

T.test("years (U4): the boost's levels 1900 .. 2030, pollution control's from 1910 (D-20261215-01)", function()
	local by, py = {}, {}
	for i, s in ipairs(boost.STEPS) do by[i] = s.year end
	for i, s in ipairs(pollution.STEPS) do py[i] = s.year end
	T.eq(table.concat(by, ","), "1900,1910,1920,1935,1955,1980,2030")
	T.eq(table.concat(py, ","), "1910,1930,1950,1970,1990,2010,2030")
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

-- D-20261210-12: 「%上昇は先程の提案通り - 必要資源数も提案通り - 公害はそのまま」
-- 「OK一緒に増やしてください」 (the raw industries too)
T.test("D-20261210-12: boosts +33% .. +400%, level 5 asks fuel 12%, tools and machines 6% of A, B, C and another mod's works; pollution, D and the upkeep's rule as they were", function()
	local boosts = { 0.33, 0.66, 1.00, 1.50, 2.00, 2.50, 4.00 }
	local pols = { 1.75, 2.75, 3.5, 4.5, 5.25, 6.0, 12.0 }
	for i = 1, 7 do
		T.near(boost.STEPS[i].boost, boosts[i], 1e-12, "boost " .. i)
		T.near(boost.effect(i), 1 + boosts[i], 1e-12)
		T.near(boost.boostFactor(i), boosts[i] + boost.MARK, 1e-12)
		T.near(boost.pollution(i), pols[i], 1e-12, "pollution " .. i .. " unchanged")
		-- the upkeep follows boostFactor (x boost, D-20261116-74's rule):
		-- the same ratio to level 1 as the boosts
		T.near(boost.upkeep(i, 1) / boost.upkeep(1, 1), boosts[i] / boosts[1], 1e-4, "upkeep ratio " .. i)
	end
	-- no new boostFactor is taken for a level of before (0.15 / 0.30 / 0.45)
	for i = 1, 7 do T.eq(boost.legacyLevel(boost.boostFactor(i)), nil, "level " .. i .. " not legacy") end
	local n = 400000
	local rules = production(n)
	local mod = stocks({ "logs" }, { "x" })
	local works = {
		{ "steel_mill", IND.steel_mill, { industry = "industry/steel_mill.con" }, mat("bricks") },
		{ "food_factory", IND.food_factory, { industry = "industry/food_factory.con" } },
		{ "saw_mill", IND.saw_mill, { industry = "industry/saw_mill.con" }, mat("cement") },
		{ "another mod's", mod, { industry = "othermod::/industries/x/x.script@updateFn", stocks = mod }, mat("bricks") },
	}
	local function sum(t)
		local s = 0
		for _, v in pairs(t) do s = s + v end
		return s
	end
	for _, x in ipairs(works) do
		local name, st, ctx, params = x[1], x[2], x[3], x[4]
		local s4 = shares(recipe.needs(4, st, rules, boost, params, ctx), n)
		local s5 = shares(recipe.needs(5, st, rules, boost, params, ctx), n)
		local s6 = shares(recipe.needs(6, st, rules, boost, params, ctx), n)
		T.near(s5.fuel, 0.12, 1e-4, name .. " fuel 5"); T.near(s5.tools, 0.06, 1e-4, name .. " tools 5"); T.near(s5.machines, 0.06, 1e-4, name .. " machines 5")
		T.near(s5.fuel / s5.tools, 2, 1e-9, "2:1:1"); T.near(s5.tools, s5.machines, 1e-12)
		T.truthy(sum(s5) >= sum(s4), name .. ": level 4 -> 5 asks no less in all (" .. sum(s4) .. " -> " .. sum(s5) .. ")")
		-- level 6 keeps the formula: fuel 0.24 / 12 x 8, tools and machines
		-- kept at level 5's by KEEPS_LOWER
		T.near(s6.fuel, 0.16, 1e-4, name .. " fuel 6"); T.near(s6.tools, 0.06, 1e-4); T.near(s6.machines, 0.06, 1e-4)
	end
	-- group D (the machine works) as it was: fuel, chemicals, glass 8% each
	for _, stem in ipairs({ "tool_factory", "machine_factory" }) do
		local d5 = shares(recipe.needs(5, IND[stem], rules, boost, nil, { industry = "industry/" .. stem .. ".con" }), n)
		T.near(d5.fuel, 0.08, 1e-4, stem); T.near(d5.chemicals or d5.glass, 0.08, 1e-4, stem)
		T.eq(d5.tools, nil); T.eq(d5.machines, nil)
	end
	T.eq(boost.sharesFor(5, "D"), nil); T.eq(boost.sharesFor(4, "B"), nil); T.eq(boost.sharesFor(6, "A"), nil); T.eq(boost.sharesFor(9, "A"), nil)
end)

-- The aom-design reading (D-20261210-12): Bewdley saw mill (group C, its
-- material cement), 1978: level 4 cement 52, coal 72, level 5's preview
-- fuel 52, tools 12, machines 12 before. A yearly production of 660 gives
-- all of them, and the new level 5 fuel 80, tools 40, machines 40, level 6
-- fuel 104, tools 40, machines 40.
T.test("D-20261210-12: the saw mill of the test play (production 660 a year): level 5 80 / 40 / 40, level 6 104 / 40 / 40", function()
	local rules = production(660)
	local ctx = { industry = "industry/saw_mill.con" }
	local function per(step)
		local out = {}
		for _, x in ipairs(recipe.needs(step, IND.saw_mill, rules, boost, mat("cement"), ctx)) do out[pollution.short(x.cargo)] = x.perYear end
		return out
	end
	local l4, l5, l6 = per(4), per(5), per(6)
	T.eq(l4.cement, 52); T.eq(l4.coal, 72)
	T.eq(l5.fuel, 80); T.eq(l5.tools, 40); T.eq(l5.machines, 40)
	T.eq(l6.fuel, 104); T.eq(l6.tools, 40); T.eq(l6.machines, 40)
end)

-- D-20261210-12 addendum 1 (「B」): at levels 3 to 6 the share of a cargo
-- the works stocks itself goes to the cargo left, in their ratio, so the
-- level asks in all what a works that stocks none of it does. Not the
-- seventh, not the first two (their material goes on to the next
-- candidate), not pollution control, not the raw industries' food.
local function sumOf(t)
	local s = 0
	for _, v in pairs(t) do s = s + v end
	return s
end
local function levels(stem, params, n, st)
	st = st or IND[stem]
	local out = {}
	for step = 1, #boost.STEPS do
		out[step] = shares(recipe.needs(step, st, production(n), boost, params, { industry = "industry/" .. stem .. ".con", stocks = st }), n)
	end
	return out
end

T.test("reassign (D-20261210-12 addendum 1): a refinery's level 5 and 6 ask tools and machines 12% each, no less in all than level 4; level 7 not reassigned", function()
	local r = levels("oil_refinery", mat("bricks"), 400000)
	T.near(r[4].bricks, 0.08, 1e-4); T.near(r[4].coal, 0.16 / 24 * 16, 1e-4)
	T.near(r[5].tools, 0.12, 1e-4); T.near(r[5].machines, 0.12, 1e-4); T.eq(r[5].fuel, nil)
	T.near(sumOf(r[5]), 0.24, 1e-4, "level 5: the whole 24% of a works without fuel of its own")
	T.truthy(sumOf(r[5]) >= sumOf(r[4]), "level 4 -> 5 asks no less in all")
	-- level 6: the formula's 24% (fuel 16, tools 4, machines 4) all to
	-- tools and machines, 12% each (as level 5's, KEEPS_LOWER after it)
	T.near(r[6].tools, 0.12, 1e-4); T.near(r[6].machines, 0.12, 1e-4); T.eq(r[6].fuel, nil)
	-- level 7: the formula's (tools and machines 0.72 / 13 x 2 = 11.1%)
	-- not raised, kept at level 6's 12% by KEEPS_LOWER only; vehicles 5.5%
	T.near(r[7].tools, 0.12, 1e-4); T.near(r[7].machines, 0.12, 1e-4)
	T.near(r[7].vehicles, 0.72 / 13, 1e-4); T.eq(r[7].fuel, nil)
	T.eq(boost.REASSIGN[7], nil); T.eq(boost.REASSIGN[1], nil); T.eq(boost.REASSIGN[2], nil)
end)

-- Maidstone Oil Refinery of aom_e2e_20261210_boost_up (685.48 a year):
-- level 4 bricks 56, coal 72 (as measured), level 5 tools and machines
-- about 82 each (12%) in place of the 40 each measured
T.test("reassign: Maidstone's refinery (production 685 a year): level 4 56 / 72 as measured, level 5 and 6 tools and machines 12% each", function()
	local n = 685
	local function per(step)
		local out = {}
		for _, x in ipairs(recipe.needs(step, IND.oil_refinery, production(n), boost, mat("bricks"), { industry = "industry/oil_refinery.con" })) do out[pollution.short(x.cargo)] = x.perYear end
		return out
	end
	local l4, l5, l6 = per(4), per(5), per(6)
	T.eq(l4.bricks, 56); T.eq(l4.coal, 72)
	T.truthy(math.abs(l5.tools - 0.12 * n) <= 2, "tools " .. l5.tools); T.eq(l5.tools, l5.machines)
	T.eq(l6.tools, l5.tools); T.eq(l6.machines, l5.machines)
	T.truthy(l5.tools + l5.machines > l4.bricks + l4.coal, "level 5 asks more in all than level 4")
end)

T.test("reassign: a steel mill's building material 8% at level 3 and 16% at level 4 (its coal's share); levels 1 and 2 as before", function()
	local s = levels("steel_mill", mat("bricks"), 400000)
	T.near(s[1].bricks, 0.04, 1e-4); T.near(s[2].bricks, 0.08, 1e-4)
	T.near(s[3].bricks, 0.08, 1e-4); T.eq(s[3].coal, nil)
	T.near(s[4].bricks, 0.16, 1e-4); T.eq(s[4].coal, nil)
	-- its fifth and sixth: it stocks no fuel, tools nor machines (as before)
	T.near(s[5].fuel, 0.12, 1e-4); T.near(s[5].tools, 0.06, 1e-4)
	-- a brickworks' material at levels 1 and 2 goes on to the next candidate
	-- (cement), not reassigned
	local b = levels("bricks_works", mat("cement"), 400000)
	T.near(b[1].cement, 0.04, 1e-4); T.near(b[2].cement, 0.08, 1e-4); T.eq(b[1].bricks, nil)
end)

-- the works that stock none of a level's cargo: the same amounts as
-- before this change (the formula and D-20261210-12's level 5)
T.test("reassign: a works that stocks none of the lists asks as before (saw mill, food factory, tool factory, furniture factory)", function()
	local n = 400000
	local saw = levels("saw_mill", mat("cement"), n)
	local want = {
		{ cement = 0.04 }, { cement = 0.08 }, { cement = 0.08, coal = 0.08 / 24 * 16 },
		{ cement = 0.08, coal = 0.16 / 24 * 16 }, { fuel = 0.12, tools = 0.06, machines = 0.06 },
		{ fuel = 0.16, tools = 0.06, machines = 0.06 }, { fuel = 0.72 / 13 * 8, tools = 0.72 / 13 * 2, machines = 0.72 / 13 * 2, vehicles = 0.72 / 13 },
	}
	for i, w in ipairs(want) do
		for k, v in pairs(w) do
			-- level 7's tools and machines: KEEPS_LOWER's 6% under the formula's 11.1%
			T.near(saw[i][k], v, 1e-4, "saw mill " .. i .. " " .. k)
		end
		local c = 0
		for _ in pairs(saw[i]) do c = c + 1 end
		local wc = 0
		for _ in pairs(w) do wc = wc + 1 end
		T.eq(c, wc, "saw mill " .. i .. ": the cargo asked")
	end
	for _, stem in ipairs({ "food_factory", "tool_factory", "furniture_factory" }) do
		for step = 3, 6 do
			local _, _, o = boost.cargoFor(step, IND[stem], mat("bricks"), { industry = "industry/" .. stem .. ".con", stocks = IND[stem] })
			T.eq(o and o.shares, boost.sharesFor(step, require("hummer_age_of_mobility::/features/industry_upgrades/groups.lua").of("industry/" .. stem .. ".con")), stem .. " " .. step .. ": no shares of its own")
		end
	end
	-- the base game's processing works with a cargo of their own at levels
	-- 3 to 6: the refinery (fuel) and the steel mill (coal), no other
	local hit = {}
	for stem, st in pairs(IND) do
		for step = 3, 6 do
			local list = boost.cargoFor(step, st, mat("bricks"), { industry = "industry/" .. stem .. ".con", stocks = st })
			local all = boost.listFor(step, boost.groupOf(st, { industry = "industry/" .. stem .. ".con", stocks = st }))
			if #list < #all and stem ~= "coal_mine" then hit[stem] = true end
		end
	end
	local names_ = {}
	for k in pairs(hit) do names_[#names_ + 1] = k end
	table.sort(names_)
	T.eq(table.concat(names_, ","), "oil_refinery,steel_mill")
end)

T.test("reassign: nothing left (every cargo of the level the works' own) asks nothing; reassigned() keeps the ratio", function()
	-- another mod's works (group other) that stocks fuel, tools and machines
	local st = stocks({ "logs", "tools" }, { "fuel", "machines" })
	local ctx = { industry = "othermod::/industries/x/x.script@updateFn", stocks = st }
	T.eq(#boost.cargoFor(5, st, mat("bricks"), ctx), 0)
	T.eq(#recipe.needs(5, st, production(400000), boost, mat("bricks"), ctx), 0)
	T.eq(#boost.cargoFor(6, st, mat("bricks"), ctx), 0)
	-- the same works without the machines: tools ... no, fuel and tools of
	-- its own leave machines the whole 24%
	local st2 = stocks({ "logs", "tools" }, { "fuel" })
	local ctx2 = { industry = "othermod::/industries/x/x.script@updateFn", stocks = st2 }
	local m5 = shares(recipe.needs(5, st2, production(400000), boost, mat("bricks"), ctx2), 400000)
	T.near(m5.machines, 0.24, 1e-4); T.eq(m5.tools, nil); T.eq(m5.fuel, nil)
	-- the formula's ratio kept: B's level 6 without tools: fuel 16 and
	-- machines 4 -> x 24 / 20
	local r = boost.reassigned(6, { C("fuel"), C("machines") }, { C("tools") }, nil)
	T.near(r.fuel, 0.16 * 1.2, 1e-9); T.near(r.machines, 0.04 * 1.2, 1e-9)
	T.near(r.fuel / r.machines, 4, 1e-9)
end)

T.test("reassign: pollution control and the raw industries' food are not touched", function()
	-- pollution control's cargo of a refinery: as pollution.cargoFor hands it
	-- (no shares from the boost)
	for step = 1, 7 do
		local _, _, o = pollution.cargoFor(step, IND.oil_refinery, nil, { industry = "industry/oil_refinery.con", stocks = IND.oil_refinery })
		T.eq(type(o) == "table" and o.shares or nil, nil, "pollution control " .. step)
	end
	-- the raw bridge of before U6 (a coal mine's coal at levels 3 and 4):
	-- left out, nothing reassigned
	for step = 3, 6 do
		local list, _, o = boost.cargoFor(step, IND.coal_mine, nil, { industry = "industry/coal_mine.con", stocks = IND.coal_mine })
		if type(o) == "table" and o.workers then
			T.eq(o.shares, nil)
		else
			T.eq(type(o) == "table" and o.shares or nil, boost.sharesFor(step, "raw"), "raw bridge " .. step)
		end
		T.truthy(type(list) == "table")
	end
end)
