-- The world expo, placing its hall: the build menu's item and its action on
-- the map, only near the town that asked, one hall at a time. That the
-- engine draws the wrong spot red is for the game to show
-- (docs/expo_ingame.md).
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local AOM = "hummer_age_of_mobility"
local kinds = require(ROOT .. "kinds.lua")
local placing = require(ROOT .. "placing.lua")
local display = require "hummer_age_of_mobility::/features/heritage_train/place_tool.lua"
local TOOL = ROOT .. "place_tool.script"
local EXPO = kinds.byId.expo
local NOT_ACCEPTED, PLACED, OVER = "No world's fair has been accepted", "Already placed", "The world's fair is over"
local CANCELLED, WRONG = "The world's fair was cancelled", "Place it where Aytown is the nearest town"

local function transf(town) return { getTransl = function() return { x = town, y = 0, z = 0 } end } end

-- a world in which town 4 holds the event, its record in the phase
local function world(phase)
	local w = T.mock.world()
	w.clock, w.halls, w.modParams = 100, {}, {}
	api.util.getApplicationTime = function() return w.clock end
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.engine.util.town.getClosestTown = function(p) return p.x end
	api.engine.system.streetConnectorSystem = { forEachConstructionWithMetadata = function(_, _, _, fn)
		for _, id in ipairs(w.halls) do fn(id, w.components[id].CONSTRUCTION, -1) end
	end }
	function w.build(id)
		w.add(id, "CONSTRUCTION", { fileName = EXPO.con, transf = transf(4), params = {} })
		w.halls[#w.halls + 1] = id
		return id
	end
	function w.phase(p)
		local rec = p and { phase = p, town = 4, townName = "Aytown", offerAt = 1, offered = 1, opensAt = 9, closesAt = 20 } or nil
		w.state:set({ core = {}, f = { expo = { kinds = { expo = rec } } }, v = { expo = 1 } })
	end
	w.phase(phase)
	placing._reset()
	w.worker = T.worker("expo", w)
	function w.gui(name, p) return w.worker.guiHandleEvent(nil, w.state, w.guiState, "", AOM, name, p) end
	function w.why() return (w.gui("expo.place_status", { kind = "expo" }) or { reason = "no answer" }).reason end
	return w
end

-- o: town, n, file, removes, critical
local function build(o)
	o = o or {}
	local adds = {}
	for i = 1, o.n or 1 do adds[i] = { fileName = o.file or EXPO.con, transf = o.transf or transf(o.town or 4) } end
	return { { toAdd_native = { size = function() return #adds end, at = function(_, i) return adds[i] end }, toRemove = T.mock.userdata(o.removes or {}) },
		{ errorState = { critical = o.critical == true } } }
end
local function errorOf(answer) return answer and next(answer.errorMessages) end

------------------------------------------------------------------------
-- X3, X16: whether one can be placed
------------------------------------------------------------------------

T.test("X3, X16: a hall can be placed while it is being prepared and none stands; else with the reason", function()
	for _, x in ipairs({ { false, NOT_ACCEPTED }, { "wait", NOT_ACCEPTED }, { "offer", NOT_ACCEPTED }, { "declined", NOT_ACCEPTED }, { "none", NOT_ACCEPTED },
		{ "prep" }, { "open", OVER }, { "closed", OVER }, { "cancelled", CANCELLED } }) do
		local w = world(x[1])
		T.eq(w.why(), x[2], tostring(x[1]))
		local a = w.gui(placing.CREATE, build())
		T.eq(errorOf(a), x[2], tostring(x[1]))
		if a then T.eq(a.skipRender, true) end
	end
	local w = world("prep")
	w.build(50)
	T.eq(w.why(), PLACED); T.eq(errorOf(w.gui(placing.CREATE, build())), PLACED)
	w.components[50], w.halls = nil, {}
	T.eq(w.why(), nil, "taken away: another one")
	w.build(51)
	w.phase("open")
	T.eq(w.why(), PLACED)
	w.phase("closed")
	T.eq(w.why(), OVER)
	T.eq(w.gui("expo.place_status", {}), nil); T.eq(w.gui("expo.place_status", { kind = "opera" }), nil)
end)

T.test("X3: near another town it is refused with the town to go to, and still drawn", function()
	local w = world("prep")
	for _, name in ipairs({ placing.CREATE, placing.PREPARE }) do
		local a = w.gui(name, build({ town = 5 }))
		T.eq(errorOf(a), WRONG); T.eq(a.skipRender, false)
	end
	T.eq(w.gui(placing.CREATE, build()), nil, "the refused click is not one under way")
	T.eq(w.gui(placing.CREATE, build({ transf = {} })), nil, "a place that cannot be told is let through")
	T.eq(placing.lastProposal().town, nil)
	w.gui(placing.CREATE, build({ town = 5 }))
	T.eq(placing.lastProposal().town, 5); T.eq(placing.lastProposal().refused, "tip_wrong_town"); T.eq(placing.lastProposal().counts[placing.CREATE], 4)
	T.inLanguage("ja", function() T.eq(errorOf(w.gui(placing.CREATE, build({ town = 5 }))), "最寄りの町がAytownになる場所に設置してください") end)
end)

T.test("X3: no second one: in the frames after the click, once it stands, two at a time", function()
	local w = world("prep")
	T.eq(errorOf(w.gui(placing.CREATE, build({ n = 2 }))), PLACED)
	T.eq(w.gui(placing.PREPARE, build({ critical = true })), nil)
	T.eq(w.gui(placing.PREPARE, build()), nil, "one that could not be built starts nothing")
	T.eq(errorOf(w.gui(placing.PREPARE, build())), PLACED); T.eq(w.why(), PLACED)
	w.build(50)
	w.gui(placing.APPLY, build())
	T.eq(errorOf(w.gui(placing.PREPARE, build())), PLACED, "it stands")
	T.eq(w.gui(placing.CREATE, build({ removes = { 50 } })), nil, "that one built anew")
	T.eq(errorOf(w.gui(placing.CREATE, build({ removes = { 7 } }))), PLACED)
	-- a click that built nothing, and one never heard of
	w.components[50], w.halls = nil, {}
	T.eq(w.gui(placing.PREPARE, build()), nil)
	w.gui(placing.APPLY, build({ critical = true }))
	T.eq(w.why(), nil)
	w.gui(placing.PREPARE, build())
	w.clock = w.clock + placing.HOLD_SECONDS
	T.eq(w.why(), nil)
end)

T.test("other buildings are none of ours: no answer, no read of the state", function()
	local w = world("prep")
	local get, reads = w.state.get, 0
	w.state.get = function(...) reads = reads + 1 return get(...) end
	for _, p in ipairs({ build({ file = "::/landmarks/opera_house/opera_house.con" }), build({ n = 0 }), {}, { {} }, { 5, 5 } }) do
		for _, name in ipairs({ placing.CREATE, placing.PREPARE, placing.APPLY }) do T.eq(w.gui(name, p), nil) end
	end
	T.eq(w.gui(placing.CREATE, nil), nil)
	T.eq(reads, 0); T.eq(w.logsWith("failed"), 0)
end)

------------------------------------------------------------------------
-- the item in the menu
------------------------------------------------------------------------

local function gui(w)
	local G = { joins = {}, steps = {}, events = {}, states = {}, asks = 0 }
	local B = T.mock.builtin()
	local R = { setForceFocusable = function() end, setRestrictMouseFocus = function() end }
	R.RegisterRecipe = function(name, fn) if name:find("_expo$") then G.recipe = fn end return { recipe = name } end
	R.enqueueJoin = function(fn) G.joins[#G.joins + 1] = fn end
	R.onStep = function(fn) G.steps[#G.steps + 1] = fn end
	R.onEvent = function(name, fn) G.events[name] = fn end
	R.useState = function(first)
		G.at = G.at + 1
		local i = G.at
		if G.states[i] == nil then G.states[i] = { v = first } end
		local v = G.states[i].v
		return { old = function() return v end, set = function(_, x) G.states[i].v = x end }
	end
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/construction/construction_react_util.tl"] = {
		getActionParams = function(def, params, _, _, refParams, _, _, bar)
			T.eq(def.action, "ACTION_CONSTRUCTION_BUILDER"); T.eq(refParams, nil); T.eq(bar:hasExpired(), true)
			G.building = def
			return { constructionActionParams = { constructionBuilder = { constructions = def.constructions, params = { seed = 3 }, rotation = -params.rotation * math.pi / 180 } },
				hudIconManagerParams = { borders = def.hudIcons.showTownBorders }, layerConfig = "towns" }
		end,
		mergeLayerConfig = function(own, preferred) return preferred or own end,
	}
	api.gui = {
		fireGuiScriptEvent = function(id, name, p) T.eq(id, AOM) G.asks = G.asks + 1 return w.gui(name, p) end,
		inputAction = { modifierOnlyActionIsActive = function() return false end },
	}
	require("hummer_age_of_mobility::/core/plugin_guard.lua").reset()
	-- as vanilla calls them: the resource's name, its store, the params
	assert(loadfile(T.root .. "/content/features/expo/expo_tool.res.lua"))()
	local res = data()
	T.eq(res.type, "construction_tool")
	function G.disabled() return T.mock.useFn(res.data.isDisabledFn.fileName)("expo_tool.res", {}, res.data.isDisabledFn.params) end
	T.eq(res.data.getDefinitionFn.fileName, TOOL .. "@getDefinition")
	local tool = T.mock.useFn(TOOL .. "@_self")
	G.tool = tool
	G.def = tool.getDefinition("expo_tool.res", {}, res.data.getDefinitionFn.params)
	function G.frame()
		local d = G.def and G.def.disabled
		for _, fn in ipairs(G.steps) do fn() end
		local js = G.joins
		G.joins = {}
		for _, fn in ipairs(js) do fn() end
		return d and d.message
	end
	function G.why() G.frame() w.clock = w.clock + 1.1 G.frame() return G.frame() end
	function G.choose()
		G.recipe({ gameCtx = { preferredLayerConfig = { get = function() end }, notificationCache = { accessNotificationCacheFn = function() end } },
			definition = G.def, isActive = true, abort = function() G.aborted = true end, setActionFn = function(fn) G.action = fn end })
	end
	function G.draw()
		G.at, G.steps = 0, {}
		local d, by = B.tree(G.action()), {}
		for _, c in ipairs(d.children) do by[c.w] = c end
		return by.ConstructionAction, by, d
	end
	return G
end

T.test("X3: the item: in vanilla's landmarks, greyed with the reason, asked once a second at most", function()
	local w = world("offer")
	local G = gui(w)
	T.eq(G.def.name, "World's fair site"); T.eq(G.def.icon.icon, EXPO.looks.icon); T.eq(G.def.action, "ACTION_CUSTOM")
	T.eq(#G.def.menuCategory.categories, 1); T.eq(G.def.menuCategory.categories[1].category, "landmarks")
	-- what the build menu shows as its price, as it does for vanilla's landmarks
	local needs = G.def.metadata.constructionConfig.requirements
	T.eq(#needs, 2)
	for i, m in ipairs(EXPO.tuning.materials) do T.eq(needs[i].cargoType, m.cargo); T.eq(needs[i].amount, 400) end
	T.eq(G.def.metadata.company, nil, "no rank, no permit")
	T.eq(G.def.disabled.message, NOT_ACCEPTED, "before the first answer")
	T.eq(G.why(), NOT_ACCEPTED)
	w.phase("prep")
	T.eq(G.why(), nil)
	G.asks = 0
	for _ = 1, 50 do G.frame() end
	T.truthy(G.asks <= 1, G.asks)
	w.build(50)
	T.eq(G.why(), PLACED)
	w.phase("closed")
	T.eq(G.why(), OVER)
	w.halls = {}
	w.phase("prep")
	T.eq(G.why(), nil)
	api.gui.fireGuiScriptEvent = function() error("no") end
	T.eq(G.why(), NOT_ACCEPTED, "no answer greys it"); T.eq(w.logsWith("place_status failed"), 1)
end)

T.test("X3: the map's action: the hall with vanilla's own params, the towns' borders, turned; gone once it is placed", function()
	local w = world("prep")
	local G = gui(w)
	G.why()
	G.choose()
	local a, by, d = G.draw()
	T.eq(a.constructionBuilder.constructions[1], EXPO.con); T.eq(a.constructionBuilder.params.seed, 3)
	T.eq(by.HudIconManagerConfig.borders, true); T.eq(by.LayerConfig.config, "towns"); T.eq(G.building.constructionTemplate, -1)
	a.inputActionsHandler("constructOpt1")
	T.near(display.degrees((G.draw()).constructionBuilder.rotation), 10, 1e-9)
	d.onBack()
	T.eq(G.aborted, true)
	w.build(50)
	G.events.onProposalApply()
	G.frame(); G.frame(); G.frame()
	T.eq((G.draw()), nil)
end)

T.test("X12: no item in a released build whatever the settings, nor in the map editor or without base's file", function()
	local w = world("prep")
	local G = gui(w)
	for _, params in ipairs({ {}, { expo = 1 }, { expo = 2 } }) do
		w.modParams = params
		T.eq(G.disabled(), false)
		T.released(function() T.eq(G.disabled(), true) end)
	end
	T.released(function() T.eq(w.gui(placing.CREATE, build()), nil) T.eq(w.gui("expo.place_status", { kind = "expo" }), nil) end)
	api.engine.config.getModParams = function() return { [""] = { isMapEditor = true } } end
	T.eq(G.disabled(), true)
	w = world("prep")
	w.modules["/gui/main/react.lua"] = { RegisterRecipe = function() end }
	w.modules["/gui/main/builtin.lua"] = T.mock.builtin().b
	local tool = T.mock.useFn(TOOL .. "@_self")
	T.eq(tool.isDisabled(), true); T.eq(tool.getDefinition("x", {}, { kind = "expo" }), nil)
end)

T.test("the texts: every reason in both languages, and in every other as the item shows it", function()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local w = world("offer")
	local en = {}
	for _, lang in ipairs({ "en", unpack(l10n.LANGS) }) do
		T.inLanguage(lang, function()
			local said = {}
			w.halls = {}
			for phase, key in pairs({ offer = "a", closed = "b" }) do w.phase(phase) said[key] = w.why() end
			w.phase("prep")
			said.c = errorOf(w.gui(placing.CREATE, build({ town = 5 })))
			w.build(50)
			said.d = w.why()
			local G = gui(w)
			said.e, said.f = G.def.name, G.def.description
			for k, s in pairs(said) do
				if lang == "en" then en[k] = s else T.truthy(s ~= "" and s ~= en[k], lang .. " " .. k .. " is the English: " .. s) end
			end
			T.truthy(said.c:find("Aytown", 1, true), lang)
		end)
	end
end)
