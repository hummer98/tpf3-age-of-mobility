-- emission_factors: the loadGameScript wrap of the vanilla emissions update,
-- the state it hands that update (the mod's factors, no greenify records),
-- the test setting and the monthly line.
local T = ...

local f = T.feature("emission_factors")
local wrap = require "hummer_age_of_mobility::/features/emission_factors/wrap.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local test = require "hummer_age_of_mobility::/features/emission_factors/test_setting.lua"
local cleanup = require "hummer_age_of_mobility::/features/emission_factors/cleanup.lua"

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
	-- the options of an earlier test's installModifiers would otherwise
	-- answer for unreadable params (wrap.options)
	T.registry.loadOptions = nil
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
				eco = math.max(0, 1 - rec[2] * 0.9)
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
	T.eq(w.logsWith("(factors on)"), 1)
	-- another game script is left alone, without a line
	local other = w.applyModifiers("loadGameScript", "::/game_mechanics/industries/industry_workers.gs", VANILLA_GS())
	T.eq(other.updateScript.fileName, "emissions.script@update")
	T.eq(w.logsWith("wrapped"), 1)
	-- a non-table passes on as it is
	T.eq(w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", nil), nil)
end)

-- D-20261211-08 addendum 1: the town pollution rating formula is kept
-- whether the factors are on or off, so the wrap goes in either way; the
-- greenify tool (loadGameRes) only while on
T.test("modifier: switched off, still wrapped (the rating formula), the greenify tool left as it is", function()
	local w = world()
	T.dispatch.installModifiers({ f }, T.options({ f }, { emission_factors = 1 }), addModifier)
	local s = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", VANILLA_GS())
	T.eq(s.updateScript.fileName, wrap.OWN_UPDATE)
	T.eq(s.updateScript.params, nil, "no params added")
	T.eq(s.handleEventScript.fileName, "emissions.script@handleEvent")
	T.eq(w.logsWith("emission_factors: wrapped ::/game_mechanics/emission/emissions.gs"), 1)
	T.eq(w.logsWith("(factors off)"), 1)
	T.eq(w.modifiers.loadGameRes, nil, "no loadGameRes modifier while off")
	-- another mod's update stays first while off too
	local other = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs",
		{ updateScript = { fileName = "other_mod::/emissions_x.script@update" } })
	T.eq(other.updateScript.fileName, "other_mod::/emissions_x.script@update")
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
	-- already on the 40459 rating formula: normalize.lua has nothing to write
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 } }, version = 3,
		normalizeEmissionsOnProductivity = true }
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
	T.near(calls[2].eco[10], 0.1, 1e-9)
	T.eq(real.sets, 0, "already on the formula: nothing written while off either")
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

T.test("proxy: get answers the view, set does nothing, the rest reach the real state", function()
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [5] = "vanilla" }, x = 1 }
	local view = factors.view({})
	local p = factors.proxy(real, view)
	T.eq(p:get(), view); T.eq(p:get(), view, "the same table every call")
	T.eq(p:get().ecoLevels[5], nil)
	p:set({ x = 2 })
	T.eq(real.sets, 0, "set does not reach the real state")
	T.eq(real.data.x, 1); T.eq(real.data.ecoLevels[5], "vanilla")
	T.eq(p:hasEventSubscriptions(), false)
	p:subscribeToEvent("MakeGreen")
	T.eq(p:hasEventSubscriptions(), true)
	T.eq(p.data.x, 1, "fields read through")
end)

T.test("view: normalizeEmissionsOnProductivity true and version 3 from the start", function()
	local v = factors.view({})
	T.eq(v.normalizeEmissionsOnProductivity, true)
	T.eq(v.version, 3)
	T.eq(factors.STATE_VERSION, 3)
end)

T.test("proxy: the 40459 update's normalize write leaves the real state as it was (D-20261211-01)", function()
	local real = T.mock.engineState()
	local green = { { entity = 7, revision = { num = { 1, 0, 0 } } }, 1 }
	real.data = { ecoLevels = { [7] = green }, version = 3, normalizeEmissionsOnProductivity = true }
	-- emissions.script.tl 36-41 (build 40459), with a view without the flag
	-- and with the mod's view
	for _, view in ipairs({ { ecoLevels = {}, version = 2 }, factors.view({}) }) do
		local p = factors.proxy(real, view)
		local simState = p:get()
		if simState and simState.normalizeEmissionsOnProductivity == nil then
			simState.normalizeEmissionsOnProductivity = true
			p:set(simState)
		end
	end
	T.eq(real.sets, 0)
	T.eq(real.data.ecoLevels[7], green, "the vanilla greenify record stays")
	T.eq(real.data.version, 3)
end)

T.test("view: factor 1 left out, 0.5 -> level 0.5556, 1.5 -> -0.5556, vanilla ecoFactor 0.5 / 1.5", function()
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
	T.near(view.ecoLevels[11][2], 0.5 / 0.9, 1e-9)
	T.near(view.ecoLevels[12][2], -0.5 / 0.9, 1e-9)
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

T.test("update: params unreadable, the load's options in this Lua state answer (off: the real state, no clean-up)", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.industry(10)
	w.paramsFail = true
	T.registry.loadOptions = T.options({ f }, { emission_factors = 1 })
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = { { entity = 10, revision = { num = { 1, 0, 0 } } }, 1 },
		[16512] = { { entity = 16512, revision = { num = { 1, 0, 0 } } }, 0.5556 } },
		version = 3, normalizeEmissionsOnProductivity = false }
	wrap.update(nil, real, 1)
	T.eq(calls[1].state, real)
	T.near(calls[1].eco[10], 0.1, 1e-9)
	T.truthy(real.data.ecoLevels[16512], "no clean-up while off")
	T.eq(real.data.normalizeEmissionsOnProductivity, true, "the rating formula kept")
	-- the load's options on: the mod's view
	wrap.reset(); install(w, calls)
	T.registry.loadOptions = T.options({ f }, {})
	wrap.update(nil, real, 1)
	T.truthy(calls[2].state ~= real)
	T.registry.loadOptions = nil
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

------------------------------------------------------------------------
-- clean-up of the records the mod wrote into the real state before
-- 96aa7e05 (D-20261211-01 addendum 1)
------------------------------------------------------------------------

local function rec(e, level, rev)
	return { { entity = e, revision = { num = { rev or 1, 0, 0 } } }, level }
end

-- a real state as an overwritten 40459 save holds it: the mod's view
-- (x0.5 at 0.9 per level, x1.5) next to a vanilla greenify record
local function overwritten()
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [16512] = rec(16512, (1 - 0.5) / 0.9), [20] = rec(20, (1 - 1.5) / 0.9),
		[16534] = rec(16534, 1) }, version = 2, normalizeEmissionsOnProductivity = true }
	return real
end

T.test("cleanup: the mod's records (fraction, below 0) leave the real state, the vanilla level 1 stays, one log line", function()
	local w = world()
	local calls = {}
	install(w, calls)
	cleanup.last = nil
	local real = overwritten()
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1)
	T.eq(real.data.ecoLevels[16512], nil)
	T.eq(real.data.ecoLevels[20], nil)
	T.eq(real.data.ecoLevels[16534][2], 1, "the vanilla greenify record stays")
	T.eq(real.data.ecoLevels[16534][1].entity, 16534)
	T.eq(w.logsWith("emission_factors: removed 2 old AoM records from the vanilla greenify state (industries 20 16512); kept 1"), 1)
	T.eq(cleanup.last.removed, 2)
	T.eq(cleanup.last.industries[1], 20); T.eq(cleanup.last.industries[2], 16512)
	T.eq(cleanup.last.kept[1].industry, 16534)
	T.eq(cleanup.last.kept[1].reason, "whole level (vanilla greenify)")
	-- the vanilla update still ran, with the mod's view
	T.eq(#calls, 1); T.truthy(calls[1].state ~= real)
end)

T.test("cleanup: version and normalizeEmissionsOnProductivity go back as they were read", function()
	for _, case in ipairs({ { 2, true }, { 3, false }, { 2, nil }, { nil, nil } }) do
		local w = world()
		install(w, {})
		local real = overwritten()
		real.data.version, real.data.normalizeEmissionsOnProductivity = case[1], case[2]
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1)
		T.eq(real.data.version, case[1], "version")
		T.eq(real.data.normalizeEmissionsOnProductivity, case[2], "normalize")
	end
end)

T.test("cleanup: kept: whole levels, level 0, odd shapes; an industry without a mod factor with level 1 -> no write", function()
	local w = world()
	install(w, {})
	w.factors("measure_a", { ["30"] = 0.5 })
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [10] = rec(10, 1), [11] = rec(11, 2), [12] = rec(12, 0), [13] = 4, [14] = { 1, 0.5 },
		[15] = rec(15, 0 / 0) }, version = 3, normalizeEmissionsOnProductivity = true }
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 0)
	local _, kept = cleanup.classify(real.data.ecoLevels)
	T.eq(#kept, 6)
	local why = {}
	for _, k in ipairs(kept) do why[k.industry] = k.reason end
	T.eq(why[10], "whole level (vanilla greenify)"); T.eq(why[11], "whole level (vanilla greenify)")
	T.eq(why[12], "level 0"); T.eq(why[13], "not a record"); T.eq(why[14], "not a record")
	T.eq(why[15], "level not a number")
	T.eq(w.logsWith("removed"), 0)
end)

T.test("cleanup: a fraction on an industry the mod has no factor for now (test setting off since) is removed too", function()
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [16512] = rec(16512, 0.5556) }, version = 3, normalizeEmissionsOnProductivity = false }
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1)
	T.eq(next(real.data.ecoLevels), nil)
end)

T.test("cleanup: a new game (no state), no ecoLevels, empty ecoLevels -> nothing removed (only normalize.lua writes)", function()
	for _, data in ipairs({ false, { normalizeEmissionsOnProductivity = true }, { ecoLevels = {}, version = 3 } }) do
		local w = world()
		install(w, {})
		cleanup.last = nil
		local real = T.mock.engineState()
		real.data = data or nil
		wrap.update(nil, real, 0.5)
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1, "the rating formula, once")
		T.eq(cleanup.last, nil)
		T.eq(w.logsWith("removed"), 0)
	end
	T.eq(#(cleanup.strip(nil)), 0)
	T.eq(#(cleanup.strip({})), 0)
end)

T.test("cleanup: twice, or once per Lua state, the same result; written once; the state read once after it is clean", function()
	local w = world()
	install(w, {})
	local real = overwritten()
	real.data.version = 3 -- on the 40459 rating formula: only the clean-up writes
	local gets = 0
	local get = real.get
	real.get = function(self) gets = gets + 1; return get(self) end
	wrap.update(nil, real, 0.5)
	local after = real.data
	wrap.update(nil, real, 0.5)
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1)
	T.eq(gets, 4, "clean-up: one read to write, one to find it clean, then none; normalize.lua: one a call, not in the call the clean-up wrote")
	-- another Lua state (a fresh cache) finds it clean: no write
	wrap.reset(); install(w, {})
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1)
	T.eq(real.data, after)
	-- strip on the same table twice
	local t = { ecoLevels = { [1] = rec(1, 0.3), [2] = rec(2, 1) } }
	T.eq(#cleanup.strip(t), 1)
	T.eq(#cleanup.strip(t), 0)
	T.eq(t.ecoLevels[2][2], 1)
end)

T.test("cleanup: paused (dt 0) too; the vanilla update gets the real state, now clean", function()
	local w = world()
	local calls = {}
	install(w, calls)
	local real = overwritten()
	wrap.update(nil, real, 0)
	T.eq(real.sets, 1)
	T.eq(calls[1].state, real)
	T.eq(real.data.ecoLevels[16512], nil)
end)

T.test("cleanup: a write that does not stick stops after MAX_WRITES with one warning; a get error never stops the update", function()
	local w = world()
	local calls = {}
	install(w, calls)
	local real = overwritten()
	real.data.version = 3 -- normalize.lua has nothing to write
	real.set = function(self) self.sets = self.sets + 1 end
	for _ = 1, cleanup.MAX_WRITES + 3 do wrap.update(nil, real, 0.5) end
	T.eq(real.sets, cleanup.MAX_WRITES)
	T.eq(w.logsWith("WARNING the mod's old records are still in the emissions state after " .. cleanup.MAX_WRITES .. " writes: 2 left"), 1)
	wrap.reset(); install(w, calls)
	local bad = T.mock.engineState()
	bad.get = function() error("boom") end
	local n = #calls
	wrap.update(nil, bad, 0.5)
	T.eq(#calls, n + 1, "the vanilla update ran")
	T.eq(w.logsWith("WARNING cannot read the emissions state to remove"), 1)
	T.eq(w.logsWith("WARNING cannot read the emissions state to keep the town pollution rating formula"), 1)
end)

T.test("cleanup: inspect reads the real state through GAME_SCRIPT without writing", function()
	local w = world()
	cleanup.last = nil
	w.emissionsState = { ecoLevels = { [16512] = rec(16512, 0.5556), [16534] = rec(16534, 1) }, version = 3,
		normalizeEmissionsOnProductivity = false }
	local r = cleanup.inspect()
	T.eq(r.records, 2); T.eq(#r.aom, 1); T.eq(r.aom[1], 16512)
	T.eq(r.kept[1].industry, 16534); T.eq(r.kept[1].level, 1)
	T.eq(r.version, 3); T.eq(r.normalize, false); T.eq(r.last, nil)
	T.eq(w.emissionsState.ecoLevels[16512][2], 0.5556, "read only")
	w.emissionsState = nil
	T.truthy(cleanup.inspect().state, "why it could not read")
end)

T.test("cleanup: f = 0.1 (advanced 0.15 x 4/6) makes level 1 at 0.9 per level: it cannot be told from vanilla and stays", function()
	local w = world()
	install(w, {})
	local level = factors.level(0.15 * 4 / 6, 0.9)
	T.near(level, 1, 1e-9)
	local real = T.mock.engineState()
	real.data = { ecoLevels = { [40] = rec(40, 1) }, version = 3, normalizeEmissionsOnProductivity = true }
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 0)
	T.eq(real.data.ecoLevels[40][2], 1)
end)

------------------------------------------------------------------------
-- the town pollution rating on the 40459 formula: version 3 and
-- normalizeEmissionsOnProductivity true in the real state (D-20261211-08)
------------------------------------------------------------------------

local normalize = require "hummer_age_of_mobility::/features/emission_factors/normalize.lua"

local function on(real)
	return real.data.normalizeEmissionsOnProductivity == true and real.data.version == 3
end

T.test("normalize: nil state (new game), normalize nil / false, version nil / 2 / 3 -> on, one write, one log line", function()
	local cases = {
		{ nil, "nil", "nil" },
		{ {}, "nil", "nil" },
		{ { normalizeEmissionsOnProductivity = true }, "nil", "true" },                  -- a vanilla new game
		{ { version = 3, normalizeEmissionsOnProductivity = false }, "3", "false" },    -- after handleLegacy
		{ { version = 2, normalizeEmissionsOnProductivity = true }, "2", "true" },      -- AoM before 96aa7e05
		{ { version = 3 }, "3", "nil" },
	}
	for i, case in ipairs(cases) do
		local w = world()
		install(w, {})
		normalize.last = nil
		w.gameTime = 1234000
		local real = T.mock.engineState()
		real.data = case[1]
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1, "case " .. i)
		T.truthy(on(real), "case " .. i)
		local mark = real.data[normalize.MARK]
		T.eq(mark.fromVersion, case[2]); T.eq(mark.fromNormalize, case[3])
		T.eq(mark.version, 3); T.eq(mark.gameTime, 1234000); T.eq(mark.writes, 1)
		T.truthy(type(mark.at) == "number")
		T.eq(normalize.last.fromVersion, case[2]); T.eq(normalize.last.gameTime, 1234000)
		T.eq(w.logsWith("emission_factors: town pollution rating on the 40459 formula: normalizeEmissionsOnProductivity "
			.. case[3] .. " -> true, version " .. case[2] .. " -> 3"), 1)
		-- read back on: no more writes
		wrap.update(nil, real, 0.5); wrap.update(nil, real, 0)
		T.eq(real.sets, 1, "case " .. i .. " written once")
	end
end)

T.test("normalize: already on (version 3, true) -> read only, never written", function()
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.data = { version = 3, normalizeEmissionsOnProductivity = true, ecoLevels = { [16534] = rec(16534, 1) } }
	local gets = 0
	local get = real.get
	real.get = function(self) gets = gets + 1; return get(self) end
	for _ = 1, 5 do wrap.update(nil, real, 0.5) end
	T.eq(real.sets, 0)
	T.eq(gets, 1 + 5, "the clean-up once, normalize.lua each call")
	T.eq(real.data[normalize.MARK], nil)
	T.eq(w.logsWith("40459 formula"), 0)
end)

T.test("normalize: paused (dt 0) right after a load writes too; handleLegacy setting it back later is put right again", function()
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.data = { version = 3, normalizeEmissionsOnProductivity = false }
	wrap.update(nil, real, 0)
	T.truthy(on(real))
	T.eq(real.sets, 1)
	-- the next load in the same Lua state: handleLegacy finds version 3 and
	-- leaves it; were it set back anyway, the next call writes again
	real.data.normalizeEmissionsOnProductivity = false
	wrap.update(nil, real, 0)
	T.truthy(on(real))
	T.eq(real.sets, 2)
	T.eq(real.data[normalize.MARK].writes, 2, "counted over the save's life")
end)

T.test("normalize: ecoLevels are never touched (vanilla records, odd shapes, the pre-version-2 integers)", function()
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	local levels = { [16534] = rec(16534, 1), [12] = rec(12, 0), [13] = 4 }
	real.data = { version = 3, normalizeEmissionsOnProductivity = false, ecoLevels = levels }
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1)
	T.eq(real.data.ecoLevels[16534][2], 1); T.eq(real.data.ecoLevels[16534][1].entity, 16534)
	T.eq(real.data.ecoLevels[12][2], 0); T.eq(real.data.ecoLevels[13], 4)
	local n = 0
	for _ in pairs(real.data.ecoLevels) do n = n + 1 end
	T.eq(n, 3)
end)

T.test("normalize: version nil or below 2 with eco levels keeps its version (only handleLegacy converts them); above 3 is left", function()
	for _, case in ipairs({ { nil, nil }, { 1, 1 }, { 4, 4 } }) do
		local w = world()
		install(w, {})
		local real = T.mock.engineState()
		real.data = { version = case[1], normalizeEmissionsOnProductivity = false, ecoLevels = { [7] = 1 } }
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1)
		T.eq(real.data.normalizeEmissionsOnProductivity, true)
		T.eq(real.data.version, case[2])
		T.eq(real.data.ecoLevels[7], 1)
		-- normalize on, the version left: nothing more to write
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1)
	end
	-- version 2 with levels is past the conversion: set to 3
	local p = normalize.plan({ version = 2, normalizeEmissionsOnProductivity = true, ecoLevels = { [7] = rec(7, 1) } })
	T.eq(p.version, 3)
	T.eq(normalize.plan({ version = 3, normalizeEmissionsOnProductivity = true }), nil)
	T.eq(select(2, normalize.plan(5)), "not a table")
end)

T.test("normalize: no set / set raising / get raising: pcall-guarded, one warning, the vanilla update runs, retried after RETRY_S", function()
	local realTime = os.time
	local now = 1000
	os.time = function() return now end
	local ok, err = pcall(function()
		local w = world()
		local calls = {}
		install(w, calls)
		local real = T.mock.engineState()
		real.data = { version = 3, normalizeEmissionsOnProductivity = false }
		real.set = nil
		wrap.update(nil, real, 0.5)
		wrap.update(nil, real, 0.5)
		T.eq(#calls, 2, "the vanilla update ran")
		T.eq(real.data.normalizeEmissionsOnProductivity, false)
		T.eq(w.logsWith("WARNING cannot write the emissions state to keep the town pollution rating formula"), 1)
		-- after the pause it tries again, now with a working set
		real.set = T.mock.engineState().set
		now = now + normalize.RETRY_S
		wrap.update(nil, real, 0.5)
		T.truthy(on(real))
		-- set raising
		wrap.reset(); install(w, calls)
		real.data.normalizeEmissionsOnProductivity = false
		real.set = function() error("boom") end
		wrap.update(nil, real, 0.5)
		T.eq(#calls, 4)
		T.eq(w.logsWith("WARNING cannot write the emissions state to keep the town pollution rating formula"), 2)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("normalize: a write that does not stick: MAX_WRITES, one warning, a pause of RETRY_S, then again", function()
	local realTime = os.time
	local now = 1000
	os.time = function() return now end
	local ok, err = pcall(function()
		local w = world()
		install(w, {})
		local real = T.mock.engineState()
		real.data = { version = 3, normalizeEmissionsOnProductivity = false }
		real.set = function(self) self.sets = self.sets + 1 end
		for _ = 1, normalize.MAX_WRITES + 5 do wrap.update(nil, real, 0.5) end
		T.eq(real.sets, normalize.MAX_WRITES)
		T.eq(w.logsWith("WARNING the emissions state is still off the 40459 rating formula (normalizeEmissionsOnProductivity false, version 3) after " .. normalize.MAX_WRITES .. " writes"), 1)
		now = now + normalize.RETRY_S
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, normalize.MAX_WRITES + 1)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
end)

T.test("normalize: after the clean-up: not in the call the clean-up wrote, the next call; one write a call, both kept", function()
	local w = world()
	install(w, {})
	local real = overwritten()
	real.data.version = 3
	real.data.normalizeEmissionsOnProductivity = false
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1, "the clean-up only")
	T.eq(real.data.normalizeEmissionsOnProductivity, false)
	T.eq(real.data.ecoLevels[16512], nil)
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 2)
	T.truthy(on(real))
	T.eq(real.data.ecoLevels[16512], nil, "the clean-up's removal stays")
	T.eq(real.data.ecoLevels[16534][2], 1)
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 2)
end)

T.test("normalize: inspect reads the real state through GAME_SCRIPT without writing", function()
	local w = world()
	normalize.last = nil
	w.emissionsState = { version = 3, normalizeEmissionsOnProductivity = false }
	local r = normalize.inspect()
	T.eq(r.on, false); T.eq(r.version, 3); T.eq(r.normalize, false); T.eq(r.mark, nil); T.eq(r.last, nil)
	w.emissionsState = { version = 3, normalizeEmissionsOnProductivity = true,
		[normalize.MARK] = { at = 5, gameTime = 7, fromVersion = "3", fromNormalize = "false", version = 3, writes = 1 } }
	r = normalize.inspect()
	T.eq(r.on, true); T.eq(r.mark.fromNormalize, "false"); T.eq(r.mark.gameTime, 7)
	T.eq(w.emissionsState.normalizeEmissionsOnProductivity, true, "read only")
	w.emissionsState = nil
	r = normalize.inspect()
	T.eq(r.on, false); T.truthy(r.state, "why it could not read")
end)

-- updateLegacyState of build 40459 (emission_legacy_util.tl 8-48) as the
-- engine runs it on load through handleLegacy (emissions.script.tl 301-308)
local function handleLegacy(real)
	local st = real:get()
	if not st or st.version == 3 then return end
	local v = st.version or -1
	if v < 2 and st.ecoLevels then
		local out = {}
		for k, lv in pairs(st.ecoLevels) do
			out[k] = type(lv) == "number" and rec(k, lv) or lv
		end
		st.ecoLevels = out
	end
	if v < 3 then st.normalizeEmissionsOnProductivity = false end
	st.version = 3
	real:set(st)
end

T.test("normalize: with the base's handleLegacy before or after the first update of a load, on after that update", function()
	-- a new game played and saved (version nil), loaded: legacy first
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.data = { normalizeEmissionsOnProductivity = true }
	handleLegacy(real)
	T.eq(real.data.normalizeEmissionsOnProductivity, false)
	wrap.update(nil, real, 0)
	T.truthy(on(real))
	-- saved with AoM, loaded: legacy finds version 3, nothing to do; no write
	local sets = real.sets
	handleLegacy(real)
	wrap.update(nil, real, 0)
	T.eq(real.sets, sets)
	T.truthy(on(real))
	-- the update first (version 2 of AoM before 96aa7e05), then legacy
	wrap.reset(); install(w, {})
	real = T.mock.engineState()
	real.data = { version = 2, normalizeEmissionsOnProductivity = true, ecoLevels = { [16534] = rec(16534, 1) } }
	wrap.update(nil, real, 0)
	T.truthy(on(real))
	handleLegacy(real)
	T.truthy(on(real), "legacy leaves version 3 alone")
	-- an old save, version nil, integer levels: the version is left for the
	-- legacy conversion, which runs on the next load; the update after it
	-- puts normalize right again
	wrap.reset(); install(w, {})
	real = T.mock.engineState()
	real.data = { ecoLevels = { [7] = 1 } }
	wrap.update(nil, real, 0)
	T.eq(real.data.version, nil); T.eq(real.data.normalizeEmissionsOnProductivity, true)
	handleLegacy(real)
	T.eq(real.data.ecoLevels[7][2], 1, "converted by legacy")
	T.eq(real.data.normalizeEmissionsOnProductivity, false)
	wrap.update(nil, real, 0)
	T.truthy(on(real))
	T.eq(real.data.ecoLevels[7][2], 1)
end)

T.test("normalize: a clean-up that raises is not tried again and does not hold the rating formula back", function()
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.data = { version = 3, normalizeEmissionsOnProductivity = false }
	local step = cleanup.step
	local n = 0
	cleanup.step = function() n = n + 1; error("boom") end
	local ok, err = pcall(function()
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 0, "not in the call the clean-up raised")
		wrap.update(nil, real, 0.5)
		T.truthy(on(real))
		T.eq(n, 1)
	end)
	cleanup.step = step
	if not ok then error(err, 0) end
end)

T.test("normalize: plan: a version that is not a number, ecoLevels not a table; an odd state warns once and is left", function()
	local p = normalize.plan({ version = "3", normalizeEmissionsOnProductivity = false })
	T.eq(p.version, nil); T.eq(p.normalize, true)
	p = normalize.plan({ normalizeEmissionsOnProductivity = true, ecoLevels = 5 })
	T.eq(p.version, 3)
	local w = world()
	install(w, {})
	local real = T.mock.engineState()
	real.get = function() return 42 end
	wrap.update(nil, real, 0.5); wrap.update(nil, real, 0.5)
	T.eq(real.sets, 0)
	T.eq(w.logsWith("WARNING the emissions state is not a table: left as it is"), 1)
end)

------------------------------------------------------------------------
-- the factors switched off: the rating formula is still kept
-- (D-20261211-08 addendum 1), the factors and the clean-up are not
------------------------------------------------------------------------

T.test("normalize, factors off: nil state, normalize nil / false, version nil / 2 -> on; the real state to vanilla; no clean-up", function()
	local cases = {
		{ nil, "nil", "nil" },
		{ { normalizeEmissionsOnProductivity = true }, "nil", "true" },
		{ { version = 3, normalizeEmissionsOnProductivity = false }, "3", "false" },
		{ { version = 2 }, "2", "nil" },
	}
	for i, case in ipairs(cases) do
		local w = world()
		local calls = {}
		install(w, calls)
		w.modParams = { emission_factors = 1 }
		local real = T.mock.engineState()
		real.data = case[1]
		wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1, "case " .. i)
		T.truthy(on(real), "case " .. i)
		T.eq(real.data[normalize.MARK].fromVersion, case[2]); T.eq(real.data[normalize.MARK].fromNormalize, case[3])
		T.eq(calls[1].state, real, "case " .. i .. ": the real state, no proxy")
		T.eq(w.logsWith("normalizeEmissionsOnProductivity " .. case[3] .. " -> true, version " .. case[2] .. " -> 3"), 1)
		-- paused too, and nothing more once on
		wrap.update(nil, real, 0); wrap.update(nil, real, 0.5)
		T.eq(real.sets, 1, "case " .. i .. " written once")
		T.eq(#calls, 3)
	end
end)

T.test("normalize, factors off: the mod's old records stay (no clean-up), greenify counts, the formula is written in the first call", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.modParams = { emission_factors = 1 }
	w.industry(16534)
	cleanup.last = nil
	local real = overwritten()
	real.data.normalizeEmissionsOnProductivity = false
	wrap.update(nil, real, 0.5)
	T.eq(real.sets, 1, "normalize.lua only")
	T.truthy(on(real))
	T.truthy(real.data.ecoLevels[16512], "AoM's old record kept while off")
	T.truthy(real.data.ecoLevels[20])
	T.eq(real.data.ecoLevels[16534][2], 1)
	T.eq(cleanup.last, nil)
	T.eq(w.logsWith("old AoM records"), 0)
	T.eq(calls[1].state, real)
	T.near(calls[1].eco[16534], 0.1, 1e-9, "vanilla greenify counts")
	for _ = 1, 3 do wrap.update(nil, real, 0.5) end
	T.eq(real.sets, 1)
	T.truthy(real.data.ecoLevels[16512])
	-- switched on with the next load: the clean-up runs then
	w.modParams = {}
	wrap.reset(); install(w, calls)
	wrap.update(nil, real, 0.5)
	T.eq(real.data.ecoLevels[16512], nil)
	T.eq(real.sets, 2)
end)

T.test("normalize, factors off: the 40459 vanilla update on the real state (sets a nil normalize) does not undo it, also with a stale read", function()
	-- emissions.script.tl 35-41 (build 40459): normalize nil -> true, set
	local function vanilla40459(stale)
		return function(_, state, dt)
			if dt == 0 then return end
			local st = stale and stale.data or state:get()
			if st and st.normalizeEmissionsOnProductivity == nil then
				st.normalizeEmissionsOnProductivity = true
				state:set(st)
			end
		end
	end
	-- the read sees the write of the same call: vanilla writes nothing
	local w = world()
	w.modParams = { emission_factors = 1 }
	wrap.useFnImpl = function() return vanilla40459(nil) end
	local real = T.mock.engineState()
	real.data = {}
	wrap.update(nil, real, 0.5)
	T.truthy(on(real)); T.eq(real.sets, 1)
	-- the read gives the state from before the write: vanilla's set takes
	-- the version back; the next call writes it again, then it stays
	w = world()
	w.modParams = { emission_factors = 1 }
	local before = {}
	wrap.useFnImpl = function() return vanilla40459(before) end
	real = T.mock.engineState()
	real.data = {}
	local get = real.get
	real.get = function(self) local d = get(self); before.data = get(self); return d end
	wrap.update(nil, real, 0.5)
	T.eq(real.data.version, nil, "vanilla's stale set won")
	T.eq(real.data.normalizeEmissionsOnProductivity, true)
	wrap.update(nil, real, 0.5)
	T.truthy(on(real))
	local sets = real.sets
	for _ = 1, 3 do wrap.update(nil, real, 0.5) end
	T.truthy(on(real)); T.eq(real.sets, sets)
end)

T.test("update: params unreadable, no load's options: the clean-up waits (a feature switched off may be behind the defaults), the formula is kept", function()
	local w = world()
	local calls = {}
	install(w, calls)
	w.paramsFail = true
	cleanup.last = nil
	local real = overwritten()
	real.data.version = 3
	real.data.normalizeEmissionsOnProductivity = false
	wrap.update(nil, real, 0.5)
	T.truthy(real.data.ecoLevels[16512], "not removed on the defaults")
	T.eq(cleanup.last, nil)
	T.truthy(on(real), "the rating formula written")
	-- the params read, on: the clean-up runs
	w.paramsFail = false
	wrap.update(nil, real, 0.5)
	T.eq(real.data.ecoLevels[16512], nil)
	-- the params read, off: it never runs
	wrap.reset(); install(w, calls)
	w.modParams = { emission_factors = 1 }
	real = overwritten()
	for _ = 1, 3 do wrap.update(nil, real, 0.5) end
	T.truthy(real.data.ecoLevels[16512])
end)

------------------------------------------------------------------------
-- build 40461: the update reads ecoFactor from a record's third element
-- (emissions.script.tl 205, build 40461)
------------------------------------------------------------------------

-- The industry part of the vanilla update as build 40461 has it
-- (emissions.script.tl 200-206: ecoFactor = ecoLevel[3] when entity and
-- revision match, else nil; 62: emissionResult.ecoFactor or 1), and as
-- build 40460 (and 40444) has it (201: max(0, 1 - ecoLevel[2] * R)).
local function fakeVanillaOf(build, w, calls)
	return function(userParams, state, dt)
		local call = { params = userParams, state = state, dt = dt, eco = {} }
		calls[#calls + 1] = call
		api.engine.forEachEntityWithComponent(function(e)
			local simState = state:get()
			local ecoFactor = nil
			if simState and simState.ecoLevels then
				local now = { entity = e, revision = { num = { w.revs[e] or 1 } } }
				local ecoLevel = simState.ecoLevels[e]
				if ecoLevel and ecoLevel[1].entity == now.entity and ecoLevel[1].revision.num[1] == now.revision.num[1] then
					if build == 40461 then
						ecoFactor = ecoLevel[3]
					else
						ecoFactor = math.max(0, 1.0 - ecoLevel[2] * 0.9)
					end
				end
			end
			call.eco[e] = ecoFactor or 1
		end, "INDUSTRY")
	end
end

T.test("U1: factors.ecoLevels: each record is { entityAndRevision, level, f } (40461 reads [3], 40460 and 40444 [2])", function()
	local w = world()
	w.industry(30); w.industry(31); w.industry(32)
	w.revs[31] = 4
	local out, gone = factors.ecoLevels({ [30] = 0.5, [31] = 1.5, [32] = 0, [99] = 0.5 }, 0.9)
	T.eq(gone, 1, "entity 99 does not exist")
	for e, f in pairs({ [30] = 0.5, [31] = 1.5, [32] = 0 }) do
		local r = out[e]
		T.eq(#r, 3, "three elements for " .. e)
		T.eq(r[1].entity, e)
		T.near(r[2], (1 - f) / 0.9, 1e-12, "the level for " .. e)
		T.eq(r[3], f, "the factor itself for " .. e)
	end
	T.eq(out[31][1].revision.num[1], 4, "the current revision")
	-- the level follows the reduction per level handed in; the factor does not
	local o8 = factors.ecoLevels({ [30] = 0.5 }, 0.8)
	T.near(o8[30][2], 0.5 / 0.8, 1e-12)
	T.eq(o8[30][3], 0.5)
end)

T.test("U2: the wrapped update gives ecoFactor = f on a 40461-shaped and a 40460-shaped vanilla update (0.25, 0.5, 1.5, 0)", function()
	for _, build in ipairs({ 40461, 40460 }) do
		local w = world()
		local calls = {}
		wrap.useFnImpl = function(ref)
			w.resolved = ref
			return fakeVanillaOf(build, w, calls)
		end
		wrap.requireImpl = function() error("not needed") end
		local want = { [40] = 0.25, [41] = 0.5, [42] = 1.5, [43] = 0 }
		for e in pairs(want) do w.industry(e) end
		w.industry(44)
		w.factors("measure_a", { ["40"] = 0.25, ["41"] = 0.5, ["42"] = 1.5, ["43"] = 0 })
		local real = T.mock.engineState()
		real.data = { version = 4, normalizeEmissionsOnProductivity = true,
			ecoLevels = { [44] = { { entity = 44, revision = { num = { 1, 0, 0 } } }, 1, 0.1 } } }
		wrap.update(nil, real, 1)
		T.eq(#calls, 1, "build " .. build)
		for e, f in pairs(want) do
			T.near(calls[1].eco[e], f, 1e-9, "build " .. build .. ", industry " .. e)
		end
		T.eq(calls[1].eco[44], 1, "build " .. build .. ": the vanilla greenify record is left out")
	end
end)

T.test("U3: normalize.plan writes nothing to a 40461 state (version 4, normalize true)", function()
	local p, why = normalize.plan({ version = 4, normalizeEmissionsOnProductivity = true })
	T.eq(p, nil); T.eq(why, "on")
	p, why = normalize.plan({ version = 4, normalizeEmissionsOnProductivity = true,
		ecoLevels = { [7] = { { entity = 7, revision = { num = { 1, 0, 0 } } }, 1, 0.2 } } })
	T.eq(p, nil); T.eq(why, "on")
end)

T.test("40461 records with a third element: cleanup.classify and countGreenified read them as before", function()
	local w = world()
	w.industry(10); w.industry(11); w.industry(12)
	local function rec3(e, level, f) local r = rec(e, level); r[3] = f; return r end
	-- vanilla MakeGreen on 40461: { er, 1, 0.1 }; handleLegacy on a save
	-- from before 40461 adds 0.2 to every record, the mod's old ones too
	local levels = { [10] = rec3(10, 1, 0.1), [11] = rec3(11, (1 - 0.5) / 0.9, 0.2),
		[12] = rec3(12, (1 - 1.5) / 0.9, 0.2), [13] = rec3(13, 0, 0.2) }
	local aom, kept = cleanup.classify(levels)
	T.eq(#aom, 2); T.eq(aom[1], 11); T.eq(aom[2], 12)
	T.eq(#kept, 2)
	T.eq(kept[1].industry, 10); T.eq(kept[1].level, 1)
	T.eq(kept[2].industry, 13); T.eq(kept[2].reason, "level 0")
	T.eq(factors.countGreenified(levels), 2, "level > 0: 10 and 11; 12 (below 0) and 13 (0) not counted")
end)
