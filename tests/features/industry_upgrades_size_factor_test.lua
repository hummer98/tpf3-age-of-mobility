-- industry_upgrades: the card's cargo amounts of a smaller industry. Vanilla
-- builds an industry's production rules with consumptionFactor =
-- params.sizeFactor (industryutil.lua, build 40456: 412, 447), and the
-- rebuild sizes our stocks by those built rules (recipe.apply); the card
-- planned from the construction resource's rules (world.resource), which
-- have no consumptionFactor, so a smaller industry's card promised the
-- full size's cargo. Regression of the e2e of 2026-12-09 (Maidstone Oil
-- Refinery, sizeFactor 0.538): pollution control shown 52 / 76 / 76 + 16 /
-- 76 + 24 a year, built 28 / 40 / 40 + 8 / 40 + 12 (decided "A",
-- 2026-12-09: the card plans as the rebuild builds, from the params).
local T = ...

T.fresh()
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"

local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local C = pollution.cargo
local MAIDSTONE = 0.538

-- oil_refinery.con (build 40456): crude oil in, fuel 2 + chemicals 4 +
-- fertilizer 1 out, 22.8125 x 8 a cycle
local REFINERY = "industries/oil_refinery/oil_refinery.con"
local function refinery()
	return {
		stocks = {
			{ type = "INPUT_STOCK", cargoType = C("crude_oil"), capacity = 800 },
			{ type = "OUTPUT_STOCK", cargoType = C("fuel"), capacity = 400 },
			{ type = "OUTPUT_STOCK", cargoType = C("chemicals"), capacity = 800 },
			{ type = "OUTPUT_STOCK", cargoType = C("fertilizer"), capacity = 300 },
		},
		rules = { { input = { { 4 } }, output = { [C("fuel")] = 2, [C("chemicals")] = 4, [C("fertilizer")] = 1 }, capacity = 22.8125 * 8 } },
	}
end

-- "clay 28, planks 8": a plan's (or a rebuild's) needs as names and the
-- year's amounts
local function line(needs)
	local out = {}
	for i, n in ipairs(needs or {}) do out[i] = pollution.short(n.cargo) .. " " .. tostring(n.perYear) end
	return table.concat(out, ", ")
end

-- what the card plans: the resource's stocks and rules, through
-- recipe.sizedRules with the construction's params (as the card does)
local function card(cfg, params, steps)
	return recipe.plan(cfg.stocks, recipe.sizedRules(cfg.rules, params), steps, params, { con = REFINERY })
end

-- what the rebuild builds: the original's result (every production rule
-- consumptionFactor = sizeFactor, H.result) with each kind applied in the
-- wrapper's order, the group in the params (as wrap.run)
local function rebuild(cfg, params, steps)
	local r = H.result(cfg, params.sizeFactor)
	local sub = recipe.industrySub(r)
	local ctx = recipe.context({ con = REFINERY }, sub)
	local p = {}
	for k, v in pairs(params) do p[k] = v end
	for _, kind in ipairs(kinds.APPLY) do p[kind.PARAM_KEY] = kind.paramValue(tonumber(steps[kind.ID]) or 0) end
	p[pollution.GROUP_KEY] = groups.of(ctx.industry, sub.stocks, sub.rules, recipe.isInputStock)
	local out = {}
	for _, kind in ipairs(kinds.APPLY) do
		local step = tonumber(steps[kind.ID]) or 0
		if step > 0 then
			local _, added = recipe.apply(r, step, kind, p, ctx)
			out[kind.ID] = added
		end
	end
	return out
end

T.test("sizedRules: each production rule takes params.sizeFactor, a booster none; without one the rules as they are; copies, the resource's untouched", function()
	local rules = { { output = { a = 1 }, capacity = 10 }, { output = {}, capacity = 4, booster = true, boostFactor = 1 } }
	local s = recipe.sizedRules(rules, { sizeFactor = 0.5 })
	T.eq(s[1].consumptionFactor, 0.5); T.eq(s[1].capacity, 10); T.eq(s[1].output.a, 1)
	T.eq(s[2].consumptionFactor, nil, "a booster: none (industryutil)"); T.eq(s[2].boostFactor, 1)
	T.eq(rules[1].consumptionFactor, nil, "the cached resource's rule not written")
	T.truthy(s[1] ~= rules[1], "a copy")
	-- no sizeFactor (another mod's script, or none): the rules as before
	T.eq(recipe.sizedRules(rules, {})[1], rules[1])
	T.eq(recipe.sizedRules(rules, nil)[1], rules[1])
	T.eq(recipe.sizedRules(rules, { sizeFactor = "x" })[1], rules[1], "not a number: as without one")
	-- a rule that had one of its own (another mod's resource) and no sizeFactor: kept
	T.eq(recipe.sizedRules({ { output = { a = 1 }, capacity = 1, consumptionFactor = 0.7 } }, nil)[1].consumptionFactor, 0.7)
	T.eq(#recipe.sizedRules(nil, { sizeFactor = 0.5 }), 0)
	T.eq(#recipe.sizedRules({}, { sizeFactor = 0.5 }), 0)
	T.near(recipe.productionPerYear(s), 0.5 * 10, 1e-12)
end)

T.test("sizeFactor: Maidstone's refinery (0.538) - the card's pollution control levels 1-4 are what the rebuild builds (28 / 40 / 40+8 / 40+12), a full-size one's as before (52 / 76 / 76+16 / 76+24)", function()
	local cfg = refinery()
	local want = { [MAIDSTONE] = { "clay 28", "clay 40", "clay 40, planks 8", "clay 40, planks 12" },
		[1] = { "clay 52", "clay 76", "clay 76, planks 16", "clay 76, planks 24" } }
	for _, f in ipairs({ MAIDSTONE, 1 }) do
		for step = 1, 4 do
			-- Maidstone's choice: clay in the first slot, planks in the second
			local params = { sizeFactor = f, [choice.SLOT_KEYS[1]] = "clay", [choice.SLOT_KEYS[2]] = "planks" }
			local steps = { [pollution.ID] = step }
			local shown = line(card(cfg, params, steps)[pollution.ID].needs)
			T.eq(shown, want[f][step], "card, sizeFactor " .. f .. " level " .. step)
			T.eq(shown, line(rebuild(cfg, params, steps)[pollution.ID]), "card = rebuild, sizeFactor " .. f .. " level " .. step)
		end
	end
	-- no sizeFactor at all (industryutil: 1): the full size's
	T.eq(line(card(cfg, { [choice.SLOT_KEYS[1]] = "clay" }, { [pollution.ID] = 1 })[pollution.ID].needs), "clay 52")
end)

T.test("sizeFactor: the boost's levels on the card are what the rebuild builds, at 0.538 and at full size; with pollution control fitted too", function()
	local cfg = refinery()
	for _, f in ipairs({ MAIDSTONE, 1 }) do
		for step = 1, #boost.STEPS do
			for _, pol in ipairs({ 0, 3 }) do
				local params = { sizeFactor = f }
				local steps = { [boost.ID] = step, [pollution.ID] = pol }
				local plan = card(cfg, params, steps)
				local built = rebuild(cfg, params, steps)
				local where = "sizeFactor " .. f .. " boost " .. step .. " pollution " .. pol
				T.eq(line(plan[boost.ID].needs), line(built[boost.ID]), where)
				if pol > 0 then T.eq(line(plan[pollution.ID].needs), line(built[pollution.ID]), where .. " (pollution control)") end
			end
		end
	end
	-- and smaller than the full size's (the bug: the same at both)
	local small = card(cfg, { sizeFactor = MAIDSTONE }, { [boost.ID] = 1 })[boost.ID].needs[1].perYear
	local full = card(cfg, { sizeFactor = 1 }, { [boost.ID] = 1 })[boost.ID].needs[1].perYear
	T.truthy(small < full, small .. " < " .. full)
end)

------------------------------------------------------------------------
-- the card itself (the mock world: a chemical plant)
------------------------------------------------------------------------

local ALL = { "emission_factors", "industry_upgrades" }
local MODULES = { "hummer_age_of_mobility::/features/industry_upgrades/world.lua" }
-- the cargo chosen as a rebuild leaves it (choice.lua): the card and the
-- mock's rebuild would otherwise choose apart, not what this is about
local CHOSEN = { [choice.SLOT_KEYS[1]] = "clay", [choice.MATERIAL_KEY] = "bricks" }

-- the card's data (cardData) as handed to view.model: the numbers before
-- the view rounds them
local function cardData(w, ind)
	local seen
	local model = view.model
	view.model = function(d, tr) seen = d; return model(d, tr) end
	local ok, err = pcall(function()
		T.worker(ALL, w, { modules = MODULES }).guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
	end)
	view.model = model
	if not ok then error(err, 0) end
	return seen
end
local function section(d, id)
	for _, s in ipairs(d.sections or {}) do if s.kind == id then return s end end
	return nil
end
local function option(sec, step)
	for _, o in ipairs(sec.options or {}) do if o.step == step then return o end end
	return nil
end
local function amounts(list)
	local out = {}
	for i, n in ipairs(list or {}) do out[i] = tostring(n.name) .. " " .. tostring(n.perYear) end
	return table.concat(out, ", ")
end
-- the fitted booster rows as the card reads them from the built industry
local function liveRows(sec)
	local out = {}
	for i, s in ipairs(sec.live and sec.live.stocks or {}) do out[i] = { name = s.name, perYear = s.perYear } end
	return out
end

T.test("sizeFactor: the card - a level's cargo before it is bought is the cargo it runs on once built (0.538 and full size; pollution control and the boost)", function()
	for _, f in ipairs({ MAIDSTONE, 1 }) do
		for _, kind in ipairs({ pollution, boost }) do
			local w = H.world2()
			w.industry(500, 400, 0, { sizeFactor = f, choices = CHOSEN })
			local before = option(section(cardData(w, 500), kind.ID), 1)
			T.truthy(before, kind.ID .. " level 1 offered")
			-- built: the rebuild the request would send, as the engine runs it
			if kind == pollution then w.industry(500, 400, 1, { sizeFactor = f, choices = CHOSEN }) else w.industry(500, 400, 0, { sizeFactor = f, choices = CHOSEN, boost = 1 }) end
			local after = section(cardData(w, 500), kind.ID)
			T.eq(after.step, 1)
			local rows = liveRows(after)
			T.truthy(#rows > 0, kind.ID .. ": the built stocks read")
			T.eq(amounts(before.needs), amounts(rows), kind.ID .. " sizeFactor " .. f .. ": shown before = built")
		end
	end
	-- the smaller one's card asks less than the full one's (the bug: the same)
	-- (one mock world at a time: H.world2 sets the api anew)
	local small = H.world2()
	small.industry(500, 400, 0, { sizeFactor = MAIDSTONE })
	local a = option(section(cardData(small, 500), pollution.ID), 1).needs[1].perYear
	local full = H.world2()
	full.industry(500, 400, 0)
	local b = option(section(cardData(full, 500), pollution.ID), 1).needs[1].perYear
	T.truthy(a < b, a .. " < " .. b)
end)

T.test("sizeFactor: the card - a later level's line (pollution control 3 -> 4 up, 4 -> 3 down) is the cargo the rebuild builds, at 0.538 and full size", function()
	for _, f in ipairs({ MAIDSTONE, 1 }) do
		for _, case in ipairs({ { 3, 4 }, { 4, 3 } }) do
			local from, to = case[1], case[2]
			local where = "sizeFactor " .. f .. " " .. from .. " -> " .. to
			local w = H.world2()
			w.year = 1990
			w.industry(500, 400, from, { sizeFactor = f, choices = CHOSEN })
			local o = option(section(cardData(w, 500), pollution.ID), to)
			T.truthy(o, where .. ": offered")
			T.truthy(#o.needs >= 2, where .. ": both slots asked")
			-- the rebuild the request would send, as the engine runs it
			w.industry(500, 400, to, { sizeFactor = f, choices = CHOSEN })
			local rows = liveRows(section(cardData(w, 500), pollution.ID))
			T.eq(amounts(o.needs), amounts(rows), where)
		end
	end
end)

T.test("sizeFactor: the card's fallback (fitted, its rebuild not taken effect: no live stocks) plans at the industry's size too", function()
	for _, f in ipairs({ MAIDSTONE, 1 }) do
		-- what the rebuild builds at level 1
		local w = H.world2()
		w.industry(500, 400, 1, { sizeFactor = f, choices = CHOSEN })
		local rows = liveRows(section(cardData(w, 500), pollution.ID))
		T.truthy(#rows > 0)
		-- the params say level 1, the stock list is still the unfitted one's
		local v = H.world2()
		v.industry(500, 400, 0, { sizeFactor = f, choices = CHOSEN })
		v.components[400].CONSTRUCTION.params[pollution.PARAM_KEY] = pollution.paramValue(1)
		local sec = section(cardData(v, 500), pollution.ID)
		T.eq(sec.step, 1); T.eq(sec.live.missing, true, "the rule not there")
		T.eq(#sec.live.stocks, 0, "no live stocks: the card falls back on its plan")
		T.eq(amounts(sec.needs), amounts(rows), "sizeFactor " .. f)
	end
end)
