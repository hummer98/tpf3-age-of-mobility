-- industry_upgrades on the maps of the start (D-20261120-26, the choice
-- 「開始時にある貨物から並べ直す」): models of the e2e's 12 new maps
-- (2026-11-20: which industries a new map
-- of each climate has at the start) and of every industry a climate may
-- have, with the base game's stocks (base/content/industries/*.con.lua,
-- build 40444). Checked as the game script chooses (choice.resolve with
-- the map's makers and the climate's cargo types, as choiceParams hands
-- them): the boost's first two levels and pollution control's first step
-- ask only cargo made from the start, for every industry of every
-- climate, and the first step's cargo is the plan's table (aom-design's
-- reckoning: processing clay in the temperate and dry climates, stone in
-- the subarctic, logs in the tropics, the saw mill fertilizer; raw clay,
-- stone or chemicals).
local T = ...

local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local C = pollution.cargo

-- the base game's stocks: inputs (a raw industry's are its vanilla
-- booster's), outputs
local STOCKS = {
	brewery = { { "grain", "glass" }, { "beverages" } },
	bricks_works = { { "clay" }, { "bricks" } },
	cement_plant = { { "stone" }, { "cement" } },
	chemical_plant = { { "chemicals" }, { "dyes", "plastic" } },
	food_factory = { { "fish", "meat", "sheet_metal" }, { "tinned_food" } },
	furniture_factory = { { "planks", "glass" }, { "furniture" } },
	glass_works = { { "sand" }, { "glass" } },
	livestock_farm = { { "grain" }, { "meat", "wool" } },
	machine_factory = { { "steel", "plastic" }, { "machines" } },
	oil_refinery = { { "crude_oil" }, { "fuel", "chemicals", "fertilizer" } },
	paper_mill = { { "sawdust" }, { "paper" } },
	printing_press = { { "paper", "dyes" }, { "books" } },
	saw_mill = { { "logs" }, { "planks", "sawdust" } },
	steel_mill = { { "iron_ore", "coal" }, { "steel", "sheet_metal" } },
	textile_factory = { { "fabric", "dyes" }, { "clothes" } },
	tire_factory = { { "rubber" }, { "tires" } },
	tool_factory = { { "planks", "plastic" }, { "tools" } },
	vehicle_factory = { { "tires", "sheet_metal", "machines" }, { "vehicles" } },
	weaving_mill = { { "wool" }, { "fabric" } },
	clay_pit = { { "tools" }, { "clay" } },
	coal_mine = { { "tools" }, { "coal" } },
	cotton_farm = { { "fertilizer" }, { "wool" } },
	farm = { { "fertilizer" }, { "vegetables", "grain" } },
	fishing_grounds = { { "tools" }, { "fish" } },
	forest = { { "machines" }, { "logs" } },
	iron_ore_mine = { { "machines" }, { "iron_ore" } },
	oil_platform = { { "machines" }, { "crude_oil" } },
	oil_well = { { "machines" }, { "crude_oil" } },
	quarry = { { "tools" }, { "stone" } },
	rubber_farm = { { "fertilizer" }, { "rubber" } },
	sand_excavator = { { "machines" }, { "sand" } },
	sand_pit = { { "tools" }, { "sand" } },
}

local function words(s)
	local out = {}
	for w in s:gmatch("%S+") do out[#out + 1] = w end
	return out
end

-- Per climate: every industry it may have (the plan's table of the first
-- step: its processing and raw industries), what a new map has at the
-- start (the e2e's industries, the same kinds on every map of a climate),
-- and the candidates with no cargo type there (the plan's lists of each
-- climate's cargo; such a stock is never built, choiceParams' typed).
local A_WORKS = "chemical_plant furniture_factory glass_works oil_refinery saw_mill steel_mill machine_factory tool_factory vehicle_factory"
local CLIMATES = {
	temperate = {
		industries = words("brewery bricks_works food_factory livestock_farm textile_factory weaving_mill " .. A_WORKS
			.. " clay_pit coal_mine cotton_farm farm fishing_grounds forest iron_ore_mine oil_platform oil_well quarry sand_excavator sand_pit"),
		start = words("bricks_works fishing_grounds farm saw_mill oil_platform oil_refinery clay_pit forest livestock_farm"),
		untyped = words("cement paper sawdust rubber tires books"),
	},
	dry = {
		industries = words("brewery bricks_works food_factory livestock_farm textile_factory weaving_mill " .. A_WORKS
			.. " clay_pit coal_mine farm forest iron_ore_mine oil_platform oil_well quarry sand_pit"),
		start = words("bricks_works farm saw_mill oil_platform oil_refinery clay_pit forest livestock_farm oil_well"),
		untyped = words("cement paper sawdust rubber tires books"),
	},
	tropical = {
		industries = words("food_factory livestock_farm textile_factory weaving_mill tire_factory " .. A_WORKS
			.. " coal_mine cotton_farm farm fishing_grounds forest iron_ore_mine oil_platform oil_well quarry rubber_farm sand_excavator sand_pit"),
		start = words("fishing_grounds farm saw_mill oil_platform oil_refinery forest livestock_farm"),
		untyped = words("clay cement paper sawdust books"),
	},
	subarctic = {
		industries = words("brewery cement_plant food_factory livestock_farm paper_mill printing_press textile_factory weaving_mill " .. A_WORKS
			.. " coal_mine farm fishing_grounds forest iron_ore_mine oil_platform oil_well sand_excavator sand_pit quarry"),
		start = words("cement_plant fishing_grounds quarry farm saw_mill oil_platform oil_refinery forest livestock_farm oil_well"),
		untyped = words("clay bricks rubber tires"),
	},
}

-- the plan's table: pollution control's first step at the start, and the
-- boost's first levels' building material (A and C), by climate; the
-- exceptions by industry
local FIRST = {
	temperate = { processing = "clay", raw = "clay", except = { bricks_works = "logs", clay_pit = "chemicals" } },
	dry = { processing = "clay", raw = "clay", except = { bricks_works = "logs", clay_pit = "chemicals" } },
	subarctic = { processing = "stone", raw = "stone", except = { cement_plant = "logs", quarry = "chemicals" } },
	tropical = { processing = "logs", raw = "chemicals", except = { saw_mill = "fertilizer" } },
}
local MATERIAL = {
	temperate = { A = "bricks", C = "bricks", except = { bricks_works = "planks" } },
	dry = { A = "bricks", C = "bricks", except = { bricks_works = "planks" } },
	subarctic = { A = "cement", C = "cement", except = { cement_plant = "planks" } },
	tropical = { A = "planks", C = "chemicals", except = {} },
}

local function stocksOf(stem, untyped)
	local out = {}
	local s = STOCKS[stem]
	for i, list in ipairs(s) do
		for _, n in ipairs(list) do
			-- a cargo the climate has no type of is not built (the engine
			-- strips it from the construction's stocks)
			if not untyped[n] then out[#out + 1] = { type = i == 1 and "INPUT_STOCK" or "OUTPUT_STOCK", cargoType = C(n) } end
		end
	end
	return out
end

local function set(list)
	local out = {}
	for _, n in ipairs(list) do out[n] = true end
	return out
end

-- the climate's model: made (the outputs of its start industries), typed
local function model(name)
	local cl = CLIMATES[name]
	local untyped = set(cl.untyped)
	local made = {}
	for _, stem in ipairs(cl.start) do
		for _, n in ipairs(STOCKS[stem][2]) do
			if not untyped[n] then made[n] = true end
		end
	end
	return {
		untyped = untyped, made = made,
		madeFn = function(c) return made[pollution.short(c)] == true and not untyped[pollution.short(c)] end,
		typed = function(k) return not untyped[k] end,
	}
end

-- as choiceParams resolves an industry of the map (nothing kept yet)
local function resolve(m, stem, b, p)
	local own = stocksOf(stem, m.untyped)
	return choice.resolve({ group = (groups.of(stem, own)), listGroup = boost.groupOf(own, { industry = stem, stocks = own }),
		stocks = own, kept = {}, boost = b, pollution = p, made = m.madeFn, allowed = m.typed }), own
end

-- the boost's cargo of a level as built (its list, the material resolved,
-- its own left out: boost.cargoFor's rule)
local function boostCargo(stem, level, material, own)
	local mine = {}
	for _, st in ipairs(own) do mine[pollution.short(st.cargoType)] = true end
	local out = {}
	for _, c in ipairs(boost.listFor(level, boost.groupOf(own, { industry = stem, stocks = own }))) do
		local k = c == boost.MATERIAL and material or pollution.short(c)
		if k and not mine[k] then out[#out + 1] = k end
	end
	return out
end

T.test("start maps: the models hold together (every industry known, the start's among the climate's, stocks known)", function()
	for name, cl in pairs(CLIMATES) do
		local all = set(cl.industries)
		for _, stem in ipairs(cl.industries) do
			T.truthy(STOCKS[stem], name .. ": stocks of " .. stem)
			T.truthy(groups.known(stem), name .. ": " .. stem .. " in groups.lua's table")
		end
		for _, stem in ipairs(cl.start) do T.truthy(all[stem], name .. ": " .. stem .. " of the climate") end
		-- the e2e's: no sand, no coal at the start of any map (why the orders were swapped)
		local m = model(name)
		T.eq(m.made.sand, nil, name); T.eq(m.made.coal, nil, name)
		T.truthy(m.made.logs and m.made.chemicals and m.made.planks and m.made.fuel and m.made.fertilizer, name)
	end
	-- the start's everywhere is what the construction script counts as made
	for k in pairs(pollution.START_MADE) do
		for name in pairs(CLIMATES) do T.truthy(model(name).made[k], name .. ": " .. k .. " made at every start") end
	end
end)

T.test("start maps: in every climate every industry can buy the boost's levels 1-2 and pollution control's first step from the start", function()
	for name, cl in pairs(CLIMATES) do
		local m = model(name)
		for _, stem in ipairs(cl.industries) do
			for _, level in ipairs({ 1, 2 }) do
				local res, own = resolve(m, stem, level, 0)
				local list = boostCargo(stem, level, res.material, own)
				T.truthy(#list > 0, name .. " " .. stem .. ": level " .. level .. " asks a cargo")
				for _, k in ipairs(list) do
					T.truthy(m.made[k], name .. " " .. stem .. ": level " .. level .. "'s " .. k .. " made from the start")
				end
				T.eq(next(res.unmade), nil, name .. " " .. stem .. ": nothing greyed")
			end
			-- pollution control's first step, the boost not fitted (its
			-- material passed over all the same) and fitted at level 2
			for _, b in ipairs({ 0, 2 }) do
				local res = resolve(m, stem, b, 1)
				T.eq(#res.list, 1, name .. " " .. stem .. ": one cargo")
				T.truthy(m.made[res.list[1]], name .. " " .. stem .. ": step 1's " .. tostring(res.list[1]) .. " made from the start")
				T.eq(next(res.unmade), nil, name .. " " .. stem)
			end
		end
	end
end)

T.test("start maps: the first step's cargo and the building material as the plan's table (clay, stone, logs; the saw mill fertilizer)", function()
	for name, cl in pairs(CLIMATES) do
		local m = model(name)
		local want, mat = FIRST[name], MATERIAL[name]
		for _, stem in ipairs(cl.industries) do
			local g = groups.known(stem)
			local res = resolve(m, stem, 1, 1)
			local first = want.except[stem] or (g == groups.RAW and want.raw or want.processing)
			T.eq(res.slots[1], first, name .. " " .. stem .. ": step 1")
			if g == "A" or g == "C" then
				T.eq(res.material, mat.except[stem] or mat[g], name .. " " .. stem .. ": the building material")
			else
				T.eq(res.material, nil, name .. " " .. stem .. ": no building material (" .. g .. ")")
			end
		end
	end
end)

T.test("start maps: the construction script's guess without the map is a cargo every start makes (logs for most, START_MADE)", function()
	-- an industry of every climate rebuilt with no keys (a rebuild not of
	-- ours): pollution control's first slot as choice.build guesses it
	for _, stem in ipairs({ "steel_mill", "coal_mine", "brewery", "saw_mill", "forest" }) do
		local own = stocksOf(stem, {})
		local res = choice.build({}, own, { industry = stem, stocks = own }, { pollution = 1 })
		T.truthy(pollution.START_MADE[res.list[1]], stem .. ": " .. tostring(res.list[1]))
		T.truthy(pollution.EVERY_CLIMATE[res.list[1]], stem .. ": a cargo of every climate")
	end
	local own = stocksOf("forest", {})
	-- the forest's logs its own: chemicals (the raw table: clay, stone and
	-- sand made by no start)
	T.eq(choice.build({}, own, { industry = "forest", stocks = own }, { pollution = 1 }).list[1], "chemicals")
	own = stocksOf("steel_mill", {})
	T.eq(choice.build({}, own, { industry = "steel_mill", stocks = own }, { pollution = 1 }).list[1], "logs")
	-- a saw mill: planks its own, sand made by no start: chemicals its material
	own = stocksOf("saw_mill", {})
	T.eq(choice.build({}, own, { industry = "saw_mill", stocks = own }, { boost = 1 }).material, "chemicals")
end)
