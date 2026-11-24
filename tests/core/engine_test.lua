-- engine helpers: userdata lists, walks without nested engine calls
local T = ...
local E = T.engine

T.test("vec: userdata list read by index where ipairs sees nothing", function()
	T.mock.world()
	local u = T.mock.userdata({ 5, 6, 7 })
	local n = 0
	for _ in ipairs(u) do n = n + 1 end
	T.eq(n, 0, "the mock behaves like the game")
	local v = E.vec(u)
	T.eq(#v, 3); T.eq(v[3], 7)
end)

T.test("vec: nil, empty, plain table, unreadable entries", function()
	T.eq(#E.vec(nil), 0)
	T.eq(#E.vec({}), 0)
	T.eq(#E.vec(T.mock.userdata({})), 0)
	T.eq(E.vec({ 1, 2 })[2], 2)
	local u = newproxy(true)
	getmetatable(u).__len = function() return 2 end
	getmetatable(u).__index = function(_, i) if i == 1 then error("bad") end return "ok" end
	local v = E.vec(u)
	T.eq(v[1], nil); T.eq(v[2], "ok")
	T.eq(#E.vec(42), 0, "not a list")
end)

T.test("entitiesWith: ids copied out, engine calls after the walk work", function()
	local w = T.mock.world()
	w.add(3, "TOWN", { name = "x" }); w.add(1, "TOWN", { name = "y" })
	local ids = E.entitiesWith("TOWN")
	T.eq(#ids, 2); T.eq(ids[1], 1)
	T.eq(E.getComp(ids[2], "TOWN").name, "x")
	-- the mistake entitiesWith exists for: the mock fails it like the game
	T.raises(function()
		api.engine.forEachEntityWithComponent(function(e) api.engine.getComponent(e, "TOWN") end, "TOWN")
	end)
	T.eq(#E.entitiesWith("NOTHING"), 0)
end)

T.test("getComp, exists, nameOf, gameTime: never raise", function()
	local w = T.mock.world()
	w.add(9, "TOWN", {})
	w.gameTime = 1234
	T.eq(E.getComp(9, nil), nil)
	T.eq(E.getComp(8, "TOWN"), nil)
	T.eq(E.exists(9), true); T.eq(E.exists(8), false)
	T.eq(E.nameOf(9), "e9")
	T.eq(E.gameTime(), 1234)
	api.engine.getComponent = function() error("std::exception") end
	api.engine.entityExists = function() error("std::exception") end
	api.engine.util.getEntityName = function() error("std::exception") end
	T.eq(E.getComp(9, "TOWN"), nil); T.eq(E.exists(9), false); T.eq(E.nameOf(9), "9"); T.eq(E.gameTime(), nil)
end)

T.test("maxn: the highest integer key, holes and all (no table.maxn in game)", function()
	T.eq(table.maxn, nil, "tests run without table.maxn, as the game")
	T.eq(E.maxn({}), 0)
	T.eq(E.maxn(nil), 0)
	T.eq(E.maxn(T.mock.userdata({ 1, 2 })), 0, "not a table")
	T.eq(E.maxn({ 1, 2, 3 }), 3)
	T.eq(E.maxn({ [1] = 1, [5] = 5 }), 5)
	T.eq(E.maxn({ [2.5] = 1, [-3] = 1, x = 1, [0] = 1 }), 0)
	local u = newproxy(true)
	getmetatable(u).__len = function() return 3 end
	getmetatable(u).__index = function(_, i) if i == 3 then error("bad") end return i end
	T.eq(E.maxn(E.vec(u)), 2)
	getmetatable(u).__index = function(_, i) if i == 1 then error("bad") end return i end
	T.eq(E.maxn(E.vec(u)), 3, "a hole at the front")
end)

T.test("log: over logs only above the limit", function()
	local w = T.mock.world()
	local L = require "hummer_age_of_mobility::/core/log.lua"
	T.eq(L.over("tick ms", 5, 10), false)
	T.eq(L.over("tick ms", 10, 10), false, "equal is not over")
	T.eq(L.over("tick ms", 12, 10, "town x"), true)
	T.eq(L.over("tick ms", nil, 10), false)
	T.eq(L.named("a").over("n", 3, 1), true)
	T.eq(w.logs[1], "[AgeOfMobility] tick ms 12 > 10: town x")
	T.eq(w.logs[2], "[AgeOfMobility] a: n 3 > 1")
end)
