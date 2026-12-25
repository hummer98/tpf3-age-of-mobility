-- res helpers (content/core/res.lua) and the shared genericRep / useFn mocks
local T = ...
local R = require "hummer_age_of_mobility::/core/res.lua"

local NAME = "::/game_mechanics/industries/industries_config.res"
local NEEDLE = "industries_config.res"

T.test("genericRep: the repository, nil without api / res / rep", function()
	local w = T.mock.world()
	T.eq(R.genericRep(), nil, "world without a rep")
	local rep = w.genericRep({})
	T.eq(R.genericRep(), rep)
	api.res = nil
	T.eq(R.genericRep(), nil)
	local saved = _G.api
	_G.api = nil
	T.eq(R.genericRep(), nil, "no api at all (runFn, tools)")
	_G.api = saved
end)

T.test("find: exact name first", function()
	local rep = T.mock.genericRep({ { "::/a.res", {} }, { NAME, {} } })
	T.eq(R.find(rep, NAME, NEEDLE), 2)
	-- id 0 is a valid id, a negative one is a miss
	T.eq(R.find({ find = function() return 0 end }, NAME), 0)
	T.eq(R.find({ find = function() return -1 end }, NAME), nil)
	T.eq(R.find({ find = function() return "3" end }, NAME), nil, "not a number")
end)

T.test("find: scan by needle when find misses, list is userdata", function()
	local rep = T.mock.genericRep({
		{ "::/game_mechanics/company/company_growth_config.res", {} },
		{ "some_mod::/game_mechanics/industries/industries_config.res.lua", {} },
	}, { noFind = true })
	-- the mock's list really is invisible to ipairs
	local n = 0
	for _ in ipairs(rep.getAllOfType("game_script_config", true)) do n = n + 1 end
	T.eq(n, 0)
	T.eq(R.find(rep, NAME, NEEDLE), 2)
	T.eq(R.find(rep, NAME, "nothing_like_it.res"), nil)
	-- the needle is plain text: its "." is not a pattern wildcard
	local look = T.mock.genericRep({ { "x/industries_configXres", {} } }, { noFind = true })
	T.eq(R.find(look, NAME, NEEDLE), nil)
end)

-- Regression: the engine's calls are callable values whose type() may be
-- "table" (api.engine's in the GUI); a type() == "function" check skipped
-- the scan
T.test("find: getAllOfType and getName as callable tables still scan; nil ones do not", function()
	local rep = T.mock.genericRep({ { "::/a.res", {} }, { "m::/" .. NEEDLE, {} } }, { noFind = true })
	local function callable(f) return setmetatable({}, { __call = function(_, ...) return f(...) end }) end
	local wrapped = { find = rep.find, getAllOfType = callable(rep.getAllOfType), getName = callable(rep.getName) }
	T.eq(type(wrapped.getAllOfType), "table")
	T.eq(R.find(wrapped, NAME, NEEDLE), 2)
	T.eq(R.find({ find = rep.find, getAllOfType = nil, getName = wrapped.getName }, NAME, NEEDLE), nil)
	T.eq(R.find({ find = rep.find, getAllOfType = wrapped.getAllOfType }, NAME, NEEDLE), nil)
	-- not callable at all: the pcall around the call answers "not found"
	T.eq(R.find({ find = rep.find, getAllOfType = {}, getName = {} }, NAME, NEEDLE), nil)
end)

T.test("find: returns the id, not the position in the list", function()
	local rep = T.mock.genericRep({ { "::/a.res", {} }, { "m::/" .. NEEDLE, {} } }, { noFind = true, idBase = 10 })
	T.eq(R.find(rep, NAME, NEEDLE), 12)
	-- nil holes are skipped without asking getName
	local asked = 0
	local holes = {
		find = function() return -1 end,
		getName = function(id) asked = asked + 1; return id == 7 and NAME or nil end,
	}
	-- a list whose first entry reads as nil
	holes.getAllOfType = function()
		local u = newproxy(true)
		getmetatable(u).__len = function() return 2 end
		getmetatable(u).__index = function(_, i) if i == 2 then return 7 end return nil end
		return u
	end
	T.eq(R.find(holes, NAME, NEEDLE), 7)
	T.eq(asked, 1)
end)

T.test("find: the scan only looks at the given type", function()
	local rep = T.mock.genericRep({
		{ "a/industries_config.res", {}, "other_type" },
		{ "b/industries_config.res", {}, "my_type" },
	}, { noFind = true })
	T.eq(R.find(rep, NAME, NEEDLE), nil, "default type game_script_config")
	T.eq(R.find(rep, NAME, NEEDLE, "my_type"), 2)
end)

T.test("find: nil rep, nil / empty needle, empty repository", function()
	T.eq(R.find(nil, NAME, NEEDLE), nil)
	local rep = T.mock.genericRep({ { NAME, {} } }, { noFind = true })
	T.eq(R.find(rep, NAME, nil), nil, "no needle: no scan")
	T.eq(R.find(rep, NAME, ""), nil, "an empty needle would match everything")
	T.eq(R.find(T.mock.genericRep({}), NAME, NEEDLE), nil)
	T.eq(R.find(T.mock.genericRep(), nil, NEEDLE), nil)
	T.eq(R.find({}, NAME, NEEDLE), nil, "rep without functions")
end)

T.test("find: raising engine calls read as not found", function()
	local rep = T.mock.genericRep({ { NAME, {} } })
	-- find raising: the scan still finds it
	rep.find = function() error("no such res") end
	T.eq(R.find(rep, NAME, NEEDLE), 1)
	local all = rep.getAllOfType
	rep.getAllOfType = function() error("bad type") end
	T.eq(R.find(rep, NAME, NEEDLE), nil)
	rep.getAllOfType = function() return nil end
	T.eq(R.find(rep, NAME, NEEDLE), nil)
	rep.getAllOfType = all
	rep.getName = function() error("bad id") end
	T.eq(R.find(rep, NAME, NEEDLE), nil)
	-- a rep that raises when indexed (userdata without the field)
	local u = newproxy(true)
	getmetatable(u).__index = function(_, k) error("no member " .. k) end
	T.eq(R.find(u, NAME, NEEDLE), nil)
end)

T.test("find: one unreadable entry or name does not stop the scan", function()
	local list = newproxy(true)
	getmetatable(list).__len = function() return 3 end
	getmetatable(list).__index = function(_, i) if i == 1 then error("bad") end return i end
	local rep = {
		find = function() return -1 end,
		getAllOfType = function() return list end,
		getName = function(id)
			if id == 2 then error("bad name") end
			return id == 3 and NAME or nil
		end,
	}
	T.eq(R.find(rep, NAME, NEEDLE), 3)
	-- a nil name never matches, not even as the string "nil"
	rep.getName = function() return nil end
	T.eq(R.find(rep, NAME, "nil"), nil)
end)

T.test("mock genericRep: get copies, only setData stores", function()
	local rep = T.mock.genericRep({ { NAME, { a = 1 } } })
	local r = rep.get(1)
	T.eq(r.type, "game_script_config")
	r.data.a = 2
	T.eq(rep.data(1).a, 1, "changing the copy stores nothing")
	T.eq(rep.sets, 0); T.eq(rep.written[NAME], nil)
	r:setData({ a = 3 })
	T.eq(rep.data(1).a, 3); T.eq(rep.written[NAME].a, 3); T.eq(rep.sets, 1)
	T.eq(rep.get(9), nil); T.eq(rep.getName(9), nil)
	T.eq(rep.find("::/missing.res"), -1)
	T.eq(rep.get(1).data.a, 3)
	-- nil data stays nil
	T.eq(T.mock.genericRep({ { NAME, nil } }).get(1).data, nil)
end)

T.test("mock useFn: resolves this mod's script, raises on anything else", function()
	local before = rawget(_G, "data")
	local fn = T.mock.useFn("hummer_age_of_mobility::/features/greenify_off/is_disabled.script@isDisabled")
	T.eq(type(fn), "function")
	T.eq(fn(), true)
	T.eq(rawget(_G, "data"), before, "the script's data() does not leak")
	T.eq(T.mock.useFn("hummer_age_of_mobility::/features/greenify_off/is_disabled.script@nothing"), nil)
	T.raises(function() T.mock.useFn(nil) end)
	T.raises(function() T.mock.useFn("") end)
	T.raises(function() T.mock.useFn("other_mod::/x.script@fn") end)
	T.raises(function() T.mock.useFn("hummer_age_of_mobility::/no/such.script@fn") end)
	T.raises(function() T.mock.useFn("hummer_age_of_mobility::/features/index@fn") end, "no data()")
end)
