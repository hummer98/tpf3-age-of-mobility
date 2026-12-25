-- industry_upgrades: no stock of a cargo the map's economy hides. The base
-- hides every cargo whose categoryList does not name the map's economy
-- (base/mod.script.tl: fish on dry maps, vegetables on subarctic ones), and
-- a rebuild proposal with a stock of one ends the game (create_proposal_data
-- .cpp:1047, "stk.m_cargoTypeRep->IsVisible(stock.cargoType)"): on
-- 2026-11-26 a subarctic crop farm's Workers' huts (boost step 1, U6)
-- asked fish, meat, vegetables and tinned food, the vegetables hidden.
-- Regression: the game script sends only the foods the map shows
-- (raw_boost.FOODS_KEY), refuses a step whose rebuild would stock a hidden
-- cargo (nothing sent, nothing charged, not offered on the card), and the
-- construction script drops a hidden cargo where it can read visibility.
local T = ...

T.fresh()
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"

local C = pollution.cargo
local ALL5 = "fish,meat,vegetables,tinned_food,beverages"
local function names(list)
	local out = {}
	for i, c in ipairs(list or {}) do out[i] = pollution.short(type(c) == "table" and c.cargo or c) end
	return table.concat(out, ",")
end

------------------------------------------------------------------------
-- the pure parts
------------------------------------------------------------------------

T.test("hidden cargo: the foods' key - written from what the map shows, read back as a set; none for an empty value; every climate's without the key", function()
	T.eq(rawBoost.foodsValue(nil), ALL5)
	T.eq(rawBoost.foodsValue(function(k) return k ~= "vegetables" end), "fish,meat,tinned_food,beverages", "subarctic")
	T.eq(rawBoost.foodsValue(function(k) return k ~= "fish" end), "meat,vegetables,tinned_food,beverages", "dry")
	-- beverages are not of the tropical economy (D-20261202-08)
	T.eq(rawBoost.foodsValue(function(k) return k ~= "beverages" end), "fish,meat,vegetables,tinned_food", "tropical")
	T.eq(rawBoost.foodsValue(function() return false end), "")
	local function set(t)
		local out = {}
		for k in pairs(t) do out[#out + 1] = k end
		table.sort(out)
		return table.concat(out, ",")
	end
	T.eq(set(rawBoost.allowedFoods({ [rawBoost.FOODS_KEY] = "fish,meat,tinned_food" })), "fish,meat,tinned_food")
	T.eq(set(rawBoost.allowedFoods({ [rawBoost.FOODS_KEY] = "" })), "", "an empty value allows none")
	-- no key (a rebuild not of ours): the foods of every base economy only
	T.eq(set(rawBoost.allowedFoods({})), "meat,tinned_food")
	T.eq(set(rawBoost.allowedFoods(nil)), "meat,tinned_food")
	T.eq(set(rawBoost.allowedFoods({ [rawBoost.FOODS_KEY] = 5 })), "meat,tinned_food", "not a string: as without it")
	-- choice.params carries it only when given (a works has none)
	T.eq(choice.params({ rawMode = rawBoost.WORKERS, foods = "meat" })[rawBoost.FOODS_KEY], "meat")
	T.eq(choice.params({})[rawBoost.FOODS_KEY], nil)
end)

-- a crop farm of the base as industryutil builds it on a subarctic map: the
-- base stripped its vegetables (fertilizer in, grain out), on a temperate
-- one both outputs
local function farmResult(outs)
	local stocks = { { type = "INPUT_STOCK", cargoType = C("fertilizer"), capacity = 100 } }
	local out = {}
	for _, c in ipairs(outs) do
		stocks[#stocks + 1] = { type = "OUTPUT_STOCK", cargoType = C(c), capacity = 300 }
		out[C(c)] = 16
	end
	local sub = { industry = { productionLevel = 1 }, stocks = stocks,
		rules = { { input = { { 0 } }, output = out, capacity = 11.4 }, { input = { { 17 } }, output = {}, capacity = 4, booster = true, boostFactor = 1 } },
		personCapacity = { type = "INDUSTRIAL", capacity = 20 }, metadata = {} }
	return { subconstructions = { { models = {} }, sub } }
end
local function stockNames(sub)
	local out = {}
	for i, st in ipairs(sub.stocks) do out[i] = pollution.short(st.cargoType) end
	return table.concat(out, ",")
end

T.test("hidden cargo: recipe.apply - a crop farm's Workers' huts with the subarctic key ask fish, meat and tinned food, never vegetables", function()
	local r = farmResult({ "grain" })
	local ctx = recipe.context({ original = "::/industries/farm/farm.script@updateFn" }, recipe.industrySub(r))
	local _, needs = recipe.apply(r, 1, boost, { [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = "fish,meat,tinned_food" }, ctx)
	T.eq(names(needs), "fish,meat,tinned_food")
	T.eq(stockNames(recipe.industrySub(r)), "fertilizer,fish,meat,tinned_food,grain")
	-- the same farm on a temperate map: its own vegetables left out, as before
	local r2 = farmResult({ "vegetables", "grain" })
	local ctx2 = recipe.context({ original = "::/industries/farm/farm.script@updateFn" }, recipe.industrySub(r2))
	local _, needs2 = recipe.apply(r2, 1, boost, { [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = ALL5 }, ctx2)
	T.eq(names(needs2), "fish,meat,tinned_food,beverages")
	-- without the key: every climate's foods only (nothing a map may hide)
	local r3 = farmResult({ "grain" })
	local ctx3 = recipe.context({ original = "::/industries/farm/farm.script@updateFn" }, recipe.industrySub(r3))
	local _, needs3 = recipe.apply(r3, 1, boost, { [rawBoost.MODE_KEY] = rawBoost.WORKERS }, ctx3)
	T.eq(names(needs3), "meat,tinned_food")
	-- no food the map shows: nothing added, why "no cargo"
	local r4 = farmResult({ "grain" })
	local ctx4 = recipe.context({ original = "::/industries/farm/farm.script@updateFn" }, recipe.industrySub(r4))
	local _, needs4, why = recipe.apply(r4, 1, boost, { [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = "" }, ctx4)
	T.eq(needs4, nil); T.eq(why, "no cargo")
	T.eq(stockNames(recipe.industrySub(r4)), "fertilizer,grain", "the farm left as it was")
end)

T.test("hidden cargo: recipe.apply's last guard - ctx.visible false drops that cargo, nil (unreadable) keeps it; all dropped is 'no cargo'", function()
	local function run(visible, params)
		local r = farmResult({ "grain" })
		local ctx = recipe.context({ original = "::/industries/farm/farm.script@updateFn" }, recipe.industrySub(r))
		ctx.visible = visible
		local _, needs, why = recipe.apply(r, 1, boost, params, ctx)
		return needs, why, recipe.industrySub(r)
	end
	local P = { [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = ALL5 }
	local needs, _, sub = run(function(c) return pollution.short(c) ~= "vegetables" end, P)
	T.eq(names(needs), "fish,meat,tinned_food,beverages")
	T.eq(stockNames(sub), "fertilizer,fish,meat,tinned_food,beverages,grain")
	-- one rule a food: no rule for the dropped one
	local ours = 0
	for _, rule in ipairs(sub.rules) do if boost.isOurs(rule) then ours = ours + 1 end end
	T.eq(ours, 4)
	needs = run(function() return nil end, P)
	T.eq(names(needs), ALL5, "unreadable: kept")
	local none, why = run(function() return false end, P)
	T.eq(none, nil); T.eq(why, "no cargo")
end)

T.test("hidden cargo: wrap.cargoVisible - isVisible, else getAll's visible ones, false without a type, nil without the api; the construction script drops a hidden food", function()
	local saved = api.res.cargoTypeRep
	local ok, err = pcall(function()
		local ids = { [C("fish")] = 1, [C("meat")] = 2, [C("vegetables")] = 3, [C("tinned_food")] = 4, [C("beverages")] = 5 }
		api.res.cargoTypeRep = { find = function(n) return ids[n] or -1 end, isVisible = function(id) return id ~= 3 end }
		wrap.reset()
		T.eq(wrap.cargoVisible(C("vegetables")), false); T.eq(wrap.cargoVisible(C("fish")), true)
		T.eq(wrap.cargoVisible(3), false, "an id")
		T.eq(wrap.cargoVisible(C("nothing")), false, "no type")
		-- getAll (visible only) when isVisible is not there
		api.res.cargoTypeRep = { find = function(n) return ids[n] or -1 end, getAll = function() return { [1] = "fish", [2] = "meat", [4] = "tinned_food" } end }
		wrap.reset()
		T.eq(wrap.cargoVisible(C("vegetables")), false); T.eq(wrap.cargoVisible(C("meat")), true)
		-- neither: unknown
		api.res.cargoTypeRep = { find = function(n) return ids[n] or -1 end }
		wrap.reset()
		T.eq(wrap.cargoVisible(C("vegetables")), nil)
		api.res.cargoTypeRep = { find = function() error("no resources here") end }
		wrap.reset()
		T.eq(wrap.cargoVisible(C("fish")), nil)
		-- the construction script: the subarctic farm given all five foods
		-- (a key of a temperate map, or a mod's) builds no vegetables
		api.res.cargoTypeRep = { find = function(n) return ids[n] or -1 end, isVisible = function(id) return id ~= 3 end }
		wrap.reset()
		wrap.useFnImpl = function() return function() return farmResult({ "grain" }) end end
		local d = { isIndustry = true, params = {}, updateScript = { fileName = "farm.script@updateFn", params = { stockListConfig = {} } } }
		wrap.patchCon("::/industries/farm/farm.con", d, {})
		local res = wrap.run(d.updateScript.params, { [boost.PARAM_KEY] = boost.paramValue(1), [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = ALL5 })
		T.eq(stockNames(recipe.industrySub(res)), "fertilizer,fish,meat,tinned_food,beverages,grain")
		-- a tropical map hides beverages: the construction script drops them
		-- too (a key of another climate, or a mod's)
		api.res.cargoTypeRep = { find = function(n) return ids[n] or -1 end, isVisible = function(id) return id ~= 5 end }
		wrap.reset()
		local d2 = { isIndustry = true, params = {}, updateScript = { fileName = "farm.script@updateFn", params = { stockListConfig = {} } } }
		wrap.patchCon("::/industries/farm/farm.con", d2, {})
		res = wrap.run(d2.updateScript.params, { [boost.PARAM_KEY] = boost.paramValue(1), [rawBoost.MODE_KEY] = rawBoost.WORKERS, [rawBoost.FOODS_KEY] = ALL5 })
		T.eq(stockNames(recipe.industrySub(res)), "fertilizer,fish,meat,vegetables,tinned_food,grain")
	end)
	api.res.cargoTypeRep = saved
	wrap.useFnImpl = nil
	wrap.reset()
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- the game script (the mock world)
------------------------------------------------------------------------

local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local ALL = { "emission_factors", "industry_upgrades" }
local MODULES = { "hummer_age_of_mobility::/features/industry_upgrades/world.lua" }
local FARM = "industries/farm/farm.con"
local function applyKind(w, c, kind, step)
	T.worker(ALL, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY, { construction = c, kind = kind, step = step })
end
local function send(w) T.worker(ALL, w, { modules = MODULES }).update(nil, w.state, 1) end
local function readAll(w, ind)
	return T.worker(ALL, w, { modules = MODULES }).guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
end
-- the map hides these cargo (short names), as the base's postRun does
local function hide(w, list)
	local hidden = {}
	for _, k in ipairs(list) do hidden[w.cargoId(k)] = true end
	api.res.cargoTypeRep.isVisible = function(id) return not hidden[id] end
	wrap.reset()
end
local function stockIds(w, ind)
	local out = {}
	-- (userdata, as the engine's list: indexed, not walked by ipairs)
	local list = w.components[ind].STOCK_LIST.stocks
	for i = 1, #list do out[list[i].cargoType] = true end
	return out
end
local function cardText(w, ind)
	return view.texts(readAll(w, ind))
end

T.test("hidden cargo game script: a subarctic crop farm's Workers' huts (the crash of 2026-11-26) - sent without vegetables, built without them, charged", function()
	local w = H.world2()
	w.year = 1920
	hide(w, { "vegetables" })
	-- the foods made somewhere on the map (a fishing ground, a livestock farm)
	for _, k in ipairs({ "fish", "meat", "tinned_food" }) do w.makerOut[C(k)] = 1 end
	w.industry(600, 500, 0, { fileName = FARM })
	-- the card's Lv1 names no vegetables
	local text = cardText(w, 600)
	T.truthy(text:find("N:tinned_food", 1, true), "the foods shown")
	T.eq(text:find("N:vegetables", 1, true), nil, "no vegetables offered")
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	local p = w.rebuilds[1].params
	T.eq(p[rawBoost.FOODS_KEY], "fish,meat,tinned_food,beverages")
	T.eq(p[rawBoost.MODE_KEY], rawBoost.WORKERS)
	w.build()
	send(w)
	local ids = stockIds(w, 600)
	T.eq(ids[w.cargoId("vegetables")], nil, "no vegetables stock")
	T.truthy(ids[w.cargoId("fish")] and ids[w.cargoId("meat")] and ids[w.cargoId("tinned_food")] and ids[w.cargoId("beverages")], "the four foods stocked")
	T.eq(w.logsWith("rebuilt"), 1)
	T.eq(#w.journal, 1, "the fitting charged once")
	wrap.reset()
end)

T.test("hidden cargo game script: a dry map hides fish - the key says meat, vegetables, tinned food and beverages", function()
	local w = H.world2()
	hide(w, { "fish" })
	w.makerOut[C("meat")] = 1
	w.industry(600, 500, 0, { fileName = FARM })
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	T.eq(w.rebuilds[1].params[rawBoost.FOODS_KEY], "meat,vegetables,tinned_food,beverages")
	wrap.reset()
end)

T.test("hidden cargo game script: a tropical map hides beverages (D-20261202-08) - the key and the farm's stocks have none, the rebuild goes through", function()
	local w = H.world2()
	hide(w, { "beverages" })
	w.makerOut[C("meat")] = 1
	w.industry(600, 500, 0, { fileName = FARM })
	T.eq(cardText(w, 600):find("N:beverages", 1, true), nil, "no beverages offered")
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	T.eq(w.rebuilds[1].params[rawBoost.FOODS_KEY], "fish,meat,vegetables,tinned_food")
	-- (the mock asserts on a hidden stock as the engine does)
	w.build()
	send(w)
	local ids = stockIds(w, 600)
	T.eq(ids[w.cargoId("beverages")], nil, "no beverages stock")
	T.truthy(ids[w.cargoId("tinned_food")], "tinned food stocked")
	T.eq(w.logsWith("rebuilt"), 1)
	wrap.reset()
end)

T.test("hidden cargo game script: every food hidden - refused before the rebuild, nothing sent, nothing charged; the card's level says no cargo is left", function()
	local w = H.world2()
	hide(w, { "fish", "meat", "vegetables", "tinned_food", "beverages" })
	w.industry(600, 500, 0, { fileName = FARM })
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 0)
	T.eq(#w.journal, 0)
	T.eq(w.logsWith("request ignored: construction 500 boost step 1: no cargo left to ask for"), 1)
	-- the card shows the level greyed with why (the existing "no cargo" row)
	T.truthy(cardText(w, 600):find(view.STRINGS.no_cargo_left.en, 1, true), "no cargo left said")
	wrap.reset()
end)

T.test("hidden cargo game script: a kept choice the map hides (pollution control's slot 1 clay) - a rebuild that would stock it refused and not offered", function()
	local w = H.world2()
	-- a works whose params keep clay in slot 1 (chosen on another map, or
	-- by a mod): the next rebuild of any kind would build its stock (built
	-- before the map hides clay: the mock asserts on a hidden stock as the
	-- engine does)
	w.industry(700, 650, 1, { choices = { [choice.SLOT_KEYS[1]] = "clay", [choice.MATERIAL_KEY] = choice.NONE } })
	hide(w, { "clay" })
	applyKind(w, 650, "storage", 1)
	send(w)
	T.eq(#w.rebuilds, 0, table.concat(w.logs or {}, " | "))
	T.eq(#w.journal, 0)
	T.eq(w.logsWith("does not have (clay)"), 1)
	-- the card offers no storage level then
	local card
	for _, c in ipairs(readAll(w, 700).cards) do if c.id == "storage" then card = c end end
	T.truthy(card, "a storage card")
	local function buys(c)
		local n = 0
		for _, part in ipairs(c.parts) do for _, b in ipairs(part) do if b.t == "buy" then n = n + #b.items end end end
		return n
	end
	T.eq(buys(card), 0, "no level offered")
	-- the same works on a map that shows clay: offered, and sent
	hide(w, {})
	for _, c in ipairs(readAll(w, 700).cards) do if c.id == "storage" then card = c end end
	T.truthy(buys(card) > 0, "offered where clay is shown")
	applyKind(w, 650, "storage", 1)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	T.eq(w.rebuilds[1].params[choice.SLOT_KEYS[1]], "clay", "kept")
	wrap.reset()
end)

T.test("hidden cargo game script: a map showing every food (temperate, as the mock) - the key holds all five, the farm's proposal as before; a works' carries no key", function()
	local w = H.world2()
	w.makerOut[C("meat")] = 1
	w.industry(600, 500, 0, { fileName = FARM })
	applyKind(w, 500, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, table.concat(w.logs or {}, " | "))
	T.eq(w.rebuilds[1].params[rawBoost.FOODS_KEY], ALL5)
	w.build()
	local ids = stockIds(w, 600)
	for _, k in ipairs({ "fish", "meat", "vegetables", "tinned_food", "beverages" }) do T.truthy(ids[w.cargoId(k)], k .. " stocked") end
	-- a chemical plant (a works): its rebuild has no foods key
	w.industry(700, 650, 0)
	applyKind(w, 650, "storage", 1)
	send(w)
	T.eq(#w.rebuilds, 2, table.concat(w.logs or {}, " | "))
	T.eq(w.rebuilds[2].params[rawBoost.FOODS_KEY], nil)
end)
