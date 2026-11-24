-- perf_meter: the switch and detail setting of core/perf.lua, seen through
-- the whole mod (age_of_mobility.script with the real index)
local T = ...

local f = T.feature("perf_meter")
local perf = require "hummer_age_of_mobility::/core/perf.lua"

-- off by default, a development setting like dev_tests (D-20261119-19);
-- a save that has it on (2 = on, kept with the save) stays on
T.test("options: off by default, detail off; on when the setting says so", function()
	T.eq(f.defaultEnabled, false)
	local o = T.options({ f }, {})
	T.eq(o.perf_meter.enabled, false)
	T.eq(o.perf_meter.detail, false)
	o = T.options({ f }, { perf_meter = 2, perf_meter__detail = 2 })
	T.eq(o.perf_meter.enabled, true)
	T.eq(o.perf_meter.detail, true)
	o = T.options({ f }, { perf_meter = 9 })
	T.eq(o.perf_meter.enabled, false, "out of range: the default, off")
end)

T.test("texts: no private mod named in the settings", function()
	local texts = { f.description.ja, f.description.en, f.params[1].tooltip.ja, f.params[1].tooltip.en }
	for _, s in ipairs(texts) do
		T.eq(s:find("telemetry", 1, true), nil, s)
		T.eq(s:find("記録 MOD", 1, true), nil, s)
	end
end)

T.test("hooks: only the GUI's hand-over (no load-time hooks)", function()
	T.eq(f.modifiers, nil); T.eq(f.postRunFn, nil)
	T.eq(f.gameScript.events[1], "perf_meter.gui")
	T.eq(type(f.gui.update), "function")
end)

T.test("the shared table is reached without rawget (the game has none)", function()
	T.eq(_G.rawget, nil, "the mod's globals have no rawget here, as in game")
	package.loaded["hummer_age_of_mobility::/core/perf.lua"] = nil
	local p2 = require "hummer_age_of_mobility::/core/perf.lua"
	T.eq(p2.shared().via, "string")
	T.eq(p2.shared(), perf.shared(), "the same table for every copy of the module")
	package.loaded["hummer_age_of_mobility::/core/perf.lua"] = perf
end)

-- the GUI's months and the load report reach the game script's state
local function setup(w, raw)
	perf._reset()
	local now = 0
	perf._setClock(function() now = now + 5; return now end)
	local month = { "1900-01" }
	perf._monthKeyFn = function() return month[1] end
	-- on unless the test says otherwise: the feature is off by default
	w.modParams = raw or { perf_meter = 2 }
	local gs = T.worker("perf_meter", w)
	local gui = T.worker("perf_meter", w)
	local done = 0
	-- the commands sent so far reach the game script (lost = true: dropped)
	local function deliver(lost)
		for i = done + 1, #w.sent do
			local c = w.sent[i]
			if not lost then T.eq(gs.handleEvent(nil, w.state, c.src, c.id, c.name, c.p), nil) end
		end
		done = #w.sent
	end
	local function run(n) for _ = 1, n do gui.guiUpdate(nil, w.state, w.guiState) end end
	return { gs = gs, gui = gui, month = month, deliver = deliver, run = run }
end

T.test("GUI: closed months and the load report reach the game script's state, each once", function()
	local w = T.mock.world()
	local x = setup(w)
	perf.setLoadReport({ b = { x = { ["modifier:loadModel"] = { n = 3, us = 30, max = 20 } } }, clock = "test" })
	x.run(60)
	T.eq(#w.sent, 1, "the load report at once, January still running")
	T.eq(w.sent[1].id, "hummer_age_of_mobility"); T.eq(w.sent[1].name, "perf_meter.gui")
	T.eq(w.sent[1].p.months, nil)
	T.eq(w.sent[1].p.seq, 1)
	T.truthy(type(w.sent[1].p.load.at) == "number", "stamped with the time it was read")
	x.deliver()
	x.month[1] = "1900-02"
	x.run(60)
	T.eq(#w.sent, 2, "January once, the report not again")
	T.eq(w.sent[2].p.load, nil)
	T.eq(w.sent[2].p.via, "string")
	T.truthy(w.sent[2].p.months["1900-01"].b.perf_meter["gui.update"].n >= 1, "the GUI's own calls")
	x.deliver()
	x.run(600)
	T.eq(#w.sent, 2, "taken: nothing sent again")
	local slice = w.state.data.f.perf_meter
	T.eq(w.state.data.v.perf_meter, 1)
	T.eq(slice.load.b.x["modifier:loadModel"].n, 3)
	T.truthy(slice.gui["1900-01"].b._all["gui.update"].n >= 1)
	T.eq(slice.gui["1900-01"].w, 1)
	T.eq(slice.seq, 2)
	T.eq(x.gs.handleEvent(nil, w.state, "", "hummer_age_of_mobility", "perf_meter.gui", "junk"), nil)
end)

T.test("GUI: a lost command is sent again with the same number, and counted once", function()
	local w = T.mock.world()
	local x = setup(w)
	x.run(30)
	x.month[1] = "1900-02"
	x.run(30)
	T.eq(#w.sent, 1)
	x.deliver(true)
	x.run(600)
	T.eq(#w.sent, 2, "sent again after RESEND_EVERY")
	T.eq(w.sent[2].p.seq, w.sent[1].p.seq)
	-- both copies arrive (or one event reaches two workers): added once
	local again = w.sent[2]
	x.deliver()
	T.eq(x.gs.handleEvent(nil, w.state, again.src, again.id, again.name, again.p), nil)
	local n = w.state.data.f.perf_meter.gui["1900-01"].b._all["gui.update"].n
	T.eq(w.state.data.f.perf_meter.gui["1900-01"].w, 1, "one hand-in")
	T.eq(n, again.p.months["1900-01"].b._all["gui.update"].n)
end)

T.test("GUI: a send that raises is warned once and tried again", function()
	local w = T.mock.world()
	local x = setup(w)
	local real = api.cmd.sendCommand
	api.cmd.sendCommand = function() error("no command here") end
	x.run(30)
	x.month[1] = "1900-02"
	x.run(1300)
	T.eq(w.logsWith("GUI times not sent"), 1)
	api.cmd.sendCommand = real
	x.run(600)
	T.eq(#w.sent, 1)
	T.truthy(w.sent[1].p.months["1900-01"], "January kept and sent later")
end)

T.test("GUI: perf off sends nothing, even with a load report and a closed month", function()
	local w = T.mock.world()
	local x = setup(w, { perf_meter = 1 })
	perf.setLoadReport({ b = {}, clock = "test" })
	-- a month closed while it was on
	perf.configure({ perf_meter = { enabled = true } })
	perf.stop("a", "update", perf.start())
	perf.rollover("1900-01")
	perf.rollover("1900-02")
	x.run(120)
	T.eq(#w.sent, 0)
end)

T.test("switched off: the slice leaves the save", function()
	local w = T.mock.world()
	local x = setup(w)
	perf.setLoadReport({ b = {}, clock = "test" })
	x.run(30)
	x.deliver()
	-- the core notes perf_meter as on
	x.gs.update(nil, w.state, 1)
	T.truthy(next(w.state.data.f.perf_meter) ~= nil)
	w.modParams = { perf_meter = 1 }
	local gs = T.worker("perf_meter", w)
	gs.update(nil, w.state, 1)
	T.eq(next(w.state.data.f.perf_meter), nil)
end)

T.test("the whole mod: game script and GUI calls are measured, the load lines name the clock", function()
	local w = T.mock.world()
	perf._reset()
	local t = 0
	-- api.type.Clock as the game has it (microseconds since made)
	api.type.Clock = { new = function() return { getTime = function() t = t + 3; return t end } end }
	w.modParams = { perf_meter = 2 }
	local s = T.loadScript()
	s.update(nil, w.state, 1)
	s.guiUpdate(nil, w.state, w.guiState)
	local b = perf.shared().cur.b
	T.truthy(b._all and b._all.update and b._all.update.n >= 1, "game script update measured")
	T.truthy(b._all["gui.update"] and b._all["gui.update"].n >= 1, "GUI update measured")
	T.truthy(b._all.update.us > 0)
	T.eq(w.logsWith("perf on clock=api.type.Clock res=3.00us cost="), 2, "the game script's and the GUI's load line")
	T.eq(w.logsWith("shared=string"), 2)
	T.eq(w.logsWith("; load perf: none"), 1, "no marker in this test")
	-- (the mock has no api.gui, so some features' GUI hooks fail here either way)
	T.eq(w.logsWith("core check failed"), 0)
end)

T.test("the whole mod: switched off, nothing is measured and no clock is read", function()
	local w = T.mock.world()
	perf._reset()
	local made = 0
	api.type.Clock = { new = function() made = made + 1; return { getTime = function() return 0 end } end }
	-- nothing set: off by default
	w.modParams = {}
	local s = T.loadScript()
	s.update(nil, w.state, 1)
	s.handleEvent(nil, w.state, "", "x", "OnCalcTicketPrice", {})
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(next(perf.shared().cur.b), nil)
	T.eq(w.logsWith("perf off clock="), 2)
	T.eq(made, 0, "off: no Clock made, not even for the load line")
end)

perf._reset()
