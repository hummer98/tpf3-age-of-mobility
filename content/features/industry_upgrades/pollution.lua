-- The pollution control upgrade (D-20261116-51): a measure is fitted to the
-- industry itself, picked in its window and built in by a rebuild that adds
-- input stocks and a rule for its cargo (industry_upgrades/recipe.lua). It
-- works only while that cargo is consumed (D-20261115-43); the money is the
-- fitting and the upkeep only, and when the cargo runs out the industry is
-- back to its vanilla pollution, nothing worse (D-20261115-29). Any measure
-- of the era's technology can be fitted at any time (no gate, D-20261115-28),
-- one level up at a time from the first (D-20261201-11),
-- and the later the era, the more cargo types a measure takes (a design
-- rule): one, one, two, two, three, three and four (D-20261117-54), four at
-- most so an industry of four stocks still takes the seventh step within
-- recipe.MAX_STOCKS. Each pair of steps adds a cargo to the last
-- (D-20261117-56), from a table of its own for the processing and for the
-- raw industries (D-20261120-26 item 4, M.TABLES): each slot the first
-- candidate some industry on the map makes that neither the industry nor
-- the boost asks, chosen by the game script and kept (choice.lua). The
-- factor scales noise too (D-20261116-49: it is vanilla's ecoFactor,
-- emission_factors).
--
-- The steps and years are the draft of mod_overhaul_proposal.html plan 1;
-- the cargo is boost_material_proposal2_by_climate.html's (D-20261120-26).
-- Fewer types than the draft's leave each step's share (recipe.needs) to
-- fewer cargo, more of each.
-- The factors and the money are provisional, to be tuned in a test game.
-- Pure data and functions: no game API.
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local M = {}

M.ID = "pollution"
-- the shared base's flags (kinds.lua): its cargo goes into input stocks
-- (nothing to add with vanilla's input switched off), it works through
-- emission_factors (no measure while that is off), and it has no
-- trading-record gate (D-20261115-28)
M.NEEDS_INPUT = true
M.NEEDS_FACTORS = true
-- from the first level, one level up at a time to the newest out by the
-- year, one level down or out at no cost (D-20261201-11, replacing
-- D-20261116-80's newest measure only: that made a jump in money and
-- cargo at the turn of each era, and left no way back to one cargo when a
-- second ran short); named by level as the boost and storage are
M.ONE_STEP = true
M.GATED = false
-- a cargo never asks less than at a lower level (recipe.needs, as the
-- boost, D-20261207-09: 「産業と同じように下の段を減らさないようにしたい」):
-- the step that adds a slot raises the reference weight, which would
-- shrink what the slots before it asked (clay 4.0% -> 2.7% at step 3).
-- Compared cargo by cargo, so a slot that takes another candidate
-- (M.select) asks its own amount. The shares and REFERENCE_WEIGHTS stay;
-- step 7's larger share (D-20261117-51) is untouched.
M.KEEPS_LOWER = true
-- the steps that add no slot (2, 4 and 6) ask this many times what the
-- step below asked of the newest slot's cargo (recipe.needs,
-- D-20261209-02: 「はい、段ごとに増やしたいです。」 -> 「rec」): a pair of
-- steps shares its share and reference weight, so the second asked what
-- the first did and only the factor moved (clay 4.0% at steps 1 and 2).
-- Only the newest slot: the older ones went up at their own step, and
-- KEEPS_LOWER carries every raise up. Provisional, to be tuned in a test
-- game.
M.STEP_UP = 1.5
-- construction param (all mods share one params table): the step, 1-based
-- like every construction param (value 1 = none, see M.step)
M.PARAM_KEY = "hummer_aom_upg_pollution"

local function cargo(name)
	return "::/cargos/" .. name .. "/" .. name .. ".cargo"
end
M.cargo = cargo

-- THE CANDIDATE ORDERS (D-20261120-26 item 4, the plan's "公害対策の案"):
-- each slot's candidates by short name, first to last, one order for
-- every climate. Kept here, in one place, to be swapped as the test
-- games tell (the tests build their expectations from it). Slot k is
-- added at step M.SLOT_FROM[k]. Reordered to what the new maps make from
-- the start (D-20261120-26, the choice 「開始時にある貨物から並べ直す」:
-- the e2e's 12 maps have no sand pit, so sand first left the first step
-- greyed on every map): the first slots begin with clay (temperate, dry),
-- stone (subarctic's quarries), logs and chemicals (every map), so that
-- the first step can be bought from the start in every climate (tested
-- on models of the e2e's maps). Rules the orders keep (tested): no bricks
-- (the boost's building material), machines or tools.
M.ORDERS = {
	processing = {
		{ "clay", "stone", "logs", "chemicals", "sand", "fertilizer" },
		{ "chemicals", "glass", "paper", "fabric", "sand", "sheet_metal", "planks" },
		{ "plastic", "clay", "rubber", "paper", "sawdust", "logs", "dyes" },
		{ "sheet_metal", "dyes", "rubber", "sawdust", "logs", "fertilizer", "planks" },
	},
	raw = {
		{ "clay", "stone", "sand", "chemicals" },
		{ "logs", "sawdust", "planks", "fertilizer" },
		{ "chemicals", "glass", "sand", "fertilizer" },
		{ "rubber", "plastic", "fabric" },
	},
}
M.SLOT_FROM = { 1, 3, 5, 7 }
-- The candidates of every climate (the plan's lists of each climate's
-- cargo: clay is temperate and dry, cement, paper and sawdust subarctic,
-- rubber tropical, the others are in all four). A cargo of no climate of
-- the map has no cargo type there, so the construction script, which
-- cannot see the map, takes only these (M.cargoFor); the game script
-- takes any the map makes.
M.EVERY_CLIMATE = {
	sand = true, planks = true, chemicals = true, stone = true, glass = true, fabric = true,
	sheet_metal = true, plastic = true, logs = true, dyes = true, fertilizer = true,
}
-- What every new map makes from the start, whatever its climate (the
-- e2e of 2026-11-20, 12 maps: forests and saw mills, oil and refineries
-- on all of them). The construction script, choosing without the map,
-- counts these as made (choice.build), so that its guess is what the game
-- script would choose on a map of the start: stone, a cargo of every
-- climate but made from the start in the subarctic only, is passed over
-- for logs. Only a guess for a construction no keys came with (a rebuild
-- not of ours): the game script sends its choice with every rebuild.
M.START_MADE = { logs = true, planks = true, chemicals = true, fuel = true, fertilizer = true }
-- what each slot's cargo stands for (the plan's provisional words)
M.ROLES = {
	processing = {
		{ ja = "沈殿・ろ過", en = "settling and filtering" }, { ja = "薬剤・集塵", en = "reagents and dust collection" },
		{ ja = "膜・触媒・吸着", en = "membranes, catalysts and adsorbents" }, { ja = "仕上げ", en = "finishing" },
	},
	raw = {
		{ ja = "中和・沈殿", en = "neutralising and settling" }, { ja = "土留め・緑化", en = "retaining and planting" },
		{ ja = "排水の処理", en = "waste-water treatment" }, { ja = "遮水・覆い", en = "lining and covers" },
	},
}
-- The reference weights of pollution control's steps (D-20261120-26 item
-- 5): the sum of the tier weights (groups.WEIGHTS) of what the reference
-- industry, a works passing nothing over, asks with the orders as they
-- are (clay 16; + chemicals 8; + plastic 4; + sheet metal 8). An amount
-- is the step's share / this x the cargo's weight x the production, so
-- the reference industry asks the share it asked before (by the share
-- alone: M.KEEPS_LOWER then lifts a lower step's cargo back to its amount
-- there, D-20261207-09, and M.STEP_UP raises the newest slot at steps 2,
-- 4 and 6, D-20261209-02: so the reference asks 4.0, 6.0, 7.3, 8.0, 8.6,
-- 8.9 and 12.7%). Kept as numbers,
-- not summed from the orders: a changed order is not to change the
-- money of every industry by itself (a test says when they part).
M.REFERENCE_WEIGHTS = { 16, 16, 24, 24, 28, 28, 36 }

-- The cargo tables (D-20261120-26 item 4, the plan's "公害対策の案"):
-- one for the processing industries (groups A to D) and one for the raw
-- ones, as the boost is split. Each has four slots, added at the first,
-- third, fifth and seventh step and kept by the later ones (one, one,
-- two, two, three, three and four types, D-20261117-54), so a step asks
-- the cargo of the steps before it and one more. A slot asks one cargo:
-- the first of its candidates the industry may take (M.select). The
-- order is one for every climate, a cargo the map has no maker of is
-- passed over, so the climates differ by what is left. Bricks are left
-- out (the boost's building material), machines and tools too
-- (D-20261120-26 item 4). From the candidates the plan lists (17 cargo,
-- checked against base/content/cargos for the plan): at the start of a
-- map the first slot of most processing industries takes clay
-- (temperate, dry), stone (subarctic) or logs (tropics), of most raw
-- ones clay, stone or chemicals (the plan's table of the first step on
-- the e2e's maps).
-- M.TABLES: the orders as cargo resource names, { from, role, candidates }
-- a slot.
M.TABLES = {}
for name, slots in pairs(M.ORDERS) do
	M.TABLES[name] = {}
	for k, slot in ipairs(slots) do
		local cands = {}
		for i, n in ipairs(slot) do cands[i] = cargo(n) end
		M.TABLES[name][k] = { from = M.SLOT_FROM[k], role = M.ROLES[name][k], candidates = cands }
	end
end

-- the table of an industry's group (groups.lua): the raw one for "raw",
-- the processing one for any other (A to D, nil, anything unknown: an
-- industry that is not known to be raw is asked as a works)
function M.tableOf(group)
	if group == groups.RAW then return M.TABLES.raw end
	return M.TABLES.processing
end

-- the number of slots a step asks (0 for none or out of range)
function M.slots(step)
	step = tonumber(step)
	if not step or step < 1 or step > #M.STEPS or step % 1 ~= 0 then return 0 end
	local n = 0
	for _, slot in ipairs(M.TABLES.processing) do
		if slot.from <= step then n = n + 1 end
	end
	return n
end

-- The first slot's candidates of the processing table: what the game
-- script chooses from when a step is fitted (choice.lua; the raw table's
-- with the industry's group). Kept under this name for the AoM window's
-- level table, which shows the processing industries' cargo.
M.CANDIDATES = M.TABLES.processing[1].candidates
-- The construction param the chosen cargo of the first slot was kept in
-- before D-20261120-26's U2 (D-20261117-56). Never read: the choice of
-- every slot and of the boost's building material has keys of its own
-- now (choice.lua). An older save keeps the cargo its pollution control
-- was built with (「古い貨物のまま残す」), but the game script reads that
-- from the running stocks, every slot's, not this first slot's key
-- (industry_upgrades.lua, legacySlots). Named here for the tests of
-- older saves. (If the engine runs the construction script again on load,
-- an older save without keys would be built by its guess instead: not
-- checked in the game yet; this key would then be a slot 1 to fall back on.)
M.OLD_CHOICE_KEY = "hummer_aom_upg_pollution_cargo"
-- The industry's group as the construction script hands it to cargoFor
-- (wrap.run, from the original script and the industry's own stocks) and
-- the game script to recipe.plan (from the construction file): not a
-- construction param, never sent with a rebuild. Without it, the group
-- is told from the stocks alone (groups.of).
M.GROUP_KEY = "hummer_aom_upg_group"

-- year: from when it can be fitted. f: pollution and noise times f while it
-- works. cost / upkeep: fitting cost and monthly upkeep in money of the
-- price index's base year (x the price index when charged). cargo: what
-- a processing industry is asked when nothing is passed over (each slot's
-- first candidate; the AoM window's table); what an industry is really
-- asked is M.cargoFor's. candidates: the first slot's, as the game script
-- chooses it (M.CANDIDATES). name: the processing industries' (and every
-- industry's in the era introduction), rawName: the raw industries' (the
-- card and the construction menu, view.stepKey).
-- The names where they no longer fitted (D-20261120-26 item 7, the
-- choice 2026-11-20 from aom-text's list, 「1.A 2.A 3.A 4.A」): the
-- first step's for the sand first then (settling and filtering, still
-- fitting the clay, stone and logs first now; D-20261117-57's
-- exhaust and chemicals named the cargo of before), and every rawName
-- (mines, quarries, wells, farms, forests and fisheries alike: no mine
-- words). The other steps' names stay.
-- A step's cost is what that level up costs (D-20261201-11, 「段は差額で
-- OK」): the step up to it pays it, so the sum up to a step is the fitting
-- a step cost when it was fitted outright (20, 40, 80, 150, 250, 400 and
-- 800 x 10,000).
M.STEPS = {
	-- The factors and the first two years (D-20261215-01): the steps that
	-- add a cargo type (1, 3, 5, 7) take much more away than the ones that
	-- only ask more of it (2, 4, 6); level 1 from 1910 and level 2 from 1930,
	-- as the towns' early sensitivity (exposure.lua, 25-30%) hardly asks for
	-- more before.
	{ key = "stacks", year = 1910, f = 0.7,
		name = { ja = "沈殿・ろ過設備", en = "Settling tanks and filters" },
		rawName = { ja = "沈殿池", en = "Settling ponds" },
		cost = 200000, upkeep = 5000 },
	{ key = "cyclone", year = 1930, f = 0.6,
		name = { ja = "サイクロン集塵機", en = "Cyclone dust collectors" },
		rawName = { ja = "散水による防じん", en = "Dust-suppression sprays" },
		cost = 200000, upkeep = 10000 },
	{ key = "esp", year = 1950, f = 0.4,
		name = { ja = "電気集塵機", en = "Electrostatic precipitators" },
		rawName = { ja = "土留め・緑化", en = "Retaining walls and planting" },
		cost = 400000, upkeep = 20000 },
	{ key = "fgd", year = 1970, f = 0.36,
		name = { ja = "排煙脱硫装置", en = "Flue-gas desulphurisation" },
		rawName = { ja = "表土の保全と復元", en = "Topsoil conservation and restoration" },
		cost = 700000, upkeep = 35000 },
	{ key = "denox", year = 1990, f = 0.18,
		name = { ja = "脱硝・触媒装置", en = "DeNOx and catalysts" },
		rawName = { ja = "排水処理設備", en = "Waste-water treatment plant" },
		cost = 1000000, upkeep = 55000 },
	{ key = "advanced", year = 2010, f = 0.12,
		name = { ja = "高度処理", en = "Advanced treatment" },
		rawName = { ja = "排水の高度処理", en = "Advanced waste-water treatment" },
		cost = 1500000, upkeep = 80000 },
	-- the endgame (D-20261117-51, provisional): three times the sixth's
	-- amount (share), twice its upkeep
	{ key = "zero", year = 2030, f = 0.03, share = 0.12,
		name = { ja = "ゼロエミッション設備", en = "Zero-emission plant" },
		rawName = { ja = "流出防止の完備", en = "Full spill containment" },
		cost = 4000000, upkeep = 160000 },
}
for i, s in ipairs(M.STEPS) do
	s.cargo = {}
	for k = 1, M.slots(i) do s.cargo[k] = M.TABLES.processing[k].candidates[1] end
	s.candidates = M.CANDIDATES
end

-- The replacements of M.pick (the boost's, boost.lua, which has a list
-- of its own) and the stock test's first cargo (stock_test.preferred).
-- Pollution control replaces nothing any more (D-20261120-26 item 3: a
-- slot takes the next candidate, M.select). A cargo the industry already
-- stocks is replaced by the first of these the upgrade does not use yet
-- and that the step's year already has (M.fromYear, D-20261117-49), else
-- planks, else fuel; steel and sheet metal only as the last resort (any
-- year). Cargo of every climate only: the construction script cannot tell
-- the map's climate.
M.SUBSTITUTES = {
	cargo("chemicals"), cargo("glass"), cargo("planks"), cargo("plastic"),
	cargo("tools"), cargo("machines"), cargo("steel"), cargo("sheet_metal"),
}

-- The step of a construction's params: 0 (none) .. #STEPS. Construction
-- params are 1-based (vanilla industryutil: inputEnabled 2 = on); nil, 0
-- and 1 are none.
function M.step(params)
	local v = type(params) == "table" and tonumber(params[M.PARAM_KEY]) or nil
	if not v then return 0 end
	v = math.floor(v) - 1
	return math.max(0, math.min(#M.STEPS, v))
end

-- the param value for a step
function M.paramValue(step)
	return math.max(0, math.min(#M.STEPS, math.floor(tonumber(step) or 0))) + 1
end

-- The highest step fitted in year (0: none yet, or the year unknown).
function M.unlocked(year)
	year = tonumber(year)
	if not year then return 0 end
	local n = 0
	for i, s in ipairs(M.STEPS) do
		if year >= s.year then n = i end
	end
	return n
end

-- What a read from outside sees of one industry's pollution control
-- (D-20261130-15: a remote tool's read-only eval,
-- docs/industry_upgrades_ingame.md 2b), so a test play can be asked
-- "which level, up to which, and for how much" without changing the
-- game. params: the construction's (world.params); year: the game's;
-- index: the price index (nil: 1, the money before it). Returns { step
-- (fitted, 0 none), top (the highest level out by the year), next (step
-- + 1, nil past the last), nextYear, nextOut (next is out by the year:
-- the card offers it), nextCost (next's money x index) }
function M.readout(params, year, index)
	local step = M.step(params)
	local nxt = M.STEPS[step + 1] and step + 1 or nil
	local top = M.unlocked(year)
	return { step = step, top = top, next = nxt, nextYear = nxt and M.STEPS[nxt].year or nil,
		nextOut = nxt ~= nil and nxt <= top, nextCost = nxt and M.cost(nxt, index) or nil }
end

-- the yearly cargo of a step against the production capacity (recipe.needs):
-- the step's own share, else recipe's SHARE (0.04)
function M.share(step)
	local s = M.STEPS[tonumber(step) or 0]
	return s and s.share or 0.04
end

function M.factor(step)
	local s = M.STEPS[tonumber(step) or 0]
	return s and s.f or 1
end

-- money now: the base amount x the price index (index: a positive number,
-- anything else counts as 1)
local function scaled(amount, index)
	index = tonumber(index)
	if not index or index ~= index or index <= 0 or index == math.huge then index = 1 end
	return math.floor(amount * index + 0.5)
end

-- the money of the level up to step (a level down or out costs nothing)
function M.cost(step, index)
	local s = M.STEPS[tonumber(step) or 0]
	return s and scaled(s.cost, index) or 0
end

-- The upkeep a month (D-20261116-74, item 5): the step's price per unit of
-- pollution taken away a year x the industry's pollution x (1 - f) / 12.
-- The price is set so an industry of pollution 250 pays the step's earlier
-- flat upkeep (s.upkeep): with D-20261215-01's factors 800 a unit and year
-- for the first step, about 4,400 for the sixth and 7,900 for the seventh
-- (the cleaning plant's 1,000 a unit is the yardstick, a measure at the
-- source and of a later era costs more). The factors moved the price, not
-- the upkeep: (1 - f) cancels out, the money at 250 is s.upkeep still. The
-- extra step the output boost lifts (250 -> 500) is not added
-- (D-20261116-74, item 6): the resource's producing value is used.
function M.unitPrice(step)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 0 end
	return s.upkeep * 12 / (M.REFERENCE_POLLUTION * (1 - s.f))
end

function M.upkeep(step, index, facts)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 0 end
	return scaled(M.unitPrice(step) * M.pollutionOf(facts) * (1 - s.f) / 12, index)
end

-- "steel" for "::/cargos/steel/steel.cargo" (any prefix, or a bare name)
function M.short(c)
	if type(c) ~= "string" then return tostring(c) end
	return c:match("([^/]+)%.cargo$") or c
end

-- whether a step chooses its first slot's cargo (every step does: the
-- first slot goes on from the first step to the last)
function M.chooses(step)
	return M.slots(step) > 0
end

-- the short names an industry stocks itself ({ cargoType } tables, its
-- inputs and outputs and a vanilla booster's cargo)
local function ownSet(stocks)
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then own[M.short(st.cargoType)] = true end
	end
	return own
end

-- the group an industry is asked as: the one handed in params
-- (M.GROUP_KEY), else told from the industry of ctx ({ industry, stocks,
-- rules }: recipe.context; groups.of), else from its stocks alone
function M.groupOf(params, stocks, ctx)
	local g = type(params) == "table" and params[M.GROUP_KEY] or nil
	if type(g) == "string" then return g end
	if type(ctx) == "table" then
		return (groups.of(ctx.industry, type(ctx.stocks) == "table" and ctx.stocks or stocks, ctx.rules))
	end
	return (groups.of(nil, stocks))
end

-- The cargo of a step's slots for an industry of a group (D-20261120-26
-- item 4): each slot the first of its candidates that the industry does
-- not stock itself (a second stock of a cargo, or a plant supplying
-- itself, is nothing the engine is known to handle), an earlier slot has
-- not taken, opts.exclude does not hold and some industry on the map
-- makes (opts.made). opts (all optional):
--   stocks   the industry's own stocks ({ cargoType } tables)
--   exclude  short name -> true, or a function(short name) -> true: what
--            the slots must not take besides (every level's cargo of the
--            boost, fitted or not: choice.lua)
--   taken    the same, for what another upgrade already stocks (the
--            fitted boost's cargo): never taken, not even when nothing
--            else is left, nor kept from before
--   made     function(cargo resource name) -> true when some industry on
--            the map makes it; nil: not known, every candidate counts
--   allowed  short name -> true, or a function: the only candidates that
--            may be taken at all, whatever runs out (nil: every one)
--   chosen   { [slot] = short name }: a choice kept from before, taken as
--            it is while it is a cargo of the base game (groups.TIERS)
--            that the industry does not stock, no earlier slot took and
--            taken does not hold (it stays until the next rebuild that
--            changes the step, whatever the map makes now; allowed does
--            not apply: the game script chose it on the map). Not only
--            the slot's candidates: an older save's cargo, built by the
--            tables of before, is kept as its choice (D-20261120-26,
--            「古い貨物のまま残す」, choice.lua), and so is one an order
--            swapped since dropped. A slot choosing afresh passes over
--            what another slot keeps
-- A slot with none made: its first candidate still free of the rest
-- (asked, and the card shows it greyed, as the first steps' cargo when
-- nothing is made, D-20261117-56); none free of exclude: the first the
-- industry does not stock and no slot took (a cargo of the boost not
-- fitted yet: once it is, taken drops the slot - here a slot asks a cargo
-- where D-20261120-26 would leave it out; rare: a raw industry's second
-- slot); none at all: the slot asks nothing (fewer types). Returns the short names, a list in slot order,
-- { [short name] = true } of those no industry was seen to make, and
-- { [slot] = short name } (a slot asking nothing left out).
function M.select(group, step, opts)
	opts = type(opts) == "table" and opts or {}
	local own = ownSet(opts.stocks)
	local function holds(set, k)
		if type(set) == "function" then return set(k) == true end
		return type(set) == "table" and set[k] == true
	end
	local ex, tk = opts.exclude, opts.taken
	local function excluded(k) return holds(ex, k) end
	local al = opts.allowed
	local function allowed(k)
		if type(al) == "function" then return al(k) == true end
		if type(al) == "table" then return al[k] == true end
		return true
	end
	local made = type(opts.made) == "function" and opts.made or nil
	local chosen = type(opts.chosen) == "table" and opts.chosen or {}
	-- what the slots keep: a fresh choice of another slot passes it over
	local reserved = {}
	for _, v in pairs(chosen) do
		if type(v) == "string" then reserved[v] = true end
	end
	local t = M.tableOf(group)
	local taken, out, unmade, bySlot = {}, {}, {}, {}
	for k = 1, M.slots(step) do
		local cands = t[k].candidates
		local function kept(c) return not own[M.short(c)] and not taken[M.short(c)] and not holds(tk, M.short(c)) end
		local function free(c) return kept(c) and allowed(M.short(c)) and not reserved[M.short(c)] end
		local pick
		local was = chosen[k]
		-- (a short name only: a resource name would be built as a broken
		-- cargo(name); what keeps it is choice.params, short names)
		if type(was) == "string" and was == M.short(was) and groups.tier(was) ~= nil and kept(cargo(was)) then pick = was end
		if not pick then
			for _, c in ipairs(cands) do
				if free(c) and not excluded(M.short(c)) and (made == nil or made(c) == true) then pick = M.short(c); break end
			end
		end
		if not pick then
			for _, c in ipairs(cands) do
				if free(c) and not excluded(M.short(c)) then pick = M.short(c); break end
			end
			if not pick then
				for _, c in ipairs(cands) do
					if free(c) then pick = M.short(c); break end
				end
			end
			if pick and made ~= nil then unmade[pick] = true end
		end
		if pick then
			out[#out + 1] = pick
			taken[pick] = true
			bySlot[k] = pick
		end
	end
	return out, unmade, bySlot
end

-- The cargo of a step for an industry with these stocks ({ cargoType }
-- tables, cargoType a resource name: what it stocks now, the boost's built
-- before it included), as the construction script builds it: its group's
-- table, each slot's cargo the one kept in params, else chosen without the
-- map (choice.build: the industry's own stocks of ctx, the boost's cargo
-- passed over, candidates of every climate only). A cargo stocked already
-- is left out (a memory that disagrees with what was built before: never
-- a second stock of a cargo). Fewer when nothing is left to take. Returns
-- the cargo (resource names) and, for each, the share of the amount it
-- asks (1: no cargo is replaced any more, D-20261120-26 item 3).
function M.cargoFor(step, stocks, params, ctx)
	if M.slots(step) == 0 then return {}, {} end
	local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
	local here = ownSet(stocks)
	local out, factors = {}, {}
	for _, k in ipairs(choice.build(params, stocks, ctx, { pollution = step }).list) do
		if not here[k] then
			out[#out + 1] = cargo(k)
			factors[#out] = 1
		end
	end
	return out, factors
end

-- What one vanilla plant makes of a cargo a year (D-20261117-49): the
-- figures Industry Upgrades scales its replacements by (saw mill 730
-- planks, chemical plant 608 plastic, brickworks 730 bricks, cement plant
-- 365 cement, tool factory 608 tools, steel mill 365 steel and 487 sheet
-- metal, glass works 365 glass, machine factory 319 machines, refinery
-- 365 fuel, forest 243 logs), and chemicals as vanilla's refinery makes
-- them (4 a cycle x 22.8125 x 8 cycles a year = 730)
M.PER_YEAR = {
	planks = 730, plastic = 608, bricks = 730, cement = 365, tools = 608, steel = 365,
	sheet_metal = 487, glass = 365, machines = 319, fuel = 365, logs = 243, chemicals = 730,
}

-- A replacement asks this share of the original's amount: what a plant
-- makes of it against the original, never more than 1 (a replacement never
-- costs more); 1 when either is not known
function M.factorFor(original, replacement)
	local a, b = M.PER_YEAR[M.short(original)], M.PER_YEAR[M.short(replacement)]
	if not a or not b or a <= 0 then return 1 end
	return math.min(1, b / a)
end

-- the cargo there from the start, whatever the steps ask (D-20261117-49)
M.ALWAYS = { planks = true, fuel = true }
-- the steps whose cargo tells when a cargo can be asked for: pollution
-- control's, and the boost's (boost.lua adds them, M.addSteps)
local stepLists = {}
function M.addSteps(steps) stepLists[#stepLists + 1] = steps end

-- The first year a cargo can be asked for: the year of the first step
-- (of either kind) that asks it; planks and fuel from the start; nil for
-- a cargo no step asks
local boostAsked = false
function M.fromYear(c)
	local k = M.short(c)
	if M.ALWAYS[k] then return -math.huge end
	-- the boost's steps count too whoever asks first (boost.lua requires
	-- this file, so it is loaded here, on first use, not at the top)
	if not boostAsked then
		boostAsked = true
		pcall(require, "hummer_age_of_mobility::/features/industry_upgrades/boost.lua")
	end
	local best
	for _, steps in ipairs(stepLists) do
		for _, s in ipairs(steps) do
			for _, list in ipairs({ s.cargo or {}, s.candidates or {} }) do
				for _, x in ipairs(list) do
					if M.short(x) == k and (not best or s.year < best) then best = s.year end
				end
			end
		end
	end
	-- a candidate of a pollution control slot is asked from the year of
	-- the step that adds the slot, whichever one a map's industry is
	-- fitted with, in either table (so chemicals is a substitute from
	-- 1910, the first step's year since D-20261215-01)
	for _, t in pairs(M.TABLES) do
		for _, slot in ipairs(t) do
			local y = M.STEPS[slot.from] and M.STEPS[slot.from].year
			for _, x in ipairs(slot.candidates) do
				if y and M.short(x) == k and (not best or y < best) then best = y end
			end
		end
	end
	return best
end

-- list with the cargo the industry already stocks replaced by the first of
-- substitutes not taken yet that the year has (else planks, else fuel;
-- shared with the output boost; then any substitute, whatever its year).
-- A cargo another upgrade of the industry already stocks counts as its own
-- too, and is replaced the same way, scaled the same way. Returns the
-- list and, for each entry,
-- the share of the amount it asks (M.factorFor; 1 for one not replaced).
-- year nil: every substitute counts (no year to go by)
function M.pick(list, stocks, substitutes, year)
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then own[M.short(st.cargoType)] = true end
	end
	local taken, out, factors, missing = {}, {}, {}, {}
	for _, c in ipairs(list) do
		if own[M.short(c)] then
			missing[#missing + 1] = c
		else
			out[#out + 1] = c
			factors[#out] = 1
			taken[M.short(c)] = true
		end
	end
	if #missing == 0 then return out, factors end
	local candidates = {}
	for _, c in ipairs(substitutes or {}) do
		local from = M.fromYear(c)
		if year == nil or (from ~= nil and from <= year) then candidates[#candidates + 1] = c end
	end
	candidates[#candidates + 1] = cargo("planks")
	candidates[#candidates + 1] = cargo("fuel")
	-- the last resort, any year: a saw mill with pollution control's
	-- first step (fuel, its planks being its own) would otherwise have
	-- nothing left for the boost's first level, and could not take both
	if year ~= nil then
		for _, c in ipairs(substitutes or {}) do candidates[#candidates + 1] = c end
	end
	local i = 1
	for _, c in ipairs(candidates) do
		if i > #missing then break end
		local k = M.short(c)
		if not own[k] and not taken[k] then
			out[#out + 1] = c
			factors[#out] = M.factorFor(missing[i], c)
			taken[k] = true
			i = i + 1
		end
	end
	return out, factors
end

-- the number the card shows for a step: pollution and noise x this
function M.effect(step) return M.factor(step) end

-- money now: the base amount x the price index (shared with the other kinds)
M.scaled = scaled

-- The money basis of the upgrades' upkeep (D-20261116-74; from a table
-- and its arithmetic made outside the mod). Vanilla's freight fare
-- per unit is incomeFactor x difficulty x distance: every cargo's
-- constantFn gives 4 + (3.2 - 4) x 0.25 = 3.8 a metre
-- (economy/cargotype.script.lua:7-13, cargo_income.script.lua:3-13), the
-- difficulty factor is 1 in every preset. 1900 money: x the price index.
M.FARE_PER_M = 4 + (3.2 - 4) * 0.25
-- the reference distance: 1900's horse carts and short railways, the
-- game's industry freight averaging 2.7 km (P5, a 2046 save); at 5 km a
-- boost near its customers would lose money
M.REFERENCE_M = 2000
-- the share of the extra output's fare at the reference distance taken as
-- upkeep (the player keeps the rest, and everything carried farther)
M.FARE_SHARE = 0.4
-- the upkeep a month per unit of yearly capacity and per unit of
-- boostFactor: 0.4 x 3.8 x 2000 / 12 = 253.3
M.PER_CAPACITY_MONTH = M.FARE_SHARE * M.FARE_PER_M * M.REFERENCE_M / 12

-- The facts of an industry the money is reckoned from: { capacity (a year,
-- its built production rules, world.capacity, else the resource's),
-- pollution (vanilla's emission while producing, the resource's
-- emissionConfig main[2]) }. Without them the reference industry: the
-- coal mine (320 a year) and pollution 250 (most industries while
-- producing), at which the earlier flat amounts hold.
M.REFERENCE_CAPACITY = 320
M.REFERENCE_POLLUTION = 250

function M.capacityOf(facts)
	local c = type(facts) == "table" and tonumber(facts.capacity) or nil
	if not c or c ~= c or c <= 0 or c == math.huge then return M.REFERENCE_CAPACITY end
	return c
end

function M.pollutionOf(facts)
	local p = type(facts) == "table" and tonumber(facts.pollution) or nil
	if not p or p ~= p or p < 0 or p == math.huge then return M.REFERENCE_POLLUTION end
	return p
end

M.addSteps(M.STEPS)

return M
