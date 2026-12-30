-- heritage_train, placing the display: the build menu's item and its action
-- on the map, one display a game, removed and placed again, the reputation
-- it brings. That the engine takes the params and draws the building is for
-- the game to show (docs/heritage_train_ingame.md).
local T = ...

local ROOT = "hummer_age_of_mobility::/features/heritage_train/"
local AOM = "hummer_age_of_mobility"
local choice = require(ROOT .. "display/choice.lua")
local variants = require(ROOT .. "display/variants.lua")
local placing = require(ROOT .. "placing.lua")
local P = require(ROOT .. "place_tool.lua")
local TOOL = ROOT .. "place_tool.script"
local CON = variants.CON
local STEP = 200
local NONE, PLACED = "No train preserved yet", "Already placed"
local SHOWN = { lead = "loco.mdl", car = "coach.mdl", turned = true }

------------------------------------------------------------------------
-- a world to build in
------------------------------------------------------------------------

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

-- the engine's vector of a proposal: size() and at(i), from 1
local function native(list)
	return { size = function() return #list end, at = function(_, i) return list[i] end }
end

local function world(params)
	local w = T.mock.world()
	w.modParams = params or { dev_tests = 2 }
	w.clock, w.cons, w.town, w.nextId, w.walks = 100, {}, 70, 200, 0
	api.util.getApplicationTime = function() return w.clock end
	api.res.modelRep = { find = function(name) return (name == "loco.mdl" or name == "coach.mdl") and 1 or -1 end }
	api.engine.system.streetConnectorSystem = {
		forEachConstructionWithMetadata = function(key, desc, instance, fn)
			T.eq(key, "town_growth"); T.eq(desc, false); T.eq(instance, true)
			w.walks = w.walks + 1
			if w.noWalk then error("no walk") end
			for _, id in ipairs(w.cons) do fn(id, w.components[id].CONSTRUCTION, -1) end
		end,
		getConstructionClosestTown = function() return w.town end,
	}
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 500 end }
	w.components[500] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, k) if k == "state" then return w.state:get() end end }) }
	-- a building stands from now on; at: its id
	function w.build(fileName, p, at)
		w.nextId = w.nextId + 1
		local id = at or w.nextId
		w.add(id, "CONSTRUCTION", { fileName = fileName or CON, params = p or choice.params(SHOWN) })
		w.cons[#w.cons + 1] = id
		return id
	end
	function w.remove(id)
		w.components[id] = nil
		for i, x in ipairs(w.cons) do if x == id then table.remove(w.cons, i) break end end
	end
	function w.slice() return ((w.state:get() or {}).f or {}).heritage_train end
	return w
end

local function proposal(o)
	o = o or {}
	local adds = {}
	for i = 1, o.n or 1 do adds[i] = { fileName = o.file or CON, params = o.params or choice.params(SHOWN) } end
	return { toAdd_native = native(adds), toRemove = T.mock.userdata(o.removes or {}) }
end

local MODULES = { ROOT .. "logic.lua", ROOT .. "world.lua" }
local function session(w, workers)
	local S = { all = {}, turn = 0 }
	placing._reset()
	for i = 1, workers or 3 do S.all[i] = T.worker({ "dev_tests", "heritage_train" }, w, { modules = MODULES }) end
	-- still: the game is paused
	function S.update(n, still)
		for _ = 1, n or 1 do
			S.turn = S.turn % #S.all + 1
			S.all[S.turn].update(nil, w.state, still and 0 or 0.2)
			if not still then w.gameTime = w.gameTime + STEP end
		end
	end
	function S.event(name, p) return S.all[1].handleEvent(nil, w.state, "", AOM, name, p) end
	function S.gui(name, p) return S.all[1].guiHandleEvent(nil, w.state, w.guiState, "", AOM, name, p) end
	function S.status() return S.gui("heritage_train.place_status", {}) or {} end
	-- a click with the build tool: whether the display was built. seen: the
	-- game script hears of it
	function S.click(o)
		o = o or {}
		local pr, data = proposal(o), { errorState = { critical = o.critical == true } }
		if S.gui(placing.CREATE, { pr, data }) then return false end
		S.gui(placing.PREPARE, { pr, data })
		if o.critical then return false end
		if o.pending then return true end
		local id = w.build()
		S.gui(placing.APPLY, { pr, data, { id } })
		if o.seen ~= false then S.event("onPostBuildProposal", { pr, data, { id }, true }) end
		return id
	end
	S.update()
	return S
end

-- a display is due
local function due(params, workers)
	local w = world(params)
	local S = session(w, workers)
	T.eq(S.event("heritage_train.place", SHOWN), true)
	T.eq(w.slice().phase, "place")
	return w, S
end

local function errorOf(answer) return answer and next(answer.errorMessages) end

------------------------------------------------------------------------
-- the GUI: base's react and the item in the menu
------------------------------------------------------------------------

-- answers: what the GUI script says (nil: the session's)
local function gui(w, S)
	local G = { joins = {}, steps = {}, events = {}, states = {}, actions = {}, asks = 0 }
	local B = T.mock.builtin()
	local R = { setForceFocusable = function() end, setRestrictMouseFocus = function() end }
	R.RegisterRecipe = function(name, fn) G.recipeName, G.recipe = name, fn return { recipe = name } end
	R.enqueueJoin = function(fn) G.joins[#G.joins + 1] = fn end
	R.onStep = function(fn) G.steps[#G.steps + 1] = fn end
	R.onEvent = function(name, fn) G.events[name] = fn end
	-- as react's: the same order at every render; a value set shows at the next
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
		-- as vanilla's for a building: only numbers, only the .con's params
		getActionParams = function(def, params, _repository, gamepad, refParams, _entity, _cache, bar)
			G.building = def
			T.eq(def.action, "ACTION_CONSTRUCTION_BUILDER"); T.eq(gamepad, false); T.eq(refParams, nil)
			T.eq(bar:hasExpired(), true, "called whatever refParams is")
			return {
				constructionActionParams = { constructionBuilder = { constructions = def.constructions, params = {}, rotation = -params.rotation * math.pi / 180 } },
				hudIconManagerParams = { preFilter = def.hudIcons.componentTypes }, layerConfig = "towns",
			}
		end,
		mergeLayerConfig = function(own, preferred) return preferred or own end,
	}
	api.gui = {
		fireGuiScriptEvent = function(id, name, p)
			T.eq(id, AOM)
			G.asks = G.asks + 1
			return S.gui(name, p)
		end,
		inputAction = { modifierOnlyActionIsActive = function(k) return k == "IA_PRECISION_MODE" and G.precise == true end },
	}
	require("hummer_age_of_mobility::/core/plugin_guard.lua").reset()
	G.tool = T.mock.useFn(TOOL .. "@_self")
	function G.item() G.def = G.tool.getDefinition("place_tool.res") return G.def end
	-- a frame of the menu: the item's grey is read, then the joins run
	function G.frame()
		local d = G.def.disabled
		for _, fn in ipairs(G.steps) do fn() end
		local js = G.joins
		G.joins = {}
		for _, fn in ipairs(js) do fn() end
		return d and d.message
	end
	function G.why() G.frame() w.clock = w.clock + 1.1 G.frame() return G.frame() end
	-- the item chosen: the map's action, drawn
	function G.choose()
		G.recipe({ gameCtx = G.ctx, definition = G.def, isActive = true, abort = function() G.aborted = true end,
			setActionFn = function(fn, key) G.action, G.key = fn, key end })
	end
	function G.draw()
		G.at, G.steps = 0, {}
		local d = B.tree(G.action())
		T.eq(d.w, "ActionDescriptor")
		local by = {}
		for _, c in ipairs(d.children) do by[c.w] = c end
		return by.ConstructionAction, by, d
	end
	G.ctx = { preferredLayerConfig = { get = function() end }, notificationCache = { accessNotificationCacheFn = function() end } }
	G.item()
	return G
end

------------------------------------------------------------------------
-- C8: the item
------------------------------------------------------------------------

T.test("C8: the item can be used only while a display is due, and says why not", function()
	local w = world()
	local S = session(w)
	local G = gui(w, S)
	T.eq(G.def.disabled.message, NONE, "before the first answer")
	T.eq(G.why(), NONE, "watch")
	S.event("heritage_train.place", SHOWN)
	T.eq(G.why(), nil, "place")
	local id = S.click()
	T.truthy(id)
	T.eq(w.slice().phase, "placed")
	T.eq(G.why(), PLACED, "placed")
	w.remove(id)
	S.update()
	T.eq(w.slice().phase, "place"); T.eq(G.why(), nil, "removed: free to place again")
	for _, phase in ipairs({ "named", "choice", "forced", "later" }) do
		local d = w.state:get()
		d.f.heritage_train.phase = phase
		w.state:set(d)
		T.eq(G.why(), NONE, phase)
	end
end)

T.test("C8: the GUI script is asked once a second at most, and no answer greys the item", function()
	local w, S = due()
	local G = gui(w, S)
	T.eq(G.why(), nil)
	G.asks = 0
	for _ = 1, 50 do G.frame() end
	T.truthy(G.asks <= 1, G.asks)
	api.gui.fireGuiScriptEvent = function() error("no") end
	T.eq(G.why(), NONE); T.eq(w.logsWith("place_status failed"), 1)
end)

T.test("the item: one, in vanilla's landmarks, with the words, free and in every year", function()
	local w, S = due()
	local G = gui(w, S)
	local d = G.def
	T.eq(d.name, "Heritage display"); T.truthy(d.description:find("1.5 times", 1, true))
	T.eq(#d.menuCategory.categories, 1); T.eq(d.menuCategory.categories[1].category, "landmarks")
	T.eq(d.availability.yearFrom, 0); T.eq(d.availability.yearTo, 0)
	T.eq(d.action, "ACTION_CUSTOM"); T.eq(d.customAction.recipe.recipe, G.recipeName)
	T.eq(d.metadata, nil, "no company metadata: no reward of a rank")
	-- the resource names the functions there are
	assert(loadfile(T.root .. "/content/features/heritage_train/place_tool.res.lua"))()
	local r = data()
	T.eq(r.type, "construction_tool")
	T.eq(r.data.getDefinitionFn.fileName, TOOL .. "@getDefinition"); T.eq(r.data.isDisabledFn.fileName, TOOL .. "@isDisabled")
	T.eq(type(G.tool.getDefinition), "function"); T.eq(type(G.tool.isDisabled), "function")
end)

T.test("the texts are the ones agreed on, letter for letter, in both languages", function()
	local s = T.feature("heritage_train").strings
	T.eq(s.place_name.ja, "記念展示"); T.eq(s.place_name.en, "Heritage display")
	T.eq(s.place_desc.ja, "10年以上走り続けた列車の記念展示です。最寄りの町は、評判が1.5倍の速さで回復し、経験値が5%増えます。")
	T.eq(s.place_desc.en, "A heritage display of a train that ran for 10 years or more. In the nearest town, your reputation recovers 1.5 times as fast, and the town gains 5% more experience.")
	s = T.feature("heritage_train").runtimeStrings
	T.eq(s.tip_none.ja, "保存した列車がありません"); T.eq(s.tip_none.en, "No train preserved yet")
	T.eq(s.tip_placed.ja, "すでに設置しています"); T.eq(s.tip_placed.en, "Already placed")
end)

T.test("the item in every language: its name, its description and why not, none left in English", function()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local w = world()
	local S = session(w)
	local G = gui(w, S)
	local function said()
		local d = G.item()
		local out = { name = d.name, description = d.description, none = G.why() }
		S.event("heritage_train.place", SHOWN)
		S.click()
		G.why()
		out.placed = G.why()
		S.event("heritage_train.reset", {})
		for _, id in ipairs(placing.displays()) do w.remove(id) end
		return out
	end
	local en
	T.inLanguage("en", function() en = said() end)
	T.eq(en.none, NONE); T.eq(en.placed, PLACED)
	local n = 0
	for _, lang in ipairs(l10n.LANGS) do
		if lang ~= "en" then
			T.inLanguage(lang, function()
				for k, text in pairs(said()) do
					T.truthy(text ~= "" and text ~= en[k], lang .. " " .. k .. " is the English: " .. text)
					n = n + 1
				end
			end)
		end
	end
	T.eq(n, 12 * 4, "none of them missing")
end)

T.test("C11: the item goes by the feature's setting, in either build; none in the map editor", function()
	local w, S = due()
	local G = gui(w, S)
	T.eitherBuild(function()
		for _, tools in ipairs({ 1, 2 }) do
			w.modParams = { dev_tests = tools }
			T.eq(G.tool.isDisabled(), false, "on by default")
			w.modParams = { dev_tests = tools, heritage_train = 2 }
			T.eq(G.tool.isDisabled(), false, "on")
			-- (still on in the record: the setting is asked first)
			w.modParams = { dev_tests = tools, heritage_train = 1 }
			T.eq(G.tool.isDisabled(), true, "off")
		end
	end)
	w.modParams = {}
	local params = api.engine.config.getModParams
	api.engine.config.getModParams = function() local t = params() t[""] = { isMapEditor = true } return t end
	T.eq(G.tool.isDisabled(), true, "the map editor")
	-- not readable here: the game script's record
	api.engine.config.getModParams = nil
	T.eq(w.state:get().core.on.heritage_train, true)
	T.eq(G.tool.isDisabled(), false, "on in the saved state")
	local d = w.state:get()
	d.core.on.heritage_train = nil
	w.state:set(d)
	T.eq(G.tool.isDisabled(), true, "off in the saved state")
	w.state.data = nil
	T.eq(G.tool.isDisabled(), true, "nothing saved")
	w.components[500] = nil
	T.eq(G.tool.isDisabled(), true, "nothing readable")
	api.engine.config.getModParams = params
end)

T.test("base's file missing: no item, and nothing raises", function()
	local w = world()
	session(w)
	w.modules["/gui/main/react.lua"] = { RegisterRecipe = function() end }
	w.modules["/gui/main/builtin.lua"] = T.mock.builtin().b
	local tool = T.mock.useFn(TOOL .. "@_self")
	T.eq(tool.isDisabled(), true); T.eq(tool.getDefinition("x"), nil)
	T.eq(w.logsWith("no placing"), 1)
end)

------------------------------------------------------------------------
-- the map's action
------------------------------------------------------------------------

T.test("the action: the display's .con with the vehicles as strings, and what vanilla's tools have", function()
	local w, S = due()
	local G = gui(w, S)
	G.why()
	G.choose()
	local a, by, d = G.draw()
	T.eq(a.constructionBuilder.constructions[1], CON); T.eq(#a.constructionBuilder.constructions, 1)
	T.truthy(same(a.constructionBuilder.params, { [choice.LEAD] = "loco.mdl", [choice.CAR] = "coach.mdl", [choice.CAR_TURNED] = 1 }))
	T.eq(G.building.constructionTemplate, -1)
	T.eq(a.getProposalStringsScript, "::/gui/construction/proposal_strings.script@getProposalStrings")
	T.eq(by.HudIconManagerConfig.preFilter[1], "TOWN"); T.eq(by.LayerConfig.config, "towns")
	d.onBack()
	T.eq(G.aborted, true)
	-- the building's updateFn makes the two vehicles of them
	local script = T.mock.useFn(ROOT .. "display/heritage_display.script@updateFn")
	local r = script({ vehicles = { ["loco.mdl"] = { min = -5, max = 5, lead = "L" }, ["coach.mdl"] = { min = -5, max = 5, lead = "C" } } }, a.constructionBuilder.params)
	T.eq(r.subconstructions[1].models[1].id, "L"); T.eq(r.subconstructions[1].models[2].id, "C")
	T.eq(r.cost, 0)
end)

T.test("the action: turned by the keys and by the mouse, kept for the next time", function()
	local w, S = due()
	local G = gui(w, S)
	G.why()
	G.choose()
	local function angle() return P.degrees((G.draw()).constructionBuilder.rotation) end
	T.near(angle(), 0)
	local a = G.draw()
	T.eq(a.inputActions.constructOpt1, "rotation"); T.eq(a.inputActionPrompts.constructOpt2, "Rotation")
	a.inputActionsHandler("constructOpt2")
	T.near(angle(), 350, 1e-9)
	a.inputActionsHandler("constructOpt1"); a.inputActionsHandler("constructOpt1")
	T.near(angle(), 10, 1e-9)
	G.precise = true
	a.inputActionsHandler("constructOpt1"); a.inputActionsHandler("another")
	T.near(angle(), 11, 1e-9)
	a.constructionBuilder.onRotationChangeFn(-math.pi / 2)
	T.near(angle(), 90, 1e-9)
	G.states = {}
	T.near(angle(), 90, 1e-9)
end)

T.test("the action: nothing under the cursor once it is placed, and none for an item not chosen", function()
	local w, S = due()
	local G = gui(w, S)
	G.why()
	G.recipe({ gameCtx = G.ctx, isActive = false, setActionFn = function() error("not chosen") end })
	T.eq(w.logsWith("failed"), 0)
	G.choose()
	T.truthy(G.draw())
	S.click()
	G.events.onProposalApply()
	G.frame(); G.frame()
	T.eq((G.draw()), nil)
end)

T.test("the action: an error of base's leaves an empty action, not a broken GUI", function()
	local w, S = due()
	local G = gui(w, S)
	G.why()
	G.choose()
	w.modules["/gui/construction/construction_react_util.tl"].getActionParams = function() error("changed") end
	T.eq((G.draw()), nil)
	T.eq(w.logsWith("changed"), 1)
end)

------------------------------------------------------------------------
-- C8: one display a game
------------------------------------------------------------------------

T.test("C8: a second one is refused: at once, while paused, and after a load", function()
	local w, S = due()
	-- clicked, not built yet
	T.eq(S.click({ pending = true }), true)
	T.eq(S.click(), false, "the next click"); T.eq(S.status().reason, PLACED)
	-- built, and the game script has not run
	local id = w.build()
	S.gui(placing.APPLY, { proposal(), { errorState = { critical = false } }, { id } })
	T.eq(w.slice().phase, "place")
	T.eq(S.click(), false)
	-- saved and loaded like that: new Lua states, paused
	S = session(w)
	T.eq(S.click(), false)
	S.update(30, true)
	T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.entity, id)
	T.eq(S.click(), false); T.eq(#w.cons, 1)
end)

T.test("C8: refused with the reason in every other phase, whichever tool builds it", function()
	local w = world()
	local S = session(w)
	local create = { proposal(), {} }
	local answer = S.gui(placing.CREATE, create)
	T.eq(errorOf(answer), NONE); T.eq(answer.skipRender, true)
	S.event("heritage_train.place", SHOWN)
	T.eq(S.gui(placing.CREATE, create), nil)
	T.eq(errorOf(S.gui(placing.CREATE, { proposal({ n = 2 }), {} })), PLACED, "two at a time")
	local id = S.click()
	T.eq(errorOf(S.gui(placing.CREATE, create)), PLACED)
	T.eq(S.gui(placing.CREATE, { proposal({ removes = { id } }), {} }), nil, "that one built anew")
	T.eq(errorOf(S.gui(placing.CREATE, { proposal({ removes = { 9 } }), {} })), PLACED, "another building goes")
end)

T.test("other buildings are none of ours: no answer, no state read, no walk", function()
	local w, S = due()
	S.click()
	w.walks = 0
	local get, reads = w.state.get, 0
	w.state.get = function(...) reads = reads + 1 return get(...) end
	for _, p in ipairs({ { proposal({ file = "::/depots/road/road_depot.con" }), {} }, { proposal({ n = 0 }), {} }, {}, { {} }, { 5, 5 } }) do
		for _, name in ipairs({ placing.CREATE, placing.PREPARE, placing.APPLY }) do T.eq(S.gui(name, p), nil) end
		T.eq(S.event("onPostBuildProposal", p), nil)
	end
	T.eq(S.gui(placing.CREATE, nil), nil)
	T.eq(w.walks, 0); T.eq(reads, 0); T.eq(w.logsWith("failed"), 0)
end)

T.test("a click that built nothing does not block the next one", function()
	local w, S = due()
	T.eq(S.click({ critical = true }), false)
	T.eq(S.status().reason, nil)
	S.click({ pending = true })
	T.eq(S.status().reason, PLACED)
	S.gui(placing.APPLY, { proposal(), { errorState = { critical = true } } })
	T.eq(S.status().reason, nil, "it failed")
	S.click({ pending = true })
	w.clock = w.clock + placing.HOLD_SECONDS
	T.eq(S.status().reason, nil, "never heard of")
	S.click({ pending = true })
	w.clock = 1
	T.eq(S.status().reason, nil, "the clock went back")
end)

T.test("C8: a second click that cannot be built does not free a third while the first is under way", function()
	local w, S = due()
	S.click({ pending = true })
	w.clock = w.clock + 0.1
	local bad = { proposal(), { errorState = { critical = true } } }
	T.eq(errorOf(S.gui(placing.CREATE, bad)), PLACED)
	local answer = S.gui(placing.PREPARE, bad)
	T.eq(errorOf(S.gui(placing.CREATE, { proposal(), {} })), PLACED, "the first is not built yet")
	T.eq(errorOf(answer), PLACED)
	-- the first built but not to be listed; a rebuilding, which is not
	-- refused, that cannot be done
	local id = w.build()
	w.noWalk = true
	T.eq(S.gui(placing.PREPARE, { proposal({ removes = { id } }), bad[2] }), nil)
	T.eq(errorOf(S.gui(placing.CREATE, { proposal(), {} })), PLACED, "still not heard of")
	w.remove(id)
	w.clock = w.clock + placing.HOLD_SECONDS
	T.eq(S.gui(placing.CREATE, { proposal(), {} }), nil, "never heard of")
end)

T.test("C8: a second click with no proposal made anew before it is refused at the click", function()
	local w, S = due()
	local click = { proposal(), { errorState = { critical = false } } }
	T.eq(S.gui(placing.PREPARE, click), nil, "the first goes through")
	w.clock = w.clock + 6
	local answer = S.gui(placing.PREPARE, click)
	T.eq(errorOf(answer), PLACED); T.eq(answer.skipRender, true)
	-- the refused click is not one under way: it does not hold longer
	w.clock = w.clock + placing.HOLD_SECONDS - 6
	T.eq(S.gui(placing.PREPARE, click), nil)
	local id = w.build()
	S.gui(placing.APPLY, { click[1], click[2], { id } })
	T.eq(errorOf(S.gui(placing.PREPARE, click)), PLACED, "it stands")
	T.eq(S.gui(placing.PREPARE, { proposal({ removes = { id } }), {} }), nil, "that one built anew")
	-- no display due at all
	w = world()
	S = session(w)
	T.eq(errorOf(S.gui(placing.PREPARE, click)), NONE)
end)

T.test("C8: a second click is refused in the frame of the first too", function()
	local w, S = due()
	local click = { proposal(), { errorState = { critical = false } } }
	T.eq(S.gui(placing.PREPARE, click), nil)
	T.eq(errorOf(S.gui(placing.PREPARE, click)), PLACED, "the clock has not moved")
	T.eq(errorOf(S.gui(placing.CREATE, click)), PLACED)
	w.clock = w.clock + 0.016
	T.eq(errorOf(S.gui(placing.PREPARE, click)), PLACED, "the next frame")
end)

T.test("readout: how often each of the builder's events came with a display", function()
	local readout = require(ROOT .. "readout.lua").readout
	local w, S = due()
	local function counts()
		local n = readout().place.proposal.counts
		return table.concat({ n.create, n.prepare, n.prepareCritical, n.prepareRefused, n.apply }, " ")
	end
	local ok, bad = { proposal(), { errorState = { critical = false } } }, { proposal(), { errorState = { critical = true } } }
	S.gui(placing.CREATE, ok); S.gui(placing.CREATE, ok)
	T.eq(counts(), "2 0 0 0 0")
	S.gui(placing.PREPARE, bad)
	T.eq(counts(), "2 0 1 0 0")
	S.gui(placing.PREPARE, ok)
	w.clock = w.clock + 1
	S.gui(placing.PREPARE, ok); S.gui(placing.PREPARE, bad)
	T.eq(counts(), "2 2 2 2 0", "a refused one is in its kind too")
	S.gui(placing.APPLY, ok)
	S.gui(placing.APPLY, { proposal({ file = "::/depots/road/road_depot.con" }), {} })
	T.eq(counts(), "2 2 2 2 1", "another building's are not counted")
end)

T.test("C8: one display built anew as two is refused", function()
	local _, S = due()
	local id = S.click()
	local two = { proposal({ n = 2, removes = { id } }), {} }
	T.eq(errorOf(S.gui(placing.CREATE, two)), PLACED)
	T.eq(errorOf(S.gui(placing.PREPARE, two)), PLACED)
end)

T.test("a proposal with its params in its construction only", function()
	local _, S = due()
	local pr = { toAdd_native = native({ { fileName = CON, construction = { params = choice.params(SHOWN) } } }), toRemove = {} }
	T.eq(S.gui(placing.CREATE, { pr, {} }), nil)
	T.truthy(same(placing.lastProposal().vehicles, SHOWN))
end)

T.test("two at once: the lowest id counts, in whichever order the engine lists them", function()
	local w, S = due()
	w.build(nil, nil, 302)
	w.build(nil, nil, 301)
	S.update(30)
	T.eq(w.slice().built.entity, 301)
end)

T.test("what others remove costs no read of the state, wherever the display is at", function()
	local w, S = due()
	local get, reads = w.state.get, 0
	w.state.get = function(...) reads = reads + 1 return get(...) end
	local gone = { { toAdd_native = native({}), toRemove = T.mock.userdata({ 9 }) }, {}, {}, false }
	local function costs(what)
		S.update(30)
		reads = 0
		for _ = 1, 20 do S.event("onPostBuildProposal", gone) end
		T.eq(reads, 0, what)
	end
	costs("place")
	local id = S.click()
	costs("placed")
	for _, phase in ipairs({ "watch", "choice", "forced" }) do
		local d = get(w.state)
		d.f.heritage_train.phase = phase
		w.state:set(d)
		costs(phase)
	end
	T.truthy(id)
end)

T.test("forced: nothing more happens, so the state is hardly read", function()
	local w, S = due()
	local get, reads = w.state.get, 0
	local function over(phase)
		local d = w.state:get()
		d.f.heritage_train.phase = phase
		w.state:set(d)
		S.update(30)
		w.state.get = function(...) reads = reads + 1 return get(...) end
		reads = 0
		S.update(600)
		w.state.get = get
		return reads
	end
	local choiceReads, forcedReads = over("choice"), over("forced")
	T.truthy(choiceReads - forcedReads >= 60, choiceReads .. " / " .. forcedReads)
end)

T.test("two on the map all the same: only the recorded one counts, the other after it", function()
	local w, S = due()
	local a = S.click()
	local b = w.build()
	S.update(30)
	T.eq(w.slice().built.entity, a)
	w.remove(b)
	S.update(30)
	T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.entity, a)
	b = w.build()
	w.remove(a)
	S.update()
	T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.entity, b)
	T.eq(w.logsWith("was removed"), 1)
end)

------------------------------------------------------------------------
-- placed, removed
------------------------------------------------------------------------

T.test("placed: seen without the build event too; the vehicles are told, and their absence", function()
	local w, S = due()
	S.click({ seen = false })
	S.update(3 * 9)
	T.eq(w.slice().phase, "placed")
	T.eq(w.logsWith("the display stands: 201, loco.mdl + coach.mdl (turned)"), 1)
	T.eq(w.logsWith("did not get through"), 0)
	w, S = due()
	w.build(CON, {})
	S.update(3 * 9)
	T.eq(w.slice().phase, "placed", "it counts"); T.eq(w.logsWith("did not get through"), 1)
end)

T.test("removed: at once and paused, by the event or without; the vehicles stay the same", function()
	for _, heard in ipairs({ true, false }) do
		local w, S = due()
		local id = S.click()
		S.update(30, true)
		w.remove(id)
		if heard then
			S.event("onPostBuildProposal", { { toAdd_native = native({}), toRemove = T.mock.userdata({ id }) }, {}, {}, true })
		else
			S.update(1, true)
		end
		T.eq(w.slice().phase, "place"); T.eq(w.slice().built, nil)
		T.truthy(same(S.status().display, SHOWN))
		T.truthy(S.click(), "again")
		T.eq(w.slice().phase, "placed")
	end
end)

T.test("removed: its id something else's by now", function()
	local w, S = due()
	local id = S.click()
	S.update(30)
	w.components[id].CONSTRUCTION = { fileName = "::/depots/road/road_depot.con" }
	S.update(1)
	T.eq(w.slice().phase, "place")
end)

T.test("a display that cannot be read is not removed, and one not listed is not placed", function()
	local w, S = due()
	w.noWalk = true
	w.build()
	S.update(30)
	T.eq(w.slice().phase, "place")
	w.noWalk = nil
	S.update(30)
	T.eq(w.slice().phase, "placed")
	local get = api.engine.getComponent
	api.engine.getComponent = function(e, t) if t == "CONSTRUCTION" then error("unreadable") end return get(e, t) end
	local before = w.slice()
	S.update(700)
	T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.last, before.built.last); T.eq(#w.sent, 0)
	T.eq(w.logsWith("failed"), 0)
end)

T.test("a save: placed and place come back as they were; a broken record looks for the display", function()
	local w, S = due()
	local id = S.click()
	S.update(30)
	local before = w.slice()
	S = session(w)
	S.update(30)
	T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.entity, id); T.eq(w.slice().built.last, before.built.last)
	T.truthy(same(w.slice().given, before.given))
	for _, broken in ipairs({ "x", {}, { entity = "5" }, { entity = 0 / 0 } }) do
		local d = w.state:get()
		d.f.heritage_train.built = broken
		w.state:set(d)
		S = session(w)
		S.update(30)
		T.eq(w.slice().phase, "placed"); T.eq(w.slice().built.entity, id)
	end
	w.remove(id)
	S.update(30)
	S = session(w)
	S.update(30)
	T.eq(w.slice().phase, "place"); T.truthy(same(S.status().display, SHOWN))
end)

------------------------------------------------------------------------
-- C10, C11: the reputation
------------------------------------------------------------------------

local function recovered(w, town)
	local sum = 0
	for _, c in ipairs(w.sent) do
		if c.name == "decreaseReputation" and (town == nil or c.p.townEntity == town) then sum = sum + c.p.amount end
	end
	return sum
end

T.test("C10: 720 s bring the nearest town the missing third, over workers and a load; then the next town", function()
	local w, S = due()
	S.click()
	S.update(1800)
	S = session(w)
	S.update(1800)
	T.near(recovered(w, 70), 720 / 4320, 0.0002)
	T.eq(#w.sent, 6)
	local b = w.slice().built
	T.eq(b.sent.town, 70); T.eq(b.sent.n, 6); T.eq(b.sent.at, b.last)
	w.town = 71
	S.update(610)
	T.eq(#w.sent, 7); T.eq(w.sent[7].p.townEntity, 71)
end)

T.test("C10: removed, it stops", function()
	local w, S = due()
	local id = S.click()
	S.update(610)
	T.eq(#w.sent, 1)
	w.remove(id)
	S.update(2000)
	T.eq(#w.sent, 1)
end)

T.test("C10: no town: not asked for at every update, and what passed is given later", function()
	local w, S = due()
	S.click()
	S.update(590)
	w.town = -1
	S.update(30)
	local asked, closest = 0, api.engine.system.streetConnectorSystem.getConstructionClosestTown
	api.engine.system.streetConnectorSystem.getConstructionClosestTown = function(e) asked = asked + 1 return closest(e) end
	S.update(240)
	T.truthy(asked > 0 and asked <= 30, asked)
	T.eq(#w.sent, 0)
	w.town = 70
	S.update(30)
	T.eq(#w.sent, 1); T.truthy(w.sent[1].p.amount > 160 / 4320)
end)

T.test("C10: standing there costs no write of the state between two events", function()
	local w, S = due()
	S.click()
	S.update(30)
	local sets = w.state.sets
	S.update(500)
	T.eq(w.state.sets, sets)
end)

T.test("C11: off: nothing for the town, no refusal, and the record stays for later", function()
	local w, S = due()
	local id = S.click()
	S.update(30)
	local before = w.slice()
	local on = w.modParams
	w.modParams = { dev_tests = 2, heritage_train = 1 }
	T.eitherBuild(function()
		S = session(w)
		S.update(1500)
		T.eq(#w.sent, 0); T.truthy(same(w.slice(), before)); T.eq(#w.cons, 1)
		T.eq(S.gui("heritage_train.place_status", {}), nil); T.eq(S.gui(placing.CREATE, { proposal(), {} }), nil)
	end)
	w.modParams = on
	S = session(w)
	S.update(30)
	T.eq(w.slice().built.entity, id)
	T.truthy(recovered(w) <= 240 / 4320 + 1e-9, "the time it was off is not given back")
end)

------------------------------------------------------------------------
-- the test event and the readout
------------------------------------------------------------------------

T.test("test event: only with the test tools, only models there are; without a lead the train kept", function()
	local w = world()
	local S = session(w)
	T.eq(S.event("heritage_train.place", {}), nil); T.eq(w.logsWith("no lead given"), 1)
	T.eq(S.event("heritage_train.place", { lead = "gone.mdl" }), nil)
	T.eq(S.event("heritage_train.place", { lead = "loco.mdl", car = "gone.mdl" }), nil)
	T.eq(w.logsWith("no such model"), 2); T.eq(w.slice().phase, "watch")
	local d = w.state:get()
	d.f.heritage_train = { phase = "choice", train = { lead = "loco.mdl" }, given = { how = "sold", price = 5, display = SHOWN } }
	w.state:set(d)
	T.eq(S.event("heritage_train.place", {}), true)
	T.eq(w.slice().phase, "place"); T.truthy(same(S.status().display, SHOWN))
	w.modParams = { dev_tests = 1 }
	S = session(w)
	T.eq(S.event("heritage_train.place", SHOWN), nil)
end)

T.test("nothing chosen in the save: the lead alone, and without one the item is greyed", function()
	local w, S = due()
	local d = w.state:get()
	d.f.heritage_train = { phase = "place", train = { lead = "loco.mdl" } }
	w.state:set(d)
	T.truthy(same(S.status().display, { lead = "loco.mdl", turned = false }))
	d.f.heritage_train = { phase = "place" }
	w.state:set(d)
	T.eq(S.status().display, nil); T.eq(S.status().reason, NONE)
end)

T.test("readout: the display, its params, the last bit of reputation, the last proposal; nothing written", function()
	local readout = require(ROOT .. "readout.lua").readout
	local w, S = due()
	local r = readout()
	T.eq(r.phase, "place"); T.truthy(same(r.place.due, SHOWN)); T.eq(#r.place.displays, 0); T.eq(r.place.entity, nil)
	S.gui(placing.CREATE, { proposal({ params = {} }), {} })
	r = readout()
	T.eq(r.place.proposal.event, placing.CREATE); T.eq(r.place.proposal.vehicles, nil)
	T.eq(w.logsWith("a proposal has a display with no vehicles"), 1)
	S.gui(placing.CREATE, { proposal(), {} }); S.gui(placing.CREATE, { proposal(), {} })
	T.eq(w.logsWith("a proposal has a display with loco.mdl + coach.mdl (turned)"), 1, "said once")
	local id = S.click()
	S.update(610)
	local empty = w.build(CON, {})
	local before = w.state:get()
	r = readout()
	T.eq(r.place.entity, id); T.eq(r.place.now, "there"); T.eq(r.place.sent.n, 1); T.truthy(same(r.place.proposal.vehicles, SHOWN))
	T.eq(#r.place.displays, 2)
	T.truthy(same(r.place.displays[1], { id = id, vehicles = SHOWN, noVehicles = false, town = 70 }))
	T.eq(r.place.displays[2].id, empty); T.eq(r.place.displays[2].noVehicles, true)
	w.remove(id)
	T.eq(readout().place.now, "gone")
	T.truthy(same(w.state:get(), before))
end)
