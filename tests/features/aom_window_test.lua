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
		moveSingletonWindowToFront = function() W.front = W.front + 1 end,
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

-- the town table of a tab: the last table (this game's values come after
-- the rules' tables)
local function townTable(tab)
	local t = blocks(tab, "table")
	return t[#t]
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

T.test("decades: from the save's first decade to this year's, in the written range", function()
	local function list(s, y)
		return table.concat(view.decades(s, y, texts, region), ",")
	end
	T.eq(list({ recordedYear = 1903 }, 1934), "1900,1910,1920,1930")
	T.eq(list(nil, 1934), "1930", "no record: the current decade")
	T.eq(list({}, 1934), "1930")
	T.eq(list({ recordedYear = 1903 }, nil), "", "no year: none")
	T.eq(list({ recordedYear = 1700 }, 1910), "1900,1910", "clamped to the first written decade")
	T.eq(list({ recordedYear = 2020 }, 2070), "2020,2030", "nothing after the last written decade")
	T.eq(list({ recordedYear = 2040 }, 2070), "", "a record past the 2030s: nothing to read again")
	T.eq(list({ recordedYear = 1950 }, 1934), "1930", "a record from the future (odd save) gives now")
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
	-- index here: era_and_region, passenger_speed_xp, rank_fare_off (off)
	T.eq(table.concat(keys, ","), "intro,speed,growth,economy,era")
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
	T.eq(table.concat(keys, ","), "intro,speed,pollution,growth,economy,era")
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
	T.truthy(s:find("12か月", 1, true) and s:find("経験値は最大で ×1.5", 1, true), s)
	-- the table's value with its decimal (1950 Europe: 3.8 / 7.9), not a
	-- whole km/h that hides the decade's step
	-- between towns only (D-20261126-04)
	T.truthy(s:find("今年の期待速度（市外）: 7.9 km/h", 1, true), s)
	T.eq(s:find("3.8 km/h", 1, true), nil, "no in-town value")
	T.truthy(s:find("値のある町はありません", 1, true), "no history: no table")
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

T.test("snapshot: speed rows from passenger_speed_xp's history, best multiplier first, names from the towns", function()
	local hist = {
		["10"] = { i = { { 10, 15 } }, o = {} },                -- in town only (an older save's): no row
		["20"] = { i = { { 40, 40 } }, o = { { 40, 80 } } },    -- 2.0 between towns
		["40"] = { o = { { 30, 36 } } },                        -- 1.2 between towns
		["30"] = "odd",
	}
	local snap = view.snapshot(input({
		psx = { hist = hist },
		towns = { { id = 10, name = "Aberg" } },
		nameOf = function(id) return "town" .. tostring(id) end,
	}))
	local tb = blocks(tabByKey(snap, "speed"), "table")[2]
	T.truthy(tb, "a table after the car table")
	-- town, ratio between towns, multiplier: no in-town column (D-20261126-04)
	T.eq(table.concat(tb.header, ","), "町,期待速度の何倍,経験値の倍率")
	T.eq(tb.rows[1][1], "town20", "the larger multiplier between towns first")
	T.eq(tb.rows[1][2], "2.00")
	T.eq(tb.rows[1][3], string.format("x%.2f", psxModel.multiplier(psxModel.mean(hist["20"].o))))
	T.eq(tb.rows[2][1], "town40")
	T.eq(tb.rows[2][2], "1.20")
	for _, r in ipairs(tb.rows) do
		T.eq(#r, 3)
		T.eq(r[3]:find("/", 1, true), nil, "one multiplier")
	end
	T.eq(#tb.rows, 2, "the in-town-only town and the odd entry are skipped")
	-- English: the same three columns
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end,
		psx = { hist = hist }, towns = { { id = 10, name = "Aberg" } }, nameOf = function(id) return "town" .. tostring(id) end }))
	T.eq(table.concat(blocks(tabByKey(en, "speed"), "table")[2].header, ","), "Town,Times expected speed,Experience multiplier")
end)

T.test("snapshot: growth rows: level, lowest rating, demands; columns nobody has are dropped", function()
	local ratingName = function(r) return "R:" .. r.key end
	local towns = {
		{ id = 1, name = "A", level = 7, ratings = { urban_care = 0.9, noise = 0.4, pollution = 0.8 }, demands = 5 },
		{ id = 2, name = "B", level = 12, ratings = { traffic_congestion = 0.25 }, demands = 7 },
		{ id = 3, name = "C" },
	}
	local snap = view.snapshot(input({ isOn = function() return true end, towns = towns, ratingName = ratingName }))
	local tb = townTable(tabByKey(snap, "growth"))
	T.eq(#tb.header, 4)
	T.eq(tb.rows[1][1], "B", "highest level first")
	T.eq(tb.rows[1][3], "R:traffic_congestion 25%")
	T.eq(tb.rows[2][3], "R:noise 40%")
	T.eq(tb.rows[2][4], "5")
	T.eq(tb.rows[3][2], "—")
	-- no demand counts anywhere: that column goes
	local noDemand = { { id = 1, name = "A", level = 3, ratings = { noise = 0.5 } } }
	tb = townTable(tabByKey(view.snapshot(input({ isOn = function() return true end, towns = noDemand })), "growth"))
	T.eq(#tb.header, 3)
	T.eq(tb.rows[1][3], "騒音 50%", "fallback rating name")
	-- pollution tab: the towns' ratings only, worst first (the rating is
	-- vanilla's measure, D-20261118-01: no homes' dB column any more, even
	-- from a slice an older version saved)
	local polTowns = { { id = 1, name = "A", ratings = { pollution = 0.8 } }, { id = 2, name = "B", ratings = { pollution = 0.3 } },
		{ id = 3, name = "C" }, { id = 4, name = "D", ratings = { pollution = 0 / 0 } } }
	local p = view.snapshot(input({ isOn = function() return true end, towns = polTowns,
		epr = { towns = { ["1"] = { db = 66.4 }, ["9"] = { db = 70 } } } }))
	tb = townTable(tabByKey(p, "pollution"))
	T.eq(#tb.header, 2)
	T.eq(#tb.rows, 2, "a town without a rating (or NaN) is left out")
	T.eq(tb.rows[1][1], "B"); T.eq(tb.rows[1][2], "30%")
	T.eq(tb.rows[2][1], "A"); T.eq(tb.rows[2][2], "80%")
	-- many towns: capped, the rest counted
	local many = {}
	for i = 1, view.MAX_ROWS + 5 do many[i] = { id = i, name = "T" .. i, level = i } end
	tb = townTable(tabByKey(view.snapshot(input({ isOn = function() return true end, towns = many })), "growth"))
	T.eq(#tb.rows, view.MAX_ROWS)
	T.truthy(tb.more:find("5", 1, true))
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
	T.truthy(all:gsub("\n", ""):find("「期待速度と速達性」のタブ", 1, true), "the era tab points to the table")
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
	T.truthy(hasText(tree, "家から目的地まで。歩く時間と待つ時間も入ります"), "speed tab text")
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
		getCargoSupplyDemands = function(town)
			return { residential = {}, commercial = T.mock.userdata({ { cargoTypeId = 1 }, { cargoTypeId = 2 } }), industrial = { { cargoTypeId = 2 } } }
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
	T.eq(tb.rows[1][1], "e6"); T.eq(tb.rows[1][2], "6")
	T.eq(tb.rows[1][3], "—", "its ratings failed, the rest is there")
	T.eq(tb.rows[1][4], "2", "two cargo types (userdata list read by index)")
	T.eq(tb.rows[2][3], "騒音 30%")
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
	-- the towns' table only (the building level table went with the town
	-- buildings' pollution, D-20261119-02)
	local pt = blocks(tabByKey(snap, "pollution"), "table")
	T.eq(#pt, 1, "the towns")
	local tb = pt[1]
	T.eq(#tb.header, 2, "the town and its rating, the exposure rating off or on")
	-- intro paragraphs: only with their features in the index
	local only = view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" or id == "era_and_region" then return true end end }))
	local et = tabByKey(only, "era")
	-- recorded at the start; a change mid-game is not supported, so not
	-- told (D-20261126-16)
	local s = tabText(et)
	T.truthy(s:find("決まり、記録されます", 1, true), s)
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
	T.eq(tb.rows[1][3], "騒音 30%", "English key for a Japanese player: fallback")
	_G._ = function(k) return k == "Noise" and "ノイズ" or k end
	live.resetCache()
	tb = townTable(tabByKey(t.read(), "growth"))
	T.eq(tb.rows[1][3], "ノイズ 30%")
	-- the ratings table names them the same way
	T.eq(blocks(tabByKey(t.read(), "growth"), "table")[1].rows[5][1], "ノイズ")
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
	T.truthy(hasText(tree, "1900〜2030年代"))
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
	T.eq(n1.children[1].meta.enabled, false, "no page before the first")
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
	T.eq(n3.children[3].meta.enabled, false)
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
	for _, needle in ipairs({ "期待速度より速く着くと", "住民の感度が時代と文化圏で上がります", "運び出すほど自動で大きくなり（その速さは設定で選べます。初期設定はバニラと同じ）", "Lv12", "文化圏", "専用のポップアップ", "AoM ボタン", "オン／オフ" }) do
		T.truthy(s:find(needle, 1, true), needle)
	end
	T.eq(s:find("敵は自家用車", 1, true), nil, "no tagline")
	-- off: the paragraph goes, the rule tab still lists the feature as off
	local someOff = view.snapshot(input({ isOn = function(id)
		if id == "passenger_speed_xp" or id == "exposure_pollution_rating" then return false end
		return true
	end }))
	s = all(someOff)
	T.eq(s:find("期待速度より速く着くと", 1, true), nil)
	T.eq(s:find("住民の感度が時代と文化圏で上がります", 1, true), nil)
	T.truthy(s:find("運び出すほど自動で大きくなり（その速さは設定で選べます。初期設定はバニラと同じ）", 1, true))
	T.eq(blocks(tabByKey(someOff, "speed"), "feature")[1].state, "オフ")
	-- every feature of page 2 off: two pages
	local only = view.snapshot(input({ isOn = function(id) if id == "aom_window" then return true end return false end }))
	T.eq(#only.tabs[1].pages, 2)
	T.eq(only.tabs[1].pages[2].label, "2 / 2")
	T.truthy(pageText(only.tabs[1].pages[2]):find("どこを見ればよいか", 1, true))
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

T.test("welcome: strings, odd events: seen with the welcome only, closed is not taken back by shown", function()
	T.truthy(f.strings.tab_intro and f.strings.intro_p1_heading and f.strings.intro_p2_1_cond and f.strings.intro_p2_1_res and f.strings.intro_p3_3)
	T.eq(f.strings.intro_p2_1_res.needs, nil, "only ja / en")
	T.eq(f.strings.intro_p2_1_res.item, nil)
	T.eq(#T.registry.validate(f, "aom_window"), 0)
	for k, v in pairs(f.strings) do
		if k:find("^intro_") then
			-- intro_p2_1 names the car spread on purpose: the expected speed rises with it (D-20261117-07)
			if k ~= "intro_p2_1_res" then T.eq((v.ja .. v.en):find("自家用車", 1, true), nil, k) end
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
		if k:find("^intro_") then T.eq(v.en:lower():find("beat", 1, true), nil, k) end
	end
	-- the era paragraph holds whatever the notice setting is: the tab, and the setting
	T.truthy(f.strings.intro_p2_10_res.ja:find("専用のポップアップで開きます", 1, true))
	T.truthy(f.strings.intro_p2_10_res.ja:find("「時代と文化圏」のタブの年代のボタン", 1, true))
	T.eq(f.strings.intro_p2_10_res.ja:find("ウィンドウ", 1, true), nil, "the popup is not the window")
	T.truthy(f.strings.intro_p2_10_res.ja:find("設定で選べます", 1, true))
end)

------------------------------------------------------------------------
-- why paragraphs, wording, the building level table
------------------------------------------------------------------------

T.test("economy hints: the mod's added costs are not in a line's balance, while one of their features is in the index", function()
	-- no subsidy in it (transit_subsidy is off and hidden, D-20261126-21)
	local want = "この MOD の上乗せの費用は、輸送手段別に記帳されます。路線ごとの収支には入りません（財務の画面には入ります）。"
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
	-- the last hint: the earlier hints keep their string keys
	T.eq(all[#all], want)
	T.eq(tabs.strings().tab_economy_hint3.ja, want)
	-- "輸送手段別": "段ごと" is a banned word (the wording test below)
	T.eq(want:find("段ごと", 1, true), nil)
	T.truthy(tabs.strings().tab_economy_hint3.en:find("not in a line's balance", 1, true))
	T.eq(tabs.strings().tab_economy_hint3.en:find("subsid", 1, true), nil)
	T.eq(has(hints(function(x) if x == "transit_subsidy" then return true end return nil end)), false, "transit_subsidy alone: not one of them")
	for _, id in ipairs({ "price_index", "vehicle_aging" }) do
		T.truthy(has(hints(function(x) if x == id then return false end return nil end)), id .. " alone (even off)")
	end
	T.eq(has(hints(function(x) if x == "rank_fare_off" then return true end return nil end)), false, "none of them in the index")
end)

T.test("parts: each rule tab reads background, rules, values, hints, then its features; a part with nothing goes", function()
	local all = view.snapshot(input({ isOn = function() return true end, year = 1955,
		models = { speed = psxModel } }))
	local headings = { speed = "この MOD での決まり", pollution = "この MOD での決まり", growth = "この MOD での決まり", economy = "この MOD での決まり", era = "この MOD での決まり" }
	for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
		local tab = tabByKey(all, key)
		-- the part headings in their order
		local hs = {}
		for _, b in ipairs(blocks(tab, "h")) do hs[#hs + 1] = b.text end
		local order = table.concat(hs, "|")
		local want = "背景|" .. headings[key] .. "|今のゲームでの値（1955年）|" .. (key == "era" and "時代紹介|" or "") .. (key == "era" and "" or "ヒント|") .. "この画面の機能"
		T.eq(order, want, key)
		T.eq(tab.blocks[1].kind, "h", key .. ": the background's heading first")
		T.eq(tab.blocks[2].kind, "sub", key .. ": then the background's first small heading")
		T.eq(tab.blocks[3].kind, "why", key .. ": then a why paragraph")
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
		T.truthy(nowAt and lastRule < nowAt, key .. ": rules before the values")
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
	-- the ratings table: what lowers each in vanilla, "—" where this mod does nothing (J-13)
	local rt = blocks(tabByKey(snap, "growth"), "table")[1]
	T.eq(table.concat(rt.header, ","), "評価,下げるもの（バニラ）,この MOD では")
	T.eq(#rt.rows, 6)
	T.eq(rt.rows[3][1], "幸福度（住民の満足）"); T.eq(rt.rows[3][3], "—", "vanilla's happiness rating as it is (D-20261117-24)")
	T.eq(rt.rows[4][3], "—", "vanilla's delivery rating as it is (D-20261117-08)")
	T.eq(rt.rows[6][3], "感度が時代と文化圏で上がる")
	T.eq(rt.rows[1][2], "町の幹線を断つ・建物を撤去する")
	-- the exposure rating off: "—" there too
	local eprOff = view.snapshot(input({ isOn = function(id) if id == "exposure_pollution_rating" then return false end return true end }))
	T.eq(blocks(tabByKey(eprOff, "growth"), "table")[1].rows[6][3], "—")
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
		T.eq(blocks(g, "h")[1].text, "この MOD での決まり", "no background heading over nothing")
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
	T.truthy(f.strings.tab_growth_g1.ja:find("（バニラ）", 1, true))
	T.truthy(ruleText(tabByKey(all, "growth"), "late_level_demands"):find("バニラはLv11で止まります", 1, true))
	-- J-3: "the same as vanilla", "vanilla's value"; never "as it is in vanilla"
	T.truthy(ruleText(tabByKey(all, "pollution"), "industry_auto_extend_off"):find("産業の閉鎖→バニラと同じく起きます", 1, true))
	T.truthy(ruleText(tabByKey(all, "economy"), "vehicle_lifespans"):find("トラム→耐用年数は、バニラの値を使います", 1, true))
	for k, v in pairs(f.strings) do
		for _, w in ipairs({ "バニラのまま", "バニラどおり", "評価します", "段階", "段ごと" }) do
			T.eq(v.ja:find(w, 1, true), nil, k .. ": " .. w)
		end
		T.eq(v.ja:find("取り壊", 1, true), nil, k .. ": 撤去")
		T.eq(v.ja:find("物資", 1, true), nil, k .. ": 貨物")
	end
	T.truthy(f.strings.intro_p1_3.ja:find("バニラとの違い", 1, true))
	T.truthy(f.strings.tab_speed_r2_res.ja:find("家から目的地まで", 1, true))
	T.truthy(f.strings.intro_p2_1_res.ja:find("期待速度より速く着くと", 1, true))
	-- J-9: what the speed is compared with, said in the bonus rows
	T.truthy(f.strings.tab_speed_r6_cond.ja:find("期待速度より速い町", 1, true), "J-9")
	-- the rating is vanilla's again (D-20261118-01): the rule says so, nothing says homes breathe it
	T.truthy(ruleText(tabByKey(all, "pollution"), "exposure_pollution_rating"):find("バニラと同じく、町の範囲の公害の総量で決まります", 1, true))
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

-- the speed tab's car table (after its heading) and the blocks around it
local function carTab(extra)
	local sp = tabByKey(view.snapshot(input(extra)), "speed")
	for idx, b in ipairs(sp and sp.blocks or {}) do
		if b.kind == "sub" and (b.text == "ゲーム中に各時代に登場する自家用車" or b.text == "Cars in the game by decade") then
			local t = sp.blocks[idx + 2]
			return (t and t.kind == "table") and t or nil, sp.blocks[idx + 1], sp
		end
	end
	return nil, nil, sp
end

local CAR_ENTRIES = {
	{ year = 0, speed = 15 / 3.6, name = "Cart" },
	{ year = 1900, speed = 17 / 3.6, name = "Coach" },
	{ year = 1915, speed = 30 / 3.6, name = "Model T" },
	{ year = 1918, speed = 25 / 3.6, name = "Slow T" },
	{ year = 1958, speed = 87 / 3.6, name = "Beetle" },
	{ year = 1958, speed = 95 / 3.6, name = "Fast MOD" },
	{ year = 2002, speed = 120 / 3.6, name = "Modern" },
}

T.test("car table: every car of a decade by year, the same in every region; none read: a line, no table", function()
	T.truthy(psxModel.useCarEntries(CAR_ENTRIES))
	local ok, err = pcall(function()
		local t, note = carTab({ year = 1915, era = { region = "europe" } })
		T.eq(table.concat(t.header, ","), "年代,車,最高速度,登場年")
		local flatRows = {}
		for _, r in ipairs(t.rows) do flatRows[#flatRows + 1] = table.concat(r, ",") end
		T.eq(table.concat(flatRows, ";"), table.concat({
			"     1900年代,Cart,15 km/h,-", ",Coach,17 km/h,1900",
			"→ 1910年代,Model T,30 km/h,1915", ",Slow T,25 km/h,1918",
			"     1950年代,Fast MOD,95 km/h,1958", ",Beetle,87 km/h,1958",
			"     2000年代,Modern,120 km/h,2002" }, ";"), "all cars of a decade; decades without a new car have no row")
		local n = note.text:gsub("\n", "")
		T.truthy(n:find("期待速度は、車の普及の時期を参考に別に決めた表の値です", 1, true), n)
		T.truthy(n:find("すべて", 1, true), n)
		for _, w in ipairs({ "から計算", "から決め", "で決まります", "本体" }) do T.eq(n:find(w, 1, true), nil, w) end
		-- every region: the same table; the expected table is the region's
		local function flat(x) local o = {} for _, r in ipairs(x.rows) do o[#o + 1] = table.concat(r, ",") end return table.concat(o, ";") end
		for _, r in ipairs(region.REGIONS) do
			T.eq(flat(carTab({ year = 1915, era = { region = r } })), flat(t), r)
		end
		T.truthy(flat(expectedTab({ year = 1934, era = { region = "japan" } })) ~= flat(expectedTab({ year = 1934, era = { region = "north_america" } })))
		-- many cars in one decade (MOD cars): all of them, none cut
		local many = {}
		for k = 1, 12 do many[k] = { year = 1930 + k % 10, speed = (40 + k) / 3.6, name = "m" .. k } end
		T.truthy(psxModel.useCarEntries(many))
		local mt = carTab({ year = 1934 })
		T.eq(#mt.rows, 12)
		T.eq(mt.rows[1][1], "→ 1930年代"); T.eq(mt.rows[12][1], "")
		T.eq(mt.rows[1][4], "1930"); T.eq(mt.rows[12][4], "1939")
		T.truthy(psxModel.useCarEntries(CAR_ENTRIES))
		-- after the expected table
		local _, _, sp = carTab({ year = 1934 })
		local _, _, eidx = expectedTab({ year = 1934 })
		local cidx
		for i, b in ipairs(sp.blocks) do if b.kind == "sub" and b.text == "ゲーム中に各時代に登場する自家用車" then cidx = i end end
		T.truthy(cidx > eidx)
		-- English
		local en = carTab({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, year = 1934 })
		T.eq(table.concat(en.header, ","), "Decade,Car,Top speed,From")
		-- a failing car function, or odd groups: the line, no table
		for _, f in ipairs({ function() error("no data") end, function() return { 5, { decade = 1900, cars = { { name = "x" } } } } end }) do
			local bad = setmetatable({ carsByDecade = f }, { __index = psxModel })
			local bt, bn = carTab({ models = { speed = bad } })
			T.eq(bt, nil); T.eq(bn.text, "ゲームの自家用車のデータをまだ読めていません。")
		end
		-- a model without cars: no car table at all, the expected table stays
		local noCar = setmetatable({ carsByDecade = false }, { __index = psxModel })
		T.eq(carTab({ models = { speed = noCar } }), nil)
		T.truthy(expectedTab({ models = { speed = noCar } }))
	end)
	psxModel.useCarEntries(nil)
	assert(ok, err)
	-- nothing read from the game (only the design's fallback figures): the line
	T.eq(psxModel.currentEntries, nil)
	local t, note = carTab({ year = 1934 })
	T.eq(t, nil, "the fallback figures are not the game's cars")
	T.eq(note.text, "ゲームの自家用車のデータをまだ読めていません。")
end)

T.test("expected table: odd models leave the table out, no error", function()
	-- no expectedTable, a failing one, an empty one: no table, the tab still there
	for _, m in ipairs({ { expected = psxModel.expected }, setmetatable({ expectedTable = function() error("x") end }, { __index = psxModel }),
		setmetatable({ expectedTable = function() return {} end }, { __index = psxModel }) }) do
		local tb, sp = expectedTab({ models = { speed = m } })
		T.eq(tb, nil); T.truthy(sp)
		T.eq(carTab({ models = { speed = m } }), nil, "no car table without the expected one")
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
	for _, w in ipairs({ "庶民に普及", "10年ごと", "北米 → 欧州 → 日本", "最後はどの文化圏も同じ値", "高速道路と高速鉄道が当たり前" }) do
		T.truthy(tab:find(w, 1, true), w)
	end
	T.truthy(f.strings.tab_speed_why2.ja:find("道路の制限速度の移り変わりを参考にしました", 1, true))
	-- why trips within a town are not rated (S-B2, D-20261126-04): the stops,
	-- not "no call for speed in town" nor the old in-town ceiling
	T.eq(tab:find("ニーズはない", 1, true), nil)
	T.eq(tab:find("1920年ごろから", 1, true), nil)
	T.truthy(tab:find("停留所の間が短い", 1, true))
	T.truthy(tab:find("町と町の間の移動だけ", 1, true))
	-- the tab's own background says why, the rows say how (J-14): the
	-- order, the end values and the ceiling are rows, not in the paragraphs
	for _, k in ipairs({ "why1", "why2" }) do
		local t = f.strings["tab_speed_" .. k]
		for _, w in ipairs({ "頭打ち", "北米", "同じ値", "乗り換え" }) do T.eq(t.ja:find(w, 1, true), nil, k .. ": " .. w) end
	end
	local en1 = tabText(tabByKey(en, "speed"))
	-- (S-B2 no longer says the in-town value "levels off": D-20261126-04)
	for _, w in ipairs({ "Stops are close together", "only trips between towns", "North America first", "same values" }) do T.truthy(en1:find(w, 1, true), w) end
	-- the source the window reads from: no road table nor factors in the model
	T.eq(psxModel.ROAD_SPEEDS, nil)
	T.eq(psxModel.TUNING.factorTown, nil); T.eq(psxModel.TUNING.factorIntercity, nil)
end)

-- people_happiness_off was taken out (D-20261117-24): the vanilla resident
-- happiness rating applies, passenger_speed_xp only adds a reward
T.test("growth tab: no people_happiness_off line; vanilla's happiness rating is told in the ratings table", function()
	local snap = view.snapshot(input({ isOn = function() return true end }))
	local g = tabByKey(snap, "growth")
	for _, b in ipairs(blocks(g, "feature")) do T.truthy(b.name ~= "名前:people_happiness_off") end
	T.eq(f.strings.tab_growth_people_happiness_off, nil)
	local t = tabText(g)
	T.truthy(t:find("幸福度（住民の満足） 遅れと、駅での2分を超える待ち —", 1, true), t)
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
	for _, w in ipairs({ "最低距離（750m）", "一律の額", "バニラと同じく距離に比例します", "一律の額は付きません", "乗り換えるたびに払います", "物価指数に連動" }) do
		T.truthy(text:find(w, 1, true), w .. ": " .. text)
	end
	T.eq(text:find("{1}", 1, true), nil)
	-- next to rank_fare_off, in the order of the tab's list
	T.truthy(featureBlock(eco, "rank_fare_off"))
	-- English
	local enRows = {}
	for _, rr in ipairs(ruleRows(tabByKey(snapWith(function() return true end, "en"), "economy"), "city_flat_fare")) do enRows[#enRows + 1] = rr.text end
	local en = table.concat(enRows, " | "):lower()
	for _, w in ipairs({ "minimum distance (750 m)", "flat amount", "as in vanilla, the fare follows the distance", "no flat amount is added", "every change", "price index" }) do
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

-- integrate3: aom_window.lua hands view.popup the factor express_fare
-- rated with (its saved slice th.coef), not what this GUI reads of the
-- setting; a factor other than the default shows other numbers
T.test("popup in the game: express_fare's line uses the factor of its saved slice", function()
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
	T.truthy(t:find("90 → 105km/h", 1, true), t)
	T.eq(t:find("72 → 84km/h", 1, true), nil, "not the default factor")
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
	T.eq(c.W, 500); T.eq(c.H, 170, "the chart's box: two side by side in the large window")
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
		T.eq(c.size[1], 1100); T.eq(c.size[2], f[2]); T.eq(c.minSize[2], c.maxSize[2])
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
	local scroll = rules["Window!aom-window ScrollArea!aom-scroll"]
	local pad = rules["Window!aom-window !aom-page"].padding
	-- inner width: the scroll area less the page's left / right padding and the 8 px scroll bar
	local inner = scroll.size[1] - pad[2] - pad[4] - 8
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
				if not (cls:find("^aom%-cell") or cls:find("^aom%-ch%-") or cls == "aom-page-count" or cls == "aom-on" or cls == "aom-off" or cls == "aom-header-title" or cls == "aom-tab" or cls == "aom-rule-arrow") then
					local r = rules["Window!aom-window TextView!" .. cls]
					T.truthy(r and r.textAutoWrap == true, tab.key .. ": " .. cls .. " wraps")
				end
			end
			local btn = inButton or t.w == "Button" or t.w == "ToggleButtonGroup"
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
		find = function(n) got.find = n return 7 end,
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
	T.eq(h.w, 2072); T.eq(h.h, 710)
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
	T.truthy(ruleText(pol, "emission_factors"):find("公害対策が決め", 1, true), "emission_factors: no 'all 1 for now' left")
	-- J-2: the upgrades under small headings of their own
	-- (as base's folds, one per group: the UI review 22)
	local subs = {}
	for _, x in ipairs(blocks(pol, "more")) do subs[#subs + 1] = x.title end
	local st = table.concat(subs, "|")
	for _, w in ipairs({ "産業の公害対策", "増産", "在庫の増強", "取引量（増産のレベル）" }) do T.truthy(st:find(w, 1, true), w) end
	local why = {}
	for _, p in ipairs(blocks(pol, "why")) do why[#why + 1] = p.text end
	-- the "does not thin out industries" note was dropped: a disclaimer of
	-- something the mod does not do read as noise
	T.eq(table.concat(why, "\n"):find("産業を減らしたりはしません", 1, true), nil, "no thin-out note")
	local econ = tabByKey(snap, "economy")
	T.truthy(ruleText(econ, "price_index"):find("バニラの建設費との差額を請求", 1, true), "price_index rows: the builds' difference")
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
	-- 30x15 in a 32x32 button whose padding leaves room for it
	local rules = windowCss()
	local r = rules["R::AoM_Button ImageView!aom-button-logo"]
	T.eq(r.size[1], 30); T.eq(r.size[2], 15)
	T.eq(r.maxSize[1], 30); T.eq(r.maxSize[2], 15)
	local b = rules["R::AoM_Button ToggleButton!aom-button"]
	T.truthy(b.size[1] - b.padding[2] - b.padding[4] >= 30, "wide enough inside")
	T.truthy(b.size[2] - b.padding[1] - b.padding[3] >= 15, "high enough inside")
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

T.test("economy tab: the price index line and rank_fare_off say how AoM reads vanilla's inflation setting", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end, featureName = function(id) return T.feature(id).name end,
			optionLabel = function() return "60,000" end }))
		local eco = tabByKey(snap, "economy")
		local pi = ruleText(eco, "price_index")
		-- the core's explanation in 0c's two rows (how it is used, where it is set)
		local how = lang == "ja" and "この MOD では、物価と賃金の上がる速さとして使います（バニラのランクによる運賃の減額は、この MOD が止めています）"
			or "This mod uses it as the speed at which prices and wages rise (it stops vanilla's rank-based fare cut)"
		local where = lang == "ja" and "ゲームプレイ設定の「経済」の欄。難易度を選ぶと、それに合わせて決まります" or "Under Economy in the gameplay settings; choosing a difficulty sets it too"
		T.truthy(pi:find(how:gsub("%s", ""), 1, true), lang .. ": how the setting is used")
		T.truthy(pi:find(where:gsub("%s", ""), 1, true), lang .. ": where it is set")
		T.eq(pi:find("AoM", 1, true), nil, lang .. ": this mod, not AoM (0c, 17)")
		-- every level's rates: the table, in vanilla's own names (J-4)
		local it
		for _, x in ipairs(blocks(eco, "table")) do if #x.rows == #P.LEVELS and x.header[2] == (lang == "ja" and "物価（年）" or "Prices (a year)") then it = x end end
		T.truthy(it, lang .. ": the inflation table")
		for i, l in ipairs(P.LEVELS) do
			local r = P.rates(i)
			T.eq(table.concat(it.rows[i], ","), table.concat({ l[lang], P.percent(r.price), P.percent(r.wage) }, ","))
		end
		local rf = ruleText(eco, "rank_fare_off")
		T.truthy(pi:find(lang == "ja" and "「インフレ」" or "\"Inflation\"", 1, true), lang .. ": the rows name the setting")
		T.truthy(rf:find(lang == "ja" and "両方に効きます" or "drivesbothvanilla", 1, true), lang .. ": off, both")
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

T.test("era popup: the inflation line in the save's first introduction only, with the level in use", function()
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
	local want = "インフレ：とても高い。物価は年2.1%、賃金は年3.5%上がります。"
	T.truthy(popupText(1900, 1900, true, P.rates(5)):find(want, 1, true), "1900 start, 1900s")
	T.eq(popupText(1900, 1900, true, P.rates(5)):find(P.EXPLAIN.ja:gsub("%s", ""), 1, true), nil, "without the explanation")
	T.eq(popupText(1910, 1900, true, P.rates(5)):find("インフレ：", 1, true), nil, "not in the next decade")
	-- a 1905 start gets its first introduction in the 1910s (logic.checkDecade)
	T.truthy(popupText(1910, 1905, true, P.rates(5)):find(want, 1, true), "1905 start, 1910s")
	T.eq(popupText(1900, 1905, true, P.rates(5)):find("インフレ：", 1, true), nil, "1905 start, 1900s read again")
	T.truthy(popupText(1950, 1950, true, P.rates(nil)):find("インフレ：普通。物価は年1.5%", 1, true), "unreadable: normal")
	-- none: no rates to give
	T.truthy(popupText(1900, 1900, true, P.rates(1)):find("インフレ：なし。物価と賃金は上がりません。", 1, true), "none")
	T.eq(popupText(1900, 1900, false, P.rates(5)):find("インフレ:", 1, true), nil, "price_index off")
	T.eq(popupText(1900, nil, true, P.rates(5)):find("インフレ:", 1, true), nil, "no record yet")
	T.eq(popupText(1900, 1900, true, nil):find("インフレ:", 1, true), nil, "no rates")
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
	T.truthy(f.strings.intro_p2_1_res.ja:find("時代と文化圏で決まり", 1, true))
	T.truthy(f.strings.intro_p2_1_res.en:find("the era and the cultural region", 1, true))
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
	T.eq(eco["今年の物価指数"], string.format("×%.2f", priceM.priceAt(1975, priceM.rates(3))))
	T.eq(eco["今年の人件費指数"], string.format("×%.2f", priceM.wageAt(1975, priceM.rates(3))))
	T.eq(eco["今年の物価指数"], "×3.05", "1.5% a year for 75 years")
	-- no subsidy share even with transit_subsidy on and its module handed
	-- in: it is kept out of the window (D-20261126-21)
	T.eq(eco["今年の補助の割合"], nil)
	for _, t in ipairs(snap.tabs) do
		local v = valuesOf(t)
		T.eq(v and v["今年の補助の割合"], nil, "subsidy: " .. t.key)
	end
	T.eq(valueIn(snap, EXPRESS_VALUE), "特急 64 km/h・急行 51 km/h（1975年の判定）")
	-- the floor (express_fare, D-20261117-59): its numbers, and said
	local floorSnap = view.snapshot(input({ isOn = function() return true end, year = 1902, era = era,
		inflation = priceM.rates(3), express = { th = { car = 17, coef = 0.8, limited = 50, express = 40, floor = true, year = 1902 } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(floorSnap, EXPRESS_VALUE), "特急 50 km/h・急行 40 km/h（1902年の判定・下限）")
	local floorNoYear = view.snapshot(input({ isOn = function() return true end, year = 1902, era = era,
		inflation = priceM.rates(3), express = { th = { limited = 50, express = 40, floor = true } },
		models = { speed = psxModel, exposure = exposureM, subsidy = subsidyM } }))
	T.eq(valueIn(floorNoYear, EXPRESS_VALUE), "特急 50 km/h・急行 40 km/h（下限）")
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
	T.truthy(hasText(tree, "今年の物価指数") and hasText(tree, "×3.05"))
	local found
	eachWidget(tree, function(t) if t.w == "TextView" and classesOf(t)[1] == "aom-value" then found = true end end)
	T.truthy(found)
	-- English
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end,
		isOn = function() return true end, year = 1975, era = era, inflation = priceM.rates(3),
		express = { th = { limited = 64, express = 51 } }, models = { exposure = exposureM, subsidy = subsidyM } }))
	local ee = valuesOf(tabByKey(en, "economy"))
	T.eq(ee["Price index this year"], "x3.05")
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
	T.eq(headings(ship), "背景|この画面の機能")
	-- only rank_fare_off, on or off: none either
	for _, on in ipairs({ true, false }) do
		local rf = tabByKey(view.snapshot(input({ year = 1975, isOn = function(id) if id == "rank_fare_off" then return on end return nil end })), "economy")
		T.eq(nowHeads(rf), 0, "rank_fare_off " .. tostring(on))
	end
	-- price_index and vehicle_aging off: their live rows go, so the heading too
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
	-- with vehicle_aging (a live row) too: one values table on economy
	local bothSnap = view.snapshot(input({ year = 1975,
		express = { th = { limited = 64, express = 51, year = 1975 } },
		isOn = function(id) if id == "vehicle_aging" or id == "express_fare" then return true end return nil end }))
	local both = tabByKey(bothSnap, "economy")
	T.eq(nowHeads(both), 1)
	T.eq(#blocks(both, "values"), 1)
	local _, bothKey = valueIn(bothSnap, EXPRESS_VALUE)
	T.eq(#blocks(both, "values")[1].rows, bothKey == "economy" and 2 or 1)
	-- the other tabs, all on: each still has its heading
	local all = view.snapshot(input({ isOn = function() return true end, year = 1955, models = { speed = psxModel } }))
	for _, key in ipairs({ "speed", "pollution", "growth", "economy", "era" }) do
		T.eq(nowHeads(tabByKey(all, key)), 1, key)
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
		T.eq(sp.blocks[at + 1].gapBefore, nil, "nothing above it")
		T.eq(sp.blocks[at + 1].rows[1][2], want)
		T.eq(#blocks(sp, "table"), 0, "no town table")
		-- both on: the expected speed, the town table, then the row in a
		-- table of its own, apart from the town table
		local both = tabByKey(view.snapshot(input({ year = 1975, express = express, psx = { hist = hist },
			isOn = function() return true end })), "speed")
		at = nowAt(both)
		T.eq(both.blocks[at + 1].kind, "p")
		T.eq(both.blocks[at + 2].kind, "table")
		T.eq(both.blocks[at + 3].kind, "values")
		T.eq(both.blocks[at + 3].gapBefore, true)
		T.eq(#both.blocks[at + 3].rows, 1)
		T.eq(both.blocks[at + 4].kind, "h", "the next part after it")
		-- no towns rated yet: the "no towns" line, then the row
		local none = tabByKey(view.snapshot(input({ year = 1975, express = express, isOn = function() return true end })), "speed")
		at = nowAt(none)
		T.eq(none.blocks[at + 2].kind, "p")
		T.eq(none.blocks[at + 3].kind, "values")
		T.eq(none.blocks[at + 3].gapBefore, nil)
		-- express_fare off: the speed tab as before, no values block
		local off = tabByKey(view.snapshot(input({ year = 1975, express = express, psx = { hist = hist },
			isOn = function(id) if id == "express_fare" then return false end return true end })), "speed")
		T.eq(#blocks(off, "values"), 0)
		T.eq(off.blocks[nowAt(off) + 2].kind, "table")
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
	T.truthy(eco and eco["今年の物価指数"], "economy has its own values")
	T.eq(eco[EXPRESS_VALUE], nil, "not on economy")
	local _, at = valueIn(snap, EXPRESS_VALUE)
	T.eq(at, "speed")
end)

T.test("values: missing or broken reads show —; a feature that is off or not in the index has no row", function()
	-- nothing to read: no year, no rates, no models, no saved thresholds
	local none = view.snapshot(input({ isOn = function() return true end, year = false }))
	local eco = valuesOf(tabByKey(none, "economy"))
	for _, k in ipairs({ "今年の物価指数", "今年の人件費指数" }) do T.eq(eco[k], "—", k) end
	T.eq(eco["今年の補助の割合"], nil, "no subsidy row (D-20261126-21)")
	T.eq(valueIn(none, EXPRESS_VALUE), "—")
	T.eq(valuesOf(tabByKey(none, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	-- broken: a module whose function raises, odd shapes, a wrong setting factor
	local broken = view.snapshot(input({ isOn = function() return true end, year = 1975,
		inflation = "odd", subsidyMult = "x", express = { th = { limited = "64", express = 51 } },
		models = { exposure = { regionEraFactor = function() error("boom") end }, subsidy = { rate = function() return "a" end } } }))
	eco = valuesOf(tabByKey(broken, "economy"))
	for _, k in ipairs({ "今年の物価指数", "今年の人件費指数" }) do T.eq(eco[k], "—", k) end
	T.eq(eco["今年の補助の割合"], nil, "no subsidy row (D-20261126-21)")
	T.eq(valueIn(broken, EXPRESS_VALUE), "—")
	T.eq(valuesOf(tabByKey(broken, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	local odd = view.snapshot(input({ isOn = function() return true end, year = 1975, express = "odd",
		models = { exposure = "odd", subsidy = subsidyM }, subsidyMult = 2 }))
	eco = valuesOf(tabByKey(odd, "economy"))
	T.eq(valueIn(odd, EXPRESS_VALUE), "—"); T.eq(eco["今年の補助の割合"], nil)
	T.eq(eco["今年の物価指数"], "—", "odd: no rates handed in")
	T.eq(valuesOf(tabByKey(odd, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"], "—")
	-- off: the row goes (its value does not apply to this game); not in the index: no row either
	local off = view.snapshot(input({ year = 1975, inflation = priceM.rates(3), models = { exposure = exposureM, subsidy = subsidyM },
		isOn = function(id)
			if id == "price_index" or id == "transit_subsidy" then return false end
			if id == "express_fare" then return nil end
			return true
		end }))
	eco = valuesOf(tabByKey(off, "economy")) or {}
	for _, k in ipairs({ "今年の物価指数", "今年の人件費指数", "今年の補助の割合", "特急料金の基準", "バニラの設定「インフレ」" }) do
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
	T.truthy(ev["文化圏"]); T.eq(ev["今年の物価指数"], nil)
end)

T.test("values in the game: the GUI script hands the window the modules, the setting factor and express_fare's thresholds", function()
	local w = game(1975, { T.feature("price_index"), T.feature("transit_subsidy"), T.feature("express_fare"), T.feature("exposure_pollution_rating") })
	w.tick()
	w.state.data.f.express_fare = w.state.data.f.express_fare or {}
	w.state.data.f.express_fare.th = { car = 80, coef = 0.8, limited = 64, express = 51.2, year = 1975 }
	local snap = api.gui.fireGuiScriptEvent(view.UI_ID, view.EV_READ, {})
	local eco = valuesOf(tabByKey(snap, "economy"))
	T.truthy(eco, "a values block")
	T.truthy(eco["今年の物価指数"]:find("^×%d"), eco["今年の物価指数"])
	T.truthy(eco["今年の人件費指数"]:find("^×%d"), eco["今年の人件費指数"])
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
	local eco = valuesOf(tabByKey(snap, "economy"))
	T.eq(eco["今年の補助の割合"], nil, "no subsidy row (D-20261126-21)")
	T.eq(eco["今年の物価指数"], "—", "no rates handed in")
	T.eq(valueIn(snap, EXPRESS_VALUE), "特急 65 km/h・急行 52 km/h")
	local pv = valuesOf(tabByKey(snap, "pollution"))["今年の住民の公害の感度（現代の水準に対する割合）"]
	T.truthy(pv:find("^1970年代: %d+%%$"), pv)
	for _, v in pairs(eco) do T.eq(v:find("nil", 1, true), nil, v) end
end)

T.test("rule tables: the inflation levels in vanilla's names; the cultural region rows of the features in the index only", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local function tableIn(snap, key, first)
		for _, b in ipairs(blocks(tabByKey(snap, key), "table")) do if b.header[1] == first then return b end end
	end
	local all = view.snapshot(input({ isOn = function() return true end }))
	local it = tableIn(all, "economy", "インフレ")
	T.eq(#it.rows, 5)
	T.eq(table.concat(it.rows[1], ","), "なし,0%,0%")
	T.eq(table.concat(it.rows[3], ","), "普通,1.5%,2.5%")
	T.eq(it.rows[5][1], "とても高い")
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	T.eq(tableIn(en, "economy", "Inflation").rows[4][1], "High")
	-- price_index not in the index: no table, no heading
	local noPI = view.snapshot(input({ isOn = function(id) if id == "price_index" then return nil end return true end }))
	T.eq(tableIn(noPI, "economy", "インフレ"), nil)
	for _, b in ipairs(blocks(tabByKey(noPI, "economy"), "sub")) do T.truthy(b.text ~= "インフレの設定ごとの年の伸び") end
	-- regions: five rows with everything; only the era feature: none, nor its heading
	local rt = tableIn(all, "era", "変わるもの")
	-- (no subsidy row: transit_subsidy is off and hidden, D-20261126-21)
	T.eq(#rt.rows, 4)
	for _, r in ipairs(rt.rows) do T.truthy(r[1] ~= "公共交通への補助") end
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
T.test("speed tab, between towns only: no in-town word, the grey line once, one chart, three town columns", function()
	local want = { ja = "速達性のボーナスは、市外の移動だけに付きます。", en = "The trip speed bonus goes only to trips between towns." }
	for _, lang in ipairs({ "ja", "en" }) do
		local tab, tree = speedTabAll(lang)
		-- the background (why, aom-text's S-B2) may tell why a town's own
		-- trips are left out ("in town a faster tram ..."): the rules and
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
		-- the town table: town, ratio between towns, multiplier
		local tb = townTable(tab)
		T.eq(#tb.header, 3, lang)
		T.eq(tb.rows[1][1], "Aberg")
		-- one short number each now: both number columns centred, as the ratio
		T.eq(tb.center[1], nil); T.eq(tb.center[2], true); T.eq(tb.center[3], true)
		T.eq(table.concat(tb.weights, ","), "2,1,1")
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
	-- four groups under their headings (what is measured, the expected
	-- speed, the bonus, the express fares): a box each
	T.eq(#boxes, 4, "the speed tab's four groups")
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
	T.eq(n, 3)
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
	-- B7: the regions and ratings rows striped, alternating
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
	T.truthy(#stripes(pageOf(snap, { tab = "growth" })) >= 6, "the ratings striped")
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
	-- 16: "—" for a missing value, level and demands right
	local g = view.snapshot(input({ isOn = function() return true end, towns = { { id = 1, name = "A", level = 12, demands = 4 }, { id = 2, name = "B", level = 3 } } }))
	local tt = townTable(tabByKey(g, "growth"))
	T.eq(tt.rows[2][3], "—")
	-- (numbers centred, clear of the next column: the UI review 27)
	for i, h in ipairs(tt.header) do
		T.eq(tt.center[i], (h == "レベル" or h == "需要の数") or nil, h .. ": numbers centred, words not")
	end
	T.eq(css["Window!aom-window TextView!aom-cell-mid"].textAlignment[1], 0.5)
	-- 21: the inflation table as wide as the values, rates right, striped
	local it
	for _, b in ipairs(tabByKey(snap, "economy").blocks) do if b.kind == "table" and b.header[1] == "インフレ" then it = b end end
	T.eq(it.wide, true); T.eq(it.striped, true); T.eq(it.right[2], true); T.eq(it.right[3], true)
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

T.test("review 19/20: economy's values are name | value rows, money with $", function()
	local snap = allSnap({ aging = { last = { total = 80, aged = 12, bill = 5403272, year = 1974 } }, inflation = require("hummer_age_of_mobility::/core/price_index.lua").rates(3) })
	local vb
	for _, b in ipairs(tabByKey(snap, "economy").blocks) do if b.kind == "values" then vb = b end end
	local m = {}
	for _, r in ipairs(vb.rows) do m[r[1]] = r[2] end
	T.eq(m["耐用年数を過ぎた車両"], "12台（全80台）")
	T.eq(m["直近の月の経年分の請求（1974年、物価指数をかける前）"], "$5,403,272")
	T.truthy(m["バニラの設定「インフレ」"]:find("普通", 1, true))
	T.truthy(m["今年の物価指数"], "the J-12 values in the same table")
	for _, b in ipairs(tabByKey(snap, "economy").blocks) do T.truthy(b.kind ~= "p" or not b.text:find("耐用年数", 1, true), "no sentence rows left") end
	T.eq(windowCss()["Window!aom-window TextView!aom-value"].textAlignment[1], 1, "values on the right")
	T.eq(tabs.UI.money.ja, "${1}")
	-- every money in the window goes through it
	local src = assert(io.open(T.root .. "/content/features/aom_window/view.lua")):read("*a")
	local _, uses = src:gsub("M%.money%(", "")
	local _, wrapped = src:gsub('ui%("money"%), M%.money%(', "")
	T.eq(uses - 1, wrapped, "each M.money in a ${1}")
end)

-- 0c's wording (aom_window_text_proposals_20261117.md), word for word
T.test("0c's texts: perishable cargo in words with the seconds in a tooltip, percentages for the upgrades and ageing, the economy background's order", function()
	local snap = view.snapshot(input({ isOn = function() return true end, featureName = function(id) return T.feature(id).name end }))
	local g = tabByKey(snap, "growth")
	local fr = ruleRows(g, "cargo_freshness")[1]
	-- (the cargo itself in the next row, read from the game)
	T.eq(fr.cond, "足の早い生鮮貨物（期限の短い品目）が町の建物に届く")
	T.eq(fr.tip, "期限が1286秒以下の貨物を生鮮貨物として扱います（ほかの MOD の貨物も同じ基準）。")
	T.eq(fr.cond:find("1286", 1, true), nil)
	-- drawn: the condition with its tooltip, one widget
	local tree = winOf(mockBuiltin(), snap, { tab = "growth", open = {} }, {})
	local tipped
	eachWidget(tree, function(t) if t.w == "TextView" and t.meta and t.meta.tooltip == fr.tip then tipped = t end end)
	T.truthy(tipped and tipped.text == fr.cond)
	local en = view.snapshot(input({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end, isOn = function() return true end }))
	local fe = ruleRows(tabByKey(en, "growth"), "cargo_freshness")[1]
	T.eq(fe.cond, "Perishable cargo (goods with a short deadline) delivered to a town building")
	T.eq(fe.tip, "Cargo with a deadline of 1286 s or less counts as perishable (other mods' cargo by the same rule).")
	local hasTip = false
	for k in pairs(f.strings) do if k:find("^tab_growth_r%d+_tip$") then hasTip = true end end
	T.truthy(hasTip, "the tooltip in strings.json")
	-- the upgrades and ageing in percent (the experience multipliers stay x)
	local pol = ruleText(tabByKey(snap, "pollution"), "industry_upgrades")
	-- (the boost's levels are a table from its STEPS now: the storage still a row)
	for _, w in ipairs({ "+50%・+100%・+150%" }) do T.truthy(pol:find(w, 1, true), w) end
	T.eq(pol:find("×1.15", 1, true), nil); T.eq(pol:find("×2.5", 1, true), nil)
	local eco = tabByKey(snap, "economy")
	local ag = ruleRows(eco, "vehicle_aging")
	T.eq(ag[1].cond, "耐用年数を過ぎた車両の運行費")
	T.eq(ag[2].cond, "耐用年数を過ぎた車両の騒音と公害")
	-- the years and the maximum are the settings' (N5: no fixed 10 years, +50%)
	T.eq(ag[2].res:find("約10年", 1, true), nil); T.eq(ag[2].res:find("+50%", 1, true), nil)
	T.truthy(ruleText(eco, "rank_fare_off"):find("このMODの物価と賃金の伸びの両方に効きます", 1, true))
	-- the economy background: E-B7, E-B1, E-B2 shown, then the rest folded in 0c's order
	local why = blocks(eco, "why")
	-- E-B8 (the ship rework, 2026-11-24) the last; the express fares' two
	-- went to the speed tab (D-20261126-18), E-B5 with the subsidy
	-- (D-20261126-21)
	T.eq(#why, 6)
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
	T.eq(why[5].text, tabs.BACKGROUNDS.TEXTS["E-B4"].ja); T.eq(why[6].text, tabs.BACKGROUNDS.TEXTS["E-B8"].ja)
	T.eq(tabs.BACKGROUNDS.TEXTS["E-B5"], nil)
end)

T.test("review fixes: hints without a bullet, the info icon's picture, the unit label's room, long values left, the economy table after its group", function()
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
	-- economy: the inflation table right after the inflation setting's rows, under that fold
	local eco = tabByKey(snap, "economy").blocks
	local ti
	for i, b in ipairs(eco) do if b.kind == "table" and b.header[1] == "インフレ" then ti = i end end
	T.eq(eco[ti].under, view.groupKey("economy", 4))
	T.eq(eco[ti - 1].kind, "sub"); T.eq(eco[ti - 2].kind, "rule")
	T.eq(eco[ti + 1].kind, "more"); T.eq(eco[ti + 1].title, "車両の経年劣化と耐用年数")
	-- its group left empty: the table at the end of the rules, not folded
	local noPI = view.snapshot(input({ isOn = function(id) if id == "rank_fare_off" or id == "price_index" then return id == "price_index" and true or nil end return true end }))
	local tb
	for _, b in ipairs(tabByKey(noPI, "economy").blocks) do if b.kind == "table" and b.header[1] == "インフレ" then tb = b end end
	T.truthy(tb)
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

T.test("review 26/27/28/29/30: folds left aligned, number columns apart, pollution's towns 2 : 1 : 1 and apart from the values, stripes to the text width", function()
	local css = windowCss()
	-- 26: the arrow, the title, then a spacer, in a row that fills the button
	local snap = allSnap()
	local btn
	for _, c in ipairs(pageOf(snap, { tab = "pollution" })) do if c.w == "Button" and classesOf(c)[1] == "aom-group-toggle" then btn = btn or c end end
	local kids = btn.content.layout.children
	T.eq(kids[1].w, "ImageView"); T.eq(classesOf(kids[2])[1], "aom-group-title"); T.eq(classesOf(kids[3])[1], "aom-spacer")
	T.eq(css["Window!aom-window Button!aom-group-toggle !aom-more-row"].gravity[1], -1)
	T.eq(css["Window!aom-window Button!aom-group-toggle"].gravity[1], -1)
	-- 27: number columns centred (a padding does not hold on a fixed-size
	-- TextView in the game), the town tables striped
	T.eq(css["Window!aom-window TextView!aom-cell-num"].padding, nil)
	local g = view.snapshot(input({ isOn = function() return true end, towns = { { id = 1, name = "A", level = 12, demands = 4, ratings = { noise = 0.3 } } } }))
	T.eq(townTable(tabByKey(g, "growth")).striped, true)
	-- 28: pollution's towns 2 : 1 (it was 2 : 1 : 1 with the homes' dB,
	-- gone with D-20261118-01), numbers centred, then a gap and the values
	local p = view.snapshot(input({ isOn = function() return true end, year = 1975,
		models = { exposure = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua" },
		towns = { { id = 1, name = "A", ratings = { pollution = 0.5 } } }, epr = { towns = { ["1"] = { db = 60 } } } }))
	local pt = tabByKey(p, "pollution")
	local tt = townTable(pt)
	T.eq(table.concat(tt.weights, ","), "2,1"); T.eq(tt.center[2], true); T.eq(tt.striped, true)
	local vb = blocks(pt, "values")[1]
	T.eq(vb.gapBefore, true)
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
	-- growth's five columns 2 : 1 : 2 : 1 : 2 of 8 (fixed widths ran 44 past the text)
	local gt = townTable(tabByKey(view.snapshot(input({ isOn = function() return true end,
		prosperity = { towns = { ["1"] = { have = 1, need = 2, mult = 1.1 } } },
		towns = { { id = 1, name = "A", level = 12, demands = 4, ratings = { noise = 0.3 } } } })), "growth"))
	T.eq(table.concat(gt.weights, ","), "2,1,2,1,2")
	local sum = 0
	for _, wgt in ipairs(gt.weights) do sum = sum + css["Window!aom-window TextView!aom-w" .. wgt .. "of8"].size[1] + 4 end
	T.truthy(sum <= W, "five columns within the text width")
	local gtree = winOf(mockBuiltin(), view.snapshot(input({ isOn = function() return true end,
		towns = { { id = 1, name = "A", level = 12, demands = 4, ratings = { noise = 0.3 } } } })), { tab = "growth" }, {})
	local midCells = 0
	eachWidget(gtree, function(t) if t.w == "TextView" and hasClass(t, "aom-cell-mid") then midCells = midCells + 1 end end)
	T.truthy(midCells >= 4, "level and demands centred, header and row")
	local page = pageOf(p, { tab = "pollution" })
	local gapAt, valuesAt
	for i, c in ipairs(page) do
		if classesOf(c)[1] == "aom-gap" then gapAt = i end
		if c.w == "Component" and classesOf(c)[1] == "aom-stripe-odd" and c.layout.children[1].children and classesOf(c.layout.children[1].children[1])[1] == "aom-value-name" then valuesAt = valuesAt or i end
	end
	T.truthy(gapAt and valuesAt and gapAt == valuesAt - 1, "a gap right above the values")
	-- 29: "decided" right aligned (short), stripes as wide as the text
	-- by display width: Japanese "decided" right, the long sentence and English stay as they were
	T.eq(ui.textWidth("ab"), 2); T.eq(ui.textWidth("あい"), 4)
	T.truthy(ui.textWidth("Automatically (from the map's name list), recorded in 2045") <= ui.LONG_VALUE, "English decided stays right")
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
				-- hold an icon, no text)
				T.truthy(#parts[#parts].classes > 0 or sel == "Window!aom-window Button TextView", "class on the last part: " .. sel)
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
	T.truthy(rt:find("貨物を消費している間→表の割合だけ生産が増えます（バニラのブースターと同じ仕組みで、貨物が途切れると元に戻ります）", 1, true))
	T.truthy(rt:find("増産すると→公害も増えます。増産していないときに比べて、レベル1で×1.75、レベル7で×12です", 1, true), "from the steps' factors")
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
	T.truthy(rt:find("必要取引量→レベルが上がるほど多くなります。次のレベルに要る量は、産業ウィンドウのセクションに出ます", 1, true))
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
	T.eq(#bo.rows, 7); T.eq(bo.rows[1].effect, "+25%"); T.eq(bo.rows[6].effect, "+150%"); T.eq(bo.rows[7].effect, "+300%")
	-- the boost's pollution sentence from the steps' own factors
	local f1, last, fl = view.boostPollution({ upgradeSteps = { boost = boostSteps } })
	T.eq(f1, "1.75"); T.eq(last, 7); T.eq(fl, "12")
	local rt = ruleText(tabByKey(cargoSnap(), "pollution"), "industry_upgrades")
	T.truthy(rt:find("レベル1で×1.75、レベル7で×12です", 1, true), rt)
	-- the sentence names no level's numbers the table already shows
	for _, w in ipairs({ "+25%", "+300%", "6年分", "-97%", "−97%" }) do T.eq(rt:find(w, 1, true), nil, w) end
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
	T.eq(fresh.cond, "このゲームの生鮮貨物")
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
	for _, b in ipairs(tabByKey(cargoSnap({ freshCargo = false }), "growth").blocks) do if b.kind == "rule" and b.cond == "このゲームの生鮮貨物" then nf = b end end
	T.eq(nf.res, "—"); T.eq(nf.chips, nil)
	-- CSS: icon 24, 4 to the name, 12 between chips, the grey and 0.25
	local css = windowCss()
	T.eq(css["Window!aom-window ImageView!aom-chip-icon"].size[1], 24)
	T.eq(css["Window!aom-window TextView!aom-chip-name"].margin[4], 4)
	T.eq(css["Window!aom-window !aom-chip"].margin[2], 12)
	T.eq(css["Window!aom-window ImageView!aom-chip-dim"].color[4], 0.25)
	T.eq(css["Window!aom-window TextView!aom-chip-name-dim"].color[1], 0.702)
	local W = css["Window!aom-window TextView!aom-text"].size[1]
	-- the effect column 130: its header "Pollution, noise" / 「公害・騒音」 was cut at 80 (05, 2026-11-18)
	T.eq(css["Window!aom-window TextView!aom-st-effect"].size[1], 130)
	T.eq(70 + 56 + 180 + 130 + css["Window!aom-window !aom-st-cargo-cell"].maxSize[1] + 4 * 4, W, "the table's columns fill the text width")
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
	T.eq(#st[3].rows, 7); T.eq(st[3].rows[7].effect, "+300%"); T.eq(st[3].rows[1].tech, boostSteps[1].aName.ja)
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
	for _, b in ipairs(tabByKey(snap2, "growth").blocks) do if b.kind == "rule" and b.cond == "このゲームの生鮮貨物" then nf = b end end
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
	T.truthy(has(on, "バニラの資源調査（運次第の会社ランクの報酬）→会社報酬から外れます。原料の産業は、パークの「資源調査」のタブで、お金を払って誘致できます"), on)
	local off = textFor("ja", false)
	T.truthy(has(off, "バニラの資源調査（運次第の会社ランクの報酬）→なくします。原料の産業は、バニラが自然に出すものだけになります"), off)
	T.eq(off:find("タブで誘致", 1, true), nil, off)
	T.truthy(has(textFor("en", true), 'Vanilla\'s prospecting (a company rank reward left to luck)'))
	T.truthy(has(textFor("en", true), 'raw industries can be attracted for money from the "Prospecting" tab'))
	local offEn = textFor("en", false)
	T.truthy(has(offEn, "Gone; the only new raw industries are the ones vanilla places by itself"), offEn)
	T.eq(offEn:find("Prospecting\" tab", 1, true), nil, offEn)
	-- unknown (the params unreadable): the main line
	T.truthy(has(textFor("ja", nil), "「資源調査」のタブで、お金を払って誘致できます"))
	for _, t in ipairs({ on, off }) do T.eq(t:find("{1}", 1, true), nil, t) end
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
					T.truthy(has(text, "産業の自動拡張→よく運ばれる産業ほど、設定の間隔（今は「" .. v.ja .. "」）ごとに、確率で1レベル上がります"), i .. ": " .. text)
				end
				T.truthy(text:find("産業の閉鎖→バニラと同じく起きます", 1, true), text)
				T.eq(text:find("速さは設定で「", 1, true), nil, "the old row")
			else
				if stop then
					T.truthy(has(text, 'Set to "Stop": industries do not extend on their own; they grow through the output boost and storage'), text)
					T.eq(has(text, "goes up a level"), nil, text)
				else
					T.truthy(has(text, 'The better an industry is served, the likelier it goes up a level at each interval of the setting (now "' .. v.en .. '")'), i .. ": " .. text)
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
	T.eq(bgOutline(tabByKey(snap, "economy")), "#インフレと人件費 E-B7 E-B1 E-B2 #運賃 E-B3 #車両の経年劣化 E-B4 #船と港 E-B8")
	T.eq(bgOutline(tabByKey(snap, "era")), "#移り変わる当たり前 own R-B1 #時代紹介 R-B2")
	-- English headings
	local en = allSnap({ lang = "en", tr = function(id, key, fb) return tr(id, key, fb, "en") end })
	local subs = {}
	for _, b in ipairs(tabByKey(en, "speed").blocks) do if b.kind == "sub" then subs[#subs + 1] = b.text end end
	T.eq(subs[1], "Shrinking 'normal' journey times"); T.eq(subs[2], "Rewarding speed"); T.eq(subs[3], "How the expected speed is set")
	-- the welcome tab has no background headings
	for _, p in ipairs(tabs.INTRO.pages) do for _, q in ipairs(p.paras) do T.eq(q.sub, nil) end end
end)

T.test("background headings: a heading whose paragraphs are all off goes; one with any left stays", function()
	local function off(ids) return allSnap({ isOn = function(id) if ids[id] then return nil end return true end }) end
	-- the subsidy's heading and E-B5 are gone for good (D-20261126-21)
	local eco = bgOutline(tabByKey(allSnap(), "economy"))
	T.eq(eco:find("公共交通への補助", 1, true), nil); T.eq(eco:find("E-B5", 1, true), nil)
	-- no express_fare: the fares heading stays for E-B3
	eco = bgOutline(tabByKey(off({ express_fare = true }), "economy"))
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
	T.eq(table.concat(seq, " "), "sub why why why more sub_ why_ sub_ why_ sub_ why_")
	T.eq(more.more, "あと 3 段落", "headings are not counted")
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
	T.eq(w2, 6)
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
-- decade or event, not on a redraw or a read again of the same one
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
	-- another decade (a decade button of the AoM window) turns it: once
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
	-- (a) the rules tab: the row whose result is the super express (exactly one)
	local rows = {}
	local function walk(t)
		if type(t) ~= "table" then return end
		if type(t.cond) == "table" and type(t.res) == "table" and type(t.res.ja) == "string"
			and t.res.ja:find("「超特急」", 1, true) then rows[#rows + 1] = t; return end
		for _, v in pairs(t) do walk(v) end
	end
	walk(tabs.TABS)
	T.eq(#rows, 1, "one super express row in tabs.TABS")
	local found = assert(rows[1])
	names(found.cond.ja, "tabs row ja"); names(found.cond.en, "tabs row en")
	-- (b) the feature's description and its factor's tooltip
	local fare = T.feature("express_fare")
	names(fare.description.ja, "description ja"); names(fare.description.en, "description en")
	T.eq(fare.params[1].key, "coef")
	names(fare.params[1].tooltip.ja, "coef tooltip ja"); names(fare.params[1].tooltip.en, "coef tooltip en")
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
	T.truthy(joined:find("「特急」 運賃 +30%〜+60%（下の「特急の率」）", 1, true), joined)
	T.truthy(joined:find("65 km/h 未満 +30%、85 km/h 未満 +40%、100 km/h 未満 +50%、100 km/h 以上 +60%", 1, true))
	T.truthy(joined:find("「超特急」 運賃 +100%", 1, true))
	T.truthy(joined:find("ライトレールが含まれる路線を除く", 1, true))
	T.truthy(joined:find("「超特急」 運賃 +100%。鉄道の路線だけです。150 km/h は、どの時代も文化圏も同じです", 1, true), joined)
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
	local iRate, iSuper, iLimited
	for i, r in ipairs(rules) do
		if r:find("A limited express: fares +30% to +60%", 1, true) then iLimited = i end
		if r:find("The limited express's rate", 1, true) then iRate = i end
		if r:find("A super express: fares +100%", 1, true) then iSuper = i end
	end
	T.truthy(iLimited and iRate and iSuper, table.concat(rules, "\n"))
	T.eq(iRate, iLimited + 1); T.eq(iSuper, iRate + 1)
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
		if w.date and w.monthOn ~= false then w.date.month = w.date.month + 1 end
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
			w.date.month = w.date.month + 1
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
	rail_1 = { ja = "鉄道の路線は、毎月、停車込みの平均速度で認定されます。", en = "Every month, each railway line is rated by its average speed with stops." },
	rail_2 = { ja = "特急の基準以上なら「特急」、その0.8倍以上なら「急行」になり、乗客全員の運賃に割増が付きます。", en = "At or above the limited express threshold a line is a limited express, at 0.8 of it or more an express; either way every passenger's fare gets a surcharge." },
	rail_3 = { ja = "基準は、その時代の自家用車の速さで決まり、時代とともに上がります。", en = "The threshold follows the era's car speed, so it rises over the years." },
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

-- Text widths in px from the game's fonts' advance widths (hmtx of
-- base/content/locale.zip, read 2026-11-26; kerning left out, so a little
-- wide). ASCII 32..126 in font units; Lato 2000 per em, Noto Sans CJK
-- (jp / sc / tc / kr carry the same Latin advances) 1000 per em. A
-- character outside ASCII counts as Lato's widest (W) or a full CJK em,
-- so an unmeasured accent or Cyrillic letter is never under-counted.
local FONT_ADV = {
	lato = { em = 2000, other = 2071, adv = { 512, 538, 741, 1160, 1160, 1603, 1424, 408, 534, 534, 850, 1160, 454, 743, 472, 904, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 1160, 500, 523, 1160, 1160, 1160, 895, 1673, 1354, 1293, 1336, 1521, 1155, 1131, 1461, 1527, 560, 845, 1325, 1027, 1857, 1527, 1601, 1201, 1601, 1253, 1085, 1181, 1471, 1354, 2071, 1298, 1248, 1204, 612, 904, 612, 1160, 918, 800, 994, 1120, 955, 1120, 1056, 701, 1040, 1116, 480, 480, 1016, 472, 1645, 1116, 1134, 1121, 1120, 728, 866, 717, 1115, 1032, 1571, 996, 1031, 904, 602, 501, 602, 1160 } },
	noto = { em = 1000, other = 1000, adv = { 260, 269, 408, 646, 572, 831, 732, 225, 300, 300, 551, 572, 268, 322, 268, 372, 572, 572, 572, 572, 572, 572, 572, 572, 572, 572, 268, 268, 572, 572, 572, 434, 899, 639, 650, 632, 730, 556, 519, 728, 741, 339, 273, 619, 524, 907, 760, 781, 605, 781, 622, 549, 556, 731, 600, 930, 586, 566, 572, 329, 372, 329, 572, 444, 281, 561, 615, 480, 615, 564, 344, 615, 618, 258, 258, 534, 258, 935, 618, 605, 615, 615, 413, 479, 361, 618, 508, 786, 529, 510, 470, 380, 551, 380, 572 } },
}
-- the game's regular font by language (locale/<lang>.lang.lua fontMap;
-- the CJK ones' scaling 0.9 left out, so a little wide)
local FONT_OF = { ja = "noto", ko = "noto", zh_CN = "noto", zh_TW = "noto" }
-- base's font-scale-body at the large font (gui/main/font_scaling.css.lua)
local BODY_LARGE_PX = 19

local function textPx(s, lang)
	local f = FONT_ADV[FONT_OF[lang] or "lato"]
	local u = 0
	for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local c = ch:byte()
		u = u + ((#ch == 1 and c >= 32 and c <= 126) and f.adv[c - 31] or f.other)
	end
	return u * BODY_LARGE_PX / f.em
end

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
		-- the year column keeps about the plain first cell's 200 (the cars'
		-- table under it starts its columns there)
		local left = css["Window!aom-window TextView!" .. cols[1]]
		T.truthy(math.abs(left.maxSize[1] - css["Window!aom-window TextView!aom-cell-first"].maxSize[1]) <= 4)
		T.truthy(left.maxSize[1] >= textPx("→ 2030s", "en") and left.maxSize[1] >= textPx("     2030年代", "ja"), "the decades fit")
	end
end)

T.test("expected table: the other tables keep their column widths", function()
	local css = windowCss()
	-- the plain and the word cells (the cars' table, the growth ratings...)
	T.eq(css["Window!aom-window TextView!aom-cell-first"].maxSize[1], 200)
	T.eq(css["Window!aom-window TextView!aom-cell"].maxSize[1], 140)
	-- every table of every tab with every feature on, but the expected one:
	-- the column classes as before this change (this change)
	local want = {
		["economy:Inflation"] = "aom-wcell-first,aom-wcell,aom-wcell",
		["economy:インフレ"] = "aom-wcell-first,aom-wcell,aom-wcell",
		["era:What"] = "aom-wcell-third,aom-wcell-twothirds",
		["era:変わるもの"] = "aom-wcell-third,aom-wcell-twothirds",
		["growth:Rating"] = "aom-wcell-first,aom-wcell,aom-wcell",
		["growth:評価"] = "aom-wcell-first,aom-wcell,aom-wcell",
		["growth:Town"] = "aom-w2of6,aom-w1of6,aom-w2of6,aom-w1of6",
		["growth:町"] = "aom-w2of6,aom-w1of6,aom-w2of6,aom-w1of6",
		["pollution:Town"] = "aom-w2of3,aom-w1of3",
		["pollution:町"] = "aom-w2of3,aom-w1of3",
		-- the cars' table under the expected one
		["speed:Decade"] = "aom-cell-first,aom-cell,aom-cell,aom-cell",
		["speed:年代"] = "aom-cell-first,aom-cell,aom-cell,aom-cell",
	}
	-- one car, so the cars' table is there
	local speed = setmetatable({ carsByDecade = function() return { { decade = 1980, cars = { { name = "Car", kmh = 100, year = 1975 } } } } end }, { __index = psxModel })
	local seen = {}
	for _, lang in ipairs({ "ja", "en" }) do
		local snap = view.snapshot(input({ year = 1985, lang = lang, isOn = function() return true end,
			tr = function(id, key, fb) return tr(id, key, fb, lang) end, models = { speed = speed },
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

-- N5 (2026-11-26): vehicle ageing's rows name the years and both maxima as
-- the settings have them, not a fixed "about 10 years" and "+50%"
T.test("economy tab: vehicle ageing's years and maxima are filled in from its settings", function()
	local params = {}
	for _, p in ipairs(T.feature("vehicle_aging").params) do params[p.key] = p end
	local function rowsWith(chosen, lang)
		lang = lang or "ja"
		local snap = view.snapshot(input({ lang = lang, tr = function(id, key, fb) return tr(id, key, fb, lang) end,
			isOn = function() return true end,
			optionLabel = function(id, key)
				local p = id == "vehicle_aging" and params[key]
				if not p then return nil end
				return p.values[chosen[key] or p.default][lang]
			end }))
		local rows = ruleRows(tabByKey(snap, "economy"), "vehicle_aging")
		return rows[1].res, rows[2].res
	end
	local cost, emis = rowsWith({})
	T.eq(cost, "耐用年数を過ぎてから10年かけて、最大×2まで上がります。差額を毎月請求します")
	T.eq(emis, "10年かけて、最大×1.5まで増えます")
	-- another choice: the numbers follow
	cost, emis = rowsWith({ ramp_years = 3, maintenance = 3, emissions = 1 })
	T.eq(cost, "耐用年数を過ぎてから20年かけて、最大×3まで上がります。差額を毎月請求します")
	T.eq(emis, "20年かけて、最大×1.25まで増えます")
	cost, emis = rowsWith({ ramp_years = 1 }, "en")
	T.eq(cost, "Rises over 5 years after the lifespan to at most x2; the difference is billed monthly")
	T.eq(emis, "Grow over 5 years to at most x1.5")
	-- the extra settings are the feature's own (aom_window's option check)
	for _, r in ipairs(tabs.rowsOf("vehicle_aging").rows) do
		for _, o in ipairs(r.option and r.option.more or {}) do
			T.eq(o[1], "vehicle_aging"); T.truthy(params[o[2]], o[2])
		end
	end
end)
