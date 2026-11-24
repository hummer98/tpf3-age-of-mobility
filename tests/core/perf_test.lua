-- core/perf.lua: the sums, the months, the clock, and the wrapping in
-- core/dispatch.lua and core/plugin_guard.lua (results and errors as before)
local T = ...

local perf = require "hummer_age_of_mobility::/core/perf.lua"

-- a clock the test moves: handlers add to now.us
local now = { us = 0 }
local function fresh(month)
	perf._reset()
	now.us = 1000
	perf._setClock(function() return now.us end)
	perf._monthKeyFn = function() return month and month[1] or nil end
end

local ON = { perf_meter = { enabled = true, detail = false } }
local DETAIL = { perf_meter = { enabled = true, detail = true } }
local OFF = { perf_meter = { enabled = false, detail = true } }

local function entry(feature, kind)
	local b = perf.shared().cur.b
	return b[feature] and b[feature][kind]
end

T.test("off: start gives nil, stop counts nothing, no clock is made", function()
	perf._reset()
	local made = 0
	api = { type = { Clock = { new = function() made = made + 1; return { getTime = function() return 1 end } end } } }
	perf.configure(OFF)
	T.eq(perf.start(), nil)
	perf.stop("a", "update", perf.start())
	T.eq(next(perf.shared().cur.b), nil)
	T.eq(made, 0, "no Clock while off")
	perf.configure(nil)
	T.eq(perf.isOn(), false, "no perf_meter options = off")
	perf.configure({ perf_meter = "yes" })
	T.eq(perf.isOn(), false)
end)

T.test("on: calls, total and longest time per feature and kind", function()
	fresh()
	perf.configure(ON)
	for _, d in ipairs({ 300, 100, 700 }) do
		local t0 = perf.start()
		now.us = now.us + d
		perf.stop("fare", "event:OnCalcTicketPrice", t0)
	end
	local t0 = perf.start()
	now.us = now.us + 50
	perf.stop("fare", "update", t0)
	local e = entry("fare", "event:OnCalcTicketPrice")
	T.eq(e.n, 3); T.eq(e.us, 1100); T.eq(e.max, 700)
	T.eq(entry("fare", "update").n, 1)
	T.eq(entry("fare", "update").us, 50)
end)

T.test("nil feature or kind and a clock going back do not raise", function()
	fresh()
	perf.configure(ON)
	local t0 = perf.start()
	now.us = now.us - 10
	perf.stop(nil, nil, t0)
	T.eq(entry("?", "?").n, 1)
	T.eq(entry("?", "?").us, 0, "negative steps count as 0")
end)

T.test("api.type.Clock is the clock; without one calls are only counted", function()
	perf._reset()
	local t = 0
	api = { type = { Clock = { new = function() return { getTime = function() t = t + 1; return t end } end } } }
	perf.configure(ON)
	local t0 = perf.start()
	T.eq(type(t0), "number")
	perf.stop("a", "update", t0)
	T.eq(perf.shared().clockName, "api.type.Clock")
	T.eq(perf.shared().clockResUs, 1, "resolution probed")
	T.truthy(perf.shared().calibUs > 0, "one call's cost probed")
	T.truthy(perf.describe():find("clock=api.type.Clock res=1.00us cost=", 1, true), perf.describe())
	perf._reset()
	api = { type = {} }
	perf.configure(ON)
	T.eq(perf.start(), false)
	perf.stop("a", "update", false)
	perf.stop("a", "update", perf.start())
	T.eq(entry("a", "update").n, 2)
	T.eq(entry("a", "update").us, 0)
	T.truthy(perf.describe():find("clock=none", 1, true), perf.describe())
	-- a Clock whose getTime raises is no clock either
	perf._reset()
	api = { type = { Clock = { new = function() return setmetatable({}, { __index = function() error("no") end }) end } } }
	perf.configure(ON)
	T.eq(perf.start(), false)
end)

T.test("rollover: a new month closes the old one and starts from zero", function()
	fresh()
	perf.configure(ON)
	T.eq(perf.rollover(nil), false, "no date: nothing happens")
	T.eq(perf.rollover("1900-01"), false, "first month just set")
	perf.stop("a", "update", perf.start())
	T.eq(perf.rollover("1900-01"), false)
	T.eq(perf.rollover("1900-02"), true)
	local S = perf.shared()
	T.eq(S.cur.month, "1900-02")
	T.eq(next(S.cur.b), nil, "reset at the month boundary")
	T.eq(S.months["1900-01"].b.a.update.n, 1)
	T.eq(S.months["1900-01"].w, 1)
	-- an empty month is not kept
	perf.rollover("1900-03")
	T.eq(S.months["1900-02"], nil)
end)

T.test("drain: closed months only, the running month too when detail is on", function()
	fresh()
	perf.configure(ON)
	perf.rollover("1900-01")
	perf.stop("a", "update", perf.start())
	T.eq(perf.drain(false), nil, "nothing closed yet")
	T.eq(entry("a", "update").n, 1, "running month untouched")
	local m = perf.drain(true)
	T.eq(m["1900-01"].b.a.update.n, 1)
	T.eq(next(perf.shared().cur.b), nil, "handed in, so not counted twice")
	T.eq(perf.shared().cur.month, "1900-01")
	perf.stop("a", "update", perf.start())
	perf.rollover("1900-02")
	m = perf.drain(false)
	T.eq(m["1900-01"].b.a.update.n, 1)
	T.eq(perf.drain(false), nil, "taken once")
end)

T.test("mergeMonths: counts add, max is the max, w counts hand-ins, oldest go", function()
	local dst = perf.mergeMonths(nil, { ["1900-01"] = { b = { a = { update = { n = 2, us = 10, max = 7 } } }, w = 1 } })
	perf.mergeMonths(dst, { ["1900-01"] = { b = { a = { update = { n = 3, us = 5, max = 4 }, ["event:X"] = { n = 1, us = 1, max = 1 } } } } })
	local e = dst["1900-01"].b.a.update
	T.eq(e.n, 5); T.eq(e.us, 15); T.eq(e.max, 7)
	T.eq(dst["1900-01"].b.a["event:X"].n, 1)
	T.eq(dst["1900-01"].w, 2)
	for i = 2, 6 do perf.mergeMonths(dst, { [string.format("1900-%02d", i)] = { b = {} } }) end
	local n = 0
	for _ in pairs(dst) do n = n + 1 end
	T.eq(n, perf.KEEP_MONTHS)
	T.eq(dst["1900-01"], nil, "oldest dropped")
	T.truthy(dst["1900-06"])
	-- junk from an old save does not raise
	local j = perf.mergeMonths({ ["1900-07"] = "x" }, { ["1900-07"] = { b = { a = "y", b = { update = 3 } } }, bad = 4 })
	T.eq(type(j["1900-07"].b), "table")
end)

T.test("detail: calls over 2 ms are logged, capped; never with detail off", function()
	local w = T.mock.world()
	fresh()
	perf.configure(ON)
	local t0 = perf.start()
	now.us = now.us + 5000
	perf.stop("slow", "update", t0)
	T.eq(w.logsWith("perf slow"), 0, "detail off: no line")
	perf.configure(DETAIL)
	for _ = 1, perf.DETAIL_MAX_LINES + 5 do
		t0 = perf.start()
		now.us = now.us + 5000
		perf.stop("slow", "update", t0)
	end
	t0 = perf.start()
	now.us = now.us + 100
	perf.stop("fast", "update", t0)
	T.eq(w.logsWith("perf slow update ms 5 > 2"), perf.DETAIL_MAX_LINES)
	T.eq(w.logsWith("perf fast"), 0)
	-- the cap starts again with the month
	perf.rollover("1900-01")
	perf.rollover("1900-02")
	t0 = perf.start()
	now.us = now.us + 5000
	perf.stop("slow", "update", t0)
	T.eq(w.logsWith("perf slow update ms 5 > 2"), perf.DETAIL_MAX_LINES + 1)
end)

T.test("the numbers live on the string table for other mods of the Lua state", function()
	fresh()
	perf.configure(ON)
	perf.stop("a", "render", perf.start())
	local S = string[perf.KEY]
	T.eq(S, perf.shared())
	T.eq(S.cur.b.a.render.n, 1)
	-- a second copy of the module (require per file) sees the same table
	package.loaded["hummer_age_of_mobility::/core/perf.lua"] = nil
	local perf2 = require "hummer_age_of_mobility::/core/perf.lua"
	T.eq(perf2.shared(), S)
	package.loaded["hummer_age_of_mobility::/core/perf.lua"] = perf
end)

------------------------------------------------------------------------
-- core/dispatch.lua
------------------------------------------------------------------------
-- features made by hand (no registry check), so nil and userdata
-- handlers can be given
local function feature(id, gs, gui)
	return { id = id, name = { ja = id, en = id }, gameScript = gs, gui = gui }
end

local function scriptFor(features, opts)
	return T.dispatch.script(features, function() return opts, true end)
end

local function optsFor(features, perfOpts)
	local o = { perf_meter = perfOpts }
	for _, f in ipairs(features) do o[f.id] = { enabled = true } end
	return o
end

T.test("dispatch: answers, combined results and errors are the same with perf on and off", function()
	local function run(perfOpts)
		local w = T.mock.world()
		fresh({ "1900-01" })
		local calls = 0
		local fs = {
			feature("a", { events = { "E" }, handleEvent = function() calls = calls + 1; now.us = now.us + 40; return { [0] = 2 } end,
				update = function() calls = calls + 1; now.us = now.us + 10 end }),
			feature("b", { events = { "E" }, handleEvent = function() return { [0] = 3, x = "b" } end }),
			feature("c", { events = { "E" }, handleEvent = function() error("boom") end }),
		}
		local s = scriptFor(fs, optsFor(fs, perfOpts))
		local res = s.handleEvent(nil, w.state, "", "x", "E", {})
		s.update(nil, w.state, 1)
		T.eq(s.handleEvent(nil, w.state, "", "x", "unknown", {}), nil)
		return res, calls, w.logsWith("c: handleEvent failed (1): "), w
	end
	local r1, c1, e1 = run(OFF.perf_meter)
	local r2, c2, e2 = run(ON.perf_meter)
	T.eq(r1[0], 6); T.eq(r2[0], 6); T.eq(r1.x, "b"); T.eq(r2.x, "b")
	T.eq(c1, c2); T.eq(e1, 1); T.eq(e2, 1)
	-- what perf on counted
	T.eq(entry("a", "event:E").n, 1); T.eq(entry("a", "event:E").us, 40)
	T.eq(entry("c", "event:E").n, 1, "a failing call is timed too")
	T.eq(entry("a", "update").us, 10)
	T.eq(entry("_all", "event:E").n, 1, "the whole engine call")
	T.truthy(entry("_all", "event:E").us >= 40)
	T.eq(entry("_all", "update").n, 1)
	T.eq(entry("_all", "event:unknown"), nil, "an event for nobody costs no clock read")
end)

T.test("dispatch: a handler switched off after MAX_FAILURES is not timed any more", function()
	local w = T.mock.world()
	fresh()
	local fs = { feature("c", { update = function() error("x") end }) }
	local s = scriptFor(fs, optsFor(fs, ON.perf_meter))
	for _ = 1, T.dispatch.MAX_FAILURES + 3 do s.update(nil, w.state, 1) end
	T.eq(entry("c", "update").n, T.dispatch.MAX_FAILURES)
end)

T.test("dispatch: nil and userdata handlers do not take the call down", function()
	local w = T.mock.world()
	fresh()
	local ud = io.stdout
	local fs = {
		feature("u", { update = ud, events = { "E" }, handleEvent = ud }, { update = ud }),
		feature("n", { events = { "E" } }),
		feature("ok", { update = function() end, events = { "E" }, handleEvent = function() return { [0] = 2 } end }),
	}
	local s = scriptFor(fs, optsFor(fs, ON.perf_meter))
	s.update(nil, w.state, 1)
	local res = s.handleEvent(nil, w.state, "", "x", "E", {})
	T.eq(res[0], 2, "the good feature still answers")
	s.guiUpdate(nil, w.state, w.guiState)
	T.truthy(w.logsWith("u: update failed") >= 1)
	T.truthy(w.logsWith("n: handleEvent failed") >= 1)
	T.eq(entry("u", "update").n, 1)
	T.eq(entry("u", "gui.update").n, 1)
end)

T.test("dispatch: a month ended goes into the saved core.perf, a second worker adds to it", function()
	-- a look at every call: the month boundary exact (in game a worker looks
	-- every PERF_CHECK_EVERY calls, so a few calls land in the old month)
	local every = T.dispatch.PERF_CHECK_EVERY
	T.dispatch.PERF_CHECK_EVERY = 1
	local w = T.mock.world()
	local month = { "1900-01" }
	fresh(month)
	local fs = { feature("a", { update = function() now.us = now.us + 100 end }) }
	local opts = optsFor(fs, ON.perf_meter)
	local s1 = scriptFor(fs, opts)
	for _ = 1, 30 do s1.update(nil, w.state, 1) end
	T.eq(w.state.data and w.state.data.core and w.state.data.core.perf, nil, "nothing written during the month")
	month[1] = "1900-02"
	s1.update(nil, w.state, 1)
	local p = w.state.data.core.perf
	T.truthy(p and p.months["1900-01"], "January handed in")
	T.eq(p.months["1900-01"].b.a.update.n, 30)
	T.eq(p.months["1900-01"].b.a.update.us, 3000)
	T.eq(p.months["1900-01"].w, 1)
	T.eq(p.clock, "test")
	-- another worker (its own Lua state: a fresh perf table) for January
	perf._reset()
	perf._setClock(function() return now.us end)
	month[1] = "1900-01"
	perf._monthKeyFn = function() return month[1] end
	local s2 = scriptFor(fs, opts)
	for _ = 1, 5 do s2.update(nil, w.state, 1) end
	month[1] = "1900-02"
	s2.update(nil, w.state, 1)
	p = w.state.data.core.perf
	T.eq(p.months["1900-01"].b.a.update.n, 35)
	T.eq(p.months["1900-01"].w, 2)
	T.eq(p.months["1900-02"], nil, "February still running")
	T.dispatch.PERF_CHECK_EVERY = every
end)

T.test("dispatch: detail on hands in the running month every 10th look, not at every call", function()
	local w = T.mock.world()
	fresh({ "1900-01" })
	local fs = { feature("a", { update = function() end }) }
	local s = scriptFor(fs, optsFor(fs, DETAIL.perf_meter))
	local sets = 0
	local set = w.state.set
	w.state.set = function(self, d) sets = sets + 1; return set(self, d) end
	local n = T.dispatch.PERF_CHECK_EVERY * 10 * 2
	for _ = 1, n do s.update(nil, w.state, 1) end
	local m = w.state.data.core.perf.months["1900-01"]
	T.eq(m.w, 2, "hand-ins at looks 1 and 11")
	T.truthy(sets <= 4, "state writes: " .. sets)
	-- what is not handed in yet is still counted in the worker
	T.eq(m.b.a.update.n + perf.shared().cur.b.a.update.n, n)
	w.state.set = set
end)

T.test("dispatch: detail on hands in at the first look; off drops core.perf", function()
	local w = T.mock.world()
	fresh({ "1900-01" })
	local fs = { feature("a", { update = function() end }) }
	local s = scriptFor(fs, optsFor(fs, DETAIL.perf_meter))
	s.update(nil, w.state, 1)
	T.eq(w.state.data.core.perf.months["1900-01"].b.a.update.n, 1, "the first look hands in at once")
	local off = scriptFor(fs, optsFor(fs, OFF.perf_meter))
	off.update(nil, w.state, 1)
	T.eq(w.state.data.core.perf, nil)
end)

T.test("dispatch: GUI calls are counted and its months closed in the GUI's own table", function()
	-- a look at every call: the month boundary exact (in game a worker looks
	-- every PERF_CHECK_EVERY calls, so a few calls land in the old month)
	local every = T.dispatch.PERF_CHECK_EVERY
	T.dispatch.PERF_CHECK_EVERY = 1
	local w = T.mock.world()
	local month = { "1900-01" }
	fresh(month)
	local fs = { feature("g", nil, { update = function() now.us = now.us + 7 end, handleEvent = function() return 5 end }) }
	local s = scriptFor(fs, optsFor(fs, ON.perf_meter))
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(s.guiHandleEvent(nil, w.state, w.guiState, "", "x", "n", {}), 5)
	T.eq(entry("g", "gui.update").us, 7)
	T.eq(entry("g", "gui.event").n, 1)
	month[1] = "1900-02"
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(perf.shared().months["1900-01"].b.g["gui.update"].n, 1)
	T.eq(perf.shared().cur.month, "1900-02")
	T.dispatch.PERF_CHECK_EVERY = every
end)

T.test("load time: modifiers, preRunFn and postRunFn timed apart, reported once per load", function()
	local w = T.mock.world()
	fresh()
	local f = feature("m")
	f.modifiers = { loadModel = function(_, data) now.us = now.us + 20; data.k = 2 end, loadBad = function() error("x") end }
	f.preRunFn = function() now.us = now.us + 3 end
	f.postRunFn = function() now.us = now.us + 4 end
	local opts = optsFor({ f }, ON.perf_meter)
	T.dispatch.runPreRun({ f }, opts, {}, {})
	T.dispatch.installModifiers({ f }, opts, addModifier)
	T.eq(w.applyModifiers("loadModel", "a.mdl", { k = 1 }).k, 2, "result as before")
	w.applyModifiers("loadModel", "b.mdl", {})
	T.eq(w.applyModifiers("loadBad", "c", { z = 1 }).z, 1, "a raising modifier still passes the data on")
	T.dispatch.runPostRun({ f }, opts)
	local r = perf.loadReport()
	T.eq(r.b.m["modifier:loadModel"].n, 2); T.eq(r.b.m["modifier:loadModel"].us, 40)
	T.eq(r.b.m["modifier:loadBad"].n, 1)
	T.eq(r.b.m.preRun.us, 3); T.eq(r.b.m.postRun.us, 4)
	T.eq(r.clock, "test")
	T.eq(next(perf.shared().cur.b), nil, "load time is not in the month")
	T.eq(perf.loadOpen(), false)
	-- the next load starts again
	T.dispatch.runPreRun({ f }, opts, {}, {})
	T.eq(next(perf.loadReport().b.m), "preRun")
end)

T.test("load time: the load marker carries the report to the GUI", function()
	local w = T.mock.world()
	fresh()
	local rep = w.genericRep({ { "hummer_age_of_mobility::/core/aom_load_marker.res", { status = "none" } } })
	local saved = package.loaded[T.registry.INDEX_PATH]
	package.loaded[T.registry.INDEX_PATH] = { "perf_meter" }
	local ok, err = pcall(function()
		local ms = T.modScript()
		ms.runFn({}, {}, { hummer_age_of_mobility = {} })
		ms.postRunFn({}, {}, { hummer_age_of_mobility = {} })
	end)
	package.loaded[T.registry.INDEX_PATH] = saved
	if not ok then error(err, 0) end
	local m = rep.data(1)
	T.eq(m.status, "applied")
	T.eq(type(m.perf), "table")
	T.eq(type(m.perf.b), "table")
	T.truthy(m.perf.clock ~= nil)
	-- and the GUI hands it on to the shared table
	perf.setLoadReport(m.perf)
	T.eq(perf.shared().loadReport, m.perf)
	perf.setLoadReport("junk")
	T.eq(perf.shared().loadReport, m.perf, "junk ignored")
end)

------------------------------------------------------------------------
-- core/plugin_guard.lua
------------------------------------------------------------------------
T.test("plugin guard: render and callbacks timed under the plugin's name, results as before", function()
	local w = T.mock.world()
	fresh()
	perf.configure(ON)
	local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
	guard.reset()
	local r = guard.render("AoM_X", "town", function(p) now.us = now.us + 9; return "node" .. p.entityId end)
	T.eq(r({ entityId = 4 }), "node4")
	local bad = guard.render("AoM_Bad", "town", function() error("nope") end, function() return "empty" end)
	T.eq(bad({ entityId = 1 }), "empty")
	local cb = guard.callback("AoM_X", "town", 4, "click", function(a, b) return a + b end)
	T.eq(cb(2, 3), 5)
	T.eq(guard.callback("AoM_X", "town", 4, "click", nil), nil, "nil stays nil")
	T.eq(entry("AoM_X", "render").us, 9)
	T.eq(entry("AoM_Bad", "render").n, 1)
	T.eq(entry("AoM_X", "cb.click").n, 1)
	T.eq(w.logsWith("plugin AoM_Bad"), 1)
	perf.configure(OFF)
	T.eq(r({ entityId = 5 }), "node5")
	T.eq(entry("AoM_X", "render").n, 1, "off: not counted")
end)

T.test("loadSummary: calls, ms and the heaviest; nil or junk give nil", function()
	local r = { b = { a = { ["modifier:loadModel"] = { n = 1000, us = 40000, max = 90 }, preRun = { n = 1, us = 500, max = 500 } },
		b = { postRun = { n = 1, us = 1500, max = 1500 } }, c = "x" } }
	T.eq(perf.loadSummary(r), "load perf: 1002 calls, 42.0 ms (top: a modifier:loadModel 40.0 ms)")
	T.eq(perf.loadSummary(nil), nil)
	T.eq(perf.loadSummary({ b = "x" }), nil)
	T.eq(perf.loadSummary({ b = {} }), "load perf: 0 calls, 0.0 ms")
end)

perf._reset()
