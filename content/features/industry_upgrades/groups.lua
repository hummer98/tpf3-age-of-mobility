-- The industries' groups and the cargo's tiers the upgrades' cargo is
-- chosen and sized by (D-20261120-26, the plan of
-- boost_material_proposal2_by_climate.html).
--
-- Groups: the 19 processing industries in four, so that the boost's
-- levels can be named after what each kind of works would build and ask
-- the same cargo within a group (D-20261120-26: alike within a group):
--   A  materials and chemicals: refinery, steel mill, glass works,
--      brickworks, cement plant, chemical plant
--   B  food, textiles and paper: food factory (tinned food), livestock
--      farm, weaving mill, textile factory, brewery, paper mill, printing
--      press, tire factory
--   C  woodwork: saw mill, furniture factory
--   D  machinery: tool, machine and vehicle factory (they make the tools,
--      machines and vehicles the others are asked for)
--   raw  the raw industries (mines, farms, wells; their boost is to work
--      through workers and food, D-20261120-26 item 8)
-- An industry is found by the stem of its script or construction file
-- ("::/industries/steel_mill/steel_mill.script@updateFn" and
-- "industry/steel_mill.con" both "steel_mill"), so the construction script
-- (wrap.run's own.original) and the game script tell it alike, with no
-- game API. Another mod's industry is not in the table: it counts as raw
-- without input stocks a production rule uses, else as B (the plain
-- default: one cargo of every climate, planks, at the first levels).
--
-- Tiers: the most times a cargo has been processed (raw 0, vehicles 4); a
-- cargo made in more than one way takes the higher (wool 1, from the
-- livestock farm). The upgrades ask more of a lower tier, twice per tier
-- (WEIGHTS, D-20261120-26 item 1). From the base game's
-- con.lua recipes (the plan's table), not read from the game.
-- Pure data and functions: no game API.
local M = {}

M.A, M.B, M.C, M.D, M.RAW = "A", "B", "C", "D", "raw"
-- the processing groups (the boost's group tables), raw left out
M.PROCESSING = { A = true, B = true, C = true, D = true }

-- the base game's industries (base/content/industries/<stem>) and AoM's own
M.INDUSTRIES = {
	oil_refinery = "A", steel_mill = "A", glass_works = "A", bricks_works = "A",
	cement_plant = "A", chemical_plant = "A",
	food_factory = "B", livestock_farm = "B", weaving_mill = "B", textile_factory = "B",
	brewery = "B", paper_mill = "B", printing_press = "B", tire_factory = "B",
	saw_mill = "C", furniture_factory = "C",
	tool_factory = "D", machine_factory = "D", vehicle_factory = "D",
	clay_pit = "raw", coal_mine = "raw", cotton_farm = "raw", farm = "raw",
	fishing_grounds = "raw", forest = "raw", iron_ore_mine = "raw", oil_platform = "raw",
	oil_well = "raw", quarry = "raw", rubber_farm = "raw", sand_excavator = "raw",
	sand_pit = "raw",
	-- AoM's (content/industries): its fertilizer stock is a booster's, so
	-- it would count as raw anyway; listed so it never depends on that
	strawberry_farm = "raw",
}

-- the base game's cargo (base/content/cargos) and AoM's strawberries
M.TIERS = {
	grain = 0, sand = 0, fish = 0, vegetables = 0, logs = 0, rubber = 0, crude_oil = 0,
	iron_ore = 0, coal = 0, clay = 0, stone = 0, strawberries = 0,
	fertilizer = 1, sawdust = 1, meat = 1, sheet_metal = 1, steel = 1, planks = 1,
	cement = 1, chemicals = 1, fuel = 1, wool = 1, glass = 1, bricks = 1, tires = 1,
	dyes = 2, beverages = 2, fabric = 2, tinned_food = 2, plastic = 2, furniture = 2, paper = 2,
	machines = 3, clothes = 3, tools = 3, books = 3,
	vehicles = 4,
}

-- the amount's weight of a tier (D-20261120-26 item 5: an amount is the
-- level's unit x this)
M.WEIGHTS = { [0] = 16, [1] = 8, [2] = 4, [3] = 2, [4] = 1 }

-- "steel" for "::/cargos/steel/steel.cargo" (any prefix, or a bare name);
-- nil for anything but a string
function M.short(c)
	if type(c) ~= "string" then return nil end
	return c:match("([^/]+)%.cargo$") or c
end

-- The stem of a script reference or file name: the last part of its path
-- up to the first dot, "@fn" left out ("steel_mill" for
-- "::/industries/steel_mill/steel_mill.script@updateFn",
-- "industry/steel_mill.con", "steel_mill"). A table: its original (our
-- wrapper's entry, wrap.entry) or fileName. nil when there is none.
function M.stem(ref)
	if type(ref) == "table" then ref = ref.original or ref.fileName end
	if type(ref) ~= "string" then return nil end
	local s = ref:gsub("@.*$", ""):gsub("\\", "/")
	s = s:match("([^/:]*)$") or s
	s = s:match("^([^%.]*)") or s
	if s == "" then return nil end
	return s
end

-- the group of an industry in the table, nil when it is not one of them.
-- ref a table: its original script first, then its construction file
-- (con, fileName): another wrapper that took the industry before ours
-- (Industry Upgrades) leaves its own script as our original, the same
-- for every industry, so the file tells it then
function M.known(ref)
	if type(ref) == "table" then
		for _, k in ipairs({ "original", "con", "fileName" }) do
			local s = M.stem(ref[k])
			if s and M.INDUSTRIES[s] then return M.INDUSTRIES[s] end
		end
		return nil
	end
	local s = M.stem(ref)
	return s and M.INDUSTRIES[s] or nil
end

local function inputStock(st, isInput)
	if type(st) ~= "table" then return false end
	if st.type == "INPUT_STOCK" then return true end
	return type(isInput) == "function" and isInput(st) == true
end

-- whether a production rule (not a booster) uses the j-th input stock
local function used(rules, j)
	for _, r in ipairs(rules) do
		if type(r) == "table" and not r.booster then
			for _, set in ipairs(type(r.input) == "table" and r.input or {}) do
				if type(set) == "table" and (tonumber(set[j]) or 0) > 0 then return true end
			end
		end
	end
	return false
end

-- The group of an industry: { "A" | "B" | "C" | "D" | "raw" }, and how it
-- was told ("table": by its stem; "inputs" / "no inputs": another mod's,
-- by its stocks). ref: the original script reference (wrap.run's
-- own.original) or the construction file name, or a table holding them
-- ({ original, con }: our wrapper's entry, M.known). stocks: the industry's own ({ type, cargoType }, before any
-- upgrade adds its stocks); rules: its rules, when known, so that an input
-- only a booster uses (a raw industry's tools) is no input; isInput(stock):
-- for a stock type the game hands as an enum (the construction script's
-- are "INPUT_STOCK"). Nothing known (nil, empty): raw.
function M.of(ref, stocks, rules, isInput)
	local g = M.known(ref)
	if g then return g, "table" end
	local j = 0
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if inputStock(st, isInput) then
			j = j + 1
			if type(rules) ~= "table" or used(rules, j) then return M.B, "inputs" end
		end
	end
	return M.RAW, "no inputs"
end

-- whether a group is a processing one (A to D)
function M.processing(group) return M.PROCESSING[group] == true end

-- a cargo's tier (0 raw .. 4), nil for one not in the table (another mod's)
function M.tier(c)
	local k = M.short(c)
	return k and M.TIERS[k] or nil
end

-- the amount's weight of a cargo (16 for raw .. 1 for vehicles), nil for
-- one not in the table
function M.weight(c)
	local t = M.tier(c)
	return t and M.WEIGHTS[t] or nil
end

return M
