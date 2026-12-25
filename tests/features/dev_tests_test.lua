-- dev_tests: the switch of the development test tools (off by default),
-- its answer to the react side's read, and the switch module's helpers.
-- The features behind it are tested in their own files (aom_window,
-- industry_upgrades, strawberries, emission_factors, passenger_speed_xp).
local T = ...

local f = T.feature("dev_tests")
local switch = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local ID = "hummer_age_of_mobility"

T.test("options: off by default; the mod param dev_tests = 2 is on", function()
	T.eq(f.defaultEnabled, false)
	T.eq(T.options({ f }, {}).dev_tests.enabled, false)
	T.eq(T.options({ f }, { dev_tests = 1 }).dev_tests.enabled, false)
	T.eq(T.options({ f }, { dev_tests = 2 }).dev_tests.enabled, true)
	-- a bad index falls back to the default: off
	T.eq(T.options({ f }, { dev_tests = 7 }).dev_tests.enabled, false)
	T.eq(T.options({ f }, { dev_tests = "x" }).dev_tests.enabled, false)
	T.eq(registry.paramKey(f.id), switch.PARAM)
	T.eq(f.id, switch.ID)
	T.eq(#(f.params or {}), 0, "no settings of its own")
end)

T.test("mod.json: the switch is a Button, Off chosen (defaultIndex is 0-based there)", function()
	local mj = assert(io.open(T.root .. "/mod.json")):read("*a")
	local block = mj:match('{\n\t\t\t"key": "dev_tests",.-\n\t\t}')
	T.truthy(block, "dev_tests in mod.json")
	T.truthy(block:find('"defaultIndex": 0', 1, true), block)
	T.truthy(block:find('"uiType": "Button"', 1, true), block)
end)

T.test("GUI read: answered { on = true } only while on; other events not", function()
	local w = T.mock.world()
	local function read(name)
		return T.gameScript({ f }, w).guiHandleEvent(nil, w.state, w.guiState, "", ID, name or switch.EV_READ, {})
	end
	T.eq(read(), nil, "off: no answer")
	w.modParams = { dev_tests = 2 }
	T.eq(read().on, true)
	T.eq(read("aom_window.read"), nil)
	T.eq(read(nil).on, true, "the read by default")
	-- the event is subscribed (a GUI event reaches guiHandleEvent only then),
	-- and the game script ignores it
	T.eq(f.gameScript.events[1], switch.EV_READ)
	T.eq(T.gameScript({ f }, w).handleEvent(nil, w.state, "", ID, switch.EV_READ, {}), nil)
end)

T.test("switch.on: the ctx's isOn, false for anything else", function()
	T.eq(switch.on({ isOn = function(id) return id == "dev_tests" end }), true)
	T.eq(switch.on({ isOn = function() return false end }), false)
	-- not in the index: isOn answers nil
	T.eq(switch.on({ isOn = function() return nil end }), false)
	T.eq(switch.on({ isOn = function() return 1 end }), false, "true only")
	T.eq(switch.on({}), false)
	T.eq(switch.on(nil), false)
	T.eq(switch.on(T.mock.userdata({})), false)
end)

-- api with the mod params (nil: no getModParams) and the GUI script's
-- answer (a function for fireGuiScriptEvent, nil: none)
local function withApi(params, fire, fn)
	local oldApi, oldLog = api, _G.log
	local lines = {}
	_G.log = { message = function(m) lines[#lines + 1] = m end }
	api = { gui = { fireGuiScriptEvent = fire }, engine = { config = {} } }
	if params ~= nil then
		api.engine.config.getModParams = type(params) == "function" and params or function() return params end
	end
	switch._reset()
	local ok, err = pcall(fn, lines)
	api, _G.log = oldApi, oldLog
	switch._reset()
	if not ok then error(err, 0) end
	return lines
end

local function answers(on)
	return function(id, name) if id == ID and name == switch.EV_READ and on then return { on = true } end return nil end
end

local function report(lines)
	local n, line = 0, nil
	for _, l in ipairs(lines) do if l:find("dev_tests: GUI read:", 1, true) then n, line = n + 1, l end end
	return n, line
end

T.test("switch.guiOn regression 2: the TICK's game script switch decides over the params and the GUI script", function()
	-- the game (2026-11-18, after the first fix): params read off here, no
	-- answer, the game script on
	withApi({ [ID] = {} }, answers(false), function(lines)
		switch.noteTick({ devTests = true })
		T.eq(switch.guiOn(), true)
		T.eq(switch.guiOn(), true)
		T.eq(#lines, 1, table.concat(lines, "\n"))
		T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) on; mod params off (read, raw nil); GUI script no answer -> on")
	end)
	-- the game script off: refused, whatever the params and the answer say
	withApi({ [ID] = { dev_tests = 2 } }, answers(true), function(lines)
		switch.noteTick({ devTests = false })
		T.eq(switch.guiOn(), false)
		T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) off; mod params on (read, raw 2); GUI script on -> off")
	end)
	-- a later TICK changes it; odd TICKs (no switch, not a table, userdata) keep the last
	withApi(nil, nil, function()
		switch.noteTick({ devTests = true })
		for _, p in ipairs({ {}, "x", 1, T.mock.userdata({ devTests = false }), { devTests = 1 } }) do switch.noteTick(p) end
		switch.noteTick(nil)
		T.eq(switch.guiOn(), true)
		switch.noteTick({ devTests = false })
		T.eq(switch.guiOn(), false)
	end)
end)

T.test("switch.guiOn: before any TICK the params decide (on, off, missing, out of range, odd)", function()
	withApi({ [ID] = { dev_tests = 2 } }, answers(false), function(lines)
		T.eq(switch.guiOn(), true)
		T.eq(report(lines), 1)
		T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) unknown; mod params on (read, raw 2); GUI script no answer -> on")
	end)
	withApi({ [ID] = { dev_tests = "2" } }, nil, function() T.eq(switch.guiOn(), true) end)
	for _, raw in ipairs({ { dev_tests = 1 }, {}, { dev_tests = 7 }, { dev_tests = 0 }, { dev_tests = "x" }, { dev_tests = true } }) do
		withApi({ [ID] = raw }, answers(true), function(lines)
			T.eq(switch.guiOn(), false, tostring(raw.dev_tests)); T.eq(report(lines), 1)
		end)
	end
	-- this mod not in the params (or not a table there): its default, off; the line says so
	for _, all in ipairs({ {}, { [ID] = "x" }, { other_mod = { dev_tests = 2 } } }) do
		withApi(all, answers(true), function(lines)
			T.eq(switch.guiOn(), false)
			local _, line = report(lines)
			T.truthy(line:find("mod params off (no " .. ID .. " in it", 1, true), line)
		end)
	end
end)

-- Regression: in the game's GUI getModParams and fireGuiScriptEvent are
-- callable values whose type() may be "table"; a type() == "function"
-- check read them as missing (every GUI read line of the e2e logs said
-- "mod params unknown (no api.engine.config.getModParams, raw nil); GUI
-- script unknown")
T.test("switch.guiOn: getModParams and fireGuiScriptEvent as callable tables are read", function()
	local function callable(f) return setmetatable({}, { __call = function(_, ...) return f(...) end }) end
	withApi(nil, callable(answers(true)), function(lines)
		api.engine.config.getModParams = callable(function() return { [ID] = { dev_tests = 2 } } end)
		T.eq(type(api.engine.config.getModParams), "table")
		T.eq(switch.guiOn(), true)
		T.eq(#lines, 1)
		T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) unknown; mod params on (read, raw 2); GUI script on -> on")
	end)
	-- the GUI script's answer alone (no params) decides, read through the callable table
	withApi(nil, callable(answers(true)), function(lines)
		T.eq(switch.guiOn(), true)
		T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) unknown; mod params unknown (no api.engine.config.getModParams, raw nil); GUI script on -> on")
	end)
	-- api.engine.config missing or api.engine not indexable: no getModParams, no error
	local oldApi = api
	for _, a in ipairs({ { engine = {} }, { engine = 5 }, { engine = { config = 5 } } }) do
		api = a
		switch._reset()
		T.eq(select(2, switch.paramRead()), "no api.engine.config.getModParams")
	end
	api = oldApi
	switch._reset()
end)

T.test("switch.guiOn: params unreadable: the GUI script's answer; the line says why", function()
	local oldApi = api
	api = nil
	local okNil, a = pcall(switch.guiOn)
	api = { gui = {} }
	local okEmpty, b = pcall(switch.guiOn)
	api = oldApi
	switch._reset()
	T.truthy(okNil and okEmpty)
	T.eq(a, false); T.eq(b, false)
	local cases = {
		{ false, "no api.engine.config.getModParams" },
		{ function() error("not ready", 0) end, "getModParams failed: not ready" },
		{ function() return nil end, "getModParams gave nil" },
		{ function() return T.mock.userdata({}) end, "getModParams gave userdata" },
	}
	for _, c in ipairs(cases) do
		local params = c[1] or nil
		withApi(params, answers(true), function(lines)
			T.eq(switch.paramOn(), nil, c[2])
			T.eq(switch.guiOn(), true, c[2])
			T.eq(#lines, 1)
			T.eq(lines[1], "[AgeOfMobility] dev_tests: GUI read: game script (tick) unknown; mod params unknown (" .. c[2] ..
				", raw nil); GUI script on -> on")
		end)
		withApi(params, answers(false), function() T.eq(switch.guiOn(), false, c[2]); T.eq(switch.guiOn(), false) end)
	end
	local asked
	withApi(nil, function(id, name, p) asked = { id, name, p }; return { on = true } end, function()
		T.eq(switch.guiOn(), true)
		T.eq(switch.guiOn(), true, "asked again: nothing else to go by")
	end)
	T.eq(asked[1], ID); T.eq(asked[2], switch.EV_READ); T.eq(type(asked[3]), "table")
	-- a failed call: false, its error logged once (not taken for "off")
	local lines = withApi(nil, function() error("not on this thread", 0) end, function()
		T.eq(switch.guiOn(), false); T.eq(switch.guiOn(), false)
	end)
	T.eq(#lines, 2, table.concat(lines, "\n"))
	T.eq(lines[1], "[AgeOfMobility] dev_tests: the GUI script could not be asked: not on this thread")
	T.truthy(lines[2]:find("GUI script unknown -> off", 1, true), lines[2])
	for _, res in ipairs({ { on = 1 }, { on = false }, "on", 1 }) do
		withApi(nil, function() return res end, function() T.eq(switch.guiOn(), false, tostring(res)) end)
	end
	local cyc = {}; cyc.on = cyc
	withApi(nil, function() return cyc end, function() T.eq(switch.guiOn(), false) end)
	withApi(nil, function() return T.mock.userdata({ on = true }) end, function() T.eq(switch.guiOn(), false) end)
end)

T.test("switch.gameOn / on: the GUI script's game record first, then ctx.isOn", function()
	T.eq(switch.gameOn(nil), nil)
	T.eq(switch.gameOn({}), nil)
	T.eq(switch.gameOn({ gameOn = function() return nil end }), nil)
	T.eq(switch.gameOn({ gameOn = function(id) return id == "dev_tests" end }), true)
	T.eq(switch.gameOn({ gameOn = function() return 1 end }), false, "true only")
	local isOn = function() return true end
	T.eq(switch.on({ gameOn = function() return false end, isOn = isOn }), false, "the game record decides")
	T.eq(switch.on({ gameOn = function() return true end, isOn = function() return false end }), true)
	T.eq(switch.on({ gameOn = function() return nil end, isOn = isOn }), true, "nothing recorded: isOn")
end)

T.test("GUI ctx.gameOn: from the game script's record (core.on); nil before any, or when unreadable", function()
	local w = T.mock.world()
	w.modParams = { dev_tests = 2 }
	local seen = {}
	local probe = { id = "probe_gui", gui = { update = function(ctx) seen[#seen + 1] = { ctx.gameOn("dev_tests"), switch.on(ctx) } end } }
	local s = T.gameScript({ f, probe }, w)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(seen[1][1], nil, "nothing recorded yet")
	T.eq(seen[1][2], true, "isOn then")
	s.update(nil, w.state, 1)
	T.eq(w.state.data.core.on.dev_tests, true)
	-- a new GUI Lua state whose params read dev_tests off: the record
	-- still says on (probe_gui itself is on by default)
	w.modParams = { dev_tests = 1 }
	local n = #seen
	T.gameScript({ f, probe }, w).guiUpdate(nil, w.state, w.guiState)
	T.eq(#seen, n + 1)
	T.eq(seen[#seen][1], true); T.eq(seen[#seen][2], true)
	-- an unreadable game state: nil
	local real = w.state.get
	w.state.get = function() error("busy") end
	T.gameScript({ f, probe }, w).guiUpdate(nil, w.state, w.guiState)
	w.state.get = real
	T.eq(#seen, n + 2, "the update ran")
	T.eq(seen[#seen][1], nil)
end)

T.test("switch.refuse: one line per what in a Lua state", function()
	switch._reset()
	local lines = {}
	local oldLog = _G.log
	_G.log = { message = function(m) lines[#lines + 1] = m end }
	local ok, err = pcall(function()
		T.eq(switch.refuse("a.b"), true)
		T.eq(switch.refuse("a.b"), false)
		T.eq(switch.refuse("c.d"), true)
		T.eq(switch.refuse(nil), true)
		T.eq(switch.refuse(nil), false)
	end)
	_G.log = oldLog
	if not ok then error(err, 0) end
	T.eq(#lines, 3)
	T.eq(lines[1], "[AgeOfMobility] dev_tests: a.b ignored: the development test tools are off (mod setting dev_tests)")
	T.truthy(lines[3]:find("dev_tests: nil ignored", 1, true))
	switch._reset()
end)

T.test("switch.plain: plain values and one level of lists only; nil, userdata, NaN, cycles and odd keys dropped", function()
	T.eq(next(switch.plain(nil)), nil)
	T.eq(next(switch.plain(T.mock.userdata({ a = 1 }))), nil)
	local cyc = {}; cyc.me = cyc; cyc[1] = 7
	local q = switch.plain({ a = "x", b = 2, c = true, d = 0 / 0, e = function() end, [true] = 1, f = { 1, "y", 0 / 0, {} }, g = cyc })
	T.eq(q.a, "x"); T.eq(q.b, 2); T.eq(q.c, true); T.eq(q.d, nil); T.eq(q.e, nil); T.eq(q[true], nil)
	T.eq(q.f[1], 1); T.eq(q.f[2], "y"); T.eq(q.f[3], nil); T.eq(q.f[4], nil)
	T.eq(q.g[1], 7); T.eq(q.g.me, nil)
	local big = {}
	for i = 1, 100 do big[i] = i end
	local n = 0
	for _ in pairs(switch.plain({ l = big }).l) do n = n + 1 end
	T.eq(n, 64, "capped")
	T.eq(switch.RELAYED[1], "industry_spawn_weights.probe")
	T.eq(require("hummer_age_of_mobility::/features/industry_spawn_weights/probe.lua").EV, switch.RELAYED[1])
end)

T.test("GUI ctx.gameOn after a load: a save's record counts only once this load's bookkeeping ran (core.loadSeen)", function()
	local w = T.mock.world()
	local seen = {}
	local probe = { id = "probe_gui", gui = { update = function(ctx) seen[#seen + 1] = { ctx.gameOn("dev_tests") } end } }
	local function opts()
		local ok, all = pcall(api.engine.config.getModParams)
		return T.options({ f, probe }, ok and all.hummer_age_of_mobility or {}), ok
	end
	-- the save: dev_tests recorded off (saved with it off) in an earlier load
	w.state.data = { core = { on = { probe_gui = true }, subs = {}, loadSeen = "load-1" }, f = {}, v = {} }
	local stamp = "load-2"
	local gui = T.dispatch.script({ f, probe }, opts, nil, function() return stamp end)
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(#seen, 1); T.eq(seen[#seen][1], nil, "the save's record: not this load's")
	-- this load's bookkeeping (its onCheck records the stamp), params on now
	w.modParams = { dev_tests = 2 }
	T.dispatch.script({ f, probe }, opts, function(core) core.loadSeen = stamp; return true end).update(nil, w.state, 1)
	T.eq(w.state.data.core.loadSeen, "load-2")
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(#seen, 2); T.eq(seen[#seen][1], true)
	-- the stamp unknown (nil) or its getter failing: not told
	stamp = nil
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(#seen, 3); T.eq(seen[#seen][1], nil)
	local bad = T.dispatch.script({ f, probe }, opts, nil, function() error("x") end)
	bad.guiUpdate(nil, w.state, w.guiState)
	T.eq(#seen, 4); T.eq(seen[#seen][1], nil)
end)
