-- aom_window: the button in the mod button area, the window's content
-- (rule tabs with their why paragraphs, values of the game, the decade
-- buttons), the era popup (its own window) opening on a new decade or a
-- decade button, and the "seen" marks across loads.
local T = ...

local f = T.feature("aom_window")
local era = T.feature("era_and_region")
local psx = T.feature("passenger_speed_xp")
local devF = T.feature("dev_tests")
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
-- the note of a chosen cargo's other candidates (tabs.UI step_alt): the
-- first, then each further one "if that is not made either"
local function altNote(first, rest, lang)
	lang = lang or "ja"
	return (tabs.UI.step_alt[lang]:gsub("{1}", function() return first end):gsub("{2}", function() return table.concat(rest, tabs.UI.step_alt_then[lang]) end))
end
local ui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/live.lua"
local eraModels = require "hummer_age_of_mobility::/features/aom_window/era_models.lua"
local eraMeta = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local psxModel = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

local EUROPE_NAMES = { nameList = "::/names/europe/europe.names", climate = "::/climates/temperate/temperate.clima" }

------------------------------------------------------------------------
-- mocks: react, builtin, the window container
------------------------------------------------------------------------

-- builtin: every widget is a table { w = <name>, <params> }
local function mockBuiltin()
	local b = {
		type = {
			Orientation = { Horizontal = "h", Vertical = "v" },
			ScrollBarPolicy = { AlwaysOff = "off" },
			ImageViewScaling = { AutoFit = "fit" },
			TabOrientation = { North = "north" },
		},
	}
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

-- react: recipes are kept by name; a "render" calls the recipe function
-- with fresh handlers; useState keeps its value across renders of the same
-- recipe (by call order), like react
local function mockReact()
	local R = { recipes = {}, plugins = {}, handlers = {}, joins = {}, states = {}, rendering = nil, n = 0 }
	local function register(name, fn)
		R.recipes[name] = fn
		return { recipe = name }
	end
	R.RegisterWrapperRecipe = function(name, _base, fn) return register(name, fn) end
	-- a plain recipe: called while its parent renders; findOldChildByLocalKey
	-- answers from R.oldChildren (the tests fill it from the last tree, as
	-- the engine keeps the old children)
	R.oldChildren = {}
	R.built = {}
	R.RegisterRecipe = function(name, fn)
		R.recipes[name] = fn
		return function(p) return fn(p) end
	end
	R.findOldChildByLocalKey = function(k) return R.oldChildren[k] end
	R.setMouseTransparent = function() end
	R.RegisterPluginRecipe = function(ext, name, fn)
		R.plugins[#R.plugins + 1] = { ext = ext, name = name }
		return register(name, fn)
	end
	R.useState = function(init)
		R.n = R.n + 1
		local key = R.rendering .. "#" .. R.n
		if R.states[key] == nil then R.states[key] = { v = init } end
		local cell = R.states[key]
		return { old = function() return cell.v end, set = function(_, x) cell.v = x end }
	end
	R.onEvent = function(name, fn)
		R.handlers[name] = R.handlers[name] or {}
		table.insert(R.handlers[name], fn)
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.unmounts = {}
	R.onUnmount = function(fn) R.unmounts[#R.unmounts + 1] = fn end
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	-- input actions by id (the last render's handler)
	R.inputActions = {}
	R.useInputAction = function(id, h) R.inputActions[id] = h end
	R.iaHandler = function(fn) return { action = fn } end
	-- renders one recipe (its handlers replace the earlier render's)
	R.render = function(name, params)
		for ev, list in pairs(R.handlers) do
			for i = #list, 1, -1 do
				if list[i].__owner == name then table.remove(list, i) end
			end
			R.handlers[ev] = list
		end
		local before = {}
		for ev, list in pairs(R.handlers) do before[ev] = #list end
		R.rendering, R.n, R.mounts = name, 0, {}
		local tree = R.recipes[name](params)
		-- tag the new handlers with their recipe
		for ev, list in pairs(R.handlers) do
			for i = (before[ev] or 0) + 1, #list do
				local fn = list[i]
				list[i] = setmetatable({ __owner = name, fn = fn }, { __call = function(self, ...) return self.fn(...) end })
			end
		end
		return tree
	end
	R.fire = function(name, p)
		local list = {}
		for _, h in ipairs(R.handlers[name] or {}) do list[#list + 1] = h end
		for _, h in ipairs(list) do h(name, p) end
	end
	R.runJoins = function()
		local list = R.joins
		R.joins = {}
		for _, fn in ipairs(list) do fn() end
	end
	return R
end

local function mockWindows()
	local W = { added = {}, removed = 0, front = 0 }
	W.api = {
		addSingletonWindow = function(recipe, params) W.added[#W.added + 1] = { recipe = recipe, params = params } end,
		moveSingletonWindowToFront = function() W.front, W.frontKey = W.front + 1, nil end,
		addWindow = function(recipe, key, params) W.added[#W.added + 1] = { recipe = recipe, key = key, params = params } end,
		moveWindowToFront = function(_, key) W.front, W.frontKey = W.front + 1, key end,
		removeAllWindows = function() W.removed = W.removed + 1 end,
	}
	return W
end

-- A game with era_and_region, passenger_speed_xp and aom_window, the GUI
-- script wired to the react mock: fireReactEvent -> R.fire,
-- fireGuiScriptEvent -> guiHandleEvent. w.appTime is the GUI clock.
-- the GUI clock only moves on, across tests too: gui.update keeps its last
-- look per Lua state (the feature file stays loaded in this file)
local clock = 100

-- opts.fresh: a save that has not had the welcome page yet (a new game);
-- otherwise the welcome is already seen, so the decades come at once.
-- The development test tools (dev_tests) are on, as the test events and the
-- fold lines were before the switch; opts.devOff: off (the default setting).
local function game(y, extra, opts)
	local w = T.mock.world()
	if not (opts and opts.devOff) then w.modParams = { dev_tests = 2 } end
	-- a load: a new GUI Lua state (the switch's last TICK and its one
	-- report line start afresh)
	devTests._reset()
	if not (opts and opts.fresh) then
		w.state.data = { f = { aom_window = { welcome = "seen" } }, v = { aom_window = 1 } }
	end
	w.year = y
	w.configDict = EUROPE_NAMES
	clock = clock + 1000
	w.appTime = clock
	-- the game time moves on across tests too: aom_window's game script
	-- keeps its last look per Lua state, like gui.update
	w.gameTime = clock * 1000
	-- the player's language: Japanese
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	w.reactEvents = {}
	logic.resetCache()
	live.resetCache()
	eraModels.reset()
	local features = { era, psx, f, devF }
	for _, x in ipairs(extra or {}) do features[#features + 1] = x end
	w.features = features
	w.script = function() return T.gameScript(features, w) end
	w.gui = w.script()
	api.util.getApplicationTime = function() return w.appTime end
	api.gui = {
		fireReactEvent = function(name, p) w.reactEvents[#w.reactEvents + 1] = { name = name, p = p } end,
		fireGuiScriptEvent = function(id, name, p) return w.gui.guiHandleEvent(nil, w.state, w.guiState, "", id, name, p) end,
	}
	w.R = mockReact()
	w.B = mockBuiltin()
	w.W = mockWindows()
	w.modules["/gui/main/react.lua"] = w.R
	w.modules["/gui/main/builtin.lua"] = w.B
	w.modules["/gui/main/main_mod_button_area.tl"] = { MainModButtonAreaExtension = "MMBA" }
	w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() return w.W.api end }
	-- one game script update in a new worker, past era_and_region's window
	w.tick = function()
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		w.script().update(nil, w.state, 1)
	end
	-- one GUI frame a few seconds later; the react events it fired go to the mock
	w.frame = function()
		w.appTime = w.appTime + 3
		clock = w.appTime
		local from = #w.reactEvents + 1
		w.gui.guiUpdate(nil, w.state, w.guiState)
		for i = from, #w.reactEvents do w.R.fire(w.reactEvents[i].name, w.reactEvents[i].p) end
		local fired = {}
		for i = from, #w.reactEvents do fired[w.reactEvents[i].name] = (fired[w.reactEvents[i].name] or 0) + 1 end
		return fired
	end
	w.ui = function()
		local s = T.mock.useFn("hummer_age_of_mobility::/features/aom_window/window.script@_testing")
		return s
	end
	return w
end

local function slice(w, id)
	return w.state.data and w.state.data.f[id]
end

local function seenCommands(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.kind == "event" and c.name == view.EV_SEEN then out[#out + 1] = c end
	end
	return out
end

-- a small tr: fallback tables only
local function tr(_, _, fallback, lang) return type(fallback) == "table" and (fallback[lang or "ja"] or fallback.en) or tostring(fallback) end

local function input(extra)
	local i = {
		lang = "ja",
		tr = function(id, key, fb) return tr(id, key, fb, "ja") end,
		isOn = function(id)
			if id == "aom_window" or id == "era_and_region" or id == "passenger_speed_xp" then return true end
			if id == "rank_fare_off" then return false end
			return nil
		end,
		featureName = function(id) return { ja = "名前:" .. id, en = "name:" .. id } end,
		year = 1923,
		models = { speed = psxModel },
		texts = texts, region = region,
	}
	for k, v in pairs(extra or {}) do i[k] = v end
	return i
end

local function tabByKey(snap, key)
	for _, t in ipairs(snap.tabs) do
		if t.key == key then return t end
	end
	return nil
end

local function blocks(tab, kind)
	local out = {}
	for _, b in ipairs(tab and tab.blocks or {}) do
		if b.kind == kind then out[#out + 1] = b end
	end
	return out
end

-- every block's text of a tab in one string, without line breaks
local function tabText(tab)
	local t = {}
	for _, b in ipairs(tab and tab.blocks or {}) do
		if b.text then t[#t + 1] = b.text end
		if b.kind == "values" then for _, r in ipairs(b.rows) do t[#t + 1] = r[1] .. " " .. r[2] end end
		if b.kind == "table" then for _, r in ipairs(b.rows) do t[#t + 1] = table.concat(r, " ") end end
	end
	return (table.concat(t, "\n"):gsub("\n", ""))
end

-- the growth tab's town table (values_view.lua towns)
local function townTable(tab)
	return blocks(tab, "towns")[1]
end

-- the rule rows of a tab about feature id, in order
local function ruleRows(tab, id)
	local out = {}
	for _, b in ipairs(tab and tab.blocks or {}) do
		if b.kind == "rule" then
			for _, n in ipairs(b.needs or {}) do if n == id then out[#out + 1] = b break end end
		end
	end
	return out
end

-- the rule rows of a feature as one string, without white space
local function ruleText(tab, id)
	local t = {}
	for _, r in ipairs(ruleRows(tab, id)) do t[#t + 1] = r.text end
	return (table.concat(t, "|"):gsub("%s", ""))
end

-- every TextView text in a widget tree, in order
local function texts_of(tree, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == "TextView" then out[#out + 1] = tree.text end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then
			if v.w then texts_of(v, out) else for _, x in ipairs(v) do texts_of(x, out) end end
			if v.content then texts_of(v.content, out) end
		end
	end
	return out
end

-- whether a widget's meta.class lists cls ("a, b" lists two)
local function hasClass(t, cls)
	local c = type(t) == "table" and t.meta and t.meta.class
	if type(c) ~= "string" then return false end
	for x in c:gmatch("[^,%s]+") do if x == cls then return true end end
	return false
end

local function findWidget(t, name)
	if type(t) ~= "table" then return nil end
	if t.w == name then return t end
	for k, v in pairs(t) do
		if k ~= "type" and type(v) == "table" then
			local f = findWidget(v, name)
			if f then return f end
		end
	end
	return nil
end

-- every widget of a tree with its name
local function eachWidget(t, fn, seen)
	seen = seen or {}
	if type(t) ~= "table" or seen[t] then return end
	seen[t] = true
	if t.w then fn(t) end
	for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then eachWidget(v, fn, seen) end end
end

-- the classes of a widget's meta.class
local function classesOf(t)
	local out = {}
	local c = t.meta and t.meta.class
	if type(c) == "string" then for x in c:gmatch("[^,%s]+") do out[#out + 1] = x end end
	return out
end

local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"

-- The window as builtin.Window gets it (ui.lua M.content): its content
-- is a column of the tab row (the AoM tag and the tabs) and the page box
-- (the scroll area in it, and the welcome's footer). winOf wraps it as a
-- Window table, as the window's render gives it.
local function winOf(b, snap, sel, cb)
	return { w = "Window", content = ui.content(b, snap, sel, cb) }
end
local function winHeader(tree) return tree.content.children[1] end
local function winPageBox(tree) return tree.content.children[2] end
-- (the header holds the tabs only: the AoM tag is the About tab's indicator)
local function winTabs(tree) return winHeader(tree).layout.children[1] end
-- the page box's inside: the scroll area, or the welcome's column of the
-- scroll area and the footer
local function winInner(tree) return winPageBox(tree).layout.children[1] end
local function winScroll(tree)
	local k = winInner(tree)
	if k and k.w == "ScrollArea" then return k end
	if k and k.w == "BoxLayout" and k.children[1] and k.children[1].w == "ScrollArea" then return k.children[1] end
	return nil
end
-- the footer row under the scroll area, nil without one
local function winFooter(tree)
	local k = winInner(tree)
	if k and k.w == "BoxLayout" then
		local f = k.children[2]
		if f and f.meta and f.meta.class == "aom-footer" then return f end
	end
	return nil
end

-- the popup's parts (ui.lua eraPopup): the scroll area, then the row of
-- the one button
-- the popup: its heading (fixed, above the scroll area), the scroll
-- area, the button's row
-- (inside the opaque sepia ground, with a gold line before the button row:
-- 05's review, 2026-11-17)
local function popParts(tree) return tree.layout.children end
local function popHead(tree) return popParts(tree)[1] end
local function popScroll(tree) return popParts(tree)[2] end
local function popButton(tree)
	for _, c in ipairs(popParts(tree)[4].layout.children) do
		if c.w == "Button" then return c end
	end
	return nil
end

-- the buttons in the window's footer (ui.lua M.footer): none is a close
-- button any more, the title bar's x closes the window
local function footerButtons(tree)
	local out = {}
	-- (a rule tab has no footer row: ui.lua M.content)
	local foot = winFooter(tree)
	for _, k in ipairs(foot and foot.layout.children or {}) do if k.w == "Button" then out[#out + 1] = k end end
	return out
end

local function hasText(tree, needle)
	for _, s in ipairs(texts_of(tree)) do
		if tostring(s):find(needle, 1, true) then return true end
	end
	return false
end

------------------------------------------------------------------------
-- registration
------------------------------------------------------------------------

T.test("feature: loads, on by default, its strings are valid", function()
	T.eq(f.defaultEnabled, true)
	T.eq(T.options({ f }, {}).aom_window.enabled, true)
	T.truthy(f.strings.tab_speed and f.strings.tab_era and f.strings.window_title)
	T.truthy(f.strings.tab_growth_r1_cond and f.strings.tab_growth_r1_res, "rule rows: condition and result")
	-- the core reads them as strings.json keys
	T.eq(#T.registry.validate(f, "aom_window"), 0)
end)

T.test("button: a plugin of the mod button area, the res file names the exported recipe", function()
	local env = setmetatable({}, { __index = _G })
	local chunk = assert(loadfile(T.root .. "/content/features/aom_window/button.res.lua", "t", env))
	chunk()
	local d = env.data()
	T.eq(d.type, "react-plugin ::MainModButtonAreaExtension")
	T.eq(d.data.filePath, "hummer_age_of_mobility::/features/aom_window/window.script@AoM_Button")
	-- after UI Overhaul's catchment buttons (50 people, 51 cargo), before
	-- Dashboard Export's (60), tied with none of them
	T.eq(d.data.order, 55)
	for _, taken in ipairs({ 0, 20, 40, 50, 51, 60, 100 }) do T.truthy(d.data.order ~= taken, "not tied with " .. taken) end
	local w = game(1900)
	local exported = T.mock.useFn(d.data.filePath)
	T.truthy(exported and exported.recipe == "AoM_Button")
	T.eq(#w.R.plugins, 1)
	T.eq(w.R.plugins[1].ext, "MMBA", "on MainModButtonAreaExtension")
	T.eq(w.R.plugins[1].name, "AoM_Button")
end)

T.test("button: hidden until the first TICK of the GUI script, then a toggle that opens the window", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	local tree = w.R.render("AoM_Button")
	T.eq(#tree.children, 0, "nothing before the feature has spoken")
	local fired = w.frame()
	T.eq(fired[view.EV_TICK], 1)
	tree = w.R.render("AoM_Button")
	local btn = tree.children[1]
	T.eq(btn.w, "ToggleButton")
	T.eq(btn.value, 0)
	btn.onValueChange(1)
	T.eq(#w.W.added, 1, "window added")
	T.eq(w.W.added[1].recipe.recipe, "AoM_Window")
	T.eq(t.state().open, true)
	tree = w.R.render("AoM_Button")
	T.eq(tree.children[1].value, 1, "pressed while open")
	tree.children[1].onValueChange(0)
	T.eq(w.W.removed, 1)
	T.eq(t.state().open, false)
end)

T.test("button: feature off: no TICK, no button, a read gets nothing", function()
	local w = game(1900)
	w.modParams = { aom_window = 1 }
	w.gui = w.script()
	local t = w.ui()
	t.reset()
	local fired = w.frame()
	T.eq(fired[view.EV_TICK], nil)
	T.eq(#w.R.render("AoM_Button").children, 0)
	T.eq(t.read(), nil)
end)

------------------------------------------------------------------------
-- view: pieces
------------------------------------------------------------------------

T.test("wrap: words, Japanese, line breaks kept, nil", function()
	local s = view.wrap("aaa bbb ccc ddd", 8)
	T.eq(s, "aaa bbb\nccc ddd")
	local ja = view.wrap("あいうえおかきくけこ", 8)
	T.eq(ja, "あいうえ\nおかきく\nけこ", "4 full-width characters a line at width 8")
	T.eq(view.wrap("a\nb", 10), "a\nb")
	T.eq(view.wrap(nil), "")
	T.eq(view.wrap("", 5), "")
	-- a word longer than the line is cut
	T.eq(view.wrap("abcdefghij", 4), "abcd\nefgh\nij")
	-- without a width: unbroken (the game wraps the window's text)
	local long = string.rep("市内の期待速度は 一般道の車の速さです。", 5)
	T.eq(view.wrap(long), long)
	T.eq(view.text(long), long)
	T.eq(view.text(nil), "")
	T.eq(view.text(12), "12")
end)

T.test("showDue: the pending decade unless the save or this session has shown it", function()
	T.eq(view.showDue(nil, nil, nil), nil)
	T.eq(view.showDue({}, nil, nil), nil)
	T.eq(view.showDue({ decade = 1910 }, nil, nil), 1910)
	T.eq(view.showDue({ decade = 1910 }, 1910, nil), nil, "seen in the save")
	T.eq(view.showDue({ decade = 1910 }, nil, 1910), nil, "shown in this session")
	T.eq(view.showDue({ decade = 1920 }, 1910, 1910), 1920)
	T.eq(view.showDue({ decade = "x" }, nil, nil), nil)
end)

T.test("decades: from the first written decade (1900s) to this year's, whatever the save began in", function()
	local function list(y)
		return table.concat(view.decades(y, texts, region), ",")
	end
	-- a game begun in 1950 gets the six buttons of 1900s to 1950s (the
	-- past is read again too, D-20261127-15); 1900 is the same as before
	T.eq(list(1950), "1900,1910,1920,1930,1940,1950")
	T.eq(list(1934), "1900,1910,1920,1930")
	T.eq(list(1900), "1900")
	T.eq(list(1903), "1900")
	-- the year nil: none; a year past the written range: nothing after 2030
	T.eq(list(nil), "", "no year: none")
	T.eq(list(2070), "1900,1910,1920,1930,1940,1950,1960,1970,1980,1990,2000,2010,2020,2030", "nothing after the last written decade")
	T.eq(list(1700), "", "a year before the first written decade: nothing")
end)

T.test("snapshot: a game begun in 1950 gets the six decade buttons, 1900s to 1950s", function()
	local s = { region = "europe", setting = "auto", recordedYear = 1950 }
	local snap = view.snapshot(input({ isOn = function() return true end, era = s, year = 1950 }))
	T.eq(#snap.eras, 6, "1900s to 1950s (a record-cut list gave 1)")
	T.eq(snap.eras[1].decade, 1900); T.eq(snap.eras[6].decade, 1950)
end)

T.test("popup: a past decade of a game begun in 1950 opens without the seen mark or the inflation line", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local e = { region = "europe", setting = "auto", recordedYear = 1950 }
	local pop = view.popup(input({
		isOn = function(id)
			if id == "price_index" then return true end
			return id == "era_and_region" or id == "aom_window" or id == "passenger_speed_xp"
		end,
		era = e, year = 1951, decade = 1900, pending = 1950, inflation = P.rates(5),
	}))
	T.truthy(pop ~= nil, "opens")
	T.eq(pop.decade, 1900)
	T.eq(pop.pending, nil, "pending is 1950: a past decade gets no seen mark")
	local all, game = {}, nil
	for _, sec in ipairs(pop.sections) do
		for _, l in ipairs(sec.lines) do all[#all + 1] = l end
		if sec.label == "ゲームシステムの変化" then game = sec end
	end
	T.eq(table.concat(all, "\n"):find("賃金は年", 1, true), nil, "no inflation line (first introduction only)")
	T.truthy(game and #game.lines > 0, "game changes not empty")
end)

T.test("entry: the old layout gives the body only; the new one every part; no picture without a path", function()
	-- texts.lua has the full layout now: the one-text layout is put in by hand
	local saved = texts.decades.europe[1910]
	texts.decades.europe[1910] = { ja = "第一次世界大戦で、鉄道は兵と物資を運ぶ要となった。", en = "In the First World War railways carry troops." }
	local e = view.entry(1910, { region = "europe" }, "ja", function(_, _, fb) return tr(nil, nil, fb, "ja") end, texts, region)
	T.eq(e.decade, 1910)
	T.eq(e.heading, "1910年代（欧州）")
	T.truthy(e.body:find("第一次世界大戦", 1, true))
	T.eq(e.title, nil); T.eq(e.button, nil); T.eq(e.image, nil); T.eq(#e.vehicles, 0)
	-- the draft's layout
	texts.decades.europe[1910] = {
		title = { ja = "大戦", en = "The war" },
		impacts = { vehicles = { ja = { "新: 蒸気機関車" }, en = { "New: steam" } }, systems = { ja = {}, en = {} } },
		background = { ja = "本文です。", en = "Body." },
		button = { ja = "前へ！", en = "Onwards!" },
		sources = { { title = "Source A", url = "https://example.org" } },
	}
	local r = view.entry(1910, { region = "europe" }, "en", function(_, _, fb) return tr(nil, nil, fb, "en") end, texts, region)
	T.eq(r.title, "The war"); T.eq(r.body, "Body."); T.eq(r.button, "Onwards!")
	T.eq(#r.vehicles, 1); T.truthy(r.vehicles[1].text:find("New: steam", 1, true))
	T.eq(#r.ended, 0, "no sale end")
	T.eq(#r.systems, 0, "an empty list adds nothing")
	T.eq(r.sources[1], "Source A")
	T.eq(r.image, nil)
	texts.decades.europe[1910].image = "hummer_age_of_mobility::/gui/era/1910.tga"
	T.eq(view.entry(1910, { region = "europe" }, "en", function(_, _, fb) return tr(nil, nil, fb, "en") end, texts, region).image,
		"hummer_age_of_mobility::/gui/era/1910.tga")
	texts.decades.europe[1910] = saved
	-- Japan has its own texts; a decade it lacks borrows Europe's, marked
	local own = view.entry(1960, { region = "japan" }, "ja", function(_, _, fb) return tr(nil, nil, fb, "ja") end, texts, region)
	T.eq(own.borrowed, nil)
	local saved = texts.decades.japan[1960]
	texts.decades.japan[1960] = nil
	local ok, j = pcall(view.entry, 1960, { region = "japan" }, "ja", function(_, _, fb) return tr(nil, nil, fb, "ja") end, texts, region)
	texts.decades.japan[1960] = saved -- put back even when entry failed
	T.truthy(ok, tostring(j))
	T.truthy(j.borrowed and j.borrowed:find("日本", 1, true))
	-- no slice: Europe, and a decade that is not a number gives nothing
	T.truthy(view.entry(1900, nil, "en", function(_, _, fb) return tr(nil, nil, fb, "en") end, texts, region))
	T.eq(view.entry(nil, nil, "en", function(_, _, fb) return tr(nil, nil, fb, "en") end, texts, region), nil)
end)

------------------------------------------------------------------------
-- view: the snapshot
------------------------------------------------------------------------

T.test("snapshot: tabs in order, only those with a feature in the index, each feature with its state", function()
	local snap = view.snapshot(input())
	local keys = {}
	for _, t in ipairs(snap.tabs) do keys[#keys + 1] = t.key end
	-- index here: era_and_region, passenger_speed_xp, rank_fare_off (off);
	-- the statistics tab (with the window) after economy (D-20261215-11)
	T.eq(table.concat(keys, ","), "intro,speed,growth,economy,stats,era")
	local econ = tabByKey(snap, "economy")
	local fl = blocks(econ, "feature")
	T.eq(#fl, 1)
	T.eq(fl[1].on, false); T.eq(fl[1].state, "オフ"); T.eq(fl[1].name, "名前:rank_fare_off")
	local growth = tabByKey(snap, "growth")
	T.eq(#blocks(growth, "feature"), 1, "only passenger_speed_xp of the growth features is in the index")
	T.eq(blocks(growth, "feature")[1].state, "オン")
	-- everything in the index: all five tabs, in the decided order
	local all = view.snapshot(input({ isOn = function() return true end }))
	keys = {}
	for _, t in ipairs(all.tabs) do keys[#keys + 1] = t.key end
	T.eq(table.concat(keys, ","), "intro,speed,pollution,growth,economy,stats,era")
	-- nothing in the index: no tabs, no eras
	local none = view.snapshot(input({ isOn = function() return nil end }))
	T.eq(#none.tabs, 0); T.eq(#none.eras, 0)
end)

-- ship_rework belongs to the economy tab: without it in the tab's feature
-- list, the tab (and its "Ships and ports" paragraph E-B8) was missing when
-- the ship rework was the only economy feature in the index, and the tab's
-- feature list never showed its state
T.test("snapshot: the economy tab lists ship_rework, and shows with its ships paragraph when it is the only economy feature", function()
	local only = view.snapshot(input({ isOn = function(id) if id == "ship_rework" then return true end return nil end }))
	local econ = tabByKey(only, "economy")
	T.truthy(econ, "the economy tab with ship_rework alone")
	local fl = blocks(econ, "feature")
	T.eq(#fl, 1); T.eq(fl[1].id, "ship_rework"); T.eq(fl[1].on, true)
	local subs, whyText = {}, {}
	for _, b in ipairs(blocks(econ, "sub")) do subs[#subs + 1] = b.text end
	for _, b in ipairs(blocks(econ, "why")) do whyText[#whyText + 1] = b.text end
	T.eq(table.concat(subs, "|"), "船と港")
	T.eq(#whyText, 1)
	T.truthy(table.concat(whyText):find("コンテナヤード", 1, true), "E-B8 is the paragraph")
	-- off but in the index: still listed, as off, with its paragraph
	local off = tabByKey(view.snapshot(input({ isOn = function(id) if id == "ship_rework" then return false end return nil end })), "economy")
	T.eq(blocks(off, "feature")[1].state, "オフ")
	T.eq(#blocks(off, "why"), 1)
	-- with everything on, it comes last in the tab's feature list
	local all = blocks(tabByKey(view.snapshot(input({ isOn = function() return true end })), "economy"), "feature")
	T.eq(all[#all].id, "ship_rework")
	-- not in the index: not listed
	local none = blocks(tabByKey(view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" then return true end return nil end })), "economy"), "feature")
	T.eq(#none, 1); T.eq(none[1].id, "rank_fare_off")
end)

T.test("snapshot: speed tab fills the tuning into its text and shows this year's expected speeds", function()
	local snap = view.snapshot(input({ year = 1950 }))
	local sp = tabByKey(snap, "speed")
	local all = {}
	for _, b in ipairs(sp.blocks) do all[#all + 1] = b.text or "" end
	-- look across any line breaks
	local s = table.concat(all, "\n"):gsub("\n", "")
	T.truthy(s:find("5分", 1, true), "transfer penalty in minutes")
	T.truthy(s:find("12か月", 1, true) and s:find("期待速度の2倍の速さで、最大の×1.5になります", 1, true), s)
	-- the table's value with its decimal (1950 Europe: 3.8 / 7.9), not a
	-- whole km/h that hides the decade's step
	-- between towns only (D-20261126-04)
	T.truthy(s:find("今年の期待速度（市外）: 7.9 km/h", 1, true), s)
	T.eq(s:find("3.8 km/h", 1, true), nil, "no in-town value")
	T.eq(#blocks(sp, "table"), 1, "only the expected speed table")
	T.eq(blocks(sp, "table")[1].header[1], "年代")
	-- the region of the save: North America's 1950 (between towns 9.9)
	local na = view.snapshot(input({ year = 1950, era = { region = "north_america", setting = "auto", recordedYear = 1900 } }))
	local t = {}
	for _, b in ipairs(tabByKey(na, "speed").blocks) do t[#t + 1] = b.text or "" end
	T.truthy(table.concat(t, "\n"):find("今年の期待速度（市外）: 9.9 km/h", 1, true))
	-- no year: no expected line, the heading without a year
	local noYear = input()
	noYear.year = nil
	local ny = view.snapshot(noYear)
	T.eq(#ny.eras, 0, "no year: no decades")
	T.eq(ny.now, "今のゲームでの値")
end)

-- D-20261225-04: the towns stand in one table, the growth tab's
T.test("snapshot: no town table on the speed and pollution tabs, one on growth", function()
	local snap = view.snapshot(input({ isOn = function() return true end, psx = { hist = { ["1"] = { o = { { 40, 80 } } } } },
		towns = { { id = 1, name = "Aberg", level = 12, ratings = { pollution = 0.8, noise = 0.4 } } } }))
	for _, key in ipairs({ "speed", "pollution" }) do
		T.eq(tabText(tabByKey(snap, key)):find("Aberg", 1, true), nil, key)
		T.eq(#blocks(tabByKey(snap, key), "towns"), 0, key)
	end
	local tb = townTable(tabByKey(snap, "growth"))
	T.eq(tb.rows[1].town, "Aberg")
	T.eq(tb.rows[1].low.tip, "騒音 40%", "fallback rating name")
	T.eq(tb.rows[1].speed, "200%")
	-- the ratings' names from base when it has them
	snap = view.snapshot(input({ isOn = function() return true end, ratingName = function(r) return "R:" .. r.key end,
		towns = { { id = 1, name = "A", ratings = { noise = 0.4 } } } }))
	T.eq(townTable(tabByKey(snap, "growth")).rows[1].low.tip, "R:noise 40%")
end)

T.test("snapshot: era tab: era tables with this year's row marked, the region and how it was decided, the decades", function()
	local s = { region = "north_america", setting = "auto", recordedYear = 1903 }
	local snap = view.snapshot(input({ isOn = function() return true end, era = s, year = 1955,
		models = { speed = psxModel } }))
	local et = tabByKey(snap, "era")
	local all = tabText(et)
	-- the expected speeds are the speed tab's one table: none here, only
	-- the table of what the cultural region changes
	T.eq(all:find("期待速度 市内", 1, true), nil, all)
	T.eq(all:find("→ 19", 1, true), nil, all)
	T.eq(#blocks(et, "table"), 1)
	T.eq(blocks(et, "table")[1].header[1], "変わるもの")
	for _, b in ipairs(blocks(et, "h")) do T.eq(b.text:find("期待速度", 1, true), nil, b.text) end
	-- nor told among the rules: the table under them has both (D-20261225-06)
	local rules = blocks(et, "rule")
	T.eq(#rules, 2)
	T.eq(rules[1].cond, "文化圏"); T.eq(rules[2].cond, "時代紹介")
	-- the buildings' pollution follows their level, not the era: not here
	T.eq(all:find("工業の建物", 1, true), nil, all)
	T.eq(all:find("ゴミ", 1, true), nil, all)
	-- name | value rows (the UI review B8)
	local vb = blocks(et, "values")[1]
	T.eq(vb.rows[1][1], "文化圏"); T.eq(vb.rows[1][2], "北米")
	T.eq(vb.rows[2][1], "決まり方")
	T.truthy(vb.rows[2][2]:find("自動", 1, true) and vb.rows[2][2]:find("1903", 1, true))
	T.eq(#blocks(et, "eras"), 1)
	T.eq(#snap.eras, 6, "1900s to 1950s")
	T.eq(snap.eras[1].decade, 1900); T.eq(snap.eras[6].label, "1950年代")
	-- the introductions themselves are the popup's, not the tab's
	T.eq(snap.era, nil); T.eq(snap.decade, nil)
	T.truthy(snap.erasHint:find("年代のボタン", 1, true))
	-- a switch under way: a mid-game change is not supported, so its words
	-- are gone (N9, D-20261126-16)
	T.eq(tabs.UI.region_moving, nil); T.eq(tabs.UI.region_moving_name, nil)
	-- a switch under way: no "Moving" row (a region changed mid-game is
	-- not supported, D-20261126-16, D-20261126-23); the region and how it
	-- was decided as always
	local moving = view.snapshot(input({ era = { region = "japan", from = "europe", switchYear = 1950, setting = "japan", recordedYear = 1900 }, year = 1952 }))
	local mv = blocks(tabByKey(moving, "era"), "values")[1].rows
	T.eq(#mv, 2)
	T.eq(mv[1][1], "文化圏"); T.eq(mv[1][2], "日本")
	T.eq(mv[2][1], "決まり方"); T.truthy(mv[2][2]:find("設定で選択", 1, true))
	for _, r in ipairs(mv) do
		T.eq(r[1]:find("移行中", 1, true), nil); T.eq(r[2]:find("欧州から日本へ", 1, true), nil, r[2])
	end
	local mvEn = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end,
		era = { region = "japan", from = "europe", switchYear = 1950, setting = "japan", recordedYear = 1900 }, year = 1952 }))
	T.eq(#blocks(tabByKey(mvEn, "era"), "values")[1].rows, 2, "English too")
	-- no record yet
	local none = view.snapshot(input())
	local n = {}
	for _, r in ipairs(blocks(tabByKey(none, "era"), "values")[1].rows) do n[#n + 1] = r[2] end
	T.truthy(table.concat(n, "\n"):find("まだ決まっていません", 1, true))
end)

------------------------------------------------------------------------
-- ui: the tree
------------------------------------------------------------------------

T.test("ui: tab buttons, the selected tab's text, decade buttons that call back, no introduction in the tab", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input({ era = { region = "europe", setting = "auto", recordedYear = 1900 }, year = 1972 }))
	local clicks = {}
	local cb = { onTab = function(k) clicks.tab = k end, onDecade = function(d) clicks.decade = d end, onClose = function() clicks.close = true end }
	local tree = winOf(b, snap, { tab = "speed" }, cb)
	T.eq(#footerButtons(tree), 0, "no Close button: the title bar's x closes")
	-- base's TabWidget along the top (UI guideline 13.1), one child a tab
	local tabsGroup = winTabs(tree)
	T.eq(tabsGroup.w, "TabWidget")
	T.eq(tabsGroup.orientation, "north", "along the top, as all of base's large windows")
	T.eq(tabsGroup.deselectAllowed, false)
	-- the About tab (the AoM tag) first, then snap.tabs in their order
	T.eq(#tabsGroup.tabs, #snap.tabs + 1)
	T.eq(tabsGroup.tabs[1].value, "about")
	T.eq(tabsGroup.value, "speed", "the selected tab's key")
	T.eq(tabsGroup.tabs[2].value, "intro")
	T.eq(tabsGroup.tabs[3].value, "speed", "after the welcome tab")
	T.eq(tabsGroup.tabs[3].indicator.text, snap.tabs[2].title)
	T.truthy(hasClass(tabsGroup.tabs[3].indicator, "font-scale-tab-widget-indicator"), "base's tab font")
	-- only the selected tab is built; the others wait with an empty page,
	-- every item the same kind of node (the game crashed on a swap)
	-- in the window's header the tabs only (no-content): every item an
	-- empty Component, the page in the window's content
	T.truthy(hasClass(tabsGroup, "no-content"))
	for i = 1, 3 do
		T.eq(tabsGroup.tabs[i].item.w, "Component")
		T.eq(#tabsGroup.tabs[i].item.layout.children, 0)
	end
	T.eq(winScroll(tree).w, "ScrollArea")
	T.eq(findWidget(tabsGroup.tabs[2].item, "TextView"), nil, "nothing in a tab not shown")
	tabsGroup.onValueChange("era")
	T.eq(clicks.tab, "era")
	-- the value of the tab shown (handed back on a redraw) does not call back
	clicks.tab = nil
	tabsGroup.onValueChange("speed")
	T.eq(clicks.tab, nil, "no loop on the shown tab")
	tabsGroup.onValueChange(nil)
	T.eq(clicks.tab, nil)
	T.truthy(hasText(tree, "乗り換えは1回ごとに5分を加算するので、直通のほうが速い扱いになります"), "speed tab text")
	tree = winOf(b, snap, { tab = "era" }, cb)
	T.eq(#footerButtons(tree), 0, "the era tab has no Close button either")
	-- decade buttons: 1900s to 1970s, seven a row
	local function decadeButtons(t)
		local buttons, rows = {}, 0
		for _, c in ipairs(winScroll(t).content.layout.children) do
			if c.w == "BoxLayout" and c.children[1] and c.children[1].w == "Button" then
				rows = rows + 1
				for _, x in ipairs(c.children) do buttons[#buttons + 1] = x end
			end
		end
		return buttons, rows
	end
	local buttons, rows = decadeButtons(tree)
	T.eq(#buttons, 8)
	T.eq(rows, 2, "7 + 1")
	-- played on to 2071: the 14 decades 1900s-2030s, two full rows, no 2040s
	local late = view.snapshot(input({ era = { region = "europe", setting = "auto", recordedYear = 1900 }, year = 2071 }))
	local lb, lr = decadeButtons(winOf(b, late, { tab = "era" }, cb))
	T.eq(#lb, 14); T.eq(lr, 2, "7 + 7")
	T.eq(lb[14].content.text, "2030年代")
	T.eq(buttons[1].content.text, "1900年代")
	buttons[3].onClick()
	T.eq(clicks.decade, 1920)
	-- the tab holds no introduction: no heading of a decade, no title, no image
	T.eq(hasText(tree, "1900年代（欧州）"), false)
	T.eq(hasText(tree, "蒸気の乗合自動車、パリへ"), false)
	-- no decades yet: a line instead
	local none = view.snapshot(input({ texts = false }))
	T.truthy(hasText(winOf(b, none, { tab = "era" }, cb), none.erasNone))
	-- no snapshot yet / unknown tab
	local wait = winOf(b, nil, {}, cb)
	T.truthy(hasText(wait, "…"))
	T.eq(winTabs(winOf(b, snap, { tab = "nope" }, cb)).value, snap.tabs[1].key)
end)

------------------------------------------------------------------------
-- the era popup
------------------------------------------------------------------------

-- a source's title stays in its own language, and Lato has no Japanese: the
-- Russian window drew it as boxed "?" (seen in the game, 2026-12-24)
T.test("popup: the sources in the font for every script where the language's own lacks Japanese, their titles as they are", function()
	local L = dofile(T.root .. "/tools/locale.lua")
	local fonts = dofile(T.root .. "/tools/font_charsets.lua")
	local LATO = { en = true, de = true, es = true, fr = true, it = true, nl = true, pl = true, pt_BR = true, ru = true }
	local titles = {}
	for _, s in ipairs(texts.decadeText("japan", 1970).sources) do titles[#titles + 1] = s.title end
	T.truthy(#L.missingGlyphs(table.concat(titles), "ru", fonts) > 0, "data: Japanese in the titles")
	for _, lang in ipairs({ "en", "de", "es", "fr", "it", "nl", "pl", "pt_BR", "ru", "ja", "ko", "zh_CN", "zh_TW" }) do
		local pop = view.popup(input({ era = { region = "japan" }, decade = 1970, lang = lang,
			tr = function(id, key, fb) return tr(id, key, fb, lang) end }))
		local shown = {}
		eachWidget(ui.eraPopup(mockBuiltin(), pop, {}), function(t)
			if t.w ~= "TextView" then return end
			if classesOf(t)[1] == "aom-era-small" then
				shown[#shown + 1] = t.text
				-- (nil, not false, in ja, ko and zh: the window as it was)
				T.eq(t.useUnicodeCompatibilityFont, LATO[lang], lang .. ": " .. t.text)
			else
				T.eq(t.useUnicodeCompatibilityFont, nil, lang .. ": the translated texts keep the usual font: " .. t.text)
			end
		end)
		T.eq(table.concat(shown, "\n"), table.concat(titles, "\n"), lang .. ": the titles as written")
	end
end)


T.test("popup: heading with the title, background, new vehicles, sale ends, game changes, sources, the flavour button", function()
	local e = { region = "europe", setting = "auto", recordedYear = 1900 }
	-- the GUI script's models before the game's could be checked (era_models
	-- current: the meta with no look): every vehicle shown, the sale ends
	-- split by name
	local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	local pop = view.popup(input({ era = e, year = 1905, decade = 1900, vehicleModels = { meta = META } }))
	T.eq(pop.decade, 1900)
	T.eq(pop.title, "時代紹介")
	T.eq(pop.heading, "1900年代（欧州）　蒸気の乗合自動車、パリへ")
	local labels = {}
	for _, sec in ipairs(pop.sections) do labels[#labels + 1] = sec.label end
	-- the UI design's order: the background under the heading, the two
	-- vehicle lists, the game changes
	T.eq(table.concat(labels, ","), "時代背景,新しく登場する車両,販売終了する車両,ゲームシステムの変化")
	for _, sec in ipairs(pop.sections) do T.truthy(#sec.lines > 0, sec.label) end
	-- the vehicle lists: rows with their kind, no bullet; the count beside the title
	local new, ended = pop.sections[2], pop.sections[3]
	T.eq(new.key, "vehicles"); T.eq(ended.key, "ended")
	T.eq(new.count, #new.rows .. " 件")
	T.eq(ended.count, #ended.rows .. " 件")
	for _, sec in ipairs({ new, ended }) do
		for i, r in ipairs(sec.rows) do
			T.eq(r.text:find("^・"), nil, "no bullet: " .. r.text)
			T.eq(sec.lines[i], r.text, "lines: the rows' texts")
			T.truthy(r.kind, "a kind: " .. r.text)
			T.truthy(r.kindLabel, "its name for the tooltip: " .. r.text)
		end
	end
	T.eq(new.rows[1].text, "1901年: Ce 2/2 SchSt（トラム、電気、40 km/h、旅客 21）")
	T.eq(new.rows[1].kind, "tram"); T.eq(new.rows[1].kindLabel, "トラム")
	-- the sale ends one row a vehicle, without "販売終了 —" (the title says it)
	for _, r in ipairs(ended.rows) do T.eq(r.text:find("販売終了", 1, true), nil, r.text) end
	T.eq(ended.rows[1].text, "1900年: ロシア鉄道 Class V Type 1")
	T.eq(ended.rows[1].kind, "train")
	local names = {}
	for _, r in ipairs(ended.rows) do names[r.text] = r.kind end
	-- 1905's line of four names: four rows, each with its own kind
	T.eq(names["1905年: アメリカ製四輪馬車"], "truck")
	T.eq(names["1905年: 路面馬車"], "tram")
	T.eq(names["1905年: トロイカ"], "bus")
	-- the game changes keep their lines, without a bullet (D-20261118-14)
	T.truthy(#pop.sections[4].lines > 0 and not pop.sections[4].lines[1]:find("^・"), "game change lines")
	T.truthy(#pop.sources > 0)
	T.eq(pop.sourcesLabel, "出典")
	-- the button says the decade's own line (decision 2026-11-17: the
	-- flavour text is the popup's own colour); its tooltip only whose
	-- words it quotes (Le Figaro), not the line again
	T.eq(pop.button, "ひとりでに走る馬車！")
	T.eq(pop.buttonTip, texts.decadeText("europe", 1900).buttonTooltip.ja)
	T.eq(pop.pending, nil, "not opened by itself")
	T.eq(pop.borrowed, nil)
	-- lines are not broken by a character count: the game wraps them at
	-- the popup's width (era_popup.css.lua textAutoWrap); a count left
	-- the text short of the right edge at 1.5x UI scale (2026-11-16)
	local longest = 0
	for _, sec in ipairs(pop.sections) do
		for _, l in ipairs(sec.lines) do
			T.eq(l:find("\n", 1, true), nil, l)
			if #l > longest then longest = #l end
		end
	end
	T.truthy(longest > 62 * 3 / 2, "a line longer than the old 62-column break")
	-- the decade opened by itself carries its seen mark; another does not
	T.eq(view.popup(input({ era = e, year = 1905, decade = 1900, pending = 1900 })).pending, 1900)
	T.eq(view.popup(input({ era = e, year = 1915, decade = 1900, pending = 1910 })).pending, nil)
	-- borrowed texts, English
	T.eq(view.popup(input({ era = { region = "north_america" }, decade = 1900 })).borrowed, nil, "North America's own text")
	local savedNa = texts.decades.north_america[1900]
	texts.decades.north_america[1900] = nil
	local okNa, na = pcall(view.popup, input({ era = { region = "north_america" }, decade = 1900 }))
	texts.decades.north_america[1900] = savedNa -- put back even when popup failed
	T.truthy(okNa, tostring(na))
	T.truthy(na.borrowed)
	local en = view.popup(input({ era = e, decade = 1900, lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, vehicleModels = { meta = META } }))
	T.eq(en.heading, "The 1900s (Europe) — A steam omnibus drives to Paris")
	-- every heading in one piece: the game wraps it at the popup's width
	-- (era_popup.css.lua aom-era-heading textAutoWrap)
	for _, lang in ipairs({ "ja", "en" }) do
		for _, r in ipairs(region.REGIONS) do
			for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
				local x = view.popup(input({ era = { region = r }, decade = d, lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end }))
				if x then
					T.eq(x.heading:find("\n", 1, true), nil, lang .. " " .. r .. " " .. d .. ": " .. x.heading)
				end
			end
		end
	end
	T.eq(en.sections[2].label, "New vehicles")
	T.eq(en.sections[3].label, "Vehicles going off sale")
	T.eq(en.sections[3].rows[1].text, "1900: Russian Class V Type 1")
	T.eq(en.sections[2].rows[1].kindLabel, "Tram")
	T.eq(en.button, texts.decadeText("europe", 1900).button.en)
	-- nothing to show
	T.eq(view.popup(input({ era = e })), nil, "no decade")
	T.eq(view.popup(input({ era = e, decade = "x" })), nil)
	T.eq(view.popup(input({ era = e, decade = 1900, texts = false })), nil)
	T.eq(view.popup(input({ era = e, decade = 1900, isOn = function() return nil end })), nil, "era_and_region not in the index")
	-- a decade without a flavour button closes with Close
	local saved = texts.decades.europe[1910]
	texts.decades.europe[1910] = { title = { ja = "大戦", en = "The war" }, background = { ja = "第一次世界大戦。", en = "The war." } }
	local plain = view.popup(input({ era = e, decade = 1910 }))
	texts.decades.europe[1910] = saved
	T.eq(plain.button, "閉じる", "no line of its own: the usual Close")
	T.eq(plain.buttonTip, nil, "no line of its own: no tooltip")
	T.eq(#plain.sections, 1, "background only")
	T.eq(plain.sections[1].label, "時代背景")
end)

-- all the lines of a popup's sections, joined
local function popupText(pop)
	local out = {}
	for _, sec in ipairs(pop.sections) do
		for _, l in ipairs(sec.lines) do out[#out + 1] = l end
	end
	return table.concat(out, "\n")
end

T.test("popup: the expected speed lines only while passenger_speed_xp is on (as the notification)", function()
	local function isOnWith(psx)
		return function(id)
			if id == "passenger_speed_xp" then return psx end
			if id == "aom_window" or id == "era_and_region" then return true end
			return nil
		end
	end
	for _, lang in ipairs({ "ja", "en" }) do
		local trl = function(id, key, fb) return tr(id, key, fb, lang) end
		-- wrapping drops the space at a break: compared without white space
		local function bare(x) return (x:gsub("%s", "")) end
		-- the in-town label is gone from the texts (D-20261126-04): its old words
		local townLabel = bare(({ ja = "市内の期待速度", en = "Expected speed in town" })[lang])
		local label = bare(texts.expected.label.intercity[lang])
		-- the first decade's explanation line is gone (N19)
		T.eq(texts.expected.start, nil)
		for _, r in ipairs(region.REGIONS) do
			for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
				local where = lang .. " " .. r .. " " .. d
				for _, psx in ipairs({ false, "absent" }) do
					local pop = view.popup(input({ era = { region = r }, decade = d, lang = lang, tr = trl, isOn = isOnWith(psx ~= "absent" and psx or nil) }))
					local txt = bare(popupText(pop))
					T.eq(txt:find(label, 1, true), nil, where .. " off: no expected speed line")
					T.eq(txt:find(townLabel, 1, true), nil, where .. " off: no expected speed in town")
				end
			end
		end
		-- on: the 1900s carry the starting values (no bonus line: N19)
		local on = bare(popupText(view.popup(input({ era = { region = "europe" }, decade = 1900, lang = lang, tr = trl, isOn = isOnWith(true) }))))
		T.truthy(on:find(label, 1, true), lang .. " on: expected speed line")
		-- in town is not stated even when on (D-20261126-04)
		T.eq(on:find(townLabel, 1, true), nil, lang .. " on: no expected speed in town")
	end
	-- no bonus line in the 1900s (N19; ja is wrapped by width: compare without breaks)
	local on = popupText(view.popup(input({ era = { region = "europe" }, decade = 1900, isOn = isOnWith(true) }))):gsub("\n", "")
	T.eq(on:find("ボーナスが付きます", 1, true), nil)
	T.truthy(on:find("期待速度", 1, true))
	local off = popupText(view.popup(input({ era = { region = "europe" }, decade = 1900, isOn = isOnWith(false) }))):gsub("\n", "")
	T.eq(off:find("ボーナスが付きます", 1, true), nil)
	T.eq(off:find("期待速度", 1, true), nil)
	-- the written systems lines stay either way
	T.truthy(off ~= "" and #view.popup(input({ era = { region = "europe" }, decade = 1900, isOn = isOnWith(false) })).sections >= 1)
	-- the texts themselves are not changed by an off popup
	T.truthy(view.popup(input({ era = { region = "europe" }, decade = 1900 })).sections[2])
	T.truthy(popupText(view.popup(input({ era = { region = "europe" }, decade = 1900 }))):find("市外の期待速度", 1, true))
end)

T.test("popup ui: the sepia window, the picture, the heading, the lists as cards, the flavour button in the middle", function()
	local b = mockBuiltin()
	local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	local pop = view.popup(input({ era = { region = "europe" }, decade = 1900, vehicleModels = { meta = META } }))
	local closed = 0
	local tree = ui.eraPopup(b, pop, { onClose = function() closed = closed + 1 end })
	T.eq(popScroll(tree).meta.class, "aom-era-scroll")
	-- the one button: centred between spacers, in the popup's gold
	T.eq(tree.meta.class, "aom-era-ground", "the content's outer box")
	T.eq(popParts(tree)[3].meta.class, "aom-era-sep", "a gold line before the button")
	local foot = popParts(tree)[4]
	T.eq(foot.meta.class, "aom-era-footer")
	T.truthy(hasClass(foot.layout.children[1], "aom-spacer") and hasClass(foot.layout.children[3], "aom-spacer"), "centred")
	local btn = popButton(tree)
	T.truthy(hasClass(btn, "aom-era-close"))
	T.eq(hasClass(btn, "primary"), false, "the popup's gold, not base's primary")
	T.eq(btn.content.text, "ひとりでに走る馬車！")
	T.eq(btn.meta.tooltip, pop.buttonTip)
	T.truthy(hasClass(btn.content, "font-scale-body"))
	btn.onClick()
	T.eq(closed, 1)
	local page = popScroll(tree).content.layout.children
	local classes = {}
	for _, c in ipairs(page) do classes[#classes + 1] = classesOf(c)[1] end
	-- the heading with the AoM tag above the scroll area, fixed (as before
	-- ui-window: scrolled down, the player still sees the decade)
	local head = popHead(tree)
	T.eq(classesOf(head)[1], "aom-era-head")
	T.eq(head.layout.children[1].meta.class, "aom-logo-badge, aom-era-badge")
	T.eq(head.layout.children[2].text, pop.heading)
	T.truthy(hasClass(head.layout.children[2], "font-scale-title-4"), "the heading: base's title-4")
	for _, c in ipairs(page) do T.truthy(classesOf(c)[1] ~= "aom-era-head", "not in the scroll area too") end
	-- every decade has its picture now (2026-11-17): it comes first in the
	-- scroll area, its credit right under it
	T.eq(classes[1], "aom-era-image")
	T.eq(pop.image, "hummer_age_of_mobility::/features/era_and_region/art/europe_1900.tga")
	T.eq(classes[2], "aom-era-credit", "its credit right under it")
	T.truthy(hasClass(page[2], "font-scale-annotation"))
	-- the background right under it, no title of its own
	T.eq(classes[3], "aom-era-text")
	T.truthy(hasClass(page[3], "font-scale-body"))
	T.eq(page[3].text, pop.sections[1].lines[1])
	-- the new vehicles: a title row with its count and heading line, then the card
	T.eq(classes[4], "aom-era-title")
	local title = page[4].layout.children
	T.eq(title[1].text, "新しく登場する車両")
	T.truthy(hasClass(title[1], "font-scale-headline"), "base's card title font")
	T.eq(title[2].text, pop.sections[2].count)
	T.truthy(hasClass(title[2], "font-scale-annotation"))
	T.eq(title[3].w, "ImageView"); T.eq(title[3].path, logo.CARD_DECOR)
	T.eq(classes[5], "aom-era-card")
	T.eq(classes[6], "aom-era-title"); T.eq(page[6].layout.children[1].text, "販売終了する車両")
	T.eq(classes[7], "aom-era-card")
	T.eq(classes[8], "aom-era-title"); T.eq(page[8].layout.children[1].text, "ゲームシステムの変化")
	T.eq(classes[#classes], "aom-era-small", "sources last, small")
	T.truthy(hasClass(page[#page], "font-scale-annotation"))
	-- a row: the kind's icon (tooltip: the kind's name), then its text;
	-- both lists with base's new-vehicle icon of the kind (the design;
	-- base's "minus" ones are its vehicle-problem warning)
	local newRow = page[5].layout.children[1].layout.children[1]
	T.eq(newRow.meta.class, "aom-era-row")
	local icon = newRow.layout.children[1]
	T.eq(icon.w, "ImageView"); T.eq(icon.meta.class, "aom-era-kind")
	T.eq(icon.path, "::/game_mechanics/notifications/gui/icons/relation_tram_plus.tga")
	T.eq(icon.meta.tooltip, "トラム")
	T.eq(newRow.layout.children[2].text, pop.sections[2].rows[1].text)
	T.truthy(hasClass(newRow.layout.children[2], "font-scale-body"))
	local endRow = page[7].layout.children[1].layout.children[1]
	T.eq(endRow.layout.children[1].path, "::/game_mechanics/notifications/gui/icons/relation_train_plus.tga")
	-- a kind not known: the icon's room kept, no picture
	local odd = { sections = { { key = "vehicles", label = "x", count = "1 件", rows = { { text = "?" } }, lines = { "?" } } } }
	local oddRow = popScroll(ui.eraPopup(b, odd, {})).content.layout.children[2].layout.children[1].layout.children[1]
	T.eq(oddRow.layout.children[1].w, "Component"); T.eq(oddRow.layout.children[1].meta.class, "aom-era-kind-ghost")
	-- no class of the AoM window: the popup looks different
	eachWidget(popScroll(tree), function(t)
		local c = classesOf(t)[1]
		if c and t.meta and t.meta.class ~= "aom-logo-badge, aom-era-badge" and not c:find("^aom%-logo") then
			T.truthy(c:find("^aom%-era%-") or c == "aom-spacer" or c == "aom-title-decor", c)
		end
	end)
	pop.image = nil
	local noPic = popScroll(ui.eraPopup(b, pop, {})).content.layout.children
	T.eq(classesOf(noPic[1])[1], "aom-era-text", "no picture without a path: the background first")
	pop.image = "x.tga"
	T.eq(findWidget(popScroll(ui.eraPopup(b, pop, {})), "ImageView").path, "x.tga")
	-- waiting for the read: the same frame (a heading line, the scroll
	-- area, the button)
	local wait = ui.eraPopup(b, nil, {})
	T.truthy(hasText(wait, "…"))
	T.eq(classesOf(popHead(wait))[1], "aom-era-head")
	T.eq(popScroll(wait).meta.class, "aom-era-scroll")
	T.truthy(popButton(wait))
	-- an empty popup (no section, no picture, no sources): the heading and the button
	local bare = ui.eraPopup(b, { heading = "h" }, {})
	T.eq(#popScroll(bare).content.layout.children, 0, "nothing to scroll")
	T.eq(popHead(bare).layout.children[2].text, "h", "the heading above it")
	T.eq(popButton(bare).content.text, "Close")
	T.eq(popButton(bare).meta.tooltip, nil)
	-- the parts the design did not draw stay (as before ui-window): every
	-- section with its title and lines, the borrowed note, the sources
	local full = ui.eraPopup(b, { heading = "h", sections = {
		{ key = "background", label = "時代背景", lines = { "bg" } },
		{ key = "systems", label = "ゲームシステムの変化", lines = { "sys1", "sys2" } },
		{ key = "pollution", label = "公害", lines = { "pol" } },
	}, borrowed = "borrowed note", sourcesLabel = "出典", sources = { "src1", "src2" } }, {})
	local shown = {}
	for _, c in ipairs(popScroll(full).content.layout.children) do
		if c.w == "TextView" then shown[#shown + 1] = c.text
		elseif c.layout and c.layout.children and c.layout.children[1] and c.layout.children[1].text then shown[#shown + 1] = c.layout.children[1].text end
	end
	local all = table.concat(shown, "|")
	for _, want in ipairs({ "bg", "ゲームシステムの変化", "sys1", "sys2", "公害", "pol", "borrowed note", "出典", "src1", "src2" }) do
		T.truthy(all:find(want, 1, true), want .. " in " .. all)
	end
	T.truthy(all:find("sys2|公害", 1, true) and all:find("pol|borrowed note|出典|src1|src2", 1, true), "in order: sections, borrowed, sources")
	-- and from the real data end to end: a borrowed decade (North America's
	-- 1900s taken from Europe's) through view.popup into the tree: its game
	-- changes' lines (with their "・"), the borrowed note and every source
	local savedNa = texts.decades.north_america[1900]
	texts.decades.north_america[1900] = nil
	local okR, real = pcall(view.popup, input({ era = { region = "north_america" }, decade = 1900 }))
	texts.decades.north_america[1900] = savedNa
	T.truthy(okR, tostring(real))
	T.truthy(real.borrowed and #real.sources > 0, "data: borrowed, with sources")
	local sys = nil
	for _, sec in ipairs(real.sections) do if sec.key == "systems" then sys = sec end end
	T.truthy(sys and #sys.lines > 0, "data: game changes")
	local drawn = {}
	eachWidget(ui.eraPopup(b, real, {}), function(t) if t.w == "TextView" then drawn[t.text] = true end end)
	T.truthy(drawn[sys.label], "the game changes' title")
	for _, l in ipairs(sys.lines) do T.truthy(drawn[l], l); T.truthy(not l:find("^・"), "no bullet: " .. l) end
	T.truthy(drawn[real.borrowed], "the borrowed note")
	T.truthy(drawn[real.sourcesLabel], "the sources' title")
	for _, l in ipairs(real.sources) do T.truthy(drawn[l], l) end
	-- its stylesheet is separate from the window's, and gives the popup its sepia and gold
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function(res) return function(sel, props) res[#res + 1] = { sel, props }; rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/era_popup.css.lua", "t", env))()
	env.data()
	-- the sepia ground, gold frame and title as before ui-window (the
	-- user, D-20261117-20)
	local win = rules["Window!aom-era-window"]
	T.eq(win.backgroundColor1[1], 0.20); T.eq(win.backgroundColor1[2], 0.14); T.eq(win.backgroundColor1[3], 0.08)
	T.eq(win.borderColor[1], 0.93); T.eq(win.borderColor[2], 0.76); T.eq(win.borderColor[3], 0.42)
	T.eq(rules["Window!aom-era-window Window::Title"].color, win.borderColor, "the title gold")
	for sel, props in pairs(rules) do
		T.truthy(sel:find("Window!aom-era-window", 1, true), sel)
		T.eq(props.fontSize, nil, sel .. ": base's font classes, no fontSize")
	end
	-- the heading and the section titles gold, the text paper
	local gold = win.borderColor
	T.eq(rules["Window!aom-era-window TextView!aom-era-heading"].color, gold)
	T.eq(rules["Window!aom-era-window TextView!aom-era-label"].color, gold)
	local paper = rules["Window!aom-era-window TextView!aom-era-text"].color
	T.eq(paper[1], 0.96); T.eq(paper[3], 0.82)
	-- the card: base's card textures; the first rows and the fold button
	-- on { 0.30, 0.22, 0.12 }, the opened ones a step darker on the card's
	-- own { 0.22, 0.16, 0.09 } (the UI design's canvas 5)
	local card = rules["Window!aom-era-window !aom-era-card"]
	T.eq(card.backgroundImage1.fileName, "::/gui/entity_window/design/card_surface.tga")
	T.eq(card.borderImage.fileName, "::/gui/entity_window/design/card_contour.tga")
	T.eq(card.backgroundColor1[1], 0.22); T.eq(card.backgroundColor1[2], 0.16); T.eq(card.backgroundColor1[3], 0.09)
	local perm = rules["Window!aom-era-window !aom-era-card-permanent"]
	T.eq(perm.backgroundColor1[1], 0.30); T.eq(perm.backgroundColor1[2], 0.22); T.eq(perm.backgroundColor1[3], 0.12)
	T.eq(rules["Window!aom-era-window !aom-era-card-collapsible"].backgroundColor1, nil, "the opened rows on the card's own darker ground")
	T.eq(rules["Window!aom-era-window Button!aom-era-toggle"].backgroundColor1, perm.backgroundColor1, "the fold button on the first rows' ground: no dark band while folded")
	-- the arrow and its words: gold
	T.eq(rules["Window!aom-era-window ImageView!aom-era-arrow"].color, gold)
	T.eq(rules["Window!aom-era-window TextView!aom-era-toggle-text"].color, gold)
	-- no colour of base's read: the popup's own palette, the game's theme or not
	local got = {}
	env.api = { gui = { genericRep = {
		find = function() return 7 end,
		get = function() return { data = { AccentLight = { 1, 0, 0, 1 }, BaseDark = { 1, 0, 0, 1 } } } end,
	} } }
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) got[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/era_popup.css.lua", "t", env))()
	env.data()
	T.eq(got["Window!aom-era-window ImageView!aom-era-arrow"].color[1], 0.93)
	T.eq(got["Window!aom-era-window !aom-era-card"].backgroundColor1[1], 0.22)
end)

-- the credit line right under the picture, and the close button
local function creditAfterImage(tree)
	local page = popScroll(tree).content.layout.children
	for i, c in ipairs(page) do
		if c.meta and c.meta.class == "aom-era-image" then
			local n = page[i + 1]
			return n and n.meta and classesOf(n)[1] == "aom-era-credit" and n.text or nil, c
		end
	end
	return nil
end

T.test("popup: the button says the decade's own line; its tooltip whose words it quotes, where the decade says", function()
	local b = mockBuiltin()
	-- the 1910s quote Gallieni; the 1920s' line quotes no one
	local with = view.popup(input({ era = { region = "europe" }, decade = 1910 }))
	local t1910 = texts.decadeText("europe", 1910)
	T.truthy(t1910.buttonTooltip, "data: the 1910s have one")
	T.eq(with.button, t1910.button.ja)
	T.eq(with.buttonTip, t1910.buttonTooltip.ja, "whose words only, not the line again")
	T.eq(popButton(ui.eraPopup(b, with, {})).meta.tooltip, with.buttonTip)
	local without = view.popup(input({ era = { region = "europe" }, decade = 1920 }))
	local t1920 = texts.decadeText("europe", 1920)
	T.eq(t1920.buttonTooltip, nil, "data: the 1920s have none")
	T.truthy(t1920.button, "the 1920s have their line")
	T.eq(without.buttonTip, nil, "the line quotes no one: no tooltip")
	local btn = popButton(ui.eraPopup(b, without, {}))
	T.truthy(hasClass(btn, "aom-era-close"))
	T.eq(btn.content.text, t1920.button.ja)
	T.eq(btn.meta.tooltip, nil)
	-- the fallback's other language (strings.json itself: era_and_region's tests)
	local en = view.popup(input({ era = { region = "europe" }, decade = 1910, lang = "en",
		tr = function(id, key, fb) return tr(id, key, fb, "en") end }))
	T.eq(en.button, t1910.button.en)
	T.eq(en.buttonTip, t1910.buttonTooltip.en)
	-- asked under its own key (strings.json: <key>_button_tip)
	local asked = {}
	view.popup(input({ era = { region = "europe" }, decade = 1910,
		tr = function(id, key, fb) asked[key] = true; return tr(id, key, fb, "ja") end }))
	T.truthy(asked[texts.eraKey("europe", 1910) .. "_button_tip"], "its key")
	T.truthy(asked[texts.eraKey("europe", 1910) .. "_image_credit"], "the credit's key")
	-- a blank translation of whose words: no tooltip, not an empty one
	local blank = view.popup(input({ era = { region = "europe" }, decade = 1910,
		tr = function(id, key, fb) if key:find("_button_tip$") then return "" end; return tr(id, key, fb, "ja") end }))
	T.eq(blank.buttonTip, nil)
	T.eq(blank.button, t1910.button.ja)
	-- a blank translation of the line itself: the usual Close, no tooltip
	local noLine = view.popup(input({ era = { region = "europe" }, decade = 1910,
		tr = function(id, key, fb) if key:find("_button$") then return "" end; return tr(id, key, fb, "ja") end }))
	T.eq(noLine.buttonTip, nil)
	T.eq(noLine.button, "閉じる")
	-- no line of the decade's own: no tooltip (whose words would it name?)
	local noButton = setmetatable({ decadeText = function(...)
		local t, from = texts.decadeText(...)
		local c = {}
		for k, v in pairs(t) do c[k] = v end
		c.button = nil
		return c, from
	end }, { __index = texts })
	local p = view.popup(input({ era = { region = "europe" }, decade = 1910, texts = noButton }))
	T.eq(p.button, "閉じる")
	T.eq(p.buttonTip, nil)
	-- the placeholder popup: no tooltip either
	T.eq(popButton(ui.eraPopup(b, nil, {})).meta.tooltip, nil)
end)

T.test("popup: every decade's picture has its credit in a line right under it, never only in a tooltip", function()
	local b = mockBuiltin()
	local n = 0
	for _, r in ipairs(region.REGIONS) do
		for d = 1900, 2030, 10 do
			local t, from = texts.decadeText(r, d)
			if t and from == r and t.image then
				for _, lang in ipairs({ "ja", "en" }) do
					local pop = view.popup(input({ era = { region = r }, decade = d, lang = lang,
						tr = function(id, key, fb) return tr(id, key, fb, lang) end }))
					local at = r .. " " .. d .. " " .. lang
					T.eq(pop.image, t.image, at)
					T.eq(pop.imageCredit, t.imageCredit[lang], at)
					local tree = ui.eraPopup(b, pop, {})
					local credit, img = creditAfterImage(tree)
					T.eq(credit, t.imageCredit[lang], at .. ": shown under the picture")
					T.eq(img.meta.tooltip, nil, at .. ": not a tooltip")
				end
				n = n + 1
			end
		end
	end
	T.eq(n, 42, "all 42 decades have a picture")
	-- no picture: no credit line
	local pop = view.popup(input({ era = { region = "europe" }, decade = 1900 }))
	pop.image = nil
	local tree = ui.eraPopup(b, pop, {})
	for _, c in ipairs(popScroll(tree).content.layout.children) do T.truthy(classesOf(c)[1] ~= "aom-era-credit", "no credit without a picture") end
	-- a picture without a credit (data error, era_and_region's tests catch it): just the picture
	pop = view.popup(input({ era = { region = "europe" }, decade = 1900 }))
	pop.imageCredit = nil
	T.eq(creditAfterImage(ui.eraPopup(b, pop, {})), nil)
	-- a blank translation: no empty line
	pop = view.popup(input({ era = { region = "europe" }, decade = 1900,
		tr = function(id, key, fb) if key:find("_image_credit$") then return "" end; return tr(id, key, fb, "ja") end }))
	T.eq(pop.imageCredit, nil)
	-- its style: small (font-scale-annotation, ui.lua), base's lighter
	-- grey, at the right, wrapping at the text width
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/era_popup.css.lua", "t", env))()
	env.data()
	local cr = rules["Window!aom-era-window TextView!aom-era-credit"]
	T.truthy(cr, "its rule")
	T.eq(cr.textAlignment[1], 1, "right")
	T.eq(cr.textAutoWrap, true, "long credits wrap")
	T.eq(cr.fontSize, nil, "base's annotation class, not a size of ours")
	-- readable on the sepia: lighter than the old dim sepia { 0.7, 0.62,
	-- 0.5 } that read faint in the game (2026-11-17), under the text's paper
	T.truthy(cr.color[1] > 0.7 and cr.color[2] > 0.62 and cr.color[3] > 0.5, "lighter than the dim sepia that read faint")
	T.truthy(cr.color[1] < 0.96, "dimmer than the text")
	for _, cls in ipairs({ "aom-era-small", "aom-era-sources-label" }) do
		T.eq(rules["Window!aom-era-window TextView!" .. cls].color, cr.color, cls .. ": the sources in the same readable tone")
	end
	T.eq(cr.maxSize[1], rules["Window!aom-era-window ImageView!aom-era-image"].maxSize[1], "as wide as the picture")
end)

------------------------------------------------------------------------
-- opening on a new decade, seen, loads
------------------------------------------------------------------------

-- renders the popup, runs its mount (the read), renders again
local function popupTree(w)
	w.R.render("AoM_EraPopup", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	return w.R.render("AoM_EraPopup", {})
end

local function added(w, name)
	local n = 0
	for _, a in ipairs(w.W.added) do
		if a.recipe.recipe == name then n = n + 1 end
	end
	return n
end

T.test("era popup: Esc closes it as its button does (no x in the title bar) and marks the decade seen", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(added(w, "AoM_EraPopup"), 1)
	local tree = popupTree(w)
	-- no x: closable off, and base's class that hides the x (builtin.css.lua)
	T.eq(tree.closable, false)
	T.truthy(hasClass(tree, "no-close-button"))
	T.truthy(hasClass(tree, "aom-era-window"), "its own rules still match")
	-- the focus when it opens, so Esc reaches it over the map
	T.eq(tree.autoFocusOnBecomingVisible, true)
	local esc = w.R.inputActions.IA_CLOSE_TOPMOST_WINDOW
	-- Esc is the player's own close: seen even while another mod's
	-- closeAllWindows has the windows taken as swept
	w.R.fire("closeAllWindows")
	esc.action()
	T.eq(t.state().popupOpen, false)
	T.eq(w.W.removed, 1)
	w.R.runJoins()
	T.eq(#seenCommands(w), 1)
	T.eq(seenCommands(w)[1].p.decade, 1900)
	T.eq(seenCommands(w)[1].p.via, "esc")
	-- a second press (the window already gone): nothing more
	esc.action()
	w.R.runJoins()
	T.eq(#seenCommands(w), 1)
	T.eq(w.W.removed, 1)
end)

T.test("new decade: the popup (not the AoM window) opens on it, once; closing marks it seen in the save; a load does not reopen", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	T.eq(slice(w, "era_and_region").pending.decade, 1900)
	w.R.render("AoM_Button")
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(added(w, "AoM_EraPopup"), 1, "the popup opened by itself")
	T.eq(added(w, "AoM_Window"), 0, "the AoM window stays shut")
	T.eq(t.state().popupOpen, true); T.eq(t.state().open, false)
	T.eq(t.state().popupDecade, 1900)
	local tree = popupTree(w)
	T.eq(tree.w, "Window")
	T.eq(tree.meta.class, "aom-era-window, no-close-button")
	T.eq(tree.id, "hummer_age_of_mobility.aom_era_popup")
	T.eq(tree.initialX, 0.5); T.eq(tree.initialY, 0.5)
	-- no x in the title bar: the decade's own button closes it (D-20261117-20)
	T.eq(tree.closable, false)
	T.truthy(w.R.inputActions.IA_CLOSE_TOPMOST_WINDOW, "Esc closes it instead")
	T.truthy(hasText(tree.content, "1900年代（欧州）　蒸気の乗合自動車、パリへ"), "the 1900s shown")
	T.eq(t.state().popup.pending, 1900)
	-- shown in this session: no second SHOW while it is open or after
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], nil)
	T.eq(#w.W.added, 1)
	-- closed with its one button: seen goes to the game script
	T.eq(popButton(tree.content).content.text, "ひとりでに走る馬車！")
	popButton(tree.content).onClick()
	T.eq(t.state().popupOpen, false)
	T.eq(w.W.removed, 1)
	w.R.runJoins()
	T.eq(#seenCommands(w), 1)
	local c = seenCommands(w)[1]
	T.eq(c.id, view.UI_ID); T.eq(c.p.decade, 1900); T.eq(c.p.welcome, nil)
	w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
	T.eq(slice(w, "aom_window").seen, 1900)
	-- onClose again (the window going): nothing more sent
	tree.onClose()
	w.R.runJoins()
	T.eq(#seenCommands(w), 1)
	-- a load: new GUI state, the same save
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	t.reset()
	w.R.render("AoM_Button")
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], nil, "seen in the save")
	T.eq(#w.W.added, 1)
	-- the 1910s
	w.year = 1911
	w.tick()
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(added(w, "AoM_EraPopup"), 2)
	T.eq(t.state().popupDecade, 1910)
end)

T.test("popup: a decade button of the era tab opens it on that decade; another button turns it; closing marks nothing", function()
	local w = game(1934)
	local t = w.ui()
	t.reset()
	w.tick()
	-- the pending 1930s seen already: no popup by itself; the region
	-- recorded in 1900, so the 1900s to 1930s have buttons
	w.state.data.f.aom_window.seen = 1930
	w.state.data.f.era_and_region.recordedYear = 1900
	w.R.render("AoM_Button")
	T.eq(w.frame()[view.EV_SHOW], nil)
	t.open("era")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	local page = winScroll(win).content.layout
	local buttons = {}
	for _, c in ipairs(page.children) do
		if c.w == "BoxLayout" then
			for _, x in ipairs(c.children) do if x.w == "Button" then buttons[#buttons + 1] = x end end
		end
	end
	T.eq(#buttons, 4, "1900s to 1930s")
	buttons[2].onClick()
	T.eq(added(w, "AoM_EraPopup"), 1)
	T.eq(t.state().open, true, "the AoM window stays open under it")
	local tree = popupTree(w)
	T.truthy(hasText(tree.content, "1910年代（欧州）"))
	T.eq(t.state().popup.pending, nil, "not the one due")
	-- another button while it is open: the same popup, the other decade
	buttons[1].onClick()
	T.eq(added(w, "AoM_EraPopup"), 1, "not added again")
	T.eq(t.state().popupDecade, 1900)
	tree = w.R.render("AoM_EraPopup", {})
	T.truthy(hasText(tree.content, "1900年代（欧州）"))
	t.closePopup()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	-- no window container: a few lines, no error
	w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() error("no container") end }
	T.eq(t.openPopup(1900), false)
	T.eq(t.openPopup("x"), false)
end)

T.test("new decade: a SHOW before the button is there is fired again until the window opens", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(#w.W.added, 0, "no button yet")
	w.R.render("AoM_Button")
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1, "again")
	T.eq(#w.W.added, 1)
end)

T.test("new decade: a window closed before the save knows: shown again after a load, not in the same session", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(#w.W.added, 1)
	-- the popup was never read (no snapshot): closing sends nothing
	t.closePopup()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	T.eq(w.frame()[view.EV_SHOW], nil, "same session")
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	t.reset()
	w.R.render("AoM_Button")
	T.eq(w.frame()[view.EV_SHOW], 1, "after a load")
end)

T.test("intro modes: notification only or off: no pending, the window never opens by itself", function()
	for _, idx in ipairs({ 2, 4 }) do
		local w = game(1900)
		w.modParams = { era_and_region__notices = idx }
		w.gui = w.script()
		local t = w.ui()
		t.reset()
		w.tick()
		T.eq(slice(w, "era_and_region").pending, nil)
		w.R.render("AoM_Button")
		T.eq(w.frame()[view.EV_SHOW], nil)
		T.eq(#w.W.added, 0)
	end
end)

T.test("seen: only rises, odd params ignored, nothing written on an unreadable state", function()
	local w = game(1900)
	local s = w.script()
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = 1920 })
	T.eq(slice(w, "aom_window").seen, 1920)
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = 1910 })
	T.eq(slice(w, "aom_window").seen, 1920, "never lowered")
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, nil)
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = "x" })
	T.eq(slice(w, "aom_window").seen, 1920)
	local sets = w.state.sets
	w.state.get = function() error("not ready") end
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = 1930 })
	T.eq(w.state.sets, sets, "broken: nothing written")
	-- the events the window uses are subscribed (GUI events reach guiHandleEvent only then)
	local x = game(1900)
	x.tick()
	local subs = table.concat(x.state.subscriptions, ",")
	T.truthy(subs:find(view.EV_SEEN, 1, true) and subs:find(view.EV_READ, 1, true) and subs:find(view.EV_SHOWN, 1, true), subs)
end)

T.test("read: the GUI script answers with the snapshot, towns from the engine, the asked decade", function()
	local w = game(1934)
	w.add(5, "TOWN", {})
	w.add(6, "TOWN", {})
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		externalGetTownsState = function() return { towns = true } end,
		getTownState = function(_, town)
			if town == 6 then error("no state") end
			return { cachedRatings = { noise = { value = 0.3 }, pollution = { value = 0.9 } } }
		end,
	}
	w.modules["/game_mechanics/towns/town_cargo_util.tl"] = {
		getTownCargoState = function(town) return { experience = town * 100 } end,
		getLevelAndFraction = function(exp) return exp / 100 + 0.5, 0.5 end,
	}
	w.tick()
	local t = w.ui()
	t.reset()
	local snap = t.read()
	T.truthy(snap and #snap.tabs > 0)
	-- growth: passenger_speed_xp is one of its features
	local tb = townTable(tabByKey(snap, "growth"))
	T.eq(#tb.rows, 2)
	T.eq(tb.rows[1].town, "e5"); T.eq(tb.rows[1].low.tip, "騒音 30%")
	T.eq(tb.rows[2].town, "e6"); T.eq(tb.rows[2].level, "6")
	T.eq(tb.rows[2].low, nil, "its ratings failed, the rest is there")
	T.eq(snap.era, nil, "no introduction in the window's snapshot")
	-- the popup asks for its decade; the 1930s due (as by a decade turn;
	-- the welcome is seen)
	w.state.data.f.era_and_region.pending = { decade = 1930, region = "europe" }
	local pop = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1930 })
	T.eq(pop.decade, 1930); T.eq(pop.pending, 1930)
	T.eq(pop.tabs, nil, "the popup's read is not the window's")
	T.eq(api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1920 }).pending, nil)
	T.eq(api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true }), nil, "no decade: nothing")
	-- the rows are cached for a few seconds
	local calls = 0
	w.modules["/game_mechanics/towns/town_cargo_util.tl"].getTownCargoState = function(town) calls = calls + 1; return { experience = 0 } end
	live.resetCache()
	live.rows(); live.rows()
	T.eq(calls, 2, "two towns once")
	w.appTime = w.appTime + live.CACHE_SECONDS + 1
	live.rows()
	T.eq(calls, 4)
end)

T.test("read: base with findTownState: the towns' state read once, not once a town", function()
	local w = game(1934)
	for id = 5, 9 do w.add(id, "TOWN", {}) end
	local reads, finds, gets = 0, 0, 0
	local state = { townStates = {} }
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		externalGetTownsState = function() reads = reads + 1; return state end,
		findTownState = function(s, town)
			finds = finds + 1
			T.eq(s, state, "the state read once is handed in")
			if town == 6 then error("broken") end
			if town == 7 then return -1 end
			if town == 8 then return nil end
			if town == 9 then return 3, "not a table" end
			return 1, { cachedRatings = { noise = { value = 0.3 }, pollution = { value = 0.9 } } }
		end,
		-- build 40456 kept it for mods: it reads the whole state again
		getTownState = function(_, town) gets = gets + 1; reads = reads + 1; return {} end,
		getCargoSupplyDemands = function() return {} end,
	}
	live.resetCache()
	local rows = live.rows()
	T.eq(#rows, 5, "no town dropped")
	T.eq(reads, 1, "the whole state once")
	T.eq(finds, 5); T.eq(gets, 0)
	local by = {}
	for _, r in ipairs(rows) do by[r.id] = r end
	T.eq(by[5].ratings.noise, 0.3); T.eq(by[5].ratings.pollution, 0.9)
	for id = 6, 9 do T.eq(by[id].ratings, nil, "no ratings: " .. id) end
	T.eq(by[6].name, "e6", "the rest of a row without ratings is there")
	-- the cache still holds: no new read while it is fresh
	live.rows()
	T.eq(reads, 1)
	-- no towns' state: no lookups, rows without ratings
	w.modules["/game_mechanics/towns/town_util.tl"].externalGetTownsState = function() error("no script") end
	live.resetCache()
	rows = live.rows()
	T.eq(#rows, 5); T.eq(finds, 5)
	for _, r in ipairs(rows) do T.eq(r.ratings, nil) end
end)

T.test("read: base without findTownState (build 40444): the ratings through getTownState", function()
	local w = game(1934)
	for id = 5, 7 do w.add(id, "TOWN", {}) end
	local reads, gets = 0, 0
	local state = { townStates = {} }
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		externalGetTownsState = function() reads = reads + 1; return state end,
		getTownState = function(s, town)
			gets = gets + 1
			T.eq(s, state)
			if town == 6 then error("no state") end
			if town == 7 then return nil end
			return { cachedRatings = { noise = { value = 0.3 } } }
		end,
		getCargoSupplyDemands = function() return {} end,
	}
	live.resetCache()
	local rows = live.rows()
	T.eq(#rows, 3); T.eq(reads, 1); T.eq(gets, 3)
	local by = {}
	for _, r in ipairs(rows) do by[r.id] = r end
	T.eq(by[5].ratings.noise, 0.3)
	T.eq(by[6].ratings, nil); T.eq(by[7].ratings, nil)
end)

T.test("read: no ug_require, no clock, no towns: empty values, no error", function()
	local w = game(1900)
	_G.ug_require = nil
	api.util.getApplicationTime = nil
	live.resetCache()
	T.eq(#live.rows(), 0)
	T.eq(live.now(), nil)
	-- gui.update without a clock still ticks, every LOOK_FRAMES frames
	local n = 0
	for _ = 1, 61 do
		local from = #w.reactEvents
		w.gui.guiUpdate(nil, w.state, w.guiState)
		for i = from + 1, #w.reactEvents do
			if w.reactEvents[i].name == view.EV_TICK then n = n + 1 end
		end
	end
	T.eq(n, 2, "frames 1 and 61")
end)

T.test("review fixes: values of a feature that is off are not shown; intro paragraphs need their feature", function()
	local off = function(id)
		if id == "passenger_speed_xp" or id == "exposure_pollution_rating" then return false end
		return true
	end
	local snap = view.snapshot(input({ isOn = off, year = 1950, models = { speed = psxModel },
		psx = { hist = { ["1"] = { i = { { 40, 80 } } } } }, epr = { towns = { ["1"] = { db = 70 } } },
		towns = { { id = 1, name = "A", ratings = { pollution = 0.5 } } } }))
	local sp = tabByKey(snap, "speed")
	T.eq(#blocks(sp, "table"), 0, "no speed rows while off")
	for _, b in ipairs(sp.blocks) do T.eq((b.text or ""):find("今年の期待速度", 1, true), nil) end
	T.eq(blocks(sp, "feature")[1].state, "オフ", "the rule itself is still explained")
	local era = table.concat((function()
		local t = {}
		for _, b in ipairs(blocks(tabByKey(snap, "era"), "p")) do t[#t + 1] = b.text end
		return t
	end)(), "\n")
	T.eq(era:find("期待速度 市内", 1, true), nil, "no era speed table while off")
	-- no table (the building level table went with the town buildings'
	-- pollution, D-20261119-02, the towns' to the growth tab, D-20261225-04)
	T.eq(#blocks(tabByKey(snap, "pollution"), "table"), 0)
	-- intro paragraphs: only with their features in the index
	local only = view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" or id == "era_and_region" then return true end end }))
	local et = tabByKey(only, "era")
	-- recorded at the start; a change mid-game is not supported, so not
	-- told (D-20261126-16)
	local s = tabText(et)
	T.truthy(s:find("セーブの始めに決まります", 1, true), s)
	T.eq(s:find("設定で途中から文化圏を変える", 1, true), nil, s)
	T.eq(s:find("5年かけて", 1, true), nil, s)
	T.eq(s:find("数年かけて", 1, true), nil)
	T.eq(s:find("セーブごとに1度", 1, true), nil)
	-- the rows of features not in the index go
	T.eq(s:find("期待速度 → 10年ごと", 1, true), nil, s)
	T.eq(s:find("住民の公害の感度", 1, true), nil, s)
	T.eq(s:find("建物の公害", 1, true), nil, "no era row on the buildings: they follow the level")
	-- the strings of the rows carry only ja / en
	T.eq(f.strings.tab_era_r1_cond.needs, nil)
end)

T.test("review fixes: a repeated SHOW does not turn the popup back, nor touch the AoM window's tab", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	t.open("speed")
	w.frame()
	T.eq(added(w, "AoM_EraPopup"), 1)
	T.eq(t.state().sel.tab, "speed", "the AoM window keeps its tab")
	popupTree(w)
	-- the player turned the popup to the 1900s again from a button... and
	-- the "shown" answer got lost: the GUI script fires SHOW again
	w.guiState = T.mock.engineState()
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(t.state().sel.tab, "speed")
	T.eq(#w.W.added, 2, "neither added again")
	T.eq(t.state().popupDecade, 1900)
	-- gone without onClose (a load): not marked seen, opens again
	for _, fn in ipairs(w.R.unmounts) do fn() end
	T.eq(t.state().popupOpen, false)
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	-- turned to another decade from a button and closed: the due one is
	-- still marked seen (it was shown)
	local x = game(1900)
	local tx = x.ui()
	tx.reset()
	x.tick()
	x.R.render("AoM_Button")
	x.frame()
	popupTree(x)
	tx.openPopup(1910)
	x.R.render("AoM_EraPopup", {})
	tx.closePopup()
	x.R.runJoins()
	T.eq(#seenCommands(x), 1)
	T.eq(seenCommands(x)[1].p.decade, 1900)
end)

T.test("review fixes: a window gone without onClose frees the button; a failing window logs a few lines only", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.R.render("AoM_Button")
	local fired = w.frame()
	T.truthy(fired[view.EV_TICK])
	w.R.render("AoM_Button").children[1].onValueChange(1)
	w.R.render("AoM_Window", {})
	T.eq(t.state().open, true)
	for _, fn in ipairs(w.R.unmounts) do fn() end
	T.eq(t.state().open, false)
	local tree = w.R.render("AoM_Button")
	T.eq(tree.children[1].value, 0)
	tree.children[1].onValueChange(1)
	T.eq(#w.W.added, 2, "opens again")
	-- no window container: SHOW every second, a few lines in all
	local x = game(1900)
	local tx = x.ui()
	tx.reset()
	x.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() error("no container") end }
	x.tick()
	x.R.render("AoM_Button")
	for _ = 1, 10 do x.frame() end
	T.eq(x.logsWith("aom_window: no window container") + x.logsWith("aom_window: window not shown"), 3)
end)

T.test("review fixes: the window gets a new tree only when the content changed", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	t.open("speed")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	-- the first useState of the window holds the snapshot
	local key = "AoM_Window#1"
	local first = w.R.states[key].v
	T.truthy(first)
	w.frame()
	T.truthy(w.R.states[key].v == first, "same content: the same table kept")
	w.year = 1911
	w.tick()
	w.frame()
	T.truthy(w.R.states[key].v ~= first, "a new decade: new content")
	T.truthy(view.same({ a = { 1, 2 } }, { a = { 1, 2 } }))
	T.eq(view.same({ a = 1 }, { a = 1, b = 2 }), false)
	T.eq(view.same({ a = 1, b = 2 }, { a = 1 }), false)
end)

T.test("review fixes: rating names: base's when it translates, the fallback when _ hands back the English key", function()
	local w = game(1934)
	w.add(5, "TOWN", {})
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		externalGetTownsState = function() return {} end,
		getTownState = function() return { cachedRatings = { noise = { value = 0.3 } } } end,
		getCargoSupplyDemands = function() return {} end,
	}
	w.modules["/game_mechanics/towns/town_cargo_util.tl"] = {
		getTownCargoState = function() return { experience = 0 } end,
		getLevelAndFraction = function() return 1, 0 end,
	}
	local t = w.ui()
	t.reset()
	_G._ = function(k) return k end
	local tb = townTable(tabByKey(t.read(), "growth"))
	T.eq(tb.rows[1].low.tip, "騒音 30%", "English key for a Japanese player: fallback")
	_G._ = function(k) return k == "Noise" and "ノイズ" or k end
	live.resetCache()
	tb = townTable(tabByKey(t.read(), "growth"))
	T.eq(tb.rows[1].low.tip, "ノイズ 30%")
	-- the game's _ may be a callable value whose type() is "table": used too
	_G._ = setmetatable({}, { __call = function(_, k) return k == "Noise" and "ノイズ2" or k end })
	live.resetCache()
	tb = townTable(tabByKey(t.read(), "growth"))
	T.eq(tb.rows[1].low.tip, "ノイズ2 30%")
	_G._ = nil
	-- a slow read of the towns: one line per fresh read, timed by perf's
	-- clock (the GUI's clock stays the same all frame, as appTime here)
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local us = 0
	perf._setClock(function() return us end)
	local slow, step = 0, 0
	w.modules["/game_mechanics/towns/town_cargo_util.tl"].getTownCargoState = function()
		us = us + step
		slow = slow + 1
		return { experience = 0 }
	end
	local ok, err = pcall(function()
		live.resetCache()
		t.read()
		T.eq(w.logsWith("towns read ms"), 0, "a quick read: no line")
		step = 100000
		live.resetCache()
		t.read()
		T.eq(w.logsWith("towns read ms"), 1)
		t.read()
		T.eq(w.logsWith("towns read ms"), 1, "cached: no new line")
		T.eq(slow, 2)
	end)
	perf._setClock(nil)
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- the welcome page ("はじめに")
------------------------------------------------------------------------

local function pageText(page)
	local t = {}
	for _, b in ipairs(page.blocks) do t[#t + 1] = b.text end
	return table.concat(t, "\n")
end

local function welcomeCommands(w)
	local out = {}
	for _, c in ipairs(seenCommands(w)) do
		if c.p and c.p.welcome then out[#out + 1] = c end
	end
	return out
end

-- runs the commands the window sent through the game script
local function deliver(w)
	w.R.runJoins()
	for _, c in ipairs(seenCommands(w)) do
		if not c.delivered then
			c.delivered = true
			w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
		end
	end
end

T.test("welcome: decision: new game / AoM new to the save: due; AoM there before: skip; no year: wait", function()
	T.eq(view.welcomeDecision(nil, nil, nil), "due", "nothing saved, no era record")
	T.eq(view.welcomeDecision({}, nil, 1900), "due")
	T.eq(view.welcomeDecision({}, { recordedYear = 1900 }, 1900), "due", "recorded this year: a new game")
	T.eq(view.welcomeDecision({}, { recordedYear = 1903 }, 1934), "skip", "recorded in an earlier year")
	T.eq(view.welcomeDecision({ seen = 1910 }, nil, 1934), "skip", "a decade already seen")
	T.eq(view.welcomeDecision({}, { recordedYear = 1903 }, nil), nil, "no year: not yet")
	T.eq(view.welcomeDecision({}, { region = "europe" }, 1934), "due", "no record year (region not recorded yet)")
	T.eq(view.welcomeDecision("odd", "odd", "odd"), "due")
end)

T.test("welcome: game script: a new game is due once; a save AoM was in is skipped; nothing on an unreadable state", function()
	local w = game(1900, nil, { fresh = true })
	w.tick()
	T.eq(slice(w, "aom_window").welcome, "due")
	T.eq(w.logsWith("welcome page due"), 1)
	w.tick(); w.tick()
	T.eq(slice(w, "aom_window").welcome, "due")
	T.eq(w.logsWith("welcome page"), 1, "decided once")
	-- an existing save without AoM, first load in 1934: era records now
	local x = game(1934, nil, { fresh = true })
	x.tick()
	T.eq(slice(x, "era_and_region").recordedYear, 1934)
	T.eq(slice(x, "aom_window").welcome, "due")
	-- a save AoM was in before this version (region recorded in 1903)
	local old = game(1934, nil, { fresh = true })
	old.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1903, decade = 1930 } }, v = { era_and_region = 1 } }
	old.tick()
	T.eq(slice(old, "aom_window").welcome, "skip")
	T.eq(old.logsWith("welcome page skipped"), 1)
	-- a decade already seen
	local seen = game(1934, nil, { fresh = true })
	seen.state.data = { f = { aom_window = { seen = 1930 } }, v = { aom_window = 1 } }
	seen.tick()
	T.eq(slice(seen, "aom_window").welcome, "skip")
	-- unreadable state: no decision written
	local b = game(1900, nil, { fresh = true })
	b.state.get = function() error("not ready") end
	b.tick()
	T.eq(b.state.data, nil)
	-- no year yet with an era record: waits
	local ny = game(1934, nil, { fresh = true })
	ny.state.data = { f = { era_and_region = { region = "europe", recordedYear = 1903 } }, v = { era_and_region = 1 } }
	ny.year = nil
	ny.tick()
	T.eq((slice(ny, "aom_window") or {}).welcome, nil)
end)

T.test("welcome: a new game opens on it first; the decade waits and opens after it is closed; a load shows neither again", function()
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	T.eq(slice(w, "era_and_region").pending.decade, 1900, "the 1900s are due too")
	w.R.render("AoM_Button")
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(w.reactEvents[#w.reactEvents].p.welcome, true, "the welcome, not the decade")
	T.eq(#w.W.added, 1)
	T.eq(t.state().sel.tab, "intro"); T.eq(t.state().sel.page, 1)
	local tree = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	tree = w.R.render("AoM_Window", {})
	T.truthy(hasText(tree, "モビリティの時代へようこそ"))
	T.truthy(hasText(tree, "1900年から2030年代まで"))
	T.eq(t.state().snap.welcome, true)
	T.eq(t.state().snap.pending, nil, "no decade to mark while the welcome is up")
	-- open: no SHOW of either kind
	for _ = 1, 3 do T.eq(w.frame()[view.EV_SHOW], nil) end
	T.eq(#w.W.added, 1)
	-- no Close button on the welcome's pages: the title bar's x
	for pg = 1, 3 do
		t.state().sel.page = pg
		local tr = w.R.render("AoM_Window", {})
		for _, bt in ipairs(footerButtons(tr)) do
			T.eq(hasClass(bt, "aom-close"), false, "page " .. pg .. ": no Close")
			T.truthy(hasClass(bt, "aom-nav"), "page " .. pg .. ": only Back / Next")
		end
	end
	t.state().sel.page = 1
	-- closed by the title bar's x: the welcome only is marked seen
	tree.onClose()
	w.R.runJoins()
	T.eq(#welcomeCommands(w), 1)
	T.eq(welcomeCommands(w)[1].p.decade, nil)
	T.eq(t.state().open, false)
	T.eq(added(w, "AoM_EraPopup"), 0, "the popup waited for the welcome")
	-- the decade comes next, in the popup, before the save has heard of the close
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(w.reactEvents[#w.reactEvents].p.decade, 1900)
	T.eq(#w.W.added, 2)
	T.eq(added(w, "AoM_EraPopup"), 1, "the popup, not the AoM window again")
	T.eq(added(w, "AoM_Window"), 1)
	T.eq(t.state().sel.tab, "intro", "the AoM window's tab is left alone")
	deliver(w)
	T.eq(slice(w, "aom_window").welcome, "seen")
	-- the popup: its snapshot has the decade to mark, not the welcome
	local pt = popupTree(w)
	T.eq(t.state().popup.pending, 1900)
	T.eq(t.state().popup.welcome, nil)
	T.truthy(hasText(pt.content, "1900年代（欧州）　"))
	t.closePopup()
	deliver(w)
	T.eq(slice(w, "aom_window").seen, 1900)
	T.eq(#welcomeCommands(w), 1, "the welcome is not sent again")
	-- a load
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	t.reset()
	w.R.render("AoM_Button")
	T.eq(w.frame()[view.EV_SHOW], nil)
	T.eq(#w.W.added, 2)
end)

T.test("popup: the picture's credit and the button's tooltip, opened by itself and from the era tab's decade button", function()
	-- by itself on a new decade (the 1900s: a tooltip)
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(added(w, "AoM_EraPopup"), 1)
	local tree = popupTree(w)
	local t1900 = texts.decadeText("europe", 1900)
	local credit = creditAfterImage(tree.content)
	T.truthy(credit and credit ~= "", "credit under the picture")
	T.truthy(credit == t1900.imageCredit.ja or credit == t1900.imageCredit.en, credit)
	local tip = popButton(tree.content).meta.tooltip
	T.truthy(tip:find(t1900.buttonTooltip.ja, 1, true) or tip:find(t1900.buttonTooltip.en, 1, true), tostring(tip))
	-- from the AoM window's era tab: the 1920s (no tooltip) and the 1910s (one)
	local x = game(1934)
	local u = x.ui()
	u.reset()
	x.tick()
	x.state.data.f.aom_window.seen = 1930
	x.state.data.f.era_and_region.recordedYear = 1900
	x.R.render("AoM_Button")
	x.frame()
	u.open("era")
	x.R.render("AoM_Window", {})
	for _, fn in ipairs(x.R.mounts) do fn() end
	local win = x.R.render("AoM_Window", {})
	local buttons = {}
	for _, c in ipairs(winScroll(win).content.layout.children) do
		if c.w == "BoxLayout" then
			for _, b in ipairs(c.children) do if b.w == "Button" then buttons[#buttons + 1] = b end end
		end
	end
	buttons[3].onClick()
	T.eq(u.state().popupDecade, 1920)
	local pt = popupTree(x)
	local t1920 = texts.decadeText("europe", 1920)
	credit = creditAfterImage(pt.content)
	T.truthy(credit == t1920.imageCredit.ja or credit == t1920.imageCredit.en, tostring(credit))
	T.eq(popButton(pt.content).meta.tooltip, nil, "the 1920s: the line quotes no one, no tooltip")
	buttons[2].onClick()
	T.eq(u.state().popupDecade, 1910)
	pt = popupTree(x)
	local t1910 = texts.decadeText("europe", 1910)
	tip = popButton(pt.content).meta.tooltip
	T.truthy(tip:find(t1910.buttonTooltip.ja, 1, true) or tip:find(t1910.buttonTooltip.en, 1, true), tostring(tip))
	credit = creditAfterImage(pt.content)
	T.truthy(credit == t1910.imageCredit.ja or credit == t1910.imageCredit.en, tostring(credit))
end)

T.test("welcome: shown but not closed: again after a load, not in the same session; a save AoM was in goes straight to the decade", function()
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(#w.W.added, 1)
	-- a load before closing it
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	t.reset()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(w.reactEvents[#w.reactEvents].p.welcome, true, "again after the load")
	-- an old save: no welcome
	local x = game(1934, nil, { fresh = true })
	x.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1903, decade = 1920 } }, v = { era_and_region = 1 } }
	local tx = x.ui()
	tx.reset()
	x.year = 1934
	x.tick()
	T.eq(slice(x, "aom_window").welcome, "skip")
	x.R.render("AoM_Button")
	x.frame()
	T.eq(x.reactEvents[#x.reactEvents].p.decade, 1930)
	T.eq(tx.state().popupDecade, 1930)
	T.eq(tx.state().open, false, "the popup only")
	-- before the game script has decided: neither opens
	local u = game(1900, nil, { fresh = true })
	local tu = u.ui()
	tu.reset()
	u.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1900, pending = { decade = 1900, region = "europe" } } }, v = { era_and_region = 1 } }
	u.R.render("AoM_Button")
	T.eq(u.frame()[view.EV_SHOW], nil, "undecided: the decade waits")
	T.eq(#u.W.added, 0)
end)

T.test("welcome: a window already open is pulled to it; one gone without onClose lets the decade go on at the next TICK", function()
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.R.render("AoM_Button")
	w.frame()
	-- the player opened the window before the first decision
	w.R.render("AoM_Button").children[1].onValueChange(1)
	w.R.render("AoM_Window", {})
	t.state().sel.tab = "speed"
	w.tick()
	w.frame()
	T.eq(t.state().sel.tab, "intro", "pulled to the welcome")
	T.eq(#w.W.added, 1)
	T.eq(t.state().welcomeOpen, true)
	-- gone without onClose
	w.R.render("AoM_Button")
	for _, fn in ipairs(w.R.unmounts) do fn() end
	T.eq(t.state().welcomeUnsent, true)
	T.eq(#welcomeCommands(w), 0, "not marked seen: comes again after a load")
	local fired = w.frame()
	T.eq(t.state().welcomeUnsent, false, "told on the TICK")
	fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(w.reactEvents[#w.reactEvents].p.decade, 1900)
end)

T.test("welcome: pages: heading, Next / Back, the page count; clamped; turning a page redraws", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input())
	local intro = snap.tabs[1]
	T.eq(intro.key, "intro"); T.eq(intro.title, "はじめに")
	T.eq(#intro.pages, 3)
	T.eq(intro.pages[2].label, "2 / 3")
	T.truthy(intro.blocks == intro.pages[1].blocks)
	local clicks = {}
	local cb = { onPage = function(n) clicks[#clicks + 1] = n end }
	-- the page turning: the footer under the scroll area, Back and Next
	-- apart at the two ends (base's mission window), the count between
	-- spacers; the spacers left out here
	local function nav(tree)
		local mid = {}
		for _, k in ipairs(winFooter(tree).layout.children) do
			if not hasClass(k, "aom-spacer") then mid[#mid + 1] = k end
		end
		return { children = mid }
	end
	local tree = winOf(b, snap, { tab = "intro", page = 1 }, cb)
	T.truthy(hasText(tree, "モビリティの時代へようこそ"))
	local foot = winFooter(tree)
	T.truthy(hasClass(foot, "aom-footer"), "the footer row")
	local fk = foot.layout.children
	T.eq(#fk, 5, "Back, spacer, count, spacer, Next")
	T.truthy(hasClass(fk[1], "aom-prev") and hasClass(fk[5], "aom-next"), "Back left, Next right")
	T.truthy(hasClass(fk[2], "aom-spacer") and hasClass(fk[4], "aom-spacer"))
	for _, bt in ipairs(footerButtons(tree)) do T.eq(hasClass(bt, "aom-close"), false, "no Close button") end
	-- not in the scroll area any more (it moved with the text's length)
	local page = winScroll(tree).content.layout
	for _, x in ipairs(page.children) do T.eq(hasClass(x, "aom-page-count"), false) end
	local n1 = nav(tree)
	T.eq(#n1.children, 3, "page 1: Back (greyed), count and Next: nothing moves from page to page")
	-- enabled for its tooltip (the game shows none over a disabled one),
	-- greyed by the class disabled, its text disabled
	T.eq(n1.children[1].meta.enabled, true, "no page before the first: greyed, its tooltip shown")
	T.truthy(hasClass(n1.children[1], "disabled"))
	T.eq(n1.children[1].content.meta.enabled, false)
	T.eq(hasClass(n1.children[3], "disabled"), false, "Next can be pressed")
	T.eq(n1.children[3].content.meta.enabled, nil)
	n1.children[1].onClick()
	T.eq(#clicks, 0, "a greyed Back does nothing")
	T.eq(n1.children[2].text, "1 / 3")
	T.truthy(hasClass(n1.children[2], "aom-page-count"))
	T.eq(n1.children[3].content.text, "次へ")
	T.eq(n1.children[3].meta.enabled, true)
	T.truthy(hasClass(n1.children[3], "aom-next"))
	-- Next base's primary, Back its secondary (the UI review 13: plain ones read as text)
	T.truthy(hasClass(n1.children[3], "primary"), "Next: base's primary button")
	T.truthy(hasClass(n1.children[1], "secondary"), "Back: base's secondary button")
	T.truthy(hasClass(n1.children[3].content, "font-scale-body"))
	n1.children[3].onClick()
	T.eq(clicks[1], 2)
	tree = winOf(b, snap, { tab = "intro", page = 2 }, cb)
	T.truthy(hasText(tree, "基本の考え方"))
	local n2 = nav(tree)
	T.eq(#n2.children, 3)
	T.eq(n2.children[1].content.text, "戻る")
	T.truthy(hasClass(n2.children[1], "aom-prev"))
	T.truthy(hasClass(n2.children[1], "secondary"), "Back: base's secondary button")
	n2.children[1].onClick()
	T.eq(clicks[2], 1)
	local n3 = nav(winOf(b, snap, { tab = "intro", page = 3 }, cb))
	T.eq(#n3.children, 3, "last page: Back, count and a greyed Next")
	T.eq(n3.children[2].text, "3 / 3")
	T.eq(n3.children[3].meta.enabled, true, "greyed, its tooltip shown")
	T.truthy(hasClass(n3.children[3], "disabled"))
	T.truthy(hasClass(n3.children[3], "primary")); T.truthy(hasClass(n3.children[3], "aom-nav"))
	-- why it is greyed, in its tooltip as every AoM button's (D-20261117-45)
	T.eq(n3.children[3].meta.tooltip, "最後のページです")
	T.eq(n3.children[1].meta.tooltip, nil, "Back can be pressed: no reason")
	T.eq(n1.children[1].meta.tooltip, "最初のページです")
	n3.children[3].onClick()
	T.eq(#clicks, 2, "a greyed Next does nothing")
	T.truthy(hasText(winOf(b, snap, { tab = "intro", page = 3 }, cb), "AoM ボタン"))
	-- clamped / odd pages
	T.eq(ui.pageOf(intro, { page = 99 }), 3)
	T.eq(ui.pageOf(intro, { page = 0 }), 1)
	T.eq(ui.pageOf(intro, { page = "x" }), 1)
	T.eq(ui.pageOf(intro, nil), 1)
	T.eq(ui.pageOf(tabByKey(snap, "speed"), { page = 2 }), nil, "a plain tab has no pages")
	T.eq(ui.pageOf(nil, nil), nil)
	T.eq(ui.pageOf({ pages = {} }, { page = 1 }), nil)
	-- a single page: no nav row
	local one = { key = "intro", title = "x", pages = { { blocks = { { kind = "p", text = "only" } }, label = "1 / 1" } } }
	local c = ui.tabContent(b, snap, one, cb, { page = 1 })
	T.eq(#c.children, 1)
	T.eq(#ui.pageNav(b, snap, one, 1, cb), 0)
	-- one page or a plain tab: no footer row, the taller scroll area keeps
	-- the window's height (the UI review B5)
	T.eq(winFooter(winOf(b, { tabs = { one } }, { tab = "intro", page = 1 }, cb)), nil)
	local sp = winOf(b, snap, { tab = "speed" }, cb)
	T.eq(winFooter(sp), nil, "no footer on a rule tab")
	-- the window: Next turns the page in a new tree
	local w = game(1900)
	local t = w.ui()
	t.reset()
	t.open("intro")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local win = w.R.render("AoM_Window", {})
	T.eq(winTabs(win).value, "intro", "the welcome tab first")
	nav(win).children[3].onClick()
	T.eq(t.state().sel.page, 2)
	T.eq(w.R.states["AoM_Window#2"].v, 1, "a redraw asked for")
	win = w.R.render("AoM_Window", {})
	T.truthy(hasText(win.content, "基本の考え方"))
end)

T.test("welcome: paragraphs of features that are off or missing are left out; a page with none goes; no window: no tab", function()
	local function all(snap)
		local t = {}
		for _, p in ipairs(snap.tabs[1].pages) do t[#t + 1] = pageText(p) end
		return table.concat(t, "\n")
	end
	local on = view.snapshot(input({ isOn = function() return true end }))
	local s = all(on)
	for _, needle in ipairs({ "期待速度より速く着くほど", "町の公害が多いほど下がります", "産業ウィンドウから増産を付けると", "文化圏", "10年ごとの時代紹介", "「赤字の路線」", "AoM ボタン", "オン／オフ" }) do
		T.truthy(s:find(needle, 1, true), needle)
	end
	T.eq(s:find("敵は自家用車", 1, true), nil, "no tagline")
	-- off: the paragraph goes, the rule tab still lists the feature as off
	local someOff = view.snapshot(input({ isOn = function(id)
		if id == "passenger_speed_xp" or id == "exposure_pollution_rating" then return false end
		return true
	end }))
	s = all(someOff)
	T.eq(s:find("期待速度より速く着くほど", 1, true), nil)
	T.eq(s:find("町の公害が多いほど下がります", 1, true), nil)
	T.truthy(s:find("産業ウィンドウから増産を付けると", 1, true))
	T.eq(blocks(tabByKey(someOff, "speed"), "feature")[1].state, "オフ")
	-- every feature of page 2 off: two pages
	local only = view.snapshot(input({ isOn = function(id) if id == "aom_window" then return true end return false end }))
	T.eq(#only.tabs[1].pages, 2)
	T.eq(only.tabs[1].pages[2].label, "2 / 2")
	T.truthy(pageText(only.tabs[1].pages[2]):find("どこを見ればよいか", 1, true))
	-- the money line needs prices or ageing: without both it goes, with one it stays
	T.eq(pageText(only.tabs[1].pages[2]):find("お金が減っていくとき", 1, true), nil)
	local ageing = view.snapshot(input({ isOn = function(id) return id == "aom_window" or id == "vehicle_aging" end }))
	T.truthy(pageText(ageing.tabs[1].pages[3]):find("お金が減っていくとき", 1, true))
	-- the window itself not in the index: no welcome tab
	T.eq(#view.snapshot(input({ isOn = function() return nil end })).tabs, 0)
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end }))
	T.eq(en.tabs[1].title, "Getting started")
	T.truthy(pageText(en.tabs[1].pages[1]):gsub("\n", " "):find("1900 to the 2030s", 1, true))
	T.eq(en.nav.next, "Next")
	-- the welcome flag only when asked
	T.eq(view.snapshot(input()).welcome, nil)
	T.eq(view.snapshot(input({ welcome = true })).welcome, true)
end)

T.test("welcome: small headings on page 2: over their rows, gone with the last of them, the page gone with all", function()
	local function page2(isOn, lang)
		return view.introTab({ lang = lang, isOn = isOn, tr = function(_, _, fb) return tr(nil, nil, fb, lang or "ja") end },
			function(k) return tr(nil, nil, tabs.UI[k], lang or "ja") end)
	end
	-- the page as lines: "#" a small heading, else a row's condition
	local function lines(page)
		local out = {}
		for _, blk in ipairs(page.blocks) do
			if blk.kind == "sub" then out[#out + 1] = "#" .. blk.text
			elseif blk.kind == "rule" then out[#out + 1] = blk.cond end
		end
		return table.concat(out, "/")
	end
	local SPEED = "#速達性/期待速度/特急料金/生鮮貨物"
	local POLLUTION = "#公害への対策/町の公害の評価/産業の公害対策/車両の公害"
	local ERA = "#時代で変わる戦略/期待速度と公害の感度/物価と人件費/車両の経年劣化"
	local MORE = "#そのほか/産業の増産/新しい産業"
	local on = page2(function() return true end)
	T.eq(#on.pages, 3)
	T.eq(lines(on.pages[2]), table.concat({ SPEED, POLLUTION, ERA, MORE }, "/"))
	T.eq(on.pages[2].blocks[1].kind, "h", "the page's own heading first")
	T.truthy(lines(page2(function() return true end, "en").pages[2]):find("^#Fast trips/Expected speed/"))
	-- every row under one heading off: that heading goes, the others stay
	local function without(...)
		local off = {}
		for _, id in ipairs({ ... }) do off[id] = true end
		return page2(function(id) return not off[id] end)
	end
	T.eq(lines(without("passenger_speed_xp", "express_fare", "cargo_freshness").pages[2]), table.concat({ POLLUTION, ERA, MORE }, "/"), "the first")
	T.eq(lines(without("era_and_region", "price_index", "vehicle_aging").pages[2]), table.concat({ SPEED, POLLUTION, MORE }, "/"), "one between")
	T.eq(lines(without("industry_upgrades", "industry_unlock").pages[2]),
		table.concat({ SPEED, "#公害への対策/町の公害の評価/車両の公害", ERA }, "/"), "the last: no heading left at the page's end")
	-- its first row off only: the heading over the next one, once
	T.eq(lines(without("passenger_speed_xp").pages[2]), table.concat({ "#速達性/特急料金/生鮮貨物", POLLUTION, ERA, MORE }, "/"))
	-- one feature on alone: the rows it brings on pages 1 and 2 (the first
	-- page's always there: its text; page 2 only with a row)
	for id, want in pairs({
		passenger_speed_xp = { "速達性", "#速達性/期待速度" },
		express_fare = { "", "#速達性/特急料金" },
		cargo_freshness = { "", "#速達性/生鮮貨物" },
		exposure_pollution_rating = { "", "#公害への対策/町の公害の評価" },
		industry_upgrades = { "公害への対策", "#公害への対策/産業の公害対策/#そのほか/産業の増産" },
		vehicle_emissions = { "", "#公害への対策/車両の公害" },
		era_and_region = { "時代で変わる戦略", "#時代で変わる戦略/期待速度と公害の感度" },
		price_index = { "", "#時代で変わる戦略/物価と人件費" },
		vehicle_aging = { "", "#時代で変わる戦略/車両の経年劣化" },
		industry_unlock = { "", "#そのほか/新しい産業" },
	}) do
		local alone = page2(function(x) return x == id end)
		T.eq(#alone.pages, 3, id)
		T.eq(lines(alone.pages[1]), want[1], id)
		T.eq(lines(alone.pages[2]), want[2], id)
	end
	-- all off: no page of headings alone
	local none = page2(function() return false end)
	T.eq(#none.pages, 2)
	for _, p in ipairs(none.pages) do
		for _, blk in ipairs(p.blocks) do T.truthy(blk.kind ~= "sub" and blk.text ~= "基本の考え方", tostring(blk.text)) end
	end
	-- drawn as the rule tabs' group titles, a box of rows under each
	local tree = winOf(mockBuiltin(), view.snapshot(input({ isOn = function() return true end })), { tab = "intro", page = 2 }, {})
	local subs, boxes = {}, 0
	eachWidget(tree, function(x)
		if x.w == "TextView" and hasClass(x, "aom-subtitle") then subs[#subs + 1] = x.text end
		if hasClass(x, "aom-rule-box") then boxes = boxes + 1 end
	end)
	T.eq(table.concat(subs, "/"), "速達性/公害への対策/時代で変わる戦略/そのほか")
	T.eq(boxes, 4)
end)

T.test("welcome: every text has its key in F.strings, and no key is left over", function()
	for _, lang in ipairs({ "ja", "en" }) do
		local asked = {}
		local tab = view.introTab({ lang = lang, isOn = function() return true end, tr = function(_, key, fb)
			asked[key] = true
			local t = f.strings[key]
			T.truthy(t and t[lang] and t[lang] ~= "", "no text for " .. key)
			T.eq(t[lang], fb[lang], key)
			return t[lang]
		end }, function(k) return tr(nil, nil, tabs.UI[k], lang) end)
		T.eq(#tab.pages, 3)
		for k in pairs(f.strings) do
			if k:find("^intro_p") then T.truthy(asked[k], k .. " is shown nowhere") end
		end
	end
end)

T.test("welcome: strings, odd events: seen with the welcome only, closed is not taken back by shown", function()
	T.truthy(f.strings.tab_intro and f.strings.intro_p1_heading and f.strings.intro_p2_1 and f.strings.intro_p2_2_cond and f.strings.intro_p2_2_res and f.strings.intro_p3_3)
	T.eq(f.strings.intro_p3_2.needs, nil, "only ja / en")
	T.eq(f.strings.intro_p3_2.item, nil)
	T.eq(#T.registry.validate(f, "aom_window"), 0)
	for k, v in pairs(f.strings) do
		if k:find("^intro_") then
			T.eq((v.ja .. v.en):find("自家用車", 1, true), nil, k)
			T.eq((v.ja .. v.en):find("1850", 1, true), nil, k)
		end
	end
	local w = game(1900, nil, { fresh = true })
	local s = w.script()
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { welcome = true })
	T.eq(slice(w, "aom_window").welcome, "seen")
	T.eq(slice(w, "aom_window").seen, nil)
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { welcome = "yes" })
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, {})
	T.eq(slice(w, "aom_window").welcome, "seen")
	-- a later decision does not undo it
	w.tick()
	T.eq(slice(w, "aom_window").welcome, "seen")
	-- both in one command
	local x = game(1900, nil, { fresh = true })
	x.script().handleEvent(nil, x.state, "", view.UI_ID, view.EV_SEEN, { decade = 1900, welcome = true })
	T.eq(slice(x, "aom_window").seen, 1900); T.eq(slice(x, "aom_window").welcome, "seen")
	-- the GUI script's welcome marks
	local g = x.gui
	local function shown(p) return g.guiHandleEvent(nil, x.state, x.guiState, "", view.UI_ID, view.EV_SHOWN, p) end
	T.eq(shown({ welcome = "shown" }).welcome, "shown")
	T.eq(shown({ welcome = "closed" }).welcome, "closed")
	T.eq(shown({ welcome = "shown" }).welcome, "closed", "not taken back")
	T.eq(shown({ welcome = "odd" }), nil)
	T.eq(shown(nil), nil)
end)

T.test("welcome review fixes: an undecided welcome holds a decade a few looks only; a load waits again", function()
	local u = game(1900, nil, { fresh = true })
	local tu = u.ui()
	tu.reset()
	-- the game script never decides (no aom_window update in this save)
	u.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1900, pending = { decade = 1900, region = "europe" } } }, v = { era_and_region = 1 } }
	u.R.render("AoM_Button")
	local shows = 0
	for _ = 1, 9 do shows = shows + (u.frame()[view.EV_SHOW] or 0) end
	T.eq(shows, 0, "waits")
	shows = 0
	for _ = 1, 2 do shows = shows + (u.frame()[view.EV_SHOW] or 0) end
	T.eq(shows, 1, "then the decade goes on")
	T.eq(u.reactEvents[#u.reactEvents].p.decade, 1900)
	-- a load: the GUI state is new, the wait starts again
	u.guiState = T.mock.engineState()
	u.gui = u.script()
	tu.reset()
	u.R.render("AoM_Button")
	T.eq(u.frame()[view.EV_SHOW], nil)
end)

T.test("welcome review fixes: a tab click redraws; closing puts the welcome back on page 1; neutral wording", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	t.open("intro")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local win = w.R.render("AoM_Window", {})
	local before = w.R.states["AoM_Window#2"].v
	winTabs(win).onValueChange("speed")
	T.eq(t.state().sel.tab, "speed")
	T.eq(w.R.states["AoM_Window#2"].v, before + 1, "a redraw asked for")
	t.state().sel.page = 3
	t.close()
	T.eq(t.state().sel.page, 1)
	for k, v in pairs(f.strings) do
		-- the slogan (D-20261116-11), not the verb: the page's "beat the
		-- expected speed" is the approved wording (D-20261225-12)
		if k:find("^intro_") then T.eq(v.en:lower():find("beat the car", 1, true), nil, k) end
	end
	-- the era row holds whatever the notice setting is: it names the tab,
	-- and does not say that an introduction opens by itself
	T.truthy(f.strings.intro_p2_10_res.ja:find("10年ごとの時代紹介で確認できます（「時代と文化圏」）", 1, true))
	T.eq(f.strings.intro_p2_10_res.ja:find("開きます", 1, true), nil)
end)

------------------------------------------------------------------------
-- why paragraphs, wording, the building level table
------------------------------------------------------------------------

T.test("economy hints: the mod's added costs are not in vanilla's balance of a line, where the balance with them stands, while one of their features is in the index", function()
	-- no subsidy in it (transit_subsidy is off and hidden, D-20261126-21)
	local want = "この MOD の上乗せの費用は、バニラの路線ごとの収支には入りません。乗務員の固定費と経年劣化を引いた収支は、「統計」タブの路線の表で見られます。"
	local function hints(isOn)
		local t = {}
		for _, b in ipairs(blocks(tabByKey(view.snapshot(input({ isOn = isOn })), "economy"), "hint")) do t[#t + 1] = b.text end
		return t
	end
	local function has(list)
		for _, h in ipairs(list) do if h == want then return true end end
		return false
	end
	local all = hints(function() return true end)
	T.truthy(has(all), "all on")
	-- the first hint (D-20261225-12)
	T.eq(all[1], want)
	T.eq(tabs.strings().tab_economy_hint1.ja, want)
	T.eq(tabs.strings().tab_economy_hint1.en, "This mod's added costs are not in vanilla's balance of a line. The line tables on the \"Statistics\" tab show the balance after crew cost and ageing.")
	T.eq(tabs.strings().tab_economy_hint1.en:find("subsid", 1, true), nil)
	T.eq(has(hints(function(x) if x == "transit_subsidy" then return true end return nil end)), false, "transit_subsidy alone: not one of them")
	for _, id in ipairs({ "price_index", "vehicle_aging" }) do
		T.truthy(has(hints(function(x) if x == id then return false end return nil end)), id .. " alone (even off)")
	end
	T.eq(has(hints(function(x) if x == "rank_fare_off" then return true end return nil end)), false, "none of them in the index")
	-- the crew cost's hint, the second: price_index's own
	want = tabs.strings().tab_economy_hint2.ja
	T.eq(want, "乗務員の固定費は1台ごとにかかります。大きな車両や長い列車でまとめて運ぶと、割安になります。使わない車両は売りましょう。")
	T.eq(tabs.strings().tab_economy_hint2.en, "The crew cost is charged per vehicle, so carrying more at once in large vehicles or long trains works out cheaper. Sell the vehicles you do not use.")
	T.eq(all[2], want)
	T.eq(has(hints(function(x) if x == "price_index" then return nil end return true end)), false, "no price_index in the mod: no crew cost, no hint")
	T.truthy(has(hints(function(x) if x == "vehicle_aging" then return nil end return true end)), "no vehicle_aging in the mod: it stays")
end)

T.test("parts: each rule tab reads background, rules, values, hints, then its features; a part with nothing goes", function()
	local all = view.snapshot(input({ isOn = function() return true end, year = 1955,
		-- (vanilla's inflation at "None": the setting's row without the graph)
		inflation = require("hummer_age_of_mobility::/core/price_index.lua").rates(1), models = { speed = psxModel } }))
	local headings = { speed = "この MOD での決まり", pollution = "この MOD での決まり", growth = "この MOD での決まり", economy = "この MOD での決まり", era = "この MOD での決まり" }
	for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
		local tab = tabByKey(all, key)
		-- the part headings in their order
		local hs = {}
		for _, b in ipairs(blocks(tab, "h")) do hs[#hs + 1] = b.text end
		local order = table.concat(hs, "|")
		local want = (key == "growth" and "町ごとの値（評価の低い順）|" or "") .. "背景|" .. headings[key] .. "|" .. (key == "growth" and "" or "今のゲームでの値（1955年）|") .. (key == "era" and "時代紹介|" or "") .. "ヒント|この画面の機能"
		T.eq(order, want, key)
		-- (growth: under the towns' heading and its line, D-20261225-04)
		local first = key == "growth" and 3 or 1
		T.eq(tab.blocks[first].kind, "h", key .. ": the background's heading first")
		T.eq(tab.blocks[first + 1].kind, "sub", key .. ": then the background's first small heading")
		T.eq(tab.blocks[first + 2].kind, "why", key .. ": then a why paragraph")
		-- every why before the first rule, every rule before the values
		local firstRule, lastWhy, lastRule, nowAt, firstHint, lastHint, featAt = nil, 0, 0, nil, nil, 0, nil
		for i, b in ipairs(tab.blocks) do
			if b.kind == "why" then lastWhy = i end
			if b.kind == "rule" then firstRule = firstRule or i; lastRule = i end
			if b.kind == "h" and b.text:find("今のゲームでの値", 1, true) then nowAt = i end
			if b.kind == "hint" then firstHint = firstHint or i; lastHint = i end
			if b.kind == "h" and b.text == "この画面の機能" then featAt = i end
		end
		T.truthy(firstRule and lastWhy < firstRule, key .. ": background before the rules")
		-- (growth has its values at the top)
		if key == "growth" then T.eq(nowAt, nil); nowAt = lastRule end
		T.truthy(nowAt and lastRule <= nowAt, key .. ": rules before the values")
		if firstHint then T.truthy(firstHint > nowAt and lastHint < featAt, key .. ": hints after the values, before the features") end
		for i = featAt + 1, #tab.blocks do T.eq(tab.blocks[i].kind, "feature", key .. ": only features at the end") end
		-- a feature line is its name and state only: the rules are the rows
		for _, fb in ipairs(blocks(tab, "feature")) do T.eq(fb.text, nil, key .. ": " .. fb.name) end
		-- a rule row: condition and result, both without a raw {n}
		for _, r in ipairs(blocks(tab, "rule")) do
			T.truthy(r.cond ~= "" and r.res ~= "", key)
			T.eq((r.cond .. r.res):find("{%d}"), nil, key .. ": " .. r.text)
			T.eq(r.arrow, "→")
		end
	end
	-- the speed tab: the approved paragraphs in their places (the plan's
	-- order: what sets expectations, S-B1, S-B2, how the table was made)
	local sp = tabByKey(all, "speed")
	T.truthy(blocks(sp, "why")[1].text:find("東京〜大阪も、1950年代には特急で7〜8時間", 1, true))
	T.eq(blocks(sp, "why")[2].text, tabs.BACKGROUNDS.TEXTS["S-B1"].ja)
	T.eq(blocks(sp, "why")[3].text, tabs.BACKGROUNDS.TEXTS["S-B2"].ja)
	-- pollution: an approved paragraph needs its feature in the index
	local function whys(snap, key)
		local t = {}
		for _, b in ipairs(blocks(tabByKey(snap, key), "why")) do t[#t + 1] = b.text end
		return (table.concat(t, ""):gsub("\n", ""))
	end
	T.truthy(whys(all, "pollution"):find("自動的な拡張はバニラと同じにしました", 1, true))
	-- D-20261118-23: the extension is back, no paragraph says it was removed
	T.eq(whys(all, "pollution"):find("廃止", 1, true), nil)
	local noExtend = view.snapshot(input({ isOn = function(id) if id == "industry_auto_extend_off" then return nil end return true end }))
	T.eq(whys(noExtend, "pollution"):find("自動的な拡張はバニラと同じ", 1, true), nil)
	T.truthy(whys(noExtend, "pollution"):find("公害の感度", 1, true))
	-- the rating is vanilla's again (D-20261118-01): no paragraph says where industry stands matters
	T.eq(whys(all, "pollution"):find("ほとんど変わりませんでした", 1, true), nil)
	-- a feature that is off keeps its background (the tab explains the rule with its state)
	local off = view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" then return false end return true end }))
	T.truthy(whys(off, "economy"):find("運賃収入が少しずつ下がる", 1, true))
	-- a tab whose features are all missing but one: no hints part when no hint is for it
	local only = view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" then return true end return nil end }))
	local oe = tabByKey(only, "economy")
	local hs = {}
	for _, b in ipairs(blocks(oe, "h")) do hs[#hs + 1] = b.text end
	-- (rank_fare_off has no value rows: no values heading over nothing)
	T.eq(table.concat(hs, "|"), "背景|この MOD での決まり|この画面の機能")
	-- shown in the ui: the background's heading, its small heading (the
	-- window's existing subtitle), then the why in its own class
	local tree = winOf(mockBuiltin(), all, { tab = "economy" }, {})
	local page = winScroll(tree).content.layout.children
	T.eq(classesOf(page[1])[1], "aom-section-title")
	T.eq(classesOf(page[2])[1], "aom-subtitle")
	T.eq(classesOf(page[3])[1], "aom-why")
	-- a rule row: condition, arrow, result side by side
	-- (in the group's box, a line between rows: the UI review A1)
	local rowFound, boxFound
	eachWidget(winScroll(tree), function(c)
		if c.w == "Component" and classesOf(c)[1] == "aom-rule-box" then boxFound = boxFound or c end
		if not rowFound and c.w == "BoxLayout" and c.children and c.children[2] and classesOf(c.children[2])[1] == "aom-rule-arrow" then rowFound = c end
	end)
	T.truthy(boxFound, "a rule box")
	T.truthy(rowFound, "a rule row")
	T.eq(classesOf(rowFound.children[1])[1], "aom-rule-cond"); T.eq(classesOf(rowFound.children[3])[1], "aom-rule-res")
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	T.truthy(whys(en, "pollution"):find("In vanilla", 1, true))
	T.eq(blocks(tabByKey(en, "pollution"), "h")[1].text, "Background")
end)

T.test("growth tab: G-W1 in place of the old why; the second why (vanilla happiness, said again) is gone", function()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	local w = blocks(tabByKey(snap, "growth"), "why")
	T.eq(#w, 2, "G-W1 and G-B1")
	T.eq(w[1].text, tabs.BACKGROUNDS.TEXTS["G-W1"].ja)
	T.truthy(w[1].text:find("そのペナルティはバニラと同じく残したうえで", 1, true))
	T.eq(w[2].text, tabs.BACKGROUNDS.TEXTS["G-B1"].ja)
	for _, b in ipairs(w) do
		T.eq(b.text:find("幸福度（住民の満足）の評価が効きます", 1, true), nil, "no second paragraph on vanilla's happiness")
	end
	T.eq(f.strings.tab_growth_why1, nil, "the tab has no paragraph of its own")
	T.eq(f.strings.tab_growth_why2, nil)
	-- G-W1 needs nothing; G-B1 needs prosperity_xp in the index
	local without = view.snapshot(input({ isOn = function(id) if id == "prosperity_xp" then return nil end return true end }))
	local w2 = blocks(tabByKey(without, "growth"), "why")
	T.eq(#w2, 1); T.eq(w2[1].text, tabs.BACKGROUNDS.TEXTS["G-W1"].ja)
	for k, v in pairs(f.strings) do T.eq(v.ja:find("変えない", 1, true), nil, k) end
end)

T.test("backgrounds: read from backgrounds.lua by id; a missing file or paragraph leaves the tab's own, nothing breaks", function()
	-- the approved file: every tab id it has is placed once, in a tab of its own key
	local placed = {}
	for _, t in ipairs(tabs.TABS) do
		for _, p in ipairs(t.background) do
			if p.bg then
				T.eq(placed[p.bg], nil, p.bg .. " placed once")
				placed[p.bg] = t.key
				T.eq(tabs.BACKGROUNDS.TAB[p.bg], t.key, p.bg .. ": in the tab it was written for")
			end
		end
	end
	for _, p in ipairs(tabs.INTRO.pages[1].paras) do if p.bg then placed[p.bg] = "intro" end end
	for _, id in ipairs(tabs.BACKGROUNDS.ORDER) do T.truthy(placed[id], id .. " is shown somewhere") end
	-- strings carry them under their keys, ja / en only
	T.eq(f.strings[tabs.bgKey("S-B1")].ja, tabs.BACKGROUNDS.TEXTS["S-B1"].ja)
	T.eq(tabs.bgKey("S-B1"), "bg_s_b1")
	T.eq(#T.registry.validate(f, "aom_window"), 0)
	-- a small stand-in file: its text is the one shown
	local fake = { TEXTS = { ["S-B1"] = { ja = "作り物の背景", en = "A stand-in" } } }
	local snap = view.snapshot(input({ backgrounds = fake, tr = function(id, key, fb) return tr(id, key, fb, "ja") end }))
	local w = blocks(tabByKey(snap, "speed"), "why")
	T.eq(w[2].text, "作り物の背景")
	T.eq(#w, 3, "S-B2 missing from it: left out, the tab's own two stay")
	-- no file at all (false), or one that does not load: the own paragraphs only, the window still builds
	for _, bgs in ipairs({ false, tabs.loadBackgrounds("hummer_age_of_mobility::/features/aom_window/no_such_file.lua") or false }) do
		local none = view.snapshot(input({ isOn = function() return true end, backgrounds = bgs }))
		local g = tabByKey(none, "growth")
		T.eq(#blocks(g, "why"), 0, "growth has only approved paragraphs")
		T.eq(blocks(g, "h")[2].text, "この MOD での決まり", "no background heading over nothing")
		T.eq(#blocks(tabByKey(none, "speed"), "why"), 3)
		local intro = none.tabs[1].pages[1].blocks
		for _, b in ipairs(intro) do T.truthy(b.kind ~= "why", "no I-B1 without the file") end
		T.truthy(winScroll(winOf(mockBuiltin(), none, { tab = "growth" }, {})), "the window still builds")
	end
	T.eq(tabs.loadBackgrounds("hummer_age_of_mobility::/features/aom_window/no_such_file.lua"), nil)
	-- strings without the file: no bg keys, the rest there
	local st = tabs.strings(false)
	T.eq(st[tabs.bgKey("S-B1")], nil); T.truthy(st.tab_speed_r1_cond)
	-- a paragraph of the wrong shape is left out
	local odd = view.snapshot(input({ backgrounds = { TEXTS = { ["S-B1"] = { ja = 1 } } } }))
	T.eq(#blocks(tabByKey(odd, "speed"), "why"), 2)
	-- the welcome's first page: I-B1 under its heading
	local wp = view.snapshot(input()).tabs[1].pages[1].blocks
	T.eq(wp[1].kind, "image"); T.eq(wp[2].kind, "h"); T.eq(wp[3].kind, "why")
	T.eq(wp[3].text, tabs.BACKGROUNDS.TEXTS["I-B1"].ja)
end)

T.test("wording: vanilla (not the base game), from home to destination, vanilla's pollution rating is the area's total", function()
	for k, v in pairs(f.strings) do
		for _, lang in ipairs({ "ja", "en" }) do
			local t = v[lang]
			T.eq(t:find("本体", 1, true), nil, k)
			T.eq(t:lower():find("base game", 1, true), nil, k)
			T.eq(t:find("戸口", 1, true), nil, k)
			T.eq(t:lower():find("door", 1, true), nil, k)
			T.eq(t:find("敵は自家用車", 1, true), nil, k)
			T.eq(t:find("平均で決まり", 1, true), nil, k)
		end
	end
	local all = view.snapshot(input({ isOn = function() return true end }))
	T.truthy(f.strings.tab_growth_g1.ja:find("（バニラと同じ）", 1, true))
	T.truthy(ruleText(tabByKey(all, "growth"), "late_level_demands"):find("バニラではLv11で止まる需要の枠", 1, true))
	-- J-3: "the same as vanilla", "vanilla's value"; never "as it is in vanilla"
	T.truthy(ruleText(tabByKey(all, "pollution"), "exposure_pollution_rating"):find("現代の水準（バニラと同じ）に届きます", 1, true))
	T.truthy(ruleText(tabByKey(all, "economy"), "vehicle_lifespans"):find("船・飛行機・バスとトラックの耐用年数→船は最低30年", 1, true))
	-- the rail row: the setting as chosen
	-- (the label of the setting as the game gives it, here a stand-in)
	local withLabel = view.snapshot(input({ isOn = function() return true end,
		optionLabel = function(id, key) return id .. "." .. key end }))
	local lt = ruleText(tabByKey(withLabel, "economy"), "vehicle_lifespans")
	T.truthy(lt:find("鉄道の車両と、トラムの動力のない車両の耐用年数→最低vehicle_lifespans.rail_yearsです", 1, true), lt)
	-- the order: rail, then the others; no row that only says "as in vanilla"
	local a1, a2 = lt:find("鉄道の車両", 1, true), lt:find("船・飛行機", 1, true)
	T.truthy(a1 < a2, lt)
	T.eq(#ruleRows(tabByKey(withLabel, "economy"), "vehicle_lifespans"), 2)
	T.eq(lt:find("200", 1, true), nil, lt)
	for k, v in pairs(f.strings) do
		for _, w in ipairs({ "バニラのまま", "バニラどおり", "評価します", "段階", "段ごと" }) do
			-- (「輸送手段ごと」, the statistics tab's mode, is no level; nor is
			-- 「段階的に」, how the sensitivity rises, D-20261225-12)
			T.eq(v.ja:gsub("手段ごと", ""):gsub("段階的に", ""):find(w, 1, true), nil, k .. ": " .. w)
		end
		T.eq(v.ja:find("取り壊", 1, true), nil, k .. ": 撤去")
		T.eq(v.ja:find("物資", 1, true), nil, k .. ": 貨物")
	end
	T.truthy(f.strings.intro_p1_6.ja:find("主な決まり", 1, true))
	T.truthy(f.strings.tab_speed_r2_res.ja:find("家から目的地まで", 1, true))
	T.truthy(f.strings.intro_p2_2_res.ja:find("期待速度より速く着くほど", 1, true))
	-- J-9: what the speed is compared with, said in the bonus row
	T.truthy(f.strings.tab_speed_r1_cond.ja:find("期待速度より速く着く", 1, true), "J-9")
	-- the rating is vanilla's again (D-20261118-01): the rule says so, nothing says homes breathe it
	T.truthy(ruleText(tabByKey(all, "pollution"), "exposure_pollution_rating"):find("バニラと同じく、町の範囲の公害の総量が多いほど下がります", 1, true))
	for k, v in pairs(f.strings) do
		T.eq(v.ja:find("浴び", 1, true), nil, k)
		T.eq(v.en:find("breathe", 1, true), nil, k)
	end
	-- a rule row that only said the background again is gone (J-14)
	T.eq(tabText(tabByKey(all, "pollution")):find("バニラの公害の評価 →", 1, true), nil)
	-- the sensitivity paragraph says what rises before how much
	T.truthy(f.strings.tab_pollution_why1.ja:find("時代とともに住民の公害を見る目が厳しくなるようにしました。上がる量は", 1, true))
	-- the buildings no longer follow the era
	T.eq(f.strings.era_building_row, nil); T.eq(f.strings.era_garbage_row, nil)
	for k, v in pairs(f.strings) do
		T.eq(v.ja:find("古い時代ほど多い", 1, true), nil, k)
		T.eq(v.ja:find("新しい時代ほど多い", 1, true), nil, k)
	end
end)

-- D-20261119-02: no cleaning plant, buffer green or town buildings'
-- pollution (garbage, industrial town buildings); the window says nothing
-- of them, in its paragraphs, rows, hints, tables or strings
T.test("pollution simplified: no cleaning plant, buffer green, garbage or town buildings' pollution in the window's texts, rows and tooltips", function()
	local on = function() return true end
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end, isOn = on }))
		for _, t in ipairs(snap.tabs) do
			local s = tabText(t)
			for _, w in ipairs({ "清掃工場", "緩衝緑地", "ゴミ", "工業地区", "建物の公害", "建物のレベル", "植林",
				"leaning plant", "uffer green", "arbage", "own buildings' pollution", "Building level", "Planted trees" }) do
				T.eq(s:find(w, 1, true), nil, lang .. " " .. tostring(t.key) .. ": " .. w)
			end
			for _, b in ipairs(t.blocks or {}) do
				if b.kind == "table" then T.truthy(b.header[1] ~= "建物のレベル" and b.header[1] ~= "Building level", "no level table") end
			end
		end
	end
	for k, v in pairs(f.strings) do
		for _, w in ipairs({ "清掃工場", "緩衝緑地", "ゴミ", "工業地区", "建物の公害" }) do T.eq(v.ja:find(w, 1, true), nil, k .. ": " .. w) end
		for _, w in ipairs({ "leaning plant", "uffer green", "arbage" }) do T.eq(v.en:find(w, 1, true), nil, k .. ": " .. w) end
	end
	-- the rows' tooltips are drawn apart from the block texts
	for _, t in ipairs(tabs.TABS) do
		for _, g in ipairs(t.groups or {}) do
			for _, r in ipairs(g.rows or {}) do
				for _, part in ipairs({ r.cond, r.res, r.tip, r.tmpl }) do
					for _, w in ipairs({ "清掃工場", "緩衝緑地", "ゴミ", "工業地区", "建物の公害" }) do
						T.eq(type(part) == "table" and part.ja and part.ja:find(w, 1, true) or nil, nil, w)
					end
				end
			end
		end
	end
	-- the paragraphs and the rows that went, by their needs and ids
	for _, t in ipairs(tabs.TABS) do
		for _, p in ipairs(t.background or {}) do
			T.truthy(p.bg ~= "P-B4" and p.bg ~= "P-B5", "P-B4 / P-B5 gone")
			for _, id in ipairs(p.needs or {}) do T.truthy(not id:find("^town_") and id ~= "buffer_green", id) end
		end
		for _, g in ipairs(t.groups or {}) do
			for _, r in ipairs(g.rows or {}) do
				for _, id in ipairs(r.needs or {}) do T.truthy(not id:find("^town_") and id ~= "buffer_green", id) end
			end
		end
		T.truthy(t.rules ~= "levels", "no level table")
	end
	local bgs = tabs.loadBackgrounds()
	T.eq(bgs.TEXTS["P-B4"], nil); T.eq(bgs.TEXTS["P-B5"], nil)
	-- the feature files no longer need the era tables: none of aom_window reads them
	for _, file in ipairs({ "view.lua", "ui.lua", "tabs.lua", "live.lua", "window.script.lua" }) do
		local src = io.open(T.root .. "/content/features/aom_window/" .. file):read("*a")
		T.eq(src:find("ERA_START", 1, true), nil, file)
		T.eq(src:find("ERA_FACTOR", 1, true), nil, file)
		T.eq(src:find("town_building_pollution", 1, true), nil, file)
		T.eq(src:find("town_garbage_pollution", 1, true), nil, file)
	end
end)

T.test("review fixes: a decade opened from its button while the welcome is up is marked seen once the welcome closes", function()
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().welcomeOpen, true)
	-- the player opens the 1900s from the era tab: no pending mark yet
	T.eq(t.openPopup(1900), true)
	popupTree(w)
	T.eq(t.state().popup.pending, nil, "the welcome is still up")
	-- the welcome closes; the SHOW for the 1900s finds the popup open on it
	t.close()
	deliver(w)
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(added(w, "AoM_EraPopup"), 1, "not added again")
	T.eq(t.state().popup.pending, 1900, "read again: now due")
	t.closePopup()
	deliver(w)
	T.eq(slice(w, "aom_window").seen, 1900, "no reopening after a load")
end)

T.test("new game 1900: the welcome first, then the 1900s popup; each marked seen by the player's close, the log says how", function()
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	T.eq(slice(w, "aom_window").welcome, "due")
	T.eq(slice(w, "era_and_region").pending.decade, 1900)
	w.R.render("AoM_Button")
	w.frame()
	T.eq(added(w, "AoM_Window"), 1); T.eq(added(w, "AoM_EraPopup"), 0)
	local tree = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	tree = w.R.render("AoM_Window", {})
	-- the player closes the welcome with the title bar's x
	tree.onClose()
	deliver(w)
	T.eq(slice(w, "aom_window").welcome, "seen")
	T.eq(slice(w, "aom_window").seen, nil, "closing the welcome marks no decade")
	T.eq(w.logsWith("seen recorded: welcome page (seen=none, closed by its window)"), 1)
	-- the 1900s come next, by themselves
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(w.reactEvents[#w.reactEvents].p.decade, 1900)
	T.eq(added(w, "AoM_EraPopup"), 1)
	local pt = popupTree(w)
	popButton(pt.content).onClick()
	deliver(w)
	T.eq(slice(w, "aom_window").seen, 1900)
	T.eq(w.logsWith("seen recorded: decade 1900 (seen=1900, closed by its button)"), 1)
end)

T.test("sweep: a welcome and a 1900s popup closed with all windows are not marked seen and come again after a load", function()
	-- a test save had the welcome and the 1900s seen that nobody had read
	-- (2026-11-16): api.gui.closeAllWindows (Ctrl+1, or an
	-- external development tool) removes them and calls their onClose
	local w = game(1900, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	local tree = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	tree = w.R.render("AoM_Window", {})
	-- the onClose first, the event after it in the same frame
	tree.onClose()
	w.R.fire("closeAllWindows", {})
	deliver(w)
	T.eq(#seenCommands(w), 0, "swept: not marked")
	T.eq(w.logsWith("aom_window: closed with all windows, not marked seen: welcome page (comes again after a load)"), 1)
	-- the decades go on in this session: the 1900s open
	local fired = w.frame()
	T.eq(w.reactEvents[#w.reactEvents].p.decade, 1900)
	T.eq(fired[view.EV_SHOW], 1)
	popupTree(w)
	T.eq(t.state().popup.pending, 1900)
	-- the event first this time, then the popup's onClose
	w.R.fire("closeAllWindows", {})
	t.closePopup("window")
	deliver(w)
	T.eq(#seenCommands(w), 0)
	T.eq(slice(w, "aom_window").seen, nil)
	-- a load: the welcome again, then the 1900s
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	t.reset()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(w.reactEvents[#w.reactEvents].p.welcome, true, "the welcome again")
	tree = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	tree = w.R.render("AoM_Window", {})
	-- a TICK since the sweep: the player's own close (the x) counts again
	tree.onClose()
	deliver(w)
	T.eq(slice(w, "aom_window").welcome, "seen")
	w.frame()
	T.eq(w.reactEvents[#w.reactEvents].p.decade, 1900, "the 1900s again")
	popupTree(w)
	t.closePopup("button")
	deliver(w)
	T.eq(slice(w, "aom_window").seen, 1900)
end)

T.test("sweep: the popup's own button is always the player's; the next TICK clears a sweep", function()
	-- other mods fire closeAllWindows too (a vehicle window mod on each
	-- reopening, an undo mod on each undo)
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	popupTree(w)
	T.eq(t.state().popup.pending, 1900)
	w.R.fire("closeAllWindows", {})
	t.closePopup("button")
	deliver(w)
	T.eq(slice(w, "aom_window").seen, 1900, "the button counts during a sweep")
	-- a sweep, then a TICK, then the x: counts
	local x = game(1900)
	local tx = x.ui()
	tx.reset()
	x.tick()
	x.R.render("AoM_Button")
	x.frame()
	popupTree(x)
	x.R.fire("closeAllWindows", {})
	local fired = x.frame()
	T.truthy(fired[view.EV_TICK], "a TICK came")
	tx.closePopup("window")
	deliver(x)
	T.eq(slice(x, "aom_window").seen, 1900)
	T.eq(x.logsWith("closed by its window"), 1)
end)

T.test("AoM in a running save: new to it, the welcome then its decade; there before, the decade only", function()
	-- added to a save in 1940: no AoM record, the region recorded now
	-- (a first decade is introduced only in a year ending in 0)
	local a = game(1940, nil, { fresh = true })
	local ta = a.ui()
	ta.reset()
	a.tick()
	T.eq(slice(a, "aom_window").welcome, "due")
	a.R.render("AoM_Button")
	a.frame()
	T.eq(a.reactEvents[#a.reactEvents].p.welcome, true)
	T.eq(added(a, "AoM_EraPopup"), 0, "the decade waits")
	ta.close()
	deliver(a)
	a.frame()
	T.eq(a.reactEvents[#a.reactEvents].p.decade, 1940)
	T.eq(added(a, "AoM_EraPopup"), 1)
	-- AoM there before (region recorded in 1903, a decade seen): no welcome
	local b = game(1934, nil, { fresh = true })
	b.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1903, decade = 1920 }, aom_window = { seen = 1920 } }, v = { era_and_region = 1, aom_window = 1 } }
	local tb = b.ui()
	tb.reset()
	b.tick()
	T.eq(slice(b, "aom_window").welcome, "skip")
	b.R.render("AoM_Button")
	b.frame()
	T.eq(b.reactEvents[#b.reactEvents].p.decade, 1930)
	T.eq(added(b, "AoM_Window"), 0, "no welcome")
	T.eq(added(b, "AoM_EraPopup"), 1)
end)

-- every text of the speed tab (blocks and strings), for the words tests
local function speedTexts(snap)
	local t = {}
	for _, b in ipairs(tabByKey(snap, "speed").blocks) do t[#t + 1] = (b.text or ""):gsub("\n", "") end
	return table.concat(t, "\n")
end

local function expectedTab(extra)
	local sp = tabByKey(view.snapshot(input(extra)), "speed")
	for idx, b in ipairs(sp and sp.blocks or {}) do
		if b.kind == "table" and (b.header[1] == "年代" or b.header[1] == "Decade") then return b, sp, idx end
	end
	return nil, sp
end

T.test("expected table: 14 decades of passenger_speed_xp's expectedTable for the save's region, this decade marked", function()
	-- 1985, Europe: the 1980s row 4.2 / 15.0, marked
	local t, sp, idx = expectedTab({ year = 1985, era = { region = "europe", setting = "auto", recordedYear = 1900 } })
	-- no car column: the cars are a table of their own
	-- the year and between towns only (D-20261126-04)
	T.eq(table.concat(t.header, ","), "年代,市外の期待速度")
	for _, row in ipairs(t.rows) do T.eq(#row, 2) end
	T.eq(#t.rows, 14, "1900s to 2030s")
	local want = psxModel.expectedTable("europe")
	for i, e in ipairs(want) do
		T.eq(t.rows[i][1], (e.decade == 1980 and "→ " or "     ") .. e.decade .. "年代")
		T.eq(t.rows[i][2], string.format("%.1f km/h", e.intercityKmh))
	end
	T.eq(t.rows[9][1], "→ 1980年代"); T.eq(t.rows[9][2], "15.0 km/h")
	T.eq(t.rows[6][2], "7.9 km/h", "1950 Europe keeps its decimal")
	-- the heading, the grey line, the chart, then the table folded under the chart
	T.eq(sp.blocks[idx - 3].text, "期待速度の推移（このゲームは欧州）")
	T.eq(sp.blocks[idx - 2].kind, "note"); T.eq(sp.blocks[idx - 2].grey, true)
	T.eq(sp.blocks[idx - 1].kind, "speedchart")
	T.eq(t.note, "→ が今の年代です。", "the note goes with the folded table")
	T.eq(t.fold, "expected", "folded under the chart")
	-- another region: its own values and name
	local j = expectedTab({ year = 1985, era = { region = "japan", setting = "japan", recordedYear = 1900 } })
	local jt = psxModel.expectedTable("japan")
	T.eq(j.rows[9][2], string.format("%.1f km/h", jt[9].intercityKmh))
	T.truthy(jt[9].intercityKmh ~= 15, "Japan is not on the motorway ceiling in the 1980s")
	-- no record yet: the default region (Europe), as passenger_speed_xp rates
	T.eq(expectedTab({ year = 1985 }).rows[9][2], "15.0 km/h")
	-- no region module: the model's region (useRegion), its key shown as a name
	psxModel.useRegion("north_america")
	local nr, nsp, nidx = expectedTab({ year = 1985, region = false })
	psxModel.useRegion(nil)
	T.eq(nr.rows[6][2], string.format("%.1f km/h", psxModel.expectedTable("north_america")[6].intercityKmh))
	T.eq(nsp.blocks[nidx - 3].text, "期待速度の推移（このゲームはnorth_america）", "the era_and_region name, not the table key")
	-- past the shown decades (2040s on): 14 rows, none marked; no year: no mark
	local late = expectedTab({ year = 2071 })
	T.eq(#late.rows, 14); T.eq(late.rows[14][1], "     2030年代")
	for _, r in ipairs(late.rows) do T.eq(r[1]:find("→", 1, true), nil) end
	local ny = expectedTab({ year = false })
	for _, r in ipairs(ny.rows) do T.eq(r[1]:find("→", 1, true), nil) end
end)

-- D-20261225-06: the tables that change nothing a player does are gone, on
-- whatever settings; what lowers a rating is in the town table's tooltip
T.test("dropped tables: no cars, ratings or inflation levels table on any tab, their words gone with them", function()
	local gone = { "ゲーム中に各時代に登場する自家用車", "Cars in the game by decade", "ゲームの自家用車のデータをまだ読めていません。",
		"町の6つの評価（いちばん低い評価が成長を抑えます）", "The town's six ratings (the lowest holds growth back)",
		"インフレの設定ごとの年の伸び", "Yearly growth by inflation setting" }
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local ons = {
		all = function() return true end,
		off = function() return false end,
		none = function() return nil end,
		noPrice = function(id) if id == "price_index" then return nil end return true end,
		noPollution = function(id) return id ~= "exposure_pollution_rating" end,
	}
	-- nor with a model that still offers cars
	local old = setmetatable({ carsByDecade = function() return { { decade = 1900, cars = { { name = "x", kmh = 17, year = 1900 } } } } end }, { __index = psxModel })
	for name, on in pairs(ons) do
		for _, lang in ipairs({ "ja", "en" }) do
			for _, r in ipairs(region.REGIONS) do
				for _, m in ipairs({ psxModel, old }) do
					local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end, isOn = on, year = 1955,
						era = { region = r, setting = "auto", recordedYear = 1900 }, inflation = P.rates(3), models = { speed = m },
						towns = { { id = 1, name = "A", ratings = { noise = 0.3 } } } }))
					for _, tab in ipairs(snap.tabs) do
						local s = tabText(tab)
						for _, g in ipairs(gone) do T.eq(s:find(g, 1, true), nil, name .. " " .. tab.key .. ": " .. g) end
						if tab.key == "growth" or tab.key == "economy" then T.eq(#blocks(tab, "table"), 0, name .. " " .. tab.key) end
						if tab.key == "speed" then T.eq(#blocks(tab, "table"), on("passenger_speed_xp") == true and 1 or 0, name .. " speed") end
					end
				end
			end
		end
	end
	for _, k in ipairs({ "cars_heading", "cars_note", "cars_none", "col_car_name", "col_car_top", "col_car_from", "ratings_heading", "col_rating",
		"col_rating_mod", "rating_mod_pollution", "inflation_heading", "col_inflation", "col_price_rate", "col_wage_rate",
		"tab_era_r3_cond", "tab_era_r3_res", "tab_era_r4_cond", "tab_era_r4_res" }) do
		T.eq(f.strings[k], nil, k)
	end
end)

T.test("expected table: odd models leave the table out, no error", function()
	-- no expectedTable, a failing one, an empty one: no table, the tab still there
	for _, m in ipairs({ { expected = psxModel.expected }, setmetatable({ expectedTable = function() error("x") end }, { __index = psxModel }),
		setmetatable({ expectedTable = function() return {} end }, { __index = psxModel }) }) do
		local tb, sp = expectedTab({ models = { speed = m } })
		T.eq(tb, nil); T.truthy(sp)
	end
	-- passenger_speed_xp off: no table (its values do not apply to this game)
	T.eq(expectedTab({ isOn = function(id) if id == "passenger_speed_xp" then return false end return true end }), nil)
	-- English
	local en = expectedTab({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, year = 1934 })
	T.eq(en.rows[1][1], "     1900s"); T.eq(#en.header, 2)
end)

-- regression: in English the fold button read "□ Show as a table" (2026-11-26
-- e2e, en_large_b.png): the English font Lato has no ▼ ▲ ▶ (U+25BC / 25B2 /
-- 25B6), only Noto CJK does. The table's fold now shows base's arrow image
-- (the window test below), its words no glyph; this decade's mark "→" is in
-- both fonts' cmap.
T.test("fold button words and this-decade mark: no glyph ahead of the words, the same mark in ja and en", function()
	local want = {
		table_show = { ja = "表で見る", en = "Show as a table" },
		table_hide = { ja = "表を閉じる", en = "Hide the table" },
	}
	for key, w in pairs(want) do
		for _, lang in ipairs({ "ja", "en" }) do
			local s = tabs.UI[key][lang]
			T.eq(s, w[lang], key .. "." .. lang)
			-- whatever the words become: they start with a letter, not a mark
			T.eq(s:find("^[%+%-%s]"), nil, key .. "." .. lang .. ": " .. s)
			T.eq(s:find("^\226[\134\150]"), nil, key .. "." .. lang .. ": an arrow or a triangle (U+21xx / U+25xx) ahead: " .. s)
		end
	end
	for _, lang in ipairs({ "ja", "en" }) do
		T.eq(tabs.UI.expected_note[lang]:sub(1, 4), "→ ", "expected_note." .. lang)
	end
	T.eq(view.NOW_MARK, "→ ")
	T.truthy(view.NOW_PAD:match("^ +$"), "ASCII spaces only")
end)

T.test("no glyph the English font lacks: tabs.lua's English texts, view.lua's marks", function()
	local bad = { "▼", "▲", "▶", "\227\128\128" } -- the last: U+3000 ideographic space
	local function check(s, where)
		for _, g in ipairs(bad) do T.eq(s:find(g, 1, true), nil, where .. ": " .. s) end
	end
	for k, t in pairs(tabs.strings()) do
		if type(t) == "table" and type(t.en) == "string" then check(t.en, k) end
	end
	-- the source too: an en = "…" not reached through strings()
	local src = io.open(T.root .. "/content/features/aom_window/tabs.lua"):read("*a")
	for en in src:gmatch('%f[%w_]en%s*=%s*"([^"]*)"') do check(en, "tabs.lua") end
	check(view.NOW_MARK, "NOW_MARK"); check(view.NOW_PAD, "NOW_PAD")
	-- and no literal mark left in view.lua's code (comments may name them)
	local vsrc = io.open(T.root .. "/content/features/aom_window/view.lua"):read("*a")
	for line in vsrc:gmatch("[^\n]+") do check((line:gsub("%-%-.*$", "")), "view.lua") end
end)

T.test("words: the expected speed is the designed table; no trace of the old car / road formula", function()
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	local ja = view.snapshot(input({ isOn = function() return true end }))
	local shown = speedTexts(ja) .. "\n" .. speedTexts(en)
	local function each(fn)
		for k, v in pairs(f.strings) do fn(k, v.ja); fn(k, v.en) end
		fn("shown", shown)
	end
	each(function(k, t)
		for _, old in ipairs({ "1/12", "1/7", "小さいほう", "が上限", "制限速度から", "車の速さから", "自家用車の速さから決め",
			"capped by", "the lower of", "set from the era's resident car", "car speed of the era", "times a factor",
			"町の道路の速さで", "town streets allow", "出発してから", "setting out", "敵" }) do
			T.eq(t:find(old, 1, true), nil, k .. ": " .. old)
		end
	end)
	-- the new spec: spread to ordinary people, by decade, regions apart then
	-- the same, motorways for long trips, no call for speed in town
	local tab = tabText(tabByKey(ja, "speed"))
	for _, w in ipairs({ "庶民に普及", "10年ごと", "北米がいちばん早く、欧州、日本と続き", "最後はどの文化圏も同じ値", "高速道路と高速鉄道が当たり前" }) do
		T.truthy(tab:find(w, 1, true), w)
	end
	T.truthy(f.strings.tab_speed_why2.ja:find("道路の制限速度の移り変わりを参考にしました", 1, true))
	-- why trips within a town are not rated (S-B2, D-20261126-04): the stops,
	-- not "no call for speed in town" nor the old in-town ceiling
	T.eq(tab:find("ニーズはない", 1, true), nil)
	T.eq(tab:find("1920年ごろから", 1, true), nil)
	T.truthy(tab:find("停留所の間が短い", 1, true))
	T.truthy(tab:find("町と町の間の移動だけ", 1, true))
	-- nor noise: vanilla's own, not this mod's reason (D-20261224-06)
	local sb2 = tabs.BACKGROUNDS.TEXTS["S-B2"]
	T.eq(sb2.ja:find("騒音", 1, true), nil)
	-- the tab's own background says why, the rows say how (J-14): the
	-- order, the end values and the ceiling are rows, not in the paragraphs
	for _, k in ipairs({ "why1", "why2" }) do
		local t = f.strings["tab_speed_" .. k]
		for _, w in ipairs({ "頭打ち", "北米", "同じ値", "乗り換え" }) do T.eq(t.ja:find(w, 1, true), nil, k .. ": " .. w) end
	end
	local en1 = tabText(tabByKey(en, "speed"))
	-- (S-B2 no longer says the in-town value "levels off": D-20261126-04)
	for _, w in ipairs({ "Stops are close together", "only trips between towns", "earliest in North America", "same values" }) do T.truthy(en1:find(w, 1, true), w) end
	T.eq(sb2.en:lower():find("noise", 1, true), nil)
	-- the source the window reads from: no road table nor factors in the model
	T.eq(psxModel.ROAD_SPEEDS, nil)
	T.eq(psxModel.TUNING.factorTown, nil); T.eq(psxModel.TUNING.factorIntercity, nil)
end)

-- people_happiness_off was taken out (D-20261117-24): the vanilla resident
-- happiness rating applies, passenger_speed_xp only adds a reward
T.test("growth tab: no people_happiness_off line; vanilla's happiness rating is told in the town table's tooltip", function()
	local snap = view.snapshot(input({ isOn = function() return true end, towns = { { id = 1, name = "A", ratings = { people_happiness = 0.3 } } } }))
	local g = tabByKey(snap, "growth")
	for _, b in ipairs(blocks(g, "feature")) do T.truthy(b.name ~= "名前:people_happiness_off") end
	T.eq(f.strings.tab_growth_people_happiness_off, nil)
	local t = tabText(g)
	T.eq(townTable(g).rows[1].low.tip, "幸福度（住民の満足） 30%\n下げるもの（バニラ）\n遅れと、駅での2分を超える待ち")
	T.eq(t:find("常に最良", 1, true), nil)
	T.eq(t:find("移動に不満な住民", 1, true), nil)
	-- passenger_speed_xp not in the index: its row goes with it
	local without = view.snapshot(input({ isOn = function(id) if id == "passenger_speed_xp" then return nil end return true end }))
	T.eq(#ruleRows(tabByKey(without, "growth"), "passenger_speed_xp"), 0)
	T.eq(#ruleRows(g, "passenger_speed_xp"), 1)
end)

T.test("cleanup: the language mock goes", function()
	_G.app = nil
	T.eq(_G.app, nil)
end)

------------------------------------------------------------------------
-- economy tab: the minimum-distance fare (city_flat_fare)
------------------------------------------------------------------------

local function featureBlock(tab, id, lang)
	local name = T.feature(id).name[lang or "ja"]
	for _, b in ipairs(blocks(tab, "feature")) do
		if b.name:gsub("\n", "") == name then return b end
	end
	return nil
end

T.test("economy tab: the minimum-distance fare has its line with the chosen distance, off like rank_fare_off", function()
	local labels = { city_flat_fare = { min_distance = { ja = "750 m", en = "750 m" } } }
	local function optionLabel(lang)
		return function(id, key) return labels[id] and labels[id][key] and labels[id][key][lang] end
	end
	local function snapWith(isOn, lang)
		lang = lang or "ja"
		return view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = isOn, featureName = function(id) return T.feature(id).name end, optionLabel = optionLabel(lang) }))
	end
	local all = snapWith(function() return true end)
	local eco = tabByKey(all, "economy")
	local line = featureBlock(eco, "city_flat_fare")
	T.truthy(line, "the line")
	T.eq(line.on, true); T.eq(line.state, "オン")
	-- its rule rows, compared without white space
	local text = ruleText(eco, "city_flat_fare")
	for _, w in ipairs({ "最低距離（750m）", "一律の額", "それより長い乗車はバニラと同じく距離に比例します", "旅客は、乗り換えるたびに運賃を払います" }) do
		T.truthy(text:find(w, 1, true), w .. ": " .. text)
	end
	T.eq(text:find("{1}", 1, true), nil)
	-- next to rank_fare_off, in the order of the tab's list
	T.truthy(featureBlock(eco, "rank_fare_off"))
	-- English
	local enRows = {}
	for _, rr in ipairs(ruleRows(tabByKey(snapWith(function() return true end, "en"), "economy"), "city_flat_fare")) do enRows[#enRows + 1] = rr.text end
	local en = table.concat(enRows, " | "):lower()
	for _, w in ipairs({ "minimum distance (750 m)", "one flat amount", "a longer ride pays by distance, as in vanilla", "each time they change" }) do
		T.truthy(en:find(w, 1, true), w .. ": " .. en)
	end
	-- off: the line stays with its state, as rank_fare_off's does
	local off = snapWith(function(id) if id == "city_flat_fare" then return false end return true end)
	local o = featureBlock(tabByKey(off, "economy"), "city_flat_fare")
	T.eq(o.on, false); T.eq(o.state, "オフ")
	T.truthy(ruleText(tabByKey(off, "economy"), "city_flat_fare"):find("750m", 1, true))
	local ro = featureBlock(tabByKey(snapWith(function(id) if id == "rank_fare_off" then return false end return true end), "economy"), "rank_fare_off")
	T.eq(ro.on, false); T.eq(ro.state, "オフ")
	-- not in the index: no line; the tab stays for rank_fare_off
	local absent = snapWith(function(id) if id == "city_flat_fare" then return nil end return true end)
	T.eq(featureBlock(tabByKey(absent, "economy"), "city_flat_fare"), nil)
	T.eq(#ruleRows(tabByKey(absent, "economy"), "city_flat_fare"), 0)
	-- only the fare in the index: the tab is there with its line (the rank
	-- why needs rank_fare_off)
	local only = snapWith(function(id) if id == "city_flat_fare" then return true end return nil end)
	local oe = tabByKey(only, "economy")
	T.truthy(oe and featureBlock(oe, "city_flat_fare"))
	T.eq(#blocks(oe, "why"), 1, "E-B3 only: the rank why needs rank_fare_off")
	T.eq(blocks(oe, "why")[1].text, tabs.BACKGROUNDS.TEXTS["E-B3"].ja)
	-- no label to read: a mark, not a raw {1}
	local nolabel = view.snapshot(input({ isOn = function() return true end, featureName = function(id) return T.feature(id).name end }))
	local nl = ruleText(tabByKey(nolabel, "economy"), "city_flat_fare")
	T.eq(nl:find("{1}", 1, true), nil)
	T.truthy(nl:find("最低距離（?）", 1, true), nl)
end)

-- (params unreadable: the core answers no GUI event at all, so the window
-- is not read then)
T.test("economy tab in the game: the distance as set in the mod params", function()
	local cff = T.feature("city_flat_fare")
	local w = game(1934, { cff, T.feature("rank_fare_off") })
	w.tick()
	local function line()
		local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
		return ruleText(tabByKey(snap, "economy"), "city_flat_fare")
	end
	T.truthy(line():find("最低距離（500m）", 1, true), "the default")
	w.modParams = { city_flat_fare__min_distance = 5 }
	T.truthy(line():find("最低距離（1,000m）", 1, true), line())
	w.modParams = { city_flat_fare__min_distance = 1 }
	T.truthy(line():find("最低距離（200m）", 1, true), line())
	-- the feature switched off: still told, with its state
	w.modParams = { city_flat_fare = 1, city_flat_fare__min_distance = 4 }
	T.truthy(line():find("最低距離（750m）", 1, true), line())
end)

T.test("popup in the game: the expected speed lines follow passenger_speed_xp's switch", function()
	local w = game(1934)
	w.tick()
	local function popText()
		local pop = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1900 })
		return popupText(pop):gsub("\n", "")
	end
	T.truthy(popText():find("市外の期待速度", 1, true), "on")
	w.modParams = { passenger_speed_xp = 1 }
	w.gui = w.script()
	local off = popText()
	T.eq(off:find("期待速度", 1, true), nil, off)
	T.eq(off:find("ボーナスが付きます", 1, true), nil)
	T.truthy(off ~= "", "the rest of the introduction stays")
end)

-- D-20261201-12: the popup's express line is the table's, whatever factor
-- an older save's slice still carries (th.coef is no longer read)
T.test("popup in the game: express_fare's line is the table's, an old slice's factor not read", function()
	local ef = T.feature("express_fare")
	local w = game(1985, { ef })
	w.tick()
	w.state.data.f.express_fare = { th = { coef = 1 } }
	w.state.data.v.express_fare = ef.gameScript.stateVersion
	w.gui = w.script()
	local function popText()
		local pop = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1980 })
		return popupText(pop):gsub("\n", "")
	end
	local t = popText()
	T.truthy(t:find("92 → 94km/h", 1, true), t)
	T.eq(t:find("90 → 105km/h", 1, true), nil, "not the old factor's")
	w.modParams = { express_fare = 1 }
	w.gui = w.script()
	T.eq(popText():find("特急料金", 1, true), nil, "express_fare off: no line")
end)

------------------------------------------------------------------------
-- the expected speed chart (step lines of the three regions) and the
-- window's fixed size
------------------------------------------------------------------------

local function speedChartBlock(extra)
	local sp = tabByKey(view.snapshot(input(extra)), "speed")
	for _, b in ipairs(sp and sp.blocks or {}) do
		if b.kind == "speedchart" then return b, sp end
	end
	return nil, sp
end

local function chartByKey(blk, key)
	for _, c in ipairs(blk.charts) do
		if c.key == key then return c end
	end
end

-- the current region's level pieces of decade i (thick, not dimmed), and
-- their left, top, total width
local function levelPieces(pieces, region, i, n, thick)
	local c = ui.CHART
	local dw = math.floor(c.plotW / n)
	local x0 = c.left + (i - 1) * dw
	local out, w = {}, 0
	for _, p in ipairs(pieces) do
		if p.class:find("aom-ch-h" .. thick .. "-", 1, true) and p.class:find("aom-ch-c-" .. ui.regionClass(region), 1, true)
			and p.x >= x0 and p.x < x0 + dw then
			out[#out + 1] = p
			w = w + p.w
		end
	end
	return out, w
end

T.test("speed chart: one chart (between towns), three regions' lines, values as expectedTable, the save's region current", function()
	local blk = speedChartBlock({ year = 1985, era = { region = "europe", setting = "auto", recordedYear = 1900 } })
	T.truthy(blk, "a chart block")
	T.eq(#blk.decades, 14, "1900s to 2030s")
	T.eq(blk.decades[1], 1900); T.eq(blk.decades[14], 2030)
	for _, c in ipairs(blk.charts) do
		for _, l in ipairs(c.lines) do T.eq(#l.values, 14, c.key .. " " .. l.region) end
	end
	T.eq(blk.now, 9, "1985: the 1980s")
	-- one chart: in town went with D-20261126-04
	T.eq(#blk.charts, 1)
	T.eq(blk.charts[1].key, "intercity")
	for _, c in ipairs(blk.charts) do
		T.eq(#c.lines, 3)
		local regions = {}
		for _, l in ipairs(c.lines) do
			regions[#regions + 1] = l.region
			local want = psxModel.expectedTable(l.region)
			T.eq(#l.values, 14)
			for i, e in ipairs(want) do
				T.eq(l.values[i], e.intercityKmh, c.key .. " " .. l.region .. " " .. e.decade)
			end
			T.eq(l.current, l.region == "europe")
		end
		T.eq(table.concat(regions, ","), "north_america,europe,japan")
	end
	local inter = chartByKey(blk, "intercity")
	T.eq(chartByKey(blk, "town"), nil)
	T.eq(inter.top, 15); T.eq(inter.step, 5)
	-- the value of this decade, the current region's only
	T.eq(inter.value, "15.0 km/h")
	-- Europe levels off between towns in the 1980s
	T.eq(inter.plateau, 9)
	T.eq(inter.note, "欧州は1980年代から 15.0 km/h で一定。")
	T.eq(blk.scaleNote, "縦軸は km/h。線が重なる所は同じ値です。")
	-- the legend names the save's region as this game's
	T.eq(blk.legend[2].text, "欧州（このゲーム、太線）")
	T.eq(blk.legend[1].text, "北米")
end)

T.test("speed chart: another region is the thick one; no year: no decade marked, no value", function()
	local j = speedChartBlock({ year = 1934, era = { region = "japan", setting = "japan", recordedYear = 1900 } })
	for _, c in ipairs(j.charts) do
		for _, l in ipairs(c.lines) do T.eq(l.current, l.region == "japan") end
	end
	T.eq(j.now, 4)
	T.eq(chartByKey(j, "intercity").value, string.format("%.1f km/h", psxModel.expectedTable("japan")[4].intercityKmh))
	T.eq(chartByKey(j, "intercity").plateau, 10, "Japan: the 1990s")
	local ny = speedChartBlock({ year = false })
	T.eq(ny.now, nil)
	for _, c in ipairs(ny.charts) do T.eq(c.value, nil) end
	-- past the shown decades (2040s on): no decade marked, the chart still drawn
	local late = speedChartBlock({ year = 2071 })
	T.eq(#late.decades, 14); T.eq(late.now, nil)
end)

T.test("speed chart: the pieces' heights follow the values, the current line thick, this decade's band", function()
	local blk = speedChartBlock({ year = 1985, era = { region = "europe", setting = "auto", recordedYear = 1900 } })
	local c = ui.CHART
	local dw = math.floor(c.plotW / 14)
	for _, chart in ipairs(blk.charts) do
		local pieces = ui.chartPieces(blk, chart)
		local eu = psxModel.expectedTable("europe")
		for i, e in ipairs(eu) do
			local v = e.intercityKmh
			local ps, w = levelPieces(pieces, "europe", i, 14, c.thick)
			T.truthy(#ps > 0, chart.key .. " " .. e.decade)
			T.eq(w, dw, "Europe is solid: the whole decade")
			local want = c.top + c.plotH - math.floor(v / chart.top * c.plotH + 0.5) - math.floor(c.thick / 2)
			for _, p in ipairs(ps) do
				T.eq(p.y, want, chart.key .. " " .. e.decade .. " at " .. v)
				T.eq(p.h, c.thick)
			end
		end
		-- the other regions: thin and dimmed, dashed ones shorter than a decade
		local _, jw = levelPieces(pieces, "japan", 1, 16, c.thin)
		T.truthy(jw > 0 and jw < dw, "Japan dotted")
		local _, nw = levelPieces(pieces, "north_america", 1, 16, c.thin)
		T.truthy(nw > 0 and nw < dw, "North America dashed")
		local _, thickJapan = levelPieces(pieces, "japan", 1, 16, c.thick)
		T.eq(thickJapan, 0, "not thick")
		for _, p in ipairs(pieces) do
			if p.class:find("aom-ch-c-japan", 1, true) then T.truthy(p.class:find("-dim", 1, true), "dimmed") end
		end
		-- a riser where the value changes (Europe: 1970s -> 1980s)
		local risers = 0
		for _, p in ipairs(pieces) do
			if p.class:find("aom-ch-v" .. c.thick .. "-", 1, true) and p.class:find("aom-ch-c-europe", 1, true) then risers = risers + 1 end
		end
		T.truthy(risers > 0)
		-- the band: the 1980s, the whole decade wide and the plot high
		local bw = 0
		for _, p in ipairs(pieces) do
			if p.class:find("aom-ch-band", 1, true) then
				T.truthy(p.x >= c.left + 8 * dw and p.x < c.left + 9 * dw)
				T.eq(p.h, c.plotH)
				bw = bw + p.w
			end
		end
		T.eq(bw, dw)
		-- the value label over this decade, in the region's colour; the mark
		local value, mark = nil, nil
		for _, p in ipairs(pieces) do
			if p.class:find("aom-ch-value", 1, true) then value = p end
			if p.class:find("aom-ch-mark", 1, true) then mark = p end
		end
		T.eq(value.text, chart.value)
		T.truthy(value.class:find("aom-ch-t-europe", 1, true))
		T.truthy(mark, "the levelling-off mark")
		T.eq(mark.x + math.floor(c.mark / 2), c.left + (chart.plateau - 1) * dw)
		-- everything inside the box
		for _, p in ipairs(pieces) do
			T.truthy(p.x >= 0 and p.y >= 0 and p.x + p.w <= c.W and p.y + p.h <= c.H, p.class .. " inside")
		end
	end
	-- both ends of the time axis and the unit are labelled
	local labels = {}
	for _, p in ipairs(ui.chartPieces(blk, blk.charts[1])) do
		if p.text then labels[p.text] = true end
	end
	T.truthy(labels["1900"] and labels["2030"] and labels["km/h"], "1900, 2030, km/h")
	T.eq(labels["2040"], nil); T.eq(labels["2050"], nil)
	T.eq(labels["2020"], nil, "one decade before the last: would overlap 2030")
	-- each decade label centred on a tick at the boundary where its decade
	-- starts: the same x as the riser into that decade and the band's left edge
	local ticks = {}
	for _, p in ipairs(ui.chartPieces(blk, blk.charts[1])) do
		if p.tick then ticks[p.x] = true end
	end
	local nx = 0
	for _, p in ipairs(ui.chartPieces(blk, blk.charts[1])) do
		if p.class == "aom-ch-xlabel" then
			nx = nx + 1
			local i = nil
			for k, d in ipairs(blk.decades) do if tostring(d) == p.text then i = k end end
			local bx = c.left + (i - 1) * dw
			T.eq(p.x + p.w / 2, bx, p.text .. " centred on its boundary")
			T.truthy(ticks[bx], p.text .. " has a tick")
		end
	end
	T.eq(nx, 5, "1900, 1930, 1960, 1990, 2030")
	-- the band starts at the 1980 boundary; Europe's riser into the 1980s
	-- (between towns, 12.8 -> 15.0) is on the same x
	local bandX, riserX = nil, nil
	for _, p in ipairs(ui.chartPieces(blk, blk.charts[1])) do
		if p.class:find("aom-ch-band", 1, true) and (bandX == nil or p.x < bandX) then bandX = p.x end
		if p.class:find("aom-ch-v" .. c.thick .. "-", 1, true) and p.class:find("aom-ch-c-europe", 1, true)
			and p.x + math.floor(c.thick / 2) == c.left + 8 * dw then riserX = p.x + math.floor(c.thick / 2) end
	end
	T.eq(bandX, c.left + 8 * dw)
	T.eq(riserX, c.left + 8 * dw, "the step into the 1980s at the 1980s' boundary")
	-- no year: no band, no value
	local ny = speedChartBlock({ year = false })
	for _, p in ipairs(ui.chartPieces(ny, ny.charts[1])) do
		T.eq(p.class:find("aom-ch-band", 1, true), nil)
		T.eq(p.class:find("aom-ch-value", 1, true), nil)
	end
end)

T.test("speed chart: no line and no mark runs through this decade's value, in any region and decade", function()
	-- the label is three decades wide, so its neighbours' lines count too.
	-- The text's box at the large setting, centred in the label (an estimate:
	-- "12.8 km/h" at 21); the label itself may touch a line, the text may not
	local textW, textH = 92, 16
	local c = ui.CHART
	local function overlap(a, b)
		return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
	end
	local seen = 0
	for _, reg in ipairs(view.CHART_REGIONS) do
		for i = 1, 14 do
			local year = 1900 + (i - 1) * 10 + 5
			local blk = speedChartBlock({ year = year, era = { region = reg, setting = reg, recordedYear = 1900 } })
			local at = reg .. " " .. year
			T.eq(#blk.decades, 14, at)
			T.eq(blk.now, i, at)
			for _, chart in ipairs(blk.charts) do
				local value, unit, marks, drawn = nil, nil, 0, {}
				local pieces = ui.chartPieces(blk, chart)
				for _, p in ipairs(pieces) do
					if p.class:find("aom-ch-value", 1, true) then value = p end
					if p.class == "aom-ch-unit" then unit = p end
				end
				T.truthy(value and unit, at .. ": the value and the unit are drawn")
				T.eq(value.text, chart.value, at)
				local box = { x = value.x + (value.w - textW) / 2, y = value.y + (value.h - textH) / 2, w = textW, h = textH }
				local hit = {}
				for _, p in ipairs(pieces) do
					-- the region's colour: its line's pieces and the mark (not
					-- the grid, the axis and the band, which may pass behind)
					local color = p.class:match("aom%-ch%-c%-([%a%-]+)")
					if color then
						if p.mark then marks = marks + 1 else drawn[color:gsub("%-dim$", "")] = true end
						if overlap(box, p) then hit[#hit + 1] = p.class .. " at " .. p.x .. "," .. p.y end
					end
				end
				for _, other in ipairs(view.CHART_REGIONS) do
					T.truthy(drawn[ui.regionClass(other)], at .. ": the line of " .. other .. " is drawn")
				end
				T.eq(marks, 1, at .. ": the levelling-off mark is drawn")
				T.eq(#hit, 0, at .. ": through the value: " .. table.concat(hit, "; "))
				T.truthy(value.x >= 0 and value.y >= 0 and value.x + value.w <= c.W and value.y + value.h <= c.H, at .. ": inside the box")
				T.eq(overlap(value, unit), false, at .. ": clear of the unit")
				seen = seen + 1
			end
		end
	end
	T.eq(seen, 3 * 14)
end)

T.test("speed chart: the levelling-off mark on the top line stays 4 clear of this decade's value, in any region and decade", function()
	-- the mark is centred on its line, so on the plot's top line it reaches
	-- half its size into the value's row: in the large font's frame of
	-- 2026-12-24 its top touched the number's foot. Rows only: the two may
	-- be over each other at any x. The number's foot in its label: about
	-- 21.7 for the digits and 22.3 for the "/" in that frame; the decimal
	-- comma of German and others ("15,0 km/h") hangs to about 24.5
	-- (worked out from the font), and it can stand right over the mark
	local foot, clear = 24.5, 4
	local c = ui.CHART
	local seen = 0
	for _, reg in ipairs(view.CHART_REGIONS) do
		for i = 1, 14 do
			local year = 1900 + (i - 1) * 10 + 5
			local blk = speedChartBlock({ year = year, era = { region = reg, setting = reg, recordedYear = 1900 } })
			for _, chart in ipairs(blk.charts) do
				local value, mark = nil, nil
				for _, p in ipairs(ui.chartPieces(blk, chart)) do
					if p.class:find("aom-ch-value", 1, true) then value = p end
					if p.mark then mark = p end
				end
				local at = reg .. " " .. year
				T.truthy(value and mark, at .. ": the value and the mark are drawn")
				T.eq(mark.y + mark.h / 2, c.top, at .. ": the mark is on the top line")
				local gap = mark.y - (value.y + foot)
				T.eq(value.h, 26, at .. ": the label the foot was measured in")
				T.truthy(gap >= clear, at .. ": " .. gap .. " between the value and the mark, " .. clear .. " wanted")
				seen = seen + 1
			end
		end
	end
	T.eq(seen, 3 * 14)
end)

T.test("speed chart: widgets placed by fractions that give back the pixels; legend; the table folded", function()
	local b = mockBuiltin()
	local blk = speedChartBlock({ year = 1985 })
	local snap = view.snapshot(input({ year = 1985 }))
	local tab = tabByKey(snap, "speed")
	local folded = {}
	local tree = ui.tabContent(b, snap, tab, { onFold = function(k) folded[#folded + 1] = k end }, { tab = "speed" })
	-- the charts' boxes, each a FloatingLayout of the pieces
	local boxes = {}
	local function walk(t)
		if type(t) ~= "table" then return end
		if t.w == "Component" and t.meta and t.meta.class == "aom-ch-box" then boxes[#boxes + 1] = t end
		for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then walk(v) end end
	end
	walk(tree)
	T.eq(#boxes, 1, "one chart")
	local c = ui.CHART
	local pieces = ui.chartPieces(blk, blk.charts[1])
	local kids = boxes[1].layout.children
	-- the first child fills the box (2026-11-17: without it the game drew
	-- the chart squashed into a strip), the pieces after it
	T.eq(#kids, #pieces + 1)
	T.eq(kids[1].h, 0); T.eq(kids[1].v, 0)
	T.eq(kids[1].item.meta.class, "aom-ch-box-fill")
	local css = {}
	do
		local env = setmetatable({}, { __index = _G })
		env.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) css[sel] = props end end }
			end
			return require(name)
		end
		assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
		env.data()
	end
	local fill, box = css["Window!aom-window !aom-ch-box-fill"], css["Window!aom-window !aom-ch-box"]
	for _, r in ipairs({ fill, box }) do
		T.eq(table.concat(r.size, "x"), c.W .. "x" .. c.H)
		T.eq(table.concat(r.minSize, "x"), c.W .. "x" .. c.H); T.eq(table.concat(r.maxSize, "x"), c.W .. "x" .. c.H)
	end
	T.eq(c.W, 500); T.eq(c.H, 178, "the chart's box: two side by side in the large window")
	table.remove(kids, 1)
	for i, k in ipairs(kids) do
		local p = pieces[i]
		-- each piece's class has a rule of its own size (min = max)
		local cls = k.item.meta.class:match("^[^,]+")
		local r = css["Window!aom-window " .. (k.item.w == "TextView" and "TextView!" or "!") .. cls]
		T.truthy(r, cls)
		T.eq(table.concat(r.size, "x"), p.w .. "x" .. p.h, cls)
		T.eq(table.concat(r.maxSize, "x"), p.w .. "x" .. p.h, cls)
		T.eq(k.w, "FloatingLayoutChild")
		T.truthy(k.h >= 0 and k.h <= 1 and k.v >= 0 and k.v <= 1)
		if c.W > p.w then T.near(k.h * (c.W - p.w), p.x, 1e-6) end
		if c.H > p.h then T.near(k.v * (c.H - p.h), p.y, 1e-6) end
	end
	T.truthy(hasText(tree, "市外（ほかの町から）"))
	T.truthy(hasText(tree, "欧州（このゲーム、太線）"))
	T.truthy(hasText(tree, "今の年代"))
	T.truthy(hasText(tree, "頭打ち"))
	-- the table: a button, no rows until opened
	T.eq(hasText(tree, "市外の期待速度"), false)
	local btn = nil
	local function findFold(t)
		if type(t) ~= "table" then return end
		if t.w == "Button" and t.meta and hasClass(t, "aom-fold") then btn = t end
		for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then findFold(v) end end
	end
	findFold(tree)
	T.truthy(btn)
	-- base's fold arrow left of the words, the words without a glyph
	local function foldParts(button)
		local img, words = nil, {}
		eachWidget(button, function(x)
			if x.w == "ImageView" and hasClass(x, "aom-more-arrow") then img = x.path end
			if x.w == "TextView" then words[#words + 1] = x.text end
		end)
		return img, words
	end
	local img, words = foldParts(btn)
	T.eq(img, ui.ARROW_DOWN, "folded: the down arrow")
	T.eq(table.concat(words, "|"), "表で見る")
	btn.onClick()
	T.eq(folded[1], "expected")
	T.eq(hasText(tree, "→ が今の年代です。"), false, "no → note over the folded table")
	local open = ui.tabContent(b, snap, tab, {}, { tab = "speed", open = { expected = true } })
	T.truthy(hasText(open, "市外の期待速度"))
	T.truthy(hasText(open, "→ が今の年代です。"), "the note with the open table")
	local obtn = nil
	eachWidget(open, function(x) if x.w == "Button" and hasClass(x, "aom-fold") then obtn = x end end)
	T.truthy(obtn)
	img, words = foldParts(obtn)
	T.eq(img, ui.ARROW_UP, "open: the up arrow")
	T.eq(table.concat(words, "|"), "表を閉じる")
end)

T.test("speed chart: English", function()
	local en = speedChartBlock({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, year = 1985 })
	T.eq(en.charts[1].title, "Between towns")
	T.eq(en.charts[2], nil, "no in-town chart")
	T.eq(en.scaleNote, "Speeds in km/h. Where lines overlap, the values are the same.")
	T.eq(en.charts[1].note, "Europe: level at 15.0 km/h from the 1980s.")
	T.eq(en.legend[2].text, "Europe (this game, thick)")
	T.eq(en.charts[1].value, "15.0 km/h")
end)

T.test("speed chart: no data or a failure falls back to the open table or one line, no error", function()
	-- no region's table is its own (a model that knows other regions): no
	-- chart, the table open
	local same = setmetatable({ expectedTable = function()
		local l = psxModel.expectedTable("europe")
		for _, e in ipairs(l) do e.region = "elsewhere" end
		return l
	end }, { __index = psxModel })
	local blk, sp = speedChartBlock({ models = { speed = same }, era = { region = "japan" } })
	T.eq(blk, nil)
	local t = expectedTab({ models = { speed = same }, era = { region = "japan" } })
	T.truthy(t, "the table stays")
	T.eq(t.fold, nil, "open: there is no chart to fold it under")
	-- odd values in a region: that region left out, the others drawn
	local odd = setmetatable({ expectedTable = function(r)
		local l = psxModel.expectedTable(r)
		if r == "japan" then l[3] = { decade = 1920, region = "japan", townKmh = "x" } end
		return l
	end }, { __index = psxModel })
	local ob = speedChartBlock({ models = { speed = odd } })
	T.eq(#ob.charts[1].lines, 2)
	-- a failing expectedTable: one line instead of the table
	local bad = setmetatable({ expectedTable = function() error("x") end }, { __index = psxModel })
	local _, bsp = speedChartBlock({ models = { speed = bad } })
	local found = false
	for _, x in ipairs(bsp.blocks) do
		if x.kind == "p" and x.text == "期待速度の表を読めませんでした。" then found = true end
		T.truthy(x.kind ~= "table" or x.header[1] ~= "年代", "no expected table")
	end
	T.truthy(found, "one line")
	-- a chart block that cannot be laid out: the folded table opens by itself
	local b = mockBuiltin()
	local tab = { key = "speed", blocks = {
		{ kind = "speedchart", decades = { 1900, 1910 }, charts = { { key = "town", top = 5, step = 1, lines = { { region = "europe", current = true, values = { "a" } } } } } },
		{ kind = "table", header = { "年代", "a", "b" }, rows = { { "1900年代", "1", "2" } }, fold = "expected", show = "show" },
	} }
	local ok, tree = pcall(ui.tabContent, b, { tabs = { tab } }, tab, {}, {})
	T.truthy(ok, tostring(tree))
	T.truthy(hasText(tree, "1900年代"), "the table open")
	T.eq(hasText(tree, "show"), false, "no fold button")
	-- empty pieces for an empty chart
	T.eq(#ui.chartPieces({ decades = {} }, { lines = {} }), 0)
	T.eq(#ui.chartPieces({ decades = { 1900 } }, nil), 0)
	-- the scale
	T.eq(select(1, view.scale(0)), 1); T.eq(select(1, view.scale(nil)), 1)
	T.eq(select(1, view.scale(15)), 15); T.eq(select(2, view.scale(15)), 5)
	T.eq(select(1, view.scale(4.2)), 5); T.eq(select(1, view.scale(23)), 25)
	T.eq(view.plateauIndex({ 1, 1, 1 }), nil, "flat from the start")
	T.eq(view.plateauIndex({ 1, 2, 3 }), nil, "never levels off")
	T.eq(view.plateauIndex({ 1, 2, 2 }), 2)
	T.eq(view.plateauIndex({}), nil)
end)

-- window.css.lua's rules by selector
local function windowCss()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	return rules
end

T.test("window: the scroll area has one fixed size (the window does not follow its content), every chart class has a rule", function()
	local rules = windowCss()
	local s = rules["Window!aom-window ScrollArea!aom-scroll"]
	T.truthy(s)
	T.eq(s.minSize[1], s.maxSize[1]); T.eq(s.minSize[2], s.maxSize[2], "fixed height")
	-- per font setting (the medium one without a font class), in a window
	-- 740 / 760 / 800 high
	for _, f in ipairs({ { "", 760 }, { "!font-small ", 740 }, { "!font-medium ", 760 }, { "!font-large ", 800 } }) do
		local c = rules[f[1] .. "Window!aom-window Window::Content"]
		-- 1240 wide since the statistics tab (D-20261215-11, was 1100)
		T.eq(c.size[1], 1240); T.eq(c.size[2], f[2]); T.eq(c.minSize[2], c.maxSize[2])
		local st = rules[f[1] .. "Window!aom-window ScrollArea!aom-scroll-tall"]
		T.truthy(st.size[2] < f[2] - 48, f[1] .. ": the scroll area inside the window with the tab row")
	end
	-- the chart box and the pieces' sizes match ui.CHART
	local c = ui.CHART
	T.eq(rules["Window!aom-window !aom-ch-box"].size[1], c.W)
	T.eq(rules["Window!aom-window !aom-ch-box"].size[2], c.H)
	-- the label boxes hold base's font classes at the large setting
	-- (font_scaling.css.lua: annotation 17, headline 21)
	T.truthy(c.labelH >= 17 + 2 and c.valueH >= 21 + 4, "large text not cut")
	T.truthy(c.labelW <= c.left, "the km/h labels left of the plot")
	T.truthy(c.top + c.plotH + c.tick + 2 + c.labelH <= c.H, "the decade labels inside the box")
	T.truthy(c.left + c.plotW <= c.W)
	T.truthy(c.W + 20 <= s.maxSize[1], "the chart fits the page with its padding")
	local blk = speedChartBlock({ year = 1985 })
	local classes = {}
	for _, chart in ipairs(blk.charts) do
		for _, p in ipairs(ui.chartPieces(blk, chart)) do
			for cl in p.class:gmatch("[^,%s]+") do classes[cl] = p end
		end
	end
	for cl, p in pairs(classes) do
		T.truthy(cl:match("^[%a%d%-]+$"), cl .. ": a class stylesheetutil can match")
		local r = rules["Window!aom-window !" .. cl] or rules["Window!aom-window TextView!" .. cl]
		T.truthy(r, cl .. " has a rule")
		if r and r.size then
			T.eq(r.size[1], p.w, cl .. " width"); T.eq(r.size[2], p.h, cl .. " height")
		end
	end
	-- every class of the whole drawn tab (the legend too), with each region
	-- as this game's: a rule for it (a class with "_" matched nothing)
	local b = mockBuiltin()
	for _, reg in ipairs(view.CHART_REGIONS) do
		local snap = view.snapshot(input({ year = 1985, era = { region = reg } }))
		local tree = ui.tabContent(b, snap, tabByKey(snap, "speed"), {}, { tab = "speed" })
		local n = 0
		local function walk(t)
			if type(t) ~= "table" then return end
			local cl = t.meta and t.meta.class
			if type(cl) == "string" and cl:find("aom-ch", 1, true) then
				for one in cl:gmatch("[^,%s]+") do
					n = n + 1
					T.truthy(one:match("^[%a%d%-]+$"), reg .. ": " .. one)
					-- (base's font classes: base's rules)
					T.truthy(one:find("^font%-scale%-") or rules["Window!aom-window !" .. one] or rules["Window!aom-window TextView!" .. one] or rules["Window!aom-window Button!" .. one],
						reg .. ": " .. one .. " has a rule")
				end
			end
			for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then walk(v) end end
		end
		walk(tree)
		T.truthy(n > 0)
		-- inside the box for every region, and not too many pieces
		local blk = speedChartBlock({ year = 1985, era = { region = reg } })
		for _, chart in ipairs(blk.charts) do
			local pieces = ui.chartPieces(blk, chart)
			T.truthy(#pieces < 300, reg .. " " .. chart.key .. ": " .. #pieces .. " pieces")
			for _, p in ipairs(pieces) do
				T.truthy(p.x >= 0 and p.y >= 0 and p.x + p.w <= c.W and p.y + p.h <= c.H, reg .. " " .. p.class .. " inside")
			end
		end
	end
	-- every region's colours, plain and dimmed
	for _, reg in ipairs(view.CHART_REGIONS) do
		T.truthy(rules["Window!aom-window !aom-ch-c-" .. ui.regionClass(reg)])
		T.truthy(rules["Window!aom-window !aom-ch-c-" .. ui.regionClass(reg) .. "-dim"])
	end
end)

T.test("window: every tab and the first empty frame sit in the same fixed scroll area", function()
	local b = mockBuiltin()
	local function scrollOf(tree)
		local found = nil
		local function walk(t)
			if type(t) ~= "table" then return end
			if t.w == "ScrollArea" then found = t end
			for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then walk(v) end end
		end
		walk(tree)
		return found
	end
	-- before the first snapshot: the same frame (a small first window grew off the screen)
	local empty = winOf(b, nil, {}, {})
	local es = scrollOf(empty)
	T.truthy(es, "a scroll area already")
	-- no footer row: the taller scroll area (as a rule tab), the window's height kept
	T.eq(es.meta.class, "aom-scroll-tall")
	T.eq(winFooter(empty), nil)
	T.eq(findWidget(empty, "Button"), nil, "no Close button")
	-- in base's TabWidget like a full window's (one tab, no title yet)
	T.eq(winTabs(empty).w, "TabWidget")
	-- the About tab's tag and the one waiting tab
	T.eq(#winTabs(empty).tabs, 2)
	T.eq(winScroll(empty), es)
	local snap = view.snapshot(input({ year = 1985 }))
	for _, t in ipairs(snap.tabs) do
		local tree = winOf(b, snap, { tab = t.key, open = { expected = true } }, {})
		local sa = scrollOf(tree)
		T.truthy(sa, t.key)
		-- the paged welcome over its footer row, the others taller (no footer)
		T.eq(sa.meta.class, t.pages and "aom-scroll" or "aom-scroll-tall", t.key .. ": the fixed-size class")
		-- the tab's content is inside it, not beside it: the selected
		-- tab's item in base's TabWidget
		T.eq(winScroll(tree), sa, t.key)
		T.eq(winTabs(tree).value, t.key)
	end
end)

T.test("window in the game: the fold button opens and closes the expected speed table", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	t.open("speed")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	T.eq(hasText(win.content, "市外の期待速度"), false, "folded")
	local btn = nil
	local function findFold(x)
		if type(x) ~= "table" then return end
		if x.w == "Button" and x.meta and hasClass(x, "aom-fold") then btn = x end
		for k, v in pairs(x) do if k ~= "type" and type(v) == "table" then findFold(v) end end
	end
	findFold(win.content)
	T.truthy(btn, "the fold button")
	btn.onClick()
	T.eq(t.state().sel.open.expected, true)
	win = w.R.render("AoM_Window", {})
	T.truthy(hasText(win.content, "市外の期待速度"), "open")
	btn = nil
	findFold(win.content)
	btn.onClick()
	T.eq(t.state().sel.open.expected, false)
	t.reset()
end)

------------------------------------------------------------------------
-- the era popup's long vehicle list: the first few and "show more"
------------------------------------------------------------------------

local function sectionOf(pop, key)
	for _, s in ipairs(pop and pop.sections or {}) do
		if s.key == key then return s end
	end
end
local function vehiclesOf(pop) return sectionOf(pop, "vehicles") end

-- the fold buttons of a tree, in order (the new vehicles' first)
local function foldButtons(tree)
	local found = {}
	eachWidget(tree, function(t)
		if t.w == "Button" and classesOf(t)[1] == "aom-era-toggle" then found[#found + 1] = t end
	end)
	return found
end
local function moreButton(tree) return foldButtons(tree)[1] end

-- the vehicle card of a section's title row (the widget after it in the page)
local function cardOf(tree, label)
	local page = popScroll(tree).content.layout.children
	for i, c in ipairs(page) do
		if classesOf(c)[1] == "aom-era-title" and c.layout.children[1].text == label then return page[i + 1] end
	end
end

T.test("popup: more than 5 vehicles show 5 and a fold button; it opens them on the darker ground and back", function()
	local e = { region = "europe", setting = "auto", recordedYear = 1900 }
	local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	local pop = view.popup(input({ era = e, year = 1985, decade = 1980, vehicleModels = { meta = META } }))
	local v = vehiclesOf(pop)
	T.truthy(#v.rows > 5, "the 1980s have many")
	T.eq(v.limit, 5)
	T.eq(v.more, "あと " .. (#v.rows - 5) .. " 件")
	T.eq(v.less, "たたむ")
	-- the tooltips: base's word for "Show More", and folding back
	T.eq(v.moreTip, "さらに表示")
	T.eq(v.lessTip, "たたむ")
	local b = mockBuiltin()
	local clicked = {}
	local cb = { onMore = function(k) clicked[#clicked + 1] = k end }
	local tree = ui.eraPopup(b, pop, cb, { open = {} })
	for i = 1, 5 do T.truthy(hasText(tree, v.rows[i].text), "row " .. i) end
	T.eq(hasText(tree, v.rows[6].text), false, "the 6th folded")
	T.eq(hasText(tree, v.rows[#v.rows].text), false, "the last folded")
	-- the card: the first five on its own ground, then the fold button
	local card = cardOf(tree, "新しく登場する車両").layout.children
	T.eq(classesOf(card[1])[1], "aom-era-card-permanent")
	T.eq(#card[1].layout.children, 5)
	T.eq(classesOf(card[2])[1], "aom-era-toggle", "folded: no opened part")
	local btn = moreButton(tree)
	T.truthy(hasText(btn, v.more))
	-- no tooltip: the label says it, and a button scrolled out of sight
	-- still took the mouse in the game (its tooltip stood over the bottom bar)
	T.eq(btn.meta.tooltip, nil)
	-- the arrow at the bottom centre: down while folded, between spacers
	local inner = btn.content.layout.children
	T.truthy(hasClass(inner[1], "aom-spacer") and hasClass(inner[4], "aom-spacer"), "centred")
	T.eq(inner[2].w, "ImageView"); T.eq(inner[2].path, "::/gui/entity_window/design/collapse_down.tga")
	T.truthy(hasClass(inner[3], "font-scale-annotation"))
	btn.onClick()
	T.eq(clicked[1], "vehicles")
	local all = ui.eraPopup(b, pop, cb, { open = { vehicles = true } })
	for i = 1, #v.rows do T.truthy(hasText(all, v.rows[i].text), "open: row " .. i) end
	local openCard = cardOf(all, "新しく登場する車両").layout.children
	T.eq(classesOf(openCard[2])[1], "aom-era-card-collapsible", "the opened rows apart, on the darker ground")
	T.eq(#openCard[2].layout.children, #v.rows - 5)
	local up = moreButton(all)
	T.truthy(hasText(up, "たたむ"))
	T.eq(up.meta.tooltip, nil)
	T.eq(up.content.layout.children[2].path, "::/gui/entity_window/design/collapse_up.tga")
	-- no sel: folded
	T.truthy(hasText(ui.eraPopup(b, pop, cb), v.more))
	-- the text sections never fold
	for _, s in ipairs(pop.sections) do
		if not s.rows then T.eq(s.limit, nil, s.key) end
	end
end)

T.test("popup: the two vehicle lists open and fold apart", function()
	local b = mockBuiltin()
	local function rows(n, kind)
		local out = {}
		for i = 1, n do out[i] = { kind = kind, kindLabel = kind, text = kind .. " " .. i } end
		return out
	end
	local function sec(key, n, kind)
		return { key = key, label = key, rows = rows(n, kind), count = n .. " 件", limit = 5, more = "more " .. key, less = "less " .. key,
			moreTip = "さらに表示", lessTip = "たたむ" }
	end
	local pop = { heading = "h", sections = { sec("vehicles", 8, "bus"), sec("ended", 7, "ship") } }
	local clicked = {}
	local cb = { onMore = function(k) clicked[#clicked + 1] = k end }
	local folded = ui.eraPopup(b, pop, cb, { open = {} })
	local f = foldButtons(folded)
	T.eq(#f, 2, "a fold button each")
	f[2].onClick()
	T.eq(clicked[1], "ended", "the sale ends' own key")
	-- the sale ends open, the new vehicles still folded
	local one = ui.eraPopup(b, pop, cb, { open = { ended = true } })
	T.truthy(hasText(one, "ship 7"))
	T.eq(hasText(one, "bus 6"), false)
	T.truthy(hasText(foldButtons(one)[1], "more vehicles"))
	T.truthy(hasText(foldButtons(one)[2], "less ended"))
	-- the sale ends' icons: the kind's, as the new vehicles'
	T.eq(cardOf(one, "ended").layout.children[1].layout.children[1].layout.children[1].path,
		"::/game_mechanics/notifications/gui/icons/relation_ship_plus.tga")
end)

T.test("popup: 5 vehicles or fewer: no fold button; an empty list: no title", function()
	local b = mockBuiltin()
	local rows = {}
	for i, x in ipairs({ "a", "b", "c", "d", "e" }) do rows[i] = { text = x } end
	local pop = { heading = "h", sections = { { key = "vehicles", label = "v", count = "5 件", rows = rows } } }
	local tree = ui.eraPopup(b, pop, {}, { open = {} })
	T.eq(moreButton(tree), nil)
	for _, r in ipairs(rows) do T.truthy(hasText(tree, r.text)) end
	-- a limit with no more rows than it: no button either
	pop.sections[1].limit = 5
	T.eq(moreButton(ui.eraPopup(b, pop, {}, {})), nil)
	-- nothing in a list: view leaves the section out
	local plain = view.popup(input({ era = { region = "europe" }, decade = 1900, texts = setmetatable({ decadeText = function(...)
		local t, from = texts.decadeText(...)
		local c = {}
		for k, v in pairs(t) do c[k] = v end
		c.impacts = { vehicles = { ja = {}, en = {} }, systems = t.impacts and t.impacts.systems }
		return c, from
	end }, { __index = texts }) }))
	T.eq(sectionOf(plain, "vehicles"), nil); T.eq(sectionOf(plain, "ended"), nil)
	-- every written decade: a limit only over 5, on each list
	local e = { region = "europe", setting = "auto", recordedYear = 1900 }
	local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local p = view.popup(input({ era = e, year = d, decade = d, vehicleModels = { meta = META } }))
		for _, key in ipairs({ "vehicles", "ended" }) do
			local v = sectionOf(p, key)
			if v then T.eq(v.limit ~= nil, #v.rows > 5, key .. " " .. tostring(d)) end
		end
	end
end)

T.test("popup: show more in English", function()
	local e = { region = "europe", setting = "auto", recordedYear = 1900 }
	local pop = view.popup(input({ era = e, year = 1985, decade = 1980, lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end }))
	local v = vehiclesOf(pop)
	T.eq(v.more, (#v.rows - 5) .. " more")
	T.eq(v.less, "Show less")
	T.eq(v.moreTip, "Show More")
	T.eq(v.count, tostring(#v.rows))
end)

T.test("popup in the game: show more opens the list, another decade starts folded", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.state.data.f.era_and_region.recordedYear = 1900
	w.R.render("AoM_Button")
	T.truthy(t.openPopup(1980))
	local tree = popupTree(w)
	local btn = moreButton(tree)
	T.truthy(btn, "folded at first")
	btn.onClick()
	T.eq(t.state().popupSel.open.vehicles, true)
	tree = w.R.render("AoM_EraPopup", {})
	T.truthy(hasText(moreButton(tree), "たたむ"))
	-- show less: back to five and the "more" button
	moreButton(tree).onClick()
	T.eq(t.state().popupSel.open.vehicles, nil)
	tree = w.R.render("AoM_EraPopup", {})
	T.truthy(hasText(moreButton(tree), "あと"))
	moreButton(tree).onClick()
	-- another decade: folded again (shown only, per decade)
	t.openPopup(1970)
	T.eq(t.state().popupSel.open.vehicles, nil)
	tree = popupTree(w)
	local b70 = moreButton(tree)
	if b70 then T.truthy(hasText(b70, "あと"), "the 1970s start folded") end
	-- closed and opened again: folded
	moreButton(popupTree(w)) .onClick()
	t.closePopup()
	T.truthy(t.openPopup(1980))
	T.eq(t.state().popupSel.open.vehicles, nil)
	T.truthy(hasText(moreButton(popupTree(w)), "あと"))
	-- the empty first frame already has the fixed scroll area and a button
	local b = mockBuiltin()
	local empty = ui.eraPopup(b, nil, {})
	T.truthy(findWidget(empty, "ScrollArea"))
	T.eq(findWidget(empty, "ScrollArea").meta.class, "aom-era-scroll")
	t.reset()
end)

T.test("popup: its scroll area has one fixed size", function()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/era_popup.css.lua", "t", env))()
	env.data()
	local s = rules["Window!aom-era-window ScrollArea!aom-era-scroll"]
	T.eq(s.minSize[2], s.maxSize[2])
	T.eq(s.minSize[1], s.maxSize[1])
	T.truthy(rules["Window!aom-era-window Button!aom-era-toggle"])
end)

T.test("window in the game: the speed chart tree is kept while region, decade and language stay; mouse transparent", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	t.open("speed")
	local builds = 0
	local real = ui.speedChart
	ui.speedChart = function(...) builds = builds + 1 return real(...) end
	local function render()
		local win = w.R.render("AoM_Window", {})
		for _, fn in ipairs(w.R.mounts) do fn() end
		win = w.R.render("AoM_Window", {})
		-- the engine keeps the children with a localKey for the next render
		w.R.oldChildren = {}
		local function keep(x)
			if type(x) ~= "table" then return end
			if x.meta and x.meta.localKey then w.R.oldChildren[x.meta.localKey] = x end
			for k, v in pairs(x) do if k ~= "type" and type(v) == "table" then keep(v) end end
		end
		keep(win.content)
		return win
	end
	local ok, err = pcall(function()
		local win = render()
		local first = builds
		T.truthy(first > 0, "built once")
		T.truthy(hasText(win.content, "市外（ほかの町から）"))
		-- the pieces let the wheel through
		local n = 0
		local function walk(x)
			if type(x) ~= "table" then return end
			if x.w == "Component" and x.meta and type(x.meta.class) == "string" and x.meta.class:find("aom-ch-", 1, true) then
				n = n + 1
				T.eq(x.mouseTransparent, true, x.meta.class)
			end
			for k, v in pairs(x) do if k ~= "type" and type(v) == "table" then walk(v) end end
		end
		walk(win.content)
		T.truthy(n > 100)
		-- the same region, decade and language: the kept tree, not built again
		local key = next(w.R.oldChildren)
		win = render()
		win = render()
		T.eq(builds, first, "not built again")
		T.truthy(w.R.oldChildren[key], "the same key")
		-- another region: built again
		w.state.data.f.era_and_region.region = "japan"
		win = render()
		T.truthy(builds > first, "built for the new region")
		local second = builds
		-- another decade: built again
		w.year = 1995
		win = render()
		T.truthy(builds > second, "built for the new decade")
	end)
	ui.speedChart = real
	t.reset()
	if not ok then error(err, 0) end
end)

T.test("chart key: the same for the same chart, different for region, decade, language", function()
	local base = ui.chartKey(speedChartBlock({ year = 1985, era = { region = "europe" } }))
	T.eq(ui.chartKey(speedChartBlock({ year = 1987, era = { region = "europe" } })), base, "the same decade")
	T.truthy(ui.chartKey(speedChartBlock({ year = 1995, era = { region = "europe" } })) ~= base, "decade")
	T.truthy(ui.chartKey(speedChartBlock({ year = 1985, era = { region = "japan" } })) ~= base, "region")
	T.truthy(ui.chartKey(speedChartBlock({ year = 1985, era = { region = "europe" }, lang = "en",
		tr = function(id, key, fb) return tr(id, key, fb, "en") end })) ~= base, "language")
end)

T.test("chart scale: a step with a fraction in the player's language, drawn and part of the key", function()
	-- a table up to 12 km/h: the scale goes by 2.5
	local model = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
	local real = model.expectedTable
	model.expectedTable = function(region)
		local out = real(region)
		for i, e in ipairs(out) do e.intercityKmh = 12 * i / #out end
		return out
	end
	local ok, err = pcall(function()
		local function labels(blk)
			local out = {}
			for _, p in ipairs(ui.chartPieces(blk, blk.charts[1])) do if p.class == "aom-ch-ylabel" then out[#out + 1] = p.text end end
			return table.concat(out, " ")
		end
		local en, de = speedChartBlock({ lang = "en" }), speedChartBlock({ lang = "de" })
		T.eq(en.charts[1].step, 2.5)
		T.eq(labels(en), "0 2.5 5 7.5 10 12.5")
		T.eq(labels(de), "0 2,5 5 7,5 10 12,5")
		-- the scale alone changed: drawn again
		local key = ui.chartKey(en)
		en.charts[1].scale = de.charts[1].scale
		T.truthy(ui.chartKey(en) ~= key, "the labels are in the key")
	end)
	model.expectedTable = real
	if not ok then error(err, 0) end
end)

-- Lines of the rules tabs are written by several people on separate
-- branches; an option key or a feature renamed on one branch would leave a
-- line showing nothing, unnoticed until someone opens the window
T.test("rules tabs: every line names a listed feature, its option is one of that feature's params", function()
	local list = assert(dofile(T.root .. "/content/features/index.lua"))
	local listed = {}
	for _, id in ipairs(list) do listed[id] = true end
	local function hasParam(id, key)
		for _, p in ipairs(T.feature(id).params or {}) do
			if p.key == key then return true end
		end
		return false
	end
	local lines = 0
	for _, t in ipairs(tabs.TABS) do
		local own = {}
		for _, it in ipairs(t.features or {}) do
			own[it.id] = true
			T.truthy(listed[it.id], tostring(t.key) .. ": a line for " .. tostring(it.id) .. ", not in index.lua")
		end
		local function needs(what, list)
			for _, n in ipairs(list or {}) do
				T.truthy(listed[n], tostring(t.key) .. ": " .. what .. " needs " .. tostring(n) .. ", not in index.lua")
			end
		end
		for _, p in ipairs(t.background or {}) do needs("background", p.needs) end
		for _, h in ipairs(t.hints or {}) do needs("hint", h.needs) end
		for _, g in ipairs(t.groups or {}) do
			for _, r in ipairs(g.rows) do
				lines = lines + 1
				needs("row", r.needs)
				-- "enabled": another feature's switch (registry.options gives it
				-- to every feature), read only to pick a row's alt line; the row
				-- does not show that feature's setting, so it need not need it
				if r.option and r.option[2] == "enabled" then
					T.truthy(listed[r.option[1]], t.key .. ": option " .. tostring(r.option[1]) .. ".enabled, not in index.lua")
					T.truthy(r.option.alt and r.option.alt.value == false and r.option.alt.res, t.key .. ": a switch option is for an alt line when off")
				elseif r.option then
					T.truthy(listed[r.option[1]] and hasParam(r.option[1], r.option[2]), t.key .. ": option " .. tostring(r.option[1]) .. "." .. tostring(r.option[2]) .. " is not one of its params")
					-- the row is shown with that feature: it is one of the row's needs
					local named = false
					for _, n in ipairs(r.needs or {}) do if n == r.option[1] then named = true end end
					T.truthy(named, t.key .. ": a row naming " .. r.option[1] .. "'s setting needs it")
				end
			end
		end
	end
	T.truthy(lines > 0, "some lines")
end)

------------------------------------------------------------------------
-- looks: text width, button frames, the footer (decision 2026-11-16:
-- text in the left 70 %, buttons that read as text, the page turning at
-- the left)
------------------------------------------------------------------------

local function popupCss()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/era_popup.css.lua", "t", env))()
	env.data()
	return rules
end


T.test("looks: the window's text wraps in the game at the page's inner width, not at a narrow fixed width", function()
	local rules = windowCss()
	local page = rules["Window!aom-window !aom-page"]
	local pad = page.padding
	-- inner width: the page (the 1100 window's scroll area less its 8 px
	-- scroll bar, D-20261215-11) less its left / right padding
	local inner = page.maxSize[1] - pad[2] - pad[4]
	-- a section's title (base's title-only ContentCard): wraps at a
	-- maximum inside the page, so its heading line keeps room beside it
	local hd = rules["Window!aom-window TextView!aom-heading"]
	T.eq(hd.textAutoWrap, true)
	T.eq(hd.size, nil, "no fixed width: the line takes the rest of the row")
	T.truthy(hd.maxSize[1] + hd.margin[2] + hd.margin[4] < inner, "inside the page with its margins and some line")
	-- the window's gold (D-20261117-18), its heading line too
	T.eq(hd.color[1], 1.0); T.eq(hd.color[2], 0.85); T.eq(hd.color[3], 0.5)
	T.eq(rules["Window!aom-window ImageView!aom-title-decor"].color[2], 0.85, "the line in the same gold")
	T.eq(hd.fontSize, nil)
	T.truthy(rules["Window!aom-window ImageView!aom-title-decor"].gravity[1] == -1, "the line takes the free width")
	-- the background paragraphs: at most 860 (a long line reads badly)
	T.eq(rules["Window!aom-window TextView!aom-why"].size[1], 860)
	for _, cls in ipairs({ "aom-text", "aom-subtitle", "aom-small" }) do
		local r = rules["Window!aom-window TextView!" .. cls]
		T.truthy(r, cls)
		T.eq(r.textAutoWrap, true, cls .. ": wraps in the game")
		T.truthy(r.size[1] <= inner and r.size[1] >= inner - 8, cls .. ": the page's inner width (a few spare): " .. r.size[1])
		T.eq(r.maxSize[1], r.size[1], cls)
		local m = r.margin or { 0, 0, 0, 0 }
		T.truthy(m[2] + m[4] + r.size[1] <= inner, cls .. ": inside the page with its margins")
	end
	local ft = rules["Window!aom-window TextView!aom-feature-text"]
	T.eq(ft.textAutoWrap, true)
	T.eq(ft.size[1] + ft.margin[4], rules["Window!aom-window TextView!aom-text"].size[1], "the indented feature text ends at the same edge")
	local fname = rules["Window!aom-window TextView!aom-feature-name"]
	T.eq(fname.textAutoWrap, true)
	T.truthy(fname.size[1] < inner and fname.size[1] > inner / 2, "the name leaves room for on / off beside it")
	-- the text goes out unbroken: no line break of the view's own in any
	-- tab's paragraphs (the breaks at 38 full-width characters were the 70 %)
	local snap = view.snapshot(input({ year = 1985 }))
	local b = mockBuiltin()
	local n = 0
	for _, tab in ipairs(snap.tabs) do
		for _, page in ipairs(tab.pages or { { blocks = tab.blocks } }) do
			for _, blk in ipairs(page.blocks or {}) do
				if blk.kind == "p" or blk.kind == "why" or blk.kind == "h" or blk.kind == "sub" or blk.kind == "hint" or blk.kind == "rule" then
					T.eq(blk.text:find("\n", 1, true), nil, tab.key .. ": " .. blk.text)
					n = n + 1
				end
			end
		end
		-- every TextView of the tab outside a button, the table cells and
		-- the chart has a class whose rule wraps
		local tree = winOf(b, snap, { tab = tab.key, open = { expected = true } }, {})
		local function walk(t, inButton)
			if type(t) ~= "table" then return end
			if t.w == "TextView" and not inButton then
				local cls = classesOf(t)[1] or "?"
				-- (aom-header-title: the tab's title, one short line)
				-- (aom-tab: a tab's name in base's TabWidget, one short line)
				-- (the statistics tab's number cells: an amount, one short line;
				-- its names wrap)
				local statNum = cls == "aom-stat-num" or cls == "aom-stat-share" or cls == "aom-stat-t1-num" or cls == "aom-stat-t1-signed"
					or cls == "aom-stat-top-value" or cls == "aom-stat-key-text" or cls:find("^aom%-stat%-t3%-num%-") or cls:find("^aom%-stat%-t3%-signed%-")
					or cls:find("^aom%-stat%-t3%-veh%-")
				if not (cls:find("^aom%-cell") or cls:find("^aom%-ch%-") or cls == "aom-page-count" or cls == "aom-on" or cls == "aom-off" or cls == "aom-header-title" or cls == "aom-tab" or cls == "aom-rule-arrow" or statNum) then
					local r = rules["Window!aom-window TextView!" .. cls]
					T.truthy(r and r.textAutoWrap == true, tab.key .. ": " .. cls .. " wraps")
				end
			end
			-- (a ComboBox's items: one short line each, as a button's)
			local btn = inButton or t.w == "Button" or t.w == "ToggleButtonGroup" or t.w == "ComboBox"
			for k, v in pairs(t) do if k ~= "type" and type(v) == "table" then walk(v, btn) end end
		end
		walk(tree, false)
	end
	T.truthy(n > 10, "paragraphs looked at")
	-- a rule row's three columns fill the text width (the arrow: one
	-- character, fixed)
	local cond, arrow, res = rules["Window!aom-window TextView!aom-rule-cond"], rules["Window!aom-window TextView!aom-rule-arrow"], rules["Window!aom-window TextView!aom-rule-res"]
	-- inside the rule box: its padding on both sides and its 1 px frame
	local rbox = rules["Window!aom-window !aom-rule-box"]
	T.eq(cond.size[1] + arrow.maxSize[1] + res.size[1] + rbox.padding[2] + rbox.padding[4] + 2, rules["Window!aom-window TextView!aom-text"].size[1])
	T.eq(cond.size[2], -1, "as high as its text"); T.eq(res.size[2], -1)
	-- the background: wraps at the text width, as high as its text (four sentences are not cut)
	local why = rules["Window!aom-window TextView!aom-why"]
	T.eq(why.textAutoWrap, true); T.eq(why.size[2], -1); T.eq(why.maxSize[2], -1)
	local v, vn = rules["Window!aom-window TextView!aom-value"], rules["Window!aom-window TextView!aom-value-name"]
	T.truthy(v.size[1] + vn.size[1] <= rules["Window!aom-window TextView!aom-text"].size[1])
end)

T.test("looks: the era popup's text and heading wrap at its inner width", function()
	local rules = popupCss()
	local scroll = rules["Window!aom-era-window ScrollArea!aom-era-scroll"]
	local pad = rules["Window!aom-era-window !aom-era-page"].padding
	local inner = scroll.size[1] - pad[2] - pad[4] - 8
	for _, cls in ipairs({ "aom-era-text", "aom-era-small", "aom-era-credit" }) do
		local r = rules["Window!aom-era-window TextView!" .. cls]
		T.eq(r.textAutoWrap, true, cls)
		T.truthy(r.size[1] <= inner and r.size[1] >= inner - 8, cls .. ": " .. r.size[1])
	end
	local textW = rules["Window!aom-era-window TextView!aom-era-text"].size[1]
	-- a section's title: wraps at a maximum, leaving its count and line room
	local lb = rules["Window!aom-era-window TextView!aom-era-label"]
	T.eq(lb.textAutoWrap, true); T.eq(lb.size, nil)
	T.truthy(lb.maxSize[1] + lb.margin[2] + lb.margin[4] < textW)
	-- a vehicle row: the icon (24), the gap and the text inside the card
	local rt = rules["Window!aom-era-window TextView!aom-era-row-text"]
	T.eq(rt.textAutoWrap, true)
	local card = rules["Window!aom-era-window !aom-era-card-permanent"].padding
	T.truthy(card[2] + card[4] + 24 + rt.margin[4] + rt.size[1] + 2 <= textW, "the row inside the card with its frame")
	T.eq(rules["Window!aom-era-window ImageView!aom-era-kind"].size[1], 24)
	T.eq(rules["Window!aom-era-window !aom-era-kind-ghost"].size[1], 24, "the ghost keeps the icon's room")
	local h = rules["Window!aom-era-window TextView!aom-era-heading"]
	T.eq(h.textAutoWrap, true)
	-- the AoM tag before it: 40 wide (logo.css.lua: 32 + 4 + 4); in the page now
	local badge = rules["Window!aom-era-window !aom-era-badge"]
	-- above the scroll area now (no scroll bar beside it), with the
	-- page's side margins: as wide as the scroll area
	T.eq(badge.margin[4] + 40 + h.size[1] + h.margin[2] + h.margin[4], scroll.size[1], "the tag and the heading as wide as the scroll area")
	-- the scroll area gave the heading its line (the tag's 24 and its
	-- margins): the window keeps its outer size
	T.eq(scroll.size[2] + badge.margin[1] + 24 + badge.margin[3], 560, "560 shared by the heading and the scroll area (05: 420 left one and a half lines)")
end)

T.test("looks: every button of the window shows a frame or a fill before the mouse comes", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input({ year = 1985 }))
	local seen = {}
	local tabs = {}
	for _, t in ipairs(snap.tabs) do tabs[#tabs + 1] = { tab = t.key, page = 1, open = {} } end
	tabs[#tabs + 1] = { tab = "intro", page = 2 }
	tabs[#tabs + 1] = { tab = "speed", open = {} }
	for _, sel in ipairs(tabs) do
		eachWidget(winOf(b, snap, sel, {}), function(t)
			if t.w == "Button" then
				local cs = classesOf(t)
				local framed = false
				for _, c in ipairs(cs) do if c == "primary" or c == "secondary" then framed = true end end
				-- the folds (base's arrow with a label) stay plain, as base's cards' fold
				if cs[1] == "aom-more" or cs[1] == "aom-group-toggle" then T.eq(framed, false, table.concat(cs, ","))
				else T.truthy(framed, table.concat(cs, ",") .. ": base's primary / secondary look") end
				seen[cs[1]] = true
			end
		end)
	end
	for _, c in ipairs({ "aom-nav", "aom-decade", "aom-fold" }) do T.truthy(seen[c], c .. " looked at") end
	T.eq(seen["aom-close"], nil, "no Close button on any tab")
	-- before the first snapshot: no button at all (no Close either)
	eachWidget(winOf(b, nil, {}, {}), function(t)
		T.truthy(t.w ~= "Button", "the first frame has no Close")
	end)
	-- the tabs: base's TabWidget draws its tabs and their frames; no tab
	-- rule of ours (the ToggleButtonGroup frames are gone with it)
	local rules = windowCss()
	for sel in pairs(rules) do T.eq(sel:find("ToggleButtonGroup", 1, true), nil, sel) end
	local tw = rules["Window!aom-window TabWidget!aom-tabs"]
	T.truthy(tw, "placed under the heading row")
	T.eq(tw.backgroundColor1, nil); T.eq(tw.borderColor, nil)
	-- the footer: as wide as the column by gravity (no width of its own
	-- that its padding could push past the scroll area's)
	local f = rules["Window!aom-window !aom-footer"]
	T.eq(f.gravity[1], -1)
	T.eq(f.size, nil)
	T.eq(rules["Window!aom-window !aom-spacer"].gravity[1], -1, "the spacer takes the free width")
	-- base's colours read from the game when there (the on / off states);
	-- the fallback otherwise
	local env = setmetatable({}, { __index = _G })
	local got = {}
	env.api = { gui = { genericRep = {
		find = function(n) got.find = got.find or n return 7 end,
		get = function(id) return { data = { NeutralMedium = { 1, 0, 0, 1 } } } end,
	} } }
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) got[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	T.eq(got.find, "::/gui/main/default_colors.gres")
	T.eq(got["Window!aom-window TextView!aom-off"].color[1], 1, "the game's NeutralMedium")
	-- on: the window's green (D-20261117-18), whatever the game's colours
	local on = got["Window!aom-window TextView!aom-on"].color
	T.eq(on[1], 0.45); T.eq(on[2], 0.85); T.eq(on[3], 0.5)
	-- the fallback: base's NeutralMedium #808080; the green the same
	T.eq(rules["Window!aom-window TextView!aom-off"].color[1], 0.5)
	T.eq(rules["Window!aom-window TextView!aom-on"].color[2], 0.85)
end)

T.test("looks: the era popup's one button in gold on the sepia, as before ui-window; not base's primary", function()
	local rules = popupCss()
	local b = mockBuiltin()
	local pop = view.popup(input({ era = { region = "europe" }, decade = 1980 }))
	local btn = popButton(ui.eraPopup(b, pop, {}))
	T.eq(hasClass(btn, "primary"), false, "base's primary blue would not suit the sepia")
	T.truthy(hasClass(btn, "aom-era-close"))
	local close = rules["Window!aom-era-window Button!aom-era-close"]
	T.eq(close.borderColor[1], 0.93, "framed in gold")
	T.eq(close.backgroundColor1[1], 0.42); T.eq(close.backgroundColor1[2], 0.30); T.eq(close.backgroundColor1[3], 0.14)
	T.truthy(rules["Window!aom-era-window Button!aom-era-close:hover"].borderColor, "its own hover, not base's blue")
	T.truthy(rules["Window!aom-era-window Button!aom-era-toggle:hover"].backgroundColor1, "the fold's own hover too")
	T.eq(rules["Window!aom-era-window Button!aom-era-more"], nil, "the old show-more button stays gone (the fold bar took it)")
end)

-- the banner ImageView in a tree, nil without (the section titles' lines
-- are ImageViews too)
local function bannerIn(tree)
	local found = nil
	eachWidget(tree, function(t) if t.w == "ImageView" and hasClass(t, "aom-banner") then found = t end end)
	return found
end

-- the banner's file: the mod's path ("<modId>::/x" is content/x) on disk
local function bannerFile(path)
	local rest = tostring(path):match("^hummer_age_of_mobility::(/.+)$")
	return rest and (T.root .. "/content" .. rest) or nil
end

-- width, height, bits per pixel and image type of a TGA (its 18-byte header)
local function tgaHeader(file)
	local fh = io.open(file, "rb")
	if not fh then return nil end
	local h = fh:read(18)
	fh:close()
	if not h or #h < 18 then return nil end
	return { type = h:byte(3), w = h:byte(13) + 256 * h:byte(14), h = h:byte(15) + 256 * h:byte(16), bpp = h:byte(17), desc = h:byte(18) }
end

T.test("welcome banner: on top of the first page only, above the heading, as an ImageView of its own class", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input())
	local intro = snap.tabs[1]
	local first = intro.pages[1].blocks
	T.eq(first[1].kind, "image")
	T.eq(first[1].path, view.WELCOME_IMAGE)
	T.eq(first[2].kind, "h", "the heading right under it")
	T.truthy(intro.blocks == first, "a plain reader of the tab sees it too")
	for i = 2, #intro.pages do
		for _, blk in ipairs(intro.pages[i].blocks) do T.truthy(blk.kind ~= "image", "page " .. i .. ": no banner") end
	end
	-- the rule tabs have none
	for _, tab in ipairs(snap.tabs) do
		if tab.key ~= "intro" then
			for _, blk in ipairs(tab.blocks or {}) do T.truthy(blk.kind ~= "image", tab.key) end
		end
	end
	-- English: the same picture (it holds no words of a language)
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end }))
	T.eq(en.tabs[1].pages[1].blocks[1].path, view.WELCOME_IMAGE)
	-- the tree: the page's column starts with the picture, then the text
	local tree = winOf(b, snap, { tab = "intro", page = 1 }, {})
	local page = winScroll(tree).content.layout
	local img = page.children[1]
	T.eq(img.w, "ImageView")
	T.truthy(hasClass(img, "aom-banner"))
	T.eq(img.path, view.WELCOME_IMAGE)
	T.eq(img.scaling, "fit", "AutoFit: its shape kept inside the class's maximum")
	-- the heading: base's title-only ContentCard look (title + its line)
	T.truthy(hasClass(page.children[2], "aom-section-title"))
	T.eq(page.children[2].layout.children[1].text, "モビリティの時代へようこそ")
	T.eq(bannerIn(winScroll(winOf(b, snap, { tab = "intro", page = 2 }, {}))), nil, "page 2: none (in the scroll area)")
end)

T.test("welcome banner: the path is a TGA in the mod, of the CSS's shape, inside the page's width and the window's height", function()
	local file = bannerFile(view.WELCOME_IMAGE)
	T.truthy(file, "a path of this mod: " .. tostring(view.WELCOME_IMAGE))
	T.truthy(view.WELCOME_IMAGE:match("%.tga$"), "TGA, as base's GUI pictures")
	local h = tgaHeader(file)
	T.truthy(h, "the file is there: " .. tostring(file))
	T.truthy(h.type == 2 or h.type == 10, "true colour, raw or RLE")
	T.truthy(h.bpp == 24 or h.bpp == 32)
	T.eq(h.w, 2072); T.eq(h.h, 400)
	-- rows stored bottom-up (descriptor bit 5 clear), as base's large GUI
	-- pictures; compose_welcome.sh flips before writing to get this
	T.eq(math.floor(h.desc / 32) % 2, 0, "bottom-left origin")
	-- beside the feature's code: commit_feature.sh takes it along
	T.truthy(file:find("/content/features/aom_window/", 1, true))
	local rules = windowCss()
	local r = rules["Window!aom-window ImageView!aom-banner"]
	T.truthy(r, "a rule of its own")
	T.eq(r.size, nil, "a maximum, not a size: what the game draws for an image it cannot load stays inside it")
	T.eq(r.minSize, nil)
	local textW = rules["Window!aom-window TextView!aom-text"].maxSize[1]
	T.truthy(r.maxSize[1] <= textW, "inside the text width")
	T.eq(r.gravity[1], 0.5, "centred when narrower")
	T.near(r.maxSize[1] / r.maxSize[2], h.w / h.h, 0.01, "the picture's shape: AutoFit fills the box")
	T.truthy(h.w >= 1.95 * r.maxSize[1], "sharp up to about 2x UI scale")
	local scroll = rules["Window!aom-window ScrollArea!aom-scroll"].maxSize
	T.truthy(r.maxSize[1] < scroll[1])
	T.truthy(r.maxSize[2] + (r.margin and r.margin[3] or 0) <= scroll[2] - 180, "the heading and the first paragraphs still in view under it")
end)

T.test("welcome banner: no path or an empty one: no picture, the first page is its text; a block without a path draws nothing", function()
	local b = mockBuiltin()
	local keep = view.WELCOME_IMAGE
	for _, missing in ipairs({ false, "" }) do
		view.WELCOME_IMAGE = missing or nil
		local ok, snap = pcall(view.snapshot, input())
		view.WELCOME_IMAGE = keep
		T.truthy(ok, tostring(snap))
		local first = snap.tabs[1].pages[1].blocks
		T.eq(first[1].kind, "h", "the heading first")
		local tree = winOf(b, snap, { tab = "intro", page = 1 }, {})
		T.eq(bannerIn(winScroll(tree)), nil, "none in the scroll area")
		T.truthy(hasText(tree, "モビリティの時代へようこそ"))
	end
	T.eq(view.WELCOME_IMAGE, keep)
	-- an image block with no usable path (an odd snapshot): skipped, the rest drawn
	for _, odd in ipairs({ { kind = "image" }, { kind = "image", path = "" }, { kind = "image", path = 7 } }) do
		local tab = { key = "intro", title = "x", pages = { { blocks = { odd, { kind = "p", text = "body" } }, label = "1 / 1" } } }
		local c = ui.tabContent(b, {}, tab, {}, { page = 1 })
		T.eq(#c.children, 1, "only the text")
		T.eq(c.children[1].text, "body")
	end
	-- the builtin of a game without ImageViewScaling: the picture still goes in
	local bare = mockBuiltin()
	bare.type.ImageViewScaling = nil
	local c = ui.tabContent(bare, {}, { blocks = { { kind = "image", path = "x.tga" } } }, {}, nil)
	T.eq(c.children[1].w, "ImageView"); T.eq(c.children[1].scaling, nil)
end)

-- regression for the merge of the closure, vehicle price, upgrades and
-- UI fix branches: the rows the first three added to tabs.lua must come through
-- the snapshot and the new layout (text unbroken for the game's wrapping,
-- the close button and the page turning in the footer), next to the rows
-- that were there before.
T.test("merged rows: closure, trade record, upgrades and the price index lines show in the footer layout", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	local pol = tabByKey(snap, "pollution")
	local ids = {}
	for _, it in ipairs(tabs.TABS) do
		if it.key == "pollution" then for _, l in ipairs(it.features) do ids[#ids + 1] = l.id end end
	end
	local order = table.concat(ids, ",")
	-- trade_record only records: not in this window (J-10)
	T.truthy(order:find("industry_auto_extend_off,industry_closure,prospecting_off,greenify_off,industry_upgrades,emission_factors", 1, true), order)
	T.truthy(ruleText(pol, "prospecting_off"):find("資源調査", 1, true), "prospecting_off's row (D-20261119-07)")
	T.eq(order:find("trade_record", 1, true), nil)
	T.eq(ruleText(pol, "trade_record"), "")
	T.truthy(ruleText(pol, "industry_closure"):find("閉鎖", 1, true))
	T.truthy(ruleText(pol, "industry_upgrades"):find("公害対策", 1, true))
	-- how the factors multiply is the mod's inside: no row (D-20261225-12)
	T.eq(ruleText(pol, "emission_factors"), "")
	-- J-2: the upgrades under small headings of their own
	-- (as base's folds, one per group: the UI review 22)
	local subs = {}
	for _, x in ipairs(blocks(pol, "more")) do subs[#subs + 1] = x.title end
	local st = table.concat(subs, "|")
	for _, w in ipairs({ "産業の公害対策", "増産", "在庫の増強" }) do T.truthy(st:find(w, 1, true), w) end
	local why = {}
	for _, p in ipairs(blocks(pol, "why")) do why[#why + 1] = p.text end
	-- the "does not thin out industries" note was dropped: a disclaimer of
	-- something the mod does not do read as noise
	T.eq(table.concat(why, "\n"):find("産業を減らしたりはしません", 1, true), nil, "no thin-out note")
	local econ = tabByKey(snap, "economy")
	T.truthy(ruleText(econ, "price_index"):find("値上がりした分は、建てた直後に請求されます", 1, true), "price_index rows: the builds' difference")
	local names = { ["名前:industry_closure"] = ruleRows(pol, "industry_closure")[1].res, ["名前:industry_upgrades"] = ruleRows(pol, "industry_upgrades")[1].res }
	-- drawn: in the scroll area, the footer (spacer ... close) under it
	-- (the groups fold: opened all for this look)
	local open = {}
	for gi = 1, 12 do open[view.groupKey("pollution", gi)] = true end
	local tree = winOf(b, snap, { tab = "pollution", open = open }, {})
	T.truthy(hasText(tree, names["名前:industry_closure"]))
	T.truthy(hasText(tree, names["名前:industry_upgrades"]))
	T.eq(winFooter(tree), nil, "no pages on a rules tab: no footer row")
end)

T.test("diagnostic state lines: once per load, again only when the decision changes", function()
	local w = game(1900, nil, { fresh = true })
	w.tick()
	T.eq(w.logsWith("era_and_region: decade record 1900 (pending 1900, notices=window"), 1)
	T.eq(w.logsWith("aom_window: game state welcome=undecided"), 1)
	w.tick(); w.tick()
	T.eq(w.logsWith("decade record"), 1, "same record: no new line")
	T.eq(w.logsWith("aom_window: game state welcome=due era pending=1900 seen=none region=europe"), 1, "decided: one line")
	T.eq(w.logsWith("game state"), 2)
	w.frame(); w.frame(); w.frame()
	T.eq(w.logsWith("aom_window: GUI up (react has read: button or window there), welcome=due era pending=1900"), 1, "the TICK made the mock button read")
	T.eq(w.logsWith("GUI up"), 1, "not every frame")
	-- the GUI is told the welcome page opened, then closed; then the decade
	w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { welcome = "shown" })
	w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { welcome = "shown" })
	T.eq(w.logsWith("welcome page shown (GUI)"), 1)
	w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { welcome = "closed" })
	T.eq(w.logsWith("welcome page closed (GUI)"), 1)
	w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { decade = 1900 })
	w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { decade = 1900 })
	T.eq(w.logsWith("era introduction 1900 shown (GUI)"), 1)
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = 1900, welcome = true })
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { decade = 1900, welcome = true })
	T.eq(w.logsWith("seen recorded: welcome page, decade 1900 (seen=1900)"), 1, "once: the second changes nothing")
	w.frame()
	T.eq(w.logsWith("GUI up"), 2, "changed: a new line")
	T.eq(w.logsWith("welcome=seen/closed era pending=1900 seen=1900 shown=1900"), 1)
	-- a load in the same Lua state: the clocks go back, the lines come again
	w.gameTime = 1000
	w.appTime = 1
	w.tick()
	T.eq(w.logsWith("decade record"), 2)
	w.gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.logsWith("GUI up"), 3)
	T.eq(w.logsWith("GUI up (react silent so far)"), 1, "a load forgets the old react reads")
	-- a new decade: one line
	w.year = 1910
	w.tick(); w.tick()
	T.eq(w.logsWith("decade record 1910 (pending 1910"), 1)
	-- keep the shared GUI clock ahead of the one this test sent back
	clock = clock + 1000
end)

------------------------------------------------------------------------
-- the AoM lettering (logo.lua, logo.css.lua): the button's face and the
-- tag beside AoM's headings
------------------------------------------------------------------------


local function css(file)
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		-- a stylesheet loads base's modules only
		error("stylesheet requires " .. tostring(name))
	end
	assert(loadfile(T.root .. "/content/features/aom_window/" .. file, "t", env))()
	env.data()
	return rules
end

-- the tag as logo.badge builds it: the slate Component holding the lettering
local function isBadge(t)
	if type(t) ~= "table" or t.w ~= "Component" or not hasClass(t, "aom-logo-badge") then return false end
	local img = t.layout and t.layout.children and t.layout.children[1]
	return type(img) == "table" and img.w == "ImageView" and img.path == logo.PATH and hasClass(img, "aom-logo-badge-image")
end

T.test("logo: the file is a 96x48 TGA of this mod, white with alpha, rows bottom-up like most of base's", function()
	local file = bannerFile(logo.PATH)
	T.truthy(file, "a path of this mod: " .. tostring(logo.PATH))
	T.truthy(file:find("/content/features/aom_window/aom_logo@2x.tga", 1, true), file)
	local h = tgaHeader(file)
	T.truthy(h, "the file is there: " .. tostring(file))
	T.eq(h.type, 2, "raw true colour")
	T.eq(h.bpp, 32)
	T.eq(h.w, 96); T.eq(h.h, 48)
	T.eq(h.desc % 16, 8, "8 alpha bits")
	T.eq(math.floor(h.desc / 32) % 2, 0, "bottom-left origin")
	-- white wherever it shows: the CSS colour is the only tint
	local fh = assert(io.open(file, "rb"))
	local data = fh:read("*a")
	fh:close()
	local shown, other = 0, 0
	for i = 19, 18 + 96 * 48 * 4, 4 do
		if data:byte(i + 3) > 0 then
			shown = shown + 1
			if data:byte(i) ~= 255 or data:byte(i + 1) ~= 255 or data:byte(i + 2) ~= 255 then other = other + 1 end
		end
	end
	T.truthy(shown > 500, "the lettering is there: " .. shown)
	T.eq(other, 0, "no colour but white")
end)

T.test("logo: the AoM button's face is the lettering (an ImageView of the logo), not base's temple", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.R.render("AoM_Button")
	w.frame()
	local btn = w.R.render("AoM_Button").children[1]
	T.eq(btn.w, "ToggleButton")
	T.eq(btn.content.w, "ImageView")
	T.eq(btn.content.path, logo.PATH)
	T.eq(btn.content.meta.class, "aom-button-logo")
	T.truthy(btn.content.meta.tooltip, "the tooltip kept")
	T.eq(tostring(btn.content.path):find("temple", 1, true), nil)
	local src = assert(io.open(T.root .. "/content/features/aom_window/window.script.lua")):read("*a")
	T.eq(src:find("building_temple", 1, true), nil, "no borrowed icon left")
	-- 30x15 inside the 32x32 face (size is the face, the padding outside it)
	local rules = windowCss()
	local r = rules["ToggleButton!aom-button ImageView!aom-button-logo"]
	T.eq(r.size[1], 30); T.eq(r.size[2], 15)
	T.eq(r.maxSize[1], 30); T.eq(r.maxSize[2], 15)
	T.eq(r.size[1], 2 * r.size[2], "the lettering's 2:1")
	local b = rules["ToggleButton!aom-button"]
	T.truthy(b.size[1] > r.size[1] and b.size[2] > r.size[2], "room around the lettering")
end)

T.test("button: one outer box with UI Overhaul's toggles and base's layer buttons, 42x43", function()
	local rules = windowCss()
	-- the rules name the button by its classes; a selector with the
	-- plugin's name "R::AoM_Button" matched nothing ("_" ends the name)
	for sel in pairs(rules) do
		T.eq(sel:find("AoM_Button", 1, true), nil, sel .. ": a selector that cannot match")
	end
	local b = rules["ToggleButton!aom-button"]
	T.truthy(b, "the button's rule")
	T.truthy(rules["ToggleButton!aom-button ImageView!aom-button-logo"], "the lettering's rule")
	for i = 1, 2 do
		T.eq(b.size[i], 32); T.eq(b.minSize[i], 32); T.eq(b.maxSize[i], 32)
	end
	for i = 1, 4 do T.eq(b.padding[i], 4, "padding " .. i) end
	T.eq(b.margin[1], 1); T.eq(b.margin[2], 1); T.eq(b.margin[3], 2); T.eq(b.margin[4], 1)
	-- the outer box as the game measures it: face + padding + margin
	-- (top, right, bottom, left), theirs measured 42 x 43
	T.eq(b.size[1] + b.padding[2] + b.padding[4] + b.margin[2] + b.margin[4], 42, "outer width")
	T.eq(b.size[2] + b.padding[1] + b.padding[3] + b.margin[1] + b.margin[3], 43, "outer height")
	-- the classes the rules name are the ones the button is drawn with
	local w = game(1900)
	w.ui().reset()
	w.R.render("AoM_Button")
	w.frame()
	local btn = w.R.render("AoM_Button").children[1]
	T.truthy(hasClass(btn, "aom-button"), "the ToggleButton's class")
	T.truthy(hasClass(btn.content, "aom-button-logo"), "the ImageView's class")
end)

T.test("logo: the tag is 40x24 on #3b4a5c, the lettering 32x16 in #bcd3ee, tinted by the CSS colour", function()
	local rules = css("logo.css.lua")
	local tag = rules["!aom-logo-badge"]
	T.truthy(tag, "the tag's rule")
	for i, v in ipairs({ 0x3b, 0x4a, 0x5c, 255 }) do T.near(tag.backgroundColor[i] * 255, v, 0.01); T.near(logo.TAG_BG[i] * 255, v, 0.01) end
	local img = rules["ImageView!aom-logo-badge-image"]
	T.eq(img.size[1], 32); T.eq(img.size[2], 16)
	T.eq(img.maxSize[1], 32); T.eq(img.maxSize[2], 16)
	for i, v in ipairs({ 0xbc, 0xd3, 0xee }) do T.near(img.color[i] * 255, v, 0.01); T.near(logo.INK[i] * 255, v, 0.01) end
	T.eq(img.size[1] + img.margin[2] + img.margin[4], 40, "the tag's width")
	T.eq(img.size[2] + img.margin[1] + img.margin[3], 24, "the tag's height")
	-- the tree
	local b = mockBuiltin()
	local badge = logo.badge(b, "x-where")
	T.truthy(isBadge(badge))
	T.truthy(hasClass(badge, "x-where"))
	T.eq(badge.layout.children[1].scaling, "fit", "AutoFit: the 96x48 picture fills the box")
	T.eq(logo.badge(b).meta.class, "aom-logo-badge")
	-- a builtin without ImageViewScaling: still drawn
	local bare = mockBuiltin()
	bare.type.ImageViewScaling = nil
	T.truthy(isBadge(logo.badge(bare)))
end)

T.test("logo: the AoM window's heading row (tag + tab title) is on top of every tab and of the placeholder; the window keeps its height", function()
	local b = mockBuiltin()
	local snap = view.snapshot(input({ year = 1985 }))
	for _, t in ipairs(snap.tabs) do
		local tree = winOf(b, snap, { tab = t.key, page = 1, open = {} }, {})
		-- the window's header: the tabs, the tag the first tab's (About's)
		-- indicator at the left of the row (D-20261118-22)
		local head = winHeader(tree)
		T.truthy(hasClass(head, "aom-header"), t.key)
		T.eq(#head.layout.children, 1, t.key .. ": the tabs only, no title row")
		T.eq(head.layout.children[1].w, "TabWidget", t.key)
		T.truthy(isBadge(head.layout.children[1].tabs[1].indicator), t.key .. ": the tag")
	end
	local wait = winOf(b, nil, {}, {})
	T.truthy(hasClass(winHeader(wait), "aom-header"), "the placeholder has the row too: the window's first size is its size")
	T.truthy(isBadge(winTabs(wait).tabs[1].indicator))
	-- the tab row, the page box and the window's padding fill the
	-- window's content, per font setting
	local rules = windowCss()
	local h = rules["Window!aom-window !aom-header"]
	for _, f in ipairs({ "", "!font-small ", "!font-medium ", "!font-large " }) do
		local content = rules[f .. "Window!aom-window Window::Content"]
		local box = rules[f .. "Window!aom-window !aom-page-box"]
		T.eq(h.maxSize[2] + box.size[2] + 2 * 8, content.size[2], f .. ": the tab row and the page box fill the window")
		T.eq(box.size[1] + 2 * 8, content.size[1], f .. ": as wide as the window")
		local scroll = rules[f .. "Window!aom-window ScrollArea!aom-scroll-tall"]
		T.eq(scroll.size[1] + 2 * box.padding[2], box.size[1]); T.eq(scroll.size[2] + 2 * box.padding[1], box.size[2])
	end
	-- the window's own rule: no size (the size is Window::Content's)
	local win = rules["Window!aom-window"]
	T.eq(win.size, nil); T.eq(win.minSize, nil); T.eq(win.maxSize, nil)
	-- no title beside the tag any more (the UI review B6): its rule went
	T.eq(rules["Window!aom-window TextView!aom-header-title"], nil)
end)

T.test("logo: the era popup's heading has the tag before it, fixed above the scroll area", function()
	local b = mockBuiltin()
	local pop = view.popup(input({ era = { region = "europe" }, decade = 1900 }))
	for _, withImage in ipairs({ true, false }) do
		if not withImage then pop.image = nil end
		local head = popHead(ui.eraPopup(b, pop, {}))
		T.eq(classesOf(head)[1], "aom-era-head", "the heading row above the scroll area")
		T.truthy(isBadge(head.layout.children[1]), "the tag first")
		T.truthy(hasClass(head.layout.children[1], "aom-era-badge"))
		T.eq(classesOf(head.layout.children[2])[1], "aom-era-heading")
	end
	T.truthy(popupCss()["Window!aom-era-window !aom-era-badge"], "where the tag sits in the popup")
end)

T.test("logo: the card heading is base's title look (headline font, heading line) with the tag after the title", function()
	local b = mockBuiltin()
	local h = logo.cardHeading(b, "Upgrades")
	T.eq(h.w, "Component", "inside the plugin's root layout, never the root")
	T.truthy(hasClass(h, "aom-card-heading"))
	local kids = h.layout.children
	T.eq(kids[1].w, "TextView"); T.eq(kids[1].text, "Upgrades")
	T.truthy(hasClass(kids[1], "font-scale-headline") and hasClass(kids[1], "aom-card-title"))
	T.truthy(isBadge(kids[2]), "the tag after the title")
	T.eq(kids[3].w, "ImageView"); T.eq(kids[3].path, "::/gui/entity_window/design/window_card_heading_decor.tga")
	-- nil / odd titles do not raise
	T.eq(logo.cardHeading(b, nil).layout.children[1].text, "")
	T.eq(logo.cardHeading(b, 5).layout.children[1].text, "5")
	local rules = css("logo.css.lua")
	local title = rules["TextView!aom-card-title"]
	T.eq(title.margin[1], 4, "base's card-title margin")
	-- wraps within base's card width (400) with the tag beside it
	T.eq(title.textAutoWrap, true)
	T.eq(title.maxSize[1] + title.margin[2] + title.margin[4] + rules["!aom-card-badge"].margin[4] + 40, 400)
	-- the heading and the card in one plain layout
	local box = logo.withHeading(b, "x", { w = "Card" })
	T.eq(box.w, "BoxLayout"); T.eq(box.meta, nil, "no class: no spacing between them")
	T.eq(box.children[1].meta.class, "aom-card-heading"); T.eq(box.children[2].w, "Card")
	T.eq(rules["ImageView!aom-card-title-decor"].gravity[1], -1.0, "the heading line fills the row like base's")
end)

------------------------------------------------------------------------
-- the era popup's new-vehicle lines: only what this game has
------------------------------------------------------------------------

-- a look(name) from a table { [name] = yearTo | false } (absent: false);
-- unknown = true answers nil (cannot tell) for names not in the table
local function lookOf(t, unknown)
	return function(name)
		local v = t[name]
		if v == nil then if unknown then return nil end return false end
		if v == false then return false end
		return true, type(v) == "number" and v or nil
	end
end

local META = {
	["1905年: 新しいバス（バス）"] = { files = { "::/vehicle/bus/a/a.mdl" } },
	["1906年: TGV（電車）"] = { files = { "ug_tgv::/vehicle/train/t/t_front.mdl", "ug_tgv::/vehicle/train/t/t_mid.mdl" } },
	["1907年: 販売終了 — 馬車、蒸機"] = { year = 1907, ends = {
		{ ja = "馬車", en = "Coach", files = { "::/vehicle/bus/c/c.mdl" } },
		{ ja = "蒸機", en = "Steam One", files = { "ug_x::/vehicle/train/s/s.mdl" } } } },
	["1908年: 販売終了 — 汽船"] = { year = 1908, ends = { { ja = "汽船", en = "Steamer", files = { "::/vehicle/ship/s/s.mdl" } } } },
}
local SRC = { "1905年: 新しいバス（バス）", "1906年: TGV（電車）", "1907年: 販売終了 — 馬車、蒸機", "1908年: 販売終了 — 汽船", "1909年: 手で書いた行" }
local EN = { "1905: New Bus (bus)", "1906: TGV (train set)", "1907: off sale — Coach, Steam One", "1908: off sale — Steamer", "1909: a line by hand" }

T.test("era vehicles: a missing official mod's vehicle and a sale end that no longer happens are left out", function()
	local all = { ["::/vehicle/bus/a/a.mdl"] = 0, ["ug_tgv::/vehicle/train/t/t_front.mdl"] = 0, ["ug_tgv::/vehicle/train/t/t_mid.mdl"] = 0,
		["::/vehicle/bus/c/c.mdl"] = 1907, ["ug_x::/vehicle/train/s/s.mdl"] = 1907, ["::/vehicle/ship/s/s.mdl"] = 1908 }
	local function run(t, lang, unknown)
		return table.concat(view.vehicleLines(SRC, lang == "en" and EN or SRC, lang or "ja", { meta = META, look = lookOf(t, unknown) }), "|")
	end
	-- everything there: every line as it is
	T.eq(run(all), table.concat(SRC, "|"))
	-- the official mod not installed: its vehicle and its sale end go, the
	-- end line keeps the other name; the hand-written line stays
	local noMods = {}
	for k, v in pairs(all) do if k:find("^::/") then noMods[k] = v end end
	T.eq(run(noMods), "1905年: 新しいバス（バス）|1907年: 販売終了 — 馬車|1908年: 販売終了 — 汽船|1909年: 手で書いた行")
	T.eq(run(noMods, "en"), "1905: New Bus (bus)|1907: off sale — Coach|1908: off sale — Steamer|1909: a line by hand")
	-- one model of a set is enough for the vehicle
	local one = {}
	for k, v in pairs(all) do one[k] = v end
	one["ug_tgv::/vehicle/train/t/t_mid.mdl"] = nil
	T.truthy(run(one):find("1906年: TGV", 1, true))
	-- Vehicles No End Year (yearTo 0) or an end moved to another year: no sale end
	local noEnd = {}
	for k, v in pairs(all) do noEnd[k] = v end
	noEnd["::/vehicle/bus/c/c.mdl"], noEnd["ug_x::/vehicle/train/s/s.mdl"], noEnd["::/vehicle/ship/s/s.mdl"] = 0, 0, 1925
	T.eq(run(noEnd), "1905年: 新しいバス（バス）|1906年: TGV（電車）|1909年: 手で書いた行")
	-- the end year not readable: kept
	local unread = {}
	for k, v in pairs(all) do unread[k] = v end
	unread["::/vehicle/ship/s/s.mdl"] = true
	T.truthy(run(unread):find("1908年: 販売終了 — 汽船", 1, true))
	-- cannot tell (nil): shown
	T.eq(run({}, "ja", true), table.concat(SRC, "|"))
end)

T.test("era vehicles: without models, a look or matching lines every line is shown; odd data does not raise", function()
	local lines = { "a", "b" }
	T.eq(view.vehicleLines(SRC, SRC, "ja", nil), SRC)
	T.eq(view.vehicleLines(SRC, SRC, "ja", { meta = META }), SRC)
	T.eq(view.vehicleLines(SRC, SRC, "ja", { look = lookOf({}) }), SRC)
	T.eq(view.vehicleLines(SRC, lines, "ja", { meta = META, look = lookOf({}) }), lines, "the translation has other lines")
	T.eq(view.vehicleLines(nil, lines, "ja", { meta = META, look = lookOf({}) }), lines)
	T.eq(#view.vehicleLines({}, {}, "ja", { meta = META, look = lookOf({}) }), 0)
	local odd = { ["x"] = 5, ["y"] = { files = 3 }, ["z"] = { ends = { 4, { files = {} } }, year = "n" }, ["w"] = { files = {} } }
	local ok, out = pcall(view.vehicleLines, { "x", "y", "z", "w" }, { "x", "y", "z", "w" }, "ja", { meta = odd, look = lookOf({}) })
	T.truthy(ok, out)
	T.eq(table.concat(out, "|"), "x|y|z|w", "nothing to check: shown (the end with a bad entry kept as it is)")
end)

-- a modelRep stand-in: names -> id, ids -> yearTo; finds counted
local function repOf(names, years, opts)
	opts = opts or {}
	local r = { calls = 0 }
	r.find = function(n)
		r.calls = r.calls + 1
		if opts.raise then error("restricted") end
		return names[n] or -1
	end
	r.get = function(id)
		if opts.getRaises then error("no") end
		return { metadata = { availability = { yearFrom = opts.froms and opts.froms[id], yearTo = years[id] } } }
	end
	return r
end

T.test("era vehicles: a model never in the shop (yearFrom -1) is not a new vehicle; 0, nil or unreadable still are", function()
	local LAUNCH = "hummer_age_of_mobility::/vehicle/ship/aom_planing_launch/aom_planing_launch.mdl"
	local LINE = "1930年: 快速艇（船、50 km/h、旅客 16）"
	local BUS = "1910年: バス"
	local meta = { [LINE] = { files = { LAUNCH } }, [BUS] = { files = { "::/vehicle/bus/a/a.mdl" } } }
	local src = { BUS, LINE }
	local names = { ["::/vehicle/bus/a/a.mdl"] = 3, [LAUNCH] = 5 }
	local function shown(froms, opts)
		opts = opts or {}
		opts.froms = froms
		local look = eraModels.lookup(repOf(names, { [3] = 0, [5] = 0 }, opts), meta)
		return table.concat(view.vehicleLines(src, src, "ja", { meta = meta, look = look }), "|"), look
	end
	-- ship_rework off: the .mdl's -1 is left as it is
	local out, look = shown({ [3] = 0, [5] = -1 })
	T.eq(out, BUS, "the launch's line left out")
	local f, y = look(LAUNCH)
	T.eq(f, false); T.eq(y, nil)
	-- ship_rework on: the modifier writes 1930
	T.eq(shown({ [3] = 0, [5] = 1930 }), BUS .. "|" .. LINE)
	-- yearFrom 0 (base's vehicles that are always sold) and a missing yearFrom: shown
	T.eq(shown({ [3] = 0, [5] = 0 }), BUS .. "|" .. LINE)
	T.eq(shown({}), BUS .. "|" .. LINE)
	-- an unreadable availability: found as before
	T.eq(shown(nil, { getRaises = true }), BUS .. "|" .. LINE)
	-- a base model with -1 (a hidden test vehicle) is left out the same way
	T.eq(shown({ [3] = -1, [5] = 1930 }), LINE)
	-- base's names found only without the "::" (a mod's name not found cannot
	-- be told): the launch, found with -1, is still left out
	local repN = repOf({ ["vehicle/bus/a/a.mdl"] = 3, [LAUNCH] = 5 }, {}, { froms = { [3] = 0, [5] = -1 } })
	T.eq(eraModels.lookup(repN, meta)(LAUNCH), false)
	-- a sale end of a -1 model is no sale end
	local endMeta = { ["1960年: 販売終了 — 快速艇"] = { year = 1960, ends = { { ja = "快速艇", en = "Planing launch", files = { LAUNCH } } } } }
	local endSrc = { "1960年: 販売終了 — 快速艇" }
	local lookE = eraModels.lookup(repOf(names, { [5] = 1960 }, { froms = { [3] = 0, [5] = -1 } }), meta)
	T.eq(#view.vehicleLines(endSrc, endSrc, "ja", { meta = endMeta, look = lookE }), 0)
	local lookOn = eraModels.lookup(repOf(names, { [5] = 1960 }, { froms = { [3] = 0, [5] = 1930 } }), meta)
	T.eq(#view.vehicleLines(endSrc, endSrc, "ja", { meta = endMeta, look = lookOn }), 1)
end)

T.test("era vehicles: the game's models looked up by their names, base's in either spelling", function()
	local meta = { a = { files = { "::/vehicle/bus/a/a.mdl" } }, b = { year = 1915, ends = { { ja = "b", en = "b", files = { "ug_x::/vehicle/x/x.mdl" } } } } }
	-- the game names base's models without the "::" prefix
	local rep = repOf({ ["vehicle/bus/a/a.mdl"] = 3, ["ug_x::/vehicle/x/x.mdl"] = 7 }, { [3] = 0, [7] = 1915 })
	local look, state = eraModels.lookup(rep, meta)
	T.eq(state, "ok")
	local f, y = look("::/vehicle/bus/a/a.mdl")
	T.eq(f, true); T.eq(y, 0)
	f, y = look("ug_x::/vehicle/x/x.mdl")
	T.eq(f, true); T.eq(y, 1915)
	T.eq(look("ug_y::/vehicle/x/x.mdl"), nil, "base found only without \"::\": a mod's name not found cannot be told")
	-- base found as written: a mod's name not found is missing
	local repW = repOf({ ["::/vehicle/bus/a/a.mdl"] = 3 }, { [3] = 0 })
	local lookW = eraModels.lookup(repW, meta)
	T.eq(lookW("ug_y::/vehicle/x/x.mdl"), false, "another mod's id: not the model")
	T.eq(lookW("::/vehicle/bus/zz/zz.mdl"), false, "a base name not found: missing")
	T.eq(look(nil), nil)
	-- cached: asked again without a find
	local n = rep.calls
	look("::/vehicle/bus/a/a.mdl"); look("ug_y::/vehicle/x/x.mdl")
	T.eq(rep.calls, n)
	-- why nothing can be told
	T.eq(select(2, eraModels.lookup(nil, meta)), "no modelRep")
	T.eq(select(2, eraModels.lookup(repOf({}, {}, { raise = true }), meta)), "find fails")
	T.eq(select(2, eraModels.lookup(repOf({}, {}), meta)), "base names not found")
	T.eq(eraModels.lookup(repOf({}, {}), meta)("::/vehicle/bus/a/a.mdl"), nil, "then every answer is nil")
	-- a get that raises: found, end year unknown
	local l2 = eraModels.lookup(repOf({ ["::/vehicle/bus/a/a.mdl"] = 1 }, {}, { getRaises = true }), meta)
	f, y = l2("::/vehicle/bus/a/a.mdl")
	T.eq(f, true); T.eq(y, nil)
	-- a userdata rep, odd meta
	T.truthy(pcall(eraModels.lookup, T.mock.userdata({ find = function() return 1 end }), meta))
	T.truthy(pcall(eraModels.lookup, rep, { x = 5, y = { files = 3 }, z = { ends = { 7 } } }))
	-- kept once it could check, logged once per reason until then
	eraModels.reset()
	local logs = {}
	local log = { info = function(s) logs[#logs + 1] = s end }
	eraModels.current(nil, function() return meta end, log)
	eraModels.current(nil, function() return meta end, log)
	T.eq(#logs, 1); T.truthy(logs[1]:find("no modelRep", 1, true), logs[1])
	local loads = 0
	local m1 = eraModels.current(rep, function() loads = loads + 1 return meta end, log)
	local m2 = eraModels.current(repOf({}, {}), function() loads = loads + 1 return meta end, log)
	T.eq(m1, m2); T.eq(loads, 1)
	eraModels.reset()
end)

T.test("era vehicles: the generated models match the texts and name the game's models", function()
	local n, bad = 0, {}
	-- base's, an official mod's, or AoM's own (ship_rework stage 2: the small
	-- ferry and the planing launch)
	local function name(f) return type(f) == "string" and (f:find("^::/vehicle/.+%.mdl$") or f:find("^ug_[%w_]+::/vehicle/.+%.mdl$")
		or f:find("^hummer_age_of_mobility::/vehicle/.+%.mdl$")) end
	for k, m in pairs(eraMeta) do
		n = n + 1
		if m.ends then
			if not (tonumber(m.year) and k:find("^" .. m.year .. "年: 販売終了 — ")) then bad[#bad + 1] = k end
			for _, e in ipairs(m.ends) do
				if not (type(e.ja) == "string" and type(e.en) == "string" and #e.files > 0) then bad[#bad + 1] = k end
				for _, f in ipairs(e.files) do if not name(f) then bad[#bad + 1] = k .. " " .. tostring(f) end end
			end
			-- the line made again from all its names is the line (view.lua endLine = era_vehicles endLine)
			local names = {}
			for _, e in ipairs(m.ends) do names[#names + 1] = e.ja end
			local all = { [k] = m }
			local look = function() return true, m.year end
			if view.vehicleLines({ k }, { k }, "ja", { meta = all, look = look })[1] ~= k then bad[#bad + 1] = "kept " .. k end
			local first = function(f) return f == m.ends[1].files[1] and true or false, m.year end
			if #m.ends > 1 and view.vehicleLines({ k }, { k }, "ja", { meta = all, look = first })[1] ~= m.year .. "年: 販売終了 — " .. m.ends[1].ja then
				bad[#bad + 1] = "rebuilt " .. k
			end
		else
			if #m.files == 0 then bad[#bad + 1] = k end
			for _, f in ipairs(m.files) do if not name(f) then bad[#bad + 1] = k .. " " .. tostring(f) end end
		end
	end
	T.truthy(n > 200, n)
	T.eq(#bad, 0, table.concat(bad, "; "))
	-- the texts' automatic lines are found (the few not found are story
	-- lines written since, of base's vehicles: shown as they are)
	local lines, found = 0, 0
	for _, list in pairs(texts.decades) do
		for _, t in pairs(list) do
			for _, l in ipairs(t.impacts and t.impacts.vehicles and t.impacts.vehicles.ja or {}) do
				lines = lines + 1
				if eraMeta[l] then found = found + 1 end
			end
		end
	end
	T.truthy(lines > 0 and found / lines > 0.95, found .. " / " .. lines)
end)

T.test("era vehicles: the popup leaves out what the game does not have, the rest of the popup as it was", function()
	local e = { region = "europe", setting = "auto", recordedYear = 1910 }
	-- no models (era_models could not load its meta): every line as it is,
	-- a sale end in one row with no icon
	local plain = view.popup(input({ era = e, decade = 1910 }))
	local veh, ended = sectionOf(plain, "vehicles"), sectionOf(plain, "ended")
	local joined = table.concat(veh.lines, "\n")
	T.truthy(joined:find("郵便バス ET 13", 1, true), joined)
	T.eq(joined:find("販売終了", 1, true), nil, "the sale ends in their own list")
	local endJoined = table.concat(ended.lines, "\n")
	T.truthy(endJoined:find("1915年: 販売終了 — ドロシュキー、鉄道馬車", 1, true), endJoined)
	for _, r in ipairs(ended.rows) do T.eq(r.kind, nil, "no names known: no icon") end
	-- every base model there but the ET 13, and the droshky no longer ends
	local look = function(n)
		if n == "::/vehicle/bus/et13/et13.mdl" then return false end
		if n == "::/vehicle/bus/droshky/droshky.mdl" then return true, 0 end
		return true, (n:find("double_horse", 1, true) and 1915 or nil)
	end
	local pop = view.popup(input({ era = e, decade = 1910, vehicleModels = { meta = eraMeta, look = look } }))
	local pv, pe = sectionOf(pop, "vehicles"), sectionOf(pop, "ended")
	local got = table.concat(pv.lines, "\n")
	T.eq(got:find("郵便バス ET 13", 1, true), nil, got)
	T.eq(#pv.rows, #veh.rows - 1)
	local gotEnd = table.concat(pe.lines, "\n")
	T.truthy(gotEnd:find("1915年: 鉄道馬車", 1, true), gotEnd)
	T.eq(gotEnd:find("ドロシュキー", 1, true), nil, "the droshky no longer ends")
	-- the fold of the long list follows the shorter list
	T.eq(pv.more, view.fill(tabs.UI.show_more.ja, #veh.rows - 1 - view.POPUP_VEHICLES))
	for _, key in ipairs({ "background", "systems" }) do
		T.eq(table.concat(sectionOf(pop, key).lines, "|"), table.concat(sectionOf(plain, key).lines, "|"), key)
	end
	-- English: the same lines left out
	local enTr = function(id, key, fb) return tr(id, key, fb, "en") end
	local en = view.popup(input({ era = e, decade = 1910, lang = "en", tr = enTr, vehicleModels = { meta = eraMeta, look = look } }))
	local gotEn = table.concat(sectionOf(en, "vehicles").lines, "\n")
	T.eq(gotEn:find("ET 13", 1, true), nil, gotEn)
	T.truthy(table.concat(sectionOf(en, "ended").lines, "\n"):find("1915: Horse Tram", 1, true))
end)

T.test("era vehicles: the GUI script reads the game's models for the popup", function()
	local w = game(1912)
	w.state.data.f.era_and_region = { region = "europe", setting = "auto", recordedYear = 1910 }
	local names = {}
	for _, m in pairs(eraMeta) do
		for _, l in ipairs(m.ends and {} or { m.files }) do for _, n in ipairs(l) do names[n] = 1 end end
		for _, x in ipairs(m.ends or {}) do for _, n in ipairs(x.files) do names[n] = 1 end end
	end
	names["::/vehicle/bus/et13/et13.mdl"] = nil
	api.res.modelRep = repOf(names, { [1] = 0 })
	w.tick()
	local pop = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1910 })
	local got = table.concat(sectionOf(pop, "vehicles").lines, "\n")
	T.eq(got:find("郵便バス ET 13", 1, true), nil, got)
	-- yearTo 0 for all (as with Vehicles No End Year): no sale end at all
	T.eq(sectionOf(pop, "ended"), nil, "no sale-end list")
	-- no modelRep: every line, one log line (the meta still splits the
	-- sale ends by name)
	local w2 = game(1912)
	w2.state.data.f.era_and_region = { region = "europe", setting = "auto", recordedYear = 1910 }
	api.res.modelRep = nil
	w2.tick()
	local p2 = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, { popup = true, decade = 1910 })
	T.truthy(table.concat(sectionOf(p2, "vehicles").lines, "\n"):find("郵便バス ET 13", 1, true))
	local ends = table.concat(sectionOf(p2, "ended").lines, "\n")
	T.truthy(ends:find("1915年: ドロシュキー", 1, true) and ends:find("1915年: 鉄道馬車", 1, true), ends)
	T.eq(w2.logsWith("every new-vehicle line shown (no modelRep)"), 1)
	eraModels.reset()
end)

T.test("era vehicles: rows for the popup's two lists, each with its kind; odd input passed on", function()
	local SRC = {
		"1901年: Ce 2/2 SchSt（トラム、電気、40 km/h、旅客 21）",
		"1905年: 販売終了 — アメリカ製四輪馬車、路面馬車",
		"1906年: 手書きの行（気動車、蒸気、40 km/h）",
		"1907年: 販売終了 — 手書きの車両",
	}
	local EN = { "1901: Ce 2/2 SchSt (tram, electric, 40 km/h, 21 passengers)", "1905: off sale — A, B", "1906: hand (diesel train set, x)", "1907: off sale — hand" }
	local META = {
		[SRC[1]] = { files = { "::/vehicle/tram/x/x.mdl" } },
		[SRC[2]] = { year = 1905, ends = {
			{ ja = "アメリカ製四輪馬車", en = "American Carriage", files = { "ug_legacy_road_1850::/vehicle/road/truck/h/h.mdl" } },
			{ ja = "路面馬車", en = "Horse Streetcar", files = { "ug_legacy_trams_1850::/vehicle/tram/s/s.mdl" } },
		} },
	}
	local all = function() return true, nil end
	local r = view.vehicleRows(SRC, SRC, "ja", { meta = META, look = all })
	T.eq(#r.new, 2); T.eq(#r.ended, 3)
	T.eq(r.new[1].kind, "tram", "from the model's folder")
	T.eq(r.new[2].kind, "train", "a line without meta: from the kind it names")
	T.eq(r.new[2].text, SRC[3], "shown as it is")
	T.eq(r.ended[1].text, "1905年: アメリカ製四輪馬車"); T.eq(r.ended[1].kind, "truck", "vehicle/road/truck")
	T.eq(r.ended[2].text, "1905年: 路面馬車"); T.eq(r.ended[2].kind, "tram")
	T.eq(r.ended[3].text, SRC[4], "a sale end not in the meta: one row as it is")
	T.eq(r.ended[3].kind, nil)
	-- English: the names from the meta, the kinds the same
	local en = view.vehicleRows(SRC, EN, "en", { meta = META, look = all })
	T.eq(en.ended[1].text, "1905: American Carriage")
	T.eq(en.new[2].kind, "train", "the English kind")
	-- a name the game no longer ends that year: left out; a model it lacks: left out
	local look = function(n)
		if n:find("/road/truck/", 1, true) then return true, 0 end
		if n:find("/tram/x/", 1, true) then return false end
		return true, nil
	end
	local some = view.vehicleRows(SRC, SRC, "ja", { meta = META, look = look })
	T.eq(#some.new, 1, "the tram the game lacks left out")
	T.eq(#some.ended, 2); T.eq(some.ended[1].text, "1905年: 路面馬車")
	-- the meta but no look (models not checked yet): every row, the names split
	local noLook = view.vehicleRows(SRC, SRC, "ja", { meta = META })
	T.eq(#noLook.new, 2); T.eq(#noLook.ended, 3)
	-- no models: every line, the sale ends whole; the kinds from the text
	local none = view.vehicleRows(SRC, SRC, "ja", nil)
	T.eq(#none.new, 2); T.eq(#none.ended, 2)
	T.eq(none.new[1].kind, "tram")
	T.eq(none.ended[1].text, SRC[2])
	-- a translation that does not match line for line: as it is, kinds from its own text
	local odd = view.vehicleRows(SRC, { EN[1], EN[2] }, "en", { meta = META, look = all })
	T.eq(#odd.new, 1); T.eq(#odd.ended, 1)
	T.eq(odd.new[1].kind, "tram"); T.eq(odd.ended[1].text, EN[2])
	-- nil / empty
	local e1 = view.vehicleRows(nil, nil, "ja", nil)
	T.eq(#e1.new, 0); T.eq(#e1.ended, 0)
	local e2 = view.vehicleRows({}, {}, "ja", { meta = META, look = all })
	T.eq(#e2.new, 0); T.eq(#e2.ended, 0)
	-- a sale end whose names cannot be made again: one row as it is
	local bad = { [SRC[2]] = { year = 1905, ends = { { ja = "x" } } } }
	local b2 = view.vehicleRows(SRC, SRC, "ja", { meta = bad, look = all })
	T.eq(b2.ended[1].text, SRC[2])
	-- a sale end with no names in its meta: kept as it is, not dropped
	local noNames = { [SRC[2]] = { year = 1905, ends = {} } }
	T.eq(view.vehicleRows(SRC, SRC, "ja", { meta = noNames, look = all }).ended[1].text, SRC[2])
	T.eq(view.vehicleLines(SRC, SRC, "ja", { meta = noNames, look = all })[2], SRC[2], "the text form too")
	-- kinds: every folder and every written kind; unknown ones nil
	T.eq(view.vehicleKind({ "::/vehicle/plane/a/a.mdl" }), "airplane")
	T.eq(view.vehicleKind({ "::/vehicle/helicopter/a/a.mdl" }), "helicopter")
	T.eq(view.vehicleKind({ "::/vehicle/ship/a/a.mdl" }), "ship")
	T.eq(view.vehicleKind({ "::/vehicle/road/bus/a/a.mdl" }), "bus")
	T.eq(view.vehicleKind({ "::/vehicle/waggon/a/a.mdl" }), nil)
	T.eq(view.vehicleKind(nil, "x（ヘリコプター、1）"), "helicopter")
	T.eq(view.vehicleKind(nil, "x (aircraft, 1)"), "airplane")
	T.eq(view.vehicleKind(nil, "x（看板、1）"), nil)
	T.eq(view.vehicleKind(nil, nil), nil)
	T.eq(view.vehicleKind({}, ""), nil)
	-- every vehicle line of the texts gets a kind (the icons cover them all)
	local META_ALL = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	local n, missing = 0, {}
	for _, reg in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t, from = texts.decadeText(reg, d)
			if t and from == reg and type(t.impacts) == "table" and type(t.impacts.vehicles) == "table" then
				local ls = t.impacts.vehicles.ja
				local rows = view.vehicleRows(ls, ls, "ja", { meta = META_ALL })
				for _, which in ipairs({ "new", "ended" }) do
					for _, row in ipairs(rows[which]) do
						n = n + 1
						if not row.kind then missing[#missing + 1] = row.text end
						T.truthy(row.kind == nil or ui.VEHICLE_ICONS[row.kind], tostring(row.kind))
					end
				end
			end
		end
	end
	T.truthy(n > 500, "rows looked at: " .. n)
	T.eq(#missing, 0, table.concat(missing, " | "))
end)

------------------------------------------------------------------------
-- economy tab and first era introduction: vanilla's inflation setting as
-- AoM reads it (D-20261117-05)
------------------------------------------------------------------------

T.test("economy tab: the inflation row says how AoM reads vanilla's inflation setting", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end, featureName = function(id) return T.feature(id).name end,
			optionLabel = function() return "60,000" end }))
		local eco = tabByKey(snap, "economy")
		local pi = ruleText(eco, "price_index")
		-- one row: what it sets, "None", the difficulty (D-20261225-12)
		local how = lang == "ja" and "物価と人件費の上がる速さを決めます。「なし」では、どちらも上がりません。難易度を選ぶと、それに合わせて決まります"
			or "Sets how fast prices and wages rise. With \"None\", neither rises. Choosing a difficulty sets it too"
		T.truthy(pi:find(how:gsub("%s", ""), 1, true), lang .. ": how the setting is used")
		T.eq(pi:find("AoM", 1, true), nil, lang .. ": this mod, not AoM (0c, 17)")
		local rf = ruleText(eco, "rank_fare_off")
		T.truthy(pi:find(lang == "ja" and "「インフレ」" or "\"Inflation\"", 1, true), lang .. ": the row names the setting")
		-- a change mid-save is not supported, so not told (D-20261126-16)
		T.eq(pi:find(P.CHANGE_NOTE[lang]:gsub("%s", ""), 1, true), nil, lang .. ": no word on a level changed mid-save")
		T.eq(rf:find("無視", 1, true), nil, "the old 'ignored' wording is gone")
	end
end)

T.test("economy tab: the live block shows the inflation level in use, only while price_index is on", function()
	local function econText(isOnPI, inflation, lang)
		lang = lang or "ja"
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function(id) if id == "price_index" then return isOnPI end return true end,
			featureName = function(id) return T.feature(id).name end, optionLabel = function() return "x" end,
			inflation = inflation }))
		-- a name | value row (the UI review 19)
		local out = {}
		for _, b in ipairs(tabByKey(snap, "economy").blocks) do
			if b.kind == "values" then for _, r in ipairs(b.rows) do out[#out + 1] = r[1] .. "|" .. r[2] end end
		end
		return (table.concat(out, "\n"):gsub("%s", ""))
	end
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local t = econText(true, P.rates(4))
	T.truthy(t:find("バニラの設定「インフレ」|「高い」（物価年1.8%、賃金年3%）", 1, true), t)
	T.truthy(econText(true, P.rates(nil)):find("読めないので「普通」", 1, true), "unreadable: normal, said so")
	T.truthy(econText(true, P.rates(2), "en"):find("\"Low\"(prices0.75%ayear,wages1.25%ayear)", 1, true))
	T.eq(econText(false, P.rates(4)):find("「インフレ」|", 1, true), nil, "price_index off: no row")
	T.eq(econText(true, nil):find("「インフレ」|", 1, true), nil, "no rates: no row, no error")
	T.eq(econText(true, "odd"):find("「インフレ」|", 1, true), nil, "odd rates: no row, no error")
end)

T.test("era popup: the inflation line in the save's first introduction only, with the rates in use", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local function popupText(d, recorded, piOn, rates)
		local p = view.popup(input({
			isOn = function(id)
				if id == "price_index" then return piOn end
				return id == "era_and_region" or id == "aom_window"
			end,
			era = { region = "europe", recordedYear = recorded }, decade = d, inflation = rates,
		}))
		local all = {}
		for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
		return (table.concat(all, "\n"):gsub("%s", ""))
	end
	-- the rates only (D-20261126: the explanation is the window's)
	local want = "物価は年2.1%、賃金は年3.5%上がります。"
	T.truthy(popupText(1900, 1900, true, P.rates(5)):find(want, 1, true), "1900 start, 1900s")
	T.eq(popupText(1900, 1900, true, P.rates(5)):find(P.EXPLAIN.ja:gsub("%s", ""), 1, true), nil, "without the explanation")
	T.eq(popupText(1910, 1900, true, P.rates(5)):find("賃金は年", 1, true), nil, "not in the next decade")
	-- a 1905 start gets its first introduction in the 1910s (logic.checkDecade)
	T.truthy(popupText(1910, 1905, true, P.rates(5)):find(want, 1, true), "1905 start, 1910s")
	T.eq(popupText(1900, 1905, true, P.rates(5)):find("賃金は年", 1, true), nil, "1905 start, 1900s read again")
	T.truthy(popupText(1950, 1950, true, P.rates(nil)):find("物価は年1.5%", 1, true), "unreadable: normal")
	-- none: no rates to give
	T.truthy(popupText(1900, 1900, true, P.rates(1)):find("物価と賃金は上がりません。", 1, true), "none")
	T.eq(popupText(1900, 1900, false, P.rates(5)):find("賃金は年", 1, true), nil, "price_index off")
	T.eq(popupText(1900, nil, true, P.rates(5)):find("賃金は年", 1, true), nil, "no record yet")
	T.eq(popupText(1900, 1900, true, nil):find("賃金は年", 1, true), nil, "no rates")
end)

T.test("words: the cultural region is named so; no 地域 / 社会モデル / social model left in what players read", function()
	local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
	local seen = {}
	local function scan(t, path)
		if type(t) == "string" then
			for _, w in ipairs({ "地域", "社会モデル", "social model", "Social model" }) do
				T.eq(t:find(w, 1, true), nil, path .. ": " .. w .. ": " .. t)
			end
		elseif type(t) == "table" and not seen[t] then
			seen[t] = true
			for k, v in pairs(t) do if k ~= "decades" then scan(v, path .. "." .. tostring(k)) end end
		end
	end
	scan(f.strings, "aom_window.strings")
	scan(texts, "texts")
	for _, id in ipairs({ "era_and_region", "passenger_speed_xp", "exposure_pollution_rating", "transit_subsidy", "vehicle_emissions", "aom_window" }) do
		local F = require("hummer_age_of_mobility::/features/" .. id .. ".lua")
		scan(F.name, id .. ".name"); scan(F.description, id .. ".description"); scan(F.params, id .. ".params")
	end
	-- the generated files players read (game settings, mod list, mod.io page)
	for _, path in ipairs({ "strings.json", "_metadata/modinfo.json", "docs/modio_description.md" }) do
		local fh = assert(io.open(T.root .. "/" .. path, "r")); local body = fh:read("*a"); fh:close()
		for line in body:gmatch("[^\n]+") do
			-- the decade texts (M.decades, era_<region>_<decade> keys) are written elsewhere
			if not line:find("__s__era_[%a_]+_%d%d%d%d\"") then
				for _, w in ipairs({ "地域", "社会モデル", "social model", "Social model", "Era and region", "Region and era" }) do
					T.eq(line:find(w, 1, true), nil, path .. ": " .. w .. ": " .. line:sub(1, 120))
				end
			end
		end
	end
	T.truthy(f.strings.intro_p2_10_res.ja:find("欧州・北米・日本の文化圏で違います", 1, true))
	T.truthy(f.strings.intro_p2_10_res.en:find("European, North American and Japanese cultural regions", 1, true))
end)

------------------------------------------------------------------------
-- every widget made is in the tree (2026-11-17: the era popup made its
-- folded vehicle rows and dropped them; the game warned "Preserved props
-- ... not attached to the tree" every frame, thousands of lines a second)
------------------------------------------------------------------------

-- base's builtin as the game hands it out (tests/mock_api.lua builtin, the
-- same one the entity window plugins are tested with): a widget is a node
-- id, its fields cannot be read back. render(fn) calls fn(b) and gives the
-- tree with the ids resolved, and the nodes made that it does not hold
local function gameRender(fn)
	local B = T.mock.builtin()
	local root = fn(B.b)
	return B.tree(root), B.outside(root)
end

T.test("regression: the era popup puts every widget it makes in its tree, folded or open", function()
	local rows = {}
	for i = 1, 12 do rows[i] = { kind = i % 2 == 0 and "train" or nil, kindLabel = "鉄道", text = "車両 " .. i } end
	local pop = { heading = "1910年代（欧州）　題", button = "閉じる", sources = { "出典" }, sourcesLabel = "出典",
		image = "x.tga", imageCredit = "写真",
		sections = {
			{ key = "background", label = "時代背景", lines = { "本文" } },
			{ key = "vehicles", label = "新しく登場する車両", rows = rows, count = "12 件", limit = 5, more = "あと 7 件", less = "たたむ" },
			{ key = "ended", label = "販売終了する車両", rows = { { text = "1910年: 何か" } }, count = "1 件" },
			{ key = "systems", label = "ゲームシステムの変化", lines = { "変化" } },
		} }
	-- the system lines are spaced as separate rows (aom-era-item); the background paragraph is not
	do
		local tree = gameRender(function(b) return ui.eraPopup(b, pop, {}, {}) end)
		local cls = {}
		eachWidget(tree, function(t) if t.w == "TextView" then cls[tostring(t.text)] = table.concat(classesOf(t), " ") end end)
		T.truthy(cls["変化"]:find("aom-era-item", 1, true), "systems row: " .. cls["変化"])
		T.truthy(cls["本文"]:find("aom-era-text", 1, true) and not cls["本文"]:find("aom-era-item", 1, true), "background paragraph: " .. cls["本文"])
	end
	for _, open in ipairs({ false, true }) do
		local tree, lost = gameRender(function(b) return ui.eraPopup(b, pop, {}, { open = { vehicles = open or nil } }) end)
		T.eq(#lost, 0, (open and "open" or "folded") .. ": " .. table.concat(lost, " | "))
		local n = 0
		eachWidget(tree, function(t) if t.w == "TextView" and tostring(t.text):find("^車両 ") then n = n + 1 end end)
		T.eq(n, open and 12 or 5, open and "every row while open" or "the first five while folded")
	end
	-- the waiting frame too
	local _, lost = gameRender(function(b) return ui.eraPopup(b, nil, {}, nil) end)
	T.eq(#lost, 0, table.concat(lost, " | "))
end)

T.test("regression: the AoM window puts every widget it makes in its tree, on every tab", function()
	local snap = view.snapshot(input({ isOn = function() return true end, year = 1955,
		models = { speed = psxModel },
		era = { region = "europe", setting = "auto", recordedYear = 1900 } }))
	T.truthy(#snap.tabs > 3)
	for _, tab in ipairs(snap.tabs) do
		for _, sel in ipairs({ { tab = tab.key }, { tab = tab.key, page = 2, open = { expected = true } } }) do
			local _, lost = gameRender(function(b) return winOf(b, snap, sel, {}) end)
			T.eq(#lost, 0, tab.key .. ": " .. table.concat(lost, " | "))
		end
	end
	local _, lost = gameRender(function(b) return winOf(b, nil, {}, {}) end)
	T.eq(#lost, 0, "the waiting frame: " .. table.concat(lost, " | "))
end)

T.test("windows centred: both windows anchor at their centre (initialX / initialY 0.5 place the anchor)", function()
	local w = windowCss()["Window!aom-window"]
	T.eq(table.concat(w.anchorPoint, ","), "0.5,0.5"); T.eq(table.concat(w.gravity, ","), "0.5,0.5")
	T.eq(w.size, nil, "the width is the content's (800 with the scroll area)")
	local p = popupCss()["Window!aom-era-window"]
	T.eq(table.concat(p.anchorPoint, ","), "0.5,0.5"); T.eq(table.concat(p.gravity, ","), "0.5,0.5")
	-- the rule hint's window too (the UI spec's 1A: in the middle)
	local h = windowCss()["Window!aom-rule-hint"]
	T.eq(table.concat(h.anchorPoint, ","), "0.5,0.5"); T.eq(table.concat(h.gravity, ","), "0.5,0.5")
	-- the three windows still ask for the screen's centre
	local src = assert(io.open(T.root .. "/content/features/aom_window/window.script.lua")):read("*a")
	local _, n = src:gsub("initialX = 0%.5", "")
	T.eq(n, 3)
end)

T.test("era popup: the picture's frame is the text's width (16:9), so its credit ends at the picture's right edge", function()
	local rules = popupCss()
	local img = rules["Window!aom-era-window ImageView!aom-era-image"]
	local text = rules["Window!aom-era-window TextView!aom-era-text"]
	local credit = rules["Window!aom-era-window TextView!aom-era-credit"]
	T.eq(img.size[1], text.size[1], "as wide as the text")
	T.eq(img.minSize[1], img.size[1]); T.eq(img.maxSize[1], img.size[1])
	T.eq(img.size[2], math.floor(img.size[1] * 9 / 16 + 0.5), "the era art's 16:9")
	T.eq(credit.size[1], img.size[1], "the credit's right edge is the picture's")
	T.eq(tabs.UI.popup_heading.ja, "{1}　{2}", "a full-width space between, as in the design")
end)

------------------------------------------------------------------------
-- this year's values the window did not show before (D-20261117-19 J-12)
------------------------------------------------------------------------

local exposureM = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"
local subsidyM = require "hummer_age_of_mobility::/features/transit_subsidy/rates.lua"
local priceM = require "hummer_age_of_mobility::/core/price_index.lua"

-- the values block of a tab as { name = value }, nil without one
local function valuesOf(tab)
	for _, b in ipairs(tab and tab.blocks or {}) do
		if b.kind == "values" then
			local out = {}
			for _, r in ipairs(b.rows) do out[r[1]] = r[2] end
			return out
		end
	end
	return nil
end

-- A value row by its name on whichever tab shows it. The express fare
-- thresholds moved with their feature from economy to the speed tab
-- (D-20261126-18); view.lua decides where its value row goes, so the
-- tests ask for it by name, not by tab.
local function valueIn(snap, name)
	for _, t in ipairs(snap.tabs or {}) do
		local v = valuesOf(t)
		if v and v[name] ~= nil then return v[name], t.key end
	end
	return nil
end
local EXPRESS_VALUE = "特急料金の基準"

T.test("values: price and wage index, pollution sensitivity, express thresholds, read as the features do; no subsidy share", function()
	local era = { region = "europe", setting = "auto", recordedYear = 1900 }
	local snap = view.snapshot(input({ isOn = function() return true end, year = 1975, era = era,
		inflation = priceM.rates(3), subsidyMult = 0.5,
		express = { th = { car = 80, coef = 0.8, limited = 64.04, express = 51.2, year = 1975 } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	local eco = valuesOf(tabByKey(snap, "economy"))
	-- the indices are the graph's (aom_window_values_test.lua), the setting
	-- is the row under it
	T.eq(eco["バニラの設定「インフレ」"], priceM.levelText(priceM.rates(3).level, "ja"))
	local graph = blocks(tabByKey(snap, "economy"), "indexchart")[1]
	T.eq(graph.legend[2].value, "×3.05", "1.5% a year for 75 years")
	-- no subsidy share even with transit_subsidy on and its module handed
	-- in: it is kept out of the window (D-20261126-21)
	T.eq(eco["今年の補助の割合"], nil)
	for _, t in ipairs(snap.tabs) do
		local v = valuesOf(t)
		T.eq(v and v["今年の補助の割合"], nil, "subsidy: " .. t.key)
	end
	T.eq(valueIn(snap, EXPRESS_VALUE), "特急 64 km/h・急行 51 km/h（1975年の判定）")
	-- the floor is gone (D-20261201-12): a slice of an older save still
	-- flagged with it shows its numbers without the mark
	local floorSnap = view.snapshot(input({ isOn = function() return true end, year = 1902, era = era,
		inflation = priceM.rates(3), express = { th = { car = 17, coef = 0.8, limited = 50, express = 40, floor = true, year = 1902 } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(floorSnap, EXPRESS_VALUE), "特急 50 km/h・急行 40 km/h（1902年の判定）")
	local floorNoYear = view.snapshot(input({ isOn = function() return true end, year = 1902, era = era,
		inflation = priceM.rates(3), express = { th = { limited = 50, express = 40, floor = true } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(floorNoYear, EXPRESS_VALUE), "特急 50 km/h・急行 40 km/h")
	local tabsM = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	T.eq(tabsM.UI.value_express_cell_floor, nil); T.eq(tabsM.UI.value_express_year_floor, nil)
	local pol = valuesOf(tabByKey(snap, "pollution"))
	T.eq(pol["今年の住民の公害の感度（現代の水準に対する割合）"], "欧州・1970年代: " .. string.format("%d%%", math.floor(exposureM.regionEraFactor(era, 1975) * 100 + 0.5)))
	-- after the town rows (the values of this game), before the hints
	local tab = tabByKey(snap, "economy")
	local vi, hi
	for i, b in ipairs(tab.blocks) do
		if b.kind == "values" then vi = i end
		if b.kind == "h" and b.text == "ヒント" then hi = i end
	end
	T.truthy(vi and hi and vi < hi)
	-- the window draws them: name | value rows
	local tree = winOf(mockBuiltin(), snap, { tab = "economy" }, {})
	T.truthy(hasText(tree, "バニラの設定「インフレ」"))
	local found
	eachWidget(tree, function(t) if t.w == "TextView" and classesOf(t)[1] == "aom-value" then found = true end end)
	T.truthy(found)
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end,
		isOn = function() return true end, year = 1975, era = era, inflation = priceM.rates(3),
		express = { th = { limited = 64, express = 51 } }, models = { exposure = exposureM, subsidy = subsidyM } }))
	local ee = valuesOf(tabByKey(en, "economy"))
	T.truthy(ee["Vanilla's \"Inflation\" setting"])
	T.eq(ee["Subsidy share this year"], nil, "no subsidy row (D-20261126-21)")
	T.eq(valueIn(en, "Express fare thresholds"), "limited express 64 km/h, express 51 km/h", "no year saved: without it")
end)

-- the values heading only over value rows: a tab whose features add none
-- (ship_rework, rank_fare_off) showed it alone
T.test("values heading: shown only when a value row follows it", function()
	local function headings(tab)
		local hs = {}
		for _, b in ipairs(blocks(tab, "h")) do hs[#hs + 1] = b.text end
		return table.concat(hs, "|")
	end
	local function nowHeads(tab)
		local n = 0
		for _, b in ipairs(blocks(tab, "h")) do if b.text:find("今のゲームでの値", 1, true) then n = n + 1 end end
		return n
	end
	-- only ship_rework: no values heading, no values block
	local ship = tabByKey(view.snapshot(input({ year = 1975, isOn = function(id) if id == "ship_rework" then return true end return nil end })), "economy")
	T.eq(nowHeads(ship), 0, "ship_rework alone")
	T.eq(#blocks(ship, "values"), 0)
	T.eq(headings(ship), "背景|この MOD での決まり|この画面の機能")
	-- only rank_fare_off, on or off: none either
	for _, on in ipairs({ true, false }) do
		local rf = tabByKey(view.snapshot(input({ year = 1975, isOn = function(id) if id == "rank_fare_off" then return on end return nil end })), "economy")
		T.eq(nowHeads(rf), 0, "rank_fare_off " .. tostring(on))
	end
	-- price_index off: its live block goes, so the heading too
	local offs = tabByKey(view.snapshot(input({ year = 1975, inflation = priceM.rates(3),
		isOn = function(id)
			if id == "price_index" or id == "vehicle_aging" then return false end
			if id == "ship_rework" then return true end
			return nil
		end })), "economy")
	T.eq(nowHeads(offs), 0, "the live features off")
	-- express_fare on as well: on the tab that shows its value, the
	-- heading, then its row right under it
	local efSnap = view.snapshot(input({ year = 1975,
		express = { th = { limited = 64, express = 51, year = 1975 } },
		isOn = function(id) if id == "ship_rework" or id == "express_fare" then return true end return nil end }))
	local _, efKey = valueIn(efSnap, EXPRESS_VALUE)
	T.truthy(efKey, "the express value is shown")
	local ef = tabByKey(efSnap, efKey)
	T.eq(nowHeads(ef), 1, "with express_fare")
	local at
	for i, b in ipairs(ef.blocks) do if b.kind == "h" and b.text:find("今のゲームでの値", 1, true) then at = i end end
	T.eq(ef.blocks[at + 1].kind, "values")
	T.eq(#ef.blocks[at + 1].rows, 1)
	T.eq(valuesOf(ef)["特急料金の基準"], "特急 64 km/h・急行 51 km/h（1975年の判定）")
	-- with price_index (a live row) too: one values table on economy
	local bothSnap = view.snapshot(input({ year = 1975, inflation = priceM.rates(1),
		express = { th = { limited = 64, express = 51, year = 1975 } },
		isOn = function(id) if id == "price_index" or id == "express_fare" then return true end return nil end }))
	local both = tabByKey(bothSnap, "economy")
	T.eq(nowHeads(both), 1)
	T.eq(#blocks(both, "values"), 1)
	local _, bothKey = valueIn(bothSnap, EXPRESS_VALUE)
	T.eq(#blocks(both, "values")[1].rows, bothKey == "economy" and 2 or 1)
	-- the other tabs, all on: each still has its heading
	local all = view.snapshot(input({ isOn = function() return true end, year = 1955, inflation = priceM.rates(1), models = { speed = psxModel } }))
	for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
		-- growth's values stand at its top, under headings of their own
		T.eq(nowHeads(tabByKey(all, key)), key == "growth" and 0 or 1, key)
	end
	-- the speed tab with its features off: its live block adds nothing, no heading
	local spOff = tabByKey(view.snapshot(input({ year = 1955, models = { speed = psxModel },
		isOn = function(id) if id == "passenger_speed_xp" or id == "express_fare" then return false end return true end })), "speed")
	T.truthy(spOff, "the speed tab with its feature off")
	T.eq(nowHeads(spOff), 0, "speed tab, its feature off")
	-- nothing on but a town table's "no towns" line still keeps the heading
	local noTowns = tabByKey(view.snapshot(input({ year = 1955, towns = {}, isOn = function() return true end })), "pollution")
	T.eq(nowHeads(noTowns), 1, "the no-towns line is something to show")
end)

-- a value row goes on the tab whose features list its feature
-- (D-20261126-18: the express thresholds from the economy tab to speed),
-- whichever of the two tabs.lua lists express_fare on
T.test("values: a row goes on its feature's tab (express_fare on economy or on speed), on no other", function()
	local NAME = "特急料金の基準"
	local function nowAt(tab)
		for i, b in ipairs(tab.blocks) do
			if b.kind == "h" and b.text:find("今のゲームでの値", 1, true) then return i end
		end
		return nil
	end
	-- tabs.lua with express_fare listed on this tab's features only
	-- (wherever tabs.lua has it now), put back after fn (also when fn fails)
	local before = view.valueTab("express_fare")
	local function withExpressOn(key, fn)
		local saved = {}
		for _, t in ipairs(tabs.TABS) do saved[t] = t.features end
		for _, t in ipairs(tabs.TABS) do
			local fs = {}
			for _, f in ipairs(t.features or {}) do
				if f.id ~= "express_fare" then fs[#fs + 1] = f end
			end
			if t.key == key then fs[#fs + 1] = { id = "express_fare" } end
			t.features = fs
		end
		local ok, err = pcall(fn)
		for t, fs in pairs(saved) do t.features = fs end
		if not ok then error(err, 0) end
	end
	local express = { th = { limited = 64, express = 51, year = 1975 } }
	local want = "特急 64 km/h・急行 51 km/h（1975年の判定）"
	local hist = { [7] = { o = { { 1.5, 10 } } } }
	for _, home in ipairs({ "economy", "speed" }) do
		withExpressOn(home, function()
			T.eq(view.valueTab("express_fare"), home)
			local snap = view.snapshot(input({ isOn = function() return true end, year = 1975, express = express,
				models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM }, inflation = priceM.rates(3) }))
			-- (1) on its tab, (2) on no other
			for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
				local v = valuesOf(tabByKey(snap, key))
				T.eq(v and v[NAME], key == home and want or nil, home .. ": " .. key)
			end
			-- (4) express_fare off: on no tab
			local off = view.snapshot(input({ year = 1975, express = express, inflation = priceM.rates(3),
				models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM },
				isOn = function(id) if id == "express_fare" then return false end return true end }))
			for _, t in ipairs(off.tabs) do
				local v = valuesOf(t)
				T.eq(v and v[NAME], nil, home .. ", off: " .. t.key)
			end
		end)
	end
	-- the other values stay where they were
	T.eq(view.valueTab("price_index"), "economy")
	-- transit_subsidy is on no tab in tabs.lua (D-20261126-21), so its
	-- value has no tab
	T.eq(view.valueTab("transit_subsidy"), nil)
	T.eq(view.valueTab("exposure_pollution_rating"), "pollution", "the first of pollution and growth")
	T.eq(view.valueTab("no_such_feature"), nil)
	withExpressOn("speed", function()
		-- (3) passenger_speed_xp off, express_fare on: the heading and the row alone
		local sp = tabByKey(view.snapshot(input({ year = 1975, express = express,
			isOn = function(id) if id == "passenger_speed_xp" then return false end return true end })), "speed")
		local at = nowAt(sp)
		T.truthy(at, "the values heading")
		T.eq(sp.blocks[at + 1].kind, "values")
		T.eq(#sp.blocks[at + 1].rows, 1)
		T.eq(sp.blocks[at + 1].rows[1][2], want)
		T.eq(#blocks(sp, "table"), 0, "no town table")
		-- both on: the expected speed, then the row
		local both = tabByKey(view.snapshot(input({ year = 1975, express = express, psx = { hist = hist },
			isOn = function() return true end })), "speed")
		at = nowAt(both)
		T.eq(both.blocks[at + 1].kind, "p")
		T.eq(both.blocks[at + 2].kind, "values")
		T.eq(#both.blocks[at + 2].rows, 1)
		T.eq(both.blocks[at + 3].kind, "h", "the next part after it")
		-- express_fare off: the speed tab as before, no values block
		local off = tabByKey(view.snapshot(input({ year = 1975, express = express, psx = { hist = hist },
			isOn = function(id) if id == "express_fare" then return false end return true end })), "speed")
		T.eq(#blocks(off, "values"), 0)
		T.eq(off.blocks[nowAt(off) + 2].kind, "h")
	end)
	T.truthy(before == "economy" or before == "speed", tostring(before))
	T.eq(view.valueTab("express_fare"), before, "tabs.lua put back")
end)

-- D-20261126-18: with tabs.lua as it is (not rewritten here), the express
-- fare thresholds are on the speed tab and not on economy
T.test("values: the express fare thresholds are on the speed tab, not on economy (tabs.lua as it is)", function()
	T.eq(view.valueTab("express_fare"), "speed")
	local snap = view.snapshot(input({ isOn = function() return true end, year = 1975,
		express = { th = { limited = 64, express = 51, year = 1975 } },
		models = { speed = psxModel, exposure = exposureM }, inflation = priceM.rates(3) }))
	local sp = valuesOf(tabByKey(snap, "speed"))
	T.eq(sp and sp[EXPRESS_VALUE], "特急 64 km/h・急行 51 km/h（1975年の判定）", "on the speed tab")
	local eco = valuesOf(tabByKey(snap, "economy"))
	T.truthy(eco and eco["バニラの設定「インフレ」"], "economy has its own values")
	T.eq(eco[EXPRESS_VALUE], nil, "not on economy")
	local _, at = valueIn(snap, EXPRESS_VALUE)
	T.eq(at, "speed")
end)

T.test("values: missing or broken reads show —; a feature that is off or not in the index has no row", function()
	-- nothing to read: no year, no rates, no models, no saved thresholds
	local none = view.snapshot(input({ isOn = function() return true end, year = false }))
	T.eq(valuesOf(tabByKey(none, "economy")), nil, "no rates: neither the graph nor the setting")
	T.eq(#blocks(tabByKey(none, "economy"), "indexchart"), 0)
	T.eq(valueIn(none, EXPRESS_VALUE), "—")
	T.eq(valuesOf(tabByKey(none, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	-- broken: a module whose function raises, odd shapes, a wrong setting factor
	local broken = view.snapshot(input({ isOn = function() return true end, year = 1975,
		inflation = "odd", subsidyMult = "x", express = { th = { limited = "64", express = 51 } },
		models = { exposure = { regionEraFactor = function() error("boom") end }, subsidy = { rate = function() return "a" end } } }))
	T.eq(valuesOf(tabByKey(broken, "economy")), nil)
	T.eq(valueIn(broken, EXPRESS_VALUE), "—")
	T.eq(valuesOf(tabByKey(broken, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	local odd = view.snapshot(input({ isOn = function() return true end, year = 1975, express = "odd",
		models = { exposure = "odd", subsidy = subsidyM }, subsidyMult = 2 }))
	T.eq(valueIn(odd, EXPRESS_VALUE), "—")
	T.eq(valuesOf(tabByKey(odd, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	-- off: the row goes (its value does not apply to this game); not in the index: no row either
	local off = view.snapshot(input({ year = 1975, inflation = priceM.rates(3), models = { exposure = exposureM, subsidy = subsidyM },
		isOn = function(id)
			if id == "price_index" or id == "transit_subsidy" then return false end
			if id == "express_fare" then return nil end
			return true
		end }))
	local eco = valuesOf(tabByKey(off, "economy")) or {}
	T.eq(#blocks(tabByKey(off, "economy"), "indexchart"), 0, "no graph")
	for _, k in ipairs({ "今年の補助の割合", "特急料金の基準", "バニラの設定「インフレ」" }) do
		T.eq(eco[k], nil, k .. ": no row while its feature is off")
	end
	T.eq(valueIn(off, EXPRESS_VALUE), nil, "express_fare not in the index: no row on any tab")
	local eprOff = view.snapshot(input({ year = 1975, models = { exposure = exposureM },
		isOn = function(id) if id == "exposure_pollution_rating" then return false end return true end }))
	local pv = valuesOf(tabByKey(eprOff, "pollution"))
	T.eq(pv, nil)
	-- the speed tab has none but the express thresholds' (where view.lua
	-- puts them); the era tab only its region rows
	local all = view.snapshot(input({ isOn = function() return true end, year = 1975 }))
	for k in pairs(valuesOf(tabByKey(all, "speed")) or {}) do T.eq(k, EXPRESS_VALUE) end
	local ev = valuesOf(tabByKey(all, "era"))
	T.truthy(ev["文化圏"]); T.eq(ev["バニラの設定「インフレ」"], nil)
end)

T.test("values in the game: the GUI script hands the window the modules, the setting factor and express_fare's thresholds", function()
	local w = game(1975, { T.feature("price_index"), T.feature("transit_subsidy"), T.feature("express_fare"), T.feature("exposure_pollution_rating") })
	w.tick()
	w.state.data.f.express_fare = w.state.data.f.express_fare or {}
	w.state.data.f.express_fare.th = { car = 80, coef = 0.8, limited = 64, express = 51.2, year = 1975 }
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local eco = valuesOf(tabByKey(snap, "economy"))
	T.truthy(eco, "a values block")
	T.truthy(eco["バニラの設定「インフレ」"])
	-- transit_subsidy: off in a new game (hidden, D-20261126-21), so no row
	T.eq(eco["今年の補助の割合"], nil)
	T.eq(valueIn(snap, EXPRESS_VALUE), "特急 64 km/h・急行 51 km/h（1975年の判定）")
	T.truthy(valuesOf(tabByKey(snap, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"]:find("%%$"))
end)

-- D-20261126-21: the public transport subsidy is off and not offered; in a
-- new game the window says nothing of it anywhere (rules, background,
-- hints, features, the era tab's table, the values, the era introductions)
T.test("transit_subsidy hidden: a new game's window and era introductions say nothing of the subsidy", function()
	local w = game(1985, { T.feature("price_index"), T.feature("transit_subsidy"), T.feature("era_and_region") })
	w.tick()
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local all, seen = {}, {}
	local function walk(t)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		for _, x in pairs(t) do if type(x) == "string" then all[#all + 1] = x else walk(x) end end
	end
	walk(snap.tabs)
	local s = table.concat(all, "\n")
	T.truthy(s:find("物価指数", 1, true), "the economy tab is there")
	T.eq(s:find("補助", 1, true), nil, "no subsidy in the window")
	for _, d in ipairs({ 1960, 1970, 1980 }) do
		local p = view.popup(input({ era = { region = "europe" }, decade = d, isOn = function(id) return id ~= "transit_subsidy" and true or false end }))
		local lines = {}
		for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do lines[#lines + 1] = l end end
		T.eq(table.concat(lines, "\n"):find("公共交通への補助", 1, true), nil, d .. ": no subsidy line")
	end
end)

T.test("values: without the region module no name, the value alone; thresholds rounded half up", function()
	local snap = view.snapshot(input({ isOn = function() return true end, year = 1975, region = false, texts = false,
		express = { th = { limited = 64.5, express = 51.6 } },
		models = { exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(snap, EXPRESS_VALUE), "特急 65 km/h・急行 52 km/h")
	local pv = valuesOf(tabByKey(snap, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"]
	T.truthy(pv:find("^1970年代: %d+%%$"), pv)
	T.eq(pv:find("nil", 1, true), nil, pv)
end)

T.test("rule tables: the cultural region rows of the features in the index only", function()
	local function tableIn(snap, key, first)
		for _, b in ipairs(blocks(tabByKey(snap, key), "table")) do if b.header[1] == first then return b end end
	end
	local all = view.snapshot(input({ isOn = function() return true end }))
	-- regions: five rows with everything; only the era feature: none, nor its heading
	local rt = tableIn(all, "era", "変わるもの")
	-- (no subsidy row: transit_subsidy is off and hidden, D-20261126-21; no
	-- express fare row: the same in every region, D-20261201-12)
	T.eq(#rt.rows, 3)
	for _, r in ipairs(rt.rows) do T.truthy(r[1] ~= "公共交通への補助" and not r[1]:find("特急料金", 1, true), r[1]) end
	local some = view.snapshot(input({ isOn = function(id) if id == "transit_subsidy" or id == "express_fare" then return nil end return true end }))
	rt = tableIn(some, "era", "変わるもの")
	T.eq(#rt.rows, 3)
	for _, r in ipairs(rt.rows) do T.truthy(r[1] ~= "公共交通への補助" and r[1] ~= "特急料金の基準（自家用車の速さ）") end
	local only = view.snapshot(input({ isOn = function(id) if id == "era_and_region" then return true end return nil end }))
	T.eq(#blocks(tabByKey(only, "era"), "table"), 0)
	for _, b in ipairs(blocks(tabByKey(only, "era"), "sub")) do T.truthy(b.text ~= "文化圏で変わるもの") end
end)

------------------------------------------------------------------------
-- regression (2026-11-17): a click on any tab but the welcome crashed the
-- game in base's C++ TabWidget (InsertTab: "Assertion 'indicator !=
-- nullptr' failed"), which no pcall catches. The selected tab's item was
-- the page's ScrollArea and the others' an empty Component, so a click
-- swapped two tabs' items for nodes of another kind. Now every tab keeps
-- one kind of item (as base's town window): a Component of class
-- aom-tab-item, the page inside the selected one, and every tab its
-- indicator.
------------------------------------------------------------------------

-- every tab of a drawn window: { key, indicator, item }; asserts the shape
local function tabShape(tree, where)
	local tw = winTabs(tree)
	T.eq(tw.w, "TabWidget", where)
	local out = {}
	for _, c in ipairs(tw.tabs) do
		T.eq(c.w, "TabWidgetChild", where)
		-- the About tab's indicator is the AoM tag, the others their title
		if c.value == "about" then
			T.truthy(c.indicator and c.indicator.w == "Component" and hasClass(c.indicator, "aom-logo-badge"), where .. ": the tag on about")
		else
			T.truthy(c.indicator and c.indicator.w == "TextView" and c.indicator.text ~= "", where .. ": an indicator on " .. tostring(c.value))
		end
		T.truthy(c.item and c.item.w == "Component" and hasClass(c.item, "aom-tab-item"), where .. ": " .. tostring(c.value) .. "'s item is the tab's Component")
		out[#out + 1] = { key = c.value, item = c.item }
	end
	return out
end

T.test("regression: switching tabs keeps every tab's indicator and one kind of item (the game's TabWidget crashed)", function()
	local snap = view.snapshot(input({ isOn = function() return true end, year = 1955,
		models = { speed = psxModel } }))
	local order = { "intro", "speed", "intro", "about", "pollution", "growth", "economy", "era", "about", "intro" }
	local kinds = nil
	-- kept across the renders: the mock raises when a tab's item changes kind
	local tabItems = {}
	for _, key in ipairs(order) do
		-- base's builtin as the game has it: node ids, and the TabWidget's checks
		local B = T.mock.builtin({ tabItems = tabItems })
		local root = winOf(B.b, snap, { tab = key, page = 1 }, {})
		T.eq(#B.outside(root), 0, key .. ": every node in the tree")
		local tree = B.tree(root)
		local tabsNow = tabShape(tree, key)
		T.eq(#tabsNow, #snap.tabs + 1, key .. ": the About tab and snap.tabs")
		-- the same tabs, in the same order, with the same item kind, whichever is chosen
		local k = {}
		for _, t in ipairs(tabsNow) do k[#k + 1] = tostring(t.key) .. ":" .. t.item.w end
		k = table.concat(k, ",")
		if kinds then T.eq(k, kinds, key) end
		kinds = k
		-- every item empty (the tabs in the header show tabs only); the page
		-- is the window's content
		for _, t in ipairs(tabsNow) do T.eq(#t.item.layout.children, 0, key .. ": " .. tostring(t.key)) end
	end
	-- the waiting frame has the same shape
	local B = T.mock.builtin()
	tabShape(B.tree(winOf(B.b, nil, {}, {})), "waiting")
	-- the mock refuses what the game refuses
	local M = T.mock.builtin()
	T.eq(pcall(M.b.TabWidgetChild, { value = "x", item = M.b.Component{} }), false, "no indicator")
	T.eq(pcall(M.b.TabWidget, { tabs = { M.b.Component{} } }), false, "a tab that is not a TabWidgetChild")
	-- and the swap that crashed the game: one tab's item another kind on the next render
	local seen = {}
	local A = T.mock.builtin({ tabItems = seen })
	A.b.TabWidgetChild{ localKey = "k", value = "k", indicator = A.b.TextView{ text = "t" }, item = A.b.ScrollArea{} }
	local A2 = T.mock.builtin({ tabItems = seen })
	T.eq(pcall(A2.b.TabWidgetChild, { localKey = "k", value = "k", indicator = A2.b.TextView{ text = "t" }, item = A2.b.Component{} }), false)
end)

T.test("regression: in the game flow, welcome -> another tab -> back redraws with every tab's indicator", function()
	local w = game(1900)
	local t = w.ui()
	t.reset()
	t.open("intro")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local win = w.R.render("AoM_Window", {})
	tabShape(win, "welcome")
	for _, key in ipairs({ "speed", "intro", "era", "intro" }) do
		winTabs(win).onValueChange(key)
		win = w.R.render("AoM_Window", {})
		T.eq(t.state().sel.tab, key)
		local shape = tabShape(win, key)
		T.truthy(winScroll(win), key .. ": the page in the window's content")
		for _, x in ipairs(shape) do
			T.eq(#x.item.layout.children, 0, key .. ": " .. tostring(x.key))
		end
	end
end)

-- regression (2026-11-17): the AoM window's size and centring were on
-- "#hummer_age_of_mobility.aom_window"; base's stylesheetutil takes an id
-- as #[%a%d%-%.]+ and a class as ![%a%d%-]+, so the "_" cut the id to
-- "#hummer" and the rule matched nothing (the window stayed off centre).
-- Every selector of the mod's stylesheets must be read whole that way.
T.test("stylesheets: every id and class in a selector is one base's stylesheetutil reads whole", function()
	-- every stylesheet of the mod, found on disk (a new one is not missed)
	local files = {}
	local list = assert(io.popen('find "' .. T.root .. '/content" -name "*.css.lua" | sort'))
	for line in list:lines() do files[#files + 1] = line end
	list:close()
	T.truthy(#files >= 6, "stylesheets found")
	local n = 0
	for _, path in ipairs(files) do
		local env = setmetatable({}, { __index = _G })
		local rules = {}
		env.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
			end
			return require(name)
		end
		local chunk = assert(loadfile(path, "t", env))
		chunk()
		T.eq(type(env.data), "function", path)
		local ok, err = pcall(env.data)
		T.truthy(ok, path .. ": " .. tostring(err))
		T.truthy(next(rules) ~= nil, path .. ": some rules")
		for sel in pairs(rules) do
			n = n + 1
			for level in sel:gmatch("%S+") do
				for id in level:gmatch("#[^!:%s,]+") do
					T.eq(id:match("^#[%a%d%-%.]+$"), id, path .. ": id " .. id .. " in " .. sel)
				end
				for cls in level:gmatch("![^!:#%s,]+") do
					T.eq(cls:match("^![%a%d%-]+$"), cls, path .. ": class " .. cls .. " in " .. sel)
				end
			end
		end
	end
	T.truthy(n > 50, "selectors looked at")
	-- the AoM window's rule is by its class, which window.script.lua gives it
	T.truthy(windowCss()["Window!aom-window"].anchorPoint)
	local src = assert(io.open(T.root .. "/content/features/aom_window/window.script.lua")):read("*a")
	T.truthy(src:find('meta = { class = "aom-window" }', 1, true))
end)

-- the decided sentences (D-20261119-09), word for word in both languages
T.test("speed tab: the first and last background paragraphs as decided", function()
	local ja = view.snapshot(input({ isOn = function() return true end }))
	local jw = blocks(tabByKey(ja, "speed"), "why")
	-- then the express fares' two (D-20261126-18)
	T.eq(#jw, 6)
	T.eq(jw[1].text, "人々が交通に期待する速さは、時代とともに変わっていきます。現代においては東海道新幹線で2時間半ほどの東京〜大阪も、1950年代には特急で7〜8時間かかり、それが普通の旅でした。旅人たちの「目的地に着くまでの当たり前の時間」が縮んでいくのは、ぜいたくであると同時に必然でもあります。運輸という世界が、コストとスピードの激しい競争に絶えずさらされてきたことの表れといえるでしょう。")
	T.eq(jw[4].text, "期待速度の表は、ゲームの中での旅客の期待速度の移り変わりです。新しい車や道路が庶民に普及して当たり前になる時期を考えて作り、登場する車両の時期、自家用車の速さ、道路の制限速度の移り変わりを参考にしました。")
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	local ew = blocks(tabByKey(en, "speed"), "why")
	T.eq(ew[1].text, "How fast people expect to travel changes with the times. London to Edinburgh, about four and a half hours by train today, took around seven in the 1950s, and that was an ordinary journey. That travellers' sense of a normal journey time keeps shrinking is a luxury and a necessity at once: a sign that transport has always been fiercely competitive on cost and speed.")
	T.eq(ew[4].text, "The expected speed table shows how passengers' expected speed changes in the game. It was drawn up around when new cars and roads spread to ordinary people and became normal, taking the arrival of vehicles, car speeds and road speed limits over the years as a reference.")
	T.eq(f.strings.tab_speed_why2.en, ew[4].text)
	T.eq(f.strings.tab_speed_why1.en, blocks(tabByKey(en, "speed"), "why")[1].text)
end)

------------------------------------------------------------------------
-- the test event (the remote tool cannot scroll or click): aom_window.show
-- with { tab, page, from, open } opens the window on a tab, from a block
------------------------------------------------------------------------

T.test("test view: show { tab, from, open } opens the window there; a tab click or close ends it; nothing goes to the game", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local sentBefore = #w.sent
	w.R.fire(view.EV_SHOW, { tab = "speed", from = 3, open = "expected" })
	T.eq(added(w, "AoM_Window"), 1, "the window opened")
	T.eq(added(w, "AoM_EraPopup"), 0)
	T.eq(t.state().sel.tab, "speed"); T.eq(t.state().sel.from, 3); T.eq(t.state().sel.open.expected, true)
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	-- the page starts at the tab's 3rd block: the first two are not drawn
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local sp = tabByKey(snap, "speed")
	local page = winScroll(win).content.layout.children
	T.eq(sp.blocks[3].kind, "why")
	T.eq(classesOf(page[1])[1], "aom-why", "the 3rd block (a background paragraph) first, not the heading")
	T.truthy(hasText(win.content, sp.blocks[3].text))
	T.eq(hasText(win.content, sp.blocks[1].text), false, "block 1 left out")
	-- the folded table open
	T.truthy(hasText(win.content, "市外の期待速度"))
	-- an open window turns to another tab by the same event
	w.R.fire(view.EV_SHOW, { tab = "era", from = 999 })
	win = w.R.render("AoM_Window", {})
	T.eq(t.state().sel.tab, "era")
	T.eq(added(w, "AoM_Window"), 1, "the same window")
	local eb = tabByKey(snap, "era").blocks
	local last = eb[#eb]
	T.truthy(hasText(win.content, last.name), "past the end: the last block")
	-- a tab click ends the test view
	winTabs(win).onValueChange("growth")
	T.eq(t.state().sel.from, nil)
	-- and so does closing
	w.R.fire(view.EV_SHOW, { tab = "era", from = 2 })
	t.close()
	T.eq(t.state().sel.from, nil)
	-- no command to the game script, no "seen" mark
	w.R.runJoins()
	for i = sentBefore + 1, #w.sent do T.truthy(w.sent[i].name ~= view.EV_SEEN, "nothing marked seen") end
	-- not a test event: no tab, an odd tab type; the welcome and decades as before
	T.eq(pcall(w.R.fire, view.EV_SHOW, { tab = 5 }), true)
	T.eq(pcall(w.R.fire, view.EV_SHOW, "odd"), true)
end)

T.test("test view: show { tab = \"stats\", record } names the top speed's line and stations; gone with the tab, the close or the next view; the save as it was", function()
	local w = game(1985)
	w.state.data.f.aom_window.company = { speed = { kmh = 287.4, y = 1980, line = "Main line", name = "Train" } }
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local saved = w.state.data.f.aom_window.company
	local function line()
		w.R.render("AoM_Window", {})
		for _, fn in ipairs(w.R.mounts) do fn() end
		local r = tabByKey(t.state().snap, "stats").records
		T.truthy(hasText(w.R.render("AoM_Window", {}).content, r.items[1].line))
		return r.items[1].line
	end
	w.R.fire(view.EV_SHOW, { tab = "stats", record = { line = "東西本線", from = "新大阪", to = "岡山" } })
	T.eq(line(), "東西本線（新大阪 → 岡山）")
	w.R.fire(view.EV_SHOW, { tab = "stats", record = { line = "L", from = 5, to = {} } })
	T.eq(line(), "L", "what is no text is left out")
	w.R.fire(view.EV_SHOW, { tab = "stats", record = "odd" })
	T.eq(line(), "Main line")
	w.R.fire(view.EV_SHOW, { tab = "stats", record = { line = "L", from = "A", to = "B" } })
	T.eq(line(), "L（A → B）")
	w.R.fire(view.EV_SHOW, { tab = "stats" })
	T.eq(line(), "Main line", "the next view without one")
	-- a tab turned by the player, the close, and the window gone without one
	-- (all closed at once, a load) end it too
	for _, how in ipairs({ "tab", "close", "unmount" }) do
		w.R.fire(view.EV_SHOW, { tab = "stats", record = { line = "L", from = "A", to = "B" } })
		T.eq(line(), "L（A → B）")
		if how == "tab" then
			winTabs(w.R.render("AoM_Window", {})).onValueChange("growth")
		elseif how == "close" then
			t.close()
		else
			for _, fn in ipairs(w.R.unmounts) do fn() end
		end
		t.open("stats")
		T.eq(line(), "Main line", how)
	end
	T.eq(w.state.data.f.aom_window.company, saved)
	T.eq(saved.speed.from, nil); T.eq(saved.speed.line, "Main line")
	-- whether the line and the stations fit in one row goes by the player's
	-- text size
	local long = ("a"):rep(50)
	for class, one in pairs({ [0] = true, [2] = false }) do
		api.util.getFontScaleClass = function() return class end
		w.R.fire(view.EV_SHOW, { tab = "stats", record = { line = long, from = "A", to = "B" } })
		T.eq(line(), one and long .. "（A → B）" or long, "text size " .. class)
		t.close()
	end
	api.util.getFontScaleClass = nil
end)

T.test("test view: show { tab = \"about\" } opens the About page with the mod's version; a click on the tag opens it too (D-20261118-22)", function()
	local core = require "hummer_age_of_mobility::/core/core.lua"
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.R.fire(view.EV_SHOW, { tab = "about" })
	T.eq(added(w, "AoM_Window"), 1, "the window opened")
	T.eq(t.state().sel.tab, "about")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	T.eq(winTabs(win).value, "about")
	T.truthy(hasText(win.content, "版 " .. core.VERSION .. "（ビルド " .. core.BUILD .. "）"), "core.VERSION and core.BUILD")
	T.truthy(hasText(win.content, "併用をおすすめする MOD"))
	-- the snapshot the GUI script sends has the page, its version read then
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	T.eq(snap.about.key, "about")
	T.eq(snap.tabs[1].key, "intro", "the tabs as before: the welcome first")
	-- another tab, then the tag again
	winTabs(win).onValueChange("speed")
	win = w.R.render("AoM_Window", {})
	T.eq(winTabs(win).value, "speed")
	winTabs(win).onValueChange("about")
	win = w.R.render("AoM_Window", {})
	T.eq(t.state().sel.tab, "about"); T.eq(winTabs(win).value, "about")
	T.truthy(hasText(win.content, "ご意見をお寄せください"))
end)

T.test("test view: ui starts a tab's page at sel.from, the last block when past the end, all of it without", function()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	local tab = tabByKey(snap, "economy")
	local function first(sel)
		local c = ui.tabContent(mockBuiltin(), snap, tab, {}, sel)
		return c.children
	end
	local all = first({ tab = "economy" })
	T.eq(#first({ tab = "economy", from = 1 }), #all)
	local from3 = first({ tab = "economy", from = 3 })
	T.truthy(#from3 < #all)
	T.eq(#first({ tab = "economy", from = 10000 }), 1, "past the end: the last block")
	-- the welcome's page is cut the same way
	local intro = snap.tabs[1]
	T.eq(#ui.tabContent(mockBuiltin(), snap, intro, {}, { page = 1, from = 3 }).children,
		#ui.tabContent(mockBuiltin(), snap, intro, {}, { page = 1 }).children - 2)
end)

-- 2026-11-18 (S1 screenshot): from = 30 and 34 on the pollution tab both
-- fell inside the closed group pollution_g3 and showed the same page, read
-- as a scroll limit. A fold's key starts the page at that fold's button.
T.test("test view: from = a fold's key starts the page at that fold; numbers inside a closed group show the same page", function()
	local extra = {}
	for _, id in ipairs({ "exposure_pollution_rating", "emission_factors",
		"vehicle_emissions", "station_emissions", "clean_maintenance", "cleaning_plant_off", "industry_closure", "industry_auto_extend_off",
		"industry_upgrades", "cargo_freshness", "trade_record", "greenify_off" }) do extra[#extra + 1] = T.feature(id) end
	local w = game(1950, extra)
	w.tick()
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local tab = tabByKey(snap, "pollution")
	local open = { pollution_g6 = true, pollution_g7 = true }
	local function page(from) return ui.tabContent(mockBuiltin(), snap, tab, {}, { tab = "pollution", from = from, open = open }).children end
	-- the blocks of a closed group above it, as the remote tool counted them
	local g6, inside = nil, {}
	for i, b in ipairs(tab.blocks) do
		if b.kind == "more" and b.key == "pollution_g6" then g6 = i end
		if not g6 and b.under and not open[b.under] and b.underOpen ~= true then inside[#inside + 1] = i end
	end
	T.truthy(g6, "the pollution control group")
	T.truthy(#inside >= 2, "a closed group's blocks")
	-- two numbers inside one closed group: the same page (nothing of theirs drawn)
	local a, b = inside[1], inside[1] + 1
	T.eq(tab.blocks[a].under, tab.blocks[b].under)
	T.eq(#page(a), #page(b), "blocks under a closed fold draw nothing")
	-- the fold's key: the page starts with that group's button, as from = its index
	local byKey = page("pollution_g6")
	T.eq(#byKey, #page(g6))
	T.eq(byKey[1].w, "Button"); T.eq(classesOf(byKey[1])[1], "aom-group-toggle")
	T.truthy(hasText(byKey[1].content, tab.blocks[g6].title), "the pollution control title first")
	T.truthy(#byKey < #page(a), "shorter than from inside the closed group")
	-- an unknown key leaves the page whole
	T.eq(#page("no_such_fold"), #page(nil))
	-- a folded table's key works the same (the speed tab's "expected")
	local sp = tabByKey(snap, "speed")
	local ti
	for i, blk in ipairs(sp.blocks) do if blk.kind == "table" and blk.fold == "expected" then ti = i end end
	T.truthy(ti and ti > 1, "the speed tab's folded table")
	local fromT = ui.tabContent(mockBuiltin(), snap, sp, {}, { tab = "speed", from = "expected" }).children
	T.eq(#fromT, #ui.tabContent(mockBuiltin(), snap, sp, {}, { tab = "speed", from = ti }).children)
	T.eq(classesOf(fromT[1])[1], "aom-fold", "the table's fold button first")
	-- the test event takes the key as is and logs it
	local t = w.ui()
	t.reset()
	w.R.render("AoM_Button")
	w.R.fire(view.EV_SHOW, { tab = "pollution", from = "pollution_g6", open = { "pollution_g6" } })
	T.eq(t.state().sel.from, "pollution_g6")
	w.R.fire(view.EV_SHOW, { tab = "pollution", from = "" })
	T.eq(t.state().sel.from, nil, "an empty key: no cut")
	w.R.fire(view.EV_SHOW, { tab = "pollution", from = "30" })
	T.eq(t.state().sel.from, 30, "a number as text is still a number")
end)

T.test("test view: closing a window the test event opened marks no decade nor welcome seen; the player's own close still does", function()
	-- a decade waiting (pending) and the welcome due: what a close would mark
	local function setup()
		local w = game(1985, nil, { fresh = true })
		local t = w.ui()
		t.reset()
		w.tick()
		w.state.data.f.era_and_region.pending = { decade = 1980, region = "europe" }
		w.R.render("AoM_Button")
		return w, t
	end
	local w, t = setup()
	w.R.fire(view.EV_SHOW, { tab = "speed" })
	T.eq(added(w, "AoM_Window"), 1)
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	w.R.render("AoM_Window", {})
	t.close()
	deliver(w)
	T.eq(#seenCommands(w), 0, "the test window's close marks nothing")
	-- the player's window (the welcome shown in it) still marks on close
	local w2, t2 = setup()
	w2.R.fire(view.EV_SHOW, { welcome = true })
	w2.R.render("AoM_Window", {})
	for _, fn in ipairs(w2.R.mounts) do fn() end
	w2.R.render("AoM_Window", {})
	t2.close()
	deliver(w2)
	T.truthy(#seenCommands(w2) >= 1, "the welcome's close is marked")
	-- a test event over an open welcome turns it; its close still counts
	local w3, t3 = setup()
	w3.R.fire(view.EV_SHOW, { welcome = true })
	w3.R.render("AoM_Window", {})
	for _, fn in ipairs(w3.R.mounts) do fn() end
	w3.R.render("AoM_Window", {})
	w3.R.fire(view.EV_SHOW, { tab = "speed" })
	t3.close()
	deliver(w3)
	T.truthy(#seenCommands(w3) >= 1, "the welcome was shown: marked")
end)

T.test("test hide: hide closes the welcome and the era popup, marks nothing seen; they come again after a load", function()
	local lines = {}
	local function setup()
		local w = game(1985, nil, { fresh = true })
		local t = w.ui()
		t.reset()
		w.tick()
		w.state.data.f.era_and_region.pending = { decade = 1980, region = "europe" }
		w.R.render("AoM_Button")
		-- the world sets its own log: the lines caught after it
		_G.log = { message = function(m) lines[#lines + 1] = m end }
		return w, t
	end
	local oldLog = _G.log
	local function logged(s)
		for _, l in ipairs(lines) do if l:find(s, 1, true) then return true end end
		return false
	end
	local ok, err = pcall(function()
		-- the welcome opened by the GUI script, as on a new game
		local w, t = setup()
		T.eq(w.frame()[view.EV_SHOW], 1)
		T.eq(t.state().open, true, "the welcome is up")
		w.R.render("AoM_Window", {})
		for _, fn in ipairs(w.R.mounts) do fn() end
		w.R.render("AoM_Window", {})
		-- and a decade's popup over it
		T.truthy(t.openPopup(1980))
		T.eq(t.state().popupOpen, true)
		local removed = w.W.removed
		w.R.fire(view.EV_HIDE, nil)
		T.eq(t.state().open, false); T.eq(t.state().popupOpen, false)
		T.eq(w.W.removed, removed + 2, "both windows removed")
		T.eq(t.state().welcomeOpen, false); T.eq(t.state().welcomeUnsent, false)
		T.truthy(logged("test hide: window, era popup (nothing marked seen)"), table.concat(lines, "\n"))
		-- nothing to the save, the GUI script not told the welcome closed
		deliver(w)
		T.eq(#seenCommands(w), 0, "nothing marked seen")
		T.eq(slice(w, "aom_window").welcome, "due", "the welcome still due in the save")
		-- (asked with "shown": it answers "closed" once told the welcome closed)
		T.eq(w.gui.guiHandleEvent(nil, w.state, w.guiState, "", view.UI_ID, view.EV_SHOWN, { welcome = "shown" }).welcome, "shown",
			"the GUI script: shown, not closed")
		T.eq(w.state.data.f.era_and_region.pending.decade, 1980, "the decade still waiting")
		-- the next frames do not reopen it in this session (the GUI script had "shown")
		w.frame()
		T.eq(t.state().open, false)
		-- after a load (a new GUI state) the welcome is shown again
		w.guiState = T.mock.engineState()
		w.gui = w.script()
		t.reset()
		w.R.render("AoM_Button")
		T.eq(w.frame()[view.EV_SHOW], 1, "shown again after a load")
		T.eq(t.state().open, true)
		-- nothing open: one line, no error
		local w2, t2 = setup()
		T.eq(#t2.hide(), 0)
		T.truthy(logged("test hide: nothing open"))
		-- one only: { popup = true } leaves the window up
		local w3, t3 = setup()
		w3.R.fire(view.EV_SHOW, { tab = "speed" })
		T.truthy(t3.openPopup(1980))
		w3.R.fire(view.EV_HIDE, { popup = true })
		T.eq(t3.state().popupOpen, false); T.eq(t3.state().open, true)
		w3.R.fire(view.EV_HIDE, { window = true })
		T.eq(t3.state().open, false)
		deliver(w3)
		T.eq(#seenCommands(w3), 0)
		-- the player's own close after a hide still marks as before
		w3.R.fire(view.EV_SHOW, { welcome = true })
		w3.R.render("AoM_Window", {})
		for _, fn in ipairs(w3.R.mounts) do fn() end
		w3.R.render("AoM_Window", {})
		t3.close()
		deliver(w3)
		T.truthy(#seenCommands(w3) >= 1, "a real close is marked")
		-- odd arguments: closes both, no error
		T.eq(pcall(w3.R.fire, view.EV_HIDE, "odd"), true)
	end)
	_G.log = oldLog
	T.truthy(ok, tostring(err))
end)

-- every string in a table, nested (blocks, drawn widgets), cycles skipped
local function allStrings(t, out, seen)
	out, seen = out or {}, seen or {}
	if type(t) == "string" then out[#out + 1] = t return out end
	if type(t) ~= "table" or seen[t] then return out end
	seen[t] = true
	for k, v in pairs(t) do
		if k ~= "type" then allStrings(v, out, seen) end
	end
	return out
end

-- the speed tab of a game with a town's values, as data and drawn with the
-- table open, in a language
local function speedTabAll(lang, extra)
	local x = { year = 1985, psx = { hist = { ["20"] = { o = { { 40, 80 } } } } }, towns = { { id = 20, name = "Aberg" } } }
	if lang == "en" then
		x.lang = "en"
		x.tr = function(id, key, fb) return tr(id, key, fb, "en") end
	end
	for k, v in pairs(extra or {}) do x[k] = v end
	local snap = view.snapshot(input(x))
	local tab = tabByKey(snap, "speed")
	local tree = ui.tabContent(mockBuiltin(), snap, tab, {}, { tab = "speed", open = { expected = true } })
	return tab, tree
end

-- D-20261126-04: trips within a town earn no bonus, so the speed tab shows
-- between towns only, and says so once in grey where the in-town column was
T.test("speed tab, between towns only: no in-town word, the grey line once, one chart, no town table", function()
	local want = { ja = "速達性のボーナスは、市外の移動だけに付きます。", en = "The trip speed bonus goes only to trips between towns." }
	for _, lang in ipairs({ "ja", "en" }) do
		local tab, tree = speedTabAll(lang)
		-- the background (why, aom-text's S-B2) may tell why a town's own
		-- trips are left out ("within a town speed makes ..."): the rules and
		-- values are what must not offer an in-town figure
		local kept, why = {}, {}
		for _, blk in ipairs(tab.blocks) do
			if blk.kind == "why" then why[blk.text] = true else kept[#kept + 1] = blk end
		end
		local drawnWords = {}
		for _, w in ipairs(allStrings(tree)) do
			if not why[w] then drawnWords[#drawnWords + 1] = w end
		end
		local words = table.concat(allStrings(kept), "\n") .. "\n" .. table.concat(drawnWords, "\n")
		for _, w in ipairs({ "市内", "In town", "in town", "in/out", "Ratio out" }) do
			T.eq(words:find(w, 1, true), nil, lang .. ": " .. w)
		end
		-- the grey line: one block, once in the drawn tab, grey
		local notes = {}
		for i, b in ipairs(tab.blocks) do
			if b.text == want[lang] then notes[#notes + 1] = { i = i, b = b } end
		end
		T.eq(#notes, 1, lang .. ": one grey line")
		T.eq(notes[1].b.kind, "note"); T.eq(notes[1].b.grey, true)
		T.eq(tab.blocks[notes[1].i - 1].kind, "sub", lang .. ": right under the expected speed heading")
		local drawn = 0
		eachWidget(tree, function(t)
			if t.w == "TextView" and t.text == want[lang] then
				drawn = drawn + 1
				T.eq(classesOf(t)[1], "aom-small-grey", lang .. ": grey class")
			end
		end)
		T.eq(drawn, 1, lang .. ": drawn once")
		-- one chart, between towns
		local charts = 0
		for _, b in ipairs(tab.blocks) do
			if b.kind == "speedchart" then
				charts = charts + 1
				T.eq(#b.charts, 1); T.eq(b.charts[1].key, "intercity")
			end
		end
		T.eq(charts, 1)
		local boxes = 0
		eachWidget(tree, function(t) if t.w == "Component" and t.meta and t.meta.class == "aom-ch-box" then boxes = boxes + 1 end end)
		T.eq(boxes, 1, lang .. ": one chart drawn")
		-- the towns are on the growth tab (D-20261225-04)
		T.eq(words:find("Aberg", 1, true), nil, lang)
	end
	-- the grey: base's NeutralLight #b3b3b3, the small text's size and wrap
	local css = windowCss()
	local g, small = css["Window!aom-window TextView!aom-small-grey"], css["Window!aom-window TextView!aom-small"]
	T.truthy(g, "a rule of its own")
	for i, v in ipairs({ 0xb3 / 255, 0xb3 / 255, 0xb3 / 255, 1.0 }) do T.near(g.color[i], v, 1e-6) end
	T.eq(g.size[1], small.size[1]); T.eq(g.textAutoWrap, true)
	T.eq(table.concat(g.margin, ","), table.concat(small.margin, ","))
end)

T.test("speed tab, between towns only: the grey line also over the open table; none while the feature is off", function()
	-- no chart (no region's own table): the table open, the grey line still there once
	local same = setmetatable({ expectedTable = function()
		local l = psxModel.expectedTable("europe")
		for _, e in ipairs(l) do e.region = "elsewhere" end
		return l
	end }, { __index = psxModel })
	local tab = speedTabAll("ja", { models = { speed = same }, era = { region = "japan" } })
	local n, chart = 0, false
	for _, b in ipairs(tab.blocks) do
		if b.kind == "note" and b.grey then n = n + 1 end
		if b.kind == "speedchart" then chart = true end
	end
	T.eq(chart, false); T.eq(n, 1)
	T.eq(expectedTab({ models = { speed = same }, era = { region = "japan" } }).fold, nil, "the table open")
	-- passenger_speed_xp off: no values, no grey line (in either language)
	local off = function(id) if id == "passenger_speed_xp" then return false end return true end
	for _, lang in ipairs({ "ja", "en" }) do
		local t, tree = speedTabAll(lang, { isOn = off })
		for _, b in ipairs(t.blocks) do T.truthy(not (b.kind == "note" and b.grey), lang .. ": no grey line while off") end
		local words = table.concat(allStrings(tree), "\n")
		T.eq(words:find("速達性の上乗せは付きません", 1, true), nil)
		T.eq(words:find("earn no trip speed bonus", 1, true), nil)
	end
end)

T.test("speed chart: every legend swatch box starts with its own fill child (28 x 12)", function()
	local blk = speedChartBlock({ year = 1985 })
	local b = mockBuiltin()
	local widgets = ui.speedChart(b, blk)
	local swatches, boxes = {}, {}
	for _, wdg in ipairs(widgets) do
		eachWidget(wdg, function(t)
			if t.w == "Component" and t.meta and t.meta.class == "aom-ch-swatch" then swatches[#swatches + 1] = t end
			if t.w == "Component" and t.meta and t.meta.class == "aom-ch-box" then boxes[#boxes + 1] = t end
		end)
	end
	T.truthy(#swatches >= 3)
	for _, sw in ipairs(swatches) do
		local first = sw.layout.children[1]
		T.eq(first.h, 0); T.eq(first.v, 0); T.eq(first.item.meta.class, "aom-ch-swatch-fill")
	end
	T.eq(#boxes, 1)
	for _, bx in ipairs(boxes) do T.eq(bx.layout.children[1].item.meta.class, "aom-ch-box-fill", "the chart") end
	local css = windowCss()["Window!aom-window !aom-ch-swatch-fill"]
	T.eq(table.concat(css.size, "x"), ui.CHART.swatchW .. "x" .. ui.CHART.swatchH)
	T.eq(table.concat(css.maxSize, "x"), "28x12")
end)

------------------------------------------------------------------------
-- the UI review of the game screens (05, 2026-11-17: A1-A4, B5-B10, 13,
-- 14, 16, 19-22)
------------------------------------------------------------------------

local function allSnap(extra)
	local i = { isOn = function() return true end, year = 1975, models = { speed = psxModel },
		era = { region = "europe", setting = "auto", recordedYear = 1900 }, featureName = function(id) return T.feature(id).name end }
	for k, v in pairs(extra or {}) do i[k] = v end
	return view.snapshot(input(i))
end

local function pageOf(snap, sel)
	return winScroll(winOf(mockBuiltin(), snap, sel, {})).content.layout.children
end

T.test("review A1: a group's rule rows in one box, a 1 px line between rows; a title or another block ends the box", function()
	local snap = allSnap()
	local page = pageOf(snap, { tab = "speed" })
	local boxes = {}
	for _, c in ipairs(page) do if classesOf(c)[1] == "aom-rule-box" then boxes[#boxes + 1] = c end end
	-- three groups under their headings (trip speed and growth, the
	-- expected speed, the express fares): a box each
	T.eq(#boxes, 3, "the speed tab's three groups")
	local rows, seps = 0, 0
	for _, bx in ipairs(boxes) do
		for i, k in ipairs(bx.layout.children) do
			if classesOf(k)[1] == "aom-rule-sep" then seps = seps + 1; T.truthy(i % 2 == 0, "a line between two rows") else rows = rows + 1 end
		end
	end
	local sp = tabByKey(snap, "speed")
	T.eq(rows, #ruleRows(sp, "passenger_speed_xp") + #ruleRows(sp, "express_fare")); T.eq(seps, rows - #boxes)
	-- growth: one box per group
	local gp = pageOf(snap, { tab = "growth" })
	local n = 0
	for _, c in ipairs(gp) do if classesOf(c)[1] == "aom-rule-box" then n = n + 1 end end
	T.eq(n, 4)
	local css = windowCss()
	local box, sep = css["Window!aom-window !aom-rule-box"], css["Window!aom-window !aom-rule-sep"]
	T.truthy(box.backgroundImage1 and box.borderImage, "base's card ground and frame")
	T.eq(sep.maxSize[2], 1); T.truthy(sep.backgroundColor)
	T.eq(css["Window!aom-window TextView!aom-rule-cond"].margin[1], 6, "6 above and below a row")
end)

T.test("review A2/A4/B7/B10/13/14/16/21: margins, the 1 : 2 table, stripes, on/off column, footer ground, hint box, numbers right", function()
	local css = windowCss()
	local W = css["Window!aom-window TextView!aom-text"].size[1]
	T.eq(css["Window!aom-window TextView!aom-subtitle"].margin[1], 12, "A2")
	T.eq(css["Window!aom-window TextView!aom-subtitle"].color[3], 1.0, "the light blue kept (D-20261117-18)")
	-- A4: two columns of words 1 : 2 of the text width
	local t3, t23 = css["Window!aom-window TextView!aom-wcell-third"], css["Window!aom-window TextView!aom-wcell-twothirds"]
	T.eq(t3.size[1] + t23.size[1] + 8, W)
	T.truthy(math.abs(t23.size[1] - 2 * t3.size[1]) <= 2)
	local snap = allSnap()
	local et = pageOf(snap, { tab = "era" })
	local regionsRow
	for _, c in ipairs(et) do
		if c.w == "Component" and (classesOf(c)[1] == "aom-stripe-odd") and not regionsRow then regionsRow = c end
	end
	-- B7: the regions rows striped, alternating
	local function stripes(page)
		local out = {}
		for _, c in ipairs(page) do
			local k = classesOf(c)[1]
			if k == "aom-stripe-odd" or k == "aom-stripe-even" then out[#out + 1] = k end
		end
		return out
	end
	local es = stripes(et)
	T.truthy(#es >= 5)
	T.eq(es[1], "aom-stripe-odd"); T.eq(es[2], "aom-stripe-even")
	local found3 = false
	eachWidget(et, function(x) if x.w == "TextView" and classesOf(x)[1] == "aom-wcell-twothirds" then found3 = true end end)
	T.truthy(found3, "the regions table in 1 : 2")
	T.truthy(css["Window!aom-window !aom-stripe-odd"].backgroundColor and css["Window!aom-window !aom-stripe-even"].backgroundColor)
	-- B10: name + its margin + on / off fill the width, on / off at the right
	local fname, on, off = css["Window!aom-window TextView!aom-feature-name"], css["Window!aom-window TextView!aom-on"], css["Window!aom-window TextView!aom-off"]
	T.eq(fname.size[1] + fname.margin[2] + on.maxSize[1], W)
	T.eq(on.textAlignment[1], 1); T.eq(off.textAlignment[1], 1); T.eq(on.minSize[1], on.maxSize[1])
	-- 13: the footer on the window's ground
	local foot = css["Window!aom-window !aom-footer"]
	T.truthy(foot.backgroundColor, "a plain fill (backgroundColor1 only tints a picture)")
	T.eq(foot.minSize[2], foot.maxSize[2], "one fixed height")
	-- 14: a hint in a blue box with base's info icon
	local hp = pageOf(snap, { tab = "economy" })
	local hb
	for _, c in ipairs(hp) do if classesOf(c)[1] == "aom-hint-box" then hb = c break end end
	T.truthy(hb, "a hint box")
	T.eq(hb.layout.children[1].w, "ImageView"); T.eq(classesOf(hb.layout.children[1])[1], "aom-hint-icon")
	T.eq(classesOf(hb.layout.children[2])[1], "aom-hint")
	T.eq(css["Window!aom-window ImageView!aom-hint-icon"].backgroundImage1.fileName, "::/gui/entity_window/design/symbol_info.tga")
	local hint = css["Window!aom-window TextView!aom-hint"]
	local hbox = css["Window!aom-window !aom-hint-box"]
	T.eq(hint.size[1] + hint.margin[4] + 24 + hbox.padding[2] + hbox.padding[4] + 2, W)
	-- 16: "—" for a missing value (the town table), numbers centred, clear
	-- of the next column, words not (27)
	local g = view.snapshot(input({ isOn = function() return true end, towns = { { id = 1, name = "A", level = 12, ratings = { noise = 0.3 } }, { id = 2, name = "B" } } }))
	local seen = {}
	for _, c in ipairs(pageOf(g, { tab = "growth" })) do
		eachWidget(c, function(x) if x.w == "TextView" and classesOf(x)[1] == "aom-tv-level" then seen[#seen + 1] = x.text end end)
	end
	T.eq(table.concat(seen, ","), "レベル,12,—")
	for k, at in pairs({ town = 0, level = 0.5, speed = 0.5, cargo = 0.5, exp = 0.5 }) do
		T.eq(css["Window!aom-window TextView!aom-tv-" .. k].textAlignment[1], at, k)
	end
	-- B9 / 30: the y labels in a box labelGap short of the plot, right aligned
	local yl = css["Window!aom-window TextView!aom-ch-ylabel"]
	T.eq(yl.size[1], ui.CHART.labelW - ui.CHART.labelGap); T.eq(yl.padding, nil); T.eq(yl.textAlignment[1], 1)
	-- B5: the taller scroll area takes the footer's height
	local s, st = css["Window!aom-window ScrollArea!aom-scroll"], css["Window!aom-window ScrollArea!aom-scroll-tall"]
	T.eq(st.size[2] - s.size[2], css["Window!aom-window !aom-footer"].minSize[2])
end)

T.test("large window: the speed chart (between towns) in its column, one legend under it", function()
	local blk = speedChartBlock({ year = 1985 })
	local ws = ui.speedChart(mockBuiltin(), blk)
	-- first a row of the chart's column: its title, box and note
	local first = ws[1]
	T.eq(first.w, "BoxLayout"); T.eq(#first.children, 1)
	for i, col in ipairs(first.children) do
		T.eq(classesOf(col)[1], "aom-ch-col")
		local kids = col.layout.children
		T.eq(classesOf(kids[1])[1], "aom-ch-title"); T.eq(classesOf(kids[2])[1], "aom-ch-box")
		T.eq(kids[1].text, blk.charts[i].title)
	end
	-- then the legend rows, once
	local legends = 0
	for i = 2, #ws do if ws[i].w == "BoxLayout" then legends = legends + 1 end end
	T.truthy(legends >= 1 and legends <= 2, "one legend (one or two rows)")
	local css = windowCss()
	T.eq(css["Window!aom-window !aom-ch-col"].maxSize[1], ui.CHART.W)
	T.truthy(2 * ui.CHART.W + ui.CHART.gap <= css["Window!aom-window TextView!aom-text"].size[1], "both fit the text width")
	T.eq(ui.CHART.plotW % 14, 0, "a whole number of pixels per decade")
end)

------------------------------------------------------------------------
-- the economy tab's rules in the reader's order (D-20261225-12)
------------------------------------------------------------------------

-- a tab's rule groups as drawn: { { title, open, rows = { rule block } } }
local function ruleGroups(tab)
	local out = {}
	for _, b in ipairs(tab.blocks) do
		if b.kind == "more" and b.title then out[#out + 1] = { title = b.title, open = b.open, key = b.key, rows = {} } end
		if b.kind == "rule" then
			local g = out[#out]
			T.eq(b.under, g.key, "a row under its own group's fold: " .. b.cond)
			g.rows[#g.rows + 1] = b
		end
	end
	return out
end

local function groupOutline(groups)
	local out = {}
	for _, g in ipairs(groups) do
		local rows = {}
		for _, r in ipairs(g.rows) do rows[#rows + 1] = r.cond end
		out[#out + 1] = "#" .. g.title .. ": " .. table.concat(rows, " / ")
	end
	return table.concat(out, "\n")
end

T.test("economy rules: five groups in the reader's order, eighteen rows, the costs and the fares open at first", function()
	local groups = ruleGroups(tabByKey(allSnap(), "economy"))
	T.eq(groupOutline(groups), table.concat({
		"#費用: 車両1台ごとの乗務員の固定費 / 客車と動力分散方式の車両 / 線路と道路の建設",
		"#運賃: 会社のランクと運賃 / 旅客の運賃 / 乗り換え / 貨物の運賃 / 生鮮貨物",
		"#車両の経年劣化と耐用年数: 耐用年数を過ぎた車両の運行費 / 耐用年数を過ぎた車両の公害と騒音 / 列車とトラムの経年劣化 / 鉄道の車両と、トラムの動力のない車両の耐用年数 / 船・飛行機・バスとトラックの耐用年数",
		"#物価: 物価指数 / 銀行の融資 / ゲームプレイ設定の「インフレ」",
		"#船と港: 船の運行費 / 漁場",
	}, "\n"))
	local open = {}
	for i, g in ipairs(groups) do open[i] = tostring(g.open) end
	T.eq(table.concat(open, " "), "true true false false false")
	-- the hints: the line balance, the crew cost, the ageing
	local hints = blocks(tabByKey(allSnap(), "economy"), "hint")
	T.eq(#hints, 3)
	T.truthy(hints[1].text:find("「統計」タブ", 1, true)); T.truthy(hints[2].text:find("使わない車両は売りましょう", 1, true))
	T.truthy(hints[3].text:find("耐用年数を過ぎた車両の運行費は", 1, true))
end)

T.test("economy rules: every row's numbers filled, from the settings' labels and the tables, in ja, en and another language", function()
	local ids = { "price_index", "rank_fare_off", "city_flat_fare", "cargo_base_fare", "cargo_freshness", "vehicle_aging", "vehicle_lifespans" }
	-- the setting's label at its default, as the game shows it
	local function label(lang)
		return function(id, key)
			for _, p in ipairs(T.feature(id).params) do
				if p.key == key then return p.values[p.default][lang] or p.values[p.default].en end
			end
		end
	end
	local on = {}
	for _, id in ipairs(ids) do on[id] = true end
	-- the rows with a number of their own
	local want = {
		ja = { ["車両1台ごとの乗務員の固定費"] = "^年[%d,]+", ["客車と動力分散方式の車両"] = "の60%%は", ["旅客の運賃"] = "（500 ?m）", ["貨物の運賃"] = "（0%.5 ?km ?分）",
			["生鮮貨物"] = "（最大×1%.3）", ["耐用年数を過ぎた車両の運行費"] = "3%%ずつ増えます（10年で1%.3倍、20年で1%.6倍）",
			["耐用年数を過ぎた車両の公害と騒音"] = "公害は10年で2倍、騒音は5年で1%.25倍", ["鉄道の車両と、トラムの動力のない車両の耐用年数"] = "^最低35 ?年です$", ["銀行の融資"] = "およそ50%%" },
		en = { ["Each vehicle's crew cost"] = "^[%d,]+ a year", ["Passenger wagons and multiple units"] = "^60%% of", ["Passenger fares"] = "%(500 m%)", ["Cargo fares"] = "worth 0%.5 km of distance",
			["Perishable cargo"] = "%(up to x1%.3%)", ["Lifespan of rail vehicles and unpowered tram cars"] = "^At least 35 years$", ["Bank loans"] = "about 50%%" },
	}
	for _, lang in ipairs({ "ja", "en", "de" }) do
		local snap = allSnap({ lang = lang, isOn = function(id) return on[id] end, optionLabel = label(lang), tr = function(id, key, fb) return tr(id, key, fb, lang) end })
		local rows = blocks(tabByKey(snap, "economy"), "rule")
		T.eq(#rows, 16, lang)
		local seen = 0
		for _, r in ipairs(rows) do
			T.eq(r.text:find("[{}?]"), nil, lang .. ": " .. r.text)
			local w = want[lang] and want[lang][r.cond]
			if w then seen = seen + 1; T.truthy(r.res:find(w), lang .. ": " .. r.res) end
		end
		local n = 0
		for _ in pairs(want[lang] or {}) do n = n + 1 end
		T.eq(seen, n, lang .. ": every row with a number was there")
	end
end)

T.test("economy rules: a feature out of the mod takes only its own rows; switched off, its rows stay and the list tells its state", function()
	local all = groupOutline(ruleGroups(tabByKey(allSnap(), "economy")))
	-- feature -> the rows that are its own
	local own = {
		price_index = { "車両1台ごとの乗務員の固定費", "客車と動力分散方式の車両", "線路と道路の建設", "物価指数", "銀行の融資", "ゲームプレイ設定の「インフレ」" },
		rank_fare_off = { "会社のランクと運賃" },
		city_flat_fare = { "旅客の運賃", "乗り換え" },
		cargo_base_fare = { "貨物の運賃" },
		cargo_freshness = { "生鮮貨物" },
		vehicle_aging = { "耐用年数を過ぎた車両の運行費", "耐用年数を過ぎた車両の公害と騒音", "列車とトラムの経年劣化" },
		vehicle_lifespans = { "鉄道の車両と、トラムの動力のない車両の耐用年数", "船・飛行機・バスとトラックの耐用年数" },
		ship_rework = { "船の運行費", "漁場" },
	}
	local function conds(tab)
		local t = {}
		for _, r in ipairs(blocks(tab, "rule")) do t[#t + 1] = r.cond end
		return t
	end
	local full = conds(tabByKey(allSnap(), "economy"))
	local total = 0
	for id, mine in pairs(own) do
		total = total + #mine
		local is = {}
		for _, c in ipairs(mine) do is[c] = true end
		local left = {}
		for _, c in ipairs(full) do if not is[c] then left[#left + 1] = c end end
		local gone = tabByKey(allSnap({ isOn = function(x) if x == id then return nil end return true end }), "economy")
		T.eq(table.concat(conds(gone), "|"), table.concat(left, "|"), id .. " not in the mod")
		for _, g in ipairs(ruleGroups(gone)) do T.truthy(#g.rows > 0, id .. ": no empty group: " .. g.title) end
		local off = tabByKey(allSnap({ isOn = function(x) return x ~= id end }), "economy")
		T.eq(groupOutline(ruleGroups(off)), all, id .. " off: the rows stay")
		local st
		for _, b in ipairs(blocks(off, "feature")) do if b.id == id then st = b.state end end
		T.eq(st, "オフ", id)
	end
	T.eq(total, #full, "every row belongs to one feature")
end)

T.test("review A3: the economy background shows tabs.BG_SHOWN paragraphs, the rest under base's fold; the number is one setting", function()
	local snap = allSnap()
	local eco = tabByKey(snap, "economy")
	local whys, more, under = 0, nil, 0
	for _, b in ipairs(eco.blocks) do
		if b.kind == "why" then whys = whys + 1; if b.under then under = under + 1 end end
		if b.kind == "more" and b.key == "bg_economy" then more = b end
	end
	T.eq(tabs.BG_SHOWN.economy, 3)
	T.truthy(more, "the fold")
	T.eq(whys - under, 3, "three shown"); T.eq(more.more, "あと " .. under .. " 段落")
	T.eq(more.moreTip, "さらに表示")
	-- drawn: folded, three why paragraphs; open, all
	local function whyCount(sel, fresh)
		local n = 0
		for _, c in ipairs(pageOf(fresh and allSnap() or snap, sel)) do if classesOf(c)[1] == "aom-why" then n = n + 1 end end
		return n
	end
	T.eq(whyCount({ tab = "economy" }), 3)
	T.eq(whyCount({ tab = "economy", open = { bg_economy = true } }), whys)
	-- a fold of base's arrow (collapse_down / up)
	local btn
	for _, c in ipairs(pageOf(snap, { tab = "economy" })) do if c.w == "Button" and classesOf(c)[1] == "aom-more" then btn = btn or c end end
	T.eq(btn.content.layout.children[1].path, ui.ARROW_DOWN)
	-- the number changes in one place
	local saved = tabs.BG_SHOWN.economy
	tabs.BG_SHOWN.economy = 2
	local ok, err = pcall(function() T.eq(whyCount({ tab = "economy" }, true), 2, "two") end)
	tabs.BG_SHOWN.economy = nil
	local ok2, err2 = pcall(function() T.eq(whyCount({ tab = "economy" }, true), whys, "nil: all") end)
	tabs.BG_SHOWN.economy = saved
	T.truthy(ok, tostring(err)); T.truthy(ok2, tostring(err2))
	-- the speed tab (no setting) shows all
	for _, b in ipairs(tabByKey(snap, "speed").blocks) do T.eq(b.under, nil) end
end)

T.test("review 22: pollution and economy rule groups fold one by one, the first open; a click turns a default; the test event opens by key", function()
	local snap = allSnap()
	for _, key in ipairs({ "pollution", "economy" }) do
		local tab = tabByKey(snap, key)
		local folds = {}
		for _, b in ipairs(tab.blocks) do if b.kind == "more" and b.title then folds[#folds + 1] = b end end
		T.truthy(#folds >= 4, key)
		-- the first tabs.GROUP_OPEN (2) open in the large window
		T.eq(tabs.GROUP_OPEN, 2)
		T.eq(folds[1].open, true, key .. ": the first group open"); T.eq(folds[2].open, true); T.eq(folds[3].open, false)
		T.eq(folds[1].key, view.groupKey(key, 1))
		-- in the rules part (the background's own small headings may share a word, e.g. 運賃)
		local inRules = false
		for _, b in ipairs(tab.blocks) do
			if b.kind == "h" then inRules = b.text == "この MOD での決まり" end
			if inRules then T.truthy(b.kind ~= "sub" or b.text ~= folds[2].title, "no plain title for a folded group") end
		end
	end
	T.eq(tabByKey(snap, "pollution").blocks[1].kind, "h")
	local first = nil
	for _, b in ipairs(tabByKey(snap, "pollution").blocks) do if b.kind == "more" and b.title then first = first or b.title end end
	T.eq(first, "公害の評価")
	-- drawn: the first group's rows only
	local function count(sel)
		local rows = 0
		eachWidget(winScroll(winOf(mockBuiltin(), snap, sel, {})), function(c)
			if c.w == "TextView" and classesOf(c)[1] == "aom-rule-cond" then rows = rows + 1 end
		end)
		return rows
	end
	-- groups 1 and 2 open at first; group 2 closed: group 1's rows only
	local g2closed = { [view.groupKey("pollution", 2)] = false }
	local firstOnly = count({ tab = "pollution", open = g2closed })
	T.eq(firstOnly, #ruleRows(tabByKey(snap, "pollution"), "exposure_pollution_rating"))
	local both = count({ tab = "pollution" })
	T.truthy(both > firstOnly, "group 2 open by default")
	-- the first group closed by the player (false kept, not nil)
	T.eq(count({ tab = "pollution", open = { [view.groupKey("pollution", 1)] = false, [view.groupKey("pollution", 2)] = false } }), 0)
	-- a click hands the shown state, the window turns it over
	local w = game(1985, { T.feature("exposure_pollution_rating") })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.R.fire(view.EV_SHOW, { tab = "pollution", open = { view.groupKey("pollution", 1) } })
	T.eq(t.state().sel.open[view.groupKey("pollution", 1)], true, "the test event opens by key (a list)")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	local btn
	eachWidget(win.content, function(c) if c.w == "Button" and classesOf(c)[1] == "aom-group-toggle" then btn = btn or c end end)
	T.truthy(btn, "a group fold")
	btn.onClick()
	T.eq(t.state().sel.open[view.groupKey("pollution", 1)], false, "open by default, closed by the click")
	t.reset()
end)

T.test("review 19: economy's values are name | value rows", function()
	local snap = allSnap({ inflation = require("hummer_age_of_mobility::/core/price_index.lua").rates(3) })
	local vb
	for _, b in ipairs(tabByKey(snap, "economy").blocks) do if b.kind == "values" then vb = b end end
	local m = {}
	for _, r in ipairs(vb.rows) do m[r[1]] = r[2] end
	T.truthy(m["バニラの設定「インフレ」"]:find("普通", 1, true))
	T.eq(#vb.rows, 1, "the setting alone: prices and wages are the graph's, vehicle ageing's figures are gone (D-20261225-04)")
	for _, b in ipairs(tabByKey(snap, "economy").blocks) do T.truthy(b.kind ~= "p" or not b.text:find("耐用年数", 1, true), "no sentence rows left") end
	T.eq(windowCss()["Window!aom-window TextView!aom-value"].textAlignment[1], 1, "values on the right")
end)

-- 0c's wording (aom_window_text_proposals_20261117.md), word for word
T.test("0c's texts: perishable cargo in words without the seconds, a rule row's tooltip, percentages for the upgrades and ageing, the economy background's order", function()
	local snap = view.snapshot(input({ isOn = function() return true end, featureName = function(id) return T.feature(id).name end }))
	local g = tabByKey(snap, "growth")
	-- the cargo itself first (read from the game), the threshold's seconds
	-- nowhere: they change nothing the player does (D-20261225-12)
	T.eq(ruleRows(g, "cargo_freshness")[1].cond, "生鮮貨物（期限の短い貨物）")
	T.eq(tabText(g):find("1286", 1, true), nil)
	for k, v in pairs(f.strings) do
		if k:find("^tab_") then T.eq(v.ja:find("1286", 1, true), nil, k); T.eq(v.en:find("1286", 1, true), nil, k) end
	end
	-- a row's tooltip (tabs.lua row: cond.tip), which no row has now, on a
	-- stand-in: asked for, in the strings and drawn on the condition
	local stand
	for _, t in ipairs(tabs.TABS) do if t.key == "growth" then stand = t.groups[1].rows[1] end end
	stand.tip = { ja = "作り物のツールチップ", en = "A stand-in tooltip" }
	local okTip, errTip = pcall(function()
		T.eq(tabs.strings().tab_growth_r1_tip, stand.tip)
		local tree = winOf(mockBuiltin(), view.snapshot(input()), { tab = "growth", open = {} }, {})
		local tipped
		eachWidget(tree, function(t) if t.w == "TextView" and t.meta and t.meta.tooltip == "作り物のツールチップ" then tipped = t end end)
		T.truthy(tipped and tipped.text == "町の権限と成長")
	end)
	stand.tip = nil
	if not okTip then error(errTip, 0) end
	-- the upgrades and ageing in percent (the experience multipliers stay x)
	local pol = ruleText(tabByKey(snap, "pollution"), "industry_upgrades")
	-- (the boost's levels are a table from its STEPS now: the storage still a row)
	for _, w in ipairs({ "50%・100%・150%増えます" }) do T.truthy(pol:find(w, 1, true), w) end
	T.eq(pol:find("×1.15", 1, true), nil); T.eq(pol:find("×2.5", 1, true), nil)
	local eco = tabByKey(snap, "economy")
	local ag = ruleRows(eco, "vehicle_aging")
	T.eq(ag[1].cond, "耐用年数を過ぎた車両の運行費")
	T.eq(ag[2].cond, "耐用年数を過ぎた車両の公害と騒音")
	-- the years and the maximum are the settings' (N5: no fixed 10 years, +50%)
	T.eq(ag[2].res:find("約10年", 1, true), nil); T.eq(ag[2].res:find("+50%", 1, true), nil)
	-- the economy background: E-B7, E-B1, E-B2 shown, then the rest folded in 0c's order
	local why = blocks(eco, "why")
	-- E-B8 (the ship rework, 2026-11-24) the last; the express fares' two
	-- went to the speed tab (D-20261126-18), E-B5 with the subsidy
	-- (D-20261126-21); E-B9 (the cargo base charge, D-20261216-05) under
	-- the fares heading after E-B3
	T.eq(#why, 7)
	T.eq(why[1].text, tabs.BACKGROUNDS.TEXTS["E-B7"].ja)
	T.eq(why[2].text, tabs.BACKGROUNDS.TEXTS["E-B1"].ja); T.eq(why[3].text, tabs.BACKGROUNDS.TEXTS["E-B2"].ja)
	T.eq(why[1].under, nil); T.eq(why[2].under, nil); T.eq(why[3].under, nil)
	-- the old vanilla paragraphs on building costs and rank fares are folded into E-B7
	for _, w in ipairs(why) do
		T.eq(w.text:find("年代とともに上がるのは建物", 1, true), nil)
		T.eq(w.text:find("ランクが上がると運賃が下がり", 1, true), nil)
	end
	T.eq(why[4].text, tabs.BACKGROUNDS.TEXTS["E-B3"].ja); T.eq(why[4].under, "bg_economy")
	for _, w in ipairs(why) do T.eq(w.text:find("速さは関係ありません", 1, true), nil, "no express fare paragraph in economy") end
	T.eq(why[5].text, tabs.BACKGROUNDS.TEXTS["E-B9"].ja); T.eq(why[5].under, "bg_economy")
	T.eq(why[6].text, tabs.BACKGROUNDS.TEXTS["E-B4"].ja); T.eq(why[7].text, tabs.BACKGROUNDS.TEXTS["E-B8"].ja)
	T.eq(tabs.BACKGROUNDS.TEXTS["E-B5"], nil)
end)

T.test("review fixes: hints without a bullet, the info icon's picture, the unit label's room, long values left", function()
	local snap = allSnap()
	for _, tab in ipairs(snap.tabs) do
		for _, b in ipairs(tab.blocks or {}) do
			if b.kind == "hint" then T.truthy(b.text:sub(1, #"・") ~= "・", tab.key .. ": no bullet beside the icon") end
		end
	end
	local hb
	for _, c in ipairs(pageOf(snap, { tab = "economy" })) do if classesOf(c)[1] == "aom-hint-box" then hb = hb or c end end
	T.eq(hb.layout.children[1].path, "::/gui/entity_window/design/symbol_info_outline.tga")
	-- the unit keeps the labels' old room; the km/h numbers 4 further left
	local css = windowCss()
	T.eq(css["Window!aom-window TextView!aom-ch-unit"].padding[2], 4)
	local blk = speedChartBlock({ year = 1985 })
	local unit
	for _, pc in ipairs(ui.chartPieces(blk, blk.charts[1])) do if pc.text == "km/h" then unit = pc end end
	T.eq(unit.class, "aom-ch-unit")
	-- a sentence value left aligned, a short one right
	-- (the switch sentence that was the long value is gone, N9: a long
	-- value of its own stands in)
	local moving = view.snapshot(input({ era = { region = "japan", setting = "japan", recordedYear = 1900 }, year = 1952 }))
	local mrows = blocks(tabByKey(moving, "era"), "values")[1].rows
	mrows[#mrows + 1] = { "x", "欧州から日本へ：期待速度はすでに日本の値。公害の評価は1950年から5年かけて移ります。" }
	local page = pageOf(moving, { tab = "era" })
	local classes = {}
	eachWidget(page, function(t) if t.w == "TextView" then local k = classesOf(t)[1]; if k == "aom-value" or k == "aom-value-long" then classes[#classes + 1] = k end end end)
	T.eq(table.concat(classes, ","), "aom-value,aom-value,aom-value-long", "region, decided, a sentence")
	T.eq(css["Window!aom-window TextView!aom-value-long"].textAlignment, nil)
end)

------------------------------------------------------------------------
-- the second look at the game screens (05, 2026-11-17: 25-30)
------------------------------------------------------------------------

T.test("review 25: every tab's page one fixed size; the welcome's footer inside it under a shorter scroll area", function()
	local css = windowCss()
	local s, st, foot = css["Window!aom-window ScrollArea!aom-scroll"], css["Window!aom-window ScrollArea!aom-scroll-tall"], css["Window!aom-window !aom-footer"]
	T.eq(s.size[2] + foot.maxSize[2], st.size[2], "the welcome's scroll area and footer fill the same page")
	T.eq(css["Window!aom-window !aom-tab-item"], nil, "the tab items hold nothing: no size")
	T.truthy(foot.maxSize[2] >= 76, "room for the row as the game drew it (about 76)")
	local snap = allSnap()
	for _, key in ipairs({ "intro", "speed", "era" }) do
		local tree = winOf(mockBuiltin(), snap, { tab = key, page = 1 }, {})
		T.truthy(hasClass(winPageBox(tree), "aom-page-box"), key .. ": the page box under the tab row")
		T.eq(#tree.content.children, 2, key .. ": the tab row and the page box, nothing else")
		for _, c in ipairs(winTabs(tree).tabs) do T.truthy(hasClass(c.item, "aom-tab-item"), key) end
	end
	local intro = winOf(mockBuiltin(), snap, { tab = "intro", page = 2 }, {})
	T.truthy(winFooter(intro), "the welcome's footer, in its page")
	T.eq(winScroll(intro).meta.class, "aom-scroll")
	T.eq(winScroll(winOf(mockBuiltin(), snap, { tab = "speed" }, {})).meta.class, "aom-scroll-tall")
end)

T.test("review 26/28/29/30: folds left aligned, shares of the text width, stripes as wide as it", function()
	local css = windowCss()
	-- 26: the arrow, the title, then a spacer, in a row that fills the button
	local snap = allSnap()
	local btn
	for _, c in ipairs(pageOf(snap, { tab = "pollution" })) do if c.w == "Button" and classesOf(c)[1] == "aom-group-toggle" then btn = btn or c end end
	local kids = btn.content.layout.children
	T.eq(kids[1].w, "ImageView"); T.eq(classesOf(kids[2])[1], "aom-group-title"); T.eq(classesOf(kids[3])[1], "aom-spacer")
	T.eq(css["Window!aom-window Button!aom-group-toggle !aom-more-row"].gravity[1], -1)
	T.eq(css["Window!aom-window Button!aom-group-toggle"].gravity[1], -1)
	local W = css["Window!aom-window TextView!aom-text"].size[1]
	-- shares of the text width: every split of up to 8 parts fits it
	for n = 1, ui.MAX_PARTS do
		local one = css["Window!aom-window TextView!aom-w1of" .. n]
		local all = css["Window!aom-window TextView!aom-w" .. n .. "of" .. n]
		T.truthy(all.size[1] + 4 <= W and all.size[1] + 4 >= W - 1, n .. " of " .. n .. ": the width")
		T.truthy(n * (one.size[1] + 4) <= W, n .. " parts fit")
	end
	local w1, w2 = css["Window!aom-window TextView!aom-w1of4"], css["Window!aom-window TextView!aom-w2of4"]
	T.truthy(w2.size[1] + 4 + 2 * (w1.size[1] + 4) <= W, "2 : 1 : 1 within the text width")
	-- 29: "decided" right aligned (short), stripes as wide as the text
	-- by display width: Japanese "decided" right, the long sentence and English stay as they were
	T.eq(ui.textWidth("ab"), 2); T.eq(ui.textWidth("あい"), 4); T.eq(ui.textWidth("éж"), 2); T.eq(ui.textWidth("한中"), 4)
	T.truthy(ui.textWidth("Automatically (from the map's name list), recorded in 2045") <= ui.LONG_VALUE, "English decided stays right")
	-- and in every translation (60 put the Dutch, Spanish, French and
	-- Portuguese ones left, under a right aligned region name: the e2e of 2026-12-24)
	for _, lang in ipairs({ "de", "es", "fr", "it", "ko", "nl", "pl", "pt_BR", "ru", "zh_CN", "zh_TW" }) do
		local t = dofile("content/translations/" .. lang .. ".lua")
		for _, key in ipairs({ "region_how_auto", "region_how_set" }) do
			local e = t["hummer_age_of_mobility_aom_window__s__" .. key]
			T.truthy(e and e.text, lang .. " " .. key)
			T.truthy(ui.textWidth((e.text:gsub("{1}", "2045"))) <= ui.LONG_VALUE, lang .. " " .. key .. " stays right")
		end
	end
	local et = pageOf(view.snapshot(input({ era = { region = "europe", setting = "auto", recordedYear = 2045 }, year = 2046 })), { tab = "era" })
	local cls = {}
	eachWidget(et, function(t) if t.w == "TextView" then local k = classesOf(t)[1]; if k == "aom-value" or k == "aom-value-long" then cls[#cls + 1] = k end end end)
	T.eq(table.concat(cls, ","), "aom-value,aom-value", "both rows right aligned")
	for _, k in ipairs({ "aom-stripe-odd", "aom-stripe-even" }) do
		local r = css["Window!aom-window !" .. k]
		T.eq(r.maxSize[1], W); T.eq(r.minSize[1], W); T.eq(r.gravity, nil, k .. ": not filling the page")
	end
	-- 30: y labels clear of the grid
	local blk = speedChartBlock({ year = 1985 })
	for _, pc in ipairs(ui.chartPieces(blk, blk.charts[1])) do
		if pc.class == "aom-ch-ylabel" then T.truthy(pc.x + pc.w <= ui.CHART.left - ui.CHART.labelGap, "8 clear of the plot") end
	end
end)

------------------------------------------------------------------------
-- the era popup in the game (05, 2026-11-17): opaque, taller, a line
-- before the button, a gold scroll handle; a test view by event
------------------------------------------------------------------------

T.test("era popup review: an opaque sepia ground, 560 for heading and scroll, a dim gold line and handle", function()
	local rules = popupCss()
	T.eq(rules["Window!aom-era-window"].backgroundColor1[4], 1.0, "the window's tint opaque")
	T.eq(rules["Window!aom-era-window"].backgroundColor1[1], 0.20)
	-- no square ground over the window's frame and round corners (design review,
	-- 2026-11-17: below the title the frame was gone)
	T.eq(rules["Window!aom-era-window !aom-era-ground"], nil)
	T.eq(rules["Window!aom-era-window Window::TitleLayout"], nil)
	-- a plain fill only on the gold line: any other could cover the frame again
	for sel, r in pairs(rules) do
		if r.backgroundColor then T.eq(sel, "Window!aom-era-window !aom-era-sep", "the only plain fill") end
	end
	local sep = rules["Window!aom-era-window !aom-era-sep"]
	T.eq(sep.maxSize[2], 1); T.eq(sep.backgroundColor[4], 0.55, "GOLD_DIM")
	T.eq(rules["Window!aom-era-window !aom-era-footer"].padding[1], 8, "8 between the line and the button")
	T.eq(rules["Window!aom-era-window ScrollBar::Handle"].backgroundColor1[4], 0.55)
	-- the waiting frame has the same parts
	local w = ui.eraPopup(mockBuiltin(), nil, {}, nil)
	T.eq(w.meta.class, "aom-era-ground"); T.eq(#popParts(w), 4)
end)

T.test("era popup review: ui starts the page at sel.from without making the parts before it", function()
	local META = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"
	local pop = view.popup(input({ era = { region = "europe" }, decade = 1950, vehicleModels = { meta = META } }))
	local function pageOf(sel)
		-- base's builtin as the game has it: every node made is counted
		local B = T.mock.builtin()
		local root = ui.eraPopup(B.b, pop, {}, sel)
		T.eq(#B.outside(root), 0, "nothing made and dropped")
		return popScroll(B.tree(root)).content.layout.children
	end
	local all = pageOf({ open = {} })
	local from3 = pageOf({ open = {}, from = 3 })
	T.eq(#from3, #all - 2)
	T.eq(classesOf(all[1])[1], "aom-era-image"); T.truthy(classesOf(from3[1])[1] ~= "aom-era-image")
	T.eq(#pageOf({ open = {}, from = 999 }), 1, "past the end: the last part")
end)

T.test("era popup review: show { decade, from, open } opens the popup there, logs the button and its tooltip, marks nothing", function()
	local w = game(1950)
	local t = w.ui()
	t.reset()
	w.tick()
	-- a decade waiting for the window, as on a decade turn
	w.state.data.f.era_and_region.pending = { decade = 1950, region = "europe" }
	w.R.render("AoM_Button")
	local lines = {}
	local oldLog = _G.log
	_G.log = { message = function(m) lines[#lines + 1] = m end }
	local ok, err = pcall(function()
		w.R.fire(view.EV_SHOW, { decade = 1950, from = 5, open = { "new", "retired" } })
	end)
	_G.log = oldLog
	T.truthy(ok, tostring(err))
	T.eq(added(w, "AoM_EraPopup"), 1)
	local st = t.state()
	T.eq(st.popupSel.from, 5); T.eq(st.popupSel.open.vehicles, true); T.eq(st.popupSel.open.ended, true)
	local line
	for _, l in ipairs(lines) do if l:find("test view: era popup 1950", 1, true) then line = l end end
	T.truthy(line, "one log line")
	-- the decade's own button text and its tooltip, read before the popup is drawn
	local pop = view.popup(input({ era = { region = "europe", recordedYear = 1900 }, decade = 1950,
		vehicleModels = { meta = require "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua" } }))
	T.truthy(line:find("button \"" .. pop.button .. "\"", 1, true), line)
	T.truthy(line:find("tooltip \"" .. tostring(pop.buttonTip or "none") .. "\"", 1, true), line)
	T.eq(line:find("button \"?\"", 1, true), nil)
	-- no "shown" to the GUI script, no "seen" on close
	local before = #w.sent
	t.closePopup()
	w.R.runJoins()
	for i = before + 1, #w.sent do T.truthy(w.sent[i].name ~= view.EV_SEEN, "nothing marked seen") end
	-- the decade still opens by itself afterwards
	T.eq(w.frame()[view.EV_SHOW], 1, "the GUI script still shows the waiting decade")
	-- a plain decade SHOW (no from / open) is not a test view
	T.eq(pcall(w.R.fire, view.EV_SHOW, { decade = 1950 }), true)
end)

T.test("era popup review: the real decade SHOW over a test view ends it: from its first part, marked seen on close", function()
	local w = game(1950)
	local t = w.ui()
	t.reset()
	w.tick()
	w.state.data.f.era_and_region.pending = { decade = 1950, region = "europe" }
	w.R.render("AoM_Button")
	local oldLog = _G.log
	_G.log = { message = function() end }
	w.R.fire(view.EV_SHOW, { decade = 1950, from = 5 })
	_G.log = oldLog
	T.eq(t.state().popupSel.from, 5)
	-- the GUI script still shows the waiting decade: the real SHOW
	w.frame()
	T.eq(t.state().popupSel.from, nil, "from its first part again")
	local before = #w.sent
	t.closePopup()
	w.R.runJoins()
	local marked = false
	for i = before + 1, #w.sent do if w.sent[i].name == view.EV_SEEN then marked = true end end
	T.truthy(marked, "shown for real: marked seen on close")
end)

------------------------------------------------------------------------
-- UI Overhaul's window minimize (ui_overhaul_1, gui/minimize.lua), faked
-- after its code: a window with closable = true, a title and no header of
-- its own gets UioWindowHeader as its header (the title row with the
-- minimize button), the class uio-minimizable added to its own, and its
-- content one level deeper: BoxLayout > Component (the id it hides while
-- folded) > BoxLayout (vertical) > the content. Windows with closable off,
-- a no-close-button / popover / dialog class or a header stay as they are.
------------------------------------------------------------------------

local function uioEligible(p)
	if type(p) ~= "table" or p.content == nil or p.header ~= nil then return false end
	if p.closable ~= true then return false end
	local class = p.meta and p.meta.class
	if type(class) == "string" then
		for _, skipped in ipairs({ "popover", "dialog", "no-close-button", "construct-" }) do
			if class:find(skipped, 1, true) then return false end
		end
	end
	if p.compact then return false end
	return type(p.title) == "string" and p.title ~= ""
end

local function uioWrap(p)
	local copy = {}
	for k, v in pairs(p) do copy[k] = v end
	local id = type(p.id) == "string" and p.id ~= "" and p.id or ("title:" .. tostring(p.title))
	copy.content = { w = "BoxLayout", children = {
		{ w = "Component", meta = { class = "uio-unfolded", id = "uio.minimize." .. id },
			layout = { w = "BoxLayout", orientation = "v", children = { p.content } } },
	} }
	copy.header = { w = "BoxLayout", meta = { class = "uio-window-header" }, children = {
		{ w = "TextView", meta = { class = "uio-window-title" }, text = p.title },
		{ w = "Button", meta = { class = "uio-minimize" }, content = { w = "ImageView", path = "gui/builtin/window/icons/symbol_minimize_18.tga" } },
	} }
	copy.titleEditable = false
	copy.meta = { class = (p.meta and p.meta.class and p.meta.class ~= "" and (p.meta.class .. ", ") or "") .. "uio-minimizable" }
	return copy
end

-- the rules of the window's stylesheets in their order: { sel, props }
local function windowRules()
	local list = {}
	for _, file in ipairs({ "window.css.lua", "logo.css.lua" }) do
		local env = setmetatable({}, { __index = _G })
		env.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) list[#list + 1] = { sel = sel, props = props } end end }
			end
			return require(name)
		end
		assert(loadfile(T.root .. "/content/features/aom_window/" .. file, "t", env))()
		env.data()
	end
	return list
end

-- a selector's compound parts: { type, classes } each; R:: (a recipe)
-- parts as { recipe }; nil for what the matcher below does not know
local function parseSelector(sel)
	local parts = {}
	for word in sel:gmatch("%S+") do
		if word == ">" or word:find("#", 1, true) or word:find("::", 3, true) then return nil end
		local recipe = word:match("^R::(.+)$")
		if recipe then
			parts[#parts + 1] = { recipe = recipe }
		else
			local typ, rest = word:match("^([%w]*)(.*)$")
			local classes = {}
			for c in rest:gmatch("!([%w%-_]+)") do classes[#classes + 1] = c end
			if rest:gsub("![%w%-_]+", "") ~= "" then return nil end
			parts[#parts + 1] = { type = typ ~= "" and typ or nil, classes = classes }
		end
	end
	return parts
end

local function partMatches(part, node)
	if part.recipe then return node.recipe == part.recipe end
	if part.type and node.w ~= part.type then return false end
	local have = {}
	for _, c in ipairs(classesOf(node)) do have[c] = true end
	for _, c in ipairs(part.classes) do if not have[c] then return false end end
	return true
end

-- descendant combinators only: the last part on the node, the others on
-- its ancestors in order (chain: root first, the node last)
local function selectorMatches(parts, chain)
	if not partMatches(parts[#parts], chain[#chain]) then return false end
	local i = #parts - 1
	for j = #chain - 1, 1, -1 do
		if i < 1 then break end
		if partMatches(parts[i], chain[j]) then i = i - 1 end
	end
	return i < 1
end

-- node -> the selectors (in order, joined) that match it, for every widget
-- under root; the chain is the widget ancestry (meta and other plain
-- tables are not widgets)
local function matchedRules(root, rules)
	local out = {}
	local function walk(t, chain, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		local nextChain = chain
		if t.w then
			nextChain = {}
			for i, c in ipairs(chain) do nextChain[i] = c end
			nextChain[#nextChain + 1] = t
			local hit = {}
			for _, r in ipairs(rules) do
				if r.parts and selectorMatches(r.parts, nextChain) then hit[#hit + 1] = r.sel end
			end
			out[t] = table.concat(hit, " | ")
		end
		for k, v in pairs(t) do
			if k ~= "meta" and k ~= "type" and type(v) == "table" then walk(v, nextChain, seen) end
		end
	end
	walk(root, {}, {})
	return out
end

T.test("UI Overhaul's minimize: the AoM window is wrapped, the era popup is not; every AoM rule meets the same widgets one level deeper", function()
	local rules = windowRules()
	T.truthy(#rules > 40, "the window's stylesheets read")
	local unknown, frames = {}, 0
	for _, r in ipairs(rules) do
		for sel in r.sel:gmatch("[^,]+") do
			sel = sel:match("^%s*(.-)%s*$")
			-- the window's own content frame (its fixed size and padding):
			-- the engine's part of the Window, outside the widgets UI Overhaul
			-- moves, reached by the window's class, which it keeps (below)
			-- (the rule hint's window has one too: its width, the height its
			-- lines', so UI Overhaul's fold needs no rule of its own there)
			local frame = sel:match("Window!aom%-window[%w!%-]* Window::Content$") ~= nil
				or sel == "Window!aom-rule-hint Window::Content"
			-- the engine's parts of base's TabWidget (its indicator, the About
			-- tab's padding and the tag's colour in it, D-20261118-22): no
			-- widgets of ours, reached by descendant selectors, which UI
			-- Overhaul's one level deeper does not change
			local tabPart = sel:find("TabWidget::Indicator", 1, true) ~= nil
			local parts = not frame and not tabPart and parseSelector(sel) or nil
			if frame then frames = frames + 1 end
			-- the R::AoM_Button rules are the button's, outside the window
			if parts then r.parts = parts elseif not frame and not tabPart and not sel:find("^R::") then unknown[#unknown + 1] = sel end
			if parts then
				-- a rule of the window's own widgets: none is a bare type, which
				-- would also style UI Overhaul's wrappers and title row ("Button
				-- TextView" is the one under a type: UI Overhaul's buttons there
				-- hold an icon, no text; the bar inside base's RatingBar is
				-- under that recipe, which UI Overhaul puts none of there)
				T.truthy(#parts[#parts].classes > 0 or sel == "Window!aom-window Button TextView" or sel:find(" R::RatingBar", 1, true), "class on the last part: " .. sel)
			end
		end
		-- one selector per rule (a list would need splitting above)
		T.eq(r.sel:find(",", 1, true), nil, r.sel)
	end
	T.eq(#unknown, 0, table.concat(unknown, "; "))
	T.eq(frames, 9, "the content frame: one rule and one per font size, each also folded; the rule hint's one")
	-- folded by UI Overhaul: the frame keeps its width, not its height
	local css = windowCss()
	for _, prefix in ipairs({ "", "!font-small ", "!font-medium ", "!font-large " }) do
		local open = css[prefix .. "Window!aom-window Window::Content"]
		local folded = css[prefix .. "Window!aom-window!uio-window-folded Window::Content"]
		T.truthy(folded, prefix .. "folded rule")
		T.eq(folded.size[1], open.size[1]); T.eq(folded.minSize[1], open.minSize[1]); T.eq(folded.maxSize[1], open.maxSize[1])
		T.eq(folded.size[2], -1); T.eq(folded.minSize[2], 0); T.eq(folded.maxSize[2], -1)
	end
	-- after the fixed one, so it wins on the folded window
	local at = {}
	for i, r in ipairs(rules) do at[r.sel] = i end
	T.truthy(at["Window!aom-window!uio-window-folded Window::Content"] > at["Window!aom-window Window::Content"])
	local w = game(1900)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	for _, key in ipairs({ "intro", "speed", "pollution", "growth", "economy", "era" }) do
		t.open(key)
		w.R.render("AoM_Window", {})
		for _, fn in ipairs(w.R.mounts) do fn() end
		local win = w.R.render("AoM_Window", {})
		T.eq(win.w, "Window")
		T.eq(uioEligible(win), true, key .. ": UI Overhaul adds its minimize button")
		local before = matchedRules({ w = "Window", meta = win.meta, content = win.content }, rules)
		local wrapped = uioWrap(win)
		T.eq(wrapped.content.children[1].layout.children[1], win.content, "the same content, deeper")
		local after = matchedRules({ w = "Window", meta = wrapped.meta, content = wrapped.content, header = wrapped.header }, rules)
		local n = 0
		for node, sels in pairs(before) do
			if node.w ~= "Window" then
				n = n + 1
				T.eq(after[node], sels, key .. ": " .. tostring(node.w) .. " " .. tostring(node.meta and node.meta.class))
			end
		end
		T.truthy(n > 20, key .. ": widgets compared")
		-- the fixed sizes (scroll area, tab item) still reach theirs
		local sized = 0
		for node, sels in pairs(after) do
			if sels:find("ScrollArea!aom-scroll", 1, true) or sels:find("!aom-tab-item", 1, true) then sized = sized + 1 end
			if before[node] == nil and node.w ~= "Window" then
				T.eq(sels, "", key .. ": no AoM rule on UI Overhaul's " .. tostring(node.w) .. " " .. tostring(node.meta and node.meta.class))
			end
		end
		T.truthy(sized > 0, key .. ": the fixed sizes matched")
		-- the window keeps its own class beside UI Overhaul's
		T.truthy(hasClass(wrapped, "aom-window") and hasClass(wrapped, "uio-minimizable"))
	end
	-- the popup: no x (closable off, no-close-button), so no minimize
	t.reset()
	w.state.data.f.era_and_region.pending = { decade = 1900, region = "europe" }
	w.frame()
	local pop = popupTree(w)
	T.eq(pop.w, "Window")
	T.eq(uioEligible(pop), false)
	-- the fake follows UI Overhaul's rules: a header of its own also keeps a window out
	T.eq(uioEligible({ content = {}, closable = true, title = "x", header = {} }), false)
	T.eq(uioEligible({ content = {}, closable = true, title = "x" }), true)
end)

T.test("large window: the tab row first in the content (not the title bar's header slot); rule columns 3 : 4", function()
	-- no header slot: the engine draws it in the title bar, before the title
	local src = assert(io.open(T.root .. "/content/features/aom_window/window.script.lua")):read("*a")
	T.eq(src:find("header = ", 1, true), nil)
	local tree = winOf(mockBuiltin(), view.snapshot(input({ isOn = function() return true end })), { tab = "speed" }, {})
	T.truthy(hasClass(winHeader(tree), "aom-header")); T.truthy(isBadge(winTabs(tree).tabs[1].indicator))
	local css = windowCss()
	local cond, res = css["Window!aom-window TextView!aom-rule-cond"].size[1], css["Window!aom-window TextView!aom-rule-res"].size[1]
	T.truthy(math.abs(cond * 4 - res * 3) <= 7, cond .. " : " .. res .. " is 3 : 4")
	-- the window's padding set, not assumed
	T.eq(css["Window!aom-window Window::Content"].padding[1], 8)
end)

------------------------------------------------------------------------
-- cargo as icons and names (D-20261117-52): the levels tables from
-- industry_upgrades' STEPS, this game's perishable cargo
------------------------------------------------------------------------

local pollutionSteps = require("hummer_age_of_mobility::/features/industry_upgrades/pollution.lua").STEPS
local boostSteps = require("hummer_age_of_mobility::/features/industry_upgrades/boost.lua").STEPS

local function cargoSnap(extra)
	local i = { isOn = function() return true end, upgradeSteps = { pollution = pollutionSteps, boost = boostSteps },
		cargoInfo = function(c)
			local n = tostring(c):match("([^/]+)%.cargo$")
			return n and { name = "名:" .. n, icon = "ui/cargo/" .. n .. ".tga" } or nil
		end,
		freshCargo = {
			{ id = 5, seconds = 1000, name = "いちご", icon = "s.tga", town = true },
			{ id = 2, seconds = 1125, name = "魚", icon = "f.tga", town = true },
			{ id = 7, seconds = 1286, name = "穀物", icon = "g.tga", town = false },
		} }
	for k, v in pairs(extra or {}) do i[k] = v end
	return view.snapshot(input(i))
end

local function stepTables(tab)
	local out = {}
	for _, b in ipairs(tab.blocks) do if b.kind == "steptable" then out[#out + 1] = b end end
	return out
end

T.test("cargo chips: pollution control and the boost as tables of their STEPS (levels, years, cargo, effects follow them)", function()
	local snap = cargoSnap()
	local st = stepTables(tabByKey(snap, "pollution"))
	T.eq(#st, 2, "pollution control and the boost")
	local pc, bo = st[1], st[2]
	T.eq(table.concat(pc.header, ","), "レベル,年,技術,要る品目,公害・騒音")
	T.eq(bo.header[5], "生産")
	T.eq(#pc.rows, #pollutionSteps); T.eq(#bo.rows, #boostSteps)
	for i, s in ipairs(pollutionSteps) do
		local r = pc.rows[i]
		T.eq(r.level, tostring(i)); T.eq(r.year, tostring(s.year)); T.eq(r.tech, s.name.ja)
		T.eq(r.effect, string.format("-%d%%", math.floor((1 - s.f) * 100 + 0.5)))
		T.eq(#r.chips, #s.cargo)
		T.eq(r.chips[1].name, "名:" .. s.cargo[1]:match("([^/]+)%.cargo$")); T.truthy(r.chips[1].icon)
	end
	for i, s in ipairs(boostSteps) do T.eq(bo.rows[i].effect, string.format("+%d%%", math.floor(s.boost * 100 + 0.5))) end
	-- a table first in its group, under the group's fold
	local blocks = tabByKey(snap, "pollution").blocks
	for i, b in ipairs(blocks) do
		if b.kind == "steptable" then
			T.eq(blocks[i - 1].kind, "more", "right after its group's title")
			T.truthy(b.under)
		end
	end
	-- the old text listing the six levels, and the level rows of the boost, are gone
	local t = tabText(tabByKey(snap, "pollution"))
	T.eq(t:find("6レベル。", 1, true), nil); T.eq(t:find("レベル1（1900年", 1, true), nil)
	-- the levels follow STEPS: the rows are as many as the steps (five here)
	local five = {}
	for i = 1, 5 do five[i] = pollutionSteps[i] end
	local s5 = stepTables(tabByKey(cargoSnap({ upgradeSteps = { pollution = five, boost = boostSteps } }), "pollution"))[1]
	T.eq(#s5.rows, 5); T.eq(s5.rows[5].year, tostring(pollutionSteps[5].year))
	-- a boost step with a pollution factor of its own still shows its production
	local b2 = { { key = "x", year = 1900, boost = 0.25, f = 1.75, name = { ja = "x", en = "x" }, cargo = {} } }
	T.eq(stepTables(tabByKey(cargoSnap({ upgradeSteps = { pollution = pollutionSteps, boost = b2 } }), "pollution"))[2].rows[1].effect, "+25%")
	-- the boost's rows in the agreed words; the note under each table
	local rt = ruleText(tabByKey(snap, "pollution"), "industry_upgrades")
	T.truthy(rt:find("加工産業の増産→産業ウィンドウの「増産」のセクションから付けます。貨物を消費している間、表の割合だけ生産が増えます。貨物が途切れると元に戻ります", 1, true))
	T.truthy(rt:find("増産と公害→公害も増えます。増産していないときに比べて、レベル1で×1.75、レベル7で×12です", 1, true), "from the steps' factors")
	local pt = tabByKey(snap, "pollution")
	local notes = {}
	for i, x in ipairs(pt.blocks) do
		if x.kind == "note" then
			notes[#notes + 1] = x.text
			T.eq(pt.blocks[i - 1].kind, "steptable", "right under its table")
		end
	end
	-- each kind's own note (D-20261120-26: pollution control takes the next
	-- candidate, the boost none in its place)
	T.eq(#notes, 2)
	T.eq(notes[1], tabs.UI.step_note_pollution.ja); T.eq(notes[2], tabs.UI.step_note_boost.ja)
	-- the factors from the boost's steps once they carry them
	local b7 = {}
	for i = 1, 7 do b7[i] = { key = "b" .. i, year = 1900 + i * 20, boost = 0.25 * i, pollution = ({ 1.75, 2.75, 3.5, 4.5, 5.25, 6, 9 })[i], name = { ja = "x", en = "x" }, cargo = {} } end
	b7[7].pollution = 13
	local rt7 = ruleText(tabByKey(cargoSnap({ upgradeSteps = { pollution = pollutionSteps, boost = b7 } }), "pollution"), "industry_upgrades")
	T.truthy(rt7:find("レベル1で×1.75、レベル7で×13です", 1, true), rt7)
	local b3 = { b7[1], b7[2], b7[3] }
	local rt3 = ruleText(tabByKey(cargoSnap({ upgradeSteps = { pollution = pollutionSteps, boost = b3 } }), "pollution"), "industry_upgrades")
	T.truthy(rt3:find("レベル1で×1.75、レベル3で×3.5です", 1, true), rt3)
	-- the required trade volume in the agreed words
	T.truthy(rt:find("必要取引量はレベルが上がるほど多くなり、「増産」のセクションで確認できます", 1, true))
	-- no steps to read: no table, the rows stay
	local none = stepTables(tabByKey(cargoSnap({ upgradeSteps = false }), "pollution"))
	T.eq(#none, 0)
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end,
		upgradeSteps = { pollution = pollutionSteps, boost = boostSteps } }))
	local ep = stepTables(tabByKey(en, "pollution"))[1]
	T.eq(ep.rows[1].tech, pollutionSteps[1].name.en); T.eq(ep.header[5], "Pollution, noise")
	T.truthy(ep.rows[1].chips[1].name, "a name from the file without the game's")
end)

T.test("cargo chips: the tables follow the seven boost levels and the seventh pollution control in STEPS", function()
	-- both sides of one change: the levels live in industry_upgrades' STEPS,
	-- the window draws whatever they hold
	T.eq(#boostSteps, 7); T.eq(#pollutionSteps, 7)
	local st = stepTables(tabByKey(cargoSnap(), "pollution"))
	local pc, bo = st[1], st[2]
	T.eq(#pc.rows, 7); T.eq(pc.rows[7].year, "2030"); T.eq(pc.rows[7].effect, "-97%"); T.eq(#pc.rows[7].chips, 4)
	T.eq(#pc.rows[1].chips, 1); T.eq(#pc.rows[2].chips, 1); T.eq(#bo.rows[7].chips, 4, "1, 1, 2, 2, 3, 3, 4 (D-20261117-54)")
	T.eq(#bo.rows, 7); T.eq(bo.rows[1].effect, "+33%"); T.eq(bo.rows[6].effect, "+250%"); T.eq(bo.rows[7].effect, "+400%")
	-- the boost's pollution sentence from the steps' own factors
	local f1, last, fl = view.boostPollution({ upgradeSteps = { boost = boostSteps } })
	T.eq(f1, "1.75"); T.eq(last, 7); T.eq(fl, "12")
	local rt = ruleText(tabByKey(cargoSnap(), "pollution"), "industry_upgrades")
	T.truthy(rt:find("レベル1で×1.75、レベル7で×12です", 1, true), rt)
	-- the sentence names no level's numbers the table already shows
	for _, w in ipairs({ "+33%", "+400%", "6年分", "-97%", "−97%" }) do T.eq(rt:find(w, 1, true), nil, w) end
end)

------------------------------------------------------------------------
-- the pollution tab's rules in the reader's order (D-20261225-12)
------------------------------------------------------------------------

T.test("pollution rules: seven groups in the reader's order, 29 rows, the rating and pollution control open at first, each levels table in its own group", function()
	local tab = tabByKey(cargoSnap(), "pollution")
	local groups = ruleGroups(tab)
	T.eq(groupOutline(groups), table.concat({
		"#公害の評価: 町の公害の評価 / 住民の公害の感度",
		"#産業の公害対策: 公害対策の効き目 / 付けられるレベル / 公害対策の費用 / バニラの「産業の緑化」",
		"#増産: 加工産業の増産 / 原料産業の増産 / 原料産業の食料 / 原料産業の労働者の定員 / 増産と公害 / 増産の費用 / 加工産業の増産のレベルと取引量",
		"#在庫の増強: 在庫の増強",
		"#車両と駅の公害: 車両の駆動方式と年式 / 道路の内燃機関の車両 / 道路・トラム・鉄道の車両の騒音 / バラ積みの貨車とダンプの粉じん / PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4） / 駅・停留所・ターミナル",
		"#低公害型の設備: 低公害型のメンテナンス設備（道路・鉄道） / 低公害型のメンテナンス設備（船） / 低公害型の車庫",
		"#産業の拡張・閉鎖・誘致: 産業の自動拡張 / 産業の閉鎖 / 産業の誘致 / 誘致できる産業 / 次の誘致 / バニラの資源調査",
	}, "\n"))
	T.eq(#blocks(tab, "rule"), 29)
	local open, titleOf = {}, {}
	for i, g in ipairs(groups) do open[i] = tostring(g.open); titleOf[g.key] = g.title end
	T.eq(table.concat(open, " "), "true true false false false false false")
	-- the tables by the fold they are under; pollution control's effects cut
	local at = {}
	for _, st in ipairs(stepTables(tab)) do at[#at + 1] = titleOf[st.under] .. " " .. st.rows[1].effect:sub(1, 1) end
	T.eq(table.concat(at, ", "), "産業の公害対策 -, 増産 +")
end)

T.test("pollution rules: every row's numbers filled, from the settings' labels and the models, in ja, en and another language", function()
	-- the setting's label at its default, as the game shows it
	local function label(lang)
		return function(id, key)
			for _, p in ipairs(T.feature(id).params) do
				if p.key == key then return p.values[p.default][lang] or p.values[p.default].en end
			end
		end
	end
	local want = {
		ja = { ["車両の駆動方式と年式"] = "（全体の倍率 ×1%.0）$", ["駅・停留所・ターミナル"] = "バニラの ×0%.25 で", ["低公害型のメンテナンス設備（道路・鉄道）"] = "標準型の ×0%.2 で、", ["低公害型のメンテナンス設備（船）"] = "標準型の ×0%.3 で",
			["低公害型の車庫"] = "標準型の ×0%.3 で", ["PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4）"] = "さらに ×0%.75 になります$",
			["増産と公害"] = "レベル1で ×1%.75、レベル7で ×12 です", ["産業の自動拡張"] = "（今は「バニラと同じ（0%.5年ごと）」）", ["産業の誘致"] = "30〜45 日ほどで",
			["次の誘致"] = "建ってから 5 年たつと.*生産能力の 4 年分", ["原料産業の食料"] = "年 15・30・45・60・90・120・195 です", ["原料産業の労働者の定員"] = "30・40・50・60・80・100・150人（バニラは 20人）" },
		en = { ["Vehicles' drive and year"] = "%(overall x1%.0%)$", ["Stations, stops and terminals"] = "is x0%.25 compared with", ["Clean maintenance buildings (road, rail)"] = "are x0%.2 compared with", ["Clean maintenance building (ships)"] = "are x0%.3 compared with",
			["Clean depots"] = "are x0%.3 compared with", ["Attracting an industry"] = "in about 30–45 days", ["The next attraction"] = "attracted 5 years after.*once 4 years of" },
		de = { ["The next attraction"] = "5 years after" },
	}
	for _, lang in ipairs({ "ja", "en", "de" }) do
		local snap = cargoSnap({ lang = lang, optionLabel = label(lang), tr = function(id, key, fb) return tr(id, key, fb, lang) end })
		local rows, seen, n = blocks(tabByKey(snap, "pollution"), "rule"), 0, 0
		T.eq(#rows, 29, lang)
		for _, r in ipairs(rows) do
			T.eq(r.text:find("[{}?]"), nil, lang .. ": " .. r.text)
			local w = want[lang][r.cond]
			if w then seen = seen + 1; T.truthy(r.res:find(w), lang .. ": " .. r.res) end
		end
		for _ in pairs(want[lang]) do n = n + 1 end
		T.eq(seen, n, lang .. ": every row with a number was there")
	end
end)

T.test("pollution rules: a feature out of the mod takes only its own rows; switched off, its rows stay and the list tells its state", function()
	local function tabWith(isOn) return tabByKey(cargoSnap({ isOn = isOn }), "pollution") end
	local function conds(tab)
		local t = {}
		for _, r in ipairs(blocks(tab, "rule")) do t[#t + 1] = r.cond end
		return t
	end
	local allTab = tabWith(function() return true end)
	local all, full = groupOutline(ruleGroups(allTab)), conds(allTab)
	-- feature -> how many rows are its own (the names: the outline's test)
	local own = { exposure_pollution_rating = 2, industry_upgrades = 11, greenify_off = 1, vehicle_emissions = 5, station_emissions = 1,
		clean_maintenance = 2, clean_depot = 1, industry_auto_extend_off = 1, industry_closure = 4, prospecting_off = 1,
		-- listed with their state, without a row
		cleaning_plant_off = 0, emission_factors = 0 }
	local total = 0
	for _, item in ipairs(allTab.blocks) do if item.kind == "feature" then T.truthy(own[item.id], item.id .. " in this test's list") end end
	for id, count in pairs(own) do
		total = total + count
		local is, mine, left = {}, ruleRows(allTab, id), {}
		T.eq(#mine, count, id)
		for _, r in ipairs(mine) do is[r.cond] = true end
		for _, c in ipairs(full) do if not is[c] then left[#left + 1] = c end end
		local gone = tabWith(function(x) if x == id then return nil end return true end)
		T.eq(table.concat(conds(gone), "|"), table.concat(left, "|"), id .. " not in the mod")
		for _, g in ipairs(ruleGroups(gone)) do T.truthy(#g.rows > 0, id .. ": no empty group: " .. g.title) end
		if id == "industry_upgrades" then T.eq(#stepTables(gone), 0, "its tables go with it") end
		local off = tabWith(function(x) return x ~= id end)
		T.eq(groupOutline(ruleGroups(off)), all, id .. " off: the rows stay")
		local st
		for _, b in ipairs(blocks(off, "feature")) do if b.id == id then st = b.state end end
		T.eq(st, "オフ", id)
	end
	T.eq(total, #full, "every row belongs to one feature")
end)

T.test("pollution hints: pollution control first, then the lines, the clean buildings (whatever is on) and the closure, each with its own feature", function()
	local STARTS = { "産業ウィンドウの「公害対策」のセクションで、1910年から", "町の中を通る路線は、電化すると", "町の中の車庫は、1970年から", "要らなくなった産業は、産業ウィンドウから" }
	local function shown(isOn)
		local t = {}
		for _, h in ipairs(blocks(tabByKey(cargoSnap({ isOn = isOn }), "pollution"), "hint")) do
			local at = "?"
			for i, s in ipairs(STARTS) do if h.text:find(s, 1, true) == 1 then at = i end end
			t[#t + 1] = at
		end
		return table.concat(t, " ")
	end
	T.eq(#blocks(tabByKey(cargoSnap(), "pollution"), "hint"), 4)
	T.eq(shown(function() return true end), "1 2 3 4")
	for id, want in pairs({ industry_upgrades = "2 3 4", vehicle_emissions = "1 3 4", industry_closure = "1 2 3", exposure_pollution_rating = "1 2 3 4", clean_depot = "1 2 3 4" }) do
		T.eq(shown(function(x) if x == id then return nil end return true end), want, id)
	end
end)

-- the texts of a setting's own value ("Stop", the attraction off) were not
-- in F.strings: English in the 11 other languages, and no list told
T.test("rules: a row with a line for one value of its setting (option.alt) has it in the strings, under the key the view asks for", function()
	local seen = 0
	for _, t in ipairs(tabs.TABS) do
		local n = 0
		for _, g in ipairs(t.groups or {}) do
			for _, r in ipairs(g.rows) do
				n = n + 1
				local alt = r.option and r.option.alt
				if alt then
					seen = seen + 1
					local asked
					view.snapshot(input({ isOn = function() return true end,
						optionValue = function(id, key) if id == r.option[1] and key == r.option[2] then return alt.value end end,
						tr = function(id, key, fb) if fb == alt.res then asked = key end return tr(id, key, fb) end }))
					T.eq(asked, "tab_" .. t.key .. "_r" .. n .. "_alt", "the key asked for")
					local s = f.strings[asked]
					T.truthy(s, asked)
					T.eq(s.ja, alt.res.ja); T.eq(s.en, alt.res.en)
				end
			end
		end
	end
	T.truthy(seen >= 2, "the automatic extension's and the prospecting's rows")
end)

T.test("pollution rules: the numbers written in the rows and hints are the models'", function()
	local pc = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
	local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
	local raw = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
	local ve = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
	-- "from 1910": pollution control's first level
	T.eq(pc.STEPS[1].year, 1910)
	-- "25% of the modern level in 1900 ... the 2000s in North America and
	-- Japan, the 2010s in Europe"
	for r, decade in pairs({ europe = 2010, north_america = 2000, japan = 2000 }) do
		T.eq(exposureM.factorOf(r, 1900), 0.25, r)
		T.truthy(exposureM.factorOf(r, decade - 1) < 1, r); T.eq(exposureM.factorOf(r, decade), 1, r)
	end
	-- "more than 10 workers", "half the capacity" (raw_boost's own test has
	-- every level)
	T.eq(raw.FOOD_FREE_WORKERS, 10); T.eq(raw.fullWorkers(1), raw.CAPACITY[1] / 2)
	-- "40% of what the extra output would earn carried 2 km"
	T.eq(pc.FARE_SHARE, 0.4); T.eq(pc.REFERENCE_M, 2000)
	T.near(boost.upkeep(3, 1, { capacity = 1200 }), 0.4 * pc.FARE_PER_M * 2000 / 12 * 1200 * boost.STEPS[3].boost, 1)
	-- "from 1970": both clean buildings
	T.eq(require("hummer_age_of_mobility::/features/clean_maintenance/logic.lua").YEAR_FROM, 1970)
	T.eq(require("hummer_age_of_mobility::/features/clean_depot/logic.lua").YEAR_FROM, 1970)
	-- the decades of the vehicles' steps
	local function years(steps)
		local t = {}
		for i, s in ipairs(steps) do t[i] = s.from end
		return table.concat(t, " ")
	end
	local rule = {}
	for _, r in ipairs(ve.STEPS) do rule[r.id] = r end
	T.eq(years(ve.stepsOf(rule.combustion_road, "europe")), "1990 2000 2010")
	T.eq(years(ve.stepsOf(rule.combustion_road, "north_america")), "1980 1990 2000"); T.eq(years(ve.stepsOf(rule.combustion_road, "japan")), "1980 1990 2000")
	T.eq(years(rule.electric_noise.steps), "1970 1990 2010"); T.eq(years(rule.combustion_noise.steps), "1970 1990 2010")
	-- "diesel trains start later and fall less"
	local rail, road = rule.combustion_rail.steps, rule.combustion_road.steps
	T.truthy(rail[1].from > road[1].from and rail[#rail].f > road[#road].f)
	-- the dust: less from the 1990s, almost none from the 2010s, grain and
	-- cement less than the others
	T.eq(years(ve.DUST.steps), "1990 2000 2010"); T.truthy(ve.dustYearFactor(2010) <= 0.05); T.truthy(ve.DUST.light < 1)
end)


T.test("cargo chips: a step choosing its cargo (pollution control's first slot, every step: D-20261117-56, D-20261120-26) shows its first chip and the other candidates after it", function()
	-- the expectations from the orders, which may still be swapped
	local order = require("hummer_age_of_mobility::/features/industry_upgrades/pollution.lua").ORDERS.processing[1]
	-- (D-20261120-26: the note names the chip it stands in for)
	local function altOf(prefix, lang, skip)
		local out = {}
		for j = 2, #order do if order[j] ~= skip then out[#out + 1] = prefix .. order[j] end end
		return altNote(prefix .. order[1], out, lang)
	end
	local pc = stepTables(tabByKey(cargoSnap(), "pollution"))[1]
	for i = 1, 2 do T.eq(#pc.rows[i].chips, 1) end
	for i = 1, 7 do
		T.eq(pc.rows[i].chips[1].name, "名:" .. order[1])
		local rest = {}
		for j = 2, #order do rest[#rest + 1] = "名:" .. order[j] end
		T.eq(pc.rows[i].alt, altNote("名:" .. order[1], rest), "row " .. i)
	end
	for _, r in ipairs(stepTables(tabByKey(cargoSnap(), "pollution"))[2].rows) do T.eq(r.alt, nil, "the boost chooses nothing") end
	-- a candidate the game cannot read (not in this map's climate) left out
	local sub = cargoSnap({ cargoInfo = function(c)
		local n = tostring(c):match("([^/]+)%.cargo$")
		if n == order[2] then return nil end
		return n and { name = "名:" .. n } or nil
	end })
	T.eq(stepTables(tabByKey(sub, "pollution"))[1].rows[1].alt, altOf("名:", "ja", order[2]))
	-- none readable but the first: no note
	local only = cargoSnap({ cargoInfo = function(c) return c:find("/" .. order[1] .. ".cargo", 1, true) and { name = "砂" } or nil end })
	T.eq(stepTables(tabByKey(only, "pollution"))[1].rows[1].alt, nil)
	-- no reader at all: the files' names
	local bare = stepTables(tabByKey(cargoSnap({ cargoInfo = false }), "pollution"))[1]
	T.eq(bare.rows[1].alt, altOf("", "ja"))
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end,
		upgradeSteps = { pollution = pollutionSteps, boost = boostSteps } }))
	T.eq(stepTables(tabByKey(en, "pollution"))[1].rows[1].alt, altOf("", "en"))
	-- drawn under the chip in the cargo cell, grey and as wide as the cell
	local B = T.mock.builtin()
	local open = {}
	for gi = 1, 12 do open[view.groupKey("pollution", gi)] = true end
	local root = ui.content(B.b, cargoSnap(), { tab = "pollution", open = open }, {})
	T.eq(#B.outside(root), 0, "every node in the tree")
	local alts = {}
	eachWidget(B.tree(root), function(t)
		if t.w == "TextView" and hasClass(t, "aom-st-alt") then alts[#alts + 1] = t end
	end)
	T.eq(#alts, 7, "every row of pollution control")
	T.eq(alts[1].text, altOf("名:", "ja"))
	local css = windowCss()
	T.eq(css["Window!aom-window TextView!aom-st-alt"].size[1], css["Window!aom-window !aom-st-cargo-cell"].maxSize[1])
	T.eq(css["Window!aom-window TextView!aom-st-alt"].color[1], 0.75)
end)

T.test("cargo chips: drawn 3 a line in the table, 4 in a rule's result; a cargo towns never demand dimmed with why", function()
	local snap = cargoSnap()
	local B = T.mock.builtin()
	local open = {}
	for gi = 1, 12 do open[view.groupKey("pollution", gi)] = true end
	local root = ui.content(B.b, snap, { tab = "pollution", open = open }, {})
	T.eq(#B.outside(root), 0, "every node in the tree")
	local tree = B.tree(root)
	-- the seventh steps (4 cargo): two lines, 3 and 1; three on one line
	local lines = {}
	eachWidget(tree, function(t)
		if t.w == "Component" and classesOf(t)[1] == "aom-chips" then lines[#lines + 1] = t end
	end)
	local four, three
	for _, c in ipairs(lines) do
		local n = 0
		for _, l in ipairs(c.layout.children) do n = n + #l.children end
		if n == 4 then four = c end
		if n == 3 then three = c end
	end
	T.truthy(four, "a four-cargo cell")
	T.eq(#four.layout.children, 2); T.eq(#four.layout.children[1].children, 3); T.eq(#four.layout.children[2].children, 1)
	T.truthy(three, "a three-cargo cell"); T.eq(#three.layout.children, 1)
	local chip = four.layout.children[1].children[1]
	T.eq(chip.layout.children[1].w, "ImageView"); T.eq(classesOf(chip.layout.children[1])[1], "aom-chip-icon")
	T.eq(classesOf(chip.layout.children[2])[1], "aom-chip-name")
	-- growth: this game's perishable cargo, shortest deadline first; grain dimmed
	local g = tabByKey(snap, "growth")
	local fresh
	for _, b in ipairs(g.blocks) do if b.kind == "rule" and b.chips then fresh = b end end
	T.eq(fresh.cond, "生鮮貨物（期限の短い貨物）")
	T.eq(fresh.chips[1].name, "いちご"); T.eq(fresh.chips[3].name, "穀物")
	T.eq(fresh.chips[3].dim, true); T.eq(fresh.chips[3].tip, "町の需要にならないため、割増は付きません")
	T.eq(fresh.chips[1].dim, nil)
	local G = T.mock.builtin()
	local groot = ui.content(G.b, snap, { tab = "growth" }, {})
	T.eq(#G.outside(groot), 0)
	local dimIcon, dimName
	eachWidget(G.tree(groot), function(t)
		if t.w == "ImageView" and hasClass(t, "aom-chip-dim") then dimIcon = t end
		if t.w == "TextView" and hasClass(t, "aom-chip-name-dim") then dimName = t end
	end)
	T.truthy(dimIcon and dimIcon.meta.tooltip == fresh.chips[3].tip)
	T.truthy(dimName and dimName.text == "穀物")
	-- many perishables: 4 a line in a rule's result
	local many = {}
	for i = 1, 6 do many[i] = { id = i, seconds = 1000 + i, name = "c" .. i, icon = "i.tga", town = true } end
	local mb = mockBuiltin()
	local wtree = winOf(mb, cargoSnap({ freshCargo = many }), { tab = "growth" }, {})
	local rows6
	eachWidget(wtree, function(t) if t.w == "Component" and classesOf(t)[1] == "aom-chips" then rows6 = t end end)
	T.eq(#rows6.layout.children, 2); T.eq(#rows6.layout.children[1].children, 4)
	-- unreadable: a dash, no chips
	local nf
	for _, b in ipairs(tabByKey(cargoSnap({ freshCargo = false }), "growth").blocks) do if b.kind == "rule" and b.cond == "生鮮貨物（期限の短い貨物）" then nf = b end end
	T.eq(nf.res, "—"); T.eq(nf.chips, nil)
	-- CSS: icon 24, 4 to the name, 12 between chips, the grey and 0.25
	local css = windowCss()
	T.eq(css["Window!aom-window ImageView!aom-chip-icon"].size[1], 24)
	T.eq(css["Window!aom-window TextView!aom-chip-name"].margin[4], 4)
	T.eq(css["Window!aom-window !aom-chip"].margin[2], 12)
	T.eq(css["Window!aom-window ImageView!aom-chip-dim"].color[4], 0.25)
	T.eq(css["Window!aom-window TextView!aom-chip-name-dim"].color[1], 0.702)
	local W = css["Window!aom-window TextView!aom-text"].size[1]
	-- the effect column 160: its header "Pollution, noise" / 「公害・騒音」
	-- was cut at 80 (05, 2026-11-18), the other languages' at 130 (2026-12-24)
	T.eq(css["Window!aom-window TextView!aom-st-level"].size[1], 76)
	T.eq(css["Window!aom-window TextView!aom-st-tech"].size[1], 192)
	T.eq(css["Window!aom-window TextView!aom-st-effect"].size[1], 160)
	T.eq(css["Window!aom-window TextView!aom-on"].maxSize[1], 86); T.eq(css["Window!aom-window TextView!aom-off"].maxSize[1], 86)
	T.eq(76 + 56 + 192 + 160 + css["Window!aom-window !aom-st-cargo-cell"].maxSize[1] + 4 * 4, W, "the table's columns fill the text width")
end)

T.test("cargo chips in the game: the GUI script reads the cargo types, the steps and this game's perishables", function()
	local w = game(1950, { T.feature("industry_upgrades"), T.feature("cargo_freshness") })
	w.tick()
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	T.truthy(snap, "a snapshot")
	local st = stepTables(tabByKey(snap, "pollution"))
	-- by group (D-20261120-26): pollution control's two tables, the boost's four
	T.eq(#st, 6)
	T.eq(st[1].group, "processing"); T.eq(st[2].group, "raw"); T.eq(st[3].group, "A"); T.eq(st[6].group, "D")
	T.eq(#st[1].rows, #pollutionSteps); T.eq(st[2].rows[1].tech, pollutionSteps[1].rawName.ja)
	-- the boost's seven levels and its pollution factors, the way the game reads them
	T.eq(#st[3].rows, 7); T.eq(st[3].rows[7].effect, "+400%"); T.eq(st[3].rows[1].tech, boostSteps[1].aName.ja)
	local rt = ruleText(tabByKey(snap, "pollution"), "industry_upgrades")
	T.truthy(rt:find("レベル1で×1.75、レベル7で×12です", 1, true), rt)
end)

local freshM = require "hummer_age_of_mobility::/features/aom_window/fresh.lua"

T.test("cargo chips: reading this game's perishables (towns' demand by the economy's land uses, the order, unreadable)", function()
	-- towns can demand it: its category has a land use in the economy
	local cats = { meat = { landUses = { "COMMERCIAL" } }, fish = { landUses = { 1 } }, logs = { landUses = {} } }
	T.eq(freshM.townDemandable("meat", cats), true)
	T.eq(freshM.townDemandable("logs", cats), false, "a category no land use takes")
	T.eq(freshM.townDemandable(nil, cats), false, "no category (vanilla's grain)")
	T.eq(freshM.townDemandable("", cats), false)
	T.eq(freshM.townDemandable("grain", cats), false, "a category the economy does not list")
	T.eq(freshM.townDemandable("meat", nil), nil, "economy not read: not known")
	local broken = setmetatable({}, { __index = function() error("no") end })
	T.eq(freshM.townDemandable("meat", broken), false)
	-- the cargo types: perishables only, shortest deadline first, then by id
	local types = {
		[0] = { name = "旅客" },                                         -- passengers: no deadline
		[1] = { name = "肉", timeToDeliverInSeconds = 1125, category = "meat", icon = "m.tga" },
		[2] = { name = "魚", timeToDeliverInSeconds = 1125, category = "fish", icon = "f.tga" },
		[3] = { name = "穀物", timeToDeliverInSeconds = 1286, icon = "g.tga" }, -- no category
		[4] = { name = "木材", timeToDeliverInSeconds = 4000, category = "logs" },
		[9] = { name = "いちご", timeToDeliverInSeconds = 900, category = "meat", icon = "s.tga" },
	}
	local rep = { getAll = function() local o = {} for id, t in pairs(types) do o[id] = t.name end return o end,
		get = function(id) return types[id] end }
	local fm = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
	local list = freshM.read(rep, cats, fm.isTarget)
	local names = {}
	for _, c in ipairs(list) do names[#names + 1] = c.name end
	T.eq(table.concat(names, ","), "いちご,肉,魚,穀物")
	T.eq(list[4].town, false); T.eq(list[2].town, true); T.eq(list[1].icon, "s.tga")
	-- in the game's GUI script: read once, through the snapshot
	local w = game(1950, { T.feature("cargo_freshness") })
	w.tick()
	freshM.reset()
	local savedRep, savedEcon, savedBase = api.res.cargoTypeRep, api.res.economyRep, api.res.getBaseConfig
	api.res.cargoTypeRep = rep
	api.res.economyRep = { find = function() return 1 end, get = function() return { cargoCategories = cats } end }
	api.res.getBaseConfig = function() return { economyId = "x" } end
	local ok, err = pcall(function()
		local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
		local fresh
		for _, b in ipairs(tabByKey(snap, "growth").blocks) do if b.kind == "rule" and b.chips then fresh = b end end
		T.truthy(fresh, "the row with chips")
		T.eq(fresh.chips[1].name, "いちご"); T.eq(fresh.chips[4].name, "穀物"); T.eq(fresh.chips[4].dim, true)
	end)
	api.res.cargoTypeRep, api.res.economyRep, api.res.getBaseConfig = savedRep, savedEcon, savedBase
	freshM.reset()
	T.truthy(ok, tostring(err))
	-- unreadable: a dash, nothing kept
	local snap2 = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local nf
	for _, b in ipairs(tabByKey(snap2, "growth").blocks) do if b.kind == "rule" and b.cond == "生鮮貨物（期限の短い貨物）" then nf = b end end
	T.eq(nf.res, "—")
end)

T.test("folds: no tooltip on any fold button (a scrolled-out button still took the mouse in the game)", function()
	T.eq(ui.FOLD_TOOLTIPS, false)
	local snap = view.snapshot(input({ isOn = function() return true end }))
	for _, key in ipairs({ "pollution", "economy" }) do
		eachWidget(winOf(mockBuiltin(), snap, { tab = key }, {}), function(t)
			if t.w == "Button" and (hasClass(t, "aom-group-toggle") or hasClass(t, "aom-more")) then T.eq(t.meta.tooltip, nil, key) end
		end)
	end
end)

T.test("folds: a click on a fold logs one line (where, which, opened or closed)", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	t.open("speed")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	local btn
	eachWidget(win.content, function(x) if x.w == "Button" and hasClass(x, "aom-fold") then btn = x end end)
	local lines = {}
	local oldLog = _G.log
	_G.log = { message = function(m) lines[#lines + 1] = m end }
	local ok, err = pcall(function() btn.onClick() end)
	_G.log = oldLog
	T.truthy(ok, tostring(err))
	-- the switch's one report line (its first read in this Lua state) aside
	local folds = {}
	for _, l in ipairs(lines) do if l:find("aom_window: fold", 1, true) then folds[#folds + 1] = l end end
	T.eq(#folds, 1, table.concat(lines, "\n"))
	T.truthy(folds[1]:find("fold expected opened by a click (window speed)", 1, true), folds[1])
	t.reset()
end)

------------------------------------------------------------------------
-- the development test tools off (dev_tests, the default): the test
-- events and the fold lines are not taken; the player's window, the
-- welcome and the decades work as before
------------------------------------------------------------------------

local function catchLog(fn)
	local lines = {}
	local oldLog = _G.log
	_G.log = { message = function(m) lines[#lines + 1] = m end }
	local ok, err = pcall(fn)
	_G.log = oldLog
	T.truthy(ok, tostring(err))
	return lines
end

local function count(lines, s)
	local n = 0
	for _, l in ipairs(lines) do if l:find(s, 1, true) then n = n + 1 end end
	return n
end

T.test("dev_tests off: the GUI script answers no read; on: { on = true }", function()
	local off = game(1985, nil, { devOff = true })
	T.eq(api.gui.fireGuiScriptEvent(view.UI_ID, devTests.EV_READ, {}), nil)
	T.eq(devTests.guiOn(), false)
	local on = game(1985)
	T.eq(api.gui.fireGuiScriptEvent(view.UI_ID, devTests.EV_READ, {}).on, true)
	T.eq(devTests.guiOn(), true)
	T.truthy(off and on)
end)

T.test("dev_tests off: show { tab } / { decade, from, open } are refused with one line each; nothing opens; hide still closes", function()
	devTests._reset()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local sentBefore = #w.sent
	local lines = catchLog(function()
		w.R.fire(view.EV_SHOW, { tab = "speed", from = 3, open = "expected" })
		w.R.fire(view.EV_SHOW, { tab = "era" })
		w.R.fire(view.EV_SHOW, { decade = 1980, from = 2 })
		w.R.fire(view.EV_SHOW, { decade = 1980, open = { "new" } })
	end)
	T.eq(added(w, "AoM_Window"), 0, "no window")
	T.eq(added(w, "AoM_EraPopup"), 0, "no popup")
	T.eq(t.state().sel.tab, nil); T.eq(t.state().sel.from, nil); T.eq(t.state().sel.open.expected, nil)
	T.eq(count(lines, "aom_window: test view"), 0)
	T.eq(count(lines, "dev_tests: aom_window.show (test view) ignored: the development test tools are off (mod setting dev_tests)"), 1,
		table.concat(lines, "\n"))
	T.eq(#w.sent, sentBefore, "nothing to the game")
	-- hide is not behind the switch: it closes the window, one line per hide
	T.truthy(t.open("speed"))
	local removed = w.W.removed
	lines = catchLog(function()
		w.R.fire(view.EV_HIDE, nil)
		w.R.fire(view.EV_HIDE, { window = true })
	end)
	T.eq(t.state().open, false, "hidden")
	T.eq(w.W.removed, removed + 1)
	T.eq(count(lines, "aom_window: test hide: window (nothing marked seen)"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "aom_window: test hide: nothing open"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "dev_tests: aom_window.hide ignored"), 0, table.concat(lines, "\n"))
	t.reset()
end)

-- the game (2026-11-18): a react event fired by the outside tool got no
-- answer to dev_tests' read from the GUI script, so the test views were
-- refused with the switch on. Here that answer never comes: the mod
-- params decide
local function noDevAnswer(w)
	local real = api.gui.fireGuiScriptEvent
	api.gui.fireGuiScriptEvent = function(id, name, p)
		if name == devTests.EV_READ then return nil end
		return real(id, name, p)
	end
	return function() api.gui.fireGuiScriptEvent = real end, w
end

T.test("dev_tests regression 2: the GUI's params read off and no answer, the game script on: the TICK carries it, the test view opens", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	-- the game script's bookkeeping records dev_tests on (its params: 2)
	w.tick()
	T.eq(w.state.data.core.on.dev_tests, true)
	w.R.render("AoM_Button")
	-- the GUI script's TICK takes the record to the react side
	T.eq(w.frame()[view.EV_TICK], 1)
	local tick
	for _, e in ipairs(w.reactEvents) do if e.name == view.EV_TICK then tick = e.p end end
	T.eq(tick.devTests, true)
	-- what the game showed (2026-11-18): the GUI side's params read off,
	-- the GUI script gives no answer
	w.modParams = {}
	local undo = noDevAnswer(w)
	local lines = catchLog(function()
		w.R.fire(view.EV_SHOW, { tab = "speed" })
	end)
	T.eq(count(lines, "ignored: the development test tools are off"), 0, table.concat(lines, "\n"))
	T.eq(count(lines, "dev_tests: GUI read: game script (tick) on; mod params off (read, raw nil); GUI script no answer -> on"), 1,
		table.concat(lines, "\n"))
	T.eq(added(w, "AoM_Window"), 1, "the test view's window")
	T.eq(t.state().open, true); T.eq(t.state().sel.tab, "speed")
	lines = catchLog(function()
		w.R.fire(view.EV_HIDE, { window = true })
		w.R.fire(view.EV_SHOW, { tab = "era" })
		w.R.fire(view.EV_HIDE, { window = true })
	end)
	undo()
	T.eq(count(lines, "ignored"), 0, table.concat(lines, "\n"))
	T.eq(count(lines, "GUI read"), 0, "the report once per Lua state")
	T.eq(t.state().open, false, "hidden")
	t.reset()
end)

T.test("dev_tests: the game script off decides over the GUI's params on; before any TICK the params decide", function()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	-- no TICK yet: the GUI's params (on here) decide
	w.modParams = { dev_tests = 2 }
	local lines = catchLog(function() w.R.fire(view.EV_SHOW, { tab = "speed" }) end)
	T.eq(added(w, "AoM_Window"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "game script (tick) unknown; mod params on (read, raw 2)"), 1, table.concat(lines, "\n"))
	t.reset()
	-- the game script has it off (its record has no dev_tests): the TICK says so
	w.frame()
	local tick
	for _, e in ipairs(w.reactEvents) do if e.name == view.EV_TICK then tick = e.p end end
	T.eq(tick.devTests, false)
	lines = catchLog(function() w.R.fire(view.EV_SHOW, { tab = "era" }) end)
	T.eq(count(lines, "dev_tests: aom_window.show (test view) ignored"), 1, table.concat(lines, "\n"))
	t.reset()
end)

T.test("dev_tests relay: industry_spawn_weights.probe fired as a react event goes to the game script as one command while on", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	local before = #w.sent
	local cyc = {}; cyc.self = cyc
	local lines = catchLog(function()
		w.R.fire("industry_spawn_weights.probe", { towns = { 11, 12 }, types = "farm", n = 5, odd = cyc, u = T.mock.userdata({}) })
	end)
	T.eq(#w.sent, before, "from the join, not the event")
	w.R.runJoins()
	T.eq(#w.sent, before + 1, table.concat(lines, "\n"))
	local c = w.sent[#w.sent]
	T.eq(c.kind, "event"); T.eq(c.src, ""); T.eq(c.id, "hummer_age_of_mobility"); T.eq(c.name, "industry_spawn_weights.probe")
	T.eq(c.p.towns[1], 11); T.eq(c.p.towns[2], 12); T.eq(c.p.types, "farm"); T.eq(c.p.n, 5)
	T.eq(c.p.u, nil)
	T.eq(next(c.p.odd), nil, "a cycle's table goes as an empty one, no deeper")
	-- nil param: an empty table
	w.R.fire("industry_spawn_weights.probe", nil)
	w.R.runJoins()
	T.eq(type(w.sent[#w.sent].p), "table")
	t.reset()
end)

T.test("dev_tests relay: a probe fired before the button is drawn reaches nobody", function()
	local w = game(1985)
	local t = w.ui()
	t.reset()
	w.tick()
	local before = #w.sent
	local lines = catchLog(function()
		w.R.fire("industry_spawn_weights.probe", {})
		w.R.runJoins()
	end)
	T.eq(#w.sent, before)
	T.eq(#lines, 0, table.concat(lines, "\n"))
	t.reset()
end)

T.test("dev_tests relay: off, the probe is refused with one line and nothing is sent", function()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	local before = #w.sent
	local lines = catchLog(function()
		w.R.fire("industry_spawn_weights.probe", {})
		w.R.fire("industry_spawn_weights.probe", {})
		w.R.runJoins()
	end)
	T.eq(#w.sent, before)
	T.eq(count(lines, "dev_tests: industry_spawn_weights.probe ignored: the development test tools are off"), 1, table.concat(lines, "\n"))
	t.reset()
end)

T.test("dev_tests relay: the probe sent through the button starts the game script's probe", function()
	local isw = T.feature("industry_spawn_weights")
	local w = game(1985, { isw })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	local lines = catchLog(function()
		w.R.fire("industry_spawn_weights.probe", { n = 3 })
		w.R.runJoins()
		local c = w.sent[#w.sent]
		w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
	end)
	T.eq(count(lines, "ignored"), 0, table.concat(lines, "\n"))
	T.eq(count(lines, "industry_spawn_weights: probe"), 1, table.concat(lines, "\n"))
	t.reset()
end)

T.test("dev_tests: a TICK with nothing recorded yet carries no switch", function()
	local w = game(1985)
	w.state.data = { f = { aom_window = { welcome = "seen" } }, v = { aom_window = 1 } }
	local t = w.ui()
	t.reset()
	w.R.render("AoM_Button")
	w.frame()
	local tick
	for _, e in ipairs(w.reactEvents) do if e.name == view.EV_TICK then tick = e.p end end
	T.truthy(tick, "a TICK")
	T.eq(tick.devTests, nil)
	t.reset()
end)

T.test("dev_tests regression: no answer from the GUI script, params off: still refused, one line", function()
	devTests._reset()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local undo = noDevAnswer(w)
	local lines = catchLog(function()
		w.R.fire(view.EV_SHOW, { tab = "speed" })
		w.R.fire(view.EV_SHOW, { tab = "era" })
	end)
	undo()
	T.eq(added(w, "AoM_Window"), 0, "no window")
	T.eq(count(lines, "dev_tests: aom_window.show (test view) ignored"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "the GUI script gave"), 0, "both say off")
	t.reset()
	devTests._reset()
end)

T.test("dev_tests off: a decade's SHOW and the welcome still open (normal play)", function()
	local w = game(1950, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local lines = catchLog(function() w.R.fire(view.EV_SHOW, { decade = 1950 }) end)
	T.eq(added(w, "AoM_EraPopup"), 1, "the decade's popup")
	T.eq(count(lines, "dev_tests"), 0)
	t.reset()
	local u = game(1985, nil, { fresh = true, devOff = true })
	local tu = u.ui()
	tu.reset()
	u.tick()
	u.R.render("AoM_Button")
	T.eq(u.frame()[view.EV_SHOW], 1)
	T.eq(tu.state().open, true, "the welcome is up")
	tu.reset()
end)

T.test("dev_tests off: a fold click opens the fold without a log line", function()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	t.open("speed")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	win = w.R.render("AoM_Window", {})
	local btn
	eachWidget(win.content, function(x) if x.w == "Button" and hasClass(x, "aom-fold") then btn = x end end)
	local lines = catchLog(function() btn.onClick() end)
	T.eq(count(lines, "aom_window: fold"), 0, table.concat(lines, "\n"))
	T.eq(t.state().sel.open.expected, true, "the fold turned")
	t.reset()
end)

T.test("isTestShow: the test views only, never the welcome or a plain decade", function()
	local t = game(1985).ui()
	T.eq(t.isTestShow({ tab = "speed" }), true)
	T.eq(t.isTestShow({ decade = 1950, from = 1 }), true)
	T.eq(t.isTestShow({ decade = 1950, open = "new" }), true)
	T.eq(t.isTestShow({ decade = 1950 }), false)
	T.eq(t.isTestShow({ welcome = true, tab = "speed" }), false)
	T.eq(t.isTestShow({ open = "new" }), false)
	T.eq(t.isTestShow(nil), false)
	T.eq(t.isTestShow("x"), false)
end)

T.test("era popup folds: a click logs one line with dev_tests on, none with it off; the fold turns either way", function()
	for _, on in ipairs({ true, false }) do
		local w = game(1950, nil, { devOff = not on })
		local t = w.ui()
		t.reset()
		w.tick()
		w.R.render("AoM_Button")
		T.truthy(t.openPopup(1950))
		local tree = popupTree(w)
		local btns = foldButtons(tree)
		T.truthy(#btns > 0, "the 1950s list a fold button")
		local lines = catchLog(function() btns[1].onClick() end)
		T.eq(count(lines, "aom_window: fold "), on and 1 or 0, table.concat(lines, "\n"))
		if on then T.eq(count(lines, "by a click (era popup 1950)"), 1, table.concat(lines, "\n")) end
		local opened = false
		for _, v in pairs(t.state().popupSel.open) do if v then opened = true end end
		T.truthy(opened, "the fold opened")
		t.reset()
	end
end)

T.test("dev_tests off: SHOW { tab } over the player's open window draws nothing again", function()
	local w = game(1985, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	T.truthy(t.open("speed"))
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	w.R.render("AoM_Window", {})
	local reads = 0
	local real = api.gui.fireGuiScriptEvent
	api.gui.fireGuiScriptEvent = function(id, name, p)
		if name == view.EV_READ then reads = reads + 1 end
		return real(id, name, p)
	end
	catchLog(function() w.R.fire(view.EV_SHOW, { tab = "era" }) end)
	api.gui.fireGuiScriptEvent = real
	T.eq(reads, 0, "no refresh")
	T.eq(t.state().sel.tab, "speed")
	t.reset()
end)

------------------------------------------------------------------------
-- one-off events (events.lua): strawberries' first coming (D-20261118-17)
------------------------------------------------------------------------

local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
local berryText = require "hummer_age_of_mobility::/features/strawberries/event_text.lua"
local berries = T.feature("strawberries")

local function uiWord(lang) return function(key) return tr(nil, key, tabs.UI[key], lang) end end

-- a game with the strawberries feature; berry: its monthly look's record
-- (auto) in the save, as if strawberries had come (nil: not yet)
local function berryGame(y, berry, opts)
	local w = game(y, { berries }, opts)
	w.state.data = w.state.data or { f = {}, v = {} }
	if berry then
		w.state.data.f.strawberries = { auto = berry }
		w.state.data.v.strawberries = 1
	end
	return w
end

-- a load: a new GUI Lua state over the same save
local function reload(w)
	w.guiState = T.mock.engineState()
	w.gui = w.script()
	w.ui().reset()
	w.R.render("AoM_Button")
end

-- closes the open popup with its own button and hands the seen command to
-- the game script; returns the command's params (nil: none sent)
local function closeByButton(w)
	local tree = popupTree(w)
	local before = #seenCommands(w)
	popButton(tree.content).onClick()
	w.R.runJoins()
	local c = seenCommands(w)[before + 1]
	if c then w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	return c and c.p
end

T.test("event: the strawberry window's data: heading, picture with its credit, background, game lines, the flavour button, no sources", function()
	local p = events.popup({ lang = "ja", ui = uiWord("ja"), event = "strawberries" })
	T.eq(p.event, "strawberries")
	T.eq(p.heading, berryText.title.ja)
	T.eq(p.title, "出来事")
	T.eq(p.image, "hummer_age_of_mobility::/features/strawberries/event_art.tga")
	T.eq(p.imageCredit, berryText.artCredit.ja)
	T.eq(#p.sections, 2)
	T.eq(p.sections[1].key, "background"); T.eq(p.sections[1].lines[1], berryText.background.ja)
	T.eq(p.sections[2].key, "systems"); T.eq(p.sections[2].label, tabs.UI.systems.ja)
	T.eq(#p.sections[2].lines, #berryText.game.ja)
	T.eq(p.button, "朝の市場に間に合わせよう！")
	-- the window shows the picture's credit only, not the source list
	T.eq(#p.sources, 0)
	T.eq(p.pending, nil)
	T.eq(events.popup({ lang = "ja", ui = uiWord("ja"), event = "strawberries", pending = "strawberries" }).pending, "strawberries")
	local en = events.popup({ lang = "en", ui = uiWord("en"), event = "strawberries" })
	T.eq(en.heading, berryText.title.en); T.eq(en.button, berryText.button.en); T.eq(en.title, "Event")
	T.eq(en.sections[2].lines[1], berryText.game.en[1])
	-- the picture is in the mod: a TGA of 720 x 405
	local f = assert(io.open(T.root .. "/content/features/strawberries/event_art.tga", "rb"))
	local h = f:read(18)
	f:close()
	T.eq(h:byte(3), 2, "uncompressed true colour")
	T.eq(h:byte(13) + h:byte(14) * 256, 720); T.eq(h:byte(15) + h:byte(16) * 256, 405)
	T.eq(h:byte(17), 24)
end)

-- Fletcher p. 59: six cars in 1887 was Thomas's service; the over 60,000 of
-- 1901 is refrigerator service as a whole, taken up by many lines (decided
-- 2026-11-18), so the text does not make the 60,000 that one service's
T.test("event: the 60,000 refrigerator cars are the service as a whole, not the first one's", function()
	local ja, en = berryText.background.ja, berryText.background.en
	T.truthy(ja:find("この方式は多くの会社や鉄道に広まり、1901年には冷蔵便の貨車が6万両を超えました。", 1, true), "ja")
	T.truthy(not ja:find("その数が6万", 1, true), "ja old")
	T.truthy(en:find("The method was taken up by many private lines and railroads, and by 1901 refrigerator service ran over 60,000 cars.", 1, true), "en")
	T.truthy(not en:find("over 60,000 were operated", 1, true), "en old")
end)

T.test("event: a replaced text: missing fields are left out, a draft's own picture path falls back to the mod's, odd input gives nil", function()
	local ui = uiWord("ja")
	local p = events.popup({ lang = "ja", ui = ui, event = "strawberries", text = { title = { ja = "題" }, art = "strawberry_event/x.png" } })
	T.eq(p.heading, "題"); T.eq(#p.sections, 0); T.eq(p.imageCredit, nil)
	T.eq(p.image, events.LIST.strawberries.art)
	T.eq(p.button, tabs.UI.close.ja)
	-- English missing: the text is the English fallback's (en), not an error
	T.eq(events.popup({ lang = "en", ui = ui, event = "strawberries", text = { title = { ja = "題", en = "T" }, game = { ja = { "a" } } } }).heading, "T")
	T.eq(events.popup({ lang = "ja", ui = ui, event = "strawberries", text = { title = {} } }), nil, "no title")
	T.eq(events.popup({ lang = "ja", ui = ui, event = "strawberries", text = "x" }) ~= nil, true, "a string text: the file's")
	T.eq(events.popup({ lang = "ja", ui = ui, event = "nope" }), nil)
	T.eq(events.popup({ lang = "ja", ui = ui }), nil)
	T.eq(events.valid(nil), false); T.eq(events.valid(1), false); T.eq(events.valid("strawberries"), true)
end)

T.test("event: due only while strawberries is on and have come, and not seen; odd slices (nil, userdata, cycles) do not raise", function()
	local on = function(id) return id == "strawberries" or nil end
	local function peekOf(s) return function() return s end end
	T.eq(events.due(on, peekOf({ auto = { announced = true } }), nil, nil), "strawberries")
	T.eq(events.due(on, peekOf({ auto = { farmEver = true } })), "strawberries", "a prototype's save")
	-- the farm stands first; the window says a town asks for them, so it
	-- waits for the demand
	T.eq(events.due(on, peekOf({ auto = { farm = 12 } })), nil, "a farm placed, no demand yet")
	T.eq(events.due(on, peekOf({ auto = { town = 3 } })), "strawberries", "a demand")
	T.eq(events.due(on, peekOf({ auto = { pending = 3 } })), nil, "only a town chosen: nothing in the game yet")
	T.eq(events.due(on, peekOf({ auto = { announced = true } }), { strawberries = true }), nil, "seen in the save")
	T.eq(events.due(on, peekOf({ auto = { announced = true } }), nil, { strawberries = true }), nil, "shown in this session")
	T.eq(events.due(function() return false end, peekOf({ auto = { announced = true } })), nil, "strawberries off")
	T.eq(events.due(function() return nil end, peekOf({ auto = { announced = true } })), nil, "not in the index")
	T.eq(events.due(on, peekOf(nil)), nil)
	T.eq(events.due(on, peekOf({ auto = "x" })), nil)
	T.eq(events.due(on, peekOf(T.mock.userdata({ 1, 2 }))), nil)
	T.eq(events.due(on, function() error("unreadable") end), nil)
	local cyc = { auto = { announced = true } }
	cyc.auto.self = cyc
	T.eq(events.due(on, peekOf(cyc), T.mock.userdata({}), "x"), "strawberries")
end)

T.test("event: 1910: the decade first, the strawberry window after it is closed, once; closing marks it seen; a load does not reopen", function()
	local w = berryGame(1910, { announced = true, farm = 7, town = 3 })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local fired = w.frame()
	T.eq(fired[view.EV_SHOW], 1)
	T.eq(t.state().popupDecade, 1910, "the decade first")
	popupTree(w)
	-- the event is due but waits while the decade is open
	for _ = 1, 3 do w.frame() end
	T.eq(t.state().popupDecade, 1910); T.eq(t.state().popupEvent, nil)
	T.eq(added(w, "AoM_EraPopup"), 1)
	T.eq(closeByButton(w).decade, 1910)
	-- then the event
	w.frame()
	T.eq(t.state().popupOpen, true)
	T.eq(t.state().popupEvent, "strawberries")
	T.eq(added(w, "AoM_EraPopup"), 2)
	local tree = popupTree(w)
	T.eq(tree.title, "出来事")
	T.truthy(hasText(tree.content, berryText.title.ja), "the heading")
	T.truthy(hasText(tree.content, berryText.artCredit.ja), "the picture's credit")
	T.eq(hasText(tree.content, "Fletcher"), false, "no source list")
	T.eq(findWidget(tree.content, "ImageView") ~= nil, true)
	-- shown in this session: no more SHOW while it is open
	T.eq(w.frame()[view.EV_SHOW], nil)
	local p = closeByButton(w)
	T.eq(p.event, "strawberries"); T.eq(p.decade, nil); T.eq(p.via, "button")
	T.eq(slice(w, "aom_window").events.strawberries, true)
	T.eq(slice(w, "aom_window").seen, 1910, "the decade mark kept")
	T.eq(w.logsWith("aom_window: event strawberries seen recorded (closed by its button)"), 1)
	-- a load: neither again
	reload(w)
	T.eq(w.frame()[view.EV_SHOW], nil)
	T.eq(added(w, "AoM_EraPopup"), 2)
	T.truthy(w.logsWith("events seen=strawberries") >= 1, "the state line says it")
	-- a second seen changes nothing
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { event = "strawberries" })
	T.eq(w.logsWith("aom_window: event strawberries seen recorded"), 1)
end)

T.test("event: closed before the save knows (read never back, or swept with all windows): again after a load, not in the same session", function()
	local w = berryGame(1912, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupEvent, "strawberries")
	-- never drawn (no read): closing sends nothing
	t.closePopup()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	T.eq(w.frame()[view.EV_SHOW], nil, "same session")
	reload(w)
	w.frame()
	T.eq(t.state().popupEvent, "strawberries", "after a load")
	-- swept with every window: not seen either
	popupTree(w)
	w.R.fire("closeAllWindows")
	popupTree(w).onClose()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	T.eq(slice(w, "aom_window").events, nil)
end)

T.test("event: a save where strawberries came before this version: shown once after the load, then never", function()
	-- 1915, the welcome and the 1910s seen long ago, the farm and demand there
	local w = berryGame(1915, { announced = true, farm = 7, town = 3, near = 4 })
	w.state.data.f.aom_window.seen = 1910
	w.state.data.f.era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1910 }
	w.state.data.v.era_and_region = 1
	local t = w.ui()
	t.reset()
	w.tick()
	T.eq(slice(w, "era_and_region").pending, nil, "no decade due")
	w.R.render("AoM_Button")
	T.eq(w.frame()[view.EV_SHOW], 1)
	T.eq(t.state().popupEvent, "strawberries")
	popupTree(w)
	T.eq(t.state().popup.pending, "strawberries")
	T.eq(closeByButton(w).event, "strawberries")
	reload(w)
	for _ = 1, 3 do T.eq(w.frame()[view.EV_SHOW], nil) end
	T.eq(added(w, "AoM_EraPopup"), 1)
end)

T.test("event: a game started late (1950): the welcome, then the 1950s, then the strawberry window", function()
	local w = berryGame(1950, nil, { fresh = true })
	local t = w.ui()
	t.reset()
	w.tick()
	-- the strawberries' first month: the farm and the demand (their record)
	w.state.data.f.strawberries = { auto = { announced = true, farm = 7, town = 3 } }
	w.state.data.v.strawberries = 1
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().open, true, "the welcome first")
	T.eq(t.state().popupOpen, false, "nothing over it")
	local win = w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	t.close("button")
	w.R.runJoins()
	for _, c in ipairs(seenCommands(w)) do w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	w.frame()
	T.eq(t.state().popupDecade, 1950, "the decade next")
	T.eq(t.state().popupEvent, nil)
	closeByButton(w)
	w.frame()
	T.eq(t.state().popupEvent, "strawberries", "the event last")
	closeByButton(w)
	T.eq(slice(w, "aom_window").events.strawberries, true)
	T.eq(slice(w, "aom_window").welcome, "seen")
	T.eq(slice(w, "aom_window").seen, 1950)
	T.truthy(win ~= nil)
end)

T.test("event: strawberries off, or not come yet: no window", function()
	local w = berryGame(1912, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	w.modParams.strawberries = 1
	w.gui = w.script()
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	for _ = 1, 3 do T.eq(w.frame()[view.EV_SHOW], nil) end
	T.eq(#w.W.added, 0)
	-- on, but strawberries not here yet (1905)
	local w2 = berryGame(1905, nil)
	w2.state.data.f.aom_window.seen = 1900
	t = w2.ui()
	t.reset()
	w2.tick()
	w2.R.render("AoM_Button")
	for _ = 1, 3 do T.eq(w2.frame()[view.EV_SHOW], nil) end
	T.eq(#w2.W.added, 0)
end)

T.test("event: a decade turning while the strawberry window is open waits for it to be closed", function()
	local w = berryGame(1919, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupEvent, "strawberries")
	popupTree(w)
	w.year = 1920
	w.tick()
	for _ = 1, 2 do w.frame() end
	T.eq(t.state().popupEvent, "strawberries", "not turned to the 1920s")
	T.eq(closeByButton(w).event, "strawberries")
	w.frame()
	T.eq(t.state().popupDecade, 1920)
	T.eq(t.state().popupEvent, nil)
	T.eq(closeByButton(w).decade, 1920)
	T.eq(slice(w, "aom_window").events.strawberries, true)
end)

T.test("event: the test event (dev_tests on) opens the strawberry window any time and marks nothing; refused with dev_tests off", function()
	local w = berryGame(1900, nil)
	w.state.data.f.aom_window.seen = 1900
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	w.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	T.eq(t.state().popupEvent, "strawberries")
	T.eq(t.state().popupTest, true)
	local tree = popupTree(w)
	T.truthy(hasText(tree.content, berryText.title.ja))
	T.eq(t.state().popup.pending, nil, "not due in 1900")
	popButton(tree.content).onClick()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0, "nothing marked")
	-- an unknown event: not opened, one line
	local added0 = #w.W.added
	w.R.fire(view.EV_SHOW, { event = "nope", test = true })
	w.R.fire(view.EV_SHOW, { event = "nope" })
	T.eq(t.state().popupOpen, false)
	T.eq(#w.W.added, added0)
	-- the test window open when the event comes for real: it counts then
	local w2 = berryGame(1912, { announced = true })
	w2.state.data.f.aom_window.seen = 1910
	t = w2.ui()
	t.reset()
	w2.tick()
	w2.R.render("AoM_Button")
	w2.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	popupTree(w2)
	w2.frame()
	T.eq(t.state().popupTest, false, "the real SHOW ends the test")
	T.eq(closeByButton(w2).event, "strawberries")
	-- dev_tests off: refused
	local off = berryGame(1912, { announced = true }, { devOff = true })
	off.state.data.f.aom_window.seen = 1910
	off.state.data.f.aom_window.events = { strawberries = true }
	t = off.ui()
	t.reset()
	off.tick()
	off.R.render("AoM_Button")
	off.frame()
	off.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	T.eq(t.state().popupOpen, false)
	T.eq(#off.W.added, 0)
end)

T.test("event: the strawberry window puts every widget it makes in its tree", function()
	for _, lang in ipairs({ "ja", "en" }) do
		local pop = events.popup({ lang = lang, ui = uiWord(lang), event = "strawberries" })
		local B = T.mock.builtin()
		local root = ui.eraPopup(B.b, pop, {}, { open = {} })
		T.eq(#B.outside(root), 0, lang .. ": " .. table.concat(B.outside(root), " | "))
		local n = 0
		eachWidget(B.tree(root), function(x) if x.w == "ImageView" and x.path == pop.image then n = n + 1 end end)
		T.eq(n, 1, "the picture")
	end
end)

T.test("event: a game line whose feature is off is left out (cargo_freshness's bonus line); the title goes through the window's words", function()
	local ui = uiWord("ja")
	local function isOnWith(fresh) return function(id) if id == "cargo_freshness" then return fresh end return true end end
	local on = events.popup({ lang = "ja", ui = ui, event = "strawberries", isOn = isOnWith(true) })
	T.eq(#on.sections[2].lines, 2)
	local off = events.popup({ lang = "ja", ui = ui, event = "strawberries", isOn = isOnWith(false) })
	T.eq(#off.sections[2].lines, 1)
	T.eq(off.sections[2].lines[1], berryText.game.ja[1])
	T.eq(#events.popup({ lang = "ja", ui = ui, event = "strawberries", isOn = isOnWith(nil) }).sections[2].lines, 1, "not in the index")
	T.eq(on.title, tabs.UI.event_title.ja)
	-- the window's title in strings.json, as every other word of the window
	local sj = assert(io.open(T.root .. "/strings.json")):read("*a")
	T.truthy(sj:find(require("hummer_age_of_mobility::/core/registry.lua").stringKey("aom_window", "event_title"), 1, true))
end)

-- a game whose company reached these milestones ({ key = { y, kmh } })
local function extraGame(y, marks, opts)
	local w = game(y, { berries, T.feature("express_fare") }, opts)
	local own = w.state.data.f.aom_window
	own.seen, own.company = math.floor(y / 10) * 10, { marks = {} }
	for key, m in pairs(marks) do own.company.marks[key] = { n = m[1], kmh = m[2], y = m[1], m = 1, d = 1, name = "Train " .. key } end
	return w
end

T.test("extra edition: after the event, one after the other by day, each once, not again after a load", function()
	local w = extraGame(1937, { limited = { 1937, 84.2 }, speed100 = { 1926, 100 } })
	w.state.data.f.strawberries = { auto = { announced = true } }
	w.state.data.v.strawberries = 1
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	for _, key in ipairs({ "strawberries", "extra_speed100", "extra_limited" }) do
		w.frame()
		T.eq(t.state().popupEvent, key)
		if key == "extra_limited" then
			local tree = popupTree(w)
			T.eq(tree.title, "号外")
			T.truthy(hasText(tree.content, "Train limited"), "the saved name: no model to ask")
			T.truthy(hasText(tree.content, "84.2"))
		end
		T.eq(closeByButton(w).event, key)
		T.eq(slice(w, "aom_window").events[key], true)
	end
	T.eq(w.frame()[view.EV_SHOW], nil)
	reload(w)
	for _ = 1, 3 do T.eq(w.frame()[view.EV_SHOW], nil) end
	T.eq(added(w, "AoM_EraPopup"), 3)
	T.truthy(w.logsWith("events seen=strawberries,extra_limited,extra_speed100") >= 1, "the state line says them")
end)

T.test("extra edition: express fares off: the speeds' only", function()
	local w = extraGame(1937, { express = { 1908, 58.6 }, speed100 = { 1926, 100 } })
	w.modParams.express_fare = 1
	w.gui = w.script()
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupEvent, "extra_speed100")
	closeByButton(w)
	T.eq(w.frame()[view.EV_SHOW], nil)
end)

T.test("records: the window's statistics tab has them from the save, the average running speed only with express fares on", function()
	for _, on in ipairs({ true, false }) do
		local w = extraGame(1937, {})
		slice(w, "aom_window").company.speed = { kmh = 100, y = 1926, m = 8, d = 14, name = "Old train", line = "Main" }
		if not on then w.modParams.express_fare = 1 end
		w.gui = w.script()
		w.tick()
		local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
		local r = tabByKey(snap, view.STATS_TAB).records
		T.eq(#r.items, on and 2 or 1)
		T.eq(r.items[1].value, "100.0"); T.eq(r.items[1].vehicle, "Old train"); T.eq(r.items[1].year, "1926年")
	end
end)

-- the era tab's buttons that open a window again, by label
local function againButtons(w)
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local out, heads = {}, {}
	for _, blk in ipairs(tabByKey(snap, "era").blocks) do
		if blk.kind == "again" then for _, r in ipairs(blk.rows) do for _, b in ipairs(r) do out[#out + 1] = b end end end
		if blk.kind == "h" then heads[blk.text] = true end
	end
	return out, heads, snap
end

T.test("opened again: a new game has neither heading; then a button per event come (by year) and edition (by day), with a click for each", function()
	local w = extraGame(1937, {})
	w.tick()
	local list, heads = againButtons(w)
	T.eq(#list, 0); T.eq(heads["出来事"], nil); T.eq(heads["号外"], nil); T.eq(heads["時代紹介"], true)
	w = extraGame(1985, { express = { 1908, 58.6 }, speed100 = { 1926, 100 } })
	w.state.data.f.strawberries = { auto = { announced = true } }
	w.state.data.v.strawberries = 1
	w.state.data.f.express_fare = { th = { year = 1985 } }
	w.state.data.v.express_fare = 1
	local snap
	list, heads, snap = againButtons(w)
	T.eq(heads["出来事"], true); T.eq(heads["号外"], true)
	local keys = {}
	for i, b in ipairs(list) do keys[i] = b.key end
	T.eq(table.concat(keys, " "), "strawberries super_express extra_express extra_speed100")
	T.eq(list[1].label, berryText.title.ja); T.eq(list[4].label, "1926年　時速100km")
	-- drawn, and every button gives its key
	local got = {}
	local tree = winOf(w.B, snap, { tab = "era", page = 1, open = {} }, { onAgain = function(key) got[#got + 1] = key end })
	eachWidget(tree, function(x) if x.w == "Button" and x.onClick and hasClass(x, "aom-decade") then x.onClick() end end)
	T.eq(table.concat(got, " "), table.concat(keys, " "))
	-- express fares off: neither theirs
	w.modParams.express_fare = 1
	w.gui = w.script()
	list = againButtons(w)
	T.eq(#list, 2); T.eq(list[2].key, "extra_speed100")
end)

T.test("opened again: the same window as the first time, no mark, no pending; the game's own SHOW of it waits and still comes", function()
	local w = extraGame(1937, { limited = { 1937, 84.2 } })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	-- pressed before it opened by itself
	w.R.fire(view.EV_SHOW, { event = "extra_limited", again = true })
	T.eq(t.state().popupEvent, "extra_limited"); T.eq(t.state().popupAgain, true)
	popupTree(w)
	local first = t.state().popup
	T.eq(first.pending, nil)
	w.frame()
	T.eq(t.state().popupAgain, true, "the SHOW waits")
	T.eq(closeByButton(w), nil, "nothing marked")
	T.eq(slice(w, "aom_window").events, nil)
	w.frame()
	T.eq(t.state().popupEvent, "extra_limited"); T.eq(t.state().popupAgain, false)
	popupTree(w)
	T.eq(t.state().popup.pending, "extra_limited")
	-- its button over the one open by itself changes nothing
	w.R.fire(view.EV_SHOW, { event = "extra_limited", again = true })
	T.eq(t.state().popupAgain, false)
	T.eq(closeByButton(w).event, "extra_limited")
	-- after that: the same again, the marks as they were
	w.R.fire(view.EV_SHOW, { event = "extra_limited", again = true })
	popupTree(w)
	T.truthy(view.same(t.state().popup, first), "the same content")
	T.eq(closeByButton(w), nil)
	T.eq(slice(w, "aom_window").events.extra_limited, true)
	T.eq(w.frame()[view.EV_SHOW], nil)
	-- one that has not come: no window
	local n = #w.W.added
	w.R.fire(view.EV_SHOW, { event = "extra_super", again = true })
	T.eq(#w.W.added, n); T.eq(t.state().popupOpen, false)
end)

T.test("opened again: each of the four events: no pending, no mark, and its own opening still comes", function()
	local w = game(1990, { berries, T.feature("express_fare"), T.feature("ship_rework"), T.feature("vehicle_emissions") })
	local own = w.state.data.f.aom_window
	own.seen = 1990
	local slices = { strawberries = { auto = { announced = true } }, express_fare = { th = { year = 1990 } }, ship_rework = { year = 1990 }, vehicle_emissions = { year = 1990 } }
	local t = w.ui()
	t.reset()
	w.tick()
	for id, s in pairs(slices) do w.state.data.f[id], w.state.data.v[id] = s, 1 end
	w.R.render("AoM_Button")
	for _, key in ipairs(events.ORDER) do
		w.R.fire(view.EV_SHOW, { event = key, again = true })
		T.eq(t.state().popupEvent, key)
		popupTree(w)
		T.eq(t.state().popup.pending, nil, key)
		T.eq(closeByButton(w), nil, key .. ": nothing marked")
		T.eq((slice(w, "aom_window").events or {})[key], nil)
		w.frame()
		T.eq(t.state().popupEvent, key, "by itself")
		popupTree(w)
		T.eq(t.state().popup.pending, key)
		-- another one over it by its button takes nothing from it
		w.R.fire(view.EV_SHOW, { event = events.ORDER[1], again = true })
		T.eq(closeByButton(w).event, key)
		T.eq(slice(w, "aom_window").events[key], true)
	end
end)

T.test("reading's figures: the test event sets them to zero, only with dev_tests on", function()
	for _, off in ipairs({ false, true }) do
		local w = extraGame(1937, {}, { devOff = off })
		slice(w, "aom_window").company.look = { at = 1, maxMs = 9, looks = 4, us = 5 }
		w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_LOOK_RESET, {})
		T.eq(slice(w, "aom_window").company.look.maxMs, off and 9 or nil)
	end
	local listed = false
	for _, n in ipairs(devTests.RELAYED) do listed = listed or n == view.EV_LOOK_RESET end
	T.truthy(listed)
end)

T.test("opened again: over a window open by itself, that one is still marked seen when it closes", function()
	local w = extraGame(1937, { speed100 = { 1926, 100 }, limited = { 1937, 84.2 } })
	slice(w, "aom_window").events = { extra_speed100 = true }
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	popupTree(w)
	T.eq(t.state().popupEvent, "extra_limited")
	w.R.fire(view.EV_SHOW, { event = "extra_speed100", again = true })
	T.eq(t.state().popupEvent, "extra_speed100")
	T.eq(closeByButton(w).event, "extra_limited")
end)

T.test("extra edition: the test event shows any one with sample figures and marks nothing; refused with dev_tests off", function()
	local w = extraGame(1900, {})
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	for _, key in ipairs({ "extra_express", "extra_speed300" }) do
		w.R.fire(view.EV_SHOW, { event = key, test = true, picture = false })
		T.eq(t.state().popupEvent, key)
		local tree = popupTree(w)
		T.eq(tree.title, "号外")
		T.eq(t.state().popup.paper.form, "figures")
		T.eq(t.state().popup.pending, nil)
		popButton(tree.content).onClick()
		w.R.runJoins()
	end
	-- names of the test's own; what is no text is left out
	local names = { event = "extra_express", test = true, picture = false, vehicle = "A very long name", line = "From here - To there" }
	w.R.fire(view.EV_SHOW, names)
	popupTree(w)
	T.eq(t.state().popup.paper.vehicle, "A very long name"); T.eq(t.state().popup.paper.line, "From here - To there")
	-- cut for the player's text size: more of a long one at the small one
	local shown = {}
	for i, class in ipairs({ 0, 2 }) do
		api.util.getFontScaleClass = function() return class end
		w.R.fire(view.EV_SHOW, { event = "extra_express", test = true, picture = false, line = ("Main line "):rep(30) })
		popupTree(w)
		shown[i] = t.state().popup.paper.line
		T.eq(shown[i]:sub(-3), "…")
	end
	api.util.getFontScaleClass = nil
	T.truthy(#shown[1] > #shown[2] + 10, #shown[1] .. " " .. #shown[2])
	w.R.fire(view.EV_SHOW, { event = "extra_express", test = true, picture = false, vehicle = {}, line = 5 })
	popupTree(w)
	T.eq(t.state().popup.paper.vehicle, "Train"); T.eq(t.state().popup.paper.line, "London - Manchester")
	T.eq(#seenCommands(w), 0)
	T.eq(next(slice(w, "aom_window").company.marks), nil)
	-- the names do nothing in a game with the test tools off: refused, and
	-- the edition due opens with its own
	local off = extraGame(1908, { express = { 1908, 58 } }, { devOff = true })
	t = off.ui()
	t.reset()
	off.tick()
	off.R.render("AoM_Button")
	off.R.fire(view.EV_SHOW, names)
	T.eq(t.state().popupOpen, false)
	off.frame()
	T.eq(t.state().popupEvent, "extra_express")
	popupTree(off)
	T.truthy(t.state().popup.paper.vehicle ~= names.vehicle and t.state().popup.paper.line ~= names.line)
end)

T.test("event: Esc closes the strawberry window and marks it seen; the test hide marks nothing", function()
	local w = berryGame(1912, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	popupTree(w)
	-- hidden by the test event: nothing, and it comes again after a load
	w.R.fire(view.EV_HIDE, { popup = true })
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	reload(w)
	w.frame()
	T.eq(t.state().popupEvent, "strawberries")
	popupTree(w)
	w.R.inputActions.IA_CLOSE_TOPMOST_WINDOW.action()
	w.R.runJoins()
	local c = seenCommands(w)[1]
	T.eq(c.p.event, "strawberries"); T.eq(c.p.via, "esc")
end)

T.test("event: turned to a decade from the AoM window's decade button, the strawberry window still counts as shown when closed", function()
	local w = berryGame(1912, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	w.state.data.f.era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1910 }
	w.state.data.v.era_and_region = 1
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	popupTree(w)
	T.eq(t.openPopup(1900), true)
	T.eq(t.state().popupDecade, 1900); T.eq(t.state().popupEvent, nil)
	local p = closeByButton(w)
	T.eq(p.event, "strawberries"); T.eq(p.decade, nil)
	T.eq(slice(w, "aom_window").events.strawberries, true)
end)

T.test("event: the test event over a real decade, or ended by a decade's SHOW, never marks the strawberry event seen", function()
	-- (a) over the 1910s popup opened by itself, with the event due
	local w = berryGame(1910, { announced = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	popupTree(w)
	T.eq(t.state().popupDecade, 1910)
	w.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	popupTree(w)
	T.eq(t.state().popupEvent, "strawberries")
	T.eq(t.state().popup.pending, nil, "the test's read asks for no mark")
	local p = closeByButton(w)
	T.eq(p.decade, 1910, "the decade was real")
	T.eq(p.event, nil)
	T.eq(slice(w, "aom_window").events, nil)
	-- the real one still comes after
	w.frame()
	T.eq(t.state().popupEvent, "strawberries")
	T.eq(t.state().popupTest, false)
	-- (b) a test window that a decade's real SHOW ends
	-- (the 1910s due on the next look: the 1900s recorded)
	local w2 = berryGame(1912, { announced = true })
	w2.state.data.f.aom_window.seen = 1900
	w2.state.data.f.era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1900 }
	w2.state.data.v.era_and_region = 1
	t = w2.ui()
	t.reset()
	w2.R.render("AoM_Button")
	w2.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	popupTree(w2)
	T.eq(t.state().popup.pending, nil)
	w2.tick()
	T.eq(slice(w2, "era_and_region").pending.decade, 1910)
	w2.frame()
	T.eq(t.state().popupDecade, 1910, "the test view gives way to the real decade")
	T.eq(t.state().popupTest, false)
	local q = closeByButton(w2)
	T.eq(q.decade, 1910); T.eq(q.event, nil, "the event was only the test's")
	T.eq(slice(w2, "aom_window").events, nil)
end)

-- D-20261119-07: the prospecting row points at the Prospecting tab only
-- while industry_closure (the attraction) is on
T.test("pollution tab: vanilla prospecting's row follows the attraction's switch", function()
	local function textFor(lang, closureOn)
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end,
			featureName = function(id) return T.feature(id).name end,
			optionLabel = function() return "x" end,
			optionValue = function(id, key)
				if id == "industry_closure" and key == "enabled" then return closureOn end
			end }))
		return ruleText(tabByKey(snap, "pollution"), "prospecting_off")
	end
	local function has(text, str) return text:find((str:gsub("%s", "")), 1, true) end
	local on = textFor("ja", true)
	T.truthy(has(on, "バニラの資源調査→会社報酬から外れます。原料の産業は、費用を払って誘致できます"), on)
	local off = textFor("ja", false)
	T.truthy(has(off, "バニラの資源調査→なくします。原料の産業は、バニラが自然に出すものだけになります"), off)
	T.eq(off:find("費用を払って", 1, true), nil, off)
	T.truthy(has(textFor("en", true), "Vanilla's prospecting"))
	T.truthy(has(textFor("en", true), "Taken out of the company rewards. Raw industries can be attracted for money"))
	local offEn = textFor("en", false)
	T.truthy(has(offEn, "Gone; the only new raw industries are the ones vanilla places by itself"), offEn)
	T.eq(has(offEn, "for money"), nil, offEn)
	-- unknown (the params unreadable): the main line
	T.truthy(has(textFor("ja", nil), "費用を払って誘致できます"))
	for _, t in ipairs({ on, off }) do T.eq(t:find("{1}", 1, true), nil, t) end
end)

-- the attraction's rows take the dialog's days and the next attraction's
-- years in this game's calendar; the setting's years as chosen
T.test("pollution tab: the attraction's days and years follow the calendar as the dialog's do", function()
	local function textFor(lang, attract)
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end,
			featureName = function(id) return T.feature(id).name end,
			optionLabel = function() return "4" end,
			optionValue = function() return true end,
			attract = attract }))
		return ruleText(tabByKey(snap, "pollution"), "industry_closure")
	end
	local def = textFor("ja", nil)
	T.truthy(def:find("30〜45日ほどで", 1, true), def)
	T.truthy(def:find("建ってから5年たつと", 1, true), def)
	T.truthy(def:find("生産能力の4年分", 1, true), def)
	T.eq(def:find("待ち時間", 1, true), nil, "closures' wait line gone")
	-- a calendar 4 times slower: the dialog's days, 1.25 years to one decimal
	local slow = textFor("ja", { days = { 8, 11 }, years = 1.25 })
	T.truthy(slow:find("8〜11日ほどで", 1, true), slow)
	T.truthy(slow:find("建ってから1.3年たつと", 1, true), slow)
	T.truthy(slow:find("生産能力の4年分", 1, true), "the setting's years not converted")
	local fast = textFor("en", { days = { 60, 90 }, years = 10 })
	T.truthy(fast:find("about60–90days", 1, true), fast)
	T.truthy(fast:find("attracted10yearsafter", 1, true), fast)
	for _, t in ipairs({ def, slow, fast }) do T.eq(t:find("{%d}"), nil, t) end
	T.eq(view.attractNumbers({ attract = { years = 0 / 0 } })[3], "5")
	-- the years' decimal mark in the player's language
	for lang, want in pairs({ en = "2.5", de = "2,5" }) do
		T.eq(view.attractNumbers({ lang = lang, attract = { years = 2.5 } })[3], want)
		local s = textFor(lang, { days = { 8, 11 }, years = 2.5 })
		T.truthy(s:find(want, 1, true), lang .. ": " .. s)
	end
end)

T.test("pollution tab: the automatic extension's row names the speed as chosen, and \"Stop\" has its own line (D-20261118-23)", function()
	local ext = T.feature("industry_auto_extend_off")
	local values = ext.params[1].values
	local function snapFor(lang, v, on)
		return view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function(id) if id == "industry_auto_extend_off" then return on end return true end,
			featureName = function(id) return T.feature(id).name end,
			optionLabel = function(id, key)
				if id == "industry_auto_extend_off" and key == "speed" then return v[lang] end
				return "x"
			end,
			optionValue = function(id, key)
				if id == "industry_auto_extend_off" and key == "speed" then return v.value end
			end }))
	end
	local function has(text, s) return text:find((s:gsub("%s", "")), 1, true) end
	for i, v in ipairs(values) do
		for _, lang in ipairs({ "ja", "en" }) do
			local text = ruleText(tabByKey(snapFor(lang, v, true), "pollution"), "industry_auto_extend_off")
			T.eq(text:find("{1}", 1, true), nil)
			local stop = v.value == 0
			if lang == "ja" then
				if stop then
					T.truthy(text:find("産業の自動拡張→設定で「止める」にしているので、自動では拡張しません。育てるのは増産と在庫の増強です", 1, true), text)
					T.eq(text:find("確率で1レベル上がります", 1, true), nil, text)
				else
					T.truthy(has(text, "産業の自動拡張→設定の間隔（今は「" .. v.ja .. "」）ごとに、確率で1レベル上がります。よく運ばれる産業ほど、上がりやすくなります"), i .. ": " .. text)
				end
				-- no row that only says closures happen as in vanilla (D-20261225-12)
				T.eq(text:find("閉鎖", 1, true), nil, text)
				T.eq(text:find("速さは設定で「", 1, true), nil, "the old row")
			else
				if stop then
					T.truthy(has(text, 'Set to "Stop": industries do not extend on their own; they grow through the output boost and storage'), text)
					T.eq(has(text, "may go up a level"), nil, text)
				else
					T.truthy(has(text, 'At each interval of the setting (now "' .. v.en .. '"), an industry may go up a level by chance. The better it is served, the likelier it is'), i .. ": " .. text)
				end
			end
		end
		-- off: still shown as the setting stands (what the feature would use),
		-- the same line as on
		local off = ruleText(tabByKey(snapFor("ja", v, false), "pollution"), "industry_auto_extend_off")
		T.eq(off, ruleText(tabByKey(snapFor("ja", v, true), "pollution"), "industry_auto_extend_off"))
		T.eq(off:find("{1}", 1, true), nil, off)
	end
	-- the feature's own setting labels name vanilla's interval
	T.eq(values[1].ja, "バニラと同じ（0.5年ごと）")
	-- no tab or intro text still says industries never extend by themselves
	for k, s in pairs(f.strings) do
		for _, w in ipairs({ "自動的には大きくなりません", "止めます。産業を育てるのはプレイヤーだけ", "廃止しました" }) do
			T.eq(s.ja:find(w, 1, true), nil, k .. ": " .. w)
		end
		T.eq(s.en:find("Stopped: only the player grows industries", 1, true), nil, k)
	end
end)

------------------------------------------------------------------------
-- the background's small headings (D-20261119-09)

-- a tab's background as "#heading" / "id or first words" in order
local function bgOutline(tab)
	local out = {}
	for _, b in ipairs(tab.blocks) do
		if b.kind == "sub" and b.under == nil or b.kind == "sub" and b.under == "bg_" .. tab.key then out[#out + 1] = "#" .. b.text
		elseif b.kind == "why" then
			local id
			for k, t in pairs(tabs.BACKGROUNDS.TEXTS) do if t.ja == b.text then id = k end end
			out[#out + 1] = id or "own"
		elseif b.kind == "h" and b.text ~= "背景" and #out > 0 then break end
	end
	return table.concat(out, " ")
end

T.test("background headings: each tab's headings and paragraphs in the decided order", function()
	local snap = allSnap()
	T.eq(bgOutline(tabByKey(snap, "speed")), "#時代とともに縮む「当たり前の時間」 own #速さに報いる仕組み S-B1 #期待速度の決め方 S-B2 own #特急料金 own E-B6")
	T.eq(bgOutline(tabByKey(snap, "pollution")), "#時代とともに上がる公害の感度 own #産業の公害と育て方 P-B2 P-B1 #車両と駅 P-B3 #そのほかの公害対策 P-B6 P-B7")
	T.eq(bgOutline(tabByKey(snap, "growth")), "#速さで育つ町 G-W1 #人口ではなく貨物で育つ G-B1")
	T.eq(bgOutline(tabByKey(snap, "economy")), "#インフレと人件費 E-B7 E-B1 E-B2 #運賃 E-B3 E-B9 #車両の経年劣化 E-B4 #船と港 E-B8")
	T.eq(bgOutline(tabByKey(snap, "era")), "#移り変わる当たり前 own R-B1 #時代紹介 R-B2")
	-- English headings
	local en = allSnap({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end })
	local subs = {}
	for _, b in ipairs(tabByKey(en, "speed").blocks) do if b.kind == "sub" then subs[#subs + 1] = b.text end end
	T.eq(subs[1], "Shrinking 'normal' journey times"); T.eq(subs[2], "Rewarding speed"); T.eq(subs[3], "How the expected speed is set")
	-- the welcome's page with a background paragraph has no headings over
	-- it (page 2's small headings stand over its rule rows)
	local withBg = 0
	for i, p in ipairs(tabs.INTRO.pages) do
		local bg, sub = false, false
		for _, q in ipairs(p.paras) do bg = bg or q.bg ~= nil; sub = sub or q.sub ~= nil end
		if bg then withBg = withBg + 1; T.eq(sub, false, "page " .. i) end
	end
	T.eq(withBg, 1)
end)

T.test("background headings: a heading whose paragraphs are all off goes; one with any left stays", function()
	local function off(ids) return allSnap({ isOn = function(id) if ids[id] then return nil end return true end }) end
	-- the subsidy's heading and E-B5 are gone for good (D-20261126-21)
	local eco = bgOutline(tabByKey(allSnap(), "economy"))
	T.eq(eco:find("公共交通への補助", 1, true), nil); T.eq(eco:find("E-B5", 1, true), nil)
	-- no express_fare: the fares heading stays for E-B3 and E-B9
	eco = bgOutline(tabByKey(off({ express_fare = true }), "economy"))
	T.truthy(eco:find("#運賃 E-B3 E-B9 #", 1, true), eco)
	-- no cargo base charge: E-B9 goes, E-B3 keeps the heading
	eco = bgOutline(tabByKey(off({ cargo_base_fare = true }), "economy"))
	T.truthy(eco:find("#運賃 E-B3 #", 1, true), eco)
	-- and the speed tab's express fares heading goes with its paragraphs
	local sp = bgOutline(tabByKey(off({ express_fare = true }), "speed"))
	T.eq(sp:find("特急料金", 1, true), nil, sp); T.eq(sp:find("E-B6", 1, true), nil, sp)
	-- no vehicle emissions: 車両と駅 goes, the next heading follows P-B1
	local pol = bgOutline(tabByKey(off({ vehicle_emissions = true, station_emissions = true }), "pollution"))
	T.truthy(pol:find("P-B1 #そのほかの公害対策", 1, true), pol)
	-- nothing on: no heading at all, no background part
	local none = view.snapshot(input({ isOn = function() return nil end }))
	for _, key in ipairs({ "speed", "pollution", "economy" }) do
		local t = tabByKey(none, key)
		if t then for _, b in ipairs(t.blocks) do T.truthy(not (b.kind == "h" and b.text == "背景") or #blocks(t, "why") > 0, key) end end
	end
end)

T.test("background headings: BG_SHOWN counts paragraphs only; the fold comes after the third, with the next heading under it", function()
	local eco = tabByKey(allSnap(), "economy")
	T.eq(tabs.BG_SHOWN.economy, 3)
	local seq, more = {}, nil
	for _, b in ipairs(eco.blocks) do
		if b.kind == "more" and b.key == "bg_economy" then more = b; seq[#seq + 1] = "more" end
		if b.kind == "why" then seq[#seq + 1] = b.under and "why_" or "why" end
		if b.kind == "sub" and (b.under == "bg_economy" or b.text == "インフレと人件費") then seq[#seq + 1] = b.under and "sub_" or "sub" end
	end
	T.eq(table.concat(seq, " "), "sub why why why more sub_ why_ why_ sub_ why_ sub_ why_")
	T.eq(more.more, "あと 4 段落", "headings are not counted")
	-- the fold drawn: closed, three paragraphs and one heading; open, all
	local snap = allSnap()
	local function count(sel)
		local w, s = 0, 0
		for _, c in ipairs(pageOf(snap, sel)) do
			local cl = classesOf(c)[1]
			if cl == "aom-why" then w = w + 1 elseif cl == "aom-subtitle" then s = s + 1 end
		end
		return w, s
	end
	local w, s = count({ tab = "economy" })
	T.eq(w, 3)
	T.eq(s, 1, "only the first heading outside the fold")
	local w2 = count({ tab = "economy", open = { bg_economy = true } })
	T.eq(w2, 7)
	-- every widget made is placed, folded and open, on every rule tab
	for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
		for _, sel in ipairs({ { tab = key }, { tab = key, open = { ["bg_" .. key] = true } } }) do
			local _, lost = gameRender(function(b) return winOf(b, snap, sel, {}) end)
			T.eq(#lost, 0, key .. ": " .. table.concat(lost, " | "))
		end
	end
end)

T.test("background headings: in F.strings as tab_<key>_bgsub<i>; own paragraph keys unchanged", function()
	T.eq(f.strings.tab_speed_bgsub1.ja, "時代とともに縮む「当たり前の時間」")
	T.eq(f.strings.tab_speed_bgsub3.en, "How the expected speed is set")
	T.eq(f.strings.tab_pollution_bgsub4.ja, "そのほかの公害対策")
	T.eq(f.strings.tab_economy_bgsub2.en, "Fares")
	T.eq(f.strings.tab_era_bgsub1.ja, "移り変わる当たり前"); T.eq(f.strings.tab_era_bgsub1.en, "Changing norms")
	T.eq(f.strings.tab_era_bgsub2.ja, "時代紹介")
	T.eq(f.strings.tab_growth_bgsub2.en, "Growth by cargo, not population")
	T.eq(f.strings.tab_speed_bgsub4.ja, "特急料金")
	T.eq(f.strings.tab_speed_why4, nil, "speed has three paragraphs of its own")
	T.truthy(f.strings.tab_speed_why3.ja:find("バニラの運賃は乗った距離で決まり", 1, true))
	T.eq(f.strings.tab_economy_why1, nil, "economy has none of its own")
	-- strings.json carries them for translators
	local js = assert(io.open(T.root .. "/strings.json")):read("*a")
	T.truthy(js:find("aom_window__s__tab_speed_bgsub1", 1, true))
	T.truthy(js:find("aom_window__s__tab_era_bgsub2", 1, true))
end)

------------------------------------------------------------------------
-- the fanfare (D-20261119-06): as the era popup opens or turns to another
-- decade or event, not on a redraw or a read again of the same one; not
-- from the AoM window's decade buttons (D-20261210-02)
------------------------------------------------------------------------

local FANFARE_RES = "hummer_age_of_mobility::/features/aom_window/sound/aom_window_sfx.gres"
local FANFARE_FILES = { "resolved:aom_era_fanfare.wav" }

-- api.gui.sound and api.gui.genericRep for w (game() leaves them out, so
-- every other test runs without them); returns the list of plays
local function withSound(w)
	local plays = { gets = 0 }
	api.gui.sound = { playRandomSoundEffect = function(paths) plays[#plays + 1] = paths end }
	api.gui.genericRep = {
		find = function(name) return name == FANFARE_RES and 7 or -1 end,
		get = function(id)
			plays.gets = plays.gets + 1
			if id ~= 7 then error("no resource " .. tostring(id)) end
			return { data = { EraPopup = FANFARE_FILES } }
		end,
	}
	return plays
end

T.test("fanfare: once as the popup opens, not again on its redraws or the decade's SHOW every second; again for another decade and on a new opening", function()
	local w = game(1900)
	local plays = withSound(w)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupDecade, 1900)
	T.eq(#plays, 1, "opened by the new decade")
	T.eq(plays[1], FANFARE_FILES, "the gres's EraPopup list")
	T.eq(plays.gets, 1)
	-- drawn, re-read, turned to the front by the same decade: no sound
	popupTree(w)
	popupTree(w)
	for _ = 1, 3 do w.frame() end
	T.truthy(t.openPopup(1900))
	T.eq(#plays, 1, "the same decade again")
	-- another decade (openPopup as the GUI script's SHOW calls it; the AoM
	-- window's decade buttons are quiet, D-20261210-02) turns it: once
	T.truthy(t.openPopup(1910))
	T.eq(#plays, 2)
	T.eq(plays.gets, 1, "the resource looked up once")
	popupTree(w)
	T.eq(#plays, 2)
	-- closed, then opened again: a new window, so it rings
	t.closePopup("button")
	T.truthy(t.openPopup(1910))
	T.eq(#plays, 3)
	-- not shown (no window container): no sound
	t.closePopup("button")
	w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() return nil end }
	T.eq(t.openPopup(1920), false)
	T.eq(#plays, 3)
end)

T.test("fanfare: the strawberry window rings as it opens and as it turns a decade's popup into the event; the test views ring too", function()
	local w = berryGame(1912, { announced = true })
	w.state.data.f.aom_window.seen = 1910
	local plays = withSound(w)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupEvent, "strawberries")
	T.eq(#plays, 1)
	-- the GUI script asks again every second until it hears "shown"
	for _ = 1, 3 do w.frame() end
	popupTree(w)
	T.eq(#plays, 1)
	-- turned to a decade and back to the event: each a new content
	T.truthy(t.openPopup(1900))
	T.eq(#plays, 2)
	T.truthy(t.openPopup(nil, "strawberries"))
	T.eq(#plays, 3)
	-- the test event over the same event: the same content, quiet
	w.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	T.eq(#plays, 3)
	-- the test event opening a window, and the era popup's test view
	t.closePopup("button")
	w.R.fire(view.EV_SHOW, { event = "strawberries", test = true })
	T.eq(#plays, 4)
	t.closePopup("button")
	w.R.fire(view.EV_SHOW, { decade = 1900, from = 2 })
	T.eq(t.state().popupDecade, 1900)
	T.eq(#plays, 5)
	-- the same decade's test view again (another part): the same content
	w.R.fire(view.EV_SHOW, { decade = 1900, from = 3 })
	T.eq(#plays, 5)
end)

T.test("fanfare: no sound API or no resource leaves the popup opening as before, with one log line", function()
	-- game() has no api.gui.sound and no api.gui.genericRep
	local w = game(1900)
	local t = w.ui()
	t.reset()
	T.truthy(t.openPopup(1900))
	T.eq(t.state().popupOpen, true)
	T.truthy(t.openPopup(1910))
	t.closePopup("button")
	T.truthy(t.openPopup(1920))
	T.eq(w.logsWith("fanfare not played"), 1, "the first failure only")
	-- the resource not found (find -1, get errors): still opens
	local w2 = game(1900)
	local plays = withSound(w2)
	api.gui.genericRep.find = function() return -1 end
	t = w2.ui()
	t.reset()
	T.truthy(t.openPopup(1900))
	T.eq(t.state().popupOpen, true)
	T.eq(#plays, 0)
	T.eq(plays.gets, 0, "-1 is not handed to get")
	T.eq(w2.logsWith("fanfare not played"), 1)
	-- an empty list: not played, still opens
	local w5 = game(1900)
	local plays5 = withSound(w5)
	api.gui.genericRep.get = function() return { data = { EraPopup = {} } } end
	t = w5.ui()
	t.reset()
	T.truthy(t.openPopup(1900))
	T.eq(#plays5, 0)
	T.eq(w5.logsWith("no EraPopup files"), 1)
	-- playRandomSoundEffect itself failing: still opens
	local w3 = game(1900)
	withSound(w3)
	api.gui.sound.playRandomSoundEffect = function() error("no audio device") end
	t = w3.ui()
	t.reset()
	T.truthy(t.openPopup(1900))
	T.eq(t.state().popupOpen, true)
	T.eq(w3.logsWith("no audio device"), 1)
	-- no api.gui.sound table at all, but the resource found: still opens
	local w4 = game(1900)
	withSound(w4)
	api.gui.sound = nil
	t = w4.ui()
	t.reset()
	T.truthy(t.openPopup(1900))
	T.eq(w4.logsWith("fanfare not played"), 1)
end)

-- the era tab's decade buttons of the AoM window, opened on it (as the
-- popup test above clicks them)
local function eraDecadeButtons(w, t)
	t.open("era")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local page = winScroll(w.R.render("AoM_Window", {})).content.layout
	local buttons = {}
	for _, c in ipairs(page.children) do
		if c.w == "BoxLayout" then
			for _, x in ipairs(c.children) do if x.w == "Button" then buttons[#buttons + 1] = x end end
		end
	end
	return buttons
end

T.test("fanfare: quiet from the AoM window's decade buttons, opening or turning; a decade's own SHOW over it still rings (D-20261210-02)", function()
	local w = game(1934)
	local plays = withSound(w)
	local t = w.ui()
	t.reset()
	w.tick()
	-- the 1930s seen already: no popup by itself
	w.state.data.f.aom_window.seen = 1930
	w.state.data.f.era_and_region.recordedYear = 1900
	w.R.render("AoM_Button")
	T.eq(w.frame()[view.EV_SHOW], nil)
	local buttons = eraDecadeButtons(w, t)
	T.eq(#buttons, 4, "1900s to 1930s")
	-- opened by a button: no sound
	buttons[2].onClick()
	T.eq(t.state().popupOpen, true)
	T.eq(t.state().popupDecade, 1910)
	T.eq(#plays, 0, "opened from a decade button")
	popupTree(w)
	-- turned by another button while open: no sound
	buttons[1].onClick()
	T.eq(t.state().popupDecade, 1900)
	T.eq(#plays, 0, "turned by a decade button")
	-- a decade's own SHOW over the popup a button opened: rings, as before
	w.R.fire(view.EV_SHOW, { decade = 1930 })
	T.eq(t.state().popupDecade, 1930)
	T.eq(#plays, 1, "turned by the decade's SHOW")
	-- the same SHOW every second: the same content, quiet
	w.R.fire(view.EV_SHOW, { decade = 1930 })
	T.eq(#plays, 1)
	-- closed, then a button opens it again: still quiet
	t.closePopup("button")
	buttons[3].onClick()
	T.eq(t.state().popupDecade, 1920)
	T.eq(#plays, 1, "a new opening from a decade button")
end)

T.test("fanfare: the popup a new decade opened by itself rings once; a decade button turning it to another decade is quiet (D-20261210-02)", function()
	local w = game(1934)
	local plays = withSound(w)
	local t = w.ui()
	t.reset()
	-- the 1920s seen, the year in the 1930s: the GUI script's SHOW opens
	-- the 1930s; the region recorded in 1900, so the 1900s to 1930s have
	-- buttons
	w.state.data = { f = { era_and_region = { region = "europe", setting = "auto", recordedYear = 1900, decade = 1920 }, aom_window = { welcome = "seen", seen = 1920 } }, v = { era_and_region = 1, aom_window = 1 } }
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupDecade, 1930)
	T.eq(#plays, 1, "opened by the new decade")
	popupTree(w)
	local buttons = eraDecadeButtons(w, t)
	T.eq(#buttons, 4)
	buttons[1].onClick()
	T.eq(t.state().popupDecade, 1900)
	T.eq(#plays, 1, "turned by a decade button")
	-- the GUI script's reads and SHOWs after it: nothing turns, no sound
	for _ = 1, 3 do w.frame() end
	popupTree(w)
	T.eq(#plays, 1)
end)

T.test("fanfare: the gres is base's gui_res shape with EraPopup naming the wav next to it; the wav is 48 kHz 16-bit PCM", function()
	local dir = T.root .. "/content/features/aom_window/sound/"
	local resolved = {}
	local env = setmetatable({ resolve = function(n) resolved[#resolved + 1] = n return "resolved:" .. n end }, { __index = _G })
	local chunk = assert(loadfile(dir .. "aom_window_sfx.gres.lua"))
	setfenv(chunk, env)
	chunk()
	local d = env.data()
	T.eq(d.type, "gui_res")
	T.eq(type(d.data.EraPopup), "table")
	T.eq(#d.data.EraPopup, 1)
	T.eq(d.data.EraPopup[1], "resolved:aom_era_fanfare.wav")
	T.eq(resolved[1], "aom_era_fanfare.wav")
	-- the name is the mod's id and the file's place under content/, less ".lua"
	local modId = assert(io.open(T.root .. "/mod.json")):read("*a"):match('"modId"%s*:%s*"([^"]+)"') or "hummer_age_of_mobility"
	T.eq(FANFARE_RES, modId .. "::/features/aom_window/sound/aom_window_sfx.gres")
	T.truthy(io.open(T.root .. "/content" .. FANFARE_RES:match("::(.*)$") .. ".lua"), "the gres file the name points at")
	-- window.script.lua finds it by this name
	local src = assert(io.open(T.root .. "/content/features/aom_window/window.script.lua")):read("*a")
	T.truthy(src:find('"' .. FANFARE_RES .. '"', 1, true))
	-- the wav: RIFF/WAVE, PCM, stereo, 48000 Hz, 16 bit (as base's sounds)
	local fh = assert(io.open(dir .. "aom_era_fanfare.wav", "rb"))
	local h = fh:read(44)
	fh:close()
	local function u16(i) return h:byte(i) + h:byte(i + 1) * 256 end
	local function u32(i) return u16(i) + u16(i + 2) * 65536 end
	T.eq(h:sub(1, 4), "RIFF"); T.eq(h:sub(9, 16), "WAVEfmt ")
	T.eq(u16(21), 1, "PCM"); T.eq(u16(23), 2, "stereo")
	T.eq(u32(25), 48000); T.eq(u16(35), 16)
end)

------------------------------------------------------------------------
-- one-off events: the super express tier's opening (D-20261121-01)
------------------------------------------------------------------------

local superText = require "hummer_age_of_mobility::/features/express_fare/event_text.lua"
local expressModel = require "hummer_age_of_mobility::/features/express_fare/model.lua"

T.test("event super_express: due from express_fare's 1981 rating while it is on, once; odd slices do not raise", function()
	local on = function(id) return id == "express_fare" or nil end
	local function peekOf(s) return function() return s end end
	T.eq(events.valid("super_express"), true)
	T.eq(events.due(on, peekOf({ th = { year = 1981 } })), "super_express")
	T.eq(events.due(on, peekOf({ th = { year = 2010 } })), "super_express", "a game started later")
	T.eq(events.due(on, peekOf({ th = { year = 1980 } })), nil, "1980: not yet")
	T.eq(events.due(on, peekOf({ th = { year = expressModel.SUPER_YEAR - 1 } })), nil)
	T.eq(events.due(on, peekOf({ th = {} })), nil, "no year")
	T.eq(events.due(on, peekOf({})), nil, "never rated (or switched off: the slice emptied)")
	T.eq(events.due(on, peekOf(nil)), nil)
	T.eq(events.due(on, peekOf({ th = "x" })), nil)
	T.eq(events.due(on, peekOf(T.mock.userdata({ 1 }))), nil)
	local cyc = { th = { year = 1985 } }
	cyc.th.self = cyc
	T.eq(events.due(on, peekOf(cyc)), "super_express")
	T.eq(events.due(function() return false end, peekOf({ th = { year = 1990 } })), nil, "express_fare off")
	T.eq(events.due(function() return nil end, peekOf({ th = { year = 1990 } })), nil, "not in the index")
	T.eq(events.due(on, peekOf({ th = { year = 1990 } }), { super_express = true }), nil, "seen in the save")
	T.eq(events.due(on, peekOf({ th = { year = 1990 } }), nil, { super_express = true }), nil, "shown in this session")
	-- both due: the strawberries first (ORDER), then this one
	local both = function(id) return (id == "express_fare" or id == "strawberries") or nil end
	local slices = { strawberries = { auto = { announced = true } }, express_fare = { th = { year = 1990 } } }
	local function peekBoth(id) return slices[id] end
	T.eq(events.due(both, peekBoth), "strawberries")
	T.eq(events.due(both, peekBoth, { strawberries = true }), "super_express")
end)

T.test("event super_express: the window's data with aom-text's draft, its picture and credit (none when taken out), the same in every region", function()
	local p = events.popup({ lang = "ja", ui = uiWord("ja"), event = "super_express" })
	T.eq(p.event, "super_express")
	T.eq(p.heading, superText.title.ja)
	T.eq(p.image, "hummer_age_of_mobility::/features/express_fare/event_art.tga")
	T.eq(p.image, events.SUPER_ART, "named in the one place")
	T.eq(p.imageCredit, superText.artCredit.ja)
	-- the picture in the mod: a TGA of 720 x 405, as the strawberries'
	local fh = assert(io.open(T.root .. "/content/features/express_fare/event_art.tga", "rb"))
	local h = fh:read(18)
	fh:close()
	T.eq(h:byte(3), 2, "uncompressed true colour")
	T.eq(h:byte(13) + h:byte(14) * 256, 720); T.eq(h:byte(15) + h:byte(16) * 256, 405)
	T.eq(h:byte(17), 24)
	-- the picture taken out (its licence not settled): neither it nor its credit
	local keep = events.LIST.super_express.art
	events.LIST.super_express.art = nil
	local bare = events.popup({ lang = "ja", ui = uiWord("ja"), event = "super_express" })
	events.LIST.super_express.art = keep
	T.eq(bare.image, nil); T.eq(bare.imageCredit, nil, "no credit without the picture")
	T.eq(bare.heading, superText.title.ja, "the rest as it was")
	T.eq(p.sections[1].key, "background")
	T.eq(p.sections[2].key, "systems"); T.eq(#p.sections[2].lines, #superText.game.ja)
	T.eq(p.button, superText.button.ja)
	local en = events.popup({ lang = "en", ui = uiWord("en"), event = "super_express" })
	T.eq(en.heading, superText.title.en)
	-- a picture named in a replaced text is used
	local withArt = events.popup({ lang = "ja", ui = uiWord("ja"), event = "super_express",
		text = { title = { ja = "題" }, art = "hummer_age_of_mobility::/features/express_fare/event_art.tga" } })
	T.eq(withArt.image, "hummer_age_of_mobility::/features/express_fare/event_art.tga")
	-- the texts reach the translation files' keys
	local rs = events.runtimeStrings()
	T.eq(rs.event_super_express_title.ja, superText.title.ja)
	T.eq(rs.event_super_express_game.en, table.concat(superText.game.en, "\n"))
	T.eq(rs.event_super_express_art_credit.en, superText.artCredit.en)
	-- the game lines name the fixed numbers the feature uses
	T.truthy(superText.game.ja[1]:find(tostring(expressModel.SUPER_KMH) .. " km/h", 1, true))
	T.truthy(superText.game.en[1]:find(tostring(expressModel.SUPER_KMH) .. " km/h", 1, true))
	T.truthy(superText.game.ja[1]:find("+100%", 1, true))
end)

-- The super express threshold is written out as a number in the player's
-- texts (the rules tab, the feature's settings, modinfo's description and
-- the text pasted to mod.io), so a change of SUPER_KMH (160 -> 150,
-- D-20261123-17) must reach every one of them.
T.test("super express: the rules tab, the feature's texts and the mod description name SUPER_KMH, not the old 160", function()
	local want = tostring(expressModel.SUPER_KMH) .. " km/h"
	local function names(s, what)
		T.truthy(type(s) == "string" and s:find(want, 1, true), what .. " names " .. want)
		T.eq(s:find("160 ?km/h"), nil, what .. " has no 160 km/h")
	end
	-- (a) the rules tab: the row about the super express (exactly one)
	local rows = {}
	local function walk(t)
		if type(t) ~= "table" then return end
		if type(t.cond) == "table" and type(t.res) == "table" and type(t.res.ja) == "string"
			and t.cond.ja:find("^超特急") then rows[#rows + 1] = t; return end
		for _, v in pairs(t) do walk(v) end
	end
	walk(tabs.TABS)
	T.eq(#rows, 1, "one super express row in tabs.TABS")
	local found = assert(rows[1])
	names(found.res.ja, "tabs row ja"); names(found.res.en, "tabs row en")
	-- (b) the feature's description (the factor's setting and its tooltip
	-- are gone, D-20261201-12)
	local fare = T.feature("express_fare")
	names(fare.description.ja, "description ja"); names(fare.description.en, "description en")
	for _, p in ipairs(fare.params) do T.truthy(p.key ~= "coef", "no factor setting") end
	-- (c) the mod description's line for the feature (tools/generate.lua M.META)
	local G = dofile(T.root .. "/tools/generate.lua")
	local line = G.META.features.express_fare
	names(line.ja, "M.META ja"); names(line.en, "M.META en")
	-- (d) the text pasted to mod.io (docs/modio_description.md): the feature's
	-- row in the English and the Japanese table
	local fh = assert(io.open(T.root .. "/docs/modio_description.md"))
	local md = fh:read("*a"); fh:close()
	local en = md:match("\n(| Express fares |[^\n]*)")
	local ja = md:match("\n(| 特急料金（速い路線の割増） |[^\n]*)")
	names(en, "modio_description.md en"); names(ja, "modio_description.md ja")
end)

T.test("event super_express: a game started in 1990 rates its first month and opens the window after the decade's, once", function()
	local w = game(1990, { T.feature("express_fare") })
	local t = w.ui()
	t.reset()
	w.tick()
	T.eq(slice(w, "express_fare").th.year, 1990, "the first month rated at once")
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().popupDecade, 1990, "the decade first")
	popupTree(w)
	T.eq(closeByButton(w).decade, 1990)
	w.frame()
	T.eq(t.state().popupEvent, "super_express")
	local tree = popupTree(w)
	T.truthy(hasText(tree.content, superText.title.ja), "the heading")
	local images = 0
	eachWidget(tree.content, function(x)
		for _, c in ipairs(classesOf(x)) do if c == "aom-era-image" then images = images + 1 end end
	end)
	T.eq(images, 1, "the picture")
	T.truthy(hasText(tree.content, superText.artCredit.ja), "its credit")
	local p = closeByButton(w)
	T.eq(p.event, "super_express")
	T.eq(slice(w, "aom_window").events.super_express, true)
	reload(w)
	T.eq(w.frame()[view.EV_SHOW], nil, "never again")
end)

T.test("event super_express: 1980 nothing; express_fare off nothing even in 1990", function()
	local w = game(1980, { T.feature("express_fare") })
	w.state.data.f.aom_window.seen = 1980
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(slice(w, "express_fare").th.year, 1980, "rated")
	T.eq(t.state().popupEvent, nil)
	local w2 = game(1990, { T.feature("express_fare") })
	w2.state.data.f.aom_window.seen = 1990
	w2.modParams = { dev_tests = 2, express_fare = 1 }
	local t2 = w2.ui()
	t2.reset()
	w2.tick()
	w2.R.render("AoM_Button")
	w2.frame()
	T.eq(t2.state().popupEvent, nil)
end)

T.test("values and rules: express fare thresholds with the super tier from 1981; the rate and super rows (aom-text's draft)", function()
	local era = { region = "europe", setting = "auto", recordedYear = 1900 }
	local function eco(th)
		local snap = view.snapshot(input({ isOn = function() return true end, year = 1985, era = era, inflation = priceM.rates(3),
			express = { th = th }, models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
		return (valueIn(snap, EXPRESS_VALUE)), snap
	end
	local v, snap = eco({ car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1985, limitedMult = 1.6, super = 150 })
	T.eq(v, "超特急 150 km/h・特急 84 km/h・急行 67 km/h（1985年の判定）")
	T.eq((eco({ car = 105, coef = 0.8, limited = 84, express = 67.2, super = 150 })), "超特急 150 km/h・特急 84 km/h・急行 67 km/h")
	-- before 1981 (no super saved): as before
	T.eq((eco({ car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1980 })), "特急 84 km/h・急行 67 km/h（1980年の判定）")
	-- an odd super: as before
	T.eq((eco({ car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1980, super = "x" })), "特急 84 km/h・急行 67 km/h（1980年の判定）")
	-- the rules: the limited express's rate and the super express rows
	local all = {}
	local seen = {}
	local function walk(t)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if t.kind == "rule" and type(t.text) == "string" then all[#all + 1] = t.text end
		for _, x in pairs(t) do walk(x) end
	end
	-- the rows are on the speed tab (D-20261126-18)
	walk(tabByKey(snap, "speed"))
	local joined = table.concat(all, "\n")
	-- the rate by decade is the table under the rows (D-20261201-12): no
	-- row of the car's speeds, nor the factor's
	T.truthy(joined:find("特急 → 特急の基準以上で、その年代の率だけ運賃が上がります。基準と率は時代とともに上がり、どの文化圏でも同じです（下の表）", 1, true), joined)
	T.eq(joined:find("65 km/h 未満", 1, true), nil)
	T.eq(joined:find("係数", 1, true), nil)
	T.truthy(joined:find("ライトレールの走る路線は含みません", 1, true))
	T.truthy(joined:find("超特急（1981年から） → 150 km/h 以上で、運賃が2倍になります。ライトレールを除く鉄道の路線だけです", 1, true), joined)
	-- the row's words are the model's numbers
	T.eq(expressModel.EXPRESS_MULT, 1.15); T.eq(expressModel.SUPER_YEAR, 1981); T.eq(expressModel.SUPER_MULT, 2)
	-- none of them left in economy
	all, seen = {}, {}
	walk(tabByKey(snap, "economy"))
	T.eq(table.concat(all, "\n"):find("特急", 1, true), nil)
end)

T.test("express texts: no draft marks left; the rules' English and order; the super form over the floor; a 1985 rating to the window", function()
	local ef = T.feature("express_fare")
	for k, t in pairs(ef.strings) do
		for _, l in ipairs({ "ja", "en" }) do
			T.eq(tostring(t[l]):find("（仮）", 1, true), nil, k); T.eq(tostring(t[l]):find("(draft)", 1, true), nil, k)
		end
	end
	for _, k in ipairs({ "title", "background", "button", "artCredit" }) do
		T.eq(superText[k].ja:find("（仮）", 1, true), nil, k); T.eq(superText[k].en:find("(draft)", 1, true), nil, k)
	end
	-- the rules in English, the rate's row right before the super express's
	local era = { region = "europe", setting = "auto", recordedYear = 1900 }
	local snap = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end, year = 1985, era = era, inflation = priceM.rates(3),
		express = { th = { car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1985, super = 150, floor = true } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	local rules, seen = {}, {}
	local function walk(t)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if t.kind == "rule" and type(t.text) == "string" then rules[#rules + 1] = t.text end
		for _, x in ipairs(t) do walk(x) end
		for k, x in pairs(t) do if type(k) ~= "number" then walk(x) end end
	end
	-- the rows are on the speed tab (D-20261126-18)
	walk(tabByKey(snap, "speed"))
	local iSuper, iLimited, iExpress
	for i, r in ipairs(rules) do
		if r:find("At or above the express threshold, fares rise by 15%", 1, true) then iExpress = i end
		if r:find("fares rise by the decade's rate", 1, true) then iLimited = i end
		if r:find("At 150 km/h or more, fares are doubled", 1, true) then iSuper = i end
	end
	T.truthy(iExpress and iLimited and iSuper, table.concat(rules, "\n"))
	-- express, limited express, super express in turn (the rate's row gone,
	-- D-20261201-12: the table under the rows has the rates)
	T.eq(iLimited, iExpress + 1); T.eq(iSuper, iLimited + 1)
	-- super and the floor flag both: the super form (no floor then)
	local name = tabs.UI.value_express.en
	T.eq(valueIn(snap, name), "super express 150 km/h, limited express 84 km/h, express 67 km/h (rated 1985)")
	-- a string super is not taken
	local snap2 = view.snapshot(input({ isOn = function() return true end, year = 1985, era = era, inflation = priceM.rates(3),
		express = { th = { car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1985, super = "150" } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(snap2, EXPRESS_VALUE), "特急 84 km/h・急行 67 km/h（1985年の判定）")
	-- through the game: express_fare rates 1985 and the window shows it
	local w = game(1985, { ef })
	w.tick()
	T.eq(slice(w, "express_fare").th.super, expressModel.SUPER_KMH)
	local live = view.snapshot(input({ isOn = function() return true end, year = 1985, era = era, inflation = priceM.rates(3),
		express = slice(w, "express_fare"), models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.truthy(valueIn(live, EXPRESS_VALUE):find("^超特急 " .. expressModel.SUPER_KMH .. " km/h・特急 "), "from the saved slice")
end)

------------------------------------------------------------------------
-- the speed tab's rules in the reader's order (D-20261225-12)
------------------------------------------------------------------------

-- the rules part as drawn: "#heading: row / row / [table's first header]"
-- a line each (a table's own heading left out)
local function rulesOutline(tab)
	local out, cur, inRules = {}, nil, false
	for _, b in ipairs(tab.blocks) do
		if b.kind == "h" then inRules = b.text == "この MOD での決まり" end
		if inRules then
			if b.kind == "sub" and b.text ~= tabs.UI.express_table_heading.ja and not b.text:find("^期待速度の推移") then
				cur = {}
				out[#out + 1] = { b.text, cur }
			elseif b.kind == "rule" then cur[#cur + 1] = b.cond
			elseif b.kind == "table" then cur[#cur + 1] = "[" .. table.concat(b.header, ",") .. "]" end
		end
	end
	for i, g in ipairs(out) do out[i] = "#" .. g[1] .. ": " .. table.concat(g[2], " / ") end
	return table.concat(out, "\n")
end

T.test("speed rules: three groups in the reader's order, ten rows, each table under its own group; a feature out of the mod or off", function()
	local models = { speed = psxModel, express = expressModel }
	local G1 = "#旅客の速さと町の成長: 期待速度より速く着く / 速さの測り方 / 旅客の少ない町"
	local EXPRESS = "[" .. table.concat({ "年代", "急行", "特急", "特急の率" }, ",") .. "]"
	local G3 = "#特急料金: 急行・特急・超特急の認定 / 走行時の平均速度 / 急行 / 特急 / 超特急（1981年から） / 割増の掛かり方 / " .. EXPRESS
	local function outline(isOn) return rulesOutline(tabByKey(allSnap({ isOn = isOn, models = models }), "speed")) end
	local all = outline(function() return true end)
	local g2 = all:match("\n(#期待速度: [^\n]*)\n")
	T.truthy(g2 and g2:find("^#期待速度: 年代と文化圏による違い / %[年代"), all)
	T.eq(all, G1 .. "\n" .. g2 .. "\n" .. G3)
	local function without(id, state) return outline(function(x) if x == id then return state end return true end) end
	-- not in the mod: its groups go, with their table
	T.eq(without("passenger_speed_xp", nil), G3)
	T.eq(without("express_fare", nil), G1 .. "\n" .. g2)
	-- off: the rows stay (the expected speeds' table goes with the switch,
	-- as before), and the list tells the state
	T.eq(without("express_fare", false), all)
	T.eq(without("passenger_speed_xp", false), G1 .. "\n#期待速度: 年代と文化圏による違い\n" .. G3)
	for _, id in ipairs({ "passenger_speed_xp", "express_fare" }) do
		local tab = tabByKey(allSnap({ models = models, isOn = function(x) return x ~= id end }), "speed")
		local st
		for _, b in ipairs(blocks(tab, "feature")) do if b.id == id then st = b.state end end
		T.eq(st, "オフ", id)
		-- the hint of a feature not in the mod goes, the other's stays
		local gone = blocks(tabByKey(allSnap({ models = models, isOn = function(x) if x == id then return nil end return true end }), "speed"), "hint")
		T.eq(#gone, 1, id)
		T.eq(gone[1].text:find("路線ウィンドウで", 1, true) ~= nil, id == "passenger_speed_xp", id)
	end
end)

T.test("speed rules: every row's numbers filled from the tuning, in ja, en and another language", function()
	local want = {
		ja = { "直近12か月の平均", "期待速度の2倍の速さで、最大の×1.5になります", "1回ごとに5分を加算" },
		en = { "over the last 12 months", "up to x1.5, reached at 2 times the expected speed", "Each change adds 5 minutes" },
	}
	for _, lang in ipairs({ "ja", "en", "de" }) do
		local snap = allSnap({ lang = lang, models = { speed = psxModel, express = expressModel }, tr = function(id, key, fb) return tr(id, key, fb, lang) end })
		local rows, all = blocks(tabByKey(snap, "speed"), "rule"), {}
		T.eq(#rows, 10, lang)
		for i, r in ipairs(rows) do
			T.eq(r.text:find("[{}?]"), nil, lang .. ": " .. r.text)
			all[i] = r.text
		end
		for _, w in ipairs(want[lang] or {}) do T.truthy(table.concat(all, "\n"):find(w, 1, true), lang .. ": " .. w) end
	end
end)

------------------------------------------------------------------------
-- the growth tab's rules in the reader's order (D-20261225-12)
------------------------------------------------------------------------

T.test("growth rules: four groups in the reader's order, eleven rows; a feature out of the mod or off", function()
	local G1 = "#町の育ち方（バニラと同じ）: 町の権限と成長"
	local G2 = "#この MOD で町の成長に加わるもの: "
	local FAST, RICH, POL = "速達性", "豊かさ（Lv12 以上の町）", "公害の評価"
	local G3 = "#生鮮貨物: 生鮮貨物（期限の短い貨物） / 町へ早く届ける / いちごの期限 / 割増と経験値の付く個数"
	local G4 = "#需要と産業の解禁: "
	local LATE, PYR = "Lv12 以降の需要", "町のピラミッド / 解禁された貨物の需要"
	local function lines(...) return table.concat({ ... }, "\n") end
	local function tab(id, state) return tabByKey(cargoSnap({ isOn = function(x) if x == id then return state end return true end }), "growth") end
	local all = lines(G1, G2 .. FAST .. " / " .. RICH .. " / " .. POL, G3, G4 .. LATE .. " / " .. PYR)
	T.eq(rulesOutline(tab()), all)
	T.eq(#blocks(tab(), "rule"), 11)
	-- the strawberries' row only while they are on: off, the map has none
	local plain = all:gsub(" / いちごの期限", "")
	T.eq(rulesOutline(tab("strawberries", nil)), plain); T.eq(rulesOutline(tab("strawberries", false)), plain)
	-- not in the mod: its own rows go, an empty group with them
	local gone = {
		passenger_speed_xp = lines(G1, G2 .. RICH .. " / " .. POL, G3, G4 .. LATE .. " / " .. PYR),
		prosperity_xp = lines(G1, G2 .. FAST .. " / " .. POL, G3, G4 .. LATE .. " / " .. PYR),
		exposure_pollution_rating = lines(G1, G2 .. FAST .. " / " .. RICH, G3, G4 .. LATE .. " / " .. PYR),
		cargo_freshness = lines(G1, G2 .. FAST .. " / " .. RICH .. " / " .. POL, "#生鮮貨物: いちごの期限", G4 .. LATE .. " / " .. PYR),
		late_level_demands = lines(G1, G2 .. FAST .. " / " .. RICH .. " / " .. POL, G3, G4 .. PYR),
		industry_unlock = lines(G1, G2 .. FAST .. " / " .. RICH .. " / " .. POL, G3, G4 .. LATE),
	}
	for id, want in pairs(gone) do
		T.eq(rulesOutline(tab(id, nil)), want, id .. " not in the mod")
		-- off: the rows stay and the list tells the state, but the
		-- pyramid's two, which only stand while it is on
		local off = tab(id, false)
		T.eq(rulesOutline(off), id == "industry_unlock" and want or all, id .. " off")
		local st
		for _, b in ipairs(blocks(off, "feature")) do if b.id == id then st = b.state end end
		T.eq(st, "オフ", id)
	end
end)

T.test("growth hints: the lowest rating first, whatever is on; prosperity's with its feature", function()
	local function shown(isOn)
		local t = {}
		for _, h in ipairs(blocks(tabByKey(allSnap({ isOn = isOn }), "growth"), "hint")) do
			t[#t + 1] = h.text:find("町がなかなか育たないときは", 1, true) == 1 and "low" or h.text:find("町ウィンドウで、まだ安定して", 1, true) == 1 and "rich" or "?"
		end
		return table.concat(t, " ")
	end
	T.eq(shown(function() return true end), "low rich")
	T.eq(shown(function(x) if x == "prosperity_xp" then return nil end return true end), "low")
	-- the table it points at, by the name on its heading
	for lang, q in pairs({ ja = { "「", "」" }, en = { '"', '"' } }) do
		local name = f.strings.tab_growth_hint1[lang]:match(q[1] .. "(.-)" .. q[2])
		T.eq(tabs.UI.towns_heading[lang]:find(name, 1, true), 1, lang)
	end
end)

T.test("growth rules: the numbers written in the rows are the models' and the settings' defaults", function()
	local s = f.strings
	local function has(row, ja, en)
		T.truthy(s[row].ja:find(ja, 1, true), row .. ": " .. ja); T.truthy(s[row].en:find(en, 1, true), row .. ": " .. en)
	end
	local function default(id, key)
		for _, p in ipairs(T.feature(id).params) do if p.key == key then return p.values[p.default].value end end
	end
	-- "the six ratings"
	T.eq(#view.RATINGS, 6); has("tab_growth_r1_res", "6つの評価", "the six ratings")
	-- prosperity: from level 12, 3 months running, half the demand, x1.5
	local px = require("hummer_age_of_mobility::/features/prosperity_xp/model.lua").TUNING
	has("tab_growth_r3_cond", "Lv" .. px.fromLevel .. " 以上", "level " .. px.fromLevel .. " and up")
	has("tab_growth_r3_res", "最大の×" .. px.maxMultiplier, "up to x" .. px.maxMultiplier)
	has("tab_growth_r3_res", px.months .. "か月続けて", "for " .. px.months .. " months running")
	T.eq(px.minShare, 0.5); has("tab_growth_r3_res", "需要の半分以上", "at least half the demand")
	-- fresh cargo: x1.3 for the fare and the experience with half the
	-- deadline left, up to the demand over 12 months
	local fm = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
	local most = default("cargo_freshness", "fare_max")
	T.eq(default("cargo_freshness", "xp_max"), most, "one number for both")
	has("tab_growth_r6_res", "最大の×" .. most .. "、", "at its best, x" .. most .. ",")
	T.eq(default("cargo_freshness", "full_at"), 0.5); has("tab_growth_r6_res", "期限の半分以上を残して", "With half or more of the deadline left")
	T.eq(default("cargo_freshness", "cap"), 1); has("tab_growth_r8_res", "直近" .. fm.WINDOW .. "か月の需要の量まで", "up to the demand over the last " .. fm.WINDOW .. " months")
	-- the demand slots: vanilla's last at level 11, then every 2 levels from
	-- 12 on, the setting by its name
	local rules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
	local last = 0
	for _, stages in pairs(rules.BASE_STAGES) do for _, lv in ipairs(stages) do last = math.max(last, lv) end end
	local step, name = default("late_level_demands", "step"), nil
	has("tab_growth_r9_cond", "Lv" .. default("late_level_demands", "first") .. " 以降", "from level " .. default("late_level_demands", "first") .. " on")
	has("tab_growth_r9_res", "Lv" .. last .. " で止まる", "stop at level " .. last .. " in vanilla")
	has("tab_growth_r9_res", step .. "レベルごと（初期設定）", "every " .. step .. " levels (default setting)")
	for _, p in ipairs(T.feature("late_level_demands").params) do if p.key == "last" then name = p.name end end
	has("tab_growth_r9_res", "「" .. name.ja .. "」", '"' .. name.en .. '"')
	-- "one big town alone is not enough", "vehicles come last" (tier 4)
	for h = rules.FIRST, rules.LAST do
		T.truthy(rules.CONFIG.heights[h][2] > 1, "height " .. h .. " asks for a second town")
		T.eq(rules.CONFIG.tierAt[h] == 4, h == rules.LAST, "height " .. h)
	end
end)

------------------------------------------------------------------------
-- the era tab's rules, its table and its hint (D-20261225-12)
------------------------------------------------------------------------

T.test("era rules: the region, then the introductions; the settings by their names; one hint", function()
	local tab = tabByKey(allSnap(), "era")
	local conds = {}
	for _, r in ipairs(blocks(tab, "rule")) do conds[#conds + 1] = r.cond end
	T.eq(table.concat(conds, " / "), "文化圏 / 時代紹介")
	local hints = blocks(tab, "hint")
	T.eq(#hints, 1); T.eq(hints[1].text:find("新しい年代の時代紹介が開いたら", 1, true), 1)
	local s = f.strings
	local byKey = {}
	for _, p in ipairs(T.feature("era_and_region").params) do byKey[p.key] = p end
	for row, p in pairs({ tab_era_r1_res = byKey.region, tab_era_r2_res = byKey.notices }) do
		T.truthy(s[row].ja:find("設定「" .. p.name.ja .. "」", 1, true), row)
		T.truthy(s[row].en:find('"' .. p.name.en .. '" setting', 1, true), row)
	end
	-- "Auto", the short of "Auto (from the name list)": the default choice
	local auto = byKey.region.values[byKey.region.default]
	T.eq(auto.value, "auto")
	T.eq(auto.ja:find("自動", 1, true), 1); T.truthy(s.tab_era_r1_res.ja:find("「自動」", 1, true))
	T.eq(auto.en:find("Auto", 1, true), 1); T.truthy(s.tab_era_r1_res.en:find('"Auto"', 1, true))
	-- "opens, only notifies you, or does not appear"
	local has = {}
	for _, v in ipairs(byKey.notices.values) do has[v.value] = true end
	T.truthy(has.window and has.notification and has.off)
end)

T.test("era tab: what its table says of each region is what the models have", function()
	local rows = {}
	for i, r in ipairs(tabs.REGION_ROWS) do rows[r.needs] = f.strings["region_row" .. i .. "_diff"] end
	local function has(id, ja, en)
		T.truthy(rows[id].ja:find(ja, 1, true), id .. ": " .. ja); T.truthy(rows[id].en:find(en, 1, true), id .. ": " .. en)
	end
	-- the expected speed: North America never behind Europe, nor Europe
	-- behind Japan; each ahead at some time; the same in the end
	has("passenger_speed_xp", "北米がいちばん早く、欧州、日本と続きます", "earliest in North America, then in Europe, then in Japan")
	local na, eu, jp = psxModel.expectedTable("north_america"), psxModel.expectedTable("europe"), psxModel.expectedTable("japan")
	local naAhead, euAhead = false, false
	for i = 1, #na do
		local a, b, c = na[i].intercity, eu[i].intercity, jp[i].intercity
		T.truthy(a >= b and b >= c, na[i].decade)
		naAhead, euAhead = naAhead or a > b, euAhead or b > c
	end
	T.truthy(naAhead and euAhead)
	T.eq(na[#na].intercity, eu[#eu].intercity); T.eq(eu[#eu].intercity, jp[#jp].intercity)
	-- the sensitivity: the first decade at the modern level
	local function modern(r)
		for d = 1900, 2030, 10 do if exposureM.factorOf(r, d) >= 1 then return d end end
	end
	T.eq(modern("japan"), modern("north_america"))
	has("exposure_pollution_rating", "北米と日本が" .. modern("japan") .. "年代、欧州が" .. modern("europe") .. "年代",
		"in the " .. modern("japan") .. "s in North America and Japan, and in the " .. modern("europe") .. "s in Europe")
	-- the exhaust: Europe's three steps, ten years earlier elsewhere
	local ve = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
	local road
	for _, r in ipairs(ve.STEPS) do if r.id == "combustion_road" then road = r end end
	local e = ve.stepsOf(road, "europe")
	T.eq(#e, 3)
	has("vehicle_emissions", e[1].from .. "・" .. e[2].from .. "・" .. e[3].from .. "年代に登場する車両", e[1].from .. "s, " .. e[2].from .. "s and " .. e[3].from .. "s")
	has("vehicle_emissions", "10年早く", "ten years earlier")
	for _, r in ipairs({ "north_america", "japan" }) do
		for i, st in ipairs(ve.stepsOf(road, r)) do T.eq(st.from, e[i].from - 10, r) end
	end
end)

-- D-20261201-12: the express fare thresholds by decade, a table under the
-- express fare rules, from express_fare's model (no copy of its numbers)
T.test("express table: the thresholds by decade under the express fare rules, this decade marked, the last row on", function()
	local function snapAt(year, lang, isOn)
		local tr2 = lang == "en" and function(id, key, fb) return tr(id, key, fb, "en") end or nil
		return view.snapshot(input({ lang = lang, tr = tr2, isOn = isOn or function() return true end, year = year,
			era = { region = "europe", setting = "auto", recordedYear = 1900 }, inflation = priceM.rates(3),
			models = { speed = psxModel, exposure = exposureM, express = expressModel } }))
	end
	local function decadeTable(snap, heading)
		local tab = tabByKey(snap, "speed")
		for i, b in ipairs(tab.blocks) do
			if b.kind == "sub" and b.text == heading then return tab.blocks[i + 1], i, tab end
		end
		return nil
	end
	local HEAD = tabs.UI.express_table_heading.ja
	local t, at, tab = decadeTable(snapAt(1953), HEAD)
	T.truthy(t, "the table")
	T.eq(t.kind, "table")
	T.eq(table.concat(t.header, ","), "年代,急行,特急,特急の率")
	T.eq(#t.rows, #expressModel.DECADES)
	-- each row from the model's table
	for i, r in ipairs(expressModel.decadeRows()) do
		local row = t.rows[i]
		T.eq(row[2], r.express .. " km/h"); T.eq(row[3], r.limited .. " km/h")
		T.eq(row[4], string.format("+%d%%", math.floor((r.mult - 1) * 100 + 0.5)))
	end
	-- the spec's numbers, written out
	T.eq(table.concat(t.rows[1], "|"), view.NOW_PAD .. "1900年代|44 km/h|55 km/h|+30%")
	T.eq(table.concat(t.rows[5], "|"), view.NOW_PAD .. "1940年代|70 km/h|85 km/h|+40%")
	-- 1953: the 1950s marked, as the expected speed table marks its decade
	T.eq(table.concat(t.rows[6], "|"), view.NOW_MARK .. "1950年代|75 km/h|88 km/h|+40%")
	local marked = 0
	for _, row in ipairs(t.rows) do if row[1]:sub(1, #view.NOW_MARK) == view.NOW_MARK then marked = marked + 1 end end
	T.eq(marked, 1)
	-- the last row holds on: "1980年代〜", marked from the 1990s too
	T.eq(table.concat(t.rows[9], "|"), view.NOW_PAD .. "1980年代〜|80 km/h|94 km/h|+60%")
	local t95 = decadeTable(snapAt(1995), HEAD)
	T.eq(t95.rows[9][1], view.NOW_MARK .. "1980年代〜")
	T.eq(decadeTable(snapAt(1980), HEAD).rows[9][1], view.NOW_MARK .. "1980年代〜")
	-- no note under it (the coordinator's word, aom-text's draft)
	T.truthy(tab.blocks[at + 2] == nil or tab.blocks[at + 2].kind ~= "note")
	-- right after the express fare rows: the last rule row before its heading
	local prev = tab.blocks[at - 1]
	T.eq(prev.kind, "rule"); T.truthy(prev.needs[1] == "express_fare", prev.text)
	-- no year (unreadable): no mark at all
	local tn = decadeTable(snapAt(false), HEAD)
	for _, row in ipairs(tn.rows) do T.eq(row[1]:sub(1, #view.NOW_MARK) == view.NOW_MARK, false) end
	-- English
	local te = decadeTable(snapAt(1953, "en"), tabs.UI.express_table_heading.en)
	T.eq(table.concat(te.header, ","), "Decade,Express,Limited express,Limited express rate")
	T.eq(te.rows[9][1], view.NOW_PAD .. "1980s on")
	T.eq(te.rows[6][1], view.NOW_MARK .. "1950s")
	-- express_fare not in the index (no model handed): no table, no heading
	local none = snapAt(1953, nil, function(id) if id == "express_fare" then return nil end return true end)
	local noModel = view.snapshot(input({ isOn = function(id) if id == "express_fare" then return nil end return true end, year = 1953,
		era = { region = "europe" }, models = { speed = psxModel } }))
	T.eq((decadeTable(noModel, HEAD)), nil)
	T.eq((decadeTable(none, HEAD)), nil, "express_fare off: no table")
	-- a model that cannot give its rows: no table, no error
	local bad = view.snapshot(input({ isOn = function() return true end, year = 1953, era = { region = "europe" },
		models = { speed = psxModel, express = { decadeRows = function() error("x") end } } }))
	T.eq((decadeTable(bad, HEAD)), nil)
	local empty = view.snapshot(input({ isOn = function() return true end, year = 1953, era = { region = "europe" },
		models = { speed = psxModel, express = { decadeRows = function() return {} end } } }))
	T.eq((decadeTable(empty, HEAD)), nil)
	-- the table follows the model: a tuned row shows at once
	local saved = expressModel.DECADES[6]
	expressModel.DECADES[6] = { decade = 1950, express = 80, limited = 100, mult = 1.45 }
	local ok, err = pcall(function()
		local tt = decadeTable(snapAt(1953), HEAD)
		T.eq(table.concat(tt.rows[6], "|"), view.NOW_MARK .. "1950年代|80 km/h|100 km/h|+45%")
	end)
	expressModel.DECADES[6] = saved
	if not ok then error(err, 0) end
end)

-- industry_window.show (industry_upgrades/show_test.lua) is taken by the
-- AoM button, always mounted: the open in a join, the card's scroll asked
-- on aom_window's TICK; with dev_tests off, refused with one line
T.test("button: industry_window.show opens the industry's window and asks its card on the TICK", function()
	local show = require "hummer_age_of_mobility::/features/industry_upgrades/show_test.lua"
	local function run(opts)
		show._reset()
		local w = game(1900, nil, opts)
		w.add(521, "INDUSTRY", {})
		local fired = {}
		w.R.fireEvent = function(_t, name, p) fired[#fired + 1] = { name = name, p = p } end
		w.ui().reset()
		w.R.render("AoM_Button")
		w.frame()
		w.R.runJoins()
		w.R.fire(show.EV, { industry = 521, card = "upgrades" })
		w.R.runJoins()
		return w, fired
	end
	local w, fired = run()
	T.eq(#fired, 1); T.eq(fired[1].name, "selectEntity"); T.eq(fired[1].p.entity, 521)
	T.eq(w.logsWith("industry_window: opening industry 521"), 1)
	local f = w.frame()
	T.eq(f[view.EV_TICK], 1)
	w.R.runJoins()
	T.eq(fired[2].name, show.EV_SCROLL); T.eq(fired[2].p.industry, 521)
	-- the card's answer ends it
	w.R.fire(show.EV_DONE, { seq = fired[2].p.seq, industry = 521, result = "scrolled" })
	w.frame()
	w.R.runJoins()
	T.eq(#fired, 2, "not asked after the answer")
	local w2, fired2 = run({ devOff = true })
	T.eq(#fired2, 0)
	T.eq(w2.logsWith("dev_tests: industry_window.show ignored"), 1)
	T.eq(show._job(), nil)
end)

-- aom_store.open / close / state (vehicle_emissions/store_test.lua) are
-- taken by the AoM button too: the open shop closed through the default
-- window API, "buyVehicles" fired from the button's step a few steps
-- later; with dev_tests off, refused with one line; state answers either way
T.test("button: aom_store.open fires buyVehicles from the button's step after closing the open shop", function()
	local store = require "hummer_age_of_mobility::/features/vehicle_emissions/store_test.lua"
	local function run(opts)
		store._reset()
		local w = game(1900, nil, opts)
		api.type.enum.Carrier = { RAIL = 1 }
		w.add(38521, "VEHICLE_DEPOT", { modes = { [7] = true }, filterTags = {} })
		local STORE = { recipe = "VehicleStoreWindow" }
		w.modules["/gui/line_vehicle_mgmt/vehicle_util.tl"] = {
			getDepotCarrier = function() return 1 end,
			getDepotTransportModes = function(d) return api.engine.getComponent(d, "VEHICLE_DEPOT").modes end,
		}
		w.modules["/gui/line_vehicle_mgmt/vehicle_store_util.tl"] = { getDepotFilterTags = function() return {} end }
		w.modules["/gui/line_vehicle_mgmt/vehicle_store_window.tl"] = { VehicleStoreWindow = STORE }
		local removed = {}
		w.W.api.removeAllWindows = function(r) removed[#removed + 1] = r end
		local fired = {}
		w.R.fireEvent = function(_t, name, p) fired[#fired + 1] = { name = name, p = p } end
		-- the steps the button's last render registered (react drops a
		-- recipe's steps with each render)
		local steps = {}
		w.R.onStep = function(fn) steps[#steps + 1] = fn end
		local function render()
			steps = {}
			w.R.render("AoM_Button")
		end
		w.ui().reset()
		render()
		w.frame()
		w.R.runJoins()
		local before = #steps
		w.R.fire(store.EV_OPEN, { depot = 38521 })
		w.R.runJoins()
		-- the wait set the button's state: react renders it again
		render()
		local during = #steps
		for _ = 1, store.WAIT_STEPS do
			for _, fn in ipairs(steps) do fn() end
		end
		w.R.runJoins()
		render()
		return w, fired, removed, STORE, { before = before, during = during, after = #steps }
	end
	local w, fired, removed, STORE, n = run()
	T.eq(n.before, 0, "no step while nothing waits")
	T.eq(n.during, 1, "the step while the open waits")
	T.eq(n.after, 0, "none once it fired")
	T.eq(#removed, 1); T.eq(removed[1], STORE, "the shop's windows only")
	T.eq(#fired, 1); T.eq(fired[1].name, "buyVehicles"); T.eq(fired[1].p.depot, 38521)
	T.eq(w.logsWith("store_test: buyVehicles fired: depot 38521, carrier RAIL"), 1)
	w.R.fire(store.EV_CLOSE)
	w.R.runJoins()
	T.eq(#removed, 2)
	w.R.fire(store.EV_STATE)
	T.eq(w.logsWith("store test state: seq 1, depot 38521"), 1)
	local w2, fired2, removed2, _, n2 = run({ devOff = true })
	T.eq(#fired2, 0); T.eq(#removed2, 0)
	T.eq(n2.before + n2.during + n2.after, 0, "tools off (the published default): no step ever registered")
	T.eq(w2.logsWith("dev_tests: aom_store.open ignored"), 1)
	w2.R.fire(store.EV_STATE)
	T.eq(w2.logsWith("store test state: no open asked"), 1, "state answers with the tools off")
	store._reset()
end)

-- the button's state may answer old() with the last render's value (not
-- known of the game's react): a close and an open in one frame must still
-- fire, as the step goes by the test's own job
T.test("button: aom_store close then open in one frame fires, with a state a render behind", function()
	local store = require "hummer_age_of_mobility::/features/vehicle_emissions/store_test.lua"
	store._reset()
	local w = game(1900)
	-- old(): the value at the last render; set(): the next render's
	w.R.useState = function(init)
		w.R.n = w.R.n + 1
		local key = w.R.rendering .. "#" .. w.R.n
		if w.R.states[key] == nil then w.R.states[key] = { v = init } end
		local cell = w.R.states[key]
		local seen = cell.v
		return { old = function() return seen end, set = function(_, x) cell.v = x end }
	end
	api.type.enum.Carrier = { RAIL = 1 }
	w.add(38521, "VEHICLE_DEPOT", { modes = { [7] = true }, filterTags = {} })
	w.modules["/gui/line_vehicle_mgmt/vehicle_util.tl"] = {
		getDepotCarrier = function() return 1 end,
		getDepotTransportModes = function(d) return api.engine.getComponent(d, "VEHICLE_DEPOT").modes end,
	}
	w.modules["/gui/line_vehicle_mgmt/vehicle_store_util.tl"] = { getDepotFilterTags = function() return {} end }
	w.modules["/gui/line_vehicle_mgmt/vehicle_store_window.tl"] = { VehicleStoreWindow = { recipe = "VehicleStoreWindow" } }
	w.W.api.removeAllWindows = function() end
	local fired = {}
	w.R.fireEvent = function(_t, name, p) fired[#fired + 1] = { name = name, p = p } end
	local steps = {}
	w.R.onStep = function(fn) steps[#steps + 1] = fn end
	local function render()
		steps = {}
		w.R.render("AoM_Button")
	end
	w.ui().reset()
	render()
	w.frame()
	w.R.runJoins()
	w.R.fire(store.EV_OPEN, { depot = 38521 })
	w.R.runJoins()
	render()
	-- in one frame: a close, then a new open (no render in between)
	w.R.fire(store.EV_CLOSE)
	w.R.fire(store.EV_OPEN, { depot = 38521 })
	w.R.runJoins()
	render()
	T.eq(#steps, 1, "the step registered for the new open")
	for _ = 1, store.WAIT_STEPS do
		for _, fn in ipairs(steps) do fn() end
	end
	w.R.runJoins()
	T.eq(#fired, 1); T.eq(fired[1].name, "buyVehicles")
	T.eq(store.state().seq, 2)
	render()
	T.eq(#steps, 0, "none once it fired")
	store._reset()
end)

------------------------------------------------------------------------
-- rule hints (hints.lua, D-20261122-07): the first rail depot (express
-- fares) and the first shipyard, once per save, after every other popup
------------------------------------------------------------------------

local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
local expressF = T.feature("express_fare")
-- api.type.enum.TransportMode as the tests have it (the values are the
-- engine's business: only the names are read)
local TM = { BUS = 0, TRUCK = 1, TRAM = 2, TRAIN = 3, ELECTRIC_TRAIN = 4, AIRCRAFT = 5, SHIP = 6, SMALL_SHIP = 7 }

-- A game with express_fare, the welcome seen and the 1900s introduced (no
-- popup due), and the player's depots listed as base's line manager lists
-- them (getEntitiesWithComponent with requireOwnedByPlayer): w.notMine[id]
-- leaves a depot out (another company's), w.depotsFail makes the list
-- raise, w.depotLists counts the lists made. opts as game's; opts.params:
-- more mod params; opts.extra: more features (after express_fare).
local function hintGame(y, opts)
	opts = opts or {}
	local list = { expressF }
	for _, x in ipairs(opts.extra or {}) do list[#list + 1] = x end
	local w = game(y or 1905, list, opts)
	w.state.data = w.state.data or { f = {}, v = {} }
	if not opts.fresh then w.state.data.f.aom_window.seen = 1900 end
	for k, v in pairs(opts.params or {}) do w.modParams[k] = v end
	if opts.params then w.gui = w.script() end
	api.type.enum.TransportMode = TM
	w.notMine, w.depotLists = {}, 0
	api.engine.getEntitiesWithComponent = function(kind, o)
		w.depotLists = w.depotLists + 1
		if w.depotsFail then error("API is currently restricted") end
		T.eq(type(o) == "table" and o.requireOwnedByPlayer, 99, "the player's only")
		local list = {}
		for e in pairs(w.byType[kind] or {}) do if not w.notMine[e] then list[#list + 1] = e end end
		table.sort(list)
		return T.mock.userdata(list)
	end
	return w
end

-- a depot taking the modes named; o.noNodes: no track or water
-- connection (a maintenance building carries the component too)
local function addDepot(w, id, names, o)
	local tm = {}
	for _, n in ipairs(names) do tm[TM[n]] = true end
	w.add(id, "VEHICLE_DEPOT", { transportModes = tm, carrier = "OTHER",
		inNodes = T.mock.userdata((o and o.noNodes) and {} or { id * 10 }), outNodes = T.mock.userdata({}) })
end

-- starts the GUI: the reset, a game script update (the switch copied), the button
local function hintStart(w)
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	return t
end

-- the hints asked for by the GUI script's SHOW since event number from
local function hintShows(w, from)
	local out = {}
	for i = from or 1, #w.reactEvents do
		local e = w.reactEvents[i]
		if e.name == view.EV_SHOW and type(e.p) == "table" and e.p.hint then out[#out + 1] = e.p.hint end
	end
	return out
end

local function hintTree(w)
	w.R.render("AoM_RuleHint", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	return w.R.render("AoM_RuleHint", {})
end

-- the hint window's buttons ("Don't show again", OK)
local function hintButtons(tree)
	local kids = tree.content.children
	local foot = kids[#kids].layout.children
	return foot[2], foot[3]
end

-- closes the open hint with a button (ok / never) and hands the seen
-- command to the game script; returns its params (nil: none sent)
local function closeHintBy(w, which)
	local tree = hintTree(w)
	local never, ok = hintButtons(tree)
	local before = #seenCommands(w)
	;(which == "never" and never or ok).onClick()
	w.R.runJoins()
	local c = seenCommands(w)[before + 1]
	if c then w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	return c and c.p
end

-- the ship hint tells ship_rework's rules: a game with it on (after
-- express_fare)
local shipF = T.feature("ship_rework")
local function shipGame(y, opts)
	opts = opts or {}
	opts.extra = { shipF }
	return hintGame(y, opts)
end

T.test("rule hints: the list's rows: modes, the feature each needs, texts in the one table and in F.strings", function()
	T.eq(hints.ORDER[1], "rail"); T.eq(hints.ORDER[2], "ship")
	T.eq(hints.LIST.rail.feature, "express_fare")
	T.eq(hints.LIST.ship.feature, "ship_rework")
	T.eq(hints.LIST.rail.enabled, nil, "shown"); T.eq(hints.LIST.ship.enabled, nil, "shown")
	T.eq(table.concat(hints.LIST.rail.lines, ","), "rail_1,rail_2,rail_3,rail_4")
	T.eq(table.concat(hints.LIST.ship.lines, ","), "ship_1,ship_2,ship_3,ship_4,ship_5")
	T.eq(table.concat(hints.LIST.ship.modes, ","), "SHIP,SMALL_SHIP")
	for _, key in ipairs(hints.ORDER) do
		local h = hints.LIST[key]
		T.eq(h.trigger, "depot")
		T.truthy(#h.lines >= 3 and #h.lines <= 5, key .. ": 3 to 5 lines")
		for _, k in ipairs({ h.heading, unpack(h.lines) }) do
			T.truthy(hints.TEXTS[k] and hints.TEXTS[k].ja ~= "" and hints.TEXTS[k].en ~= "", key .. " " .. k)
			T.eq(f.strings[hints.stringKey(k)].ja, hints.TEXTS[k].ja)
		end
	end
	for k, t in pairs(hints.TEXTS) do
		T.eq(f.strings["hint_" .. k].en, t.en, k)
		-- the terms of the AoM texts: no 罰, no 既定
		T.eq(t.ja:find("罰", 1, true), nil, k); T.eq(t.ja:find("既定", 1, true), nil, k)
	end
	-- the mod setting: a new game's first state, on by default
	local p = f.params[1]
	T.eq(p.key, "hints"); T.eq(p.values[p.default].value, true)
	T.eq(p.name.ja, hints.TEXTS.setting.ja)
	T.eq(T.options({ f }, {})[f.id].hints, true)
	T.eq(T.options({ f }, { aom_window__hints = 2 })[f.id].hints, false)
	T.eq(hints.valid("rail"), true); T.eq(hints.valid("nope"), false); T.eq(hints.valid(nil), false); T.eq(hints.valid({}), false)
end)

T.test("rule hints: needed / due: the switch, the feature, the marks; odd input (nil, userdata, cycles) does not raise", function()
	local on = function() return true end
	T.eq(table.concat(hints.needed(on, true), ","), "rail,ship")
	T.eq(#hints.needed(on, false), 0, "off")
	T.eq(#hints.needed(on, nil), 0, "not copied yet: not on")
	T.eq(table.concat(hints.needed(on, true, { rail = true }), ","), "ship", "seen in the save")
	T.eq(table.concat(hints.needed(on, true, nil, { ship = true }), ","), "rail", "shown in this session")
	T.eq(table.concat(hints.needed(function(id) return id ~= "express_fare" end, true), ","), "ship", "express_fare off")
	T.eq(table.concat(hints.needed(function(id) return id ~= "ship_rework" end, true), ","), "rail", "ship_rework off")
	T.eq(table.concat(hints.needed(function(id) if id == "ship_rework" then return false end return true end, true), ","), "rail", "ship_rework false")
	T.eq(table.concat(hints.needed(function(id) return id == "ship_rework" or nil end, true), ","), "ship", "express_fare not in the index")
	T.eq(table.concat(hints.needed(function() return nil end, true), ","), "", "neither in the index")
	T.eq(table.concat(hints.needed(function() return 1 end, true), ","), "", "only true is on")
	T.eq(table.concat(hints.needed(nil, true), ","), "", "no isOn: no feature is on")
	T.eq(table.concat(hints.needed(on, true, T.mock.userdata({ 1 }), "x"), ","), "rail,ship")
	local cyc = {}
	cyc.self = cyc
	T.eq(table.concat(hints.needed(on, true, cyc, cyc), ","), "rail,ship")
	T.eq(hints.due({ "rail", "ship" }, { ship = true }), "ship")
	T.eq(hints.due({ "rail", "ship" }, { rail = true, ship = true }), "rail", "in order")
	T.eq(hints.due({}, { rail = true }), nil)
	T.eq(hints.due(nil, nil), nil)
	T.eq(hints.due({ "rail" }, T.mock.userdata({})), nil)
	T.eq(hints.due({ "rail" }, { rail = 1 }), nil, "only true")
end)

T.test("rule hints: depotIs: by transport mode, a maintenance building (no nodes) not, odd depots (nil, userdata, raising) false", function()
	local function depot(modes, nodes)
		local tm = {}
		for _, n in ipairs(modes) do tm[TM[n]] = true end
		return { transportModes = tm, inNodes = T.mock.userdata(nodes or { 1 }), outNodes = T.mock.userdata({}) }
	end
	T.eq(hints.depotIs("rail", depot({ "TRAIN" }), TM), true)
	T.eq(hints.depotIs("rail", depot({ "ELECTRIC_TRAIN" }), TM), true)
	T.eq(hints.depotIs("rail", depot({ "TRAM" }), TM), false, "a tram depot")
	T.eq(hints.depotIs("rail", depot({ "BUS", "TRUCK" }), TM), false, "a road depot")
	T.eq(hints.depotIs("ship", depot({ "SMALL_SHIP" }), TM), true)
	T.eq(hints.depotIs("ship", depot({ "SHIP", "SMALL_SHIP" }), TM), true)
	T.eq(hints.depotIs("ship", depot({ "TRAIN" }), TM), false)
	T.eq(hints.depotIs("rail", depot({ "TRAIN" }, {}), TM), false, "no nodes: a maintenance building")
	local outOnly = depot({ "TRAIN" }, {})
	outOnly.outNodes = T.mock.userdata({ 4 })
	T.eq(hints.depotIs("rail", outOnly, TM), true, "out nodes count as base's line manager counts them")
	-- the modes as an engine vector (userdata indexed by the enum's value)
	local ud = depot({}); ud.transportModes = T.mock.userdata({ false, false, true })
	T.eq(hints.depotIs("rail", ud, { TRAIN = 3, ELECTRIC_TRAIN = 4 }), true)
	T.eq(hints.depotIs("rail", nil, TM), false)
	T.eq(hints.depotIs("rail", depot({ "TRAIN" }), nil), false, "no enum")
	T.eq(hints.depotIs("nope", depot({ "TRAIN" }), TM), false)
	T.eq(hints.depotIs("rail", { transportModes = nil, inNodes = T.mock.userdata({ 1 }) }, TM), false)
	T.eq(hints.depotIs("rail", T.mock.userdata({}), TM), false)
	local raising = setmetatable({}, { __index = function() error("std::exception") end })
	T.eq(hints.depotIs("rail", raising, TM), false)
	local cyc = depot({ "TRAIN" }); cyc.transportModes.self = cyc
	T.eq(hints.depotIs("rail", cyc, TM), true)
end)

T.test("rule hints: the first update copies the mod setting into the save once; stateVersion stays 1", function()
	T.eq(f.gameScript.stateVersion, 1, "a new version would wipe every seen mark")
	local w = hintGame(1905)
	w.tick()
	T.eq(slice(w, "aom_window").hintsOn, true)
	T.eq(w.state.data.v.aom_window, 1)
	T.eq(w.logsWith("aom_window: rule hints on (the mod setting, copied into the save)"), 1)
	w.tick()
	T.eq(w.logsWith("rule hints on (the mod setting"), 1, "once")
	-- the setting off for a new game
	local x = hintGame(1905, { params = { aom_window__hints = 2 } })
	x.tick()
	T.eq(slice(x, "aom_window").hintsOn, false)
	-- a later change of the setting leaves the save's switch alone
	x.modParams.aom_window__hints = 1
	x.tick()
	T.eq(slice(x, "aom_window").hintsOn, false)
	-- an unreadable state: nothing written
	local b = hintGame(1905)
	local sets = b.state.sets
	b.state.get = function() error("not ready") end
	b.tick()
	T.eq(b.state.sets, sets, "broken: nothing written")
end)

T.test("rule hints: no depot, no hint; the first rail depot: one SHOW, the window, OK marks it; a load does not show it again", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0, "no depot")
	T.eq(t.state().hintOpen, false)
	-- a road depot and a maintenance building: still none
	addDepot(w, 501, { "BUS" })
	addDepot(w, 502, { "TRAIN" }, { noNodes = true })
	w.frame()
	T.eq(#hintShows(w), 0)
	-- another company's rail depot: not the player's
	addDepot(w, 503, { "TRAIN" })
	w.notMine[503] = true
	w.frame()
	T.eq(#hintShows(w), 0)
	-- the player's
	addDepot(w, 504, { "ELECTRIC_TRAIN" })
	local from = #w.reactEvents + 1
	w.frame()
	T.eq(table.concat(hintShows(w, from), ","), "rail")
	T.eq(t.state().hintOpen, true); T.eq(t.state().hintKey, "rail")
	T.eq(added(w, "AoM_RuleHint"), 1)
	T.eq(w.logsWith("rule hint rail shown (GUI)"), 1)
	-- shown in this session: no more SHOW while it is open
	from = #w.reactEvents + 1
	w.frame()
	T.eq(#hintShows(w, from), 0)
	local tree = hintTree(w)
	T.eq(tree.w, "Window"); T.eq(tree.title, "ルールのヒント"); T.eq(tree.closable, true)
	T.truthy(hasClass(tree, "aom-rule-hint"))
	T.truthy(hasText(tree.content, hints.TEXTS.rail_heading.ja))
	T.truthy(hasText(tree.content, "・" .. hints.TEXTS.rail_1.ja))
	local p = closeHintBy(w, "ok")
	T.eq(p.hint, "rail"); T.eq(p.hintsOff, nil); T.eq(p.via, "button")
	T.eq(slice(w, "aom_window").hints.rail, true)
	T.eq(slice(w, "aom_window").hintsOn, true)
	T.eq(t.state().hintOpen, false)
	T.eq(w.logsWith("aom_window: rule hint rail seen recorded (closed by its button)"), 1)
	-- the counting stops for what is found and seen: the ship is still looked for
	reload(w)
	from = #w.reactEvents + 1
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w, from), 0, "after a load: not again")
	T.eq(added(w, "AoM_RuleHint"), 1)
	-- both seen: no list made any more
	w.state.data.f.aom_window.hints.ship = true
	local n = w.depotLists
	for _ = 1, 3 do w.frame() end
	T.eq(w.depotLists, n, "nothing to look for: not counted")
end)

T.test("rule hints: a slow read of the depots (perf's clock) logs one line per GUI session, a quick one none", function()
	local w = hintGame(1905)
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local us, step = 0, 0
	perf._setClock(function() return us end)
	local list = api.engine.getEntitiesWithComponent
	api.engine.getEntitiesWithComponent = function(...)
		us = us + step
		return list(...)
	end
	local ok, err = pcall(function()
		hintStart(w)
		addDepot(w, 511, { "BUS" })
		w.frame()
		T.truthy(w.depotLists > 0, "the depots were read")
		T.eq(w.logsWith("depots read ms"), 0, "quick: no line")
		step = 20000
		addDepot(w, 512, { "BUS" })
		w.frame()
		T.eq(w.logsWith("depots read ms"), 1)
		addDepot(w, 513, { "BUS" })
		w.frame()
		T.eq(w.logsWith("depots read ms"), 1, "once per GUI session")
	end)
	perf._setClock(nil)
	if not ok then error(err, 0) end
end)

T.test("rule hints: the first shipyard (small ships too); the x closes it as OK does", function()
	local w = shipGame(1905)
	local t = hintStart(w)
	addDepot(w, 601, { "SMALL_SHIP" })
	w.frame()
	T.eq(t.state().hintKey, "ship")
	local tree = hintTree(w)
	T.truthy(hasText(tree.content, hints.TEXTS.ship_heading.ja))
	local before = #seenCommands(w)
	tree.onClose()
	w.R.runJoins()
	local c = seenCommands(w)[before + 1]
	T.eq(c.p.hint, "ship"); T.eq(c.p.via, "window")
	w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
	T.eq(slice(w, "aom_window").hints.ship, true)
end)

T.test("rule hints: express_fare off: no rail hint, the ship's still comes", function()
	local w = shipGame(1905, { params = { express_fare = 1 } })
	local t = hintStart(w)
	addDepot(w, 701, { "TRAIN" })
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0)
	addDepot(w, 702, { "SHIP" })
	w.frame()
	T.eq(t.state().hintKey, "ship")
end)

T.test("rule hints: off: none shown, nothing marked; on again: the one whose depot stands comes once", function()
	local w = hintGame(1905, { params = { aom_window__hints = 2 } })
	local t = hintStart(w)
	addDepot(w, 801, { "TRAIN" })
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0)
	T.eq(w.depotLists, 0, "off: not counted")
	T.eq(slice(w, "aom_window").hints, nil, "no mark")
	-- the welcome page's check turns it on (a command to the game script)
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, { on = true })
	T.eq(slice(w, "aom_window").hintsOn, true)
	T.eq(w.logsWith("rule hints on (the welcome page's check)"), 1)
	w.frame()
	T.eq(t.state().hintKey, "rail")
	closeHintBy(w, "ok")
	for _ = 1, 3 do w.frame() end
	T.eq(added(w, "AoM_RuleHint"), 1)
	-- odd params change nothing
	local s = w.script()
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, { on = "yes" })
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, nil)
	T.eq(slice(w, "aom_window").hintsOn, true)
	-- an unreadable state: nothing written
	local sets = w.state.sets
	w.state.get = function() error("not ready") end
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, { on = false })
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN, { hint = "ship", hintsOff = true })
	T.eq(w.state.sets, sets, "broken: nothing written")
end)

T.test("rule hints: \"Don't show again\" marks the hint and turns the switch off: the other hint does not come", function()
	local w = shipGame(1905)
	local t = hintStart(w)
	addDepot(w, 901, { "TRAIN" })
	addDepot(w, 902, { "SHIP" })
	w.frame()
	T.eq(t.state().hintKey, "rail", "rail first")
	local p = closeHintBy(w, "never")
	T.eq(p.hint, "rail"); T.eq(p.hintsOff, true)
	T.eq(slice(w, "aom_window").hints.rail, true)
	T.eq(slice(w, "aom_window").hintsOn, false)
	T.eq(w.logsWith("rule hints off (the hint's \"Don't show again\")"), 1)
	local from = #w.reactEvents + 1
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w, from), 0, "no ship hint")
	T.eq(added(w, "AoM_RuleHint"), 1)
end)

T.test("rule hints: the order: the welcome, the decade, then the hint; the hint holds the decade and the event while open", function()
	local w = hintGame(1900, { fresh = true })
	local t = hintStart(w)
	addDepot(w, 1001, { "TRAIN" })
	w.frame()
	T.eq(t.state().open, true, "the welcome first")
	T.eq(t.state().hintOpen, false)
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	t.close("button")
	w.R.runJoins()
	for _, c in ipairs(seenCommands(w)) do w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	w.frame()
	T.eq(t.state().popupDecade, 1900, "the decade next")
	-- the decade is shown in this session: the hint is due, but waits for the popup
	for _ = 1, 3 do w.frame() end
	T.eq(t.state().hintOpen, false, "waits while the popup is open")
	T.truthy(#hintShows(w) > 0, "asked again every second")
	closeByButton(w)
	w.frame()
	T.eq(t.state().hintKey, "rail", "the hint last")
	-- while it is open, a decade's SHOW and an event's wait
	w.R.fire(view.EV_SHOW, { decade = 1910 })
	T.eq(t.state().popupOpen, false, "the decade waits")
	w.R.fire(view.EV_SHOW, { event = "super_express" })
	T.eq(t.state().popupOpen, false, "the event waits")
	-- the player's own decade button still opens one
	T.truthy(t.openPopup(1900))
	t.closePopup()
	closeHintBy(w, "ok")
	w.R.fire(view.EV_SHOW, { decade = 1910 })
	T.eq(t.state().popupDecade, 1910, "after the hint, the decade")
end)

T.test("rule hints: closed with all windows (Ctrl+1): not marked, again after a load", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 1101, { "TRAIN" })
	w.frame()
	local tree = hintTree(w)
	w.R.fire("closeAllWindows")
	tree.onClose()
	w.R.runJoins()
	T.eq(#seenCommands(w), 0)
	T.eq(slice(w, "aom_window").hints, nil)
	T.eq(t.state().hintOpen, false)
	-- (a load: a new instance of the window script, t is the old one's)
	reload(w)
	local from = #w.reactEvents + 1
	w.frame()
	T.eq(table.concat(hintShows(w, from), ","), "rail", "after a load")
	T.eq(added(w, "AoM_RuleHint"), 2)
end)

T.test("rule hints: the depots unreadable: no hint, one warning; a raising component read is skipped", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 1201, { "TRAIN" })
	w.depotsFail = true
	for _ = 1, 3 do w.frame() end
	T.eq(t.state().hintOpen, false)
	T.eq(w.logsWith("rule hints: the player's depots could not be listed"), 1)
	w.depotsFail = false
	w.frame()
	T.eq(t.state().hintKey, "rail", "read again on the next look")
end)

T.test("rule hints: the welcome page's last page ends with the check; a click is sent and shown until the save answers", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	w.frame()
	-- the snapshot's page
	local snap = t.read()
	local intro = snap.tabs[1]
	local last = intro.pages[#intro.pages].blocks
	local chk = last[#last]
	T.eq(chk.kind, "check"); T.eq(chk.key, "hints"); T.eq(chk.value, true)
	T.eq(chk.label, hints.TEXTS.check.ja); T.eq(chk.note, hints.TEXTS.check_note.ja)
	-- drawn on the last page: base's CheckBox and the note (not grey)
	T.truthy(t.open("intro"))
	t.state().sel.page = #intro.pages
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local win = w.R.render("AoM_Window", {})
	local box = findWidget(win.content, "CheckBox")
	T.truthy(box, "the check")
	T.eq(box.value, 1); T.eq(box.label, hints.TEXTS.check.ja)
	local note
	eachWidget(win.content, function(x) if x.w == "TextView" and x.text == hints.TEXTS.check_note.ja then note = x end end)
	T.truthy(note and hasClass(note, "aom-check-note") and not hasClass(note, "aom-small"), "white, not grey")
	-- a click: the command after it, the box keeps the click meanwhile
	box.onValueChange(0)
	T.eq(#w.R.joins, 1)
	w.R.runJoins()
	local sent
	for _, c in ipairs(w.sent) do if c.name == view.EV_HINTS then sent = c end end
	T.eq(sent.p.on, false)
	win = w.R.render("AoM_Window", {})
	T.eq(findWidget(win.content, "CheckBox").value, 0, "the click shown before the answer")
	w.script().handleEvent(nil, w.state, sent.src, sent.id, sent.name, sent.p)
	T.eq(slice(w, "aom_window").hintsOn, false)
	-- the window's next read brings the save's value: the click's mark goes
	w.frame()
	win = w.R.render("AoM_Window", {})
	T.eq(t.state().checks.hints, nil)
	T.eq(findWidget(win.content, "CheckBox").value, 0)
	-- English
	local en = view.introTab({ isOn = function() return true end, tr = function(_, _, fb) return tr(nil, nil, fb, "en") end, hintsOn = false },
		function(k) return tr(nil, nil, tabs.UI[k], "en") end)
	local b = en.pages[#en.pages].blocks
	T.eq(b[#b].label, "Show rule hints"); T.eq(b[#b].value, false)
end)

T.test("rule hints: the window's layout: a layout at the root, the tag and the gold heading, bullets, \"Don't show again\" then OK on the right", function()
	local b = mockBuiltin()
	local p = hints.popup("rail", function(_, fb) return fb.en end)
	T.eq(p.title, "Rule hint"); T.eq(p.ok, "OK"); T.eq(p.never, "Don't show again"); T.eq(#p.lines, 4); T.eq(p.test, nil)
	local root = ui.ruleHint(b, p, {})
	T.eq(root.w, "BoxLayout", "a layout at the root")
	local kids = root.children
	local head = kids[1].layout.children
	T.truthy(hasClass(head[1], "aom-logo-badge"), "the AoM tag")
	T.truthy(hasClass(head[2], "aom-rh-heading")); T.eq(head[2].text, "Express fares for fast trains")
	T.eq(kids[2].text, "- " .. hints.TEXTS.rail_1.en, "English: ASCII")
	T.eq(ui.ruleHint(b, hints.popup("rail", function(_, fb) return fb.ja end, false, "ja"), {}).children[2].text, "・" .. hints.TEXTS.rail_1.ja)
	local never, ok = hintButtons({ content = root })
	T.truthy(hasClass(never, "secondary")); T.truthy(hasClass(ok, "primary"))
	T.eq(never.content.text, "Don't show again"); T.eq(ok.content.text, "OK")
	-- no sound, no other button
	local buttons = 0
	eachWidget(root, function(x) if x.w == "Button" then buttons = buttons + 1 end end)
	T.eq(buttons, 2)
	-- before the read: the same frame
	local waiting = ui.ruleHint(b, nil, {})
	T.eq(waiting.w, "BoxLayout"); T.truthy(hasText(waiting, "…"))
	T.eq(hints.popup("nope", function() return "x" end), nil)
	-- the CSS: centred, the lines wrap inside the window's width
	local css = windowCss()
	local c = css["Window!aom-rule-hint Window::Content"]
	local line = css["Window!aom-rule-hint TextView!aom-rh-line"]
	T.truthy(line.textAutoWrap and line.maxSize[1] <= c.maxSize[1] - c.padding[2] - c.padding[4])
	T.eq(css["Window!aom-rule-hint TextView!aom-rh-heading"].color[1], 1.0, "gold")
end)

T.test("rule hints: the test events (dev_tests on): SHOW { hint, test } any time, marking nothing; hint_reset and hints_set relayed", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	w.frame()
	catchLog(function() w.R.fire(view.EV_SHOW, { hint = "ship", test = true }) end)
	T.eq(t.state().hintOpen, true); T.eq(t.state().hintTest, true)
	local tree = hintTree(w)
	T.truthy(hasText(tree.content, hints.TEXTS.ship_heading.ja))
	closeHintBy(w, "never")
	T.eq(#seenCommands(w), 0, "nothing marked")
	T.eq(slice(w, "aom_window").hintsOn, true)
	catchLog(function() w.R.fire(view.EV_SHOW, { hint = "nope", test = true }) end)
	T.eq(t.state().hintOpen, false)
	-- the real hint, seen, then reset by the test event
	addDepot(w, 1301, { "TRAIN" })
	w.frame()
	closeHintBy(w, "ok")
	T.eq(slice(w, "aom_window").hints.rail, true)
	w.R.fire(view.EV_HINT_RESET, { hint = "rail" })
	w.R.runJoins()
	for _, c in ipairs(w.sent) do
		if c.name == view.EV_HINT_RESET then w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	end
	T.eq(slice(w, "aom_window").hints.rail, nil)
	w.frame()
	T.eq(t.state().hintKey, "rail", "again, without a load")
	closeHintBy(w, "ok")
	-- hints_set
	w.R.fire(view.EV_HINTS_SET, { on = false })
	w.R.runJoins()
	for _, c in ipairs(w.sent) do
		if c.name == view.EV_HINTS_SET then w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	end
	T.eq(slice(w, "aom_window").hintsOn, false)
	-- "all"
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINT_RESET, { hint = "all" })
	T.eq(slice(w, "aom_window").hints, nil)
	-- the hide test closes it, marking nothing
	catchLog(function() w.R.fire(view.EV_SHOW, { hint = "rail", test = true }) end)
	catchLog(function() w.R.fire(view.EV_HIDE, { hint = true }) end)
	T.eq(t.state().hintOpen, false)
	T.eq(slice(w, "aom_window").hints, nil)
end)

T.test("rule hints: dev_tests off: the test events are refused, the game script takes none of them", function()
	local w = hintGame(1905, { devOff = true })
	local t = hintStart(w)
	w.frame()
	local lines = catchLog(function() w.R.fire(view.EV_SHOW, { hint = "rail", test = true }) end)
	T.eq(t.state().hintOpen, false)
	T.eq(count(lines, "ignored: the development test tools are off"), 1)
	catchLog(function() w.R.fire(view.EV_HINT_RESET, { hint = "all" }) end)
	w.R.runJoins()
	local relayed = 0
	for _, c in ipairs(w.sent) do if c.name == view.EV_HINT_RESET then relayed = relayed + 1 end end
	T.eq(relayed, 0, "nothing relayed")
	w.state.data.f.aom_window.hints = { rail = true }
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINT_RESET, { hint = "all" })
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS_SET, { on = false })
	T.eq(slice(w, "aom_window").hints.rail, true)
	T.eq(slice(w, "aom_window").hintsOn, true)
	-- the subscriptions the hints need
	local subs = table.concat(w.state.subscriptions or {}, ",")
	for _, n in ipairs({ view.EV_HINTS, view.EV_HINT_RESET, view.EV_HINTS_SET }) do T.truthy(subs:find(n, 1, true), n) end
	T.truthy(devTests.RELAYED[2] == view.EV_HINT_RESET and devTests.RELAYED[3] == view.EV_HINTS_SET)
end)

T.test("dev_tests off: the test hide closes the welcome, a decade's popup, the event window and a hint ({ hint = true }), marks nothing; the other test events stay refused", function()
	-- the welcome on a new game
	local w = game(1985, nil, { fresh = true, devOff = true })
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	w.frame()
	T.eq(t.state().open, true, "the welcome is up")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	w.R.render("AoM_Window", {})
	local lines = catchLog(function() w.R.fire(view.EV_HIDE, nil) end)
	T.eq(t.state().open, false)
	T.eq(t.state().welcomeOpen, false); T.eq(t.state().welcomeUnsent, false)
	T.eq(count(lines, "aom_window: test hide: window (nothing marked seen)"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "ignored"), 0, table.concat(lines, "\n"))
	deliver(w)
	T.eq(#seenCommands(w), 0, "nothing marked seen")
	T.eq(slice(w, "aom_window").welcome, "due", "the welcome still due in the save")
	-- nothing open: one line, no error
	lines = catchLog(function() w.R.fire(view.EV_HIDE, nil) end)
	T.eq(count(lines, "aom_window: test hide: nothing open"), 1, table.concat(lines, "\n"))
	-- odd params: no error
	catchLog(function() w.R.fire(view.EV_HIDE, "odd") end)
	t.reset()

	-- a decade's popup
	local d = game(1985, nil, { devOff = true })
	t = d.ui()
	t.reset()
	d.tick()
	d.state.data.f.era_and_region.pending = { decade = 1980, region = "europe" }
	d.R.render("AoM_Button")
	T.truthy(t.openPopup(1980))
	lines = catchLog(function() d.R.fire(view.EV_HIDE, { popup = true }) end)
	T.eq(t.state().popupOpen, false)
	T.eq(count(lines, "aom_window: test hide: era popup (nothing marked seen)"), 1, table.concat(lines, "\n"))
	d.R.runJoins()
	T.eq(#seenCommands(d), 0)
	T.eq(d.state.data.f.era_and_region.pending.decade, 1980, "the decade still waiting")
	t.reset()

	-- the event window (strawberries' coming)
	local b = berryGame(1912, { announced = true }, { devOff = true })
	b.state.data.f.aom_window.seen = 1910
	t = b.ui()
	t.reset()
	b.tick()
	b.R.render("AoM_Button")
	b.frame()
	popupTree(b)
	T.eq(t.state().popupEvent, "strawberries", "the event window is up")
	lines = catchLog(function() b.R.fire(view.EV_HIDE, nil) end)
	T.eq(t.state().popupOpen, false)
	T.eq(count(lines, "aom_window: test hide: era popup (nothing marked seen)"), 1, table.concat(lines, "\n"))
	b.R.runJoins()
	T.eq(#seenCommands(b), 0, "the event not marked seen")
	-- the test show of it stays refused
	lines = catchLog(function() b.R.fire(view.EV_SHOW, { event = "strawberries", test = true }) end)
	T.eq(t.state().popupOpen, false)
	T.eq(count(lines, "ignored: the development test tools are off"), 1, table.concat(lines, "\n"))
	t.reset()

	-- a rule hint: { hint = true } closes it only
	local h = hintGame(1905, { devOff = true })
	t = hintStart(h)
	h.frame()
	addDepot(h, 504, { "TRAIN" })
	h.frame()
	T.eq(t.state().hintOpen, true, "the rail hint is up")
	T.truthy(t.open("speed"))
	lines = catchLog(function() h.R.fire(view.EV_HIDE, { hint = true }) end)
	T.eq(t.state().hintOpen, false)
	T.eq(t.state().open, true, "the window left open")
	T.eq(count(lines, "aom_window: test hide: rule hint (nothing marked seen)"), 1, table.concat(lines, "\n"))
	h.R.runJoins()
	T.eq(#seenCommands(h), 0, "the hint not marked seen")
	T.eq((slice(h, "aom_window").hints or {}).rail, nil)
	-- show (test view, test hint), seen_test: still refused
	lines = catchLog(function()
		h.R.fire(view.EV_SHOW, { tab = "era" })
		h.R.fire(view.EV_SHOW, { hint = "rail", test = true })
		h.R.fire(view.EV_SEEN_TEST, { welcome = true })
	end)
	T.eq(t.state().hintOpen, false)
	T.eq(t.state().sel.tab, "speed", "no test view")
	T.eq(count(lines, "aom_window.show (test view) ignored"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "aom_window.show (test hint) ignored"), 1, table.concat(lines, "\n"))
	T.eq(count(lines, "aom_window.seen_test ignored"), 1, table.concat(lines, "\n"))
	t.reset()
end)

T.test("rule hints: after a one-off event: the strawberry window first, the hint when it is closed", function()
	local w = hintGame(1912, { params = {} })
	w.features[#w.features + 1] = berries
	w.state.data.f.aom_window.seen = 1910
	w.state.data.f.strawberries = { auto = { announced = true } }
	w.state.data.v.strawberries = 1
	w.gui = w.script()
	local t = hintStart(w)
	addDepot(w, 1401, { "TRAIN" })
	w.frame()
	T.eq(t.state().popupEvent, "strawberries", "the event first")
	T.eq(t.state().hintOpen, false)
	popupTree(w)
	for _ = 1, 2 do w.frame() end
	T.eq(t.state().hintOpen, false, "waits for the event's window")
	closeByButton(w)
	w.frame()
	T.eq(t.state().hintKey, "rail", "the hint last")
end)

T.test("rule hints: the depots are read again only when their number changes; one handler for hint_reset; the check's note fits the text width", function()
	local w = shipGame(1905)
	local t = hintStart(w)
	addDepot(w, 1501, { "BUS" })
	local reads = 0
	local get = api.engine.getComponent
	api.engine.getComponent = function(e, kind)
		if kind == "VEHICLE_DEPOT" then reads = reads + 1 end
		return get(e, kind)
	end
	w.frame()
	T.eq(reads, 1)
	for _ = 1, 3 do w.frame() end
	T.eq(reads, 1, "the same list: not read again")
	addDepot(w, 1502, { "SHIP" })
	w.frame()
	T.eq(reads, 3, "a new depot: read again")
	T.eq(t.state().hintKey, "ship")
	api.engine.getComponent = get
	-- (the mock calls every handler of a name; the game may call one only)
	local n = 0
	for _, h in ipairs(w.R.handlers[view.EV_HINT_RESET] or {}) do if h.__owner == "AoM_Button" then n = n + 1 end end
	T.eq(n, 1)
	local css = windowCss()
	local note = css["Window!aom-window TextView!aom-check-note"]
	local body = css["Window!aom-window TextView!aom-text"]
	T.eq(note.maxSize[1] + note.margin[4], body.maxSize[1], "indent taken from the width")
end)

T.test("rule hints: ship_rework off: no hint at a shipyard, the test event still opens it; the rail hint as usual", function()
	local w = shipGame(1905, { params = { ship_rework = 1 } })
	local t = hintStart(w)
	addDepot(w, 1601, { "SHIP" })
	addDepot(w, 1602, { "SMALL_SHIP" })
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0)
	T.eq(t.state().hintOpen, false)
	T.truthy(w.depotLists > 0, "the rail hint is still looked for")
	-- the window by hand, to see it
	catchLog(function() w.R.fire(view.EV_SHOW, { hint = "ship", test = true }) end)
	T.eq(t.state().hintKey, "ship"); T.eq(t.state().hintTest, true)
	T.truthy(hasText(hintTree(w).content, hints.TEXTS.ship_heading.ja))
	closeHintBy(w, "ok")
	T.eq(#seenCommands(w), 0, "nothing marked")
	-- the rail depot: its hint as usual
	addDepot(w, 1603, { "TRAIN" })
	w.frame()
	T.eq(t.state().hintKey, "rail")
	closeHintBy(w, "ok")
	for _ = 1, 3 do w.frame() end
	T.eq(added(w, "AoM_RuleHint"), 2, "the test window and the rail hint only")
	T.eq(slice(w, "aom_window").hints.ship, nil, "the ship hint not marked")
end)

T.test("rule hints: a row with enabled = false is never needed, whatever its feature", function()
	local ok, err = pcall(function()
		hints.LIST.ship.enabled = false
		T.eq(table.concat(hints.needed(function() return true end, true), ","), "rail")
		hints.LIST.ship.enabled = nil
		T.eq(table.concat(hints.needed(function() return true end, true), ","), "rail,ship")
	end)
	hints.LIST.ship.enabled = nil
	if not ok then error(err, 0) end
end)

T.test("rule hints: ship_rework not in the game: no hint at a shipyard", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 1651, { "SHIP" })
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0)
	T.eq(t.state().hintOpen, false)
end)

T.test("rule hints: ship_rework on: the first water depot queues the ship hint, its five texts in the window; a rail depot after it brings the rail hint unchanged", function()
	local w = shipGame(1905)
	local t = hintStart(w)
	-- a water maintenance building (the component without nodes): not a depot
	addDepot(w, 1661, { "SHIP", "SMALL_SHIP" }, { noNodes = true })
	for _ = 1, 2 do w.frame() end
	T.eq(#hintShows(w), 0, "no hint at a maintenance building")
	-- the shipyard (vanilla's and the clean one take both water modes)
	addDepot(w, 1662, { "SHIP", "SMALL_SHIP" })
	local from = #w.reactEvents + 1
	w.frame()
	T.eq(table.concat(hintShows(w, from), ","), "ship")
	T.eq(t.state().hintKey, "ship")
	T.eq(w.logsWith("rule hint ship shown (GUI)"), 1)
	local tree = hintTree(w)
	T.truthy(hasText(tree.content, hints.TEXTS.ship_heading.ja))
	for _, k in ipairs({ "ship_1", "ship_2", "ship_3", "ship_4", "ship_5" }) do
		T.truthy(hasText(tree.content, "・" .. hints.TEXTS[k].ja), k)
	end
	local p = closeHintBy(w, "ok")
	T.eq(p.hint, "ship"); T.eq(p.hintsOff, nil)
	T.eq(slice(w, "aom_window").hints.ship, true)
	T.eq(slice(w, "aom_window").hintsOn, true)
	addDepot(w, 1663, { "TRAIN" })
	w.frame()
	T.eq(t.state().hintKey, "rail")
	T.truthy(hasText(hintTree(w).content, hints.TEXTS.rail_heading.ja))
	closeHintBy(w, "ok")
	for _ = 1, 3 do w.frame() end
	T.eq(added(w, "AoM_RuleHint"), 2, "each once")
	-- the English window: the heading and five lines
	local en = hints.popup("ship", function(_, fb) return fb.en end)
	T.eq(en.heading, "Big ships are cheap to run but slow in port")
	T.eq(#en.lines, 5)
end)

T.test("rule hints: ship_rework on, hints off: no hint at a shipyard, nothing marked", function()
	local w = shipGame(1905, { params = { aom_window__hints = 2 } })
	local t = hintStart(w)
	addDepot(w, 1671, { "SHIP" })
	addDepot(w, 1672, { "TRAIN" })
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w), 0)
	T.eq(t.state().hintOpen, false)
	T.eq(w.depotLists, 0, "off: not counted")
	T.eq(slice(w, "aom_window").hints, nil, "no mark")
end)

T.test("rule hints: ship_rework on, the order: the welcome, the decade, then the ship hint", function()
	local w = shipGame(1900, { fresh = true })
	local t = hintStart(w)
	addDepot(w, 1681, { "SHIP" })
	w.frame()
	T.eq(t.state().open, true, "the welcome first")
	T.eq(t.state().hintOpen, false)
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	t.close("button")
	w.R.runJoins()
	for _, c in ipairs(seenCommands(w)) do w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	w.frame()
	T.eq(t.state().popupDecade, 1900, "the decade next")
	for _ = 1, 3 do w.frame() end
	T.eq(t.state().hintOpen, false, "waits while the popup is open")
	closeByButton(w)
	w.frame()
	T.eq(t.state().hintKey, "ship", "the hint last")
	w.R.fire(view.EV_SHOW, { decade = 1910 })
	T.eq(t.state().popupOpen, false, "the decade waits")
	closeHintBy(w, "ok")
	w.R.fire(view.EV_SHOW, { decade = 1910 })
	T.eq(t.state().popupDecade, 1910, "after the hint, the decade")
end)

T.test("rule hints: the same number of depots but another one (a road depot pulled down, a rail one built): read again, the hint comes", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 1701, { "BUS" })
	for _ = 1, 2 do w.frame() end
	T.eq(t.state().hintOpen, false)
	-- in the same second: the road depot gone, a rail depot built
	w.byType.VEHICLE_DEPOT[1701] = nil
	addDepot(w, 1702, { "TRAIN" })
	w.frame()
	T.eq(t.state().hintKey, "rail")
end)

T.test("rule hints: off, a road depot swapped for a rail one, on again: the rail depot standing brings the hint once", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 1801, { "BUS" })
	w.frame()
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, { on = false })
	w.frame()
	w.byType.VEHICLE_DEPOT[1801] = nil
	addDepot(w, 1802, { "ELECTRIC_TRAIN" })
	for _ = 1, 2 do w.frame() end
	T.eq(t.state().hintOpen, false, "off: none")
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS, { on = true })
	w.frame()
	T.eq(t.state().hintKey, "rail", "on again: it comes")
	closeHintBy(w, "ok")
	for _ = 1, 3 do w.frame() end
	T.eq(added(w, "AoM_RuleHint"), 1, "once")
end)

T.test("rule hints: the check's line and the setting's tooltip name the rail depot only (the ship hint is kept out)", function()
	for _, k in ipairs({ "check_note", "setting_tip" }) do
		T.eq(hints.TEXTS[k].ja:find("造船所", 1, true), nil, k)
		T.eq(hints.TEXTS[k].en:find("shipyard", 1, true), nil, k)
		T.truthy(hints.TEXTS[k].ja:find("鉄道の車庫", 1, true), k)
	end
end)

-- the commands the button sent, handed to the game script in order
local function runCommands(w, from)
	for i = from or 1, #w.sent do
		local c = w.sent[i]
		if c.kind == "event" then w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
	end
	return #w.sent + 1
end

T.test("seen_test: a new game: the welcome, then the decade, then the rail hint, each marked as its close would; a load shows none again", function()
	local w = hintGame(1900, { fresh = true })
	local t = hintStart(w)
	addDepot(w, 1901, { "TRAIN" })
	w.frame()
	T.eq(t.state().open, true, "the welcome")
	w.R.render("AoM_Window", {})
	for _, fn in ipairs(w.R.mounts) do fn() end
	local at = #w.sent + 1
	w.R.fire(view.EV_SEEN_TEST, { welcome = true })
	T.eq(t.state().open, false, "closed as by its button")
	w.R.runJoins()
	at = runCommands(w, at)
	T.eq(slice(w, "aom_window").welcome, "seen")
	T.eq(w.logsWith("aom_window: seen_test: welcome recorded"), 1)
	w.frame()
	T.eq(t.state().popupDecade, 1900, "the decade next")
	popupTree(w)
	w.R.fire(view.EV_SEEN_TEST, { era = true })
	T.eq(t.state().popupOpen, false)
	w.R.runJoins()
	at = runCommands(w, at)
	T.eq(slice(w, "aom_window").seen, 1900)
	T.eq(w.logsWith("aom_window: seen_test: era 1900 recorded"), 1)
	w.frame()
	T.eq(t.state().hintKey, "rail", "the hint last")
	hintTree(w)
	w.R.fire(view.EV_SEEN_TEST, { hint = "rail" })
	T.eq(t.state().hintOpen, false)
	w.R.runJoins()
	runCommands(w, at)
	T.eq(slice(w, "aom_window").hints.rail, true)
	T.eq(slice(w, "aom_window").hintsOn, true, "as OK: the switch stays on")
	T.eq(w.logsWith("aom_window: seen_test: hint rail recorded"), 1)
	reload(w)
	local from = #w.reactEvents + 1
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w, from), 0, "after a load: not again")
	T.eq(added(w, "AoM_RuleHint"), 1)
end)

T.test("seen_test: all three at once with no window open, one line; odd params mark nothing; broken: nothing written", function()
	local w = hintGame(1925, { fresh = true })
	w.tick()
	local s = w.script()
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, { welcome = true, era = true, hint = "rail" })
	local own = slice(w, "aom_window")
	T.eq(own.welcome, "seen"); T.eq(own.seen, 1920); T.eq(own.hints.rail, true)
	T.eq(w.logsWith("aom_window: seen_test: welcome, era 1920, hint rail recorded"), 1)
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, { hint = "nope", era = "yes" })
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, nil)
	T.eq(w.logsWith("seen_test:"), 1, "nothing named: no line")
	local b = hintGame(1925, { fresh = true })
	b.tick()
	local sets = b.state.sets
	b.state.get = function() error("not ready") end
	b.script().handleEvent(nil, b.state, "", view.UI_ID, view.EV_SEEN_TEST, { welcome = true })
	T.eq(b.state.sets, sets, "broken: nothing written")
	T.eq(b.logsWith("seen_test:"), 0)
end)

T.test("seen_test: event: an event, then the editions, each closed and marked as by its button, the next one opens; a load shows none again", function()
	local w = extraGame(1937, { speed100 = { 1926, 100 }, limited = { 1937, 84.2 } })
	w.state.data.f.strawberries = { auto = { announced = true } }
	w.state.data.v.strawberries = 1
	local t = w.ui()
	t.reset()
	w.tick()
	w.R.render("AoM_Button")
	local at = #w.sent + 1
	for _, key in ipairs({ "strawberries", "extra_speed100", "extra_limited" }) do
		w.frame()
		T.eq(t.state().popupEvent, key)
		popupTree(w)
		-- another one named: this window stays
		w.R.fire(view.EV_SEEN_TEST, { event = "extra_super" })
		T.eq(t.state().popupOpen, true)
		w.R.fire(view.EV_SEEN_TEST, { event = key })
		T.eq(t.state().popupOpen, false, key .. " closed")
		w.R.runJoins()
		at = runCommands(w, at)
		T.eq(slice(w, "aom_window").events[key], true)
		T.eq(w.logsWith("aom_window: seen_test: event " .. key .. " recorded"), 1)
	end
	T.eq(slice(w, "aom_window").events.extra_super, nil)
	reload(w)
	for _ = 1, 3 do T.eq(w.frame()[view.EV_SHOW], nil) end
end)

T.test("seen_test: event: one that has not come, was passed over, or is off is refused with one line; the rest of the call is marked", function()
	local w = extraGame(1937, { express = { 1908, 58 }, speed100 = { 1926, 100 }, speed200 = { 1926, 210 } })
	slice(w, "aom_window").company.marks.speed100.skipped = true
	w.tick()
	local function send(p) w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, p) end
	for _, key in ipairs({ "extra_super", "extra_speed100", "strawberries" }) do
		send({ event = key, hint = "rail" })
		T.eq(w.logsWith("seen_test: event " .. key .. " has not come in this game, not marked"), 1)
	end
	T.eq(next(slice(w, "aom_window").events or {}), nil)
	T.eq(slice(w, "aom_window").hints.rail, true)
	send({ event = "nope" }); send({ event = {} })
	T.eq(next(slice(w, "aom_window").events or {}), nil)
	w.modParams.express_fare = 1
	send({ event = "extra_express" })
	T.eq(next(slice(w, "aom_window").events or {}), nil, "express fares off")
	send({ event = "extra_speed200" })
	T.eq(slice(w, "aom_window").events.extra_speed200, true)
end)

T.test("seen_test: dev_tests off: refused on the GUI side, nothing closed, and the game script marks nothing", function()
	local w = hintGame(1900, { fresh = true, devOff = true })
	local t = hintStart(w)
	w.frame()
	T.eq(t.state().open, true)
	local lines = catchLog(function() w.R.fire(view.EV_SEEN_TEST, { welcome = true }) end)
	w.R.runJoins()
	T.eq(t.state().open, true, "the welcome stays")
	T.eq(count(lines, "aom_window.seen_test ignored: the development test tools are off"), 1)
	local relayed = 0
	for _, c in ipairs(w.sent) do if c.name == view.EV_SEEN_TEST then relayed = relayed + 1 end end
	T.eq(relayed, 0)
	w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, { welcome = true, era = true })
	T.eq(slice(w, "aom_window").welcome, "due")
	T.eq(slice(w, "aom_window").seen, nil)
	T.truthy(table.concat(w.state.subscriptions or {}, ","):find(view.EV_SEEN_TEST, 1, true))
	T.eq(devTests.RELAYED[4], view.EV_SEEN_TEST)
end)

T.test("bullets: text.bullet: Japanese \"・\", English and every other language (nil too) \"- \"; the welcome's items follow the language", function()
	local text = require "hummer_age_of_mobility::/core/text.lua"
	T.eq(text.bullet("ja"), "・")
	T.eq(text.bullet("en"), "- "); T.eq(text.bullet("de"), "- "); T.eq(text.bullet(nil), "- "); T.eq(text.bullet({}), "- ")
	local function items(lang)
		local intro = view.introTab({ lang = lang, isOn = function() return true end, tr = function(_, _, fb) return tr(nil, nil, fb, lang) end },
			function(k) return tr(nil, nil, tabs.UI[k], lang) end)
		local out = {}
		for _, blk in ipairs(intro.pages[#intro.pages].blocks) do if blk.kind == "p" then out[#out + 1] = blk.text end end
		return out
	end
	local ja, en = items("ja"), items("en")
	T.truthy(#ja >= 3 and #en == #ja)
	for i = 1, #ja do
		T.eq(ja[i]:sub(1, #"・"), "・", ja[i])
		T.eq(en[i]:sub(1, 2), "- ", en[i])
		T.eq(en[i]:find("・", 1, true), nil, en[i])
	end
	T.eq(items(nil)[1]:sub(1, 2), "- ", "no language: as English")
end)

-- the game's fireReactEvent may run the react handlers at once, inside
-- gui.update (the shown mark of the hint was then written over by that
-- update's own GUI state, and "shown" came twice, e2e 2026-11-22)
T.test("rule hints: SHOW handled inside gui.update: the shown mark stays, one SHOW and one shown line", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	api.gui.fireReactEvent = function(name, p)
		w.reactEvents[#w.reactEvents + 1] = { name = name, p = p, done = true }
		w.R.fire(name, p)
	end
	local frame = function()
		w.appTime = w.appTime + 3
		w.gui.guiUpdate(nil, w.state, w.guiState)
	end
	addDepot(w, 2001, { "TRAIN" })
	for _ = 1, 4 do frame() end
	T.eq(t.state().hintKey, "rail")
	T.eq(w.logsWith("rule hint rail shown (GUI)"), 1, "one shown line")
	T.eq(#hintShows(w), 1, "no SHOW again once shown")
	T.eq(w.W.front, 1, "not pulled to the front every second")
end)

-- e2e 2026-11-22: hints_set { on = false } and hint_reset sent in one
-- second; only hint_reset's line came. The outside tool fires one react
-- event per second (its last one), so the GUI never fired hints_set; on
-- AoM's side both go through, and every switch event now leaves a line
T.test("rule hints: two test events in one frame both reach the game script; every switch event leaves a line, taken or not", function()
	local w = hintGame(1905)
	local t = hintStart(w)
	addDepot(w, 2101, { "TRAIN" })
	w.frame()
	closeHintBy(w, "ok")
	local at = #w.sent + 1
	local lines = catchLog(function()
		w.R.fire(view.EV_HINTS_SET, { on = false })
		w.R.fire(view.EV_HINT_RESET, { hint = "all" })
		w.R.runJoins()
	end)
	T.eq(count(lines, "dev_tests: aom_window.hints_set relayed to the game script"), 1)
	T.eq(count(lines, "dev_tests: aom_window.hint_reset relayed to the game script"), 1)
	runCommands(w, at)
	T.eq(slice(w, "aom_window").hintsOn, false)
	T.eq(slice(w, "aom_window").hints, nil)
	T.eq(w.logsWith("aom_window: rule hints off (test)"), 1)
	T.eq(w.logsWith("aom_window: rule hint all seen mark cleared (test)"), 1)
	-- off: the reset hint does not come back
	local from = #w.reactEvents + 1
	for _ = 1, 3 do w.frame() end
	T.eq(#hintShows(w, from), 0, "off: no hint after the reset")
	T.eq(t.state().hintOpen, false)
	-- the same value again, or a value that is not a boolean: a line each
	local s = w.script()
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS_SET, { on = false })
	T.eq(w.logsWith("aom_window: rule hints already off (test)"), 1)
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS_SET, { on = "false" })
	T.eq(w.logsWith("aom_window: rule hints switch ignored (test): on is string"), 1)
	T.eq(slice(w, "aom_window").hintsOn, false)
	-- on again: the rail depot standing brings it
	s.handleEvent(nil, w.state, "", view.UI_ID, view.EV_HINTS_SET, { on = true })
	T.eq(w.logsWith("aom_window: rule hints on (test)"), 1)
	w.frame()
	T.eq(t.state().hintKey, "rail")
end)

------------------------------------------------------------------------
-- GUI state across a call inside a call: base's fireReactEvent may run the
-- react handlers at once, inside gui.update (not measured in the game; the
-- e2e of 2026-11-22 saw a "shown (GUI)" line twice, a second apart). The
-- handlers fire fireGuiScriptEvent, so guiHandleEvent writes its mark
-- while the outer update still holds the GUI state it read; whatever the
-- outer call writes back at its end (the session's first look making the
-- slice, price_index's monthly snapshot) must not take the mark away.
------------------------------------------------------------------------

local priceF = T.feature("price_index")
local subsidyF = T.feature("transit_subsidy")

-- the next month, of the calendar and of the game's clock (price_index goes
-- by that one, once 7 days of it are gone)
local function writerMonth(w)
	w.date.month = w.date.month + 1
	local ms = api.util.getDefaultYearDuration() / 12
	w.gameTime = (math.floor(w.gameTime / ms) + 1.3) * ms
end

-- fireReactEvent runs the react handlers at once; w.frame is one look
-- (the events it fired already handled). opts.writer: price_index or
-- transit_subsidy in the game, with a new month on every look, so its GUI
-- sends a snapshot and writes its GUI state in every look (after
-- aom_window's; w.monthOn = false: the month stays, nothing more sent)
local function syncGame(y, extra, opts)
	opts = opts or {}
	local list = {}
	for _, x in ipairs(extra or {}) do list[#list + 1] = x end
	if opts.writer then list[#list + 1] = opts.writer end
	local w = game(y, list, opts)
	-- transit_subsidy is off and hidden (D-20261126-21): on as a param would
	if opts.writer == subsidyF then w.modParams.transit_subsidy = 2 end
	if opts.writer then
		w.date = { year = y, month = 1 }
		api.engine.util.getCalendarDate = function() return { year = w.date.year, month = w.date.month, day = 10 } end
		api.engine.util.finance = { computeFinanceTable = function() error("std::exception") end }
	end
	api.gui.fireReactEvent = function(name, p)
		w.reactEvents[#w.reactEvents + 1] = { name = name, p = p }
		w.R.fire(name, p)
	end
	w.frame = function()
		w.appTime = w.appTime + 3
		clock = w.appTime
		if w.date and w.monthOn ~= false then writerMonth(w) end
		local from = #w.reactEvents + 1
		w.gui.guiUpdate(nil, w.state, w.guiState)
		local fired = {}
		for i = from, #w.reactEvents do fired[w.reactEvents[i].name] = (fired[w.reactEvents[i].name] or 0) + 1 end
		return fired
	end
	return w
end

local function showsOf(w, key)
	local n = 0
	for _, e in ipairs(w.reactEvents) do
		if e.name == view.EV_SHOW and type(e.p) == "table" and e.p[key] ~= nil then n = n + 1 end
	end
	return n
end

local function priceSends(w)
	local n = 0
	for _, c in ipairs(w.sent) do if c.kind == "event" and c.name ~= view.EV_SEEN then n = n + 1 end end
	return n
end

-- the snapshots the writer f itself sent (its "<id>.ledger" event): a
-- writer left off sends none
local function writerSends(w, f)
	local n = 0
	for _, c in ipairs(w.sent) do if c.kind == "event" and c.name == f.id .. ".ledger" then n = n + 1 end end
	return n
end

-- the GUI state written over: by the session's first look (the slice
-- made), or by a feature after aom_window writing its own in the same look
local WRITERS = { { tag = " (the session's first look)" },
	{ f = priceF, tag = " (price_index writing in the same look)" },
	{ f = subsidyF, tag = " (transit_subsidy writing in the same look)" } }

for _, wr in ipairs(WRITERS) do
	local tag = wr.tag

	-- transit_subsidy runs only with its hidden mark taken off (registry.options)
	local function unhide(fn) return wr.f == subsidyF and T.unhiding("transit_subsidy", fn) or fn end
	T.test("GUI state, SHOW handled inside gui.update: the era introduction's shown mark stays, one SHOW" .. tag, unhide(function()
		local w = syncGame(1900, nil, { writer = wr.f })
		w.ui().reset()
		w.tick()
		w.R.render("AoM_Button")
		for _ = 1, 4 do w.frame() end
		if wr.f then T.truthy(priceSends(w) >= 4, "sent (and wrote) every look") end
		T.eq(w.logsWith("era introduction 1900 shown (GUI)"), 1, "one shown line")
		T.eq(showsOf(w, "decade"), 1, "no SHOW again once shown")
	end))

	T.test("GUI state, SHOW handled inside gui.update: the event's shown mark stays, one SHOW" .. tag, unhide(function()
		local w = syncGame(1912, { berries }, { writer = wr.f })
		w.state.data.f.strawberries = { auto = { announced = true } }
		w.state.data.v.strawberries = 1
		w.state.data.f.aom_window.seen = 1910
		local t = w.ui()
		t.reset()
		w.tick()
		w.R.render("AoM_Button")
		for _ = 1, 4 do w.frame() end
		T.eq(t.state().popupEvent, "strawberries")
		T.eq(w.logsWith("event strawberries shown (GUI)"), 1, "one shown line")
		T.eq(showsOf(w, "event"), 1, "no SHOW again once shown")
		if wr.f then T.truthy(writerSends(w, wr.f) >= 1, "the writer sent (and wrote)") end
	end))
end

for _, wr in ipairs(WRITERS) do
	local tag = wr.f and wr.tag or " (aom_window alone; the first look's slice: one welcome shown line)"
	local function unhide(fn) return wr.f == subsidyF and T.unhiding("transit_subsidy", fn) or fn end
	T.test("GUI state, the welcome's close told on a TICK inside gui.update: the decade comes" .. tag, unhide(function()
		local w = syncGame(1900, nil, { fresh = true, writer = wr.f })
		local t = w.ui()
		t.reset()
		w.R.render("AoM_Button")
		w.tick(); w.tick()
		-- the writer only in the look of the TICK below (its first look sends
		-- too: the month not sent yet)
		w.monthOn = false
		w.frame(); w.frame()
		T.eq(t.state().welcomeOpen, true, "the welcome open")
		w.R.render("AoM_Window", {})
		-- gone without onClose (all windows at once): told on the next TICK,
		-- which runs inside gui.update here
		w.R.render("AoM_Button")
		for _, fn in ipairs(w.R.unmounts) do fn() end
		T.eq(t.state().welcomeUnsent, true)
		w.monthOn = true
		w.frame()
		w.monthOn = false
		T.eq(t.state().welcomeUnsent, false, "told on the TICK")
		T.eq(w.logsWith("welcome page closed (GUI)"), 1)
		T.eq(w.guiState.data.f.aom_window.welcome, "closed", "the closed mark in the GUI state")
		-- the decades go on
		for _ = 1, 3 do w.frame() end
		T.eq(showsOf(w, "decade") >= 1, true, "the 1900s introduction asked for")
		T.eq(w.logsWith("era introduction 1900 shown (GUI)"), 1)
		T.eq(w.logsWith("welcome page shown (GUI)"), 1, "one shown line (the first look made the slice)")
		if wr.f then T.truthy(writerSends(w, wr.f) >= 1, "the writer sent (and wrote)") end
	end))
end

for i = 2, 3 do
	local wr = WRITERS[i]
	local function unhide(fn) return wr.f == subsidyF and T.unhiding("transit_subsidy", fn) or fn end
	T.test("GUI state, a rule hint's SHOW handled inside gui.update: the shown mark stays" .. wr.tag, unhide(function()
		-- (transit_subsidy off and hidden, D-20261126-21: on as a param would)
		local w = hintGame(1905, { extra = { wr.f }, params = wr.f == subsidyF and { transit_subsidy = 2 } or nil })
		w.date = { year = 1905, month = 1 }
		api.engine.util.getCalendarDate = function() return { year = w.date.year, month = w.date.month, day = 10 } end
		api.engine.util.finance = { computeFinanceTable = function() error("std::exception") end }
		local t = hintStart(w)
		api.gui.fireReactEvent = function(name, p)
			w.reactEvents[#w.reactEvents + 1] = { name = name, p = p }
			w.R.fire(name, p)
		end
		local frame = function()
			w.appTime = w.appTime + 3
			writerMonth(w)
			w.gui.guiUpdate(nil, w.state, w.guiState)
		end
		addDepot(w, 2201, { "TRAIN" })
		for _ = 1, 5 do frame() end
		T.truthy(priceSends(w) >= 5, "sent (and wrote) every look")
		T.eq(t.state().hintKey, "rail")
		T.eq(w.logsWith("rule hint rail shown (GUI)"), 1, "one shown line")
		T.eq(#hintShows(w), 1, "no SHOW again once shown")
		T.eq(w.W.front, 1, "not pulled to the front every second")
	end))
end

-- the texts as aom-text wrote them (approved 2026-11-23), copied letter for letter
local DRAFT = {
	title = { ja = "ルールのヒント", en = "Rule hint" },
	ok = { ja = "OK", en = "OK" },
	never = { ja = "今後は出さない", en = "Don't show again" },
	check = { ja = "ルールのヒントを出す", en = "Show rule hints" },
	check_note = { ja = "鉄道の車庫と船舶格納庫を、それぞれ最初に建てたときに、バニラと違う決まりを短く出します。", en = "When you build your first rail depot, and your first ship depot, a short note shows a rule that differs from vanilla." },
	setting = { ja = "ルールのヒント", en = "Rule hints" },
	setting_tip = { ja = "新しいゲームを始めるときに、ルールのヒントをオンにするかを決めます。ヒントは、鉄道の車庫と船舶格納庫をそれぞれ最初に建てたときに出る、バニラと違う決まりの短い説明です。始めた後は、この設定ではなく、AoM ウィンドウの「はじめに」の「どこを見ればよいか」のページのチェックで切り替えます。", en = "Whether a new game starts with rule hints on. A hint is a short note on a rule that differs from vanilla, shown when you build your first rail depot and your first ship depot. Once the game has begun, this setting no longer changes it: use the check on the \"Where to look\" page of \"Getting started\" in the AoM window." },
	rail_heading = { ja = "速い列車には特急料金", en = "Express fares for fast trains" },
	rail_1 = { ja = "鉄道の路線は、毎月、走行時の平均速度で認定されます。", en = "Every month, each railway line is rated by its average running speed." },
	rail_2 = { ja = "特急の基準以上なら「特急」、急行の基準以上なら「急行」になり、乗客全員の運賃に割増が付きます。", en = "At or above the limited express threshold a line is a limited express, at or above the express threshold an express; either way every passenger's fare gets a surcharge." },
	rail_3 = { ja = "特急の基準は時代とともに上がります。届かなくなったら、停車駅を減らすか、速い新型の車両に入れ替えましょう。", en = "The limited express threshold rises with the era; when a line falls short, cut its stops or move it to faster new trains." },
	rail_4 = { ja = "路線ウィンドウの「特急料金」のセクションで、今の認定・基準・割増率が見られます。", en = "The line window's \"Express fare\" section shows the line's rating, the thresholds and the surcharge." },
	ship_heading = { ja = "大きい船は割安、ただし港で長く止まる", en = "Big ships are cheap to run but slow in port" },
	ship_1 = { ja = "貨物船とタンカーの積載量は、その時代の実際の船に合わせて直してあります。港での積み下ろしは、積載量の多い船ほど時間がかかります。同じ大きさなら、何でも積める貨物船の多くは遅く、積むものが決まった船は速く済みます。", en = "Cargo ships and tankers carry what the real ships of their era did. The more a ship carries, the longer it spends loading and unloading in port; for the same size, most ships that take almost anything are slow and ships built for one cargo are quick." },
	ship_2 = { ja = "速い船ほど運行費が高く、大きい船ほど運ぶ量あたりの運行費が安くなります。", en = "Faster ships cost more to run; bigger ships cost less per unit carried." },
	ship_3 = { ja = "漁場に着けるのは、小型船だけです。魚には、港での積み下ろしが速い漁船が向いています。", en = "Only small ships can berth at fishing grounds. Fishing boats load and unload quickly, so they suit fish best." },
	ship_4 = { ja = "1966年から、港にコンテナヤードを建てられます。そこでは、大型船の商品貨物の積み下ろしが速くなります。", en = "From 1966 you can add a container yard to a port, where large ships load and unload goods cargo faster." },
	ship_5 = { ja = "路線を作るときは、停留所として、コンテナヤードと、相手の港の大型船の乗り場を選んでください。", en = "When you make the line, pick the container yard and a large-ship berth at the other port as its stops." },
}

T.test("rule hints: the texts as drafted, the rail hint four lines, the ship hint five; no banned word in them", function()
	for k, t in pairs(DRAFT) do
		T.eq(hints.TEXTS[k].ja, t.ja, k .. " ja"); T.eq(hints.TEXTS[k].en, t.en, k .. " en")
		T.eq(f.strings[hints.stringKey(k)].ja, t.ja, k .. " in F.strings")
	end
	T.eq(table.concat(hints.LIST.rail.lines, ","), "rail_1,rail_2,rail_3,rail_4")
	T.eq(#hints.popup("rail", function(_, fb) return fb.ja end, false, "ja").lines, 4)
	T.eq(table.concat(hints.LIST.ship.lines, ","), "ship_1,ship_2,ship_3,ship_4,ship_5")
	T.eq(#hints.popup("ship", function(_, fb) return fb.ja end, false, "ja").lines, 5)
	T.eq(hints.LIST.ship.enabled, nil, "the ship row is shown")
	-- the mod setting shows them
	T.eq(f.params[1].name.ja, DRAFT.setting.ja); T.eq(f.params[1].tooltip.en, DRAFT.setting_tip.en)
	for k, t in pairs(hints.TEXTS) do
		for _, w in ipairs({ "罰", "既定", "途中のセーブ", "再起動", "restart", "existing save", "バニラのまま" }) do
			T.eq(t.ja:find(w, 1, true), nil, k .. " " .. w); T.eq(t.en:find(w, 1, true), nil, k .. " " .. w)
		end
	end
end)

T.test("rule hints: the window's texts take base's sizes (its font classes, the player's setting and the UI scale); the window 560 wide", function()
	local css = windowCss()
	for sel, props in pairs(css) do
		if sel:find("aom-rule-hint", 1, true) then T.eq(props.fontSize, nil, sel) end
	end
	local c = css["Window!aom-rule-hint Window::Content"]
	T.eq(c.maxSize[1], 560); T.eq(c.minSize[1], 560)
	T.eq(css["Window!aom-rule-hint TextView!aom-rh-line"].maxSize[1], 536)
	-- base's font classes on the hint's texts
	local p = hints.popup("rail", function(_, fb) return fb.en end, false, "en")
	local root = ui.ruleHint(mockBuiltin(), p, {})
	local head = root.children[1].layout.children[2]
	T.truthy(hasClass(head, "font-scale-headline"), "the heading")
	T.truthy(hasClass(root.children[2], "font-scale-body"), "a line")
	local never, ok = hintButtons({ content = root })
	T.truthy(hasClass(never.content, "font-scale-body") and hasClass(ok.content, "font-scale-body"), "the buttons")
end)

------------------------------------------------------------------------
-- the expected speed table's between-towns column (2026-11-26: the plain
-- 140 cell cut "Expected between towns" to "Expected betwee" at the large
-- font, English)
------------------------------------------------------------------------

-- Text widths in px from the game's fonts' advance widths, as the window's
-- own count (text_width.lua: kerning left out, so a little wide)
local textWidth = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"
-- the game's regular font by language (locale/<lang>.lang.lua fontMap;
-- the CJK ones' scaling 0.9 left out, so a little wide)
local FONT_OF = { ja = "noto", ko = "noto", zh_CN = "noto", zh_TW = "noto" }
-- base's font-scale-body at the large font (gui/main/font_scaling.css.lua)
local BODY_LARGE_PX = 19

local function textPx(s, lang) return textWidth.px(s, lang, BODY_LARGE_PX) end

-- strings.json's value of a key in every language ({ lang = text })
local function stringsOf(key)
	local out, lang = {}, nil
	for line in assert(io.open(T.root .. "/strings.json")):lines() do
		local l = line:match('^\t"([%w_]+)": {')
		if l then lang = l end
		local v = line:match('^\t\t"' .. key:gsub("%p", "%%%0") .. '": "(.*)",?$')
		if v and lang then out[lang] = v:gsub('\\"', '"'):gsub("\\\\", "\\") end
	end
	return out
end

-- the lines a text takes in width px at the large font: broken at spaces
-- (after any letter in the CJK languages), as the game wraps
local function linesIn(s, lang, width)
	local lines, line = 1, ""
	local pieces = FONT_OF[lang] and lang ~= "ko" and s:gmatch("[%z\1-\127\194-\244][\128-\191]*") or s:gmatch("%S+%s*")
	for p in pieces do
		if line ~= "" and textPx((line .. p):gsub("%s+$", ""), lang) > width then lines, line = lines + 1, "" end
		if textPx(p:gsub("%s+$", ""), lang) > width then return 99 end
		line = line .. p
	end
	return lines
end

T.test("economy hints: the first one names the statistics tab as it is labelled, in every language", function()
	local named, titles = stringsOf("hummer_age_of_mobility_aom_window__s__tab_economy_hint1"), stringsOf("hummer_age_of_mobility_aom_window__s__tab_stats")
	local n = 0
	for lang, title in pairs(titles) do
		n = n + 1
		T.truthy(named[lang]:find(title, 1, true), lang .. ": " .. title)
	end
	T.eq(n, 13)
end)

T.test("statistics card: the 12 months before keep their amount whole on a line, in any language and font size", function()
	local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
	local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local prev = stringsOf("hummer_age_of_mobility_aom_window__s__stats_prev")
	local room = windowCss()["Window!aom-window TextView!aom-stat-top-note"].maxSize[1]
	local function px(s, lang) return textPx((s:gsub("%s+$", "")), lang) end
	-- as the game breaks (its ICU 61's line rules): after a space, between a
	-- sign before a "$" and the "$" (nl at the large font, 2026-12-25), after
	-- a hyphen before a letter, not between "$-" and a figure
	local function linesOf(s, lang, width)
		local out = {}
		for para in (s .. "\n"):gmatch("(.-)\n") do
			local line = ""
			para = para:gsub("\226\136\146%$", "\226\136\146\1$"):gsub("([%+%-])%$", "%1\1$"):gsub("%-(%a)", "-\1%1"):gsub(" ", " \1")
			for p in (para .. "\1"):gmatch("(.-)\1") do
				if line ~= "" and px(line .. p, lang) > width then out[#out + 1], line = line, "" end
				line = line .. p
			end
			out[#out + 1] = line
		end
		return out
	end
	local broken = {}
	for _, lang in ipairs(l10n.LANGS) do
		local before = { income = 0, cost = 0, subsidy = 0 }
		local snap = { period = { n = 12 }, options = { "all" }, card = { all = { income = 1, cost = 1, subsidy = 0, balance = 1, aom = 0, prev = before } } }
		local two, oneLine = false, true
		for _, v in ipairs({ 95.8e6, 999e6, 9.99e9, 99.9e9, 999e9, 9999e9 }) do
			for _, x in ipairs({ v, -v }) do
				before.income, before.cost, before.balance = v, v, x
				local card = statsView.model(snap, lang, function(k) return k == "stats_prev" and prev[lang] or k end).card.all
				-- the words as they are, whatever the break
				for i, m in ipairs({ stats.money(x, lang), stats.money(v, lang), stats.money(v, lang) }) do
					T.eq((card[i].sub:gsub("\n", " ")), view.fill(prev[lang], m), lang)
					T.eq(card[i].sub:find("\n", 1, true) ~= nil, card[1].sub:find("\n", 1, true) ~= nil, lang .. ": the three alike")
				end
				two = card[1].sub:find("\n", 1, true) ~= nil
				for _, font in ipairs({ 12, 15, 17 }) do
					local width = room * BODY_LARGE_PX / font
					for i = 1, 3 do
						local whole, amount = false, stats.money(i == 1 and x or v, lang)
						for _, l in ipairs(linesOf(card[i].sub, lang, width)) do
							T.truthy(px(l, lang) <= width, lang .. " " .. font .. ": " .. l)
							whole = whole or l:find(amount, 1, true) ~= nil
						end
						T.truthy(whole, lang .. " " .. font .. ": the amount in two: " .. card[i].sub)
					end
					oneLine = oneLine and px(view.fill(prev[lang], stats.money(x, lang)), lang) <= width
				end
			end
		end
		if two then
			broken[#broken + 1] = lang
			T.truthy(not oneLine, lang .. ": fits a line, no break needed")
		end
	end
	T.eq(table.concat(broken, ","), "en,it,nl,pt_BR")
end)

-- vanilla's names of the cargo an unlock can bring (industry_unlock's
-- targets), as its base.mo has them (read 2026-12-25, build 40464)
local UNLOCK_CARGO = {
	de = { "Getränke", "Konserven", "Möbel", "Bücher", "Kleidung", "Maschinen", "Werkzeuge", "Fahrzeuge" },
	en = { "Beverages", "Canned Food", "Furniture", "Books", "Clothes", "Machines", "Tools", "Vehicles" },
	es = { "Bebidas", "Comida enlatada", "Muebles", "Libros", "Ropa", "Máquinas", "Herramientas", "Vehículos" },
	fr = { "Boissons", "Conserves", "Meubles", "Livres", "Vêtements", "Machines", "Outils", "Véhicules" },
	it = { "Bevande", "Cibo in scatola", "Mobili", "Libri", "Indumenti", "Macchinari", "Strumenti", "Veicoli" },
	ja = { "飲料", "缶詰", "家具", "書籍", "衣類", "機械", "道具", "車両" },
	ko = { "음료", "통조림", "가구", "도서", "의류", "기계", "도구", "운송 수단" },
	nl = { "Drank", "Conserven", "Meubels", "Boeken", "Kleding", "Machines", "Gereedschap", "Voertuigen" },
	pl = { "Napoje", "Konserwy", "Meble", "Książki", "Ubrania", "Maszyny", "Narzędzia", "Pojazdy" },
	pt_BR = { "Bebidas", "Comida Enlatada", "Móveis", "Livros", "Roupas", "Máquinas", "Ferramentas", "Veículos" },
	ru = { "Напитки", "Консервы", "Мебель", "Книги", "Одежда", "Оборудование", "Инструменты", "Транспорт" },
	zh_CN = { "饮料", "罐装食品", "家具", "书籍", "服装", "机械", "工具", "载具" },
	zh_TW = { "飲料", "罐頭食品", "家具", "書籍", "衣物", "機械", "工具", "車輛" },
}

T.test("growth tab: the next unlock's row, its longest title and the three longest cargo names, inside the card at the large font", function()
	local css = windowCss()
	local function r(sel) return css["Window!aom-window " .. sel] end
	local perLine = require("hummer_age_of_mobility::/features/aom_window/values_ui.lua").CHIPS_UNLOCK
	T.eq(perLine, 3)
	local function sides(rule) local m = rule.margin; return m[2] + m[4] end
	local n = 0
	for lang, names in pairs(UNLOCK_CARGO) do
		n = n + 1
		local widths, chips, title = {}, 0, 0
		for i, name in ipairs(names) do
			widths[i] = r("ImageView!aom-chip-icon").size[1] + sides(r("TextView!aom-chip-name")) + textPx(name, lang) + sides(r("!aom-chip"))
		end
		T.eq(#widths, 8, lang)
		table.sort(widths, function(a, b) return a > b end)
		for i = 1, perLine do chips = chips + widths[i] end
		for _, k in ipairs({ "unlock_next_many", "unlock_soon_many", "unlock_next_one", "unlock_soon_one" }) do
			local s = stringsOf("hummer_age_of_mobility_aom_window__s__" .. k)[lang]
			T.truthy(s, lang .. " " .. k)
			title = math.max(title, textPx(s, lang))
		end
		T.truthy(chips <= r("!aom-chips").maxSize[1], string.format("%s: the cargo %.1f", lang, chips))
		local used = title + sides(r("TextView!aom-pyr-label")) + chips
		T.truthy(used <= r("!aom-val-card").maxSize[1], string.format("%s: the row %.1f", lang, used))
	end
	T.eq(n, 13, "every language")
end)

T.test("growth and economy pictures: every text fits its place at the large font, in all 13 languages", function()
	local css = windowCss()
	local P = "hummer_age_of_mobility_aom_window__s__"
	local function each(key, fn)
		local n = 0
		for lang, s in pairs(stringsOf(P .. key)) do n = n + 1; fn(lang, s) end
		T.eq(n, 13, key .. ": every language")
	end
	-- the town table: headings in two lines, values in one
	local function w(col, any)
		local rule = "Window!aom-window TextView!aom-tv-" .. col
		return (not any and css["!font-large " .. rule] or css[rule]).maxSize[1]
	end
	for _, c in ipairs(require("hummer_age_of_mobility::/features/aom_window/values_view.lua").COLUMNS) do
		each(c.head, function(lang, s)
			local n = linesIn(s, lang, w(c.key))
			T.truthy(n <= 2, lang .. ": " .. s)
			T.truthy(n <= linesIn(s, lang, w(c.key, true)), lang .. ": no more lines than at the other sizes' widths: " .. s)
		end)
	end
	-- in one line, with the 4 px the game may wrap short of (values_view.lua
	-- NAME_WRAP): its last letter stood alone in the second (e2e, 2026-12-25)
	for head, col in pairs({ col_lowest = "lowest", col_trip_speed = "speed" }) do
		T.eq(linesIn(stringsOf(P .. head).ja, "ja", w(col) - 4), 1, "ja: " .. head)
	end
	-- the medium font (font_scaling.css.lua: 17) has the common widths
	T.truthy(textWidth.px(stringsOf(P .. "col_lowest").ja, "ja", 17) <= w("lowest", true) - 4, "ja: col_lowest at the medium font")
	each("types_cell", function(lang, s) T.eq(linesIn(view.fill(s, 12, 12), lang, w("cargo")), 1, lang) end)
	each("value_index", function(lang, s) T.eq(linesIn(view.fill(s, "10.00"), lang, w("exp")), 1, lang) end)
	-- under a town of the pyramid
	local col = css["Window!aom-window !aom-pyr-col"].maxSize[1]
	each("pyramid_step", function(lang, s) T.eq(linesIn(view.fill(s, 11, 12), lang, col), 1, lang) end)
	each("pyramid_short", function(lang, s) T.eq(linesIn(view.fill(s, 12), lang, col), 1, lang) end)
	each("pyramid_done", function(lang, s) T.eq(linesIn(s, lang, col), 1, lang) end)
	-- the legends in one row of the card: each part's text, its mark and
	-- its margins
	local inner = css["Window!aom-window Chart!aom-ix-chart"].maxSize[1]
	local sums = {}
	local function add(key, more, ...)
		local args = { ... }
		each(key, function(lang, s) sums[lang] = (sums[lang] or 0) + textPx(view.fill(s, (unpack or table.unpack)(args)), lang) + more end)
	end
	add("index_now", 31, 2050); add("stats_wage", 62); add("stats_price", 62)
	for lang, px in pairs(sums) do T.truthy(px + 2 * textPx("  ×1,234.56", lang) <= inner, lang .. ": the graph's legend " .. px) end
	sums = {}
	for _, k in ipairs({ "legend_now", "legend_short", "legend_above" }) do add(k, 38) end
	for lang, px in pairs(sums) do T.truthy(px <= inner, lang .. ": the pyramid's legend " .. px) end
end)

T.test("travel times: every heading and value fits its column at the large font, in all 13 languages", function()
	local css = windowCss()
	local P = "hummer_age_of_mobility_aom_window__s__"
	local values = require "hummer_age_of_mobility::/features/aom_window/values_view.lua"
	local function rule(s) return css["Window!aom-window " .. s] end
	for _, c in ipairs(values.TRIP_COLUMNS) do
		local place = rule("TextView!aom-tt-" .. (c.part and "label-" or "") .. c.key).maxSize[1]
		local all, n = stringsOf(P .. c.head), 0
		for lang, s in pairs(all) do
			n = n + 1
			T.truthy(linesIn(s, lang, place) <= 2, lang .. ": " .. s)
		end
		T.eq(n, 13, c.head)
		-- in Japanese one line. 4: the game may wrap a line that much short
		-- (values_view.lua NAME_WRAP)
		T.eq(linesIn(all.ja, "ja", place - 4), 1, "ja: " .. c.head)
		if not c.part and c.key ~= "town" and c.key ~= "bar" then T.truthy(place >= textPx("188%", "de")) end
	end
	local n = 0
	for lang, s in pairs(stringsOf(P .. "trip_at_least")) do
		n = n + 1
		-- 3.3: the most the game was seen to wrap short of (window.css.lua VAL)
		T.eq(linesIn(view.fill(s, "132.6"), lang, rule("TextView!aom-tt-total").maxSize[1] - 3.3), 1, lang .. ": " .. s)
	end
	T.eq(n, 13)
	-- the languages' own words, not the English in their place
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local keys = { "trips_heading", "trip_at_least" }
	for _, c in ipairs(values.TRIP_COLUMNS) do keys[#keys + 1] = c.head end
	for _, lang in ipairs(l10n.LANGS) do
		if not l10n.SOURCE[lang] then
			for _, k in ipairs(keys) do T.truthy(l10n.lookup(lang, P .. k, tabs.UI[k].en), lang .. ": " .. k) end
		end
	end
end)

-- the column classes of a rendered table: the width class of each cell of
-- its first row (the header), the one of window.css.lua's that sets a size
local function columnClasses(tree, css)
	local cols = {}
	local hd = nil
	eachWidget(tree, function(w)
		if hd == nil and w.w == "BoxLayout" and w.children and w.children[1] and hasClass(w.children[1], "aom-cell-header") then hd = w end
	end)
	for _, c in ipairs(hd and hd.children or {}) do
		local found = "?"
		for _, cls in ipairs(classesOf(c)) do
			local r = css["Window!aom-window TextView!" .. cls]
			if r and r.maxSize then found = cls end
		end
		cols[#cols + 1] = found
	end
	return cols
end

local function renderTable(blk)
	local copy = {}
	for k, v in pairs(blk) do copy[k] = v end
	copy.fold, copy.under = nil, nil
	return ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "t", blocks = { copy } }, {}, {})
end

T.test("expected table: the between-towns heading fits its column at the large font in all 13 languages", function()
	local css = windowCss()
	local all = stringsOf("hummer_age_of_mobility_aom_window__s__col_expected_out")
	local n, widest, widestLang = 0, 0, nil
	for lang, s in pairs(all) do
		n = n + 1
		local px = textPx(s, lang)
		if px > widest then widest, widestLang = px, lang end
	end
	T.eq(n, 13, "13 languages in strings.json")
	-- the measure itself: the cut heading was wider than the 140 cell
	T.truthy(textPx("Expected between towns", "en") > 140)
	T.truthy(math.abs(textPx("Expected betwee", "en") - 145) < 1, "Lato 19 px, as the game's cut showed")
	for _, lang in ipairs({ "ja", "en" }) do
		local t = expectedTab({ year = 1985, lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end })
		T.eq(table.concat(t.weights, ","), "1,4", lang)
		local cols = columnClasses(renderTable(t), css)
		T.eq(table.concat(cols, ","), "aom-w1of5,aom-w4of5", lang)
		local right = css["Window!aom-window TextView!" .. cols[2]]
		T.truthy(right.maxSize[1] >= widest, string.format("%s: %d >= %.1f (%s)", lang, right.maxSize[1], widest, tostring(widestLang)))
		T.eq(right.textAutoWrap, true, "a longer translation wraps, it is not cut")
		-- the year column keeps about the plain first cell's 200
		local left = css["Window!aom-window TextView!" .. cols[1]]
		T.truthy(math.abs(left.maxSize[1] - css["Window!aom-window TextView!aom-cell-first"].maxSize[1]) <= 4)
		T.truthy(left.maxSize[1] >= textPx("→ 2030s", "en") and left.maxSize[1] >= textPx("     2030年代", "ja"), "the decades fit")
	end
end)

T.test("express table: every heading fits its column at the large font in all 13 languages", function()
	local css = windowCss()
	local keys = { "col_year", "col_express_kmh", "col_limited_kmh", "col_limited_rate", "express_row_last" }
	local widest, what = 0, nil
	for _, k in ipairs(keys) do
		local all = stringsOf("hummer_age_of_mobility_aom_window__s__" .. k)
		local n = 0
		for lang, s in pairs(all) do
			n = n + 1
			local px = textPx(s:gsub("{1}", "1980"), lang)
			if k == "express_row_last" then px = px + textPx(view.NOW_MARK, lang) end
			if px > widest then widest, what = px, k .. "/" .. lang end
		end
		T.eq(n, 13, k .. ": 13 languages in strings.json")
	end
	-- the measure itself: the plain 140 cell was too narrow for it
	T.truthy(textPx("Limited express rate", "en") > 140)
	T.truthy(math.abs(textPx("é", "fr") - textPx("e", "fr")) < 0.01 and textPx("ш", "ru") < textPx("W", "ru"), "letters outside ASCII as they are")
	T.eq(textPx("中", "zh_CN"), BODY_LARGE_PX, "a CJK character: a full em")
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end, year = 1953, era = { region = "europe", setting = "auto", recordedYear = 1900 },
			inflation = priceM.rates(3), models = { speed = psxModel, exposure = exposureM, express = expressModel } }))
		local tab, t = tabByKey(snap, "speed"), nil
		for i, b in ipairs(tab.blocks) do
			if b.kind == "sub" and b.text == tabs.UI.express_table_heading[lang] then t = tab.blocks[i + 1] end
		end
		T.truthy(t, lang .. ": the table")
		T.eq(table.concat(t.weights, ","), "1,1,1,1", lang)
		local cols = columnClasses(renderTable(t), css)
		T.eq(table.concat(cols, ","), "aom-w1of4,aom-w1of4,aom-w1of4,aom-w1of4", lang)
		local cell = css["Window!aom-window TextView!aom-w1of4"]
		T.truthy(cell.maxSize[1] >= widest, string.format("%s: %d >= %.1f (%s)", lang, cell.maxSize[1], widest, tostring(what)))
		T.eq(cell.textAutoWrap, true, "a longer translation wraps, it is not cut")
	end
end)

T.test("expected table: the other tables keep their column widths", function()
	local css = windowCss()
	-- the plain cells
	T.eq(css["Window!aom-window TextView!aom-cell-first"].maxSize[1], 200)
	T.eq(css["Window!aom-window TextView!aom-cell"].maxSize[1], 140)
	-- every table of every tab with every feature on, but the expected one:
	-- the column classes as before this change (this change)
	local want = {
		["era:What"] = "aom-wcell-third,aom-wcell-twothirds",
		["era:変わるもの"] = "aom-wcell-third,aom-wcell-twothirds",
	}
	local seen = {}
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ year = 1985, lang = lang, isOn = function() return true end,
			tr = function(id, key, fb) return tr(id, key, fb, lang) end, models = { speed = psxModel },
			towns = { { id = 1, name = "A", level = 12, demands = 4, ratings = { noise = 0.3, pollution = 0.5 } } } }))
		for _, tab in ipairs(snap.tabs) do
			for _, blk in ipairs(tab.blocks or {}) do
				if blk.kind == "table" and blk.fold ~= "expected" then
					local key = tab.key .. ":" .. tostring(blk.header and blk.header[1])
					seen[key] = table.concat(columnClasses(renderTable(blk), css), ",")
				end
			end
		end
	end
	local keys = {}
	for k in pairs(seen) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do
		T.truthy(want[k] ~= nil, "a table the test does not know: " .. k .. " = " .. seen[k])
		T.eq(seen[k], want[k], k)
	end
	for k in pairs(want) do T.truthy(seen[k] ~= nil, "missing: " .. k) end
end)

-- U9 (D-20261215-07): vehicle ageing's rows take their numbers from
-- vehicle_aging's model.rates, the fixed values (its settings are gone)
T.test("U9: economy tab: vehicle ageing's numbers are model.rates'", function()
	local agingModel = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
	local function rowsWith(lang)
		lang = lang or "ja"
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end }))
		local rows = ruleRows(tabByKey(snap, "economy"), "vehicle_aging")
		return rows[1].res, rows[2].res
	end
	local cost, emis = rowsWith()
	T.eq(cost, "1年ごとに、元の運行費の3%ずつ増えます（10年で1.3倍、20年で1.6倍）。上限はありません。買い替えると元に戻ります")
	T.eq(emis, "公害は10年で2倍、騒音は5年で1.25倍まで増え、そこで止まります")
	cost, emis = rowsWith("en")
	T.eq(cost, "Goes up by 3% of the base running cost each year (x1.3 after 10 years, x1.6 after 20), with no limit. Replacing the vehicle resets it")
	T.eq(emis, "Pollution grows to x2 over 10 years and noise to x1.25 over 5 years, and both stay there")
	-- other values in the table: the numbers follow
	local saved = {}
	for k, v in pairs(agingModel.RATES) do saved[k] = v end
	agingModel.RATES.costPerYear, agingModel.RATES.pollutionMax, agingModel.RATES.pollutionYears = 0.15, 2.5, 12
	agingModel.RATES.noiseMax, agingModel.RATES.noiseYears = 1.5, 4
	local ok, err = pcall(function()
		cost, emis = rowsWith()
		T.eq(cost, "1年ごとに、元の運行費の15%ずつ増えます（10年で2.5倍、20年で4倍）。上限はありません。買い替えると元に戻ります")
		T.eq(emis, "公害は12年で2.5倍、騒音は4年で1.5倍まで増え、そこで止まります")
		-- and through aom_window's own snapshot
		game(1990, { T.feature("vehicle_aging") })
		local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
		local rows = ruleRows(tabByKey(snap, "economy"), "vehicle_aging")
		T.eq(rows[1].res, "1年ごとに、元の運行費の15%ずつ増えます（10年で2.5倍、20年で4倍）。上限はありません。買い替えると元に戻ります")
	end)
	for k, v in pairs(saved) do agingModel.RATES[k] = v end
	T.truthy(ok, err)
	-- the rows name no setting
	for _, r in ipairs(tabs.rowsOf("vehicle_aging").rows) do
		T.eq(r.option and r.option[1] == "vehicle_aging" or false, false)
	end
end)

-- D-20261216-21: the loan offers' row takes its percent from loans.lua's
-- INCOME_SHARE, so a change made in test play shows in the window
T.test("economy tab: the bank loans' row says INCOME_SHARE in percent", function()
	local loans = require "hummer_age_of_mobility::/features/price_index/loans.lua"
	local LOANS = "オファーの額は、物価指数に合わせて上がります。収入の多い会社ではさらに上がり、4種類（$〜$$$$）を1つずつ借りると、合計が直近12か月の運賃と貨物の収入のおよそ%d%%になります"
	local function loanRow(lang)
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end }))
		for _, r in ipairs(ruleRows(tabByKey(snap, "economy"), "price_index")) do
			if r.cond == "銀行の融資" or r.cond == "Bank loans" then return r.res end
		end
	end
	T.eq(loanRow("ja"), LOANS:format(50))
	T.eq(loanRow("en"), "The offers rise with the price index. For a company with a large income they rise further: one of each of the four kinds ($ to $$$$) adds up to about 50% of the last 12 months' fare and freight income")
	local saved = loans.INCOME_SHARE
	loans.INCOME_SHARE = 0.4
	local ok, ja = pcall(loanRow, "ja")
	loans.INCOME_SHARE = saved
	T.truthy(ok, ja)
	T.eq(ja, LOANS:format(40))
end)

T.test("test view: from = \"pyramid\" / \"towns\" starts the growth tab at that section; an unknown key keeps it whole", function()
	local unlockRules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
	local towns = { { id = 1, name = "A", level = 4 }, { id = 2, name = "B", level = 3 } }
	local function page(slice, from)
		return texts_of(pageOf(allSnap({ unlock = slice, unlockRules = unlockRules, towns = towns }), { tab = "growth", from = from }))
	end
	local whole = page({ height = 0, done = 4 }, nil)
	T.eq(whole[1], tabs.UI.unlock_heading.ja, "the section stands first on the whole page (D-20261225-04)")
	T.eq(page({ height = 0, done = 4 }, "pyramid")[1], tabs.UI.unlock_heading.ja)
	T.eq(page({ height = 6, done = 6 }, "pyramid")[1], tabs.UI.unlock_heading.ja)
	local below = page({ height = 6, done = 6 }, "towns")
	T.eq(below[1], tabs.UI.towns_heading.ja)
	T.truthy(#below < #whole)
	T.eq(#page({ height = 0, done = 4 }, "no_such_key"), #whole)
end)

-- D-20261201-12: the thresholds come from a table by decade, so what the
-- player reads of the express fare names no car speed, factor or floor
-- (aom-text, express_threshold_table_texts_20261201.md)
T.test("express texts: no car, factor or floor left where the player reads the express fare (D-20261201-12)", function()
	local ef = T.feature("express_fare")
	local bgs = require "hummer_age_of_mobility::/features/aom_window/backgrounds.lua"
	local list = {
		{ "F.description", ef.description },
		{ "line_basis", ef.strings.line_basis },
		{ "line_basis_super", ef.strings.line_basis_super },
		{ "rail_2", hints.TEXTS.rail_2 },
		{ "rail_3", hints.TEXTS.rail_3 },
		{ "E-B6", bgs.TEXTS["E-B6"] },
	}
	local modes
	for _, p in ipairs(ef.params) do if p.key == "modes" then modes = p end end
	T.truthy(modes, "the modes setting")
	list[#list + 1] = { "modes tooltip", modes.tooltip }
	-- the public texts too: the mod list's line and the cultural region
	-- paragraph (tools/generate.lua M.META), and docs/modio_description.md's
	-- express rows and cultural region paragraph
	local G = dofile(T.root .. "/tools/generate.lua")
	list[#list + 1] = { "META express_fare", G.META.features.express_fare }
	local function para(lang, word)
		for _, x in ipairs(G.META[lang].pillars) do
			if type(x) == "string" and x:find(word, 1, true) then return x end
		end
	end
	local jaRegion, enRegion = para("ja", "文化圏と時代紹介："), para("en", "Cultural regions and era introductions:")
	T.truthy(jaRegion and enRegion, "the cultural region paragraphs")
	list[#list + 1] = { "META cultural region", { ja = jaRegion, en = enRegion } }
	local fh = assert(io.open(T.root .. "/docs/modio_description.md", "r"))
	local md = fh:read("*a"); fh:close()
	local mdJa, mdEn = {}, {}
	for line in md:gmatch("[^\n]+") do
		if line:find("^| 特急料金") or line:find("^%- %*%*文化圏と時代紹介") then mdJa[#mdJa + 1] = line end
		if line:find("^| Express fares") or line:find("^%- %*%*Cultural regions and era introductions") then mdEn[#mdEn + 1] = line end
	end
	T.eq(#mdJa, 2, "modio ja lines"); T.eq(#mdEn, 2, "modio en lines")
	list[#list + 1] = { "modio_description", { ja = table.concat(mdJa, "\n"), en = table.concat(mdEn, "\n") } }
	-- the speed tab's express fare rows (the group with the table)
	local rows = 0
	for _, tab in ipairs(tabs.TABS) do
		if tab.key == "speed" then
			for _, g in ipairs(tab.groups) do
				if g.table == "express" then
					for i, r in ipairs(g.rows) do
						list[#list + 1] = { "speed row " .. i .. " cond", r.cond }
						list[#list + 1] = { "speed row " .. i .. " res", r.res }
						rows = rows + 1
					end
				end
			end
		end
	end
	T.truthy(rows >= 5, "the express rows found")
	for _, e in ipairs(list) do
		local name, t = e[1], e[2]
		T.truthy(type(t) == "table" and type(t.ja) == "string" and type(t.en) == "string", name)
		for _, w in ipairs({ "自家用車", "係数", "下限", "0.8倍" }) do
			T.eq(t.ja:find(w, 1, true), nil, name .. " ja " .. w)
		end
		local en = t.en:lower()
		for _, w in ipairs({ "%f[%a]cars?%f[%A]", "factor", "coefficient", "floor", "0%.8 of" }) do
			T.eq(en:find(w), nil, name .. " en " .. w)
		end
	end
	-- the texts as aom-text drafted them, where they point the player on
	T.eq(ef.strings.line_basis.ja, "基準は年代ごとに決まります（AoM ウィンドウの「期待速度と速達性」の表）。")
	T.eq(hints.TEXTS.rail_3.en, "The limited express threshold rises with the era; when a line falls short, cut its stops or move it to faster new trains.")
end)

------------------------------------------------------------------------
-- the statistics tab (D-20261215-11, stage 3): the 1240 window, the tab's
-- wiring (the reader told, the figures drawn, the test events)
------------------------------------------------------------------------

T.test("U8 window 1240: the scroll area the full width, the other tabs' page, text, tables and banner as in the 1100 window", function()
	local rules = windowCss()
	for _, f in ipairs({ "", "!font-small ", "!font-medium ", "!font-large " }) do
		local c = rules[f .. "Window!aom-window Window::Content"]
		T.eq(c.size[1], 1240); T.eq(c.minSize[1], 1240); T.eq(c.maxSize[1], 1240)
		local pad = c.padding
		local box = rules[f .. "Window!aom-window !aom-page-box"]
		-- the page box and the scroll area take the window's width: the
		-- scroll bar at its right edge
		T.eq(box.size[1] + pad[2] + pad[4], 1240, f .. ": the page box the window's width")
		for _, s in ipairs({ "aom-scroll", "aom-scroll-tall" }) do
			local r = rules[f .. "Window!aom-window ScrollArea!" .. s]
			T.eq(r.size[1] + 2 * 8, box.size[1], f .. s .. ": the scroll area the page box's width")
		end
	end
	local scroll = rules["Window!aom-window ScrollArea!aom-scroll"].size[1]
	T.eq(scroll, 1240 - 2 * 8 - 2 * 8)
	-- the other tabs' page: the 1100 window's scroll area (1068) less the
	-- 8 scroll bar, left; the statistics page the scroll area's less it
	local page, wide = rules["Window!aom-window !aom-page"], rules["Window!aom-window !aom-page-wide"]
	T.eq(page.minSize[1], 1100 - 32 - 8); T.eq(page.maxSize[1], page.minSize[1])
	T.eq(page.gravity[1], 0, "left, the right side empty")
	T.eq(wide.maxSize[1], scroll - 8); T.eq(wide.minSize[1], wide.maxSize[1])
	T.eq(table.concat(wide.padding, ","), table.concat(page.padding, ","))
	-- the text width and what follows it: the 1100 window's values
	T.eq(rules["Window!aom-window TextView!aom-text"].size[1], 1036)
	T.eq(rules["Window!aom-window TextView!aom-why"].size[1], 860)
	T.eq(rules["Window!aom-window !aom-stripe-odd"].maxSize[1], 1036)
	local banner = rules["Window!aom-window ImageView!aom-banner"]
	T.eq(banner.maxSize[1], 1036); T.eq(banner.maxSize[2], 200)
	T.eq(rules["Window!aom-window !aom-footer"].maxSize[1], 1100 - 32, "the welcome's footer under the old column")
end)

T.test("U8 the statistics tab's cards: the card on top the page's width, two halves (688 and 480 with the subsidies), every row's cells filling its card, in each language and font size", function()
	local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local rules = windowCss()
	local wide = rules["Window!aom-window !aom-page-wide"]
	local inner = wide.maxSize[1] - wide.padding[2] - wide.padding[4]
	local function w(cls, font) return rules[(font or "") .. "Window!aom-window " .. cls] end
	local top = w("!aom-stat-top").maxSize[1]
	T.truthy(top <= inner)
	local function pair(a, b, wa, wb)
		local l, r = w("!aom-stat-col-" .. a), w("!aom-stat-col-" .. b)
		T.eq(l.maxSize[1], wa); T.eq(l.minSize[1], wa); T.eq(r.maxSize[1], wb); T.eq(r.minSize[1], wb)
		T.eq(l.maxSize[1] + l.margin[2] + r.maxSize[1] + r.margin[2], top, "as wide as the card on top")
		for _, c in ipairs({ a, b }) do T.truthy(w("TextView!aom-stat-heading-" .. c).maxSize[1] < w("!aom-stat-col-" .. c).maxSize[1]) end
	end
	pair("l", "r", 584, 584)
	pair("wide", "narrow", 688, 480)
	-- a row's inside: the card's 1 frame, the row's padding
	local function rowInner(cw) return cw - 2 - 2 * w("!aom-stat-odd").padding[2] end
	local function outer(r, what)
		T.truthy(r, what)
		local m = r.margin or { 0, 0, 0, 0 }
		return (r.maxSize or r.size)[1] + m[2] + m[4]
	end
	local function cellW(cls, font) return outer(w("TextView!" .. cls, font) or w("!" .. cls, font) or w("ProgressBar!" .. cls, font), cls) end
	local function sum(list) local s = 0; for _, c in ipairs(list) do s = s + cellW(c) end; return s end
	-- the card on top: four figures and the filter, the lines between them
	local cell, filter = w("!aom-stat-top-cell"), w("!aom-stat-filter-cell")
	-- (the game adds a padding outside minSize / maxSize: the filter ran 96
	-- out of the card while this counted it inside, 2026-12-25)
	T.eq(cell.minSize[1], cell.maxSize[1])
	local used = 4 * (cell.maxSize[1] + cell.padding[2] + cell.padding[4] + w("!aom-stat-top-line").maxSize[1])
		+ w("ComboBox!aom-stat-filter").maxSize[1] + filter.padding[2] + filter.padding[4]
	T.truthy(used <= top - 2 and used > top - 2 - 4, "the card filled: " .. used)
	T.eq(w("ComboBox!aom-stat-filter").maxSize[1], 210)
	T.eq(w("TextView!aom-stat-top-note").maxSize[1], cell.maxSize[1])
	T.eq(w("TextView!aom-stat-top-value").maxSize[1], cell.maxSize[1])
	T.eq(w("TextView!aom-stat-top-tagged").maxSize[1] + 44, cell.maxSize[1], "beside the AoM tag")
	-- table 1: the name's longest word (139), amounts 106, the balance 110,
	-- the bars the rest; the same with the subsidies in the wide column
	for col, amounts in pairs({ l = 2, wide = 3 }) do
		local at = "!aom-stat-col-" .. col .. " "
		local bars, key = w(at .. "!aom-stat-t1-bars"), w(at .. "!aom-stat-key")
		T.truthy(bars.maxSize[1] >= 60, col .. " bars " .. bars.maxSize[1])
		T.eq(cellW("aom-stat-t1-name") + outer(bars) + amounts * cellW("aom-stat-t1-num") + cellW("aom-stat-t1-signed"),
			rowInner(w("!aom-stat-col-" .. col).maxSize[1]), "table 1's row, " .. col)
		T.eq(outer(key), cellW("aom-stat-t1-name") + outer(bars), "the legend over the name and the bars")
		for _, b in ipairs({ "income", "cost" }) do
			local bar = w(at .. "ProgressBar!aom-stat-bar-" .. b)
			T.eq(bar.size[1], bars.maxSize[1]); T.eq(bar.size[2], 6)
			T.eq(bar.backgroundColor1[4], 0, "no ground")
			-- the income in the accent colour, the cost grey, the legend the same
			local want = b == "income" and { 0.541, 0.725, 0.945 } or { 0xb3 / 255, 0xb3 / 255, 0xb3 / 255 }
			for i = 1, 3 do T.near(bar.color[i], want[i], 1e-6, b); T.near(w("!aom-stat-swatch-" .. b).backgroundColor[i], want[i], 1e-6, b .. ": the legend") end
		end
	end
	T.eq(w("TextView!aom-stat-t1-name").maxSize[1], 139)
	-- table 2, the name the rest, its label and note beside the tag
	for col, n in pairs({ r = "", narrow = "-narrow" }) do
		T.eq(sum({ "aom-stat-t2-name" .. n, "aom-stat-bar" .. n, "aom-stat-num", "aom-stat-share" }), rowInner(w("!aom-stat-col-" .. col).maxSize[1]), "table 2's row" .. n)
		for _, c in ipairs({ "label", "note" }) do
			T.eq(w("TextView!aom-stat-t2-" .. c .. n).maxSize[1] + 40 + w("!aom-stat-badge").margin[2], w("!aom-stat-t2-name" .. n).maxSize[1])
		end
		T.truthy(w("TextView!aom-stat-t2-label" .. n).maxSize[1] >= 164, "the longest word (Dutch, large font)")
	end
	T.eq(w("!aom-stat-badge-space").size[1], 40)
	-- table 3: a set of widths for every language the game has, at every
	-- font size and without a font class (the large font's)
	for _, lang in ipairs(l10n.LANGS) do
		local size = statsView.lineSize(lang)
		local function row(font)
			local s = cellW("aom-stat-t3-mode") + cellW("aom-stat-t3-btn")
			for _, c in ipairs({ "name", "veh", "num", "num", "signed" }) do s = s + cellW("aom-stat-t3-" .. c .. "-" .. size, font) end
			return s
		end
		for _, font in ipairs({ "", "!font-small ", "!font-medium ", "!font-large " }) do
			T.eq(row(font), rowInner(584), lang .. " " .. font)
			T.truthy(w("TextView!aom-stat-t3-name-" .. size, font).textAutoWrap)
			-- the vehicles apart from the income: "1" and "8,593" read as one
			-- number (2026-12-25)
			T.eq(w("TextView!aom-stat-t3-veh-" .. size, font).margin[2], 12, lang .. " " .. font .. "after the vehicles")
			for _, c in ipairs({ "name", "num", "signed" }) do T.eq(w("TextView!aom-stat-t3-" .. c .. "-" .. size, font).margin[2], 4, c) end
			T.truthy(w("TextView!aom-stat-t3-name-" .. size, font).maxSize[1] >= 70, lang .. " " .. font .. "name")
		end
		T.eq(w("TextView!aom-stat-t3-name-" .. size).maxSize[1], w("TextView!aom-stat-t3-name-" .. size, "!font-large ").maxSize[1])
	end
	-- the number columns hold their header and an amount up to 999 billion,
	-- with its sign, at every font size, in every language (text_fit's
	-- measure, Chinese and Korean at the size they are drawn at); the
	-- vehicles' four digits (not in the CJK languages: three), the card's
	-- amount at its largest font (title-1, 34 at the large one)
	do
		local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
		local head = {}
		for _, k in ipairs({ "vehicles", "income", "expenses", "balance" }) do head[k] = stringsOf("hummer_age_of_mobility_aom_window__s__stats_col_" .. k) end
		for _, lang in ipairs(l10n.LANGS) do
			-- (the narrow space is not in the table here)
			local function px(s, size)
				return textWidth.px((s:gsub("\226\128\175", "\194\160")), lang, textWidth.drawnSize(size, lang))
			end
			for font, size in pairs({ ["!font-small "] = 14, ["!font-medium "] = 17, ["!font-large "] = 19 }) do
				local function fits(sel, s)
					local have = w("TextView!aom-stat-" .. sel, font) or w("TextView!aom-stat-" .. sel)
					T.truthy(have.maxSize[1] >= px(s, size), string.format("%s %s%s: %d for %.1f (%s)", lang, font, sel, have.maxSize[1], px(s, size), s))
				end
				local t3 = "-" .. statsView.lineSize(lang)
				fits("t3-veh" .. t3, head.vehicles[lang]); fits("t3-veh" .. t3, FONT_OF[lang] and "999" or "9999")
				fits("t3-num" .. t3, head.income[lang]); fits("t3-num" .. t3, head.expenses[lang]); fits("t3-signed" .. t3, head.balance[lang])
				for _, v in ipairs({ 999e9, 99.9e9, 9.99e9, 999e6, 99.9e6, 9.99e6, 999e3, 99.9e3, 9.99e3, 999 }) do
					local plain, signed = stats.money(v, lang), stats.money(-v, lang)
					fits("t3-num" .. t3, plain); fits("t3-signed" .. t3, signed)
					fits("t1-num", plain); fits("t1-signed", signed); fits("num", signed)
				end
				fits("share", require("hummer_age_of_mobility::/core/number.lua").percent(100, lang))
			end
			T.truthy(w("TextView!aom-stat-top-value").maxSize[1] >= px(stats.money(-99.9e9, lang), 34), lang .. ": the card")
		end
	end
	T.eq(w("ImageView!aom-stat-t3-icon").size[1], 24)
	T.truthy(w("TextView!aom-stat-msg").maxSize[1] <= rowInner(480))
	-- base's Positive / Negative for the balances
	T.truthy(w("TextView!aom-stat-pos").color[3] > w("TextView!aom-stat-pos").color[1], "positive: blue")
	T.truthy(w("TextView!aom-stat-neg").color[1] > w("TextView!aom-stat-neg").color[3], "negative: red")
	-- no icon size: the line manager icon at its own
	T.eq(w("ImageView!aom-stat-open-icon"), nil)
	T.truthy(w("Button!aom-stat-open"))
	T.eq(w("Button!aom-stat-open").size, nil)
end)

T.test("U8 tabs: the statistics tab after economy, one more than before; the other tabs' content unchanged; ja / en titles", function()
	local all = view.snapshot(input({ isOn = function() return true end }))
	local keys = {}
	for _, t in ipairs(all.tabs) do keys[#keys + 1] = t.key end
	T.eq(table.concat(keys, ","), "intro,speed,pollution,growth,economy,stats,era")
	local st = tabByKey(all, "stats")
	T.eq(st.title, "統計")
	T.eq(st.blocks, nil, "no blocks: its tables only")
	T.eq(st.pages, nil)
	T.truthy(type(st.stats) == "table" and st.stats.t3.all.status == "pending", "no figures yet: calculating")
	-- the other tabs: the same tables as without the statistics tab
	local without = view.snapshot(input({ isOn = function(id) return id ~= "aom_window" and true or nil end }))
	T.eq(tabByKey(without, "stats"), nil, "no window, no tab")
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	T.eq(tabByKey(en, "stats").title, "Statistics")
	T.eq(tabByKey(en, "stats").stats.t1.title, "Balance by mode")
	-- the tab's string for its indicator
	T.eq(f.strings.tab_stats.ja, "統計"); T.eq(f.strings.tab_stats.en, "Statistics")
	-- the tooltips
	local m = tabByKey(all, "stats").stats
	T.eq(m.openTip, "路線ウィンドウを開く")
	T.eq(tabByKey(en, "stats").stats.openTip, "Open Line Window")
end)

-- the statistics figures of a small game (stats.build): ROAD and RAIL
-- earn, two lines
local function statsSample()
	local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
	local function c(v) local t = {}; for i = 1, 12 do t[i] = v end; t[13] = 0; return t end
	return stats.build({ fin = { columns = 13, by = { ROAD = { income = c(100), vehicle = c(-30) }, RAIL = { income = c(200), vehicle = c(-50) } } },
		nowCol = 20, lines = { { id = 301, name = "Bus 1", carrier = "ROAD", vehicles = 1, all = 50 },
			{ id = 302, name = "Rail A", carrier = "RAIL", vehicles = 1, all = 90 } }, price = 1, wage = 1, crewYear = 0 })
end

-- the growth and economy tabs through the window itself: what goes to the
-- game's own widgets, the graph's kept tree, the towns' fold, the readout
T.test("values wiring: one mouse transparent chart kept while the same, base's rating bar with its arguments, the towns' fold, the readout", function()
	local readout = require "hummer_age_of_mobility::/features/aom_window/values_readout.lua"
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local w = game(2015, { T.feature("price_index"), T.feature("industry_unlock"), T.feature("prosperity_xp") })
	local realRates, realRows, realVec, realSystem = P.currentRates, live.rows, api.type.Vec4f, api.engine.system
	P.currentRates = function() return P.rates(4) end
	api.type.Vec4f = { new = function(r, g, b, a) return { r, g, b, a } end }
	local towns = {}
	for i = 1, 12 do towns[i] = { id = i, name = string.format("Town%02d", i), level = 3, ratings = { noise = 0.05 * i } } end
	live.rows = function() return towns end
	local bars = {}
	w.modules["/game_mechanics/towns/town_react_util.tl"] = { RatingBar = function(p) bars[#bars + 1] = p; return { w = "R::RatingBar" } end }
	local t = w.ui()
	local ok, err = pcall(function()
		t.reset()
		w.tick()
		w.state.data.f.industry_unlock = { height = 5, done = 4, month = 3, next = { h = 6, ids = {}, soon = false } }
		w.state.data.f.prosperity_xp = { towns = { ["1"] = { have = 1, need = 9, mult = 1 } } }
		readout.setShown(nil, nil)
		T.eq(readout.readout({ source = false }).shown, nil, "the window not opened yet")
		local function render()
			bars = {}
			w.R.render("AoM_Window", {})
			for _, fn in ipairs(w.R.mounts) do fn() end
			local win = w.R.render("AoM_Window", {})
			w.R.oldChildren = {}
			eachWidget(win, function(x) if x.meta and x.meta.localKey then w.R.oldChildren[x.meta.localKey] = x end end)
			return win
		end
		local function charts(win)
			local out = {}
			eachWidget(win, function(x) if x.w == "Chart" then out[#out + 1] = x end end)
			return out
		end
		-- the graph
		t.open("economy")
		local first = charts(render())
		T.eq(#first, 1, "one chart")
		T.eq(first[1].meta.mouseTransparent, true)
		T.eq(#first[1].series, 5)
		T.eq(charts(render())[1], first[1], "the same values: the tree kept")
		w.year = 2016
		local later = charts(render())
		T.eq(#later, 1)
		T.truthy(later[1] ~= first[1], "a new year: drawn anew")
		T.eq(later[1].series[5].xValues[1], 2016)
		-- the towns
		t.open("growth")
		local win = render()
		T.truthy(#bars >= 10 and #bars % 10 == 0, "ten bars a render: " .. #bars)
		T.eq(bars[1].numFractions, 5); T.eq(bars[1].hideText, true); T.eq(bars[1].showIcon, false)
		T.eq(bars[1].barTooltip, "騒音 5%"); T.near(bars[1].value, 0.5 / 6, 1e-9)
		T.truthy(hasText(win, "Town10")); T.eq(hasText(win, "Town11"), false)
		-- a town's name under the pyramid breaks by the player's text size;
		-- a size that cannot be read is the large one
		local pyramidName, util = nil, api.util
		towns[1].name = "Moretonhampstead"
		for _, c in ipairs({ { function() return 0 end }, { function() return 2 end, nil, true }, { nil, 0 }, { nil, 2, true },
			{ function() error("no such call") end, 1, true }, { nil, nil, true } }) do
			api.util = setmetatable({ getFontScaleClass = c[1] or false, getAppConfig = function() return { fontScaleClass = c[2] } end }, { __index = util })
			local okFont, errFont = pcall(function()
				eachWidget(render(), function(x) if x.meta and x.meta.tooltip == "Moretonhampstead" then pyramidName = x.text end end)
			end)
			api.util = util
			if not okFont then error(errFont, 0) end
			T.eq(pyramidName, c[3] and "Moretonh-\nampstead" or "Moretonhampstead")
		end
		towns[1].name = "Town01"
		win = render()
		-- the fold
		local function more()
			local b
			eachWidget(win, function(x) if x.w == "Button" and (hasText(x, "ほか 2 町") or hasText(x, tabs.UI.show_less.ja)) then b = b or x end end)
			return b
		end
		T.truthy(more(), "the button")
		more().onClick()
		T.eq(t.state().sel.open.towns, true)
		win = render()
		T.truthy(hasText(win, "Town11") and hasText(win, "Town12"))
		more().onClick()
		win = render()
		T.eq(hasText(win, "Town11"), false, "folded again")
		-- the readout: what the GUI script handed the window, and its source
		w.state.data.core = w.state.data.core or {}
		api.engine.system = { gameScriptSystem = { getEntityForGameScript = function(name) T.eq(name, readout.AOM_GS); return 900 end } }
		w.add(900, "GAME_SCRIPT", { state = w.state.data })
		local r = readout.readout()
		T.eq(r.why, nil)
		T.eq(r.shown.index.year, 2016); T.eq(r.shown.unlock.height, 6)
		T.eq(#r.shown.towns.rows, 12); T.eq(r.shown.towns.rows[1].low.tip, "騒音 5%")
		T.eq(r.shownAt, w.appTime)
		T.eq(#r.source.towns, 12); T.eq(r.source.unlock.next.h, 6); T.eq(r.source.unlock.height, 5)
		T.eq(r.source.prosperity["1"].need, 9); T.eq(r.source.inflation.level, 4)
		T.eq(type(r.source.speed), type(w.state.data.f.passenger_speed_xp and w.state.data.f.passenger_speed_xp.hist))
	end)
	P.currentRates, live.rows, api.type.Vec4f = realRates, realRows, realVec
	api.engine.system = realSystem
	readout.setShown(nil, nil)
	t.reset()
	if not ok then error(err, 0) end
end)

T.test("stats tab wiring: opened, the reader told; new figures redraw; filter and line test events; another tab or closing stops it", function()
	local statsLive = require "hummer_age_of_mobility::/features/aom_window/stats_live.lua"
	local w = game(1923)
	local t = w.ui()
	t.reset()
	statsLive.reset()
	local sample = statsSample()
	local orig = { snapshot = statsLive.snapshot, version = statsLive.version, step = statsLive.step }
	local ver, built = 1, 0
	statsLive.snapshot = function() built = built + 1; return sample end
	statsLive.version = function() return ver end
	statsLive.step = function() end
	local logs = {}
	local origLog = _G.log
	_G.log = { message = function(s) logs[#logs + 1] = s end }
	local ok, err = pcall(function()
		w.frame()
		w.R.render("AoM_Button")
		T.eq(statsLive.isOpen(), false)
		-- the window on another tab: no reading
		t.open("speed")
		T.eq(statsLive.isOpen(), false)
		T.eq(t.state().statsTold, false, "told it is not shown (the first word)")
		t.close()
		-- on the statistics tab: told once
		t.open("stats")
		T.eq(statsLive.isOpen(), true)
		T.eq(t.state().statsTold, true)
		-- the reader's figures: built once per version, the window told
		local fired = w.frame()
		T.eq(fired[view.EV_STATS_READY], 1)
		T.eq(built, 1)
		fired = w.frame()
		T.eq(fired[view.EV_STATS_READY], nil, "the same version: not built again")
		T.eq(built, 1)
		-- the window draws them
		w.R.render("AoM_Window", {})
		for _, fn in ipairs(w.R.mounts) do fn() end
		local win = w.R.render("AoM_Window", {})
		local combo = findWidget(win, "ComboBox")
		T.truthy(combo, "the filter drawn")
		T.eq(combo.value, "all")
		T.truthy(hasText(win.content, "Rail A"))
		-- what was drawn, for the readout
		local shown = statsLive.shown()
		T.truthy(shown, "setShown called")
		T.eq(shown.filter, "all")
		-- the filter: the ComboBox, kept while open
		combo.onValueChange("RAIL")
		T.eq(t.state().sel.statsFilter, "RAIL")
		win = w.R.render("AoM_Window", {})
		T.eq(findWidget(win, "ComboBox").value, "RAIL")
		T.eq(hasText(win.content, "Bus 1"), false)
		T.eq(statsLive.shown().filter, "RAIL", "the GUI script told the filter, the readout at once (no TICK)")
		-- the test events: a filter not offered is refused; all chosen
		w.R.fire(view.EV_STATS_FILTER, { filter = "AIR" })
		T.eq(t.state().sel.statsFilter, "RAIL")
		w.R.fire(view.EV_STATS_FILTER, { filter = "all" })
		T.eq(t.state().sel.statsFilter, "all")
		-- the line button: selectEntity, stack = true (the AoM window stays)
		local sent = {}
		w.R.fireEvent = function(_t, name, p) sent[#sent + 1] = { name = name, p = p } end
		w.R.fire(view.EV_STATS_LINE, { list = "top", row = 1 })
		T.eq(#sent, 1)
		T.eq(sent[1].name, "selectEntity")
		T.eq(sent[1].p.entity, 302)
		T.eq(sent[1].p.stack, true)
		T.eq(w.W.removed, 1, "the AoM window not closed (only the first close above)")
		w.R.fire(view.EV_STATS_LINE, { list = "bottom", row = 1 })
		T.eq(#sent, 1, "no such list since D-20261225-02")
		w.R.fire(view.EV_STATS_LINE, { list = "losing", row = 1 })
		T.eq(#sent, 1, "neither line makes a loss")
		-- the table's button the same
		win = w.R.render("AoM_Window", {})
		local btns = {}
		eachWidget(win, function(x) if x.w == "Button" and hasClass(x, "aom-stat-open") then btns[#btns + 1] = x end end)
		T.eq(#btns, 2)
		btns[2].onClick()
		T.eq(sent[2].p.entity, 301)
		-- new figures: built again and drawn
		ver = 2
		fired = w.frame()
		T.eq(fired[view.EV_STATS_READY], 1)
		T.eq(built, 2)
		-- another tab: the reader stops; back: it starts
		winTabs(win).onValueChange("speed")
		T.eq(statsLive.isOpen(), false)
		winTabs(w.R.render("AoM_Window", {})).onValueChange("stats")
		T.eq(statsLive.isOpen(), true)
		-- closed: stopped, the filter forgotten
		t.close()
		T.eq(statsLive.isOpen(), false)
		T.eq(t.state().sel.statsFilter, nil)
		-- closed: the test events refuse
		w.R.fire(view.EV_STATS_LINE, { list = "top", row = 1 })
		T.eq(#sent, 2)
		local said = table.concat(logs, "\n")
		T.truthy(said:find("test statistics: filter AIR not chosen", 1, true), said)
		T.truthy(said:find("test statistics: line button top 1 pressed: line 302", 1, true), said)
		T.truthy(said:find("not pressed: the statistics tab is not open", 1, true), said)
	end)
	statsLive.snapshot, statsLive.version, statsLive.step = orig.snapshot, orig.version, orig.step
	_G.log = origLog
	statsLive.reset()
	if not ok then error(err, 0) end
end)

T.test("stats tab test events: refused while dev_tests is off", function()
	local w = game(1923, nil, { devOff = true })
	local t = w.ui()
	t.reset()
	w.frame()
	w.R.render("AoM_Button")
	t.open("stats")
	w.R.fire(view.EV_STATS_FILTER, { filter = "all" })
	T.eq(t.state().sel.statsFilter, nil)
	local sent = 0
	w.R.fireEvent = function() sent = sent + 1 end
	w.R.fire(view.EV_STATS_LINE, { list = "top", row = 1 })
	T.eq(sent, 0)
	t.close()
end)

T.test("stats tab wiring: reopened, no old figures; gone without onClose, the TICK stops the reader; a send that failed goes again; the test view starts it", function()
	local statsLive = require "hummer_age_of_mobility::/features/aom_window/stats_live.lua"
	local w = game(1923)
	local t = w.ui()
	t.reset()
	statsLive.reset()
	local sample = statsSample()
	local orig = { snapshot = statsLive.snapshot, version = statsLive.version, step = statsLive.step }
	local ver = 1
	statsLive.snapshot = function() return sample end
	statsLive.version = function() return ver end
	statsLive.step = function() end
	local ok, err = pcall(function()
		w.frame()
		w.R.render("AoM_Button")
		t.open("stats")
		w.frame()
		local function statsTab(snap)
			for _, x in ipairs(snap.tabs) do if x.key == "stats" then return x.stats end end
		end
		T.eq(statsTab(t.read()).t3.all.status, "ready", "the figures drawn")
		-- closed and opened again: before the reader's next step a read gets
		-- no old figures (calculating)
		t.close()
		statsLive.setOpen(false)
		T.eq(statsTab(t.read()).t3.all.status, "pending", "left: the old figures dropped")
		-- gone without onClose: the unmount sends nothing (no game API in a
		-- rebuild), the next TICK stops the reader
		t.open("stats")
		T.eq(statsLive.isOpen(), true)
		local sends = 0
		local fire = api.gui.fireGuiScriptEvent
		api.gui.fireGuiScriptEvent = function(id, name, p)
			if name == view.EV_STATS then sends = sends + 1 end
			return fire(id, name, p)
		end
		local from = #w.R.unmounts + 1
		w.R.render("AoM_Window", {})
		for i = from, #w.R.unmounts do w.R.unmounts[i]() end
		T.eq(t.state().open, false, "the window's unmount ran")
		T.eq(sends, 0, "nothing sent from the unmount")
		T.eq(statsLive.isOpen(), true)
		w.frame()
		T.eq(statsLive.isOpen(), false, "stopped on the TICK")
		-- a send that fails: told again on the next TICK, the filter too
		-- (after the figures: a filter is chosen only among their options)
		t.open("stats")
		w.frame()
		t.read()
		api.gui.fireGuiScriptEvent = function(id, name, p)
			if name == view.EV_STATS then error("restricted") end
			return fire(id, name, p)
		end
		w.R.fire(view.EV_STATS_FILTER, { filter = "RAIL" })
		api.gui.fireGuiScriptEvent = fire
		w.frame()
		T.eq(statsLive.isOpen(), true)
		T.eq(t.state().sel.statsFilter, "RAIL")
		t.read()
		T.eq(statsLive.shown().filter, "RAIL", "the filter sent again")
		t.close()
		-- the test view (aom_window.show { tab = "stats" }) starts the reader
		w.R.fire(view.EV_SHOW, { tab = "stats" })
		T.eq(statsLive.isOpen(), true)
		t.close()
		T.eq(statsLive.isOpen(), false)
	end)
	statsLive.snapshot, statsLive.version, statsLive.step = orig.snapshot, orig.version, orig.step
	statsLive.reset()
	if not ok then error(err, 0) end
end)

T.test("regression (2026-12-18, D-20261117-45): page turning - a greyed Back / Next keeps its reason's tooltip, a press turns nothing; with no reason it stays disabled", function()
	local b = mockBuiltin()
	local turned = {}
	local cb = { onPage = function(n) turned[#turned + 1] = n end }
	local tab = { key = "intro", pages = { { label = "1 / 2" }, { label = "2 / 2" } } }
	local function buttons(snap, n)
		local out = {}
		for _, k in ipairs(ui.pageNav(b, snap, tab, n, cb)) do if k.content then out[#out + 1] = k end end
		return out
	end
	local snap = { nav = { prev = "戻る", next = "次へ", first = "最初のページです", last = "最後のページです" } }
	local bt = buttons(snap, 1)
	T.eq(bt[1].meta.enabled, true); T.eq(bt[1].meta.tooltip, "最初のページです")
	T.truthy(hasClass(bt[1], "disabled")); T.truthy(hasClass(bt[1], "aom-nav")); T.truthy(hasClass(bt[1], "secondary"))
	T.eq(bt[1].content.meta.enabled, false)
	T.truthy(hasClass(bt[1].content, "aom-nav-text"), "its text class kept")
	bt[1].onClick()
	T.eq(#turned, 0, "a greyed Back turns nothing")
	T.eq(bt[2].meta.enabled, true); T.eq(bt[2].meta.tooltip, nil); T.eq(hasClass(bt[2], "disabled"), false)
	bt[2].onClick()
	T.eq(turned[1], 2)
	bt = buttons(snap, 2)
	T.eq(bt[2].meta.tooltip, "最後のページです"); T.truthy(hasClass(bt[2], "disabled")); T.truthy(hasClass(bt[2], "primary"))
	bt[2].onClick()
	T.eq(#turned, 1, "a greyed Next turns nothing")
	-- no words for the reason: disabled as before, no tooltip
	bt = buttons({ nav = {} }, 1)
	T.eq(bt[1].meta.enabled, false); T.eq(bt[1].meta.tooltip, nil); T.eq(hasClass(bt[1], "disabled"), false)
	bt[1].onClick()
	T.eq(#turned, 1)
end)

------------------------------------------------------------------------
-- the heritage train's petition (heritage_train/petition_window.lua): its
-- window among the others, its buttons, the era tab's row
------------------------------------------------------------------------
do
	local HT = "hummer_age_of_mobility::/features/heritage_train/"
	local petition = require(HT .. "petition.lua")
	local petitionUi = require(HT .. "petition_ui.lua")
	local heritage = T.feature("heritage_train")
	-- the big events' offers have the same window (expo/offer_window.lua)
	local offers = require "hummer_age_of_mobility::/features/expo/papers.lua"
	local eventKinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
	local PRICE = 1200000

	-- a game in which the train was given up; o: slice fields; opts: game's;
	-- also: another feature
	local function petitionGame(o, opts, also)
		local w = game(1983, { heritage, also }, opts)
		w.balance = 5000000
		api.engine.util.finance = { getPlayersBalance = function() return w.balance end }
		api.engine.util.getCalendarDate = function() return { year = 1983, month = 3, day = 10 } end
		api.util.formatMoney = function(v) return "$" .. v end
		api.type.enum.DateFormat = { LONG = "long" }
		api.type.Date = { new = function(y, m, d) return { y = y, m = m, d = d } end }
		api.type.Vec3f = { new = function() return {} end }
		api.type.JournalEntry = { Type = { OTHER = "other" }, new = function() return { category = {} } end }
		api.cmd.makeJournalBookAssetCmd = function(_, entry) return { kind = "book", amount = entry.amount } end
		w.models = { ["loco.mdl"] = { name = "Loco", icon3d = "loco3d.tga" } }
		api.res.modelRep = { find = function(n) w.asked = n return w.models[n] and 1 or -1 end,
			get = function() return { metadata = { description = w.models[w.asked] } } end }
		w.add(70, "TOWN", { developmentActive = true })
		w.modules["/game_mechanics/towns/town_util.tl"] = { externalGetTownState = function() return {} end, getRatingSensitivity = function() return 1 end }
		local s = { phase = "choice",
			train = { id = 10, num = 1, lead = "loco.mdl", bought = 5, parts = "", line = 50, months = 150, lineName = "Line One", town = 70, townName = "Aytown" },
			given = { how = "sold", price = PRICE, date = { y = 1983, m = 3, d = 10 }, display = { lead = "loco.mdl" } } }
		for k, v in pairs(o or {}) do s[k] = v end
		w.state.data = w.state.data or { f = {}, v = {} }
		w.state.data.f.heritage_train, w.state.data.v.heritage_train = s, 1
		-- (no decade of its own due)
		w.state.data.f.aom_window = w.state.data.f.aom_window or {}
		w.state.data.f.aom_window.seen = 2100
		w.state.data.f.aom_window.hintsOn = false
		return w
	end

	local function start(w)
		local t = w.ui()
		w.t = t
		w.R.render("AoM_Button", {})
		w.frame()
		w.R.render("AoM_Button", {})
		w.R.runJoins()
		return t
	end
	local function added(w)
		local n = 0
		for _, a in ipairs(w.W.added) do if a.recipe.recipe == "AoM_Petition" then n = n + 1 end end
		return n
	end
	local function render(w) return w.R.render("AoM_Petition", {}) end
	local function buttons(tree)
		local out = {}
		eachWidget(tree.content, function(x) if x.w == "Button" then out[#out + 1] = x end end)
		return out[1], out[2], #out
	end
	-- the commands the clicks sent go to the game script, and its updates run.
	-- Returns how many there were, the window's own asking (LOOK) left out
	local function deliver(w)
		local from = #w.sent + 1
		w.R.runJoins()
		local n = 0
		for i = from, #w.sent do
			local c = w.sent[i]
			if c.id == petition.UI_ID then
				if c.name ~= petition.LOOK then n = n + 1 end
				w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
			end
		end
		for _ = 1, 10 do w.script().update(nil, w.state, 0) end
		return n
	end
	local function booked(w)
		local n = 0
		for _, c in ipairs(w.sent) do if c.kind == "book" then n = n + 1 end end
		return n
	end

	T.test("petition: opens by itself once, drawn whole at once, with its x; the texts and the picture on it", function()
		local w = petitionGame()
		start(w)
		T.eq(added(w), 1)
		for _ = 1, 5 do w.frame() end
		T.eq(added(w), 1)
		local win = render(w)
		T.eq(win.w, "Window"); T.eq(win.closable, true); T.eq(win.title, "署名運動")
		T.truthy(hasClass(win, "aom-era-window")); T.eq(hasClass(win, "no-close-button"), false)
		for _, s in ipairs({ "Aytownで署名運動", "あの列車を残してほしい", "Loco", "Line One", "路線「Line One」を12年走り続けた列車が、",
			"保存する（$1200000）", "Aytownの評判が0%になります。", "閉じても、" }) do T.truthy(hasText(win.content, s), s) end
		local pictures = {}
		eachWidget(win.content, function(x) if x.w == "ImageView" then pictures[x.path] = true end end)
		T.truthy(pictures["loco3d.tga"])
		-- (what only an offer has, what its site is built of)
		T.eq(#win.content.children[2].layout.children, 2); T.eq(hasText(win.content, "資材"), false)
		local keep, force, n = buttons(win)
		T.eq(n, 2); T.eq(keep.meta.enabled, true); T.eq(force.meta.enabled, true)
	end)

	T.test("petition C3: waits while another of AoM's windows is open, and comes once that is closed", function()
		local w = petitionGame()
		local t = w.ui()
		w.R.render("AoM_Button", {})
		for name, W in pairs({ window = { t.open, t.close }, era = { function() t.openPopup(1950) end, t.closePopup }, hint = { function() t.openHint("rail") end, t.closeHint } }) do
			W[1]("intro")
			for _ = 1, 3 do w.frame() end
			T.eq(added(w), 0, name)
			W[2]("button")
			w.R.runJoins()
		end
		w.frame()
		T.eq(added(w), 1)
	end)

	-- all three of the choices there are, due in the same second
	T.test("petition, expo: one choice at a time: closed, the next one comes", function()
		local w = petitionGame(nil, nil, T.feature("expo"))
		api.util.formatDate = function(d) return d.y .. "/" .. d.m .. "/" .. d.d end
		local list = {}
		for _, k in ipairs(eventKinds.LIST) do
			list[k.id] = { phase = "offer", town = 70, townName = "Aytown", offered = 1983 * 12, opensAt = 1988 * 12, n = 1, falls = true }
		end
		w.state.data.f.expo, w.state.data.v.expo = { kinds = list }, 1
		local t = start(w)
		local windows = { AoM_Petition = t.petition }
		for _, k in ipairs(eventKinds.LIST) do windows["AoM_Offer_" .. k.id] = t.offers[k.id] end
		local been = {}
		for turn = 1, 3 do
			for _ = 1, 3 do w.frame() end
			local open = {}
			for name, x in pairs(windows) do if x.isOpen() then open[#open + 1] = name end end
			T.eq(#open, 1, "turn " .. turn .. ": " .. table.concat(open, ","))
			T.eq(been[open[1]], nil, "a new one"); been[open[1]] = true
			w.R.render(open[1], {}).onClose()
			deliver(w)
		end
		for _ = 1, 3 do w.frame() end
		for name, x in pairs(windows) do T.eq(x.isOpen(), false, name) end
	end)

	T.test("petition: while it is open no decade, event or hint opens over it", function()
		local w = petitionGame()
		local t = start(w)
		w.R.fire(view.EV_SHOW, { decade = 1980 })
		w.R.fire(view.EV_SHOW, { event = "strawberries" })
		w.R.fire(view.EV_SHOW, { hint = "rail" })
		T.eq(t.state().popupOpen, false); T.eq(t.state().hintOpen, false)
		render(w).onClose()
		w.R.fire(view.EV_SHOW, { decade = 1980 })
		T.eq(t.state().popupOpen, true)
	end)

	T.test("petition C5: keep pressed twice, and force after it: one command, paid once, and the window goes", function()
		local w = petitionGame()
		start(w)
		local keep, force = buttons(render(w))
		keep.onClick(); keep.onClick(); force.onClick()
		T.eq(deliver(w), 1)
		T.eq(slice(w, "heritage_train").phase, "place"); T.eq(booked(w), 1)
		w.frame()
		T.eq(w.t.petition.isOpen(), false)
		for _ = 1, 5 do w.frame() end
		T.eq(added(w), 1)
		keep.onClick(); force.onClick()
		T.eq(deliver(w), 0, "nothing of a window that is gone")
	end)

	T.test("petition C5: without the money the button is grey, the reason right under it; it follows the money", function()
		local w = petitionGame()
		w.balance = PRICE - 1
		start(w)
		local win = render(w)
		local keep = buttons(win)
		T.eq(keep.meta.enabled, false); T.truthy(hasClass(keep, "primary"))
		keep.onClick()
		T.eq(deliver(w), 0)
		local col
		eachWidget(win.content, function(x) if x.w == "BoxLayout" and x.children[1] == keep then col = x end end)
		T.eq(col.children[2].text, "資金が足りません（$1200000が必要です）。"); T.truthy(col.children[3].text:find("記念展示を", 1, true))
		w.balance = PRICE
		w.frame()
		win = render(w)
		T.eq(buttons(win).meta.enabled, true); T.eq(hasText(win.content, "資金が足りません"), false)
	end)

	T.test("petition: refused by the game script, or its command lost: the buttons work again", function()
		local w = petitionGame()
		start(w)
		w.balance = 5
		local keep, force = buttons(render(w))
		keep.onClick()
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").phase, "choice")
		w.frame()
		force = select(2, buttons(render(w)))
		force.onClick()
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").phase, "forced")
		w = petitionGame()
		start(w)
		keep = buttons(render(w))
		keep.onClick()
		w.R.joins = {}
		for _ = 1, 3 do w.frame() end
		keep.onClick()
		T.eq(deliver(w), 0, "still waited for")
		for _ = 1, 5 do w.frame() end
		keep.onClick()
		T.eq(deliver(w), 1)
	end)

	T.test("petition C6: a town whose reputation cannot fall: nothing told; it changes while open: drawn again", function()
		local w = petitionGame()
		w.components[70].TOWN.developmentActive = false
		start(w)
		T.eq(hasText(render(w).content, "評判が0%"), false)
		w.components[70].TOWN.developmentActive = true
		local _, force = buttons(render(w))
		force.onClick()
		deliver(w)
		T.eq(slice(w, "heritage_train").phase, "choice", "not what the window said")
		w.frame()
		T.truthy(hasText(render(w).content, "Aytownの評判が0%になります。"))
	end)

	T.test("petition C7: closed by its x: seen; the era tab's row opens the same again, also after a load", function()
		local w = petitionGame()
		local t = start(w)
		render(w).onClose()
		deliver(w)
		T.eq(slice(w, "heritage_train").given.seen, true)
		t.reset()
		w.guiState = T.mock.engineState()
		w.gui = w.script()
		t = start(w)
		w.frame()
		T.eq(added(w), 1, "not by itself")
		t.open("era")
		local win = w.R.render("AoM_Window", {})
		for _, m in ipairs(w.R.mounts) do m() end
		win = w.R.render("AoM_Window", {})
		T.truthy(hasText(win.content, "Aytownで、列車の保存を求める署名運動が起きています。"))
		local choose
		eachWidget(win.content, function(x) if x.w == "Button" and x.content.text == "選ぶ" then choose = x end end)
		T.truthy(hasClass(choose, "primary"))
		choose.onClick()
		T.eq(added(w), 2); T.truthy(hasText(render(w).content, "$1200000"))
		choose.onClick()
		T.eq(added(w), 2, "open already: to the front")
	end)

	T.test("petition: closed with all windows at once, or gone in a load: not seen", function()
		local w = petitionGame()
		start(w)
		local win = render(w)
		win.onClose()
		w.R.fire("closeAllWindows")
		T.eq(deliver(w), 0); T.eq(slice(w, "heritage_train").given.seen, nil)
		w = petitionGame()
		start(w)
		render(w)
		for _, f in ipairs(w.R.unmounts) do f() end
		T.eq(w.t.petition.isOpen(), false); T.eq(deliver(w), 0)
	end)

	T.test("petition C6: opened, by itself or from the tab, and every few seconds while open it has the town looked at again", function()
		local w = petitionGame()
		start(w)
		deliver(w)
		local function looks()
			local n = 0
			for _, c in ipairs(w.sent) do if c.name == petition.LOOK then n = n + 1 end end
			return n
		end
		T.eq(looks(), 1)
		w.components[70].TOWN.developmentActive = false
		local took
		for i = 1, 10 do
			w.frame()
			deliver(w)
			if not took and not hasText(render(w).content, "評判が0%") then took = i end
		end
		-- (a frame here is one reading, a second in the game)
		T.truthy(took and took <= 4, "told after " .. tostring(took))
		T.truthy(looks() <= 5, "not at every reading: " .. looks())
		render(w).onClose()
		deliver(w)
		local n = looks()
		for _ = 1, 10 do w.frame() end
		T.eq(looks(), n, "closed: not asked for")
		w.components[70].TOWN.developmentActive = true
		w.t.petition.show()
		deliver(w)
		T.eq(looks(), n + 1)
		w.frame()
		T.truthy(hasText(render(w).content, "評判が0%"), "the next reading tells it")
	end)

	T.test("petition: the GUI script thinks it open while it is not: told so, or it would be read for nothing", function()
		local w = petitionGame()
		start(w)
		-- a window gone without a word, as in a load
		render(w)
		for _, f in ipairs(w.R.unmounts) do f() end
		local shared = require("hummer_age_of_mobility::/core/perf.lua").shared()
		T.eq(shared.heritageWindow.open, true)
		w.frame()
		T.eq(shared.heritageWindow.open, false)
	end)

	T.test("petition: the AoM window switched off: opens, no word of the tab, closed not again until a load, and the choice can be made", function()
		local function off(o)
			local w = petitionGame(o)
			w.modParams = { dev_tests = 2, aom_window = 1 }
			w.gui = w.script()
			-- (the record of what is on: the game script's)
			for _ = 1, 10 do w.script().update(nil, w.state, 0) end
			return w
		end
		local w = off()
		local t = start(w)
		w.frame()
		T.eq(added(w), 1)
		local win = render(w)
		T.eq(hasText(win.content, "閉じても"), false)
		eachWidget(win.content, function(x) if x.w == "TextView" then T.truthy(x.text ~= "", x.meta.class) end end)
		win.onClose()
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").given.seen, nil)
		for _ = 1, 5 do w.frame() end
		T.eq(added(w), 1)
		local function load()
			t.reset()
			devTests._reset()
			w.guiState = T.mock.engineState()
			w.gui = w.script()
			t = start(w)
			w.frame()
		end
		load()
		T.eq(added(w), 2)
		-- the test event: the tools' switch comes with the petition's own event
		w.modParams = nil
		catchLog(function() w.R.fire(petition.TEST, { act = "keep" }) end)
		w.modParams = { dev_tests = 2, aom_window = 1 }
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").phase, "place")
		-- another mod's sweep that left it open: a second later its x counts
		w = petitionGame()
		t = start(w)
		w.R.fire("closeAllWindows")
		w.R.fire(petition.SHOW, { open = true })
		render(w).onClose()
		T.eq(deliver(w), 1)
		-- swept away with all windows; opened again and closed by the player
		-- it counts, with no TICK of the AoM window's in between
		w = petitionGame()
		t = start(w)
		w.R.fire("closeAllWindows")
		render(w).onClose()
		T.eq(deliver(w), 0)
		t.petition.show()
		render(w).onClose()
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").given.seen, true)
	end)

	T.test("petition: the test hide closes it, marking nothing; alone when named", function()
		local w = petitionGame()
		local t = start(w)
		t.open("intro")
		w.R.fire(view.EV_HIDE, { petition = true })
		T.eq(t.petition.isOpen(), false); T.eq(t.state().open, true)
		T.eq(deliver(w), 0); T.eq(slice(w, "heritage_train").given.seen, nil)
		t.petition.show()
		w.R.fire(view.EV_HIDE, { window = true })
		T.eq(t.petition.isOpen(), true)
		w.R.fire(view.EV_HIDE, {})
		T.eq(t.petition.isOpen(), false)
	end)

	T.test("petition: the test event goes the clicks' ways, with the test tools only", function()
		local w = petitionGame()
		local t = start(w)
		local function act(a) return catchLog(function() w.R.fire(petition.TEST, { act = a }) end) end
		act("close")
		deliver(w)
		T.eq(t.petition.isOpen(), false); T.eq(slice(w, "heritage_train").given.seen, true)
		act("keep")
		T.eq(deliver(w), 0, "closed: nothing to press")
		act("open")
		T.eq(t.petition.isOpen(), true)
		w.balance = 5
		w.frame()
		act("keep")
		T.eq(deliver(w), 0, "grey")
		act("force"); act("keep")
		T.eq(deliver(w), 1); T.eq(slice(w, "heritage_train").phase, "forced")
		for _, p in ipairs({ 5, {}, { act = {} } }) do w.R.fire(petition.TEST, p) end
		w.R.fire(petition.TEST, nil)
		-- the tools off: the window comes, the event is refused
		w = petitionGame(nil, { devOff = true })
		t = start(w)
		T.eq(t.petition.isOpen(), true)
		for _, a in ipairs({ "force", "close" }) do w.R.fire(petition.TEST, { act = a }) end
		T.eq(t.petition.isOpen(), true); T.eq(deliver(w), 0)
	end)

	T.test("petition: no picture, no name: neither its place nor an empty line, and nothing raises", function()
		local w = petitionGame()
		w.models = {}
		start(w)
		local win = render(w)
		eachWidget(win.content, function(x)
			T.eq(hasClass(x, "aom-xt-frame-front"), false)
			if x.w == "TextView" then T.truthy(x.text ~= "", x.meta.class) end
		end)
		T.truthy(hasText(win.content, "Line One"))
	end)

	T.test("the era tab's row: on top, only while the choice or the display is due, and with the feature on", function()
		local function top(o)
			local tab = tabByKey(view.snapshot(input({ heritage = o })), "era")
			return tab.blocks[1].kind == "notice" and tab.blocks[1] or nil, #blocks(tab, "notice")
		end
		local train, given = { townName = "Aytown", lineName = "L" }, {}
		local row, n = top({ phase = "choice", train = train, given = given })
		T.eq(row.text, "Aytownで、列車の保存を求める署名運動が起きています。"); T.eq(row.button, "選ぶ"); T.eq(n, 1)
		row = top({ phase = "place", train = train, given = given })
		T.eq(row.text, "記念展示を設置できます。建設メニューから選んでください。"); T.eq(row.button, nil)
		for _, s in ipairs({ "watch", "named", "placed", "forced" }) do T.eq(select(2, top({ phase = s, train = train, given = given })), 0, s) end
		T.eq(select(2, top(nil)), 0)
		-- C11: the save still in the choice, the test tools on, the feature on
		-- or off
		local function rows(setting)
			local w = petitionGame()
			w.modParams.heritage_train = setting
			local t = start(w)
			local n = added(w)
			t.open("era")
			t.read()
			return #blocks(tabByKey(t.state().snap, "era"), "notice"), n
		end
		T.eitherBuild(function()
			local rowsNow, windows = rows(2)
			T.eq(rowsNow, 1); T.eq(windows, 1)
			rowsNow, windows = rows(1)
			T.eq(rowsNow, 0); T.eq(windows, 0)
		end)
	end)

	local function petitionCss(name)
		local rules, env = {}, setmetatable({}, { __index = _G })
		env.require = function() return { makeAdder = function() return function(sel, t) rules[sel] = t end end } end
		assert(loadfile(T.root .. "/content/features/" .. name, "t", env))()
		env.data()
		return rules
	end

	-- The window's sizes in the UI's px, as the extra edition's page is added
	-- up (extra_editions_test.lua): the texts of FONT px, wrapped at the
	-- width of their rule, with every margin and padding.
	--
	-- f(its tree, what sizes it, the language, the text size) for every
	-- language, one without the texts in it as the game shows it, at every
	-- text size, the highest it gets: without the money, with long names
	-- g (or nil): the same for the big events' papers, each at its longest
	local function everyWindow(f, g)
		local widths = require("hummer_age_of_mobility::/features/aom_window/text_width.lua")
		local l10n = require("hummer_age_of_mobility::/core/l10n.lua")
		local rules = petitionCss("heritage_train/petition.css.lua")
		for _, name in ipairs({ "aom_window/paper.css.lua", "aom_window/era_popup.css.lua", "aom_window/logo.css.lua" }) do
			for sel, r in pairs(petitionCss(name)) do rules[sel] = rules[sel] or r end
		end
		local FONT = {
			small = { ["title-1"] = 29, ["title-4"] = 17, headline = 16, body = 14, annotation = 12 },
			medium = { ["title-1"] = 32, ["title-4"] = 20, headline = 19, body = 17, annotation = 15 },
			large = { ["title-1"] = 34, ["title-4"] = 22, headline = 21, body = 19, annotation = 17 },
		}
		local V = mockBuiltin().type.Orientation.Vertical
		local n = 0
		for _, lang in ipairs(l10n.LANGS) do
			local cjk = l10n.hasCjkFont(lang)
			for _, font in ipairs({ "small", "medium", "large" }) do
				local M = {}
				function M.style(x)
					local p = {}
					-- (base's button: 8 of padding, builtin.css.lua)
					if x.w == "Button" then p.padding = { 8, 8, 8, 8 } end
					for cls in (x.meta and x.meta.class or ""):gmatch("aom%-[%w%-]+") do
						for _, el in ipairs({ "", x.w }) do
							for _, pre in ipairs({ "", "Window!aom-era-window ", "!font-" .. font .. " Window!aom-era-window " }) do
								for k, v in pairs(rules[pre .. el .. "!" .. cls] or {}) do p[k] = v end
							end
						end
					end
					return p
				end
				local function around(p, a, z)
					local sum = 0
					for _, k in ipairs({ "padding", "margin", "borderWidth" }) do if p[k] then sum = sum + p[k][a] + p[k][z] end end
					return sum
				end
				local function px(x) return FONT[font][x.meta.class:match("font%-scale%-([%w%-]+)")] end
				local function lines(s, size, w)
					local count, line = 1, ""
					for part in s:gmatch(cjk and "[%z\1-\127\194-\244][\128-\191]*" or "%S+%s*") do
						if line ~= "" and widths.drawn(line .. part:gsub("%s+$", ""), lang, size) > w then count, line = count + 1, "" end
						line = line .. part
					end
					return count
				end
				local function isCell(x) return x.w ~= "BoxLayout" and (x.layout or x.content) end
				function M.height(x)
					local p, h = M.style(x), 0
					if x.w == "TextView" then
						local size = widths.drawnSize(px(x), lang)
						h = math.ceil(size * (cjk and 1.069 or 0.987) * 2) / 2 + math.ceil(size * (cjk and 0.293 or 0.213) * 2) / 2
						if p.textAutoWrap and p.maxSize then h = h * lines(x.text, px(x), p.maxSize[1]) end
					elseif x.w == "BoxLayout" then
						for _, c in ipairs(x.children) do
							local ch = M.height(c)
							h = x.orientation == V and h + ch or math.max(h, ch)
						end
					elseif isCell(x) then
						h = M.height(isCell(x))
					end
					if p.size and p.size[2] >= 0 then h = p.size[2] end
					return h + around(p, 1, 3)
				end
				-- the width x takes; tight(x, the room it has, what is in it) for
				-- each that has a fixed one
				function M.width(x, tight)
					local p, w = M.style(x), 0
					if x.w == "TextView" then
						w = p.textAutoWrap and p.maxSize and p.maxSize[1] or widths.drawn(x.text, lang, px(x))
					elseif x.w == "BoxLayout" then
						for _, c in ipairs(x.children) do
							local cw = M.width(c, tight)
							w = x.orientation == V and math.max(w, cw) or w + cw
						end
					elseif isCell(x) then
						w = M.width(isCell(x), tight)
					end
					local room = p.maxSize and p.maxSize[1] or p.size and p.size[1] or -1
					if room >= 0 then
						tight(x, room, w)
						w = room
					end
					return w + around(p, 2, 4)
				end
				T.inLanguage(lang, function()
					local town = lang == "ja" and "富士吉田南" or "Stratford-upon-Avon"
					local line = lang == "ja" and "富士吉田南〜新大阪中央 快速急行線（臨時）" or "Stratford-upon-Avon to Kingston upon Hull Express Line"
					local p = petition.view({ phase = "choice", train = { townName = town, lineName = line, months = 240 }, given = {} },
						{ lang = lang, font = font, money = "$123,456,789", enough = false, falls = true, date = "September 30, 1983", vehicle = line .. " " .. line, picture = "loco3d.tga", tab = true })
					T.truthy(p.keep.why and p.force.note and p.later)
					f(petitionUi.content(mockBuiltin(), p, {}), M, lang, font)
					for _, k in ipairs(eventKinds.LIST) do
						-- (as long as the game's names for steel and planks get)
						p = offers.offer(k, { phase = "offer", town = 1, townName = town, offered = 23538, opensAt = 23600 },
							{ lang = lang, title = "", date = "September 30, 1983", free = false, falls = true, tab = true,
								materials = { { cargo = "a", name = "Planches", icon = "a.tga", amount = 1200 }, { cargo = "b", name = "Tablones", icon = "b.tga", amount = 1200 } } })
						T.eq(#p.materials.list, 2)
						f(petitionUi.content(mockBuiltin(), p, {}), M, lang, font .. " " .. k.id)
						for name, v in pairs(g and { open = { noStop = true }, closed = { visitors = 1234567, from = 5, to = 7 }, cancelled = {} } or {}) do
							v.town = town
							local pop = offers.popup({ lang = lang, title = "", event = k.id .. "_" .. name, test = v, dateText = function() return "September 30, 1983" end,
								live = function() return { levelName = function(l) return l == 5 and "Small industrial town" or "Metropolitan city" end } end })
							g(ui.eraPopup(mockBuiltin(), pop, {}), M, lang, font .. " " .. k.id .. " " .. name, pop)
						end
					end
				end)
				n = n + 1
			end
		end
		T.eq(n, 3 * #l10n.LANGS)
	end

	T.test("petition: its height in every language at every text size: not much more than it was made with", function()
		-- 751.5 is the highest it was made with (Japanese, the large text);
		-- above it two of the body's lines, 52, for longer translations.
		-- It stays on a 1080 px screen at a UI scale of 1 by far. At 1.5 the
		-- screen is 720 px and the highest ones do not fit
		local MOST = 751.5 + 52
		everyWindow(function(tree, M, lang, font)
			-- the title bar over it (base's close button, builtin.css.lua)
			local h = 54 + M.height(tree)
			T.truthy(h > 350, "not added up: " .. h)
			T.truthy(h <= MOST, lang .. " " .. font .. ": " .. h .. " > " .. MOST)
		end)
	end)

	T.test("expo: a paper of words is as high as they are: 690 at most in every language at every text size, and as wide as the offer", function()
		local n, least = 0, math.huge
		everyWindow(function() end, function(tree, M, lang, name, pop)
			n = n + 1
			-- (a title bar without its x, taken as high as one with it)
			local h = 54 + M.height(tree)
			T.truthy(h <= 690, lang .. " " .. name .. ": " .. h)
			least = math.min(least, h)
			for i = 1, 2 do
				local w = M.width(tree.layout.children[i], function(x, room, used)
					T.truthy(used <= room, lang .. " " .. name .. " " .. x.meta.class .. ": " .. used .. " > " .. room)
				end)
				T.eq(w, 588, lang .. " " .. name .. " part " .. i)
			end
			-- 8 from the first line to the wrapper's edge and from the last to the line, 4 between two
			local story = tree.layout.children[2].layout.children[2]
			local wrap = M.style(story).margin
			T.eq(#story.layout.children, #pop.sections[1].lines)
			for i, line in ipairs(story.layout.children) do
				local m = M.style(line).margin
				if i == 1 then T.eq(wrap[1] + m[1], 8) else T.eq(M.style(story.layout.children[i - 1]).margin[3] + m[1], 4) end
				if i == #story.layout.children then T.eq(m[3] + wrap[3], 8) end
			end
		end)
		T.eq(n, 13 * 3 * 2 * 3); T.truthy(least > 250 and least < 420, "not added up: " .. least)
	end)

	T.test("petition: its widths in every language at every text size: nothing is wider than its place, and the parts fill the window", function()
		everyWindow(function(tree, M, lang, font)
			for i, part in ipairs(tree.children) do
				local w = M.width(part, function(x, room, used)
					T.truthy(used <= room, lang .. " " .. font .. " " .. x.meta.class .. ": " .. used .. " > " .. room)
				end)
				-- (the line between the parts stretches: no width of its own)
				if not hasClass(part, "aom-era-sep") then T.eq(w, 588, lang .. " " .. font .. " part " .. i) end
			end
		end)
	end)

	-- an offer's window with these materials
	local function offerTree(materials)
		local k = eventKinds.LIST[1]
		return petitionUi.content(mockBuiltin(), offers.offer(k, offers.sampleOffer(k, {}), { lang = "en", materials = materials }), {})
	end
	local STEEL, PLANKS = { cargo = "a", name = "Steel", icon = "steel.tga", amount = 400 }, { cargo = "b", name = "Planks", icon = "planks.tga", amount = 400 }
	local NO_ICON, NO_NAME = { cargo = "a", name = "Steel", amount = 400 }, { cargo = "b", icon = "planks.tga", amount = 400 }

	T.test("expo: a material is drawn with its icon and its words, or with the one of them there is", function()
		for name, t in pairs({
			both = { { STEEL, PLANKS }, "steel.tga+aom-pt-cargo-text:Steel 400|planks.tga+aom-pt-cargo-text:Planks 400" },
			["no icon"] = { { NO_ICON }, "aom-pt-cargo-bare:Steel 400" },
			["no name"] = { { NO_NAME }, "planks.tga+aom-pt-cargo-text:400" },
			mixed = { { NO_ICON, PLANKS }, "aom-pt-cargo-bare:Steel 400|planks.tga+aom-pt-cargo-text:Planks 400" },
		}) do
			local cells = {}
			eachWidget(offerTree(t[1]), function(x)
				if not hasClass(x, "aom-pt-cargo") then return end
				local parts = {}
				for i, c in ipairs(x.layout.children) do
					parts[i] = c.w == "ImageView" and tostring(c.path) or c.meta.class:match("aom%-pt%-[%w%-]+") .. ":" .. c.text
				end
				cells[#cells + 1] = table.concat(parts, "+")
			end)
			-- (eachWidget goes in no order)
			table.sort(cells, function(a, b) return a:match("%a+ ?4") > b:match("%a+ ?4") end)
			T.eq(table.concat(cells, "|"), t[2], name)
		end
	end)

	T.test("petition: every class of its own has a rule, nothing made is left out of the tree, and the words fit their places", function()
		local css = petitionCss("heritage_train/petition.css.lua")
		local all = {}
		for sel in pairs(css) do for c in sel:gmatch("aom%-pt%-[%w%-]+") do all[c] = true end end
		local w = petitionGame()
		w.balance = 5
		start(w)
		local win = render(w)
		-- (the offer's too: with icons, and without)
		for _, tree in ipairs({ win.content, offerTree({ STEEL, PLANKS }), offerTree({ NO_ICON }) }) do
			eachWidget(tree, function(x)
				for c in (x.meta and x.meta.class or ""):gmatch("aom%-pt%-[%w%-]+") do T.truthy(all[c], "no rule for " .. c) end
			end)
		end
		for _, p in ipairs({ w.t.petition.snap(), { sub = "s", head = "h", line = "l", body = "b", keep = {}, force = {}, later = "x" } }) do
			local B = T.mock.builtin()
			local tree = petitionUi.content(B.b, p, {})
			T.eq(#B.outside(tree), 0)
		end
		local px = require("hummer_age_of_mobility::/features/aom_window/text_width.lua").px
		-- base's button: 8 of padding at each side
		local room = css["Window!aom-era-window !aom-pt-choice"].maxSize[1] - 2 * 8
		for _, lang in ipairs({ "ja", "en" }) do
			local S = petition.STRINGS
			for _, s in ipairs({ view.fill(S.petition_keep[lang], "$12,345,678"), S.petition_force[lang] }) do
				T.truthy(px(s, lang, 19) <= room, s .. " " .. px(s, lang, 19) .. " > " .. room)
			end
		end
	end)
end

------------------------------------------------------------------------
-- the big events (feature expo): the offer's window, the papers in the era
-- popup's, the rows of the era tab, each in its turn among the others
------------------------------------------------------------------------
do
	local EXPO = "hummer_age_of_mobility::/features/expo/"
	local papers = require(EXPO .. "papers.lua")
	local kinds = require(EXPO .. "kinds.lua")
	local expo = T.feature("expo")
	local KIND = "expo"
	local function at(y, m) return y * 12 + m - 1 end

	-- a game in March 1965 with the kind's record of these fields
	local function expoGame(rec, opts)
		local w = game(1965, { expo, opts and opts.also }, opts)
		w.month = 3
		api.engine.util.getCalendarDate = function() return { year = w.year, month = w.month, day = 1 } end
		api.type.enum.DateFormat = { LONG = "long" }
		api.type.Date = { new = function(y, m, d) return { y = y, m = m, d = d } end }
		api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
		api.util.formatDate = function(d) return d.y .. "/" .. d.m .. "/" .. d.d end
		api.res.getBaseConfig = function() return { advancedOptions = { landmarkResources = w.factor or 1 } } end
		api.res.cargoTypeRep = { find = function(name) return name:find("steel") and 11 or name:find("planks") and 12 or -1 end,
			get = function(id) return id == 11 and { name = "鋼鉄", icon = "steel.tga" } or id == 12 and { name = "板", icon = "planks.tga" } or nil end }
		w.add(4, "TOWN", { developmentActive = true })
		w.halls = {}
		api.engine.system.streetConnectorSystem = { forEachConstructionWithMetadata = function(_, _, _, fn)
			for _, id in ipairs(w.halls) do fn(id, w.components[id].CONSTRUCTION, -1) end
		end }
		w.modules["/game_mechanics/towns/town_util.tl"] = { externalGetTownState = function() return {} end, getRatingSensitivity = function() return 1 end,
			level2name = function(l) return "Level " .. l end }
		local s = { phase = "offer", town = 4, townName = "Aytown", offered = at(1965, 1), opensAt = at(1970, 1), n = 1, falls = true }
		for k, v in pairs(rec or {}) do s[k] = v end
		w.state.data = w.state.data or { f = {}, v = {} }
		w.state.data.f.expo, w.state.data.v.expo = { kinds = { [KIND] = s } }, 1
		w.state.data.f.aom_window = w.state.data.f.aom_window or {}
		w.state.data.f.aom_window.seen = 2100
		w.state.data.f.aom_window.hintsOn = false
		return w
	end
	local function start(w)
		require("hummer_age_of_mobility::/core/perf.lua").shared().expoWindows = nil
		local t = w.ui()
		w.t = t
		w.R.render("AoM_Button", {})
		w.frame()
		w.R.render("AoM_Button", {})
		w.R.runJoins()
		return t
	end
	local function rec(w) return slice(w, "expo").kinds[KIND] end
	local RECIPE = "AoM_Offer_" .. KIND
	local function added(w, name)
		local n = 0
		for _, a in ipairs(w.W.added) do if a.recipe.recipe == (name or RECIPE) then n = n + 1 end end
		return n
	end
	local function render(w) return w.R.render(RECIPE, {}) end
	local function buttons(tree)
		local out = {}
		eachWidget(tree.content, function(x) if x.w == "Button" then out[#out + 1] = x end end)
		return out[1], out[2], #out
	end
	local function deliver(w)
		local from, n = #w.sent + 1, 0
		w.R.runJoins()
		for i = from, #w.sent do
			local c = w.sent[i]
			if c.id == papers.UI_ID then
				if c.name ~= papers.LOOK then n = n + 1 end
				w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
			end
		end
		return n
	end
	local function act(w, p) return catchLog(function() w.R.fire(papers.TEST, p) end) end

	T.test("expo X2: the offer's window opens by itself once, with everything on it", function()
		local w = expoGame()
		start(w)
		for _ = 1, 5 do w.frame() end
		T.eq(added(w), 1)
		local win = render(w)
		T.eq(win.title, "号外"); T.eq(win.closable, true); T.truthy(hasClass(win, "aom-era-window"))
		for _, s in ipairs({ "万国博覧会", "万博を、わが町へ！", "Aytownが開催に名乗り", "1965/1/1", "1970年1月から1年間", "鋼鉄と板を運び込んで", "評判が今の半分に", "評判は下がりません", "閉じても、1965年12月までは" }) do
			T.truthy(hasText(win.content, s), s)
		end
		-- what the site needs: after the body, before the line over the choices
		local page, sep = win.content.children[2], win.content.children[3]
		T.truthy(hasClass(sep, "aom-era-sep"))
		local area = page.layout.children[3]
		T.eq(#page.layout.children, 3); T.truthy(hasClass(page.layout.children[2], "aom-pt-body")); T.truthy(hasClass(area, "aom-pt-materials"))
		T.eq(area.layout.children[1].text, "建設に必要な資材")
		local drawn = {}
		eachWidget(area.layout.children[2], function(x) if x.w == "ImageView" then drawn[x.path] = true T.eq(x.meta.tooltip, nil) end end)
		T.truthy(drawn["steel.tga"] and drawn["planks.tga"])
		T.truthy(hasText(area, "鋼鉄 400") and hasText(area, "板 400"))
		local accept, decline, n = buttons(win)
		T.eq(n, 2); T.eq(accept.content.text, "引き受ける"); T.eq(decline.content.text, "断る")
		eachWidget(win.content, function(x) T.truthy(x.w ~= "ImageView" or not x.path:find("icon3d"), "no train") end)
	end)

	T.test("expo X2: accepted, or turned down: one command, and the window goes for good", function()
		for i, phase in ipairs({ "prep", "declined" }) do
			local w = expoGame()
			start(w)
			local b = { buttons(render(w)) }
			b[i].onClick(); b[1].onClick(); b[2].onClick()
			T.eq(deliver(w), 1); T.eq(rec(w).phase, phase)
			w.frame()
			T.eq(w.t.offers[KIND].isOpen(), false)
			for _ = 1, 3 do w.frame() end
			T.eq(added(w), 1); T.eq(deliver(w), 0)
		end
	end)

	T.test("expo X2: closed, it is chosen from the era tab's row, also after a load; answered by nobody it closes", function()
		local w = expoGame()
		local t = start(w)
		render(w).onClose()
		T.eq(deliver(w), 1); T.eq(rec(w).seen, true)
		t.reset()
		w.guiState = T.mock.engineState()
		w.gui = w.script()
		t = start(w)
		w.frame()
		T.eq(added(w), 1, "not by itself")
		t.open("era")
		w.R.render("AoM_Window", {})
		for _, m in ipairs(w.R.mounts) do m() end
		local win = w.R.render("AoM_Window", {})
		T.truthy(hasText(win.content, "Aytownが、万国博覧会の開催への協力を求めています（1965年12月まで）。"))
		local choose
		eachWidget(win.content, function(x) if x.w == "Button" and x.content and x.content.text == "選ぶ" then choose = x end end)
		choose.onClick()
		T.eq(added(w), 2); T.eq(added(w, "AoM_Petition"), 0)
		rec(w).phase = "declined"
		w.frame()
		T.eq(t.offers[KIND].isOpen(), false)
	end)

	T.test("expo: with the materials free, and a town whose reputation does not fall, the other sentences", function()
		local w = expoGame({ falls = false })
		w.factor = 0
		start(w)
		local win = render(w)
		T.eq(hasText(win.content, "鋼鉄"), false); T.eq(hasText(win.content, "今の半分"), false)
		T.eq(hasText(win.content, "建設に必要な資材"), false); T.eq(#win.content.children[2].layout.children, 2)
		T.truthy(hasText(win.content, "間に合わないと、開催は中止になります。"))
	end)

	T.test("expo: one window at a time: the offer waits for the others, the others for the offer", function()
		local w = expoGame()
		local t = w.ui()
		w.R.render("AoM_Button", {})
		t.open("intro")
		for _ = 1, 3 do w.frame() end
		T.eq(added(w), 0)
		t.close("button")
		w.R.runJoins()
		w.frame()
		T.eq(added(w), 1)
		w.R.fire(view.EV_SHOW, { decade = 1980 }); w.R.fire(view.EV_SHOW, { event = "expo_open" }); w.R.fire(view.EV_SHOW, { hint = "rail" })
		T.eq(t.state().popupOpen, false); T.eq(t.state().hintOpen, false)
		-- the train's petition too
		local petition = require "hummer_age_of_mobility::/features/heritage_train/petition.lua"
		w.R.fire(petition.SHOW, { due = true })
		T.eq(added(w, "AoM_Petition"), 0)
	end)

	T.test("expo X10: a paper opens once in its phase, is marked in the save when closed, and the next phase has its own", function()
		local w = expoGame({ phase = "open", opened = at(1965, 3), closesAt = at(1966, 3), visitors = 0, paid = 0, xp = 0, modes = {}, days = { open = { y = 1965, m = 3, d = 1 } }, levelFrom = 5 })
		local t = start(w)
		T.eq(added(w), 0); T.eq(t.state().popupEvent, "expo_open")
		local win = w.R.render("AoM_EraPopup", {})
		for _, m in ipairs(w.R.mounts) do m() end
		win = w.R.render("AoM_EraPopup", {})
		for _, s in ipairs({ "万国博覧会", "万博、開幕！", "Aytownで、門が開く", "これから1年間", "いざ、会場へ！" }) do T.truthy(hasText(win.content, s), s) end
		t.closePopup("button")
		w.R.runJoins()
		for _, c in ipairs(seenCommands(w)) do w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
		T.eq(slice(w, "aom_window").events.expo_open, true)
		for _ = 1, 3 do w.frame() end
		T.eq(t.state().popupOpen, false)
		local r = rec(w)
		r.phase, r.closed, r.how, r.levelTo, r.days.closed = "closed", at(1966, 3), "time", 5, { y = 1966, m = 3, d = 1 }
		w.frame()
		T.eq(t.state().popupEvent, "expo_closed")
	end)

	-- the popup's window as react makes it anew: with the params it was added
	-- with and no state of the one before it; what is drawn first, unmounted
	local function drawn(w)
		local last = w.W.added[#w.W.added]
		if w.drawnOf ~= last then
			w.drawnOf = last
			for key in pairs(w.R.states) do if key:find("^AoM_EraPopup#") then w.R.states[key] = nil end end
			w.R.unmounts = {}
		end
		return w.R.render("AoM_EraPopup", last.params)
	end
	local function mounted(w)
		drawn(w)
		for _, m in ipairs(w.R.mounts) do m() end
		return drawn(w)
	end
	local function testShow(w, ev, values) catchLog(function() w.R.fire(view.EV_SHOW, { event = ev, test = true, sample = true, values = values }) end) end
	local OPEN = { phase = "open", opened = at(1965, 3), closesAt = at(1966, 3), visitors = 0, paid = 0, xp = 0, modes = {}, days = { open = { y = 1965, m = 3, d = 1 } }, levelFrom = 5 }

	T.test("expo: a paper of words has no scroll area and is laid out as the offer; the trains' editions and the decades keep the fixed one", function()
		local w = expoGame({ phase = "declined" })
		start(w)
		for _, key in ipairs(papers.ORDER) do
			testShow(w, key, { town = "Beeford", noStop = true })
			local tree = drawn(w).content
			T.eq(findWidget(tree, "ScrollArea"), nil, key)
			local parts = popParts(tree)
			T.eq(#parts, 4); T.truthy(hasClass(parts[1], "aom-era-head")); T.truthy(hasClass(parts[1].layout.children[2], "aom-pt-heading"))
			T.truthy(hasClass(parts[2], "aom-pt-page")); T.truthy(hasClass(parts[3], "aom-era-sep")); T.truthy(hasClass(parts[4], "aom-era-footer"))
			T.truthy(hasClass(parts[2].layout.children[1], "aom-xt-page-words"))
			local story = parts[2].layout.children[2]
			T.eq(#parts[2].layout.children, 2); T.truthy(hasClass(story, "aom-xt-story"))
			for _, line in ipairs(story.layout.children) do T.eq(line.meta.class, "aom-era-text, font-scale-body") end
			T.truthy(popButton(tree).onClick)
		end
		local extras = require "hummer_age_of_mobility::/features/aom_window/extras.lua"
		local function fixed(tree, key)
			local parts = popParts(tree)
			T.eq(#parts, 4, key); T.eq(parts[2].w, "ScrollArea", key); T.eq(parts[2].meta.class, "aom-era-scroll", key)
			T.truthy(hasClass(parts[1].layout.children[2], "aom-era-heading"), key)
		end
		for _, key in ipairs(extras.ORDER) do
			testShow(w, key)
			local win = mounted(w)
			T.truthy(hasText(win.content, "号外") or win.title == "号外", key)
			fixed(win.content, key)
		end
		w.R.fire(view.EV_SHOW, { decade = 1950, from = 1 })
		fixed(ui.eraPopup(mockBuiltin(), nil, {}), "before its read")
		fixed(mounted(w).content, "1950")
	end)

	T.test("expo: a paper of words is read before its window is added: whole when first drawn; one that cannot be read leaves what is open", function()
		local w = expoGame(OPEN)
		local t = start(w)
		T.eq(#w.W.added, 1)
		local win = drawn(w)
		T.eq(win.title, "号外"); T.truthy(hasText(win.content, "万博、開幕！")); T.truthy(hasText(win.content, "これから1年間"))
		T.eq(hasText(win.content, "…"), false)
		local real = api.gui.fireGuiScriptEvent
		api.gui.fireGuiScriptEvent = function(id, name, p)
			if name == view.EV_READ and p.popup then error("restricted") end
			return real(id, name, p)
		end
		testShow(w, "games_open")
		T.eq(#w.W.added, 1); T.eq(t.state().popupEvent, "expo_open"); T.truthy(hasText(drawn(w).content, "万博、開幕！"))
		api.gui.fireGuiScriptEvent = real
		-- (nor is the open one a test's from then on); asked for again it comes
		-- to the front
		t.openPopup(nil, "expo_open")
		T.eq(#w.W.added, 1); T.eq(t.state().popup.pending, "expo_open")
		T.eq(w.W.frontKey, w.W.added[1].key)
		popButton(drawn(w).content).onClick()
		w.R.runJoins()
		T.eq(#seenCommands(w), 1); T.eq(seenCommands(w)[1].p.event, "expo_open")
	end)

	T.test("expo: a paper that cannot be read is asked for once in a load, not marked: the AoM window still reads, and what is due after it comes", function()
		for _, how in ipairs({ "raises", "nothing" }) do
			-- a rule hint is due too: the player has a rail depot
			local w = expoGame(OPEN, { also = expressF })
			slice(w, "aom_window").hintsOn = true
			api.type.enum.TransportMode = TM
			api.engine.getEntitiesWithComponent = function() return T.mock.userdata({ 1001 }) end
			addDepot(w, 1001, { "TRAIN" })
			local real, asked = papers.popup, 0
			papers.popup = function()
				asked = asked + 1
				if how == "raises" then error("no paper") end
				return nil
			end
			local ok, err = pcall(function()
				local t, shows = nil, 0
				catchLog(function()
					t = start(w)
					for _ = 1, 10 do w.frame() end
				end)
				for _, e in ipairs(w.reactEvents) do if e.name == view.EV_SHOW and e.p.event then shows = shows + 1 end end
				T.eq(asked, 1, how); T.eq(shows, 1, how)
				T.eq(added(w, "AoM_EraPopup"), 0, how); T.eq(t.state().popupOpen, false, how)
				T.truthy(t.read(), "the window's own read")
				T.eq(t.state().hintKey, "rail", how)
				w.R.runJoins()
				T.eq(#seenCommands(w), 0, how)
				-- the next load
				t.reset()
				w.guiState = T.mock.engineState()
				w.gui = w.script()
				papers.popup = real
				t = start(w)
				T.eq(t.state().popupEvent, "expo_open", how)
			end)
			papers.popup = real
			T.truthy(ok, err)
		end
	end)

	T.test("expo: a paper whose window cannot be added is not open: nothing is left waiting for it to close", function()
		local w = expoGame({ phase = "declined" })
		local t = start(w)
		local add = w.W.api.addWindow
		w.W.api.addWindow = function() error("no container") end
		testShow(w, "expo_open")
		T.eq(t.state().popupOpen, false)
		w.W.api.addWindow = add
		testShow(w, "expo_open")
		T.eq(t.state().popupOpen, true)
		-- turned to another: the one before it is gone by then
		w.W.api.addWindow = function() error("no container") end
		testShow(w, "games_open")
		T.eq(t.state().popupOpen, false)
	end)

	T.test("expo: turned to another paper, or from one to a decade or back, the window is made anew; what was seen is marked at the close, nothing else", function()
		local w = expoGame(OPEN)
		local t = start(w)
		T.eq(t.state().popupEvent, "expo_open"); T.eq(#w.W.added, 1)
		local first = drawn(w)
		local gone = w.R.unmounts
		-- the same one again: nothing is made anew
		t.openPopup(nil, "expo_open")
		T.eq(#w.W.added, 1); T.eq(w.W.removed, 0)
		-- words to words
		testShow(w, "games_open", { town = "Beeford" })
		T.eq(#w.W.added, 2); T.eq(w.W.removed, 1); T.truthy(w.W.added[1].key ~= w.W.added[2].key, "else react keeps the window as it stands")
		-- the engine closes the one before it once the next is there
		for _, fn in ipairs(gone) do fn() end
		first.onClose()
		T.eq(t.state().popupOpen, true); T.eq(t.state().popupEvent, "games_open")
		w.R.runJoins()
		T.eq(#seenCommands(w), 0, "not closed by the player")
		T.truthy(hasText(drawn(w).content, "Beeford"))
		-- the same paper with other words
		testShow(w, "games_open", { town = "Beeford", noStop = true })
		T.eq(#w.W.added, 3)
		-- words to a decade
		local second = drawn(w)
		gone = w.R.unmounts
		t.openPopup(1950, nil, true)
		T.eq(#w.W.added, 4); T.eq(w.W.added[4].key, nil); T.eq(w.W.removed, 3)
		for _, fn in ipairs(gone) do fn() end
		second.onClose()
		T.eq(t.state().popupOpen, true); T.eq(t.state().popupDecade, 1950)
		T.truthy(findWidget(mounted(w).content, "ScrollArea"))
		-- a decade to a decade: the same window, as before
		t.openPopup(1940, nil, true)
		T.eq(#w.W.added, 4); T.eq(w.W.removed, 3)
		-- and back
		local third = drawn(w)
		gone = w.R.unmounts
		testShow(w, "games_cancelled", { town = "Beeford" })
		T.eq(#w.W.added, 5)
		for _, fn in ipairs(gone) do fn() end
		third.onClose()
		T.eq(t.state().popupOpen, true)
		w.R.runJoins()
		T.eq(#seenCommands(w), 0)
		popButton(drawn(w).content).onClick()
		T.eq(t.state().popupOpen, false)
		w.R.runJoins()
		local seen = seenCommands(w)
		T.eq(#seen, 1); T.eq(seen[1].p.event, "expo_open", "shown by itself first"); T.eq(seen[1].p.decade, nil)
		for _, c in ipairs(seen) do w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p) end
		T.eq(slice(w, "aom_window").events.games_open, nil); T.eq(slice(w, "aom_window").events.games_cancelled, nil)
		for _ = 1, 3 do w.frame() end
		T.eq(t.state().popupOpen, false, "not again")
	end)

	T.test("expo: the fair's paper and the games', due together: one after the other, each marked for itself", function()
		local w = expoGame(OPEN)
		local r = T.mock.deepcopy(OPEN)
		r.town, r.townName, r.offered, r.opensAt, r.n = 4, "Aytown", at(1960, 1), at(1965, 3), 1
		w.state.data.f.expo.kinds.games = r
		local t = start(w)
		for i, key in ipairs({ "expo_open", "games_open" }) do
			for _ = 1, 2 do w.frame() end
			T.eq(t.state().popupEvent, key); T.eq(#w.W.added, i)
			popButton(drawn(w).content).onClick()
			w.R.runJoins()
			local seen = seenCommands(w)
			T.eq(#seen, i); T.eq(seen[i].p.event, key)
			local c = seen[i]
			w.script().handleEvent(nil, w.state, c.src, c.id, c.name, c.p)
		end
		for _ = 1, 3 do w.frame() end
		T.eq(t.state().popupOpen, false)
	end)

	T.test("expo: the tests of the papers: seen marked only for one that has come", function()
		local w = expoGame({ phase = "cancelled", days = { cancelled = { y = 1965, m = 3, d = 1 } } })
		for _, key in ipairs({ "expo_open", "expo_cancelled" }) do w.script().handleEvent(nil, w.state, "", view.UI_ID, view.EV_SEEN_TEST, { event = key }) end
		local events = slice(w, "aom_window").events or {}
		T.eq(events.expo_open, nil); T.eq(events.expo_cancelled, true)
	end)

	T.test("expo: each paper by the test event, without an event in the save, marking nothing", function()
		local w = expoGame({ phase = "declined" })
		local t = start(w)
		for _, key in ipairs(papers.ORDER) do
			catchLog(function() w.R.fire(view.EV_SHOW, { event = key, test = true, values = { town = "Beeford", noStop = true, fell = false } }) end)
			T.eq(t.state().popupEvent, key)
			w.R.render("AoM_EraPopup", {})
			for _, m in ipairs(w.R.mounts) do m() end
			T.truthy(hasText(w.R.render("AoM_EraPopup", {}).content, "Beeford"), key)
		end
		t.closePopup("button")
		w.R.runJoins()
		T.eq(#seenCommands(w), 0)
	end)

	T.test("expo: the offer's test event: opened without an offer, its buttons and its close tell nobody; else the clicks' ways", function()
		local w = expoGame({ phase = "declined" })
		local t = start(w)
		act(w, { act = "open" })
		T.eq(added(w), 0, "nothing to ask")
		for i, how in ipairs({ "accept", "decline", "close" }) do
			act(w, { act = "open", sample = { town = "Beeford", free = true, still = true } })
			T.eq(added(w), i)
			T.truthy(hasText(render(w).content, "Beefordが開催に名乗り")); T.eq(hasText(render(w).content, "鋼鉄と板"), false)
			w.frame()
			T.truthy(hasText(render(w).content, "Beeford"), "read again the same")
			act(w, { kind = KIND, act = how })
			T.eq(t.offers[KIND].isOpen(), false, how); T.eq(deliver(w), 0, how); T.eq(rec(w).phase, "declined")
		end
		act(w, { act = "open", kind = "opera", sample = true })
		T.eq(added(w), 3)
		w = expoGame()
		start(w)
		act(w, { act = "accept" })
		T.eq(deliver(w), 1); T.eq(rec(w).phase, "prep")
		-- the test tools off: refused
		w = expoGame({ phase = "declined" }, { devOff = true })
		start(w)
		act(w, { act = "open", sample = true })
		T.eq(added(w), 0)
	end)

	T.test("expo: the test hide closes the offer, marking nothing; alone when named", function()
		local w = expoGame()
		local t = start(w)
		w.R.fire(view.EV_HIDE, { petition = true })
		T.eq(t.offers[KIND].isOpen(), true)
		w.R.fire(view.EV_HIDE, { offer = true })
		T.eq(t.offers[KIND].isOpen(), false); T.eq(deliver(w), 0); T.eq(rec(w).seen, nil)
	end)

	T.test("expo X11: the rows on top of the era tab, under the train's; nothing in a released build", function()
		local w = expoGame({ phase = "prep" })
		local t = start(w)
		t.open("era")
		t.read()
		local list = blocks(tabByKey(t.state().snap, "era"), "notice")
		T.eq(#list, 1); T.eq(list[1].text, "万国博覧会（Aytown）：1970年1月に開幕"); T.eq(list[1].lines[1], "会場：未設置。建設メニューから選んでください。"); T.eq(list[1].button, nil)
		w.R.render("AoM_Window", {})
		for _, m in ipairs(w.R.mounts) do m() end
		T.truthy(hasText(w.R.render("AoM_Window", {}).content, "会場：未設置。"))
		-- in the calendar's month, not the default year's
		rec(w).phase, rec(w).closed, rec(w).visitors, rec(w).xp = "closed", at(1964, 4), 5, 50
		t.read()
		T.eq(#blocks(tabByKey(t.state().snap, "era"), "notice"), 1)
		w.month = 4
		t.read()
		T.eq(#blocks(tabByKey(t.state().snap, "era"), "notice"), 0)
		local both = tabByKey(view.snapshot(input({ heritage = { phase = "place", train = {}, given = {} }, expo = { { text = "A" }, { text = "B", warn = "W" } } })), "era").blocks
		T.eq(both[2].text, "A"); T.eq(both[3].text, "B"); T.eq(both[3].warn, "W")
		T.released(function()
			w = expoGame()
			t = start(w)
			T.eq(added(w), 0)
			t.open("era")
			t.read()
			T.eq(#blocks(tabByKey(t.state().snap, "era"), "notice"), 0)
		end)
	end)

	T.test("expo: a row's warning is yellow and under its lines, its button for its own event", function()
		local chosen
		local b = mockBuiltin()
		local snap = view.snapshot(input({ expo = { { text = "A", lines = { "L" }, warn = "W" }, { text = "B", button = "Go", choose = "games" } } }))
		local tree = ui.tabContent(b, snap, tabByKey(snap, "era"), { onChoose = function(k) chosen = k end }, { open = {}, page = 1 })
		local order = {}
		local go
		eachWidget(tree, function(x)
			if x.w == "TextView" and (x.text == "A" or x.text == "L" or x.text == "W") then order[#order + 1] = x.text T.eq(hasClass(x, "aom-notice-warn"), x.text == "W") end
			if x.w == "Button" and x.content and x.content.text == "Go" then go = x end
		end)
		T.eq(table.concat(order), "ALW")
		go.onClick()
		T.eq(chosen, "games")
	end)

	T.test("expo: the papers' words fit their page in every language at every text size", function()
		local widths = require("hummer_age_of_mobility::/features/aom_window/text_width.lua")
		for _, lang in ipairs(require("hummer_age_of_mobility::/core/l10n.lua").LANGS) do
			for _, k in ipairs(kinds.LIST) do
				for _, paper in ipairs({ "open", "closed", "cancelled" }) do
					local p = papers.popup({ lang = lang, title = "", event = k.id .. "_" .. paper, test = {}, live = function() return {} end, dateText = function() return "" end })
					T.truthy(widths.px(p.paper.headline, lang, 34) * 1.05 <= 524, lang .. ": " .. p.paper.headline)
				end
				local o = papers.offer(k, papers.sampleOffer(k, {}), { lang = lang })
				T.truthy(widths.px(o.head, lang, 34) * 1.05 <= 524, lang .. ": " .. o.head)
			end
		end
	end)
end
