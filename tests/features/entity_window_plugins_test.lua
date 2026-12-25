local T = ...

-- Every AoM plugin of base's entity windows (industry, town, vehicle, line)
-- under the same handling: the params as a window hands them (react's ref
-- info first or not, no gameCtx, none at all), odd answers from the GUI
-- script, and a builtin that raises. None of it may raise out of the
-- recipe: an error there fails base's ReactFramework::Step() and reloads
-- the whole GUI (2026-11-16, industry and town windows did not open,
-- seen in the game). A failure is logged once with the plugin and the entity.

local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"

local PLUGINS = {
	{ ref = "hummer_age_of_mobility::/features/industry_closure/panel.script@AoM_IndustryClosure", name = "AoM_IndustryClosure", window = "industry", entity = 73151 },
	{ ref = "hummer_age_of_mobility::/features/industry_upgrades/card.script@UpgradesCard", name = "AoM_IndustryUpgradesCard", window = "industry", entity = 56941 },
	{ ref = "hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard", name = "AoM_ProsperityCard", window = "town", entity = 24803 },
	{ ref = "hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging", name = "AoM_VehicleAging", window = "vehicle", entity = 90112 },
	{ ref = "hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine", name = "AoM_ExpressFareLine", window = "line", entity = 99755 },
	{ ref = "hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@AoM_CargoFreshness", name = "AoM_CargoFreshness", window = "vehicle", entity = 90113 },
	{ ref = "hummer_age_of_mobility::/features/express_fare/vehicle_eow.script@AoM_ExpressFareVehicle", name = "AoM_ExpressFareVehicle", window = "vehicle", entity = 90114 },
}

-- what each GUI script read answers when all goes well
local function goodAnswer(name, p)
	if name == "industry_closure.quote_close" then
		return { entity = p.industry, ok = true, name = "Coal mine", costText = "$1", enough = false, t = {} }
	elseif name == "industry_upgrades.read" then
		return { cards = { { id = "pollution", title = "Pollution control", howLink = "How", how = { "h" }, parts = { {
			{ t = "text", text = "x" },
			{ t = "buy", heading = "Buy", items = { { name = "n", effect = { icons = { "i" }, label = "-50%", tip = "t" }, needs = {},
				upkeep = { text = "$1/year", tip = "Upkeep" }, button = { label = "go", kind = "pollution", step = 1, construction = 400, enabled = true, primary = true } } } },
		} } } } }
	elseif name == "prosperity_xp.read" then
		return { title = "Prosperity", state = "ok", cargos = { { name = "Food", icon = "f.tga", ok = true, tip = "Food" } },
			count = "1/1", countTip = "rule", xp = { label = "+50%", tooltip = "xp", on = true } }
	elseif name == "cargo_freshness.read" then
		return { fresh = { title = "Freshness", note = "towns only", rows = { { name = "Meat", icon = "m.tga", inZone = 1, total = 2, countTip = "c",
			bar = { value = 0.6, on = true, text = "60%" }, fare = { label = "+30%", on = true }, clock = { text = "4 min" } } } } }
	elseif name == "express_fare.read" then
		-- with the estimate (the mark on the bar, the part under the separator)
		return { title = "Express", state = "rated", speed = "90 km/h", speedName = "avg", tier = "Limited", fare = { label = "+30%", on = true },
			bar = { value = 0.8, marks = { 0.6, 0.75 }, est = 0.7 }, notes = { "r" },
			estimate = { label = "as run", value = "95 km/h", tier = "(limited)", note = "may differ", mark = 0.7 } }
	elseif name == "express_fare.vehicle" then
		return { fare = { title = "Express", state = "rated", speed = "90 km/h", speedName = "avg", tier = "Limited", fare = { label = "+30%", on = true },
			bar = { value = 0.8, marks = { 0.6, 0.75 } }, notes = { "r" }, line = { entity = 7, text = "Rating of line 7", tip = "open" } } }
	end
	-- vehicle_aging's read
	return { aging = { title = "Ageing", state = "aged", age = "22", cost = { label = "+70%" }, pollution = { label = "+70%" }, noise = { label = "+25%" },
		bar = { value = 0.7, text = "7/10", tooltip = "t" }, note = "n" } }
end

local function mockReact()
	local R = { recipes = {}, mounts = {}, handlers = {}, states = {}, joins = {}, n = 0 }
	R.RegisterRecipe = function(name, fn)
		return function(...) return fn(...) end
	end
	R.RegisterPluginRecipe = function(ext, name, fn)
		R.recipes[name] = { ext = ext, fn = fn }
		return name
	end
	R.useState = function(init)
		R.n = R.n + 1
		local k = R.n
		if R.states[k] == nil then R.states[k] = { v = init } end
		local cell = R.states[k]
		return { old = function() return cell.v end, set = function(_, x)
			if R.setFails then error("state set refused") end
			cell.v = x
		end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.handlers[name] = fn end
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	-- one render as base's usePlugins makes it: (refInfo, params) for the
	-- window's first plugin, (params) for the others
	-- The result comes back with base's node ids resolved (R.tree, set by
	-- setup): the plugin itself only ever gets ids, as in the game
	R.render = function(name, ...)
		R.n, R.mounts, R.handlers = 0, {}, {}
		local node = R.recipes[name].fn(...)
		R.last = node
		return R.tree and R.tree(node) or node
	end
	R.mountAndTick = function()
		for _, m in ipairs(R.mounts) do m() end
		for _, h in pairs(R.handlers) do h() end
	end
	return R
end

-- base's builtin as in the game (tests/mock_api.lua builtin): a widget is
-- a node id, its fields cannot be read back; B.broken makes it raise.
-- base's parts and ContentCard the same way (ContentCard's params under p)

-- a world with every base module the plugins load; fire(name, p) is the
-- GUI script's answer (goodAnswer unless a test swaps it)
local function setup()
	local w = T.mock.world()
	local B = T.mock.builtin()
	local R = mockReact()
	R.tree = B.tree
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B.b
	local card = B.recipe("ContentCard")
	w.modules["/gui/main/content_card.tl"] = {
		ContentCard = function(p) return card({ p = p }) end,
		makeRecipeAndParam = function(r, p) return { recipe = r, param = p } end,
	}
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "IEOW" }
	-- base's parts of the upgrades' cards (industry_upgrades/card.script.lua)
	local function part(name) return B.recipe(name) end
	w.modules["/gui/entity_window/entity_window_util.tl"] = { ProgressDisplay = part("ProgressDisplay") }
	w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = part("IconLabelIndicator") }
	w.modules["/gui/entity_window/industry_react_util.tl"] = { IconAndLabelWidget = part("IconAndLabelWidget") }
	w.modules["/gui/entity_window/town/town_eow.script.tl"] = { TownEowExtensionPoint = "TEOW" }
	w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEOW" }
	w.modules["/gui/entity_window/line/line_eow.script.tl"] = { LineEowExtensionPoint = "LEOW" }
	local env = { fire = goodAnswer }
	api.gui = { fireGuiScriptEvent = function(_id, name, p) return env.fire(name, p) end }
	api.cmd.makeScriptingSendEventCmd = function(_src, id, name, p) return { id = id, name = name, p = p } end
	api.cmd.sendCommand = function() end
	for _, p in ipairs(PLUGINS) do
		local got = T.mock.useFn(p.ref)
		T.eq(got, p.name, p.ref)
	end
	guard.reset()
	return w, R, B, env
end

local function logged(w, needle)
	for _, l in ipairs(w.logs) do
		if tostring(l):find(needle, 1, true) then return l end
	end
	return nil
end

T.test("each plugin renders with the params as each window hands them (ref info first or not, no gameCtx, nil)", function()
	local w, R = setup()
	for _, p in ipairs(PLUGINS) do
		local params = { entityId = p.entity, gameCtx = {}, showCalloutOnRightSide = false }
		for _, args in ipairs({ { { is_react_ref_info = true }, params }, { params }, { { entityId = p.entity } }, {} }) do
			R.states = {}
			R.render(p.name, args[1], args[2])
			R.mountAndTick()
			local tree = R.render(p.name, args[1], args[2])
			T.truthy(tree ~= nil, p.name .. ": a node")
		end
	end
	for _, l in ipairs(w.logs) do
		T.truthy(not tostring(l):find("failed, card left out", 1, true), "no plugin failed: " .. tostring(l))
	end
end)

T.test("the window's entity reaches the GUI script read, also with the ref info first", function()
	local _, R, _, env = setup()
	local asked = {}
	env.fire = function(name, p) asked[#asked + 1] = { name = name, p = p }; return goodAnswer(name, p) end
	for _, p in ipairs(PLUGINS) do
		asked = {}
		R.states = {}
		R.render(p.name, { is_react_ref_info = true }, { entityId = p.entity, gameCtx = {} })
		R.mountAndTick()
		T.truthy(#asked > 0, p.name .. " asked")
		local q = asked[1].p
		T.eq(q.industry or q.town or q.entity or q.line, p.entity, p.name .. ": " .. asked[1].name)
	end
end)

T.test("without gameCtx the content cards are plain layouts (base's ContentCard opens callouts through it)", function()
	local _, R = setup()
	for _, name in ipairs({ "AoM_IndustryUpgradesCard", "AoM_ProsperityCard" }) do
		R.states = {}
		local params = { entityId = 1 }
		R.render(name, params)
		R.mountAndTick()
		local tree = R.render(name, params)
		-- the AoM heading first (logo.lua withHeading), then the card
		T.eq(tree.children[1].children[2].w, "BoxLayout", name)
		R.states = {}
		params.gameCtx = {}
		R.render(name, params)
		R.mountAndTick()
		tree = R.render(name, params)
		T.eq(tree.children[1].children[2].w, "ContentCard", name .. " with gameCtx")
	end
end)

T.test("a builtin that raises: each card is left out, the error logged once with plugin, window and entity", function()
	local w, R, B = setup()
	for _, p in ipairs(PLUGINS) do
		R.states = {}
		local params = { entityId = p.entity, gameCtx = {} }
		R.render(p.name, params)
		R.mountAndTick()
		B.broken = true
		local ok, err = pcall(R.render, p.name, params)
		T.truthy(ok, p.name .. " raised: " .. tostring(err))
		T.truthy(ok and err == nil, p.name .. ": no children when even the empty layout fails")
		pcall(R.render, p.name, params)
		B.broken = false
		local line = logged(w, "plugin " .. p.name .. " (" .. p.window .. " window, entity " .. tostring(p.entity) .. ") render failed")
		T.truthy(line, p.name .. " logged")
		T.truthy(line:find("broken", 1, true), "with the error: " .. line)
		T.eq(guard.count(p.name, "render"), 2, p.name)
	end
	local n = 0
	for _, l in ipairs(w.logs) do if tostring(l):find("render failed", 1, true) then n = n + 1 end end
	T.eq(n, #PLUGINS, "one line per plugin, not per render")
end)

T.test("odd answers from the GUI script, a raising read and a refused state change never raise out", function()
	local w, R, _, env = setup()
	local odd = {
		function() return "text" end,
		function() return 5 end,
		function() return {} end,
		function() return { lines = "x", rows = 3, t = 1 } end,
		function() error("API is currently restricted") end,
	}
	for _, p in ipairs(PLUGINS) do
		for _, f in ipairs(odd) do
			env.fire = f
			R.states = {}
			local params = { entityId = p.entity, gameCtx = {} }
			local ok, err = pcall(function()
				R.render(p.name, params)
				R.mountAndTick()
				R.render(p.name, params)
			end)
			T.truthy(ok, p.name .. ": " .. tostring(err))
		end
		env.fire = goodAnswer
		R.states = {}
		R.setFails = true
		local ok, err = pcall(function()
			R.render(p.name, { entityId = p.entity })
			R.mountAndTick()
		end)
		R.setFails = false
		T.truthy(ok, p.name .. " with a refused set: " .. tostring(err))
	end
	T.truthy(logged(w, "state set refused"), "the refused set is logged")
end)

T.test("the closure card's clicks are guarded: a failing click is logged, not raised", function()
	local w, R, _, env = setup()
	local params = { entityId = 73151, gameCtx = {} }
	env.fire = function(name, p)
		local q = goodAnswer(name, p)
		if type(q) == "table" then q.enough = true end
		return q
	end
	R.render("AoM_IndustryClosure", params)
	R.mountAndTick()
	local tree = R.render("AoM_IndustryClosure", params)
	local button
	local function find(n)
		if type(n) ~= "table" then return end
		if n.w == "Button" and not button then button = n end
		find(n.content); find(n.layout)
		for _, c in ipairs(n.children or {}) do find(c) end
		-- base's ContentCard (mocked: its params kept in p)
		for _, c in ipairs(n.p and n.p.extraChildrenPermanent or {}) do find(c) end
	end
	find(tree)
	T.truthy(button, "the closure button")
	env.fire = function() error("quote down") end
	R.setFails = true
	local ok, err = pcall(button.onClick)
	R.setFails = false
	T.truthy(ok, tostring(err))
	T.truthy(logged(w, "plugin AoM_IndustryClosure (industry window, entity 73151) onArm failed"), "logged")
end)

T.test("a failing render declares the same hooks as a good one (react needs the same order every render)", function()
	local _, R, B = setup()
	for _, p in ipairs(PLUGINS) do
		R.states = {}
		local params = { entityId = p.entity, gameCtx = {} }
		R.render(p.name, params)
		R.mountAndTick()
		R.render(p.name, params)
		local good = { n = R.n, mounts = #R.mounts, events = 0 }
		for _ in pairs(R.handlers) do good.events = good.events + 1 end
		B.broken = true
		R.render(p.name, params)
		B.broken = false
		local events = 0
		for _ in pairs(R.handlers) do events = events + 1 end
		T.eq(R.n, good.n, p.name .. ": states")
		T.eq(#R.mounts, good.mounts, p.name .. ": mounts")
		T.eq(events, good.events, p.name .. ": events")
	end
end)

-- the layouts base's own plugins use as their root (react_transform's
-- TransformDefault: "Recipe child must be a layout" for a Component)
local LAYOUTS = { BoxLayout = true, FlowLayout = true, FloatingLayout = true, TableLayout = true, AbsoluteLayout = true }

local function isLayout(node)
	return type(node) == "table" and LAYOUTS[node.w] == true
end

T.test("every plugin's root is a layout, before and after the read (a Component root failed react_transform)", function()
	local _, R = setup()
	for _, p in ipairs(PLUGINS) do
		R.states = {}
		local params = { entityId = p.entity, gameCtx = {} }
		local first = R.render(p.name, params)
		T.truthy(isLayout(first), p.name .. " first render: " .. tostring(type(first) == "table" and first.w))
		R.mountAndTick()
		local tree = R.render(p.name, params)
		T.truthy(isLayout(tree), p.name .. " with data: " .. tostring(type(tree) == "table" and tree.w))
		-- and without gameCtx (the plain layouts)
		R.states = {}
		R.render(p.name, { entityId = p.entity })
		R.mountAndTick()
		tree = R.render(p.name, { entityId = p.entity })
		T.truthy(isLayout(tree), p.name .. " without gameCtx: " .. tostring(type(tree) == "table" and tree.w))
	end
end)

T.test("closure: the root is a layout in every step of the card", function()
	local _, R = setup()
	local close = goodAnswer("industry_closure.quote_close", { industry = 73151 })
	local function rich(q) local c = {}; for k, v in pairs(q) do c[k] = v end; c.enough = true; return c end
	local function notOk(q) return { entity = q.entity, ok = false, why = "no", t = {} } end
	local cases = {
		{ "AoM_IndustryClosure", 73151, close, { step = "idle" } },
		{ "AoM_IndustryClosure", 73151, rich(close), { step = "idle" } },
		{ "AoM_IndustryClosure", 73151, rich(close), { step = "confirm" } },
		{ "AoM_IndustryClosure", 73151, close, { step = "sent", result = "done" } },
		{ "AoM_IndustryClosure", 73151, notOk(close), { step = "idle" } },
		{ "AoM_IndustryClosure", 73151, nil, { step = "idle" } },
	}
	for i, c in ipairs(cases) do
		-- the recipe's two states in hook order: the quote, then the step
		R.states = { { v = c[3] }, { v = c[4] } }
		local tree = R.render(c[1], { entityId = c[2], gameCtx = {} })
		T.truthy(isLayout(tree), c[1] .. " case " .. i .. " (" .. c[4].step .. "): root " .. tostring(type(tree) == "table" and tree.w))
		if c[3] ~= nil then
			-- the heading and base's ContentCard under it (logo.withHeading)
			T.eq(tree.children[1].w, "BoxLayout", c[1] .. " case " .. i .. ": heading and card")
			T.eq(tree.children[1].children[2].w, "ContentCard", c[1] .. " case " .. i .. ": the card inside")
			T.eq(tree.children[1].children[2].p.extraChildrenPermanent[1].w, "Component", c[1] .. " case " .. i .. ": its body")
		end
	end
end)

-- the AoM tag (aom_window/logo.lua badge): the slate holding the lettering
local LOGO = require("hummer_age_of_mobility::/features/aom_window/logo.lua").PATH
local function isBadge(t)
	if type(t) ~= "table" or t.w ~= "Component" then return false end
	if not tostring(t.meta and t.meta.class):find("aom-logo-badge", 1, true) then return false end
	local img = t.layout and t.layout.children and t.layout.children[1]
	return type(img) == "table" and img.w == "ImageView" and img.path == LOGO
end

T.test("AoM tag: each card's title has it beside it; the root stays a layout, the ContentCard has no title of its own", function()
	local _, R = setup()
	for _, name in ipairs({ "AoM_IndustryUpgradesCard", "AoM_ProsperityCard", "AoM_ExpressFareLine", "AoM_ExpressFareVehicle", "AoM_VehicleAging", "AoM_IndustryClosure" }) do
		for _, params in ipairs({ { entityId = 7, gameCtx = {} }, { entityId = 7 } }) do
			R.states = {}
			R.render(name, params)
			R.mountAndTick()
			local tree = R.render(name, params)
			local where = name .. (params.gameCtx and " with gameCtx" or " without")
			T.truthy(isLayout(tree), where .. ": root")
			-- heading and card in one plain layout (as base's ContentCard
			-- holds its title and body): the root's box-plugin-vertical-space
			-- would put 4 between them
			local box = tree.children[1]
			T.eq(#tree.children, 1, where .. ": one child of the root")
			T.eq(box.w, "BoxLayout", where)
			T.eq(box.meta and box.meta.class, nil, where .. ": no spacing class")
			local head = box.children[1]
			T.eq(head.w, "Component", where .. ": the heading")
			T.truthy(tostring(head.meta.class):find("aom-card-heading", 1, true), where)
			T.eq(head.layout.children[1].w, "TextView", where)
			T.truthy(head.layout.children[1].text ~= "", where .. ": the title")
			T.truthy(isBadge(head.layout.children[2]), where .. ": the tag after the title")
			local card = box.children[2]
			T.truthy(card ~= nil, where .. ": the card under it")
			if card.w == "ContentCard" then T.eq(card.p.title, nil, where .. ": no second title") end
		end
	end
	-- vehicle_lifespans' rail line alone (ageing off) has no title: no tag
	local _, R2, _, env = setup()
	env.fire = function() return { rail = "Rail vehicles last long" } end
	R2.states = {}
	R2.render("AoM_VehicleAging", { entityId = 90112 })
	R2.mountAndTick()
	local v = R2.render("AoM_VehicleAging", { entityId = 90112 })
	T.eq(v.children[1].w, "TextView", "the rail line alone")
end)

-- the node ids made since a snapshot of B.nodes, and those reachable from
-- a root (its params, lists in them, nested)
local function since(B, before)
	local out = {}
	for id in pairs(B.nodes) do if not before[id] then out[id] = true end end
	return out
end
local function snapshot(B)
	local s = {}
	for id in pairs(B.nodes) do s[id] = true end
	return s
end
local function reachable(B, x, out, seen)
	out, seen = out or {}, seen or {}
	if type(x) == "number" and B.nodes[x] and not out[x] then
		out[x] = true
		reachable(B, B.nodes[x].p, out, seen)
	elseif type(x) == "table" and not seen[x] then
		seen[x] = true
		for _, v in pairs(x) do reachable(B, v, out, seen) end
	end
	return out
end

-- base warns "Preserved props ... not attached to the tree" for every node
-- a render made but did not hand back (2026-11-16, ~86,000 lines while the
-- upgrades card failed)
T.test("every node a render makes is in the tree it returns (no node left outside), with and without data", function()
	local _, R, B = setup()
	for _, p in ipairs(PLUGINS) do
		for _, params in ipairs({ { entityId = p.entity, gameCtx = {} }, { entityId = p.entity } }) do
			R.states = {}
			local before = snapshot(B)
			R.render(p.name, params)
			local made, tree = since(B, before), reachable(B, R.last)
			for id in pairs(made) do T.truthy(tree[id], p.name .. " first render: node " .. B.nodes[id].w .. " outside the tree") end
			R.mountAndTick()
			before = snapshot(B)
			R.render(p.name, params)
			made, tree = since(B, before), reachable(B, R.last)
			local n = 0
			for id in pairs(made) do
				n = n + 1
				T.truthy(tree[id], p.name .. ": node " .. B.nodes[id].w .. " outside the tree")
			end
			T.truthy(n > 3, p.name .. ": the card was made (" .. n .. " nodes)")
		end
	end
end)

-- the express fare and ageing cards' first rows (the card fix: no spacer,
-- the text takes the free width by its class; a freight line gets the note
-- alone) built from deferred widgets: the classes reach the game's nodes,
-- and every node is in the tree
T.test("express fare and ageing rows (classes, freight note) made deferred: classes kept, no node outside the tree", function()
	local _, R, B, env = setup()
	local function rowsOf(tree) return tree.children[1].children[2].p.extraChildrenPermanent[1].children end
	local function run(name, entity, answer)
		env.fire = function(n, p) return answer or goodAnswer(n, p) end
		R.states = {}
		local params = { entityId = entity, gameCtx = {} }
		R.render(name, params)
		R.mountAndTick()
		local before = snapshot(B)
		local tree = R.render(name, params)
		local made, reach = since(B, before), reachable(B, R.last)
		for id in pairs(made) do T.truthy(reach[id], name .. ": node " .. B.nodes[id].w .. " outside the tree") end
		return rowsOf(tree)
	end
	local fareRows = run("AoM_ExpressFareLine", 99755)
	local top = fareRows[1].children
	T.eq(#top, 4, "speed icon, speed, tier, effect: no spacer")
	T.eq(top[3].meta.class, "font-scale-body, aom-fare-tier")
	T.eq(top[4].meta.class, "booster-widget, aom-effect")
	T.eq(fareRows[2].meta.class, "font-scale-annotation, aom-note, aom-fare-speed-name", "the speed's name on its own row")
	local freight = run("AoM_ExpressFareLine", 99755, { title = "Express", state = "freight", notes = { "passengers only" } })
	T.eq(#freight, 1, "the note alone")
	T.eq(freight[1].text, "passengers only")
	local age = run("AoM_VehicleAging", 90112)[1].children
	T.eq(#age, 2, "the age, then the surcharges in one holder: no spacer")
	T.eq(age[1].meta.class, "font-scale-body, aom-grow")
	T.eq(age[2].meta.class, "aom-effect", "the surcharges take no free width")
	T.eq(#age[2].layout.children, 3, "running cost, pollution, noise")
	-- the prosperity row: the icons and count take the width, the effect none
	local town = run("AoM_ProsperityCard", 24803)[1].children
	T.eq(#town, 2, "icons and count, then the effect: no spacer")
	T.eq(town[1].meta.class, "aom-grow-box")
	T.eq(town[2].meta.class, "booster-widget, aom-effect")
end)

-- the same for the express fare and ageing cards: their read answer raises
-- on a key read only after the first row (express: the notes; ageing: the
-- bar), so the render fails half way. Without the deferred builder (and
-- deferFields) the first row's nodes would be made and left outside
T.test("express fare and ageing: a render failing after the first row makes only the empty layout", function()
	local w, R, B, env = setup()
	local function raisingOn(t, key)
		return setmetatable(t, { __index = function(_, k) if k == key then error("odd answer: " .. key) end end })
	end
	local cases = {
		{ "AoM_ExpressFareLine", 99755, "line", function()
			return raisingOn({ title = "Express", state = "rated", speed = "90 km/h", tier = "Limited", fare = { label = "+30%", on = true },
				bar = { value = 0.8, marks = { 0.6, 0.75 } } }, "notes")
		end },
		{ "AoM_VehicleAging", 90112, "vehicle", function()
			return { aging = raisingOn({ title = "Ageing", state = "aged", age = "22", cost = { label = "+70%" }, pollution = { label = "+70%" }, noise = { label = "+25%" } }, "bar") }
		end },
	}
	for _, c in ipairs(cases) do
		env.fire = c[4]
		local params = { entityId = c[2], gameCtx = {} }
		R.states = {}
		R.render(c[1], params)
		R.mountAndTick()
		for i = 1, 2 do
			local before = snapshot(B)
			local tree = R.render(c[1], params)
			local n = 0
			for id in pairs(since(B, before)) do n = n + 1; T.eq(id, R.last, c[1] .. " render " .. i .. ": the only node is the root") end
			T.eq(n, 1, c[1] .. " render " .. i .. ": one node, the empty layout")
			T.eq(tree.w, "BoxLayout"); T.eq(#tree.children, 0)
		end
		T.eq(w.logsWith("plugin " .. c[1] .. " (" .. c[3] .. " window, entity " .. c[2] .. ") render failed"), 1, c[1] .. ": logged once")
	end
end)

T.test("a render that fails half way leaves no node outside the tree: only the empty layout is made", function()
	local w, R, B, env = setup()
	-- the upgrades card's answer with a broken option at the end (no effect):
	-- view.lua raises after the texts and rows before it were asked for
	env.fire = function(name, p)
		local q = goodAnswer(name, p)
		if name == "industry_upgrades.read" then q.cards[1].parts[1][2].items[1].effect = nil end
		return q
	end
	local params = { entityId = 56941, gameCtx = {} }
	R.states = {}
	R.render("AoM_IndustryUpgradesCard", params)
	R.mountAndTick()
	for i = 1, 3 do
		local before = snapshot(B)
		local tree = R.render("AoM_IndustryUpgradesCard", params)
		local made = since(B, before)
		local n = 0
		for id in pairs(made) do n = n + 1; T.eq(id, R.last, "render " .. i .. ": the only node is the root") end
		T.eq(n, 1, "render " .. i .. ": one node, the empty layout")
		T.eq(tree.w, "BoxLayout"); T.eq(#tree.children, 0)
	end
	T.eq(w.logsWith("plugin AoM_IndustryUpgradesCard (industry window, entity 56941) render failed"), 1, "logged once")
	T.eq(guard.count("AoM_IndustryUpgradesCard", "render"), 3)
end)

T.test("teardown", function()
	api.gui = nil
	guard.reset()
end)
