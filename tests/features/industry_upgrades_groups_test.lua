-- industry_upgrades/groups.lua (D-20261120-26): the industries' groups by
-- their file's stem, another mod's industry by its stocks, the cargo's
-- tiers and their weights.
local T = ...

T.fresh()
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local function C(name) return "::/cargos/" .. name .. "/" .. name .. ".cargo" end

T.test("groups: the plan's 19 processing industries in four groups", function()
	local want = {
		A = { "oil_refinery", "steel_mill", "glass_works", "bricks_works", "cement_plant", "chemical_plant" },
		B = { "food_factory", "livestock_farm", "weaving_mill", "textile_factory", "brewery", "paper_mill", "printing_press", "tire_factory" },
		C = { "saw_mill", "furniture_factory" },
		D = { "tool_factory", "machine_factory", "vehicle_factory" },
	}
	local n = 0
	for g, list in pairs(want) do
		for _, stem in ipairs(list) do
			T.eq(groups.known(stem), g, stem)
			T.truthy(groups.processing(groups.known(stem)), stem)
			n = n + 1
		end
	end
	T.eq(n, 19)
	local counted = 0
	for _, g in pairs(groups.INDUSTRIES) do if groups.processing(g) then counted = counted + 1 end end
	T.eq(counted, 19, "no other processing industry in the table")
end)

T.test("groups: the base game's raw industries are raw", function()
	for _, stem in ipairs({ "clay_pit", "coal_mine", "cotton_farm", "farm", "fishing_grounds", "forest", "iron_ore_mine",
		"oil_platform", "oil_well", "quarry", "rubber_farm", "sand_excavator", "sand_pit", "strawberry_farm" }) do
		T.eq(groups.known(stem), groups.RAW, stem)
		T.eq(groups.processing(groups.RAW), false)
	end
end)

T.test("groups: the stem of a script reference, a con file name, a bare name", function()
	T.eq(groups.stem("::/industries/steel_mill/steel_mill.script@updateFn"), "steel_mill")
	T.eq(groups.stem("industry/steel_mill.con"), "steel_mill")
	T.eq(groups.stem("::/industries/steel_mill/steel_mill.con"), "steel_mill")
	T.eq(groups.stem("hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.script@updateFn"), "strawberry_farm")
	T.eq(groups.stem("industry\\saw_mill.con"), "saw_mill")
	T.eq(groups.stem("saw_mill"), "saw_mill")
	-- our wrapper's entry, a resource-like table
	T.eq(groups.stem({ original = "::/industries/tool_factory/tool_factory.script@updateFn" }), "tool_factory")
	T.eq(groups.stem({ fileName = "industry/brewery.con" }), "brewery")
	T.eq(groups.stem(nil), nil)
	T.eq(groups.stem(""), nil)
	T.eq(groups.stem(42), nil)
	T.eq(groups.stem({}), nil)
	T.eq(groups.stem("::/industries/x/"), nil)
	-- an exact stem only: "farm" is not "strawberry_farm"'s
	T.eq(groups.known("big_farm"), nil)
end)

T.test("groups: of() by the stem, from the script reference and the file name alike", function()
	T.eq(groups.of("::/industries/oil_refinery/oil_refinery.script@updateFn"), "A")
	T.eq(select(2, groups.of("::/industries/oil_refinery/oil_refinery.script@updateFn")), "table")
	T.eq(groups.of("industry/oil_refinery.con"), "A")
	T.eq(groups.of("industry/brewery.con"), "B")
	T.eq(groups.of("industry/furniture_factory.con"), "C")
	T.eq(groups.of("industry/vehicle_factory.con"), "D")
	T.eq(groups.of("industry/coal_mine.con"), "raw")
	-- the table wins over the stocks (a known raw industry with input stocks)
	T.eq(groups.of("industry/coal_mine.con", { { type = "INPUT_STOCK", cargoType = C("tools") } }), "raw")
end)

T.test("groups: another mod's industry: raw without inputs, B with", function()
	local ref = "othermod::/industries/copper_smelter/copper_smelter.script@updateFn"
	T.eq(groups.known(ref), nil)
	local g, how = groups.of(ref, { { type = "INPUT_STOCK", cargoType = "othermod::/cargos/copper_ore/copper_ore.cargo" },
		{ type = "OUTPUT_STOCK", cargoType = "othermod::/cargos/copper/copper.cargo" } })
	T.eq(g, "B"); T.eq(how, "inputs")
	g, how = groups.of(ref, { { type = "OUTPUT_STOCK", cargoType = "othermod::/cargos/copper_ore/copper_ore.cargo" } })
	T.eq(g, "raw"); T.eq(how, "no inputs")
	-- nothing known: raw
	T.eq(groups.of(nil), "raw")
	T.eq(groups.of(nil, nil), "raw")
	T.eq(groups.of(ref, {}), "raw")
	T.eq(groups.of(ref, "not a table"), "raw")
	T.eq(groups.of(ref, { false, 3, {} }), "raw")
	-- unknown with no reference at all, but input stocks: B
	T.eq(groups.of(nil, { { type = "INPUT_STOCK", cargoType = C("logs") } }), "B")
end)

T.test("groups: an input only a booster uses is no input (a modded mine's tools)", function()
	local ref = "othermod::/industries/gold_mine/gold_mine.script@updateFn"
	local stocks = { { type = "INPUT_STOCK", cargoType = C("tools") }, { type = "OUTPUT_STOCK", cargoType = "othermod::/cargos/gold/gold.cargo" } }
	local rules = { { input = { { 0 } }, output = { gold = 4 }, capacity = 10 }, { input = { { 2 } }, output = {}, capacity = 4, booster = true } }
	T.eq(groups.of(ref, stocks, rules), "raw")
	-- without its rules any input stock counts
	T.eq(groups.of(ref, stocks), "B")
	-- a production rule using the second input stock
	local stocks2 = { { type = "INPUT_STOCK", cargoType = C("tools") }, { type = "INPUT_STOCK", cargoType = C("coal") },
		{ type = "OUTPUT_STOCK", cargoType = C("steel") } }
	local rules2 = { { input = { { 0, 3 } }, output = {}, capacity = 10 }, { input = { { 2, 0 } }, output = {}, capacity = 4, booster = true } }
	T.eq(groups.of(ref, stocks2, rules2), "B")
	-- rules that are not tables are skipped
	T.eq(groups.of(ref, stocks, { "x", false }), "raw")
end)

T.test("groups: a stock type the game hands as an enum, with isInput", function()
	local ref = "othermod::/industries/x/x.con"
	local stocks = { { type = 7, cargoType = C("logs") } }
	T.eq(groups.of(ref, stocks), "raw")
	T.eq(groups.of(ref, stocks, nil, function(st) return st.type == 7 end), "B")
end)

T.test("groups: tiers of the cargo (raw 0 .. vehicles 4) and their weights", function()
	local want = {
		[0] = { "grain", "sand", "fish", "vegetables", "logs", "rubber", "crude_oil", "iron_ore", "coal", "clay", "stone" },
		[1] = { "fertilizer", "sawdust", "meat", "sheet_metal", "steel", "planks", "cement", "chemicals", "fuel", "wool", "glass", "bricks", "tires" },
		[2] = { "dyes", "beverages", "fabric", "tinned_food", "plastic", "furniture", "paper" },
		[3] = { "machines", "clothes", "tools", "books" },
		[4] = { "vehicles" },
	}
	for t, list in pairs(want) do
		for _, c in ipairs(list) do
			T.eq(groups.tier(c), t, c)
			T.eq(groups.tier(C(c)), t, C(c))
		end
	end
	T.eq(groups.weight(C("vehicles")), 1)
	T.eq(groups.weight(C("tools")), 2)
	T.eq(groups.weight(C("plastic")), 4)
	T.eq(groups.weight(C("planks")), 8)
	T.eq(groups.weight(C("sand")), 16)
	-- a weight halves with each tier up
	for t = 1, 4 do T.eq(groups.WEIGHTS[t] * 2, groups.WEIGHTS[t - 1]) end
	T.eq(groups.tier("hummer_age_of_mobility::/cargos/strawberries/strawberries.cargo"), 0)
end)

T.test("groups: every base game cargo has a tier", function()
	-- base/content/cargos (build 40444), passengers and the shared folders left out
	for _, c in ipairs({ "beverages", "books", "bricks", "cement", "chemicals", "clay", "clothes", "coal", "crude_oil", "dyes",
		"fabric", "fertilizer", "fish", "fuel", "furniture", "glass", "grain", "iron_ore", "logs", "machines", "meat", "paper",
		"planks", "plastic", "rubber", "sand", "sawdust", "sheet_metal", "steel", "stone", "tinned_food", "tires", "tools",
		"vegetables", "vehicles", "wool" }) do
		T.truthy(groups.tier(c) ~= nil, c)
	end
end)

T.test("groups: unknown, nil and odd cargo have no tier nor weight", function()
	T.eq(groups.tier(nil), nil)
	T.eq(groups.tier("othermod::/cargos/copper/copper.cargo"), nil)
	T.eq(groups.weight("othermod::/cargos/copper/copper.cargo"), nil)
	T.eq(groups.weight(nil), nil)
	T.eq(groups.tier(12), nil)
	T.eq(groups.tier({}), nil)
	T.eq(groups.short(nil), nil)
	T.eq(groups.short("::/cargos/steel/steel.cargo"), "steel")
end)
