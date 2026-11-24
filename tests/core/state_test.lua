-- the state helper: one engine table, a slice per feature
local T = ...
local State = T.State

local function feature(id, gs) return { id = id, name = { ja = id, en = id }, gameScript = gs or {} } end

T.test("state: get without saved data builds the slice with init, set saves once", function()
	local es = T.mock.engineState()
	local f = feature("a", { init = function() return { n = 0 } end })
	local st = State.new(es)
	local h = st:feature(f, {})
	local s = h:get()
	T.eq(s.n, 0)
	s.n = 1
	h:set(s)
	T.eq(es.sets, 0, "nothing written before flush")
	T.eq(st:flush(), true)
	T.eq(es.sets, 1)
	T.eq(es.data.f.a.n, 1)
	T.eq(es.data.v.a, 1)
	T.eq(st:flush(), false, "second flush writes nothing")
end)

T.test("state: no init gives an empty table, never nil", function()
	local st = State.new(T.mock.engineState())
	local s = st:feature(feature("a"), {}):get()
	T.eq(type(s), "table"); T.eq(next(s), nil)
end)

T.test("state: untouched state is neither read nor written", function()
	local es = T.mock.engineState()
	local reads = 0
	local get = es.get
	es.get = function(self) reads = reads + 1; return get(self) end
	local st = State.new(es)
	st:feature(feature("a"), {})
	T.eq(st:flush(), false)
	T.eq(reads, 0)
end)

T.test("state: changes without set are not saved (as with the engine)", function()
	local es = T.mock.engineState()
	es.data = { f = { a = { n = 5 } }, v = { a = 1 } }
	local st = State.new(es)
	st:feature(feature("a"), {}):get().n = 6
	T.eq(st:flush(), false)
	T.eq(es.data.f.a.n, 5)
end)

T.test("state: survives a new worker (new wrapper, same engine state)", function()
	local es = T.mock.engineState()
	local f = feature("a")
	local st1 = State.new(es)
	local h1 = st1:feature(f, {})
	h1:set({ n = 3 })
	st1:flush()
	local st2 = State.new(es)
	T.eq(st2:feature(f, {}):get().n, 3)
end)

T.test("state: features do not see each other's slices", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	st:feature(feature("a"), {}):set({ x = 1 })
	st:feature(feature("b"), {}):set({ x = 2 })
	st:flush()
	local st2 = State.new(es)
	T.eq(st2:feature(feature("a"), {}):get().x, 1)
	T.eq(st2:feature(feature("b"), {}):get().x, 2)
end)

T.test("state: set(nil) stores an empty table", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	st:feature(feature("a"), {}):set(nil)
	st:flush()
	T.eq(type(es.data.f.a), "table")
end)

T.test("state: stateVersion change runs migrate, or init without migrate", function()
	local es = T.mock.engineState()
	es.data = { f = { a = { old = 1 }, b = { old = 1 } }, v = { a = 1, b = 1 } }
	local seen
	local fa = feature("a", { stateVersion = 2, migrate = function(old, v) seen = v; return { new = old.old + 1 } end })
	local fb = feature("b", { stateVersion = 2, init = function() return { fresh = true } end })
	local st = State.new(es)
	T.eq(st:feature(fa, {}):get().new, 2); T.eq(seen, 1)
	T.eq(st:feature(fb, {}):get().fresh, true)
	st:flush()
	T.eq(es.data.v.a, 2); T.eq(es.data.v.b, 2)
	T.eq(es.data.f.b.old, nil)
end)

T.test("state: an unreadable engine state is never overwritten", function()
	local es = T.mock.engineState()
	es.data = { f = { a = { keep = true } } }
	es.get = function() error("busy") end
	local st = State.new(es)
	st:feature(feature("a"), {}):set({ lost = true })
	T.eq(st:flush(), false)
	T.eq(es.data.f.a.keep, true)
end)

T.test("state: garbage in the engine state is repaired, not trusted", function()
	local es = T.mock.engineState()
	es.data = { core = "x", f = 3 }
	local st = State.new(es)
	T.eq(type(st:coreData().on), "table")
	T.eq(type(st:feature(feature("a"), {}):get()), "table")
end)

T.test("state: read-only view (GUI) returns nil when nothing saved and refuses set", function()
	local es = T.mock.engineState()
	local st = State.new(es, true)
	local h = st:feature(feature("a", { init = function() return { n = 1 } end }), {})
	T.eq(h:get(), nil, "no init from the GUI")
	T.raises(function() h:set({}) end)
	T.eq(st:flush(), false)
	es.data = { f = { a = { n = 2 } }, v = { a = 1 } }
	T.eq(State.new(es, true):feature(feature("a"), {}):get().n, 2)
end)

T.test("state: GUI slices", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	local h = st:guiFeature(feature("a"))
	local g = h:get()
	g.open = true
	T.eq(st:flush(), true, "creating the slice counts as a change")
	T.eq(es.data.f.a.open, nil, "not set = not saved")
	h:set(g)
	st:flush()
	T.eq(es.data.f.a.open, true)
	h:set(nil)
	st:flush()
	T.eq(next(es.data.f.a), nil)
end)

T.test("state: a change without set is not saved even when another feature saves", function()
	local es = T.mock.engineState()
	es.data = { f = { a = { n = 0 } }, v = { a = 1 } }
	for _ = 1, 3 do
		local st = State.new(es)
		local s = st:feature(feature("a"), {}):get()
		s.n = s.n + 1
		st:feature(feature("b"), {}):set({ x = 1 })
		st:flush()
	end
	T.eq(es.data.f.a.n, 0)
end)

T.test("state: repeated get in one call returns the same table; changes after set stay unsaved", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	local h = st:feature(feature("a"), {})
	local s = h:get()
	s.n = 1
	T.eq(h:get().n, 1)
	h:set(s)
	s.n = 2
	st:flush()
	T.eq(es.data.f.a.n, 1)
end)

T.test("state: GUI view of a slice in an older layout is nil", function()
	local es = T.mock.engineState()
	es.data = { f = { a = { old = true } }, v = { a = 1 } }
	T.eq(State.new(es, true):feature(feature("a", { stateVersion = 2 }), {}):get(), nil)
end)

T.test("state: peek hands out a copy of another slice, never saved, no init", function()
	local es = T.mock.engineState()
	es.data = { f = { b = { region = "japan", list = { 1 } } }, v = { b = 1 } }
	local b = feature("b", { init = function() error("peek must not init") end })
	local st = State.new(es)
	local p = st:peek(b)
	T.eq(p.region, "japan")
	p.region = "x"; p.list[1] = 9
	T.eq(st:peek(b).region, "japan", "a change to the copy is not seen by the next peek")
	T.eq(st:peek(b).list[1], 1)
	T.eq(st:flush(), false, "a peek writes nothing")
	T.eq(es.data.f.b.region, "japan")
end)

T.test("state: peek is nil for no slice, an older layout, a nil feature, an unreadable state", function()
	local es = T.mock.engineState()
	es.data = { f = { b = { n = 1 } }, v = { b = 1 } }
	local st = State.new(es)
	T.eq(st:peek(feature("c")), nil, "nothing saved")
	T.eq(st:peek(feature("b", { stateVersion = 2 })), nil, "older layout")
	T.eq(st:peek(nil), nil)
	T.eq(es.data.v.b, 1, "no migrate from a peek")
	es.get = function() error("busy") end
	T.eq(State.new(es):peek(feature("b")), nil)
	-- the GUI's read-only view peeks the same way
	es.get = T.mock.engineState().get
	T.eq(State.new(es, true):peek(feature("b")).n, 1)
end)

T.test("state: peek sees what another feature set earlier in the same call", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	local b = feature("b")
	st:feature(b, {}):set({ n = 5 })
	T.eq(st:peek(b).n, 5)
end)

T.test("state: broken() tells an unreadable engine state from a new game", function()
	local es = T.mock.engineState()
	local h = State.new(es):feature(feature("a"), {})
	T.eq(h:broken(), false, "nothing saved yet is not broken")
	es.data = { f = { a = { n = 1 } }, v = { a = 1 } }
	T.eq(State.new(es):feature(feature("a"), {}):broken(), false)
	es.get = function() error("busy") end
	local st = State.new(es)
	local hb = st:feature(feature("a", { init = function() return { n = 0 } end }), {})
	T.eq(hb:broken(), true, "known before any get")
	T.eq(hb:get().n, 0, "get still hands out init data")
	hb:set({ n = 2 })
	T.eq(st:flush(), false)
	T.eq(State.new(es, true):feature(feature("a"), {}):broken(), true, "the GUI view too")
end)

------------------------------------------------------------------------
-- GUI state written by a call inside a call: base's fireReactEvent may
-- run the react handlers at once, inside gui.update, and they fire
-- fireGuiScriptEvent, so a whole guiHandleEvent (its own state wrapper,
-- its own write-back) runs between the outer update's read and its flush.
-- The fake here runs the inner call at once (whether the game does is
-- not measured; the e2e of 2026-11-22 saw a "shown (GUI)" line twice)
------------------------------------------------------------------------

-- the inner call: a wrapper of its own over the same engine state,
-- written back at its end
local function inner(es, id, fn)
	local st = State.new(es)
	local h = st:guiFeature(feature(id))
	local g = h:get()
	fn(g)
	h:set(g)
	st:flush()
end

T.test("state: GUI slices: another feature's set in the same call does not write over an inner call's mark", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { welcome = "shown" }, p = { sent = 1 } } }
	local st = State.new(es)
	local hw = st:guiFeature(feature("w"))
	T.eq(hw:get().welcome, "shown")
	-- the react side tells the closing inside this call
	inner(es, "w", function(g) g.welcome = "closed" end)
	-- a later feature of the same call writes its own slice
	local hp = st:guiFeature(feature("p"))
	local p = hp:get()
	p.sent = 2
	hp:set(p)
	T.eq(st:flush(), true)
	T.eq(es.data.f.w.welcome, "closed", "the inner call's mark stays")
	T.eq(es.data.f.p.sent, 2)
end)

T.test("state: GUI slices: the empty slice a first get makes does not write over the inner call's slice", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	-- the session's first look: no slice yet, get makes one (a change)
	T.eq(next(st:guiFeature(feature("w")):get()), nil)
	inner(es, "w", function(g) g.shown = 1900 end)
	st:flush()
	T.eq(es.data.f.w.shown, 1900)
end)

T.test("state: GUI slices: the same feature's own set and the inner call's mark both stay (keys apart)", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { depotNeed = "rail" } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	local g = h:get()
	g.depotNeed, g.depotKey = "rail,ship", "504"
	h:set(g)
	inner(es, "w", function(x) x.hints = { rail = true } end)
	st:flush()
	T.eq(es.data.f.w.hints and es.data.f.w.hints.rail, true, "the inner call's mark")
	T.eq(es.data.f.w.depotNeed, "rail,ship"); T.eq(es.data.f.w.depotKey, "504")
end)

T.test("state: GUI slices: a key this call took away goes, a key it did not touch keeps the inner call's value", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { hints = { rail = true }, depotKey = "1", n = 1 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	local g = h:get()
	-- (hint_reset: this session's marks go)
	g.hints = nil
	h:set(g)
	inner(es, "w", function(x) x.n = 2; x.depotKey = nil end)
	st:flush()
	T.eq(es.data.f.w.hints, nil, "taken away here")
	T.eq(es.data.f.w.n, 2, "the inner call's")
	T.eq(es.data.f.w.depotKey, nil, "the inner call took it away")
end)

T.test("state: GUI slices: a key both calls changed: this call's (it writes last)", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { shown = 1900 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	h:set({ shown = 1910 })
	inner(es, "w", function(x) x.shown = 1920 end)
	st:flush()
	T.eq(es.data.f.w.shown, 1910)
end)

T.test("state: GUI slices: a slice nobody set in this call is written as the engine holds it now", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { a = 1 }, p = {} } }
	local st = State.new(es)
	-- read only: a stale copy in this call
	T.eq(st:guiFeature(feature("w")):get().a, 1)
	st:guiFeature(feature("p")):set({ x = 1 })
	inner(es, "w", function(x) x.a = 2; x.b = { c = true } end)
	st:flush()
	T.eq(es.data.f.w.a, 2); T.eq(es.data.f.w.b.c, true)
	T.eq(es.data.f.p.x, 1)
end)

T.test("state: GUI slices: a second set after a flush in the same call is laid over what the flush wrote", function()
	local es = T.mock.engineState()
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	h:set({ a = 1 })
	st:flush()
	inner(es, "w", function(x) x.b = 2 end)
	h:set({ a = 3 })
	T.eq(st:flush(), true)
	T.eq(es.data.f.w.a, 3); T.eq(es.data.f.w.b, 2)
end)

T.test("state: GUI slices: odd input: the state unreadable at the flush, garbage there, userdata values", function()
	-- unreadable at the flush (read fine before): this call's table as before
	local es = T.mock.engineState()
	es.data = { f = { w = { a = 1 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	local g = h:get()
	g.a = 2
	h:set(g)
	es.get = function() error("restricted") end
	T.eq(st:flush(), true)
	T.eq(es.data.f.w.a, 2)
	-- garbage now (a string, a slice that is no table): this call's slice
	local es2 = T.mock.engineState()
	local st2 = State.new(es2)
	st2:guiFeature(feature("w")):set({ a = 1 })
	es2.data = "junk"
	st2:flush()
	T.eq(es2.data.f.w.a, 1)
	local es3 = T.mock.engineState()
	es3.data = { f = { w = { a = 1 } } }
	local st3 = State.new(es3)
	local h3 = st3:guiFeature(feature("w"))
	h3:set({ a = 1, b = 2 })
	es3.data = { f = { w = 7 } }
	st3:flush()
	T.eq(es3.data.f.w.a, 1); T.eq(es3.data.f.w.b, 2)
	-- a userdata value (as the engine's lists are) kept and compared by itself
	local u = T.mock.userdata({ 1, 2 })
	local es4 = T.mock.engineState()
	es4.get = function(self) return self.data end
	es4.set = function(self, d) self.sets = self.sets + 1; self.data = d end
	es4.data = { f = { w = { u = u, n = 1 } } }
	local st4 = State.new(es4)
	local h4 = st4:guiFeature(feature("w"))
	local g4 = h4:get()
	g4.n = 2
	h4:set(g4)
	st4:flush()
	T.eq(es4.data.f.w.u, u); T.eq(es4.data.f.w.n, 2)
end)

T.test("state: the game script's state is not read again at the flush (its calls do not nest)", function()
	local es = T.mock.engineState()
	local gets = 0
	local get = es.get
	es.get = function(self) gets = gets + 1; return get(self) end
	local st = State.new(es)
	st:feature(feature("a"), {}):set({ n = 1 })
	st:flush()
	T.eq(gets, 1)
	T.eq(es.data.f.a.n, 1)
	-- the GUI's: once more at the flush
	gets = 0
	local gs = State.new(es)
	gs:guiFeature(feature("w")):set({ x = 1 })
	gs:flush()
	T.eq(gets, 2)
end)

T.test("state: GUI slices: a get after a flush in the same call sees what the flush wrote, so a later set keeps the inner call's mark", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { shown = 1900 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	h:set({ shown = 1900, a = 1 })
	inner(es, "w", function(x) x.shown = 1910 end)
	st:flush()
	local g = h:get()
	T.eq(g.shown, 1910, "not the copy from before the flush")
	g.a = 2
	h:set(g)
	st:flush()
	T.eq(es.data.f.w.shown, 1910); T.eq(es.data.f.w.a, 2)
end)

T.test("state: GUI slices: a table this call holds unchanged keeps the inner call's change inside it", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { hints = { rail = true }, n = 1 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	local g = h:get()
	g.n = 2
	h:set(g)
	inner(es, "w", function(x) x.hints.ship = true end)
	st:flush()
	T.eq(es.data.f.w.hints.rail, true); T.eq(es.data.f.w.hints.ship, true, "the inner call's")
	T.eq(es.data.f.w.n, 2)
end)

T.test("state: GUI slices: set(nil) takes this call's keys away, a key the inner call added stays", function()
	local es = T.mock.engineState()
	es.data = { f = { w = { a = 1 } } }
	local st = State.new(es)
	local h = st:guiFeature(feature("w"))
	T.eq(h:get().a, 1)
	h:set(nil)
	inner(es, "w", function(x) x.b = 2 end)
	st:flush()
	T.eq(es.data.f.w.a, nil); T.eq(es.data.f.w.b, 2)
end)

T.test("state: GUI slices: a set that is no table does not raise at the flush, and is written as set", function()
	for _, v in ipairs({ "x", 7, true }) do
		local es = T.mock.engineState()
		es.data = { f = { w = { a = 1 } } }
		local st = State.new(es)
		st:guiFeature(feature("w")):set(v)
		inner(es, "p", function(x) x.n = 1 end)
		T.eq(st:flush(), true)
		T.eq(es.data.f.w, v)
		T.eq(es.data.f.p.n, 1, "the other slice as the inner call left it")
	end
end)
