local T = ...

local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"

-- log.message captured; restored by each test
local function capture()
	local lines = {}
	local saved = log
	log = { message = function(s) lines[#lines + 1] = s end }
	guard.reset()
	return lines, function() log = saved end
end

T.test("render: the body's result passes through, params unwrapped from a ref info", function()
	local lines, restore = capture()
	local seen = {}
	local r = guard.render("P", "industry", function(p) seen[#seen + 1] = p; return "node" end)
	local params = { entityId = 7 }
	T.eq(r({ is_react_ref_info = true }, params), "node")
	T.eq(r(params), "node")
	T.eq(seen[1], params, "ref info first: the params are the second argument")
	T.eq(seen[2], params)
	T.eq(r(nil), "node", "nil params reach the body (it decides)")
	T.eq(seen[3], nil)
	T.eq(#lines, 0)
	restore()
end)

T.test("render: an error leaves the card out (fallback), logged once with plugin, window and entity", function()
	local lines, restore = capture()
	local calls = 0
	local r = guard.render("AoM_X", "town", function(p)
		calls = calls + 1
		local t = nil
		return t.field -- attempt to index a nil value
	end, function() return "empty" end)
	T.eq(r({ entityId = 24803 }), "empty")
	T.eq(r({ entityId = 24803 }), "empty")
	T.eq(r({ is_react_ref_info = true }, { entityId = 24803 }), "empty")
	T.eq(calls, 3, "rendered every time: the same hooks in the same order")
	T.eq(#lines, 1, "one line, not one per step")
	T.truthy(lines[1]:find("[AgeOfMobility] plugin AoM_X (town window, entity 24803) render failed", 1, true), lines[1])
	T.truthy(lines[1]:find("index", 1, true), "the Lua error text: " .. lines[1])
	T.truthy(lines[1]:find("plugin_guard_test.lua", 1, true), "where it broke: " .. lines[1])
	T.eq(guard.count("AoM_X", "render"), 3)
	restore()
end)

T.test("render: a failing fallback gives nil (no children), never an error", function()
	local lines, restore = capture()
	local r = guard.render("P", "industry", function() error("body") end, function() error("fallback") end)
	T.eq(r({ entityId = 1 }), nil)
	local r2 = guard.render("Q", "industry", function() error("body") end)
	T.eq(r2(nil), nil)
	T.truthy(lines[2]:find("entity ?", 1, true), "no params: entity ?: " .. lines[2])
	restore()
end)

T.test("callback: arguments in order, result back; an error is logged once and swallowed", function()
	local lines, restore = capture()
	local cb = guard.callback("P", "industry", 73151, "click", function(a, b, c) return a .. b .. tostring(c) end)
	T.eq(cb("x", "y", nil), "xynil")
	local bad = guard.callback("P", "industry", 73151, "mount", function() error("mount broke") end)
	T.eq(bad(), nil)
	T.eq(bad(), nil)
	T.eq(#lines, 1)
	T.truthy(lines[1]:find("plugin P (industry window, entity 73151) mount failed", 1, true), lines[1])
	T.eq(guard.callback("P", "industry", 1, "x", nil), nil, "no function: passed on")
	restore()
end)

T.test("a broken log does not break the guard", function()
	local saved = log
	log = { message = function() error("log down") end }
	guard.reset()
	local r = guard.render("P", "industry", function() error("body") end, function() return "empty" end)
	T.eq(r({ entityId = 1 }), "empty")
	log = saved
end)

T.test("report: a different error of the same plugin is logged too (up to DISTINCT), a repeat is not", function()
	local lines, restore = capture()
	local msg = "first"
	local r = guard.render("P", "town", function() error(msg, 0) end)
	r({ entityId = 1 }); r({ entityId = 1 })
	msg = "second"
	r({ entityId = 2 }); r({ entityId = 2 })
	T.eq(#lines, 2, "a passing first error does not hide the next one")
	T.truthy(lines[2]:find("second", 1, true))
	for i = 1, 10 do msg = "e" .. i; r({ entityId = 3 }) end
	T.eq(#lines, guard.DISTINCT, "capped")
	T.eq(guard.count("P", "render"), 14)
	restore()
end)

T.test("report: a multi-line error (base's makeUserdata) becomes one cut line", function()
	local lines, restore = capture()
	guard.report("P", "industry", 5, "render", "Could not assign value\nuserdata = x\n" .. string.rep("y", 2000))
	T.eq(#lines, 1)
	T.truthy(not lines[1]:find("\n", 1, true), "one line")
	T.truthy(#lines[1] < guard.MAX_TEXT + 200, "cut: " .. #lines[1])
	T.truthy(lines[1]:find("Could not assign value / userdata = x", 1, true), lines[1])
	restore()
end)

-- Deferred widgets (guard.builder / defer / build): a render that fails half
-- way must leave no node of base's react outside the tree; base warned
-- "Preserved props ... not attached to the tree" for each on every render
-- (2026-11-16, ~86,000 lines)
T.test("deferred: no node is made while the body runs; a failing body makes none, only the fallback's", function()
	local lines, restore = capture()
	local B = T.mock.builtin()
	local b = guard.builder(B.b)
	local ok = guard.render("P", "industry", function()
		return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = { b.TextView{ text = "a" } } }
	end)
	local made = B.made
	local half = guard.render("Q", "industry", function()
		local parts = { b.TextView{ text = "a" }, b.Component{ layout = b.BoxLayout{ children = { b.TextView{ text = "b" } } } } }
		T.eq(B.made, made, "nothing made while the body runs")
		error("half way")
		return b.BoxLayout{ children = parts }
	end, function() return b.BoxLayout{ children = {} } end)
	local node = half({ entityId = 4 })
	T.eq(B.made, made + 1, "the half-built card dropped: only the fallback's layout made")
	T.eq(B.tree(node).w, "BoxLayout")
	T.eq(#B.tree(node).children, 0)
	T.eq(guard.count("Q", "render"), 1)
	-- the good body: its nodes made after it, the root last
	local root = ok({ entityId = 1 })
	T.eq(B.made, made + 3)
	local t = B.tree(root)
	T.eq(t.w, "BoxLayout"); T.eq(t.orientation, "v"); T.eq(t.children[1].w, "TextView"); T.eq(t.children[1].text, "a")
	T.truthy(lines[1]:find("half way", 1, true), tostring(lines[1]))
	restore()
end)

T.test("deferred: a widget's fields cannot be read back (as a node id in the game); the error names the field", function()
	local b = guard.builder(T.mock.builtin().b)
	local box = b.Component{ layout = b.BoxLayout{ children = {} } }
	local ok, err = pcall(function() return box.layout.children end)
	T.eq(ok, false)
	T.truthy(tostring(err):find("field layout", 1, true), tostring(err))
	T.truthy(guard.isDeferred(box)); T.eq(guard.isDeferred({}), false); T.eq(guard.isDeferred(7), false)
	T.eq(b.type.Orientation.Horizontal, "h", "builtin's other fields as they are")
	T.eq(b.TextView, b.TextView, "one wrapper per widget")
end)

T.test("deferred: build makes lists of widgets (children, rows, cells, extraChildrenPermanent); other tables are passed as they are", function()
	local B = T.mock.builtin()
	local b = guard.builder(B.b)
	local ctx = { 1, 2, 3, deep = { "a" } }
	local meta = { class = "x" }
	local card = guard.defer(B.recipe("ContentCard"))
	local d = card{ meta = meta, gameCtx = ctx, extraChildrenPermanent = { b.TextView{ text = "body" } },
		weights = { 50, -1 }, more = { b.TableLayout{ rows = { b.Row{ cells = { b.TextView{ text = "c" } } } } }, 9 } }
	local id = guard.build(d)
	local p = B.nodes[id].p
	T.eq(p.gameCtx, ctx, "gameCtx: the same table")
	T.eq(p.meta, meta, "meta: the same table")
	T.eq(type(p.extraChildrenPermanent[1]), "number", "the body made")
	T.eq(B.tree(p.extraChildrenPermanent[1]).text, "body")
	T.eq(p.more[2], 9, "a list's other values kept")
	T.eq(B.tree(p.more[1]).rows[1].cells[1].text, "c")
	T.eq(table.concat(p.weights, ","), "50,-1")
	T.eq(guard.build("node"), "node"); T.eq(guard.build(nil), nil); T.eq(guard.build(5), 5)
	-- a builtin that fails while the nodes are made: reported, the fallback
	local lines, restore = capture()
	B.broken = true
	local r = guard.render("R", "town", function() return b.BoxLayout{ children = {} } end, function() return "empty" end)
	T.eq(r({ entityId = 2 }), "empty")
	T.truthy(lines[1]:find("builtin BoxLayout broken", 1, true), tostring(lines[1]))
	restore()
end)

T.test("deferred: deferFields defers the named recipes only; a module that is not there stays nil", function()
	local B = T.mock.builtin()
	local m = { ContentCard = B.recipe("ContentCard"), makeRecipeAndParam = function(r, p) return { r, p } end, N = 3 }
	local d = guard.deferFields(m, { "ContentCard", "Missing" })
	T.truthy(guard.isDeferred(d.ContentCard{}))
	T.eq(d.makeRecipeAndParam(1, 2)[2], 2, "others as they are")
	T.eq(d.N, 3); T.eq(d.Missing, nil)
	T.eq(m.ContentCard ~= d.ContentCard, true, "the module itself untouched")
	T.eq(guard.deferFields(nil, { "ContentCard" }), nil)
	T.eq(guard.defer(nil), nil)
end)

T.test("deferred: the tests' builtin refuses a widget left unmade in its params (the game's makeUserdata fails there)", function()
	local B = T.mock.builtin()
	local b = guard.builder(B.b)
	local ok, err = pcall(B.b.BoxLayout, { children = { b.TextView{ text = "unmade" } } })
	T.eq(ok, false)
	T.truthy(tostring(err):find("metatable", 1, true), tostring(err))
	-- two lists deep is not made by build: the builtin then refuses it
	ok = pcall(guard.build, b.BoxLayout{ children = { { b.TextView{ text = "deep" } } } })
	T.eq(ok, false, "not made two deep: caught in the tests, not only in the game")
end)

-- The game's base/init.lua replaces table.unpack with one that takes the
-- table alone (i and j are dropped) and returns t[1] .. t[#t]; there is no
-- global unpack. With a nil in the middle #t may be any border: the fake
-- takes the first one (also what base does for userdata), so a value after
-- a nil is lost whenever the guard leans on table.unpack. The guard is
-- read again under the fake: a version that kept table.unpack in a local
-- when loaded would otherwise hold LuaJIT's real one and pass.
local function underGameUnpack(fn)
	local savedT, savedG = table.unpack, unpack
	table.unpack = function(t)
		local n = 0
		while t[n + 1] ~= nil do n = n + 1 end
		return savedT(t, 1, n)
	end
	unpack = nil
	local path = "hummer_age_of_mobility::/core/plugin_guard.lua"
	local savedMod = package.loaded[path]
	package.loaded[path] = nil
	local ok, err = pcall(function() fn(require(path)) end)
	package.loaded[path] = savedMod
	table.unpack, unpack = savedT, savedG
	if not ok then error(err, 0) end
end

-- every argument as a string, nils too, and how many there were
local function seen(...)
	local out = { select("#", ...) }
	for i = 1, select("#", ...) do out[#out + 1] = tostring((select(i, ...))) end
	return table.concat(out, ",")
end

T.test("game unpack: a callback gets every argument, nils in the middle and at the end too", function()
	underGameUnpack(function(g)
		local got
		local cb = g.callback("P", "town", 1, "click", function(...) got = seen(...); return (select(3, ...)) end)
		T.eq(cb(nil, "x"), nil); T.eq(got, "2,nil,x")
		T.eq(cb("a", nil, "b", nil), "b", "the result comes back"); T.eq(got, "4,a,nil,b,nil")
		cb(nil); T.eq(got, "1,nil")
		cb(); T.eq(got, "0")
		-- the callback's result: the first value only (the guard returns one)
		local cb2 = g.callback("P", "town", 1, "click", function(a, b) return b, a end)
		T.eq(select("#", cb2(nil, "y")), 1)
		T.eq(cb2(nil, "y"), "y")
	end)
end)

T.test("game unpack: a deferred widget is built with every argument, nils in the middle too", function()
	underGameUnpack(function(g)
		local got
		local B = { W = function(...) got = seen(...); return "node" end }
		local b = g.builder(B)
		T.eq(g.build(b.W(nil, "x")), "node"); T.eq(got, "2,nil,x")
		T.eq(g.build(b.W("a", nil, "b", nil)), "node"); T.eq(got, "4,a,nil,b,nil")
		-- through render too (a deferred result is built there)
		local r = g.render("P", "town", function() return b.W(nil, nil, "z") end)
		T.eq(r({ entityId = 1 }), "node"); T.eq(got, "3,nil,nil,z")
		-- M.defer of a recipe the same way
		local d = g.defer(function(...) got = seen(...); return "r" end)
		T.eq(g.build(d(nil, "x", nil)), "r"); T.eq(got, "3,nil,x,nil")
	end)
end)
