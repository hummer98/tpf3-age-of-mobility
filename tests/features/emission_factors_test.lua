-- emission_factors: the loadGameScript wrap of the vanilla emissions update,
-- the state it hands that update (the mod's factors, no greenify records),
-- the test setting and the monthly line.
local T = ...

local f = T.feature("emission_factors")
local wrap = require "hummer_age_of_mobility::/features/emission_factors/wrap.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local test = require "hummer_age_of_mobility::/features/emission_factors/test_setting.lua"

local AOM_E, EMI_E = 900, 901

-- digits of an entity number as raw mod params (1-based combo indices)
local function digits(raw, n)
	for i = 0, test.DIGITS - 1 do
		raw["emission_factors__test_d" .. i] = math.floor(n / 10 ^ i) % 10 + 1
	end
	return raw
end

-- A world with the readers the wrapper uses: the mod's saved table and the
-- emissions state through GAME_SCRIPT, revisions, industries.
-- revs[e]: the revision of e (default 1).
local function world()
	local w = T.mock.world()
	wrap.reset()
	wrap.useFnImpl, wrap.requireImpl = nil, nil
	-- two upgrades that write factors (none exist yet)
	factors.SOURCES = { "measure_a", "measure_b" }
	w.revs = {}
	w.emissionsState = nil
	api.engine.getRevision = function(e)
		if w.iterating then error("std::exception") end
		return { num = { w.revs[e] or 1, 0, 0 } }
	end
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		if w.iterating then error("std::exception") end
		if name == factors.AOM_GS then return AOM_E end
		if name == factors.EMISSIONS_GS then return EMI_E end
		return nil
	end }
	w.add(AOM_E, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.state.data end
	end }))
	w.add(EMI_E, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.emissionsState end
	end }))
	w.industry = function(e)
		w.add(e, "INDUSTRY", {})
	end
	-- the mod's saved table with one feature slice holding factors
	w.factors = function(id, t)
		w.state.data = w.state.data or { core = {}, f = {}, v = {} }
		w.state.data.f[id] = { emissionFactors = t }
		w.state.data.v[id] = 1
	end
	return w
end

-- The vanilla update's industry part (emissions.script.tl L184-196, build
-- 40444): ecoFactor from state:get().ecoLevels, called inside the entity
-- walk like the original. Records what it was called with.
local function fakeVanilla(w, calls)
	return function(userParams, state, dt)
		local call = { params = userParams, state = state, dt = dt, eco = {} }
		calls[#calls + 1] = call
		if not state:hasEventSubscriptions() then state:subscribeToEvent("MakeGreen") end
		api.engine.forEachEntityWithComponent(function(e)
			local s = state:get()
			local rec = s and s.ecoLevels and s.ecoLevels[e]
			local now = { entity = e, revision = { num = { w.revs[e] or 1 } } }
			local eco = 1
			if rec and rec[1].entity == now.entity and rec[1].revision.num[1] == now.revision.num[1] then
				eco = math.max(0, 1 - rec[2] * 0.8)
			end
			call.eco[e] = eco
		end, "INDUSTRY")
	end
end

local function install(w, calls)
	wrap.useFnImpl = function(ref)
		w.resolved = ref
		return fakeVanilla(w, calls)
	end
	wrap.requireImpl = function() error("not needed") end
end

local VANILLA_GS = function()
	return {
		updateScript = { fileName = "emissions.script@update" },
		handleEventScript = { fileName = "emissions.script@handleEvent" },
	}
end

T.test("options: on by default, the test setting off", function()
	local o = T.options({ f }, {}).emission_factors
	T.eq(o.enabled, true)
	T.eq(o.test_factor, 1)
	T.eq(test.target(o), nil)
	T.eq(#f.params, 1 + test.DIGITS)
end)

T.test("test setting: digits make the entity number; off or 0 is no target", function()
	local o = T.options({ f }, digits({ emission_factors__test_factor = 2 }, 1234567)).emission_factors
	local e, tf = test.target(o, true)
	T.eq(e, 1234567); T.eq(tf, 0.5)
	o = T.options({ f }, digits({ emission_factors__test_factor = 3 }, 42)).emission_factors
	e, tf = test.target(o, true)
	T.eq(e, 42); T.eq(tf, 1.5)
	T.eq(test.target(T.options({ f }, digits({}, 42)).emission_factors, true), nil, "factor off")
	T.eq(test.target(T.options({ f }, { emission_factors__test_factor = 2 }).emission_factors, true), nil, "number 0")
	T.eq(test.target(nil, true), nil)
	-- the development test tools off: no target, whatever the setting
	T.eq(test.target(o), nil, "dev_tests off")
	T.eq(test.target(o, false), nil, "dev_tests off")
	T.eq(next(test.factors(o)), nil)
	T.eq(test.factors(o, true)[42], 1.5)
end)

T.test("modifier: emissions.gs updateScript -> ours, handleEvent untouched, one log line", function()
	local w = world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	local s = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", VANILLA_GS())
	T.eq(s.updateScript.fileName, wrap.OWN_UPDATE)
	T.eq(s.updateScript.params, nil, "no params added")
	T.eq(s.handleEventScript.fileName, "emissions.script@handleEvent")
	T.eq(w.logsWith("emission_factors: wrapped ::/game_mechanics/emission/emissions.gs"), 1)
	-- another game script is left alone, without a line
	local other = w.applyModifiers("loadGameScript", "::/game_mechanics/industries/industry_workers.gs", VANILLA_GS())
	T.eq(other.updateScript.fileName, "emissions.script@update")
	T.eq(w.logsWith("wrapped"), 1)
	-- a non-table passes on as it is
	T.eq(w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", nil), nil)
end)

T.test("modifier: switched off, nothing is registered", function()
	local w = world()
	T.dispatch.installModifiers({ f }, T.options({ f }, { emission_factors = 1 }), addModifier)
	local s = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", VANILLA_GS())
	T.eq(s.updateScript.fileName, "emissions.script@update")
end)

T.test("patch: name forms; ours twice and another mod's update left alone", function()
	T.truthy(wrap.isEmissionsGs("res/config/game_mechanics/emission/emissions.gs.lua"))
	T.truthy(wrap.isEmissionsGs("::\\game_mechanics\\emission\\emissions.gs"))
	T.truthy(wrap.isEmissionsGs("game_mechanics/emission/emissions.gs"))
	T.eq(wrap.isEmissionsGs("::/game_mechanics/emission/emissions.gs_v2"), false)
	T.eq(wrap.isEmissionsGs("::/xgame_mechanics/emission/emissions.gs"), false)
	T.eq(wrap.isEmissionsGs(nil), false)
	local gs = VANILLA_GS()
	gs.updateScript.params = { keep = 7 }
	local s, what = wrap.patch("::/game_mechanics/emission/emissions.gs", gs)
	T.eq(what, "wrapped"); T.eq(s.updateScript.params.keep, 7)
	local s2, what2 = wrap.patch("::/game_mechanics/emission/emissions.gs", s)
	T.eq(what2, "again"); T.eq(s2.updateScript.fileName, wrap.OWN_UPDATE)
	-- no updateScript at all: ours
	T.eq(wrap.patch("::/game_mechanics/emission/emissions.gs", {}).updateScript.fileName, wrap.OWN_UPDATE)
	T.eq(select(2, wrap.patch("::/game_mechanics/emission/emissions.gs", { updateScript = { fileName = wrap.VANILLA_UPDATE } })), "wrapped")
	-- another mod's update: kept, with a warning from the modifier
	local w = world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	local other = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs",
		{ updateScript = { fileName = "other_mod::/emissions_x.script@update" } })
	T.eq(other.updateScript.fileName, "other_mod::/emissions_x.script@update")
	T.eq(w.logsWith("WARNING not wrapped ::/game_mechanics/emission/emissions.gs: another mod's updateScript other_mod::/emissions_x.script@update"), 1)
end)

T.test("update: on, the vanilla update gets the proxy; off, the real state", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(10)
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 } }, version = 2 }
	local params = { keep = 1 }
	wrap.update(params, real, 0.5)
	T.eq(w.resolved, wrap.VANILLA_UPDATE)
	T.truthy(calls[1].state ~= real, "a proxy")
	T.eq(calls[1].params, params, "params passed on")
	T.eq(calls[1].dt, 0.5)
	T.eq(calls[1].eco[10], 1, "the greenify record is not seen")
	T.eq(real.subscriptions[1], "MakeGreen", "subscribe goes to the real state")
	T.eq(real.sets, 0)
	-- off (switch index 1): the real state, so greenify counts as in vanilla
	w.modParams = { emission_factors = 1 }
	wrap.reset(); install(w, calls)
	wrap.update(nil, real, 0.5)
	T.eq(calls[2].state, real)
	T.near(calls[2].eco[10], 0.2, 1e-9)
	-- paused (dt 0): the real state too
	w.modParams = {}
	wrap.reset(); install(w, calls)
	wrap.update(nil, real, 0)
	T.eq(calls[3].state, real)
end)

T.test("update: no writers and the test off -> the saved data is not read, greenify still ignored", function()
	local w = world()
	local calls = {}
	install(w, calls)
	factors.SOURCES = {}
	w.industry(10)
	local reads = 0
	api.engine.system.gameScriptSystem.getEntityForGameScript = function() reads = reads + 1 end
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 } } }
	wrap.update(nil, real, 1)
	T.eq(reads, 0)
	T.eq(calls[1].eco[10], 1)
	-- a slice of a feature not in SOURCES is not read either
	w.factors("not_a_source", { ["10"] = 0.5 })
	T.eq(next(factors.combine(w.state.data, nil, {})), nil)
end)

T.test("proxy: get answers the view, set and the rest reach the real state", function()
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [5] = "vanilla" } }
	local view = factors.view({})
	local p = factors.proxy(real, view)
	T.eq(p:get(), view); T.eq(p:get(), view, "the same table every call")
	T.eq(p:get().ecoLevels[5], nil)
	p:set({ x = 1 })
	T.eq(real.sets, 1); T.eq(real.data.x, 1)
	T.eq(p:hasEventSubscriptions(), false)
	p:subscribeToEvent("MakeGreen")
	T.eq(p:hasEventSubscriptions(), true)
	T.eq(p.data.x, 1, "fields read through")
end)

T.test("view: factor 1 left out, 0.5 -> level 0.625, 1.5 -> -0.625, vanilla ecoFactor 0.5 / 1.5", function()
	local w = world()
	local calls = {}
	install(w, calls)
	for _, e in ipairs({ 10, 11, 12, 13 }) do w.industry(e) end
	w.revs[11] = 3
	w.factors("measure_a", { ["10"] = 1, ["11"] = 0.5, ["12"] = 1.5 })
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [13] = { { entity = 13, revision = { num = { 1, 0, 0 } } }, 1 } }, version = 2 }
	wrap.update(nil, real, 1)
	local view = calls[1].state:get()
	T.eq(view.ecoLevels[10], nil, "factor 1: no entry")
	T.near(view.ecoLevels[11][2], 0.625, 1e-9)
	T.near(view.ecoLevels[12][2], -0.625, 1e-9)
	T.eq(view.ecoLevels[11][1].revision.num[1], 3, "the current revision")
	T.eq(view.ecoLevels[13], nil, "no vanilla greenify record")
	T.eq(view.version, factors.STATE_VERSION)
	T.near(calls[1].eco[11], 0.5, 1e-9)
	T.near(calls[1].eco[12], 1.5, 1e-9)
	T.eq(calls[1].eco[10], 1); T.eq(calls[1].eco[13], 1)
	T.near(factors.ecoFactor(factors.level(0)), 0, 1e-9)
end)

T.test("view: factors of several features multiply, the test setting on top; gone and bad entries skipped", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(20); w.industry(21)
	w.factors("measure_a", { ["20"] = 0.5, ["99"] = 0.5, bad = 0.5, ["21"] = -1 })
	w.factors("measure_b", { ["20"] = 0.5 })
	w.modParams = digits({ emission_factors__test_factor = 3, dev_tests = 2 }, 21)
	wrap.update(nil, T.mock.engineState(), 1)
	local lv = calls[1].state:get().ecoLevels
	T.near(factors.ecoFactor(lv[20][2]), 0.25, 1e-9)
	T.near(factors.ecoFactor(lv[21][2]), 1.5, 1e-9, "the negative entry skipped, the test factor kept")
	T.eq(lv[99], nil, "entity 99 does not exist")
	-- 0.5 x 2 = 1: no entry
	T.eq(factors.combine({ f = { a = { emissionFactors = { ["7"] = 0.5 } }, b = { emissionFactors = { ["7"] = 2 } } } })[7], nil)
	T.eq(next(factors.combine(nil)), nil)
	T.eq(next(factors.combine({ f = { a = "x", b = { emissionFactors = "y" } } })), nil)
end)

T.test("view: the test setting is left out while dev_tests is off (the default)", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(20); w.industry(21)
	w.factors("measure_a", { ["20"] = 0.5 })
	w.modParams = digits({ emission_factors__test_factor = 3 }, 21)
	wrap.update(nil, T.mock.engineState(), 1)
	local lv = calls[1].state:get().ecoLevels
	T.near(factors.ecoFactor(lv[20][2]), 0.5, 1e-9, "the features' factors stay")
	T.eq(lv[21], nil, "no test factor")
end)

T.test("view: built once per refresh interval, and outside the entity walk", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(30)
	w.factors("measure_a", { ["30"] = 0.5 })
	local reads = 0
	local orig = api.engine.system.gameScriptSystem.getEntityForGameScript
	api.engine.system.gameScriptSystem.getEntityForGameScript = function(n) reads = reads + 1; return orig(n) end
	local realTime = os.time
	local now = 1000
	os.time = function() return now end
	local ok, err = pcall(function()
		local st = T.mock.engineState()
		wrap.update(nil, st, 1)
		wrap.update(nil, st, 1)
		T.eq(reads, 1, "cached")
		-- a change shows after the interval
		w.factors("measure_a", { ["30"] = 1.5 })
		now = now + wrap.REFRESH_S
		wrap.update(nil, st, 1)
		T.eq(reads, 2)
		T.near(calls[3].eco[30], 1.5, 1e-9)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	-- the fake vanilla calls get inside forEachEntityWithComponent, where
	-- every mock engine call raises: it got through, so get made none
	T.near(calls[1].eco[30], 0.5, 1e-9)
end)

T.test("update: the mod's data unreadable, greenify still ignored, one warning per Lua state", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(10)
	api.engine.system.gameScriptSystem.getEntityForGameScript = function() error("boom") end
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 } } }
	wrap.update(nil, real, 1)
	T.eq(calls[1].eco[10], 1)
	wrap.reset(); install(w, calls)
	wrap.update(nil, real, 1)
	T.eq(w.logsWith("cannot read the mod's saved data"), 2, "one per Lua state")
end)

T.test("update: vanilla update via useFn fails -> ug_require of the .tl; both fail -> one warning, retried after RETRY_S", function()
	local w = world()
	local calls = {}
	local fake = fakeVanilla(w, calls)
	wrap.useFnImpl = function() return nil end
	wrap.requireImpl = function(path) w.required2 = path; return { update = fake } end
	wrap.update(nil, T.mock.engineState(), 1)
	T.eq(#calls, 1); T.eq(w.required2, wrap.VANILLA_MODULE)
	-- both fail
	wrap.reset()
	local tries = 0
	wrap.useFnImpl = function() tries = tries + 1; error("no file") end
	wrap.requireImpl = function() return {} end
	local realTime = os.time
	local now = 5000
	os.time = function() return now end
	local ok, err = pcall(function()
		T.eq(wrap.update(nil, T.mock.engineState(), 1), nil)
		wrap.update(nil, T.mock.engineState(), 1)
		T.eq(tries, 1, "not retried every tick")
		now = now + wrap.RETRY_S
		wrap.update(nil, T.mock.engineState(), 1)
		T.eq(tries, 2)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	T.eq(w.logsWith("cannot load the vanilla emissions update"), 1)
end)

T.test("update: params unreadable -> the defaults (on): greenify still ignored", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(10)
	w.paramsFail = true
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 } } }
	wrap.update(nil, real, 1)
	T.truthy(calls[1].state ~= real)
	T.eq(calls[1].eco[10], 1)
	T.eq(w.logsWith("mod params unreadable"), 1)
end)

T.test("emissions.script: the engine's entry calls the wrapper", function()
	local w = world()
	local calls = {}
	install(w, calls)
	local fn = T.mock.useFn(wrap.OWN_UPDATE)
	local real = T.mock.engineState()
	fn(nil, real, 2)
	T.eq(#calls, 1); T.eq(calls[1].dt, 2)
end)

T.test("factors.set: f into a slice, 1 or nil removes, bad values refused", function()
	local s = {}
	T.eq(factors.set(s, 12, 0.5), true)
	T.eq(s.emissionFactors["12"], 0.5)
	T.eq(factors.get(s, 12), 0.5)
	T.eq(factors.set(s, 12, 0.5), false, "unchanged")
	T.eq(factors.set(s, 12, -1), false)
	T.eq(factors.set(s, 12, 0 / 0), false)
	T.eq(factors.set(s, 12, "x"), false)
	T.eq(factors.set(s, 12, 1), true)
	T.eq(s.emissionFactors["12"], nil)
	T.eq(factors.get(s, 12), 1)
	factors.set(s, 13, 2)
	T.eq(factors.set(s, 13, nil), true)
	T.eq(factors.set(nil, 1, 0.5), false)
	T.eq(factors.get(nil, 1), 1)
end)

T.test("monthly line: counts, greenify ignored, test target's emitters; once a month across workers", function()
	local w = world()
	w.industry(10); w.industry(11)
	w.revs[11] = 2
	-- 10: greenified and still the same; 11: rebuilt since (revision 2)
	w.emissionsState = { ecoLevels = {
		[10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 },
		[11] = { { entity = 11, revision = { num = { 1, 0, 0 } } }, 1 },
	}, version = 2 }
	-- 10's construction 50 with two emitting subconstructions
	w.add(50, "CONSTRUCTION", { subconstructions = T.mock.userdata({ 51, 52 }) })
	w.add(51, "EMISSION_EMITTER", { pollutionPower = 2, noisePower = 3 })
	w.add(52, "EMISSION_EMITTER", { pollutionPower = 4, noisePower = 5 })
	api.engine.system.streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e)
		return e == 10 and 50 or nil
	end }
	w.modParams = digits({ emission_factors__test_factor = 2, dev_tests = 2 }, 10)
	w.gameTime = 0
	T.worker({ "emission_factors", "dev_tests" }, w).update(nil, w.state, 1)
	T.eq(w.logsWith("month 0: industries with a factor ~= 1: 1; vanilla greenify ignored: 1 (records 2, e.g. 10 11)"), 1)
	T.eq(w.logsWith("test 10 (e10): factor 0.5, emitters 2 pollutionPower 6 noisePower 8 (vanilla x0.5)"), 1)
	-- another worker, same month: nothing
	T.worker({ "emission_factors", "dev_tests" }, w).update(nil, w.state, 1)
	T.eq(w.logsWith("month 0"), 1)
	-- next month (year 1200 ms in the mock)
	w.gameTime = 100
	T.worker({ "emission_factors", "dev_tests" }, w).update(nil, w.state, 1)
	T.eq(w.logsWith("month 1:"), 1)
end)

T.test("monthly line: a test number that is no industry lists some; no records, no test", function()
	local w = world()
	w.industry(10)
	w.modParams = digits({ emission_factors__test_factor = 3, dev_tests = 2 }, 77)
	T.worker({ "emission_factors", "dev_tests" }, w).update(nil, w.state, 1)
	T.eq(w.logsWith("vanilla greenify ignored: 0 (records 0)"), 1)
	T.eq(w.logsWith("test 77: no such industry; 1 industries, e.g. 10 e10"), 1)
	-- dev_tests off: the same setting gives no test line
	local w3 = world()
	w3.industry(10)
	w3.modParams = digits({ emission_factors__test_factor = 3 }, 77)
	T.worker({ "emission_factors", "dev_tests" }, w3).update(nil, w3.state, 1)
	T.eq(w3.logsWith("month 0:"), 1)
	T.eq(w3.logsWith("test "), 0)
	local w2 = world()
	T.worker("emission_factors", w2).update(nil, w2.state, 1)
	T.eq(w2.logsWith("month 0:"), 1)
	T.eq(w2.logsWith("test "), 0)
end)

T.test("onDisable: the feature's own factors are cleared", function()
	local w = world()
	T.worker("emission_factors", w).update(nil, w.state, 1)
	local slice = w.state.data.f.emission_factors
	T.eq(type(slice.emissionFactors), "table")
	w.state.data.f.emission_factors.emissionFactors = { ["5"] = 0.5 }
	w.modParams = { emission_factors = 1 }
	T.worker("emission_factors", w).update(nil, w.state, 1)
	T.eq(next(w.state.data.f.emission_factors.emissionFactors), nil)
end)

T.test("greenify tool: hidden while on, also with greenify_off off; both on is one patch", function()
	local g = T.feature("greenify_off")
	local match = require "hummer_age_of_mobility::/features/greenify_off/match.lua"
	local RES = "gui/construction/tools/industry_greenify_tool.res.lua"
	-- greenify_off off, emission_factors on
	local w = world()
	T.dispatch.installModifiers({ g, f }, T.options({ g, f }, { greenify_off = 1 }), addModifier)
	local r = w.applyModifiers("loadGameRes", RES, { data = {} })
	T.eq(r.data.isDisabledFn.fileName, match.DISABLED_REF)
	T.eq(w.applyModifiers("loadGameRes", "gui/construction/tools/other_tool.res", { data = {} }).data.isDisabledFn, nil)
	-- both on: the same result, another mod's fn kept once in previous
	w = world()
	T.dispatch.installModifiers({ g, f }, T.options({ g, f }, {}), addModifier)
	r = w.applyModifiers("loadGameRes", RES, { data = { isDisabledFn = { fileName = "x::/y@z" } } })
	T.eq(r.data.isDisabledFn.fileName, match.DISABLED_REF)
	T.eq(r.data.isDisabledFn.params.previous.fileName, "x::/y@z")
	T.eq(w.logsWith("replaced another isDisabledFn"), 1, "logged by the first only")
	-- emission_factors off, greenify_off off: vanilla tool
	w = world()
	T.dispatch.installModifiers({ g, f }, T.options({ g, f }, { greenify_off = 1, emission_factors = 1 }), addModifier)
	T.eq(w.applyModifiers("loadGameRes", RES, { data = {} }).data.isDisabledFn, nil)
end)

T.test("test settings: every name is marked (dev) / （開発用）", function()
	for _, p in ipairs(f.params) do
		T.truthy(p.name.ja:find("（開発用）", 1, true) == 1, p.key)
		T.truthy(p.name.en:find("(dev)", 1, true) == 1, p.key)
	end
end)
