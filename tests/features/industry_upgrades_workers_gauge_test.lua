-- industry_upgrades: the workers' row of vanilla's "Boosters" card as one
-- AoM gauge at a raw industry with the boost through workers and food
-- (workers_gauge.lua, rows.script.lua; D-20261214-05, the display's
-- decision; acceptance D1 and D2 of the goal 20261214-raw-boost-workers-
-- linear). D3-D5 (the look against the mock, the % against the stock
-- list, no ERROR) are the e2e's.
local T = ...

T.fresh()
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local gauge = require "hummer_age_of_mobility::/features/industry_upgrades/workers_gauge.lua"

-- Lv2: the capacity 40, the boost in full at 20 (raw_boost.fullWorkers)
local STEP, CAP, V = 2, 40, 2.0
local B = boost.STEPS[STEP].boost
local function p(n) return rawBoost.productivity(n, STEP, V, true, B) end
local function pct(x) return math.floor((x - 1) * 100 + 0.5) end

------------------------------------------------------------------------
-- D1: the values the row is given
------------------------------------------------------------------------

T.test("D1: Lv2 (N 20, capacity 40, v 2.0): 7 grey +0%, 15 green half the boost, 20 and 40 the full %, marks at 10 and 20 of 40", function()
	T.eq(rawBoost.fullWorkers(STEP), 20); T.eq(rawBoost.capacity(STEP), CAP)
	local m7 = gauge.model(7, CAP, STEP, p(7))
	T.eq(m7.count, "7/40"); T.eq(m7.boosted, false, "grey"); T.eq(m7.percent, 0); T.eq(m7.label, "+0%")
	T.near(m7.value, 7 / 40, 1e-12)
	local m15 = gauge.model(15, CAP, STEP, p(15))
	T.eq(m15.count, "15/40"); T.eq(m15.boosted, true, "green")
	T.eq(m15.percent, pct(V * (1 + B * 0.5)), "(v x (1 + b x 0.5) - 1) x 100")
	T.eq(m15.label, "+" .. pct(V * (1 + B * 0.5)) .. "%")
	local full = pct(V * (1 + B))
	local m20 = gauge.model(20, CAP, STEP, p(20))
	T.eq(m20.count, "20/40"); T.eq(m20.boosted, true); T.eq(m20.percent, full, "the full %")
	local m40 = gauge.model(40, CAP, STEP, p(40))
	T.eq(m40.count, "40/40"); T.eq(m40.boosted, true); T.eq(m40.percent, full, "the full %"); T.eq(m40.value, 1)
	for _, m in ipairs({ m7, m15, m20, m40 }) do
		T.eq(#m.thresholds, 2)
		T.eq(m.thresholds[1], 0.25); T.eq(m.thresholds[2], 0.5)
		T.eq(m.free, 10); T.eq(m.full, 20); T.eq(m.capacity, 40); T.eq(m.step, STEP)
	end
	-- the % is the productivity read, not the formula again: whatever was
	-- sent is what shows (an odd value too)
	T.eq(gauge.model(15, CAP, STEP, 2.004).percent, 100)
	T.eq(gauge.model(15, CAP, STEP, 2.006).percent, 101, "rounded")
	T.eq(gauge.model(15, CAP, STEP, 2.5).percent, 150)
end)

T.test("D1: 9 and 10 arrivals are the grey / green edge; every level's marks are 10 and its N of its capacity", function()
	T.eq(gauge.model(9, CAP, STEP, p(9)).boosted, false)
	local m10 = gauge.model(10, CAP, STEP, p(10))
	T.eq(m10.boosted, true); T.eq(m10.percent, pct(V), "vanilla's bonus only")
	for step in ipairs(boost.STEPS) do
		local cap, n = rawBoost.capacity(step), rawBoost.fullWorkers(step)
		local m = gauge.model(n, cap, step, rawBoost.productivity(n, step, V, true, boost.STEPS[step].boost))
		T.near(m.thresholds[1], 10 / cap, 1e-12, "level " .. step)
		T.near(m.thresholds[2], n / cap, 1e-12, "level " .. step)
		T.eq(m.full, n)
		T.eq(m.percent, pct(V * (1 + boost.STEPS[step].boost)), "level " .. step .. " full at N")
		T.eq(m.count, n .. "/" .. cap)
	end
	-- Lv7: 150 places, full at 75
	local m = gauge.model(150, 150, 7, 3)
	T.eq(m.count, "150/150"); T.near(m.thresholds[1], 10 / 150, 1e-12); T.eq(m.thresholds[2], 0.5)
end)

T.test("model: odd inputs - nothing readable is nil (vanilla's row); more than the capacity stays a full bar; below 1 no plus; the game's percent", function()
	T.eq(gauge.model(nil, CAP, STEP, 2), nil, "no arrivals read")
	T.eq(gauge.model(5, nil, STEP, 2), nil, "no capacity")
	T.eq(gauge.model(5, 0, STEP, 2), nil, "capacity 0")
	T.eq(gauge.model(5, 0 / 0, STEP, 2), nil, "capacity NaN")
	T.eq(gauge.model(5, CAP, STEP, nil), nil, "no productivity")
	T.eq(gauge.model(5, CAP, STEP, 0 / 0), nil, "productivity NaN")
	T.eq(gauge.model(5, CAP, 0, 2), nil, "no level")
	T.eq(gauge.model(5, CAP, nil, 2), nil)
	T.eq(gauge.model(45, CAP, STEP, 3).value, 1, "45 of 40 (the capacity cut after the arrivals)")
	T.eq(gauge.model(-3, CAP, STEP, 1).arrived, 0)
	T.eq(gauge.model(0, CAP, STEP, 1).label, "+0%")
	local low = gauge.model(5, CAP, STEP, 0.8)
	T.eq(low.percent, -20); T.eq(low.label, "-20%", "another mod's productivity under 1: no plus")
	-- the game's percent (api.util.toStringPercentPrecision), its own way
	T.eq(gauge.model(15, CAP, STEP, 2.5, function(x) return x .. " %" end).label, "+150 %")
	-- a failing or empty one: plain digits
	T.eq(gauge.model(15, CAP, STEP, 2.5, function() error("restricted") end).label, "+150%")
	T.eq(gauge.model(15, CAP, STEP, 2.5, function() return "" end).label, "+150%")
	T.inLanguage("fr", function() T.eq(gauge.model(15, CAP, STEP, 2.5).label, "+150\194\160%") end)
	T.eq(gauge.model("15", "40", STEP, "2.5").count, "15/40", "numbers as strings")
end)

T.test("tooltip: the mock's three lines (arrivals of the capacity, vanilla's bonus from 10, the boost in full at N) in ja and en", function()
	local m = gauge.model(15, CAP, STEP, p(15))
	local s = view.STRINGS.workers_gauge_tip
	T.eq(gauge.tooltip(m, s.ja, text.fill), "労働者 15/40\nバニラのボーナス: 10人から\n増産の満額: 20人")
	T.eq(gauge.tooltip(m, s.en, text.fill), "Workers 15/40\nVanilla bonus: from 10 workers\nBoost in full: 20 workers")
	T.eq(gauge.tooltip(nil, s.en, text.fill), nil)
	T.eq(gauge.tooltip(m, nil, text.fill), nil)
	local f = T.feature("industry_upgrades")
	T.eq(f.strings.workers_gauge_tip.ja, s.ja, "a key of strings.json")
end)

------------------------------------------------------------------------
-- reading an industry (workers_script.rawBoostOf's read)
------------------------------------------------------------------------

-- an engine of industries: e = { params (nil: no construction), cap,
-- visitors (n), productivity }; the PERKS window's stock list entity has
-- no construction
local function engineOf(inds)
	local comps, conOf = {}, {}
	for e, i in pairs(inds) do
		comps[e] = {
			PERSON_CAPACITY = i.cap and { capacity = i.cap } or nil,
			STOCK_LIST = i.productivity and { modifiers = { productivity = i.productivity }, rules = {}, ruleDatas = {} } or nil,
		}
		if i.params then
			conOf[e] = 1000 + e
			comps[1000 + e] = { CONSTRUCTION = { params = i.params } }
		end
	end
	local reads = 0
	local api = {
		type = { ComponentType = setmetatable({}, { __index = function(_, k) return k end }) },
		engine = {
			getComponent = function(e, t) reads = reads + 1; return comps[e] and comps[e][t] or nil end,
			system = { streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e) return conOf[e] or -1 end } },
		},
	}
	local util = { getVisitors = function(e)
		local out = {}
		for k = 1, (inds[e] and inds[e].visitors or 0) do out[k] = { time = 1, entity = { id = k } } end
		return out
	end }
	return { api = api, productivity = util }, comps, function() return reads end
end
local function rawParams(step) return { [boost.PARAM_KEY] = boost.paramValue(step), [rawBoost.MODE_KEY] = rawBoost.WORKERS } end

T.test("read: a raw industry with the boost by its arrivals, capacity, level and productivity; any other industry nil", function()
	local d = engineOf({
		[10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) },
		-- the same raw industry without the boost (vanilla's 20 places)
		[11] = { params = { [rawBoost.MODE_KEY] = rawBoost.WORKERS }, cap = 20, visitors = 15, productivity = 2 },
		-- a processing industry with the boost (no U6 mode)
		[12] = { params = { [boost.PARAM_KEY] = boost.paramValue(2) }, cap = 20, visitors = 15, productivity = 2 },
		-- the PERKS window's: a building's subconstruction, its construction's
		-- params without AoM's boost (perk.tl 69-82)
		[13] = { params = { seed = 7 }, cap = 20, visitors = 3, productivity = 1 },
		-- the raw one, its stock list unreadable
		[14] = { params = rawParams(2), cap = 40, visitors = 15 },
		[15] = { params = rawParams(3), visitors = 15, productivity = 2 },
	})
	local m = gauge.read(d, 10)
	T.eq(m.count, "15/40"); T.eq(m.boosted, true); T.eq(m.step, 2)
	T.eq(m.percent, pct(p(15)), "the stock list's modifier")
	for _, e in ipairs({ 11, 12, 13, 99 }) do
		local x, why = gauge.read(d, e)
		T.eq(x, nil, "industry " .. e); T.eq(why, "not a raw industry with the boost")
	end
	-- (rawBoostOf itself needs the stock list: vanilla's row)
	T.eq(gauge.read(d, 14), nil, "no stock list")
	T.eq(gauge.read(d, 15), nil, "no person capacity")
end)

T.test("read: the arrivals counted as the workers script counts them (lastVisitors via getVisitors, every one)", function()
	for _, n in ipairs({ 0, 9, 10, 19, 20, 40 }) do
		local d = engineOf({ [10] = { params = rawParams(2), cap = 40, visitors = n, productivity = p(n) } })
		local m = gauge.read(d, 10)
		T.eq(m.arrived, n); T.eq(m.boosted, n >= 10, n .. " arrivals")
	end
end)

------------------------------------------------------------------------
-- D2: vanilla's row everywhere else (the replacement)
------------------------------------------------------------------------

-- base's react as gauge.replaceRow sees it: WorkplacesBoosterRow (id 10)
-- and its original recipe function, which counts its calls
local function rowDeps(inds, opts)
	opts = opts or {}
	local readDeps = engineOf(inds)
	local vanilla, ours = {}, {}
	local Workplaces = {}
	local internals = {
		originalRecipeFn = { [10] = function(params) vanilla[#vanilla + 1] = params; return "vanilla row" end },
		recipeReplace = {},
	}
	local lines = {}
	local say = function(l) lines[#lines + 1] = l end
	local deps = {
		react = { GetRecipeId = function(fn) return fn == Workplaces and 10 or nil end },
		industryReactUtil = { WorkplacesBoosterRow = Workplaces },
		internals = internals,
		builtin = {
			type = { Orientation = { Horizontal = "h", Vertical = "v" } },
			Row = function(q) return { row = q } end,
			Component = function(q) return q end,
			BoxLayout = function(q) return q end,
		},
		cell = function(params) ours[#ours + 1] = params; return "cell" end,
		readDeps = readDeps,
		say = say,
	}
	return deps, { vanilla = vanilla, ours = ours, internals = internals, lines = lines, say = say }
end
-- the booster card's call (industry_eow.script.tl 613) through react's
-- lookup (react.lua 382-388)
local function call(internals, params)
	local fn = internals.recipeReplace[10] or internals.originalRecipeFn[10]
	return fn(params)
end

T.test("D2: the boosted raw industry gets the gauge; a raw one without the boost, a processing one and the PERKS window get vanilla's row", function()
	gauge.reset()
	local deps, h = rowDeps({
		[10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) },
		[11] = { params = { [rawBoost.MODE_KEY] = rawBoost.WORKERS }, cap = 20, visitors = 15, productivity = 2 },
		[12] = { params = { [boost.PARAM_KEY] = boost.paramValue(2) }, cap = 20, visitors = 15, productivity = 2 },
		-- the PERKS window's row: a building's subconstruction with a
		-- construction behind it (perk.tl 69-82), no boost of ours (step 0)
		[13] = { params = { seed = 7 }, cap = 20, visitors = 3, productivity = 1 },
		-- an entity of no construction at all
		[14] = { cap = 20, visitors = 3, productivity = 1 },
	})
	T.eq(gauge.install(deps, h.say), true)
	T.eq(#h.lines, 1); T.truthy(h.lines[1]:find("replaced by the gauge", 1, true), h.lines[1])
	local r = call(h.internals, { entity = 10, boosted = false })
	T.eq(#r.row.cells, 4, "vanilla's four cells, made on the spot")
	T.eq(#h.ours, 4); T.eq(#h.vanilla, 0)
	for i, part in ipairs({ "count", "bar", "factor", "tick" }) do
		T.eq(h.ours[i].entity, 10); T.eq(h.ours[i].part, part)
		T.eq(r.row.cells[i].layout.children[1], "cell", "our cell recipe in cell " .. i)
		T.eq(r.row.cells[i].meta, nil, "no class on vanilla's cell: the cell's own state says boosted")
	end
	for _, e in ipairs({ 11, 12, 13, 14 }) do
		local p0 = { entity = e, boosted = true }
		T.eq(call(h.internals, p0), "vanilla row", "industry " .. e)
		T.eq(h.vanilla[#h.vanilla], p0, "vanilla's params passed as they came")
	end
	T.eq(#h.ours, 4, "no gauge for the others")
	-- odd calls: vanilla's
	T.eq(call(h.internals, nil), "vanilla row")
	T.eq(call(h.internals, { boosted = true }), "vanilla row")
	T.eq(#h.lines, 1, "nothing more said")
end)

T.test("D2: another mod's replacement stays for every other row; a second install wraps nothing again", function()
	gauge.reset()
	local deps, h = rowDeps({
		[10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) },
		[11] = { params = { [boost.PARAM_KEY] = boost.paramValue(2) }, cap = 20, visitors = 15, productivity = 2 },
	})
	local seen = {}
	h.internals.recipeReplace[10] = function(params) seen[#seen + 1] = params.entity; return "other mod's row" end
	T.eq(gauge.install(deps, h.say), true)
	T.eq(call(h.internals, { entity = 11 }), "other mod's row")
	T.eq(#call(h.internals, { entity = 10 }).row.cells, 4)
	T.eq(table.concat(seen, ","), "11", "the other mod sees the other rows")
	T.eq(#h.vanilla, 0)
	local before = h.internals.recipeReplace[10]
	T.eq(gauge.install(deps, h.say), false, "already in")
	T.eq(h.internals.recipeReplace[10], before)
	T.eq(#h.lines, 1, "no second line")
end)

T.test("D2: base not as expected leaves vanilla's row with one line; a failing read is vanilla's row, said once", function()
	for _, broken in ipairs({
		function(d) d.internals = nil end,
		function(d) d.industryReactUtil = {} end,
		function(d) d.industryReactUtil = nil end,
		function(d) d.internals.originalRecipeFn[10] = nil end,
		function(d) d.react = { GetRecipeId = function() return nil end } end,
		function(d) d.cell = nil end,
		function(d) d.builtin = nil end,
		function(d) d.builtin.Component = nil end,
		function(d) d.builtin.type = {} end,
	}) do
		gauge.reset()
		local deps, h = rowDeps({ [10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) } })
		local keep = h.internals
		broken(deps)
		T.eq(gauge.install(deps, h.say), false)
		T.eq(next(keep.recipeReplace), nil, "nothing replaced")
		T.eq(#h.lines, 1)
		T.truthy(h.lines[1]:find("workers row left as vanilla's", 1, true), h.lines[1])
		local util = deps.industryReactUtil
		T.eq(type(util) == "table" and util[gauge.MARK] or nil, nil, "not marked")
	end
	gauge.reset()
	local deps, h = rowDeps({ [10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) } })
	gauge.install(deps, h.say)
	-- the construction's read fails inside rawBoostOf (its own pcall): not
	-- ours, vanilla's row without a word
	local real = deps.readDeps.api.engine.getComponent
	deps.readDeps.api.engine.getComponent = function() error("API is currently restricted") end
	T.eq(call(h.internals, { entity = 10 }), "vanilla row")
	T.eq(#h.lines, 1)
	deps.readDeps.api.engine.getComponent = real
	-- the arrivals' read fails: vanilla's row, said once
	deps.readDeps.productivity.getVisitors = function() error("API is currently restricted") end
	T.eq(call(h.internals, { entity = 10 }), "vanilla row")
	T.eq(call(h.internals, { entity = 10 }), "vanilla row")
	T.eq(#h.lines, 2, "the install and one failure")
	T.truthy(h.lines[2]:find("industry unreadable (vanilla's row", 1, true), h.lines[2])
end)

------------------------------------------------------------------------
-- the row's nodes
------------------------------------------------------------------------

local function findAll(t, w, out)
	out = out or {}
	if type(t) ~= "table" then return out end
	if t.w == w then out[#out + 1] = t end
	for _, v in pairs(t) do if type(v) == "table" then findAll(v, w, out) end end
	return out
end
-- a cell's tree: a layout at the root, then the Component of the class
local function cellOf(Bm, node)
	local t = Bm.tree(node)
	T.eq(t.w, "BoxLayout", "a layout at the recipe's root")
	T.eq(#t.children, 1)
	local c = t.children[1]
	T.eq(c.w, "Component")
	return c
end

T.test("cells: each part under a Component boosted from 10 (base's rules colour %, icon and tick by an ancestor); the bar ours with both marks; the count white", function()
	local Bm = T.mock.builtin()
	local parts = {
		IconAndLabelWidget = Bm.recipe("IconAndLabelWidget"),
		IconLabelIndicator = Bm.recipe("IconLabelIndicator"),
	}
	local tx = { tip = "tip", workers = "Workers" }
	for _, n in ipairs({ 7, 9, 10, 15 }) do
		local m = gauge.model(n, CAP, STEP, p(n))
		local c = {}
		for i, part in ipairs(gauge.PARTS) do
			c[i] = cellOf(Bm, gauge.cell(Bm.b, parts, m, part, tx))
			T.eq(c[i].meta.class, n >= 10 and "boosted" or "", n .. ": " .. part)
		end
		local count = findAll(c[1], "IconAndLabelWidget")[1]
		T.eq(count.count, n .. "/40"); T.eq(count.icon, gauge.ICONS.person)
		T.eq(count.countTooltip, "tip"); T.eq(count.iconTooltip, "Workers")
		T.eq(count.meta, nil, "no class of its own: white as vanilla's")
		local bar = findAll(c[2], "ProgressBar")[1]
		T.near(bar.value, n / 40, 1e-12)
		T.eq(bar.thresholds[1], 0.25); T.eq(bar.thresholds[2], 0.5)
		T.eq(bar.meta.class, "aom-raw-workers-bar, font-scale-annotation"); T.eq(bar.meta.tooltip, "tip")
		-- vanilla's boxes around the bar (WorkplacesBoosterProgressBar >
		-- ProgressDisplay): a vertical BoxLayout, the box with the padding (a
		-- classed Component: a class on a bare BoxLayout takes none), its
		-- BoxLayout, a FloatingLayout, the bar filling its child
		local v = c[2].layout.children[1]
		T.eq(v.w, "BoxLayout"); T.eq(v.orientation, "v"); T.eq(#v.children, 1)
		local box = v.children[1]
		T.eq(box.w, "Component", "the ProgressDisplay's place"); T.eq(box.meta.class, "aom-raw-workers-gauge")
		T.eq(box.layout.w, "BoxLayout"); T.eq(box.layout.orientation, "h", "vanilla's ProgressDisplay box: horizontal"); T.eq(#box.layout.children, 1)
		local fl = box.layout.children[1]
		T.eq(fl.w, "FloatingLayout"); T.eq(#fl.children, 1)
		local flc = fl.children[1]
		T.eq(flc.w, "FloatingLayoutChild"); T.eq(flc.v, -1); T.eq(flc.h, -1)
		T.eq(flc.item.w, "ProgressBar"); T.eq(flc.item.value, bar.value)
		for _, x in ipairs(findAll(c[2], "BoxLayout")) do T.eq(x.meta, nil, "no class on a bare BoxLayout") end
		local f = findAll(c[3], "IconLabelIndicator")[1]
		T.eq(f.label, m.label); T.eq(f.iconPath, gauge.ICONS.industry); T.eq(f.meta.class, "boost-factor-indicator")
		local tick = findAll(c[4], "ImageView")[1]
		T.eq(tick.path, gauge.ICONS.tick); T.eq(tick.meta.class, "boost-tick-icon")
	end
	-- base without its parts: plain widgets, the same texts
	local m = gauge.model(15, CAP, STEP, p(15))
	local tv = findAll(cellOf(Bm, gauge.cell(Bm.b, {}, m, "count", { tip = "tip" })), "TextView")[1]
	T.eq(tv.text, "15/40"); T.eq(tv.meta.tooltip, "tip")
	T.eq(findAll(cellOf(Bm, gauge.cell(Bm.b, {}, m, "factor", {})), "TextView")[1].text, m.label)
	-- no model, or an unknown part: an empty layout
	for _, t in ipairs({ Bm.tree(gauge.cell(Bm.b, parts, nil, "bar")), Bm.tree(gauge.cell(Bm.b, parts, m, "x")) }) do
		T.eq(t.w, "BoxLayout"); T.eq(#t.children, 0)
	end
end)

T.test("row: vanilla's four cells made on the spot as a builtin.Row, our cell recipe in each, in vanilla's order", function()
	local Bm = T.mock.builtin()
	local cell = Bm.recipe("AoMRawWorkersCell")
	local t = Bm.tree(gauge.row(Bm.b, cell, 10))
	T.eq(t.w, "Row"); T.eq(#t.cells, 4)
	for i, part in ipairs({ "count", "bar", "factor", "tick" }) do
		T.eq(t.cells[i].w, "Component")
		local inner = t.cells[i].layout.children[1]
		T.eq(inner.w, "AoMRawWorkersCell"); T.eq(inner.entity, 10); T.eq(inner.part, part)
	end
end)

T.test("render: read on every step as vanilla's parts; a failing step keeps the last model; readout reads the model without base's react util", function()
	gauge.reset()
	local Bm = T.mock.builtin()
	local d = engineOf({ [10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) } })
	local state, getter
	local function useStepState(fn)
		getter = fn
		if state == nil then state = fn(nil) end
		return { old = function() return state end }
	end
	local lines = {}
	local body = gauge.render({ builtin = Bm.b, parts = {}, useStepState = useStepState, readDeps = d,
		texts = function(m) return { tip = m.count } end, say = function(l) lines[#lines + 1] = l end })
	local c = cellOf(Bm, body({ entity = 10, part = "count" }))
	T.eq(findAll(c, "TextView")[1].text, "15/40")
	T.eq(c.meta.class, "boosted", "the class from the cell's own state")
	-- a step from 15 to 9 and back to 10: the cell's class follows its own
	-- state, without the card rendering again
	local n = 15
	d.productivity.getVisitors = function() local out = {}; for k = 1, n do out[k] = { time = 1 } end; return out end
	n = 9; state = getter(state)
	T.eq(cellOf(Bm, body({ entity = 10, part = "tick" })).meta.class, "", "9: grey")
	n = 10; state = getter(state)
	T.eq(cellOf(Bm, body({ entity = 10, part = "tick" })).meta.class, "boosted", "10: green")
	n = 15; state = getter(state)
	body({ entity = 10, part = "count" })
	-- a step: the engine fails, the last model stays
	local real = d.productivity.getVisitors
	d.productivity.getVisitors = function() error("restricted") end
	state = getter(state)
	T.eq(state.count, "15/40")
	T.eq(#lines, 1)
	d.productivity.getVisitors = real
	-- readout (the eval's GUI state): the model now; base's react util not
	-- loaded (from the eval it made react log ERRORs, e2e 2026-12-15), the
	-- only load the arrivals' util (no GUI)
	local saved = { api = _G.api, ug = _G.ug_require }
	_G.api = d.api
	_G.api.util = { toStringPercentPrecision = function(x) return string.format("%d%%", math.floor(x * 100 + 0.5)) end }
	local loaded = {}
	_G.ug_require = function(path)
		loaded[#loaded + 1] = path
		if path == "::/industries/industry_productivity_util.tl" then return d.productivity end
		error("readout loaded " .. path)
	end
	local r = gauge.readout(10)
	T.eq(r.model.count, "15/40"); T.eq(r.model.label, "+" .. pct(p(15)) .. "%"); T.eq(r.why, nil)
	local r2 = gauge.readout(99)
	T.eq(r2.model, nil); T.eq(r2.why, "not a raw industry with the boost")
	for _, x in ipairs({ r, r2 }) do
		local keys = {}
		for k in pairs(x) do keys[#keys + 1] = k end
		table.sort(keys)
		T.truthy(#keys <= 2 and x.installed == nil and x.shown == nil, "only model and why: " .. table.concat(keys, ","))
	end
	for _, path in ipairs(loaded) do T.eq(path, "::/industries/industry_productivity_util.tl", "no other load") end
	T.truthy(#loaded > 0)
	-- the arrivals' util cannot be loaded: why, no raise
	_G.ug_require = function(path) error("module not found: " .. path) end
	local r3 = gauge.readout(10)
	T.eq(r3.model, nil); T.truthy(r3.why:find("module not found", 1, true), r3.why)
	_G.api, _G.ug_require = saved.api, saved.ug
end)

------------------------------------------------------------------------
-- the bar's stylesheet
------------------------------------------------------------------------

local function cssRules(file)
	local rules = {}
	local cenv = setmetatable({}, { __index = _G })
	cenv.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. file, "t", cenv))()
	cenv.data()
	return rules
end

T.test("css: the bar 25 high with margin 2, grey and green on BaseLight either way (base's values without the colour resources)", function()
	local cr = cssRules("/content/features/industry_upgrades/workers_gauge.css.lua")
	local bar = cr["R::EntityWindowContent !booster-widget ProgressBar!aom-raw-workers-bar, !booster-widget ProgressBar!aom-raw-workers-bar"]
	T.truthy(bar, "the bar's rule")
	T.eq(table.concat(bar.size, ","), "-1,25"); T.eq(table.concat(bar.margin, ","), "2,2,2,2")
	T.near(bar.color[1], 0xcc / 255, 1e-9, "NeutralVeryLight")
	T.near(bar.backgroundColor1[1], 0x34 / 255, 1e-9, "BaseLight")
	local on = cr["R::EntityWindowContent !booster-widget !boosted ProgressBar!aom-raw-workers-bar, !booster-widget !boosted ProgressBar!aom-raw-workers-bar"]
	T.truthy(on, "the boosted rule")
	T.near(on.color[1], 0x66 / 255, 1e-9, "IndustryBoost"); T.near(on.color[2], 0xdd / 255, 1e-9)
	T.near(on.backgroundColor1[1], 0x34 / 255, 1e-9, "BaseLight while boosted too")
	local box = cr["!booster-widget R::Component!aom-raw-workers-gauge"]
	T.truthy(box, "the box's rule, as a classed Component is matched")
	T.eq(table.concat(box.padding, ","), "0,8,0,0", "vanilla's ProgressDisplay padding in the card")
	T.eq(table.concat(box.size, ","), "-1,-1", "vanilla's ProgressDisplay size in the card")
	for sel in pairs(cr) do T.truthy(not sel:find("!aom-raw-workers-gauge", 1, true) or sel:find("R::Component!aom-raw-workers-gauge", 1, true), "the box only as a Component: " .. sel) end
	-- the classes the row uses are the stylesheet's
	T.truthy(("ProgressBar!" .. gauge.BAR_CLASS) == "ProgressBar!aom-raw-workers-bar")
	T.eq(gauge.GAUGE_CLASS, "aom-raw-workers-gauge")
	T.eq(gauge.RECIPE:find("_", 1, true), nil, "no _ in the recipe name")
end)

------------------------------------------------------------------------
-- rows.script.lua puts the gauge in beside the cargo rows
------------------------------------------------------------------------

-- Industry Upgrades' search for CargoBoosterRow (mod.io 6427516,
-- content/industry_upgrades/patch.script.lua cargoBoosterRowId), the same
-- as booster_rows.rowId: the one wrapper of builtin.Row besides
-- WorkplacesBoosterRow
local function iuCandidates(internals, rowId, workplacesId)
	local found = {}
	for id, meta in pairs(internals.recipeMetas) do
		if type(meta) == "table" and meta.innerRecipeId == rowId and id ~= workplacesId then found[#found + 1] = id end
	end
	return found
end

T.test("rows.script: prepare registers our cell (a plain recipe, no wrapper of builtin.Row) and replaces vanilla's row; CargoBoosterRow is still the one candidate for AoM and Industry Upgrades", function()
	local function setup(withEru)
		T.fresh()
		local w = T.mock.world()
		local Workplaces = {}
		-- builtin.Row: callable, and the key its recipe id is found by
		local Row = setmetatable({}, { __call = function(_, q) return { row = q } end })
		local registered, wrappers = {}, {}
		local internals = {
			recipeMetas = { [10] = { innerRecipeId = 1 }, [11] = { innerRecipeId = 1 } },
			originalRecipeFn = { [10] = function() return "vanilla row" end, [11] = function() return "cargo row" end },
			recipeReplace = {},
		}
		local nextId = 100
		local react = {
			GetRecipeId = function(fn) if fn == Row then return 1 elseif fn == Workplaces then return 10 end return nil end,
			-- as react.lua: a plain recipe adds nothing to recipeMetas
			RegisterRecipe = function(name, fn)
				nextId = nextId + 1
				registered[#registered + 1] = { name = name, fn = fn, id = nextId }
				return function(params) return { cell = params } end
			end,
			-- a wrapper does (react.lua 259-260)
			RegisterWrapperRecipe = function(name, inner, fn)
				nextId = nextId + 1
				internals.recipeMetas[nextId] = { innerRecipeId = inner == Row and 1 or 2 }
				wrappers[#wrappers + 1] = name
				return function(params) return { wrapped = params } end
			end,
		}
		w.modules["/gui/main/react.lua"] = react
		w.modules["/gui/main/builtin.lua"] = {
			Row = Row,
			type = { Orientation = { Horizontal = "h", Vertical = "v" } },
			Component = function(q) return q end,
			BoxLayout = function(q) return q end,
		}
		w.modules["/gui/entity_window/industry_react_util.tl"] = { WorkplacesBoosterRow = Workplaces, IconAndLabelWidget = function() end }
		w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = {}
		w.modules["/gui/main/industry_util.tl"] = { getIndustryBoost = function() return { boost = 1 } end }
		w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = function() end }
		if withEru then w.modules["/gui/main/engine_react_util.tl"] = { useStepState = function() end } end
		local d = engineOf({ [10] = { params = rawParams(2), cap = 40, visitors = 15, productivity = p(15) } })
		w.modules["/industries/industry_productivity_util.tl"] = d.productivity
		api.engine.getComponent = d.api.engine.getComponent
		api.engine.system = d.api.engine.system
		local senv = setmetatable({ _react = internals }, { __index = _G })
		assert(loadfile(T.root .. "/content/features/industry_upgrades/rows.script.lua", "t", senv))()
		senv.data().prepare({})
		return w, internals, registered, senv, wrappers, react
	end
	local w, internals, registered, senv, wrappers, react = setup(true)
	T.eq(#registered, 1)
	T.eq(registered[1].name, "AoMRawWorkersCell")
	T.eq(#wrappers, 0, "no wrapper recipe registered")
	local n = 0
	for _ in pairs(internals.recipeMetas) do n = n + 1 end
	T.eq(n, 2, "recipeMetas as base made it")
	-- both searches still find CargoBoosterRow alone, whichever runs after
	local rows = require "hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"
	T.eq(rows.rowId(react, w.modules["/gui/main/builtin.lua"], w.modules["/gui/entity_window/industry_react_util.tl"], internals), 11)
	local found = iuCandidates(internals, 1, 10)
	T.eq(#found, 1); T.eq(found[1], 11)
	T.eq(w.logsWith("workers row of the boosted raw industries replaced by the gauge"), 1)
	T.eq(w.logsWith("booster rows and production boost"), 1, "the cargo rows as before")
	local r = internals.recipeReplace[10]({ entity = 10, boosted = false })
	T.eq(#r.row.cells, 4, "a builtin.Row made on the spot")
	T.eq(r.row.cells[2].layout.children[1].cell.part, "bar")
	T.eq(r.row.cells[2].layout.children[1].cell.entity, 10)
	T.eq(internals.recipeReplace[10]({ entity = 77 }), "vanilla row")
	-- a second prepare in the same GUI state: no second recipe, no line
	local wrapped = internals.recipeReplace[10]
	senv.data().prepare({})
	T.eq(#registered, 1, "registered once")
	T.eq(internals.recipeReplace[10], wrapped, "not wrapped again")
	T.eq(w.logsWith("workers row"), 1, "no second line, no failure said")
	-- the check itself: a wrapper of builtin.Row would be a second candidate
	react.RegisterWrapperRecipe("SomeRow", w.modules["/gui/main/builtin.lua"].Row, function() end)
	T.eq(#iuCandidates(internals, 1, 10), 2)
	T.truthy(T.raises(function() rows.rowId(react, w.modules["/gui/main/builtin.lua"], w.modules["/gui/entity_window/industry_react_util.tl"], internals) end):find("2 candidates", 1, true))
	local w2, internals2 = setup(false)
	T.eq(internals2.recipeReplace[10], nil, "vanilla's workers row")
	T.eq(w2.logsWith("workers row left as vanilla's"), 1)
	T.truthy(internals2.recipeReplace[11] ~= nil, "the cargo rows still hidden")
end)
