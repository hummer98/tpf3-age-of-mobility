-- industry_upgrades/choice.lua (D-20261120-26, U2): how the boost's
-- building material and pollution control's slots are chosen and kept -
-- the boost first, pollution control passing over every level of it, the
-- industry's own vanilla stocks only, the map's makers, the memory in five
-- keys of their own (the key of before never read) - and that the
-- construction script builds what the game script chose.
local T = ...

T.fresh()
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"

local C = pollution.cargo
local function stocks(ins, outs)
	local out = {}
	for _, c in ipairs(ins or {}) do out[#out + 1] = { type = "INPUT_STOCK", cargoType = C(c) } end
	for _, c in ipairs(outs or {}) do out[#out + 1] = { type = "OUTPUT_STOCK", cargoType = C(c) } end
	return out
end
-- base's industries (their .con stocks) by file stem
local IND = {
	oil_refinery = stocks({ "crude_oil" }, { "fuel", "chemicals", "fertilizer" }),
	steel_mill = stocks({ "iron_ore", "coal" }, { "steel", "sheet_metal" }),
	bricks_works = stocks({ "clay" }, { "bricks" }),
	cement_plant = stocks({ "stone" }, { "cement" }),
	glass_works = stocks({ "sand" }, { "glass" }),
	chemical_plant = stocks({ "chemicals" }, { "dyes", "plastic" }),
	food_factory = stocks({ "fish", "meat", "sheet_metal" }, { "tinned_food" }),
	paper_mill = stocks({ "logs" }, { "paper" }),
	saw_mill = stocks({ "logs" }, { "planks" }),
	furniture_factory = stocks({ "planks" }, { "furniture" }),
	tool_factory = stocks({ "steel", "planks" }, { "tools" }),
	machine_factory = stocks({ "steel", "plastic" }, { "machines" }),
	vehicle_factory = stocks({ "tires", "sheet_metal", "machines" }, { "vehicles" }),
	coal_mine = stocks({ "tools" }, { "coal" }),
	sand_pit = stocks({}, { "sand" }),
	forest = stocks({}, { "logs" }),
}
-- a production rule using every input (so another mod's works counts as one)
local function rulesOf(st)
	local set = {}
	for i, s in ipairs(st) do set[i] = s.type == "INPUT_STOCK" and 1 or 0 end
	return { { input = { set }, output = { x = 1 }, capacity = 365 } }
end
-- what the game script hands choice.resolve for an industry (as
-- choiceParams: the group by its file, the boost's lists by the same)
local function info(stem, opts)
	opts = opts or {}
	local st = opts.stocks or IND[stem]
	local file = opts.file or ("industries/" .. stem .. "/" .. stem .. ".con")
	local ctx = { industry = { con = file }, stocks = st, rules = opts.rules or rulesOf(st) }
	return { group = (groups.of(file, st, ctx.rules)), listGroup = boost.groupOf(st, ctx), stocks = st, kept = opts.kept,
		boost = opts.boost or 0, pollution = opts.pollution or 0, made = opts.made, allowed = opts.allowed }
end
-- a map making these cargo (short names); every: all of both upgrades'
local function makes(...)
	local set = {}
	for _, n in ipairs({ ... }) do set[n] = true end
	return function(c) return set[pollution.short(c)] == true end
end
local function every() return true end
local function slotsOf(res)
	local out = {}
	for k = 1, 4 do out[k] = res.slots[k] or "-" end
	return table.concat(out, ",")
end
-- the kept of a resolve's result, as the next rebuild's params carry it
local function keptOf(res) return choice.kept(choice.params(res)) end

T.test("keys: five of their own (the material, four slots), none the key of before; kept reads strings only", function()
	T.eq(#choice.KEYS, 5); T.eq(#choice.SLOT_KEYS, #pollution.SLOT_FROM)
	local seen = {}
	for _, k in ipairs(choice.KEYS) do
		T.eq(seen[k], nil, k); seen[k] = true
		T.truthy(k ~= pollution.OLD_CHOICE_KEY and k ~= pollution.PARAM_KEY and k ~= boost.PARAM_KEY and k ~= pollution.GROUP_KEY, k)
	end
	T.eq(choice.KEYS[1], choice.MATERIAL_KEY)
	-- nil, empty, odd values: nothing kept
	for _, p in ipairs({ nil, {}, "x", 5 }) do
		local k = choice.kept(p)
		T.eq(k.material, nil); T.eq(next(k.slots), nil)
	end
	local ud = newproxy and newproxy(true) or io.stdout
	local k = choice.kept({ [choice.MATERIAL_KEY] = choice.NONE, [choice.SLOT_KEYS[1]] = 3, [choice.SLOT_KEYS[2]] = ud,
		[choice.SLOT_KEYS[3]] = "glass", [pollution.OLD_CHOICE_KEY] = "cement" })
	T.eq(k.material, nil, "NONE: nothing"); T.eq(k.slots[1], nil); T.eq(k.slots[2], nil); T.eq(k.slots[3], "glass")
	T.eq(k.slots[4], nil)
	-- the key of before is never read, whatever it holds
	T.eq(choice.kept({ [pollution.OLD_CHOICE_KEY] = "chemicals" }).slots[1], nil)
	-- a table that holds itself: read as any other
	local cyc = { [choice.MATERIAL_KEY] = "bricks" }
	cyc.self = cyc
	T.eq(choice.kept(cyc).material, "bricks")
end)

T.test("params: every key written, NONE where nothing is kept; describe for the log", function()
	local p = choice.params({ material = "bricks", slots = { [1] = "sand", [3] = "plastic" } })
	T.eq(p[choice.MATERIAL_KEY], "bricks"); T.eq(p[choice.SLOT_KEYS[1]], "sand"); T.eq(p[choice.SLOT_KEYS[2]], choice.NONE)
	T.eq(p[choice.SLOT_KEYS[3]], "plastic"); T.eq(p[choice.SLOT_KEYS[4]], choice.NONE)
	local n = 0
	for _ in pairs(p) do n = n + 1 end
	T.eq(n, 5, "only the choice's keys")
	local empty = choice.params(nil)
	for _, k in ipairs(choice.KEYS) do T.eq(empty[k], choice.NONE, k) end
	T.eq(choice.describe({ material = "bricks", slots = { [2] = "glass" } }), "material bricks, slot 2 glass")
	T.eq(choice.describe(nil), "nothing"); T.eq(choice.describe({ slots = 5 }), "nothing")
end)

T.test("order: the boost's material without a look at pollution control; pollution control passes over every level of the boost, fitted or not", function()
	-- a steel mill (A) on a map making everything: bricks, then clay
	local r0 = choice.resolve(info("steel_mill", { pollution = 7, made = every }))
	local r1 = choice.resolve(info("steel_mill", { pollution = 7, boost = 1, made = every }))
	T.eq(r0.material, nil, "the boost not fitted: no material kept")
	T.eq(r1.material, "bricks")
	T.eq(slotsOf(r0), slotsOf(r1), "the same slots whether the boost is fitted or not")
	T.eq(slotsOf(r1), "clay,chemicals,plastic,dyes", "sheet metal its own; tools, machines, vehicles, fuel the boost's")
	-- the boost's material is the one pollution control passes over: on a
	-- map without bricks, cement for the boost, so not for pollution control
	local m = makes("cement", "sand", "planks", "chemicals", "glass", "plastic", "dyes")
	T.eq(choice.resolve(info("steel_mill", { boost = 1, made = m })).material, "cement")
	-- on a map making only sand and fertilizer, sand is the boost's (as it
	-- would be chosen now), so pollution control's first slot goes on to
	-- fertilizer
	T.eq(choice.resolve(info("steel_mill", { pollution = 1, made = makes("sand", "fertilizer") })).slots[1], "fertilizer",
		"sand the boost's (as it would be chosen now), fertilizer next")
	-- D: the boost's chemicals and glass never pollution control's
	local d = choice.resolve(info("machine_factory", { pollution = 7, made = every }))
	for _, k in ipairs(d.list) do T.truthy(k ~= "chemicals" and k ~= "glass" and k ~= "fuel" and k ~= "dyes", k) end
	T.eq(d.material, nil, "D asks no building material")
end)

T.test("order: the same cargo whichever upgrade is fitted first, on any map; never one cargo for both", function()
	local maps = {
		every = every,
		none = function() return false end,
		temperate = makes("bricks", "sand", "clay", "planks", "chemicals", "glass", "plastic", "logs", "sheet_metal", "fuel", "coal"),
		subarctic = makes("cement", "planks", "paper", "sawdust", "chemicals", "stone", "logs", "fuel"),
		sparse = makes("planks", "stone"),
	}
	for stem in pairs(IND) do
		for name, made in pairs(maps) do
			local tag = stem .. " on " .. name
			-- pollution control first (step 7), then the boost (level 3)
			local p1 = choice.resolve(info(stem, { pollution = 7, made = made }))
			local a = choice.resolve(info(stem, { pollution = 7, boost = 3, made = made, kept = keptOf(p1) }))
			-- the boost first, then pollution control
			local b1 = choice.resolve(info(stem, { boost = 3, made = made }))
			local b = choice.resolve(info(stem, { pollution = 7, boost = 3, made = made, kept = keptOf(b1) }))
			-- and both at once (nothing kept)
			local c = choice.resolve(info(stem, { pollution = 7, boost = 3, made = made }))
			T.eq(tostring(a.material), tostring(b.material), tag .. ": material")
			T.eq(slotsOf(a), slotsOf(b), tag .. ": slots")
			T.eq(slotsOf(a), slotsOf(c), tag .. ": slots, nothing kept")
			-- never a cargo of the boost's (any level) nor the industry's own
			local own = {}
			for _, st in ipairs(IND[stem]) do own[pollution.short(st.cargoType)] = true end
			local all = boost.allCargo(info(stem).listGroup, IND[stem], a.material)
			for _, k in ipairs(a.list) do
				T.eq(all[k], nil, tag .. ": " .. k .. " is the boost's")
				T.eq(own[k], nil, tag .. ": " .. k .. " is its own")
			end
			if a.material then T.eq(own[a.material], nil, tag .. ": the material its own") end
		end
	end
end)

T.test("own: the industry's vanilla stocks only - what an upgrade added changes nothing (the construction script)", function()
	local file = "industries/glass_works/glass_works.con"
	local gw = IND.glass_works
	local params = { [boost.PARAM_KEY] = boost.paramValue(1), [pollution.PARAM_KEY] = pollution.paramValue(3) }
	local ctx = { industry = { con = file }, stocks = gw, rules = rulesOf(gw) }
	-- the stocks now, the boost's planks built before pollution control
	local now = { gw[1], gw[2], { type = "INPUT_STOCK", cargoType = C("planks") } }
	local a = choice.build(params, now, ctx, { pollution = 3 })
	local b = choice.build(params, gw, ctx, { pollution = 3 })
	T.eq(slotsOf(a), slotsOf(b))
	T.eq(a.material, b.material)
	-- pollution control's cargo leaves the boost's out, and never stocks a
	-- cargo twice
	local list = pollution.cargoFor(3, now, params, ctx)
	for _, c in ipairs(list) do T.truthy(c ~= C("planks") and c ~= C("sand"), c) end
	-- ctx without own stocks: the stocks handed in are taken as its own
	T.eq(slotsOf(choice.build(params, gw, { industry = { con = file } }, { pollution = 3 })), slotsOf(b))
end)

T.test("another mod's works: the building materials' order (not B's planks), its own skipped; another mod's raw industry: B's lists", function()
	local file = "othermod::/industries/x/x.con"
	local mod = stocks({ "logs" }, { "planks" })
	local r = choice.resolve(info(nil, { stocks = mod, file = file, boost = 1, made = every }))
	T.eq(info(nil, { stocks = mod, file = file }).listGroup, boost.OTHER)
	T.eq(r.material, "bricks")
	r = choice.resolve(info(nil, { stocks = stocks({ "logs" }, { "bricks", "cement" }), file = file, boost = 1, made = every }))
	T.eq(r.material, "planks", "its own bricks and cement skipped")
	-- with every material its own: no material, the first levels ask
	-- nothing (the card says why, see below)
	local all = stocks({ "logs" }, { "bricks", "cement", "planks", "sand", "chemicals" })
	r = choice.resolve(info(nil, { stocks = all, file = file, boost = 1, made = every }))
	T.eq(r.material, nil)
	-- a raw one of another mod (no input): no material, B's planks
	local raw = stocks({}, { "logs" })
	T.eq(info(nil, { stocks = raw, file = file }).listGroup, groups.RAW)
	T.eq(choice.resolve(info(nil, { stocks = raw, file = file, boost = 1, made = every })).material, nil)
	-- an unknown group handed in: the processing table, B's lists
	T.eq(choice.resolve({ group = "Z", listGroup = "Z", pollution = 1, made = every }).slots[1], "clay")
end)

T.test("none made: the first free candidate, flagged unmade (asked, the card greys it); allowed holds", function()
	local none = function() return false end
	local r = choice.resolve(info("steel_mill", { pollution = 7, boost = 1, made = none }))
	T.eq(r.material, "bricks"); T.eq(r.unmade.bricks, true)
	T.eq(r.slots[1], "clay"); T.eq(r.unmade.clay, true)
	for _, k in ipairs(r.list) do T.eq(r.unmade[k], true, k) end
	-- the game script's allowed (a cargo with a type in this game): never one
	-- of another climate, even when none is made
	local typed = { cement = true, sand = true, planks = true, chemicals = true, paper = true, stone = true }
	r = choice.resolve(info("steel_mill", { pollution = 3, boost = 1, made = none, allowed = typed }))
	T.eq(r.material, "cement", "no bricks in this climate")
	T.eq(r.slots[1], "stone", "no clay in this climate"); T.eq(r.slots[2], "chemicals")
	-- no map at all (made nil): nothing flagged
	r = choice.resolve(info("steel_mill", { pollution = 1, boost = 1 }))
	T.eq(next(r.unmade), nil); T.eq(r.material, "bricks"); T.eq(r.slots[1], "clay")
end)

T.test("memory: what is kept stays whatever the map makes now; only what is missing is chosen; the later one passes over the other's", function()
	-- fitted on a map making everything
	local first = choice.resolve(info("steel_mill", { pollution = 3, boost = 1, made = every }))
	T.eq(first.material, "bricks"); T.eq(slotsOf(first), "clay,chemicals,-,-")
	-- the map changes (the clay pit and the brickworks gone, a cement plant
	-- built): kept as it is
	local m = makes("cement", "sand", "planks", "chemicals", "glass", "plastic")
	local again = choice.resolve(info("steel_mill", { pollution = 3, boost = 1, made = m, kept = keptOf(first) }))
	T.eq(again.material, "bricks"); T.eq(slotsOf(again), "clay,chemicals,-,-")
	T.eq(next(again.unmade), nil, "a kept cargo is never flagged")
	-- a step adding a slot: the kept ones stay, the new slot chosen now
	local up = choice.resolve(info("steel_mill", { pollution = 5, boost = 1, made = m, kept = keptOf(first) }))
	T.eq(slotsOf(up), "clay,chemicals,plastic,-")
	-- the boost fitted later on a changed map passes over what pollution
	-- control keeps: chemicals kept by pollution control, so the boost's
	-- material (only chemicals made) is the first free one, unmade
	local pol = choice.resolve(info("steel_mill", { pollution = 1, made = makes("bricks", "chemicals") }))
	T.eq(pol.slots[1], "chemicals", "bricks the boost's then; clay, stone and logs not made")
	-- (the brickworks gone)
	local later = choice.resolve(info("steel_mill", { pollution = 1, boost = 1, made = makes("chemicals"), kept = keptOf(pol) }))
	T.eq(later.material, "bricks"); T.eq(later.unmade.bricks, true, "greyed")
	T.eq(later.slots[1], "chemicals", "pollution control's kept")
	-- a slot no longer asked (the step removed): its memory dropped
	T.eq(slotsOf(choice.resolve(info("steel_mill", { pollution = 0, boost = 1, made = every, kept = keptOf(first) }))), "-,-,-,-")
	-- the boost removed: no material kept
	T.eq(choice.resolve(info("steel_mill", { pollution = 3, boost = 0, made = every, kept = keptOf(first) })).material, nil)
end)

T.test("memory: a kept cargo that no longer fits is chosen again (its own now, not a cargo, the fitted boost's); one not a candidate is kept", function()
	local function kept(material, s1)
		return { material = material, slots = { [1] = s1 } }
	end
	-- the industry's own (a glass works kept sand: never)
	T.eq(choice.resolve(info("glass_works", { pollution = 1, made = every, kept = kept(nil, "sand") })).slots[1], "clay")
	-- not a cargo at all: chosen again
	T.eq(choice.resolve(info("steel_mill", { pollution = 1, made = every, kept = kept(nil, "nonsense") })).slots[1], "clay")
	-- no candidate of the slot but a cargo (an older save's, built by the
	-- tables of before: D-20261120-26, 「古い貨物のまま残す」): kept
	T.eq(choice.resolve(info("steel_mill", { pollution = 1, made = every, kept = kept(nil, "machines") })).slots[1], "machines")
	T.eq(choice.resolve(info("coal_mine", { pollution = 1, made = every, kept = kept(nil, "cement") })).slots[1], "cement",
		"the raw table: a works' cement kept too")
	-- ... until the fitted boost asks it (level 5: fuel, tools, machines)
	T.eq(choice.resolve(info("steel_mill", { pollution = 1, boost = 5, made = every, kept = kept(nil, "machines") })).slots[1], "clay",
		"the boost's machines: chosen again")
	-- a memory at odds with itself (both kept cement): the boost passes over
	-- what pollution control keeps, so its material is chosen again and
	-- pollution control's stays - one cargo is never stocked twice
	local r = choice.resolve(info("steel_mill", { pollution = 1, boost = 1, made = every, kept = kept("cement", "cement") }))
	T.eq(r.material, "bricks"); T.eq(r.slots[1], "cement")
	-- the boost's material kept but its own now: chosen again
	T.eq(choice.resolve(info("bricks_works", { boost = 1, made = every, kept = kept("bricks") })).material, "cement")
end)

T.test("odd input: nil, empty, userdata and a table holding itself stay safe", function()
	local r = choice.resolve(nil)
	T.eq(r.material, nil); T.eq(#r.list, 0); T.eq(next(r.slots), nil)
	T.eq(#choice.resolve({}).list, 0)
	local ud = newproxy and newproxy(true) or io.stdout
	r = choice.resolve({ group = ud, listGroup = ud, stocks = ud, kept = ud, boost = ud, pollution = ud, made = ud, allowed = ud })
	T.eq(#r.list, 0)
	r = choice.resolve({ group = "A", listGroup = "A", stocks = { 1, "x", {}, ud }, kept = { slots = ud }, boost = 1, pollution = 1, made = ud })
	T.eq(r.material, "bricks"); T.eq(r.slots[1], "clay")
	local cyc = {}
	cyc[1] = cyc
	r = choice.resolve({ group = "A", listGroup = "A", stocks = cyc, kept = cyc, boost = 1, pollution = 3 })
	T.eq(r.material, "bricks"); T.eq(slotsOf(r), "clay,chemicals,-,-")
	-- build without anything: chosen without the map, every climate's
	local b = choice.build(nil, nil, nil, nil)
	T.eq(#b.list, 0)
	b = choice.build(nil, nil, nil, { pollution = 7, boost = 1 })
	for _, k in ipairs(b.list) do T.truthy(pollution.EVERY_CLIMATE[k], k) end
	T.eq(b.material, nil, "nothing known: raw, B's lists")
end)

T.test("the construction script builds what the game script chose (wrap.run), and without a choice only cargo of every climate", function()
	local cfg = { stocks = { { type = "INPUT_STOCK", cargoType = C("iron_ore"), capacity = 100 }, { type = "INPUT_STOCK", cargoType = C("coal"), capacity = 100 },
		{ type = "OUTPUT_STOCK", cargoType = C("steel"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("sheet_metal"), capacity = 100 } },
		rules = { { input = { { 1, 1 } }, output = { [C("steel")] = 2 }, capacity = 365 } } }
	local d = { isIndustry = true, params = {}, updateScript = { fileName = "steel_mill.script@updateFn", params = { stockListConfig = cfg } } }
	wrap.reset()
	wrap.useFnImpl = function() return function(c)
		local sub = { industry = {}, stocks = {}, rules = {} }
		for i, s in ipairs(c.stockListConfig.stocks) do sub.stocks[i] = { type = s.type, cargoType = s.cargoType, capacity = s.capacity } end
		for i, r in ipairs(c.stockListConfig.rules) do sub.rules[i] = r end
		return { subconstructions = { sub } }
	end end
	local ok, err = pcall(function()
		local file = "::/industries/steel_mill/steel_mill.con"
		T.eq(wrap.patchCon(file, d, {}), "wrapped")
		local function built(params)
			local sub = recipe.industrySub(wrap.run(d.updateScript.params, params))
			local out = {}
			for _, st in ipairs(sub.stocks) do
				if st.decayRateFactor == 0 then out[#out + 1] = pollution.short(st.cargoType) end
			end
			return table.concat(out, ",")
		end
		-- the game script's choice on a subarctic map (no bricks, no sand):
		-- built as it is, though cement and clay are not of every climate
		local m = makes("cement", "clay", "planks", "chemicals", "paper", "plastic", "dyes")
		local res = choice.resolve(info("steel_mill", { pollution = 5, boost = 3, made = m }))
		T.eq(res.material, "cement"); T.eq(slotsOf(res), "clay,chemicals,plastic,-")
		local params = choice.params(res)
		params[boost.PARAM_KEY] = boost.paramValue(3)
		params[pollution.PARAM_KEY] = pollution.paramValue(5)
		T.eq(built(params), "cement,clay,chemicals,plastic", "the boost's (its coal its own), then pollution control's")
		-- the card's plan reckons the same
		local plan = recipe.plan(cfg.stocks, cfg.rules, { boost = 3, pollution = 5 }, params, { con = file })
		local names = {}
		for _, k in ipairs({ "boost", "pollution" }) do
			for _, n in ipairs(plan[k].needs) do names[#names + 1] = pollution.short(n.cargo) end
		end
		T.eq(table.concat(names, ","), "cement,clay,chemicals,plastic")
		-- nothing kept (a rebuild not of ours): chosen without the map, of
		-- every climate only, what every new map makes counted as made
		-- (pollution.START_MADE): logs before stone, fertilizer before dyes;
		-- plastic, made by none of them, the first free of its slot
		local bare = { [boost.PARAM_KEY] = boost.paramValue(3), [pollution.PARAM_KEY] = pollution.paramValue(7) }
		for k in built(bare):gmatch("[^,]+") do T.truthy(pollution.EVERY_CLIMATE[k], k) end
		T.eq(built(bare), "planks,logs,chemicals,plastic,fertilizer")
		-- the key of before is not read by the construction script either
		bare[pollution.OLD_CHOICE_KEY] = "stone"
		T.eq(built(bare), "planks,logs,chemicals,plastic,fertilizer")
	end)
	wrap.useFnImpl = nil
	wrap.reset()
	if not ok then error(err, 0) end
end)

T.test("a level with no cargo left: the plan says so; the card shows it greyed with why", function()
	-- another mod's works making every building material: the boost's
	-- first levels have nothing to ask
	local st = stocks({ "logs" }, { "bricks", "cement", "planks", "sand", "chemicals" })
	local rules = rulesOf(st)
	local plan = recipe.plan(st, rules, { boost = 1 }, nil, { con = "othermod::/x/works.con" })
	T.eq(plan.boost.why, "no cargo")
	T.eq(recipe.plan(st, rules, { boost = 3 }, nil, { con = "othermod::/x/works.con" }).boost.why, nil, "level 3 still asks coal")
	-- the card: offered as an item, its button greyed, the reason in the tooltip
	local tr = function(k) return view.STRINGS[k] and view.STRINGS[k].en or k end
	local d = { status = "ok", construction = 1, sections = { { kind = "boost", status = "ok", step = 0,
		options = { { step = 1, cost = 0, upkeep = 0, needs = {}, noCargo = true } } } } }
	local m = view.model(d, tr)
	local item
	for _, c in ipairs(m.cards) do
		for _, part in ipairs(c.parts) do
			for _, b in ipairs(part) do
				if b.t == "buy" then item = b.items[1] end
			end
		end
	end
	T.truthy(item, "the level is shown")
	T.eq(item.button.enabled, false)
	T.eq(item.button.tip, view.STRINGS.no_cargo_left.en)
	T.truthy(view.STRINGS.no_cargo_left.ja ~= nil)
	-- fitted at level 2, level 1 left with no cargo: no level-down button to it
	d = { status = "ok", construction = 1, sections = { { kind = "boost", status = "ok", step = 2, live = {}, upkeep = 0,
		options = { { step = 1, cost = 0, upkeep = 0, needs = {}, noCargo = true } } } } }
	local down
	for _, c in ipairs(view.model(d, tr).cards) do
		for _, part in ipairs(c.parts) do
			for _, b in ipairs(part) do
				if b.t == "fitted" then down = b.down end
			end
		end
	end
	T.eq(down, nil, "no way down to a level that cannot be built")
	d.sections[1].options[1].noCargo = nil
	for _, c in ipairs(view.model(d, tr).cards) do
		for _, part in ipairs(c.parts) do
			for _, b in ipairs(part) do
				if b.t == "fitted" then down = b.down end
			end
		end
	end
	T.truthy(down, "with its cargo: the button down")
end)

T.test("level down forgets the slot it no longer asks: 3 -> 2 -> 3 chooses slot 2 again (a kept 3 -> 3 does not)", function()
	-- level 3 adds slot 2 (SLOT_FROM); D-20261201-11 lets the measure go
	-- down a level, and the rebuild to 2 writes NONE for the slot it drops
	local at3 = choice.resolve(info("steel_mill", { pollution = 3, made = every }))
	local first = at3.slots[2]
	T.truthy(type(at3.slots[1]) == "string" and type(first) == "string", slotsOf(at3))
	local p3 = choice.params(at3)
	T.eq(p3[choice.SLOT_KEYS[2]], first)
	local at2 = choice.resolve(info("steel_mill", { pollution = 2, made = every, kept = choice.kept(p3) }))
	T.eq(at2.slots[1], at3.slots[1], "slot 1 kept")
	T.eq(at2.slots[2], nil, "slot 2 not asked at level 2")
	local p2 = choice.params(at2)
	T.eq(p2[choice.SLOT_KEYS[2]], choice.NONE, "the rebuild to 2 clears slot 2")
	T.eq(choice.kept(p2).slots[2], nil)
	-- the map changes in between: the first slot-2 cargo is no longer made
	local made2 = function(c) return pollution.short(c) ~= first end
	local back = choice.resolve(info("steel_mill", { pollution = 3, made = made2, kept = choice.kept(p2) }))
	T.eq(back.slots[1], at3.slots[1], "slot 1 still kept")
	T.truthy(type(back.slots[2]) == "string" and back.slots[2] ~= first, "slot 2 chosen again: " .. slotsOf(back))
	-- the same map unchanged: chosen again, it comes out the same
	T.eq(choice.resolve(info("steel_mill", { pollution = 3, made = every, kept = choice.kept(p2) })).slots[2], first)
	-- kept at 3 (no level down), resolve holds the slot whatever the map
	-- (a level up's re-choice of an unmade one is choiceParams', not resolve's)
	T.eq(choice.resolve(info("steel_mill", { pollution = 3, made = made2, kept = choice.kept(p3) })).slots[2], first)
end)

-- Regression: the game's _ may be a callable value whose type() is "table"
-- (as api's calls are); a type() == "function" check never used it
T.test("view.vanilla: _ as a function or a callable table translates; false, nil or an unknown key falls back", function()
	local function tr(k) return ({ Upkeep = "維持費", ["{cost}/year"] = "{cost}/年" })[k] or k end
	for _, f in ipairs({ tr, setmetatable({}, { __call = function(_, k) return tr(k) end }) }) do
		_G._ = f
		T.eq(view.vanilla("Upkeep", "fb"), "維持費", type(f))
		T.eq(view.vanilla("{cost}/year"), "{cost}/年", type(f))
		T.eq(view.vanilla("Unknown", "fb"), "fb", type(f))
	end
	for _, f in ipairs({ false, {} }) do
		_G._ = f
		T.eq(view.vanilla("Upkeep", "fb"), "fb", tostring(f))
	end
	_G._ = nil
	T.eq(view.vanilla("Upkeep", "fb"), "fb")
end)
