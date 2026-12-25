-- industry_upgrades/pollution.lua (D-20261120-26, U5): pollution control's
-- two cargo tables (the processing and the raw industries), their slots
-- built up step by step, the choice of a slot's cargo (M.select, where the
-- exclusions of U2 plug in), the group handed to the construction script
-- and the plan, and the raw industries' step names.
local T = ...

local f = T.feature("industry_upgrades")
local ef = T.feature("emission_factors")
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local C = pollution.cargo

local function shorts(list)
	local out = {}
	for i, c in ipairs(list or {}) do out[i] = pollution.short(c) end
	return table.concat(out, ",")
end

local function stocks(...)
	local out = {}
	for _, n in ipairs({ ... }) do out[#out + 1] = { cargoType = C(n) } end
	return out
end

local function sel(group, step, opts) return (table.concat((pollution.select(group, step, opts)), ",")) end

-- The expectations come from the orders (pollution.ORDERS), which may
-- still be swapped after the test games: the same rule written plainly.
-- name: "processing" / "raw"; opts: own (short names), exclude (set),
-- made (set of short names; nil: not known), chosen ({ [slot] = name }),
-- allowed (set; nil: every one; a kept choice is not held to it).
local O = pollution.ORDERS
local function expect(name, step, opts)
	opts = opts or {}
	local own = {}
	for _, n in ipairs(opts.own or {}) do own[n] = true end
	local ex, made, chosen, al = opts.exclude or {}, opts.made, opts.chosen or {}, opts.allowed
	-- (a slot choosing afresh passes over what another slot keeps)
	local reserved = {}
	for _, n in pairs(chosen) do reserved[n] = true end
	local taken, out = {}, {}
	for k = 1, pollution.slots(step) do
		local order = O[name][k]
		local function free(n) return not own[n] and not taken[n] and (al == nil or al[n]) and not reserved[n] end
		local pick
		-- a kept one: any cargo of the base game, a candidate or not (an
		-- older save's), not its own nor an earlier slot's
		local c = chosen[k]
		if type(c) == "string" and groups.tier(c) ~= nil and not own[c] and not taken[c] then pick = c end
		if not pick then for _, n in ipairs(order) do if free(n) and not ex[n] and (made == nil or made[n]) then pick = n; break end end end
		if not pick then for _, n in ipairs(order) do if free(n) and not ex[n] then pick = n; break end end end
		if not pick then for _, n in ipairs(order) do if free(n) then pick = n; break end end end
		if pick then out[#out + 1] = pick; taken[pick] = true end
	end
	return table.concat(out, ",")
end
local function set(list)
	local out = {}
	for _, n in ipairs(list) do out[n] = true end
	return out
end
-- every candidate of both tables but these, as a set and as made
local function everyBut(...)
	local no, out = set({ ... }), {}
	for _, t in pairs(O) do for _, slot in ipairs(t) do for _, n in ipairs(slot) do if not no[n] then out[n] = true end end end end
	return out
end
local EC = pollution.EVERY_CLIMATE
-- what the construction script counts as made without the map (the cargo
-- every new map makes from the start, choice.build)
local SM = pollution.START_MADE
-- what the construction script's slots pass over besides (U2): every
-- level's cargo of the boost, its building material chosen without the map
-- (stocks: the industry's own; ctx: its file, recipe.context)
local function boostEx(own, ctx)
	local made = function(c) return SM[pollution.short(c)] == true end
	return boost.allCargo(boost.groupOf(own, ctx), own, (boost.chooseMaterial(own, made, { allowed = EC })))
end
local function slot1(k) return { [choice.SLOT_KEYS[1]] = k } end
local function madeFn(s) return function(c) return s[pollution.short(c)] == true end end

T.test("orders: as decided (the plan's table, reordered to what the maps make from the start)", function()
	-- D-20261120-26, 「開始時にある貨物から並べ直す」 (aom-design's html, a3f2703)
	local want = {
		processing = {
			"clay,stone,logs,chemicals,sand,fertilizer",
			"chemicals,glass,paper,fabric,sand,sheet_metal,planks",
			"plastic,clay,rubber,paper,sawdust,logs,dyes",
			"sheet_metal,dyes,rubber,sawdust,logs,fertilizer,planks",
		},
		raw = {
			"clay,stone,sand,chemicals",
			"logs,sawdust,planks,fertilizer",
			"chemicals,glass,sand,fertilizer",
			"rubber,plastic,fabric",
		},
	}
	for _, name in ipairs({ "processing", "raw" }) do
		for k = 1, 4 do T.eq(table.concat(O[name][k], ","), want[name][k], name .. " slot " .. k) end
	end
	T.eq(#O.processing, 4); T.eq(#O.raw, 4)
	-- the reference weights are the new orders' firsts too (clay 16,
	-- chemicals 8, plastic 4, sheet metal 8), so the reorder moved no money
	local w = { 16, 16, 24, 24, 28, 28, 36 }
	for i = 1, 7 do
		local sum = 0
		for k = 1, pollution.slots(i) do sum = sum + groups.weight(O.processing[k][1]) end
		T.eq(sum, w[i], "step " .. i); T.eq(pollution.REFERENCE_WEIGHTS[i], w[i], "step " .. i)
	end
end)

T.test("orders: one constant, the tables built from it; no bricks, machines or tools, every cargo known", function()
	for _, name in ipairs({ "processing", "raw" }) do
		local t = pollution.TABLES[name]
		T.eq(#O[name], 4, name); T.eq(#t, 4, name)
		for k, slot in ipairs(t) do
			T.eq(shorts(slot.candidates), table.concat(O[name][k], ","), name .. " slot " .. k .. " as the order")
			T.eq(slot.from, pollution.SLOT_FROM[k]); T.eq(slot.from, 2 * k - 1, name .. " slot " .. k .. " added at step " .. (2 * k - 1))
			T.truthy(type(slot.role) == "table" and slot.role.ja and slot.role.en, "a role")
			T.truthy(#slot.candidates > 0, "never empty")
			local seen = {}
			for j, n in ipairs(O[name][k]) do
				T.truthy(n ~= "bricks" and n ~= "machines" and n ~= "tools", name .. ": " .. n)
				T.eq(seen[n], nil, "no candidate twice in a slot: " .. n); seen[n] = true
				T.truthy(groups.tier(n) ~= nil, "a cargo of the base game: " .. n)
				T.eq(slot.candidates[j], "::/cargos/" .. n .. "/" .. n .. ".cargo", "vanilla's resource name")
			end
		end
	end
	T.eq(pollution.CANDIDATES, pollution.TABLES.processing[1].candidates)
	for i, s in ipairs(pollution.STEPS) do
		for k, c in ipairs(s.cargo) do T.eq(pollution.short(c), O.processing[k][1], "step " .. i .. " slot " .. k) end
	end
end)

T.test("reference weights: seven, growing, positive; said when the orders part from them", function()
	local w = pollution.REFERENCE_WEIGHTS
	T.eq(#w, 7)
	for i = 1, 7 do
		T.truthy(type(w[i]) == "number" and w[i] > 0, "step " .. i)
		if i > 1 then T.truthy(w[i] >= w[i - 1], "step " .. i .. " no lighter") end
	end
	-- the reference industry (a works passing nothing over) with the
	-- orders as they are: a note, not a failure, so swapping an order does
	-- not stop the suite; the weights are then a decision of their own
	for i = 1, 7 do
		local sum = 0
		for k = 1, pollution.slots(i) do sum = sum + (groups.weight(O.processing[k][1]) or 0) end
		if sum ~= w[i] then print(string.format("NOTE pollution.REFERENCE_WEIGHTS[%d] = %d, the orders' firsts weigh %d", i, w[i], sum)) end
	end
end)

T.test("slots: one, one, two, two, three, three and four; nothing out of range", function()
	local want = { 1, 1, 2, 2, 3, 3, 4 }
	for i = 1, 7 do T.eq(pollution.slots(i), want[i], "step " .. i); T.eq(#pollution.STEPS[i].cargo, want[i]) end
	for _, v in ipairs({ 0, 8, -1, 1.5 }) do T.eq(pollution.slots(v), 0, tostring(v)) end
	T.eq(pollution.slots(nil), 0); T.eq(pollution.slots("x"), 0); T.eq(pollution.slots({}), 0)
	T.eq(pollution.slots("3"), 2, "a number as text")
end)

T.test("tableOf: raw for raw, the processing table for A to D, nil and anything unknown", function()
	T.eq(pollution.tableOf("raw"), pollution.TABLES.raw)
	for _, g in ipairs({ "A", "B", "C", "D", "X", 3 }) do T.eq(pollution.tableOf(g), pollution.TABLES.processing, tostring(g)) end
	T.eq(pollution.tableOf(nil), pollution.TABLES.processing)
end)

T.test("select: nothing passed over - each slot's first candidate, built up step by step", function()
	local all = everyBut()
	for step = 1, 7 do
		local firsts = {}
		for k = 1, pollution.slots(step) do firsts[k] = O.processing[k][1] end
		T.eq(sel("B", step, { stocks = stocks("grain", "beverages"), made = madeFn(all) }), table.concat(firsts, ","), "a works, step " .. step)
		for k = 1, pollution.slots(step) do firsts[k] = O.raw[k][1] end
		T.eq(sel("raw", step, { stocks = stocks("coal"), made = madeFn(all) }), table.concat(firsts, ","), "a mine, step " .. step)
		-- the step before is kept
		if step > 1 then
			local before = sel("A", step - 1, {})
			T.eq(sel("A", step, {}):sub(1, #before), before, "step " .. step .. " builds on " .. (step - 1))
		end
	end
end)

T.test("select: the industry's own cargo and what the map does not make are passed over for the next candidate", function()
	for _, name in ipairs({ "processing", "raw" }) do
		local g = name == "raw" and "raw" or "A"
		for k = 1, 4 do
			local first = O[name][k][1]
			-- its own first candidate of slot k
			T.eq(sel(g, 7, { stocks = stocks(first), made = madeFn(everyBut()) }), expect(name, 7, { own = { first }, made = everyBut() }), name .. " own " .. first)
			-- nobody makes it
			T.eq(sel(g, 7, { made = madeFn(everyBut(first)) }), expect(name, 7, { made = everyBut(first) }), name .. " unmade " .. first)
			-- not known what the map makes (the construction script)
			T.eq(sel(g, 7, { stocks = stocks(first) }), expect(name, 7, { own = { first } }), name .. " no map " .. first)
		end
		-- the first two of every slot gone
		local gone = {}
		for k = 1, 4 do gone[#gone + 1] = O[name][k][1]; gone[#gone + 1] = O[name][k][2] end
		local m = everyBut((table.unpack or unpack)(gone))
		T.eq(sel(g, 7, { made = madeFn(m) }), expect(name, 7, { made = m }), name .. " two gone")
	end
end)

T.test("select: exclude plugs in what the slots must not take (U2: the boost's cargo), a set or a function", function()
	for _, name in ipairs({ "processing", "raw" }) do
		local g = name == "raw" and "raw" or "D"
		local ex = { [O[name][1][1]] = true, [O[name][2][1]] = true, [O[name][3][2]] = true }
		T.eq(sel(g, 7, { exclude = ex, made = madeFn(everyBut()) }), expect(name, 7, { exclude = ex, made = everyBut() }), name .. " set")
		T.eq(sel(g, 7, { exclude = function(k) return ex[k] end, made = madeFn(everyBut()) }), expect(name, 7, { exclude = ex, made = everyBut() }), name .. " function")
		T.eq(sel(g, 7, { exclude = ex }), expect(name, 7, { exclude = ex }), name .. " no map")
		-- the result never holds an excluded one while another is free
		for _, k in ipairs((pollution.select(g, 7, { exclude = ex, made = madeFn(everyBut()) }))) do T.eq(ex[k], nil, k) end
	end
	-- no slot repeats an earlier slot's cargo
	for _, name in ipairs({ "processing", "raw" }) do
		local seen = {}
		for _, k in ipairs((pollution.select(name == "raw" and "raw" or "A", 7, {}))) do T.eq(seen[k], nil, k); seen[k] = true end
	end
end)

T.test("select: a kept choice stays while it is a cargo of the base game the slot may take, made or not, a candidate or not", function()
	local P = O.processing
	local keep = P[1][#P[1]]
	T.eq(sel("A", 3, { chosen = { keep }, made = madeFn({}) }), expect("processing", 3, { chosen = { keep }, made = {} }), "kept though nobody makes it")
	T.eq(pollution.select("A", 1, { chosen = { keep }, made = madeFn({}) })[1], keep)
	T.eq(sel("A", 3, { chosen = { nil, P[2][2] }, made = madeFn(everyBut()) }), expect("processing", 3, { chosen = { nil, P[2][2] }, made = everyBut() }), "a later slot's")
	-- not a candidate of the slot but a known cargo (an older save's, built
	-- by the tables of before: D-20261120-26, 「古い貨物のまま残す」): kept
	T.eq(sel("A", 1, { chosen = { "machines" }, made = madeFn(everyBut()) }), "machines", "an older save's machines")
	T.eq(sel("A", 3, { chosen = { "machines", "tools" }, made = madeFn(everyBut()) }), "machines,tools", "every slot's")
	T.eq(sel("A", 3, { chosen = { "bricks" }, made = madeFn(everyBut()) }), "bricks," .. P[2][1], "bricks too; the new slot chosen afresh")
	-- an unknown string: chosen afresh
	T.eq(sel("A", 1, { chosen = { "nonsense" }, made = madeFn(everyBut()) }), P[1][1])
	T.eq(sel("A", 1, { chosen = { "" }, made = madeFn(everyBut()) }), P[1][1], "empty: nothing kept")
	-- the fitted boost's (taken) or an earlier slot's: chosen afresh
	T.eq(sel("A", 1, { chosen = { "machines" }, taken = { machines = true }, made = madeFn(everyBut()) }), P[1][1], "the boost's machines")
	T.eq(sel("A", 3, { chosen = { "glass", "glass" }, made = madeFn(everyBut()) }), "glass," .. P[2][1], "slot 2 repeats slot 1's: chosen afresh")
	-- the industry's own: chosen afresh
	T.eq(sel("A", 1, { stocks = stocks(P[1][1]), chosen = { P[1][1] }, made = madeFn(everyBut()) }), expect("processing", 1, { own = { P[1][1] }, made = everyBut() }))
	-- odd choices
	T.eq(sel("A", 1, { chosen = { 3 } }), P[1][1])
	T.eq(sel("A", 1, { chosen = P[1][2] }), P[1][1], "not a table: none kept")
end)

T.test("select: candidates run out - the first free one, flagged unmade; then even an excluded one; else the slot asks nothing", function()
	for _, name in ipairs({ "processing", "raw" }) do
		local g = name == "raw" and "raw" or "A"
		-- nothing made: each slot's first free candidate, flagged (the card
		-- greys it, as the first steps' cargo, D-20261117-56)
		local list, unmade = pollution.select(g, 7, { made = madeFn({}) })
		T.eq(table.concat(list, ","), expect(name, 7, { made = {} }))
		for _, k in ipairs(list) do T.eq(unmade[k], true, k) end
		-- every candidate of slot 1 excluded: still asked, flagged
		list, unmade = pollution.select(g, 1, { exclude = set(O[name][1]), made = madeFn(everyBut()) })
		T.eq(list[1], O[name][1][1]); T.eq(unmade[O[name][1][1]], true)
		-- every candidate of slot 1 its own: that slot asks nothing (fewer
		-- types), the next ones still do
		local own = {}
		for _, n in ipairs(O[name][1]) do own[#own + 1] = { cargoType = C(n) } end
		list = pollution.select(g, 3, { stocks = own })
		T.eq(table.concat(list, ","), expect(name, 3, { own = O[name][1] }))
		-- no map known: nothing flagged
		list, unmade = pollution.select(g, 1, {})
		T.eq(list[1], O[name][1][1]); T.eq(next(unmade), nil)
		-- made answering anything but true counts as not made
		list, unmade = pollution.select(g, 1, { made = function() return 1 end })
		T.eq(list[1], O[name][1][1]); T.eq(unmade[O[name][1][1]], true)
	end
end)

T.test("select: nil, empty, odd and userdata input stay safe", function()
	local P1 = O.processing[1][1]
	T.eq(sel(nil, 1, nil), P1); T.eq(sel("raw", 1, {}), O.raw[1][1])
	T.eq(sel("A", 0, {}), ""); T.eq(sel("A", 8, {}), ""); T.eq(sel("A", nil, nil), "")
	local ud = newproxy and newproxy(true) or io.stdout
	T.eq(sel("A", 3, { stocks = ud, exclude = ud, made = ud, chosen = ud }), expect("processing", 3), "userdata ignored")
	T.eq(sel("A", 1, { stocks = { 1, "x", {}, ud, { cargoType = ud } } }), P1, "odd entries ignored")
	-- an unknown group: the processing table
	T.eq(sel("nonsense", 3, { stocks = stocks("coal") }), expect("processing", 3, { own = { "coal" } }))
end)

T.test("cargoFor: the group from params (the construction script's), else from the stocks; nothing scaled", function()
	local mine = { { type = "INPUT_STOCK", cargoType = C("tools") }, { type = "OUTPUT_STOCK", cargoType = C("coal") } }
	local own = { "tools", "coal" }
	-- the coal mine's tools stock is an input: told from the stocks alone
	-- it looks like a works; wrap.run hands its group (raw) in params.
	-- (U2: the boost's cargo of every level passed over too, boostEx)
	local mx, cx = boostEx(mine), boostEx(stocks("coal"))
	T.eq(shorts(pollution.cargoFor(3, mine)), expect("processing", 3, { allowed = EC, made = SM, own = own, exclude = mx }))
	local list, factors = pollution.cargoFor(3, mine, { [pollution.GROUP_KEY] = "raw" })
	T.eq(shorts(list), expect("raw", 3, { allowed = EC, made = SM, own = own, exclude = mx })); T.eq(factors[1], 1); T.eq(factors[2], 1)
	T.eq(shorts(pollution.cargoFor(3, stocks("coal"))), expect("raw", 3, { allowed = EC, made = SM, own = { "coal" }, exclude = cx }), "no input stock: raw")
	T.eq(shorts(pollution.cargoFor(3, stocks("coal"), { [pollution.GROUP_KEY] = "C" })), expect("processing", 3, { allowed = EC, made = SM, own = { "coal" }, exclude = cx }))
	-- a group that is not a string: told from the stocks
	T.eq(shorts(pollution.cargoFor(3, stocks("coal"), { [pollution.GROUP_KEY] = 5 })), expect("raw", 3, { allowed = EC, made = SM, own = { "coal" }, exclude = cx }))
	-- the first slot's choice from params (its own key, choice.lua), for every step
	local keep = O.raw[1][2]
	local p = slot1(keep)
	p[pollution.GROUP_KEY] = "raw"
	T.eq(shorts(pollution.cargoFor(7, mine, p)), expect("raw", 7, { allowed = EC, made = SM, own = own, chosen = { keep }, exclude = mx }))
	-- the key of before (D-20261117-56) is not read
	T.eq(shorts(pollution.cargoFor(7, mine, { [pollution.GROUP_KEY] = "raw", [pollution.OLD_CHOICE_KEY] = keep })),
		expect("raw", 7, { allowed = EC, made = SM, own = own, exclude = mx }))
	-- out of range, nil
	local none, nf = pollution.cargoFor(0, mine)
	T.eq(#none, 0); T.eq(#nf, 0)
	T.eq(#pollution.cargoFor(8, mine), 0); T.eq(#pollution.cargoFor(nil, nil, nil), 0)
	T.eq(shorts(pollution.cargoFor(1, nil, nil)), expect("raw", 1, { allowed = EC, made = SM, exclude = boostEx({}) }), "nothing known: raw (groups.of)")
	T.eq(shorts(pollution.cargoFor(1, nil, nil)), "chemicals", "clay of no climate everywhere, stone and sand made by no new map")
	-- groupOf itself
	T.eq(pollution.groupOf({ [pollution.GROUP_KEY] = "D" }, nil), "D")
	T.eq(pollution.groupOf(nil, nil), "raw"); T.eq(pollution.groupOf({}, mine), "B")
	-- the boost takes no group: unchanged
	T.eq(shorts(boost.cargoFor(1, mine, { [pollution.GROUP_KEY] = "raw" })), "planks")
end)

T.test("fromYear: a slot's candidates from the year of the step adding it, either table", function()
	for _, name in ipairs({ "processing", "raw" }) do
		for k, slot in ipairs(O[name]) do
			local y = pollution.STEPS[pollution.SLOT_FROM[k]].year
			for _, n in ipairs(slot) do
				local got = pollution.fromYear(C(n))
				T.truthy(got ~= nil and got <= y, n .. " asked from " .. y .. " at the latest (" .. tostring(got) .. ")")
			end
		end
	end
	T.eq(pollution.fromYear(C(O.processing[1][1])), 1910)
end)


T.test("every climate: the construction script asks no cargo a climate lacks; allowed holds through every fallback", function()
	-- the plan's climate lists: clay temperate and dry, cement, paper and
	-- sawdust subarctic, rubber tropical
	for _, n in ipairs({ "clay", "cement", "paper", "sawdust", "rubber", "bricks", "machines" }) do T.eq(EC[n], nil, n) end
	for _, name in ipairs({ "processing", "raw" }) do
		local g = name == "raw" and "raw" or "A"
		for step = 1, 7 do
			for _, c in ipairs((pollution.cargoFor(step, {}, { [pollution.GROUP_KEY] = g }))) do
				T.truthy(EC[pollution.short(c)], name .. " step " .. step .. ": " .. c)
			end
		end
		-- the raw table's last slot without the map: plastic, not rubber
		T.eq(shorts(pollution.cargoFor(7, stocks("coal"), { [pollution.GROUP_KEY] = g })), expect(name, 7, { own = { "coal" }, allowed = EC, made = SM, exclude = boostEx(stocks("coal")) }))
	end
	-- a kept choice of the game script (made on the map) is built though
	-- not of every climate
	local keep = "clay"
	local kp = slot1(keep)
	kp[pollution.GROUP_KEY] = "A"
	T.eq(pollution.cargoFor(1, {}, kp)[1], C(keep))
	-- allowed never gives way, even when nothing else is left: the slot asks nothing
	T.eq(sel("raw", 7, { allowed = { sand = true } }), "sand", "the other slots have no allowed candidate")
	T.eq(sel("raw", 1, { allowed = function(k) return k == "stone" end, made = madeFn({}) }), "stone")
	T.eq(sel("raw", 1, { allowed = {}, made = madeFn(everyBut()) }), "")
end)

------------------------------------------------------------------------
-- the construction script and the plan
------------------------------------------------------------------------

local function coalCon()
	return {
		isIndustry = true,
		params = { { key = "inputEnabled", values = { "Off", "On" }, defaultIndex = 2 } },
		updateScript = { fileName = "coal_mine.script@updateFn",
			params = { stockListConfig = {
				stocks = { { type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 } },
				rules = { { input = { { 0 } }, output = { [C("coal")] = 16 }, capacity = 20 }, { input = { { 13 } }, output = {}, capacity = 4, booster = true } },
			}, emissionConfig = { main = { { noise = 2, pollution = 10 }, { noise = 20, pollution = 250 } } } } },
	}
end

local function resultOf(config)
	local sub = { industry = { productionLevel = 1 }, stocks = {}, rules = {} }
	for i, s in ipairs(config.stocks) do sub.stocks[i] = { type = s.type, cargoType = s.cargoType, capacity = s.capacity } end
	for i, r in ipairs(config.rules) do
		sub.rules[i] = { input = r.input, output = r.output, capacity = r.capacity, booster = r.booster or false, boostFactor = r.booster and 1 or nil }
	end
	return { subconstructions = { { models = {} }, sub } }
end

local function added(res)
	local out = {}
	for _, st in ipairs(recipe.industrySub(res).stocks) do
		if st.decayRateFactor == 0 then out[#out + 1] = pollution.short(st.cargoType) end
	end
	return table.concat(out, ",")
end

T.test("wrap.run: a raw original asks the raw table, a works the processing one; the params are not changed", function()
	wrap.reset()
	wrap.useFnImpl = function() return function(c) return resultOf(c.stockListConfig) end end
	local own = { "tools", "coal" }
	local d = coalCon()
	wrap.patchCon("::/industries/coal_mine/coal_mine.con", d, {})
	local keep = O.raw[1][2]
	local params = slot1(keep)
	params[pollution.PARAM_KEY] = pollution.paramValue(3)
	local res = wrap.run(d.updateScript.params, params)
	-- (U2: the boost's cargo of every level passed over, here the raw
	-- industries' lists, B's for now)
	local mine = coalCon().updateScript.params.stockListConfig.stocks
	T.eq(added(res), expect("raw", 3, { allowed = EC, made = SM, own = own, chosen = { keep }, exclude = boost.allCargo("raw", mine) }),
		"the coal mine (its tools only a booster's): raw")
	T.eq(params[pollution.GROUP_KEY], nil, "the construction's params left alone")
	-- the same stocks under a works' name: the processing table
	local w = coalCon()
	wrap.patchCon("::/industries/brewery/brewery.con", w, {})
	w.updateScript.params[wrap.MARKER].original = "::/industries/brewery/brewery.script@updateFn"
	res = wrap.run(w.updateScript.params, { [pollution.PARAM_KEY] = pollution.paramValue(3) })
	T.eq(added(res), expect("processing", 3, { allowed = EC, made = SM, own = own, exclude = boost.allCargo("B", mine) }))
	-- another mod's industry without a production input: raw; the
	-- construction script cannot see the map: the first free candidates
	local o = coalCon()
	o.updateScript.params.stockListConfig.stocks[1].type = "OUTPUT_STOCK"
	wrap.patchCon("other::/x/thing.con", o, {})
	res = wrap.run(o.updateScript.params, { [pollution.PARAM_KEY] = pollution.paramValue(7) })
	T.eq(added(res), expect("raw", 7, { allowed = EC, made = SM, own = own, exclude = boost.allCargo("raw", mine) }))
	wrap.useFnImpl = nil
	wrap.reset()
end)

------------------------------------------------------------------------
-- the raw industries' step names
------------------------------------------------------------------------

T.test("names: the raw industries' steps have names of their own under step_raw_<key>; the others keep theirs", function()
	for i, s in ipairs(pollution.STEPS) do
		T.truthy(type(s.rawName) == "table" and s.rawName.ja and s.rawName.en, "step " .. i)
		T.truthy(s.rawName.ja ~= s.name.ja, "step " .. i .. " named apart")
		T.eq(view.stepKey(i, pollution, "raw"), "step_raw_" .. s.key)
		for _, g in ipairs({ "A", "D" }) do T.eq(view.stepKey(i, pollution, g), "step_" .. s.key) end
		T.eq(view.stepKey(i, pollution), "step_" .. s.key, "no group: the old key")
		T.eq(f.strings["step_raw_" .. s.key].ja, s.rawName.ja)
		T.eq(f.strings["step_" .. s.key].ja, s.name.ja)
	end
	-- the boost's own raw names (2026-11-23) under the same form
	T.eq(view.stepKey(1, boost, "raw"), "step_raw_" .. boost.STEPS[1].key)
end)

T.test("names: the construction menu names a raw industry's steps by their raw names", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ ef, f }, T.options({ ef, f }, {}), addModifier)
	local function stepValues(d)
		for _, p in ipairs(d.params) do
			if p.key == pollution.PARAM_KEY then return p.values end
		end
	end
	local raw = stepValues(w.applyModifiers("loadConstruction", "::/industries/coal_mine/coal_mine.con", coalCon()))
	T.eq(raw[2], pollution.STEPS[1].rawName.en); T.eq(raw[8], pollution.STEPS[7].rawName.en)
	local works = stepValues(w.applyModifiers("loadConstruction", "::/industries/brewery/brewery.con", coalCon()))
	T.eq(works[2], pollution.STEPS[1].name.en)
end)

-- D-20261215-01 changed only the factors (f) and the first two years: the
-- money and the cargo of every level stay as they were (the values below
-- are c63faa80's, before the change). The upkeep is reckoned through
-- unitPrice, which divides by (1 - f): it must come back to the same sum.
T.test("D-20261215-01: every level's upkeep, cost, share and cargo amounts as before the new factors", function()
	local rules = { { output = { steel = 1 }, capacity = 5000 } }
	local st = { { cargoType = C("coal") }, { cargoType = C("iron_ore") } }
	local want = {
		{ "chemicals=25x4/100", 5000, 7100, 47400, 200000, 474000, 0.04, 1 },
		{ "chemicals=38x4/100", 10000, 14200, 94800, 200000, 474000, 0.04, 1 },
		{ "chemicals=38x4/100,logs=33x4/100", 20000, 28400, 189600, 400000, 948000, 0.04, 2 },
		{ "chemicals=38x4/100,logs=50x4/100", 35000, 49700, 331800, 700000, 1659000, 0.04, 2 },
		{ "chemicals=38x4/200,logs=50x4/200,fertilizer=14x4/200", 55000, 78100, 521400, 1000000, 2370000, 0.04, 3 },
		{ "chemicals=38x4/200,logs=50x4/200,fertilizer=21x4/200", 80000, 113600, 758400, 1500000, 3555000, 0.04, 3 },
		{ "chemicals=38x4/200,logs=67x4/200,fertilizer=33x4/200,plastic=17x4/200", 160000, 227200, 1516800, 4000000, 9480000, 0.12, 4 },
	}
	T.eq(#pollution.STEPS, #want)
	for i, w in ipairs(want) do
		local parts = {}
		for _, n in ipairs(recipe.needs(i, st, rules)) do
			parts[#parts + 1] = pollution.short(n.cargo) .. "=" .. n.lot .. "x" .. n.rate .. "/" .. n.capacity
		end
		T.eq(table.concat(parts, ","), w[1], "cargo of level " .. i)
		T.eq(pollution.upkeep(i, 1, { pollution = 250 }), w[2], "upkeep at 250, level " .. i)
		T.eq(pollution.upkeep(i, 1, { pollution = 355 }), w[3], "upkeep at 355, level " .. i)
		T.eq(pollution.upkeep(i, 2.37, { pollution = 1000 }), w[4], "upkeep at 1000 x 2.37, level " .. i)
		T.eq(pollution.cost(i, 1), w[5], "cost of level " .. i)
		T.eq(pollution.cost(i, 2.37), w[6], "cost x 2.37 of level " .. i)
		T.eq(pollution.share(i), w[7], "share of level " .. i)
		T.eq(pollution.slots(i), w[8], "slots of level " .. i)
	end
end)
