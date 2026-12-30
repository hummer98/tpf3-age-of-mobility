-- registration: loading, checks, options from raw params
local T = ...
local R = T.registry

local function feature(id, extra)
	local f = { id = id, name = { ja = "機能" .. id, en = "Feature " .. id } }
	for k, v in pairs(extra or {}) do f[k] = v end
	return f
end

-- require stand-in: features by name, a string = the error that file raises
local function loader(files)
	return function(path)
		local name = path:match("/features/(.-)%.lua$")
		local f = files[name]
		if type(f) == "string" then error(f) end
		if f == nil then error("module '" .. path .. "' not found") end
		return f
	end
end

T.test("load: listed features in index order", function()
	local r = R.load({ "b", "a" }, loader({ a = feature("a"), b = feature("b") }))
	T.eq(#r.errors, 0)
	T.eq(r.list[1].id, "b"); T.eq(r.list[2].id, "a")
	T.eq(r.byId.a, r.list[2])
end)

T.test("load: empty and nil index", function()
	local r = R.load({}, loader({}))
	T.eq(#r.list, 0); T.eq(#r.errors, 0)
	local n = R.load(nil, loader({}))
	T.eq(#n.list, 0); T.eq(#n.errors, 1, "nil index is reported")
end)

T.test("load: unknown or broken feature is skipped, the others load", function()
	local r = R.load({ "a", "missing", "broken", "a" }, loader({ a = feature("a"), broken = "syntax error near x" }))
	T.eq(#r.list, 1)
	T.eq(r.list[1].id, "a")
	T.eq(#r.errors, 3)
	T.truthy(r.errors[1]:find("missing: load failed", 1, true))
	T.truthy(r.errors[2]:find("syntax error", 1, true))
	T.truthy(r.errors[3]:find("listed twice", 1, true))
end)

T.test("validate: id must equal the file name and follow the pattern", function()
	T.eq(#R.validate(feature("a"), "a"), 0)
	T.truthy(#R.validate(feature("b"), "a") > 0)
	for _, bad in ipairs({ "A", "a__b", "a_", "1a", "a-b", "" }) do
		T.truthy(#R.validate(feature(bad), bad) > 0, bad)
	end
	T.eq(#R.validate(feature("a_b2"), "a_b2"), 0)
end)

T.test("validate: wrong shapes and typos are reported", function()
	T.truthy(#R.validate(nil, "a") > 0)
	T.truthy(#R.validate("x", "a") > 0)
	T.truthy(#R.validate({ id = "a" }, "a") > 0, "name missing")
	T.truthy(#R.validate(feature("a", { name = { ja = "x" } }), "a") > 0, "en missing")
	T.truthy(#R.validate(feature("a", { gamescript = {} }), "a") > 0, "typo at top level")
	T.truthy(#R.validate(feature("a", { gameScript = { updat = function() end } }), "a") > 0, "typo in gameScript")
	T.truthy(#R.validate(feature("a", { gameScript = { events = { "X" } } }), "a") > 0, "events without handler")
	T.truthy(#R.validate(feature("a", { gameScript = { handleEvent = function() end } }), "a") > 0, "handler without events")
	T.truthy(#R.validate(feature("a", { gui = { draw = function() end } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { modifiers = { loadModel = true } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { postRunFn = {} }), "a") > 0)
	T.truthy(#R.validate(feature("a", { defaultEnabled = "no" }), "a") > 0)
end)

local function param(key, extra)
	local p = { key = key, name = { ja = "設定", en = "Setting" },
		values = { { value = false, ja = "オフ", en = "Off" }, { value = 2, ja = "×2", en = "x2" } } }
	for k, v in pairs(extra or {}) do p[k] = v end
	return p
end

T.test("validate: params", function()
	T.eq(#R.validate(feature("a", { params = { param("mode") } }), "a"), 0)
	T.truthy(#R.validate(feature("a", { params = { param("mode"), param("mode") } }), "a") > 0, "repeated key")
	T.truthy(#R.validate(feature("a", { params = { param("enabled") } }), "a") > 0, "reserved key")
	T.truthy(#R.validate(feature("a", { params = { param("m__x") } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { params = { param("m", { values = {} }) } }), "a") > 0, "no values")
	T.truthy(#R.validate(feature("a", { params = { param("m", { values = { { ja = "x", en = "x" } } }) } }), "a") > 0, "value missing")
	T.truthy(#R.validate(feature("a", { params = { param("m", { default = 3 }) } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { params = { param("m", { default = 1.5 }) } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { params = { param("m", { uiType = "Slider" }) } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { params = { x = param("m") } }), "a") > 0, "named keys")
end)

T.test("options: defaults, 1-based indices, string indices, out of range", function()
	local fs = { feature("a", { params = { param("mode", { default = 2 }) } }), feature("b", { defaultEnabled = false }) }
	local o = R.options(fs, nil)
	T.eq(o.a.enabled, true, "on by default"); T.eq(o.a.mode, 2, "declared default")
	T.eq(o.b.enabled, false, "defaultEnabled = false")
	o = R.options(fs, { a = 1, a__mode = "1", b = 2 })
	T.eq(o.a.enabled, false); T.eq(o.a.mode, false, "false is a real value"); T.eq(o.b.enabled, true)
	o = R.options(fs, { a = 9, a__mode = 0, b = "x" })
	T.eq(o.a.enabled, true, "out of range = default"); T.eq(o.a.mode, 2); T.eq(o.b.enabled, false)
	T.eq(next(R.options(nil, {})), nil, "no features")
	T.eq(R.options(fs, "bad").a.enabled, true)
end)

T.test("enabled: index order, unknown ids and nil options", function()
	local fs = { feature("a"), feature("b"), feature("c") }
	local e = R.enabled(fs, { a = { enabled = true }, b = { enabled = false }, c = { enabled = true }, zz = { enabled = true } })
	T.eq(#e, 2); T.eq(e[1].id, "a"); T.eq(e[2].id, "c")
	T.eq(#R.enabled(fs, nil), 0)
	T.eq(#R.enabled(nil, {}), 0)
end)

T.test("modParamsFrom: our entry in the third or second argument", function()
	T.eq(R.modParamsFrom(nil, { hummer_age_of_mobility = { x = 1 } }).x, 1)
	T.eq(R.modParamsFrom({ hummer_age_of_mobility = { x = 2 } }, nil).x, 2)
	T.eq(next(R.modParamsFrom({ other = {} }, "bad")), nil)
end)

T.test("validate: typos inside params and values, events listed twice", function()
	T.truthy(#R.validate(feature("a", { params = { param("m", { defaultIndex = 1 }) } }), "a") > 0, "defaultIndex")
	T.truthy(#R.validate(feature("a", { params = { param("m", { tooltips = { ja = "x", en = "x" } }) } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { params = { param("m", { values = { { value = 1, ja = "x", en = "x", label = "x" } } }) } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { gameScript = { events = { "E", "E" }, handleEvent = function() end } }), "a") > 0)
	T.eq(#R.validate(feature("a", { gameScript = { events = { "E", "F" }, handleEvent = function() end } }), "a"), 0)
end)

T.test("validate: strings need valid keys and { ja, en }", function()
	local function f(strings) return { id = "a", name = { ja = "a", en = "a" }, strings = strings } end
	T.eq(#R.validate(f({ ok_key = { ja = "x", en = "y" } }), "a"), 0)
	T.eq(#R.validate(f({}), "a"), 0, "empty is fine")
	T.eq(#R.validate(f({ ["Bad Key"] = { ja = "x", en = "y" } }), "a"), 1)
	T.eq(#R.validate(f({ a__b = { ja = "x", en = "y" } }), "a"), 1, "__ would blur the key")
	T.eq(#R.validate(f({ k = { ja = "x" } }), "a"), 1, "en missing")
	T.eq(#R.validate(f({ k = "text" }), "a"), 1)
	T.eq(#R.validate(f("x"), "a"), 1, "not a table")
end)

T.test("stringKey: prefix, id, __s__, key; never a param key", function()
	T.eq(R.stringKey("era_and_region", "notice_label"), R.STRING_PREFIX .. "era_and_region__s__notice_label")
	-- a param "s" of feature "a" gives a__s_name / a__s_v1, not a__s__...
	T.truthy(R.stringKey("a", "name") ~= R.STRING_PREFIX .. R.paramKey("a", "s") .. "_name")
end)

T.test("configDictFrom: pairs by index, string keys of a map, junk left out", function()
	local r = T.registry
	local d = r.configDictFrom({ { "climate", "dry" }, { "nameList", "::/names/usa/usa.names" }, { "economy", 3 }, "x", { 1, "y" } })
	T.eq(d.climate, "dry"); T.eq(d.nameList, "::/names/usa/usa.names"); T.eq(d.economy, nil)
	T.eq(r.configDictFrom({ nameList = "a.names", climate = 5 }).nameList, "a.names")
	T.eq(r.configDictFrom({ nameList = "a.names", climate = 5 }).climate, nil)
	-- the first pair of a key wins, a map key does not override a pair
	local both = { { "nameList", "first" }, { "nameList", "second" } }
	both.nameList = "map"
	T.eq(r.configDictFrom(both).nameList, "first")
	T.eq(next(r.configDictFrom(nil)), nil)
	T.eq(next(r.configDictFrom(42)), nil)
	T.eq(next(r.configDictFrom({})), nil)
	-- a userdata-like vector read by index (ipairs sees nothing)
	local ud = T.mock.userdata({ { "nameList", "::/names/japan/japan.names" } })
	T.eq(r.configDictFrom(ud).nameList, "::/names/japan/japan.names")
	-- an entry that raises on indexing is skipped
	local bad = setmetatable({}, { __index = function() error("boom") end })
	T.eq(next(r.configDictFrom({ bad, { "climate", "dry" } })), "climate")
end)

T.test("ctx.optionsOf: a copy, also of a feature that is off; nil outside the index", function()
	local f1 = { id = "a", name = { ja = "a", en = "a" }, defaultEnabled = false,
		params = { { key = "p", name = { ja = "p", en = "p" }, values = { { value = 1, ja = "1", en = "1" } } } } }
	local got
	local f2 = { id = "b", name = { ja = "b", en = "b" }, modifiers = { loadModel = function(_, d, ctx)
		got = ctx.optionsOf("a")
		got.p = 99
		got.again = ctx.optionsOf("a").p
		got.none = ctx.optionsOf("zz")
		got.dict = ctx.configDict
		return d
	end } }
	local w = T.mock.world()
	local opts = T.registry.options({ f1, f2 }, {})
	T.dispatch.installModifiers({ f1, f2 }, opts, addModifier)
	w.applyModifiers("loadModel", "m.mdl", {})
	T.eq(got.enabled, false)
	T.eq(got.again, 1, "a copy: the change did not reach the options")
	T.eq(opts.a.p, 1)
	T.eq(got.none, nil)
	T.eq(got.dict, nil, "no load info: no config dict")
end)

T.test("loadConfigDict: the second argument when it holds the dict, else the third, else {}", function()
	local r = T.registry
	local cd = { { "climate", "dry" }, { "nameList", "::/names/usa/usa.names" } }
	local params = { hummer_age_of_mobility = { x = 1 }, [""] = {} }
	T.eq(r.loadConfigDict(cd, params).nameList, "::/names/usa/usa.names", "base's order")
	T.eq(r.loadConfigDict(params, cd).climate, "dry", "a hook written with the dict in third place")
	T.eq(next(r.loadConfigDict(params, nil)), nil, "no dict anywhere")
	T.eq(next(r.loadConfigDict(nil, nil)), nil)
	local raising = setmetatable({}, { __pairs = function() error("boom") end })
	T.truthy(pcall(r.loadConfigDict, raising, nil), "a __pairs that raises")
end)

T.test("ctx.configDict: each feature its own copy", function()
	local seen = {}
	local f1 = { id = "a", name = { ja = "a", en = "a" }, modifiers = { loadModel = function(_, d, ctx) ctx.configDict.nameList = "changed" return d end } }
	local f2 = { id = "b", name = { ja = "b", en = "b" }, modifiers = { loadModel = function(_, d, ctx) seen.b = ctx.configDict.nameList return d end } }
	local w = T.mock.world()
	local load = { configDict = { nameList = "orig" } }
	T.dispatch.installModifiers({ f1, f2 }, T.registry.options({ f1, f2 }, {}), addModifier, load)
	w.applyModifiers("loadModel", "m.mdl", {})
	T.eq(seen.b, "orig")
	T.eq(load.configDict.nameList, "orig")
end)

-- D-20261126-21: a hidden feature has no setting the player can see, so a
-- switch the game hands over (an older save's) does not turn it on
T.test("options: a hidden feature stays off even when the game hands it 2 (on)", function()
	local fs = {
		{ id = "h", name = { ja = "h", en = "h" }, description = { ja = "h", en = "h" }, defaultEnabled = false, hidden = true },
		{ id = "s", name = { ja = "s", en = "s" }, description = { ja = "s", en = "s" }, defaultEnabled = false },
	}
	local o = T.registry.options(fs, { h = 2, s = 2 })
	T.eq(o.h.enabled, false, "hidden: off")
	T.eq(o.s.enabled, true, "not hidden: on as handed")
	T.eq(T.registry.options(fs, { h = "2" }).h.enabled, false, "a numeric string too")
end)

T.test("validate: a feature still being made has to be hidden (what it does: development_test.lua)", function()
	local f = { id = "h", name = { ja = "h", en = "h" }, defaultEnabled = false, hidden = true, developing = true }
	T.eq(#R.validate(f, "h"), 0)
	-- the default it will have once it is out
	f.defaultEnabled = true
	T.eq(#R.validate(f, "h"), 0)
	f.hidden = nil
	T.truthy(table.concat(R.validate(f, "h")):find("developing: needs hidden", 1, true), "never in front of players")
end)

-- alwaysModifiers (D-20261211-08 addendum 1: emission_factors keeps the
-- town pollution rating formula whether it is on or off)
T.test("alwaysModifiers: installed on or off, after the feature's own, in index order; not for a hidden feature; checked", function()
	local order = {}
	local function step(tag)
		return function(_, d, ctx)
			order[#order + 1] = tag .. ":" .. tostring(ctx.options.enabled)
			return d
		end
	end
	local a = feature("a", { defaultEnabled = false, modifiers = { loadModel = step("a.own") }, alwaysModifiers = { loadModel = step("a.always") } })
	local b = feature("b", { modifiers = { loadModel = step("b.own") }, alwaysModifiers = { loadModel = step("b.always") } })
	local h = feature("h", { defaultEnabled = false, hidden = true, alwaysModifiers = { loadModel = step("h.always") } })
	local c = feature("c", { alwaysModifiers = { loadModel = step("c.always") } })
	local w = T.mock.world()
	local n = T.dispatch.installModifiers({ a, b, h, c }, R.options({ a, b, h, c }, {}), addModifier)
	T.eq(n, 1, "one kind")
	w.applyModifiers("loadModel", "m.mdl", {})
	T.eq(table.concat(order, " "), "a.always:false b.own:true b.always:true c.always:true")
	-- every feature off: the always ones still go in
	order = {}
	w = T.mock.world()
	T.dispatch.installModifiers({ a, b, c }, R.options({ a, b, c }, { a = 1, b = 1, c = 1 }), addModifier)
	w.applyModifiers("loadModel", "m.mdl", {})
	T.eq(table.concat(order, " "), "a.always:false b.always:false c.always:false")
	T.eq(#R.validate(feature("a", { alwaysModifiers = { loadModel = function() end } }), "a"), 0)
	T.truthy(#R.validate(feature("a", { alwaysModifiers = { loadModel = true } }), "a") > 0)
	T.truthy(#R.validate(feature("a", { alwaysModifiers = { [1] = function() end } }), "a") > 0)
end)
