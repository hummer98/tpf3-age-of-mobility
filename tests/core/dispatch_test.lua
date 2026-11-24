-- hooks: modifiers, postRunFn, game script, GUI, on/off
local T = ...
local D = T.dispatch

local function feature(id, extra)
	local f = { id = id, name = { ja = id, en = id } }
	for k, v in pairs(extra or {}) do f[k] = v end
	return f
end

T.test("modifiers: one addModifier per kind, features chained in index order, off skipped", function()
	local w = T.mock.world()
	local fs = {
		feature("a", { modifiers = { loadModel = function(_, d) d.trail = (d.trail or "") .. "a"; return d end } }),
		feature("b", { modifiers = { loadModel = function(_, d) d.trail = d.trail .. "b" end, loadModule = function(_, d) d.m = true end } }),
		feature("c", { modifiers = { loadModel = function(_, d) d.trail = d.trail .. "c"; return d end } }),
	}
	local n, failed = D.installModifiers(fs, T.options(fs, { c = 1 }), addModifier)
	T.eq(n, 2); T.eq(#failed, 0)
	T.eq(#w.modifiers.loadModel, 1, "one engine callback per kind")
	T.eq(w.applyModifiers("loadModel", "x.mdl", {}).trail, "ab", "nil return = patched in place; c is off")
	T.eq(w.applyModifiers("loadModule", "x.module", {}).m, true)
end)

T.test("modifiers: an error passes the data on, is logged once, later features still run", function()
	local w = T.mock.world()
	local fs = {
		feature("bad", { modifiers = { loadModel = function(_, d) d.half = true; error("boom") end } }),
		feature("good", { modifiers = { loadModel = function(_, d) d.good = true; return d end } }),
	}
	D.installModifiers(fs, T.options(fs, {}), addModifier)
	local d = w.applyModifiers("loadModel", "one.mdl", {})
	w.applyModifiers("loadModel", "two.mdl", {})
	T.eq(d.good, true); T.eq(d.half, true, "partial patch stays")
	T.eq(w.logsWith("bad: WARNING loadModel modifier failed"), 1)
	T.eq(w.logsWith("first: one.mdl"), 1)
end)

T.test("modifiers: an unknown kind fails alone", function()
	local w = T.mock.world()
	w.unknownModifiers = { loadNope = true }
	local fs = { feature("a", { modifiers = { loadNope = function() end, loadModel = function() end } }) }
	local n, failed = D.installModifiers(fs, T.options(fs, {}), addModifier)
	T.eq(n, 1); T.eq(#failed, 1)
	T.truthy(failed[1]:find("loadNope", 1, true))
	T.eq(#w.modifiers.loadModel, 1)
end)

T.test("modifiers: no features, nothing registered", function()
	local w = T.mock.world()
	T.eq(D.installModifiers({}, {}, addModifier), 0)
	T.eq(next(w.modifiers), nil)
end)

T.test("postRunFn: enabled only, errors isolated, ctx has options and log", function()
	local w = T.mock.world()
	local seen = {}
	local fs = {
		feature("a", { postRunFn = function(ctx) seen.a = ctx.options.enabled; ctx.log.info("hi") end }),
		feature("b", { postRunFn = function() error("nope") end }),
		feature("c", { postRunFn = function() seen.c = true end }),
	}
	local ran, failed = D.runPostRun(fs, T.options(fs, { c = 1 }))
	T.eq(ran, 1); T.eq(#failed, 1); T.eq(seen.a, true); T.eq(seen.c, nil)
	T.eq(w.logsWith("[AgeOfMobility] a: hi"), 1)
end)

T.test("combine: numbers multiply, first answer otherwise", function()
	T.eq(D.combine(nil, nil), nil)
	T.eq(D.combine(nil, { [0] = 2 })[0], 2)
	local r = D.combine({ [0] = 2, x = "a" }, { [0] = 1.5, x = "b", y = 1 })
	T.eq(r[0], 3); T.eq(r.x, "a"); T.eq(r.y, 1)
	T.eq(D.combine("first", { [0] = 2 }), "first")
end)

T.test("fare answers: [0] folds into every ride once some ride has [i], so neither reading of the engine drops or doubles it", function()
	local r = D.foldFare({ [0] = 2, [2] = 1.3 }, T.mock.userdata({ "a", "b", "c" }))
	T.eq(r[0], nil, "[0] goes: kept, an engine that multiplies would charge it twice")
	T.eq(r[1], 2); T.near(r[2], 2.6, 1e-9); T.eq(r[3], 2, "a ride without [i] still pays [0]")
	-- [0] alone, [i] alone, nothing, not a table: as they are
	T.eq(D.foldFare({ [0] = 2 }, { 1, 2 })[0], 2)
	T.eq(D.foldFare({ [0] = 2 }, { 1, 2 })[1], nil)
	T.eq(D.foldFare({ [1] = 1.3 }, { 1, 2 })[1], 1.3)
	T.eq(D.foldFare({ [1] = 1.3 }, { 1, 2 })[0], nil)
	T.eq(D.foldFare(nil, {}), nil)
	T.eq(D.foldFare("x", {}), "x")
	-- an unreadable list: up to the highest ride answered
	local u = D.foldFare({ [0] = 3, [2] = 2 }, nil)
	T.eq(u[1], 3); T.eq(u[2], 6); T.eq(u[3], nil)
	local e = D.foldFare({ [0] = 2, [3] = 1.5 }, {})
	T.eq(e[1], 2); T.eq(e[2], 2); T.eq(e[3], 3)
	-- not a number: kept
	T.eq(D.foldFare({ [0] = 2, [1] = "x", [2] = 1.5 }, { 1, 2 })[1], "x")
	-- the handler's own table is not changed
	local own = { [0] = 2, [1] = 1.5 }
	D.foldFare(own, { 1 })
	T.eq(own[0], 2); T.eq(own[1], 1.5)
	-- through the script: only for the fare event
	local w = T.mock.world()
	local fs = {
		feature("a", { gameScript = { events = { "OnCalcTicketPrice", "X" }, handleEvent = function() return { [0] = 2 } end } }),
		feature("b", { gameScript = { events = { "OnCalcTicketPrice", "X" }, handleEvent = function() return { [1] = 1.5 } end } }),
	}
	local s = T.gameScript(fs, w)
	local res = s.handleEvent(nil, w.state, "", "SimEntityAtVehicleSystem", "OnCalcTicketPrice", { "r1", "r2" })
	T.eq(res[0], nil); T.eq(res[1], 3); T.eq(res[2], 2)
	local other = s.handleEvent(nil, w.state, "", "id", "X", { "r1", "r2" })
	T.eq(other[0], 2); T.eq(other[1], 1.5)
end)

T.test("game script: update gets ctx with options and state, state kept across workers", function()
	local w = T.mock.world()
	local f = feature("a", { params = { { key = "k", name = { ja = "k", en = "k" },
		values = { { value = 10, ja = "10", en = "10" }, { value = 20, ja = "20", en = "20" } } } },
		gameScript = { update = function(ctx, dt)
			local s = ctx.state:get()
			s.n = (s.n or 0) + dt * ctx.options.k
			ctx.state:set(s)
		end } })
	w.modParams = { a__k = 2 }
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.gameScript({ f }, w).update(nil, w.state, 1) -- another worker
	T.eq(w.state.data.f.a.n, 40)
end)

T.test("game script: update is skipped while params are unreadable", function()
	local w = T.mock.world()
	local calls = 0
	local f = feature("a", { gameScript = { update = function() calls = calls + 1 end } })
	w.paramsFail = true
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.eq(calls, 0)
	T.eq(w.state.sets, 0, "defaults must not be recorded as the player's settings")
end)

T.test("game script: subscribes each listed event once, again after a load dropped them", function()
	local w = T.mock.world()
	local f = feature("a", { gameScript = { events = { "OnCalcTicketPrice", "age_of_mobility.a.cmd" }, handleEvent = function() end } })
	local off = feature("b", { defaultEnabled = false, gameScript = { events = { "OnOther" }, handleEvent = function() end } })
	T.gameScript({ f, off }, w).update(nil, w.state, 1)
	T.gameScript({ f, off }, w).update(nil, w.state, 1)
	T.eq(#w.state.subscriptions, 2, "disabled feature does not subscribe")
	-- a load without the engine keeping subscriptions
	for i = #w.state.subscriptions, 1, -1 do w.state.subscriptions[i] = nil end
	T.gameScript({ f, off }, w).update(nil, w.state, 1)
	T.eq(#w.state.subscriptions, 2)
end)

T.test("game script: handleEvent routes by name to enabled features and combines answers", function()
	local w = T.mock.world()
	local got = {}
	local mk = function(id, m, extra)
		return feature(id, { defaultEnabled = extra, gameScript = { events = { "OnCalcTicketPrice" },
			handleEvent = function(ctx, src, eid, name, param) got[#got + 1] = id .. ":" .. tostring(param.x); return { [0] = m } end } })
	end
	local fs = { mk("a", 2), mk("b", 1.5), mk("c", 10, false) }
	local s = T.gameScript(fs, w)
	local r = s.handleEvent(nil, w.state, "", "TransportVehicleSystem", "OnCalcTicketPrice", { x = 7 })
	T.eq(r[0], 3)
	T.eq(table.concat(got, ","), "a:7,b:7")
	T.eq(s.handleEvent(nil, w.state, "", "X", "OnUnknown", {}), nil, "unknown event")
	T.eq(w.state.sets, 0, "no state touched, nothing written")
end)

T.test("game script: handleEvent state writes land in the engine state", function()
	local w = T.mock.world()
	local f = feature("a", { gameScript = { events = { "E" }, handleEvent = function(ctx)
		local s = ctx.state:get(); s.n = (s.n or 0) + 1; ctx.state:set(s)
	end } })
	T.gameScript({ f }, w).handleEvent(nil, w.state, "", "x", "E", nil)
	T.gameScript({ f }, w).handleEvent(nil, w.state, "", "x", "E", nil)
	T.eq(w.state.data.f.a.n, 2)
end)

T.test("game script: a failing hook is logged, stops after MAX_FAILURES, others keep running", function()
	local w = T.mock.world()
	local good = 0
	local fs = {
		feature("bad", { gameScript = { update = function() error("boom") end } }),
		feature("good", { gameScript = { update = function() good = good + 1 end } }),
	}
	local s = T.gameScript(fs, w)
	for _ = 1, D.MAX_FAILURES + 3 do s.update(nil, w.state, 1) end
	T.eq(good, D.MAX_FAILURES + 3)
	T.eq(w.logsWith("bad: update failed"), D.MAX_FAILURES)
	T.eq(w.logsWith("off in this Lua state until reload"), 1)
end)

T.test("game script: onDisable once after the switch goes off, state kept", function()
	local w = T.mock.world()
	local disabled, updates = 0, 0
	local f = feature("a", { gameScript = {
		update = function(ctx) updates = updates + 1; ctx.state:set({ kept = true }) end,
		onDisable = function(ctx) disabled = disabled + 1; T.eq(ctx.options.enabled, false); T.eq(ctx.state:get().kept, true) end,
	} })
	T.gameScript({ f }, w).update(nil, w.state, 1)
	w.modParams = { a = 1 }
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.eq(updates, 1); T.eq(disabled, 1)
	T.eq(w.state.data.f.a.kept, true)
end)

T.test("game script: a feature switched off before it ever ran gets no onDisable", function()
	local w = T.mock.world()
	local disabled = 0
	local f = feature("a", { gameScript = { onDisable = function() disabled = disabled + 1 end } })
	w.modParams = { a = 1 }
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.eq(disabled, 0)
end)

T.test("game script: no features", function()
	local w = T.mock.world()
	local s = T.gameScript({}, w)
	s.update(nil, w.state, 1)
	T.eq(s.handleEvent(nil, w.state, "", "x", "E", nil), nil)
	s.guiUpdate(nil, w.state, w.guiState)
end)

T.test("gui: update and handleEvent with read-only game state and own GUI state", function()
	local w = T.mock.world()
	w.state.data = { f = { a = { n = 4 } }, v = { a = 1 } }
	local seen
	local f = feature("a", { gui = {
		update = function(ctx)
			seen = ctx.gameState:get().n
			local g = ctx.guiState:get(); g.open = true; ctx.guiState:set(g)
			T.raises(function() ctx.gameState:set({}) end)
		end,
		handleEvent = function(ctx, src, id, name) if name == "click" then return { ok = true } end end,
	} })
	local s = T.gameScript({ f }, w)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(seen, 4); T.eq(w.guiState.data.f.a.open, true)
	T.eq(w.state.data.f.a.n, 4, "game state untouched")
	T.eq(s.guiHandleEvent(nil, w.state, w.guiState, "", "btn", "click", nil).ok, true)
	T.eq(s.guiHandleEvent(nil, w.state, w.guiState, "", "btn", "hover", nil), nil)
end)

T.test("combine: a feature returning the same table every event does not snowball", function()
	local w = T.mock.world()
	local X2 = { [0] = 2 }
	local mk = function(id, r) return feature(id, { gameScript = { events = { "E" }, handleEvent = function() return r end } }) end
	local s = T.gameScript({ mk("a", X2), mk("b", { [0] = 1.5 }) }, w)
	for _ = 1, 3 do T.eq(s.handleEvent(nil, w.state, "", "x", "E", nil)[0], 3) end
	T.eq(X2[0], 2, "the feature's own table untouched")
	-- one answer alone is handed on as is
	T.eq(T.gameScript({ mk("a", X2) }, w).handleEvent(nil, w.state, "", "x", "E", nil)[0], 2)
end)

T.test("modifiers: a non-table answer passes the data on and is logged once", function()
	local w = T.mock.world()
	local fs = {
		feature("a", { modifiers = { loadModel = function(_, d) d.a = true; return true end } }),
		feature("b", { modifiers = { loadModel = function(_, d) d.b = true; return d end } }),
	}
	D.installModifiers(fs, T.options(fs, {}), addModifier)
	local d = w.applyModifiers("loadModel", "x.mdl", {})
	w.applyModifiers("loadModel", "y.mdl", {})
	T.eq(type(d), "table"); T.eq(d.a, true); T.eq(d.b, true)
	T.eq(w.logsWith("a: WARNING loadModel modifier failed"), 1)
	T.eq(w.logsWith("returned a boolean"), 1)
end)

T.test("game script: a failed onDisable is retried on the next check", function()
	local w = T.mock.world()
	local calls = 0
	local f = feature("a", { gameScript = { onDisable = function() calls = calls + 1; if calls == 1 then error("busy") end end } })
	T.gameScript({ f }, w).update(nil, w.state, 1)
	w.modParams = { a = 1 }
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.gameScript({ f }, w).update(nil, w.state, 1)
	T.eq(calls, 2, "failed once, done on the retry, then not again")
end)

T.test("game script: the core's bookkeeping reads the state only every CORE_CHECK_EVERY updates", function()
	local w = T.mock.world()
	local reads = 0
	local get = w.state.get
	w.state.get = function(self) reads = reads + 1; return get(self) end
	local s = T.gameScript({ feature("a") }, w)
	for _ = 1, D.CORE_CHECK_EVERY do s.update(nil, w.state, 1) end
	T.eq(reads, 1)
	s.update(nil, w.state, 1)
	T.eq(reads, 2)
end)

T.test("game script: handleEvent before the first update works (state built by init)", function()
	local w = T.mock.world()
	local f = feature("a", { gameScript = { events = { "E" }, init = function() return { n = 10 } end,
		handleEvent = function(ctx) local s = ctx.state:get(); s.n = s.n + 1; ctx.state:set(s) end } })
	T.gameScript({ f }, w).handleEvent(nil, w.state, "", "x", "E", nil)
	T.eq(w.state.data.f.a.n, 11)
end)

T.test("game script: ctx.peek reads another feature's slice as a copy, unknown id nil", function()
	local w = T.mock.world()
	w.state.data = { f = { b = { region = "japan" } }, v = { b = 1 } }
	local seen, unknown, own
	local a = feature("a", { gameScript = { update = function(ctx)
		local p = ctx.peek("b")
		seen = p.region
		p.region = "changed"
		unknown = ctx.peek("zzz")
		own = ctx.peek("a")
	end } })
	-- b is off: what it saved is still readable
	local b = feature("b", { defaultEnabled = false, gameScript = { update = function() end } })
	T.gameScript({ a, b }, w).update(nil, w.state, 1)
	T.eq(seen, "japan")
	T.eq(unknown, nil)
	T.eq(w.state.data.f.b.region, "japan", "the change to the copy is not saved")
	T.eq(own, nil, "a never saved, peeking it does not build it")
	T.eq(w.state.data.f.a, nil)
end)

T.test("game script: ctx.peek in handleEvent and onDisable, ctx.peek in the GUI", function()
	local w = T.mock.world()
	w.state.data = { f = { b = { n = 7 } }, v = { b = 1 } }
	local got = {}
	local b = feature("b", { gameScript = { update = function() end } })
	local a = feature("a", {
		gameScript = { events = { "E" }, handleEvent = function(ctx) got.event = ctx.peek("b").n end,
			onDisable = function(ctx) got.disable = ctx.peek("b").n end },
		gui = { update = function(ctx) got.gui = ctx.peek("b").n end },
	})
	local s = T.gameScript({ a, b }, w)
	s.update(nil, w.state, 1)
	s.handleEvent(nil, w.state, "", "", "E", nil)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(got.event, 7); T.eq(got.gui, 7)
	w.modParams = { a = 1 }
	T.gameScript({ a, b }, w).update(nil, w.state, 1)
	T.eq(got.disable, 7)
end)

T.test("game script: ctx.state:broken() on an unreadable state, logged once per worker", function()
	local w = T.mock.world()
	local seen = {}
	local f = feature("a", { gameScript = { update = function(ctx) seen[#seen + 1] = ctx.state:broken() end } })
	local s = T.gameScript({ f }, w)
	s.update(nil, w.state, 1)
	T.eq(seen[1], false)
	T.eq(w.logsWith("game state unreadable"), 0)
	w.state.get = function() error("busy") end
	s.update(nil, w.state, 1)
	s.update(nil, w.state, 1)
	T.eq(seen[2], true); T.eq(seen[3], true)
	T.eq(w.logsWith("game state unreadable"), 1, "once per worker")
end)

T.test("game script: an unreadable state in handleEvent is logged once per worker too", function()
	local w = T.mock.world()
	local seen = {}
	local f = feature("a", { gameScript = { events = { "E" }, handleEvent = function(ctx) seen[#seen + 1] = ctx.state:broken() end } })
	local s = T.gameScript({ f }, w)
	w.state.get = function() error("busy") end
	s.handleEvent(nil, w.state, "", "", "E", nil)
	s.handleEvent(nil, w.state, "", "", "E", nil)
	T.eq(seen[1], true); T.eq(seen[2], true)
	T.eq(w.logsWith("game state unreadable"), 1)
end)

T.test("ctx.isOn: other features on / off, nil for an id not in the index, in every hook", function()
	local w = T.mock.world()
	local got = {}
	local b = feature("b", { defaultEnabled = false })
	local a = feature("a", {
		postRunFn = function(ctx) got.post = { ctx.isOn("a"), ctx.isOn("b"), ctx.isOn("zzz") } end,
		gameScript = { update = function(ctx) got.update = { ctx.isOn("a"), ctx.isOn("b"), ctx.isOn("zzz") } end },
		gui = { update = function(ctx) got.gui = { ctx.isOn("b") } end },
	})
	local opts = T.options({ a, b }, {})
	D.runPostRun({ a, b }, opts)
	T.eq(got.post[1], true); T.eq(got.post[2], false); T.eq(got.post[3], nil)
	local s = T.gameScript({ a, b }, w)
	s.update(nil, w.state, 1)
	T.eq(got.update[1], true); T.eq(got.update[2], false); T.eq(got.update[3], nil)
	w.modParams = { b = 2 }
	s = T.gameScript({ a, b }, w)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(got.gui[1], true, "b switched on in the params")
end)

T.test("preRunFn: enabled only, errors isolated, gets the base config and base's params", function()
	local _w = T.mock.world()
	local seen = {}
	local cfg, params = { costs = {} }, { x = 1 }
	local fs = {
		feature("a", { preRunFn = function(ctx, c, p) seen.a = { ctx.options.enabled, c, p } end }),
		feature("b", { preRunFn = function() error("nope") end }),
		feature("c", { preRunFn = function() seen.c = true end }),
	}
	local ran, failed = D.runPreRun(fs, T.options(fs, { c = 1 }), cfg, params)
	T.eq(ran, 1); T.eq(#failed, 1); T.eq(seen.c, nil)
	T.eq(seen.a[1], true); T.eq(seen.a[2], cfg); T.eq(seen.a[3], params)
	T.truthy(failed[1]:find("b: ", 1, true))
	-- no params: an empty table, never nil
	D.runPreRun({ fs[1] }, T.options({ fs[1] }, {}), cfg, nil)
	T.eq(type(seen.a[3]), "table")
end)

-- delivery_rating_off was taken out (D-20261117-08): a save made with it on
-- keeps cargo_delivery sensitivity 0 per recorded town until this undo runs
T.test("retired: delivery_rating_off's towns get the difficulty value back once, slice dropped", function()
	local w = T.mock.world()
	w.add(11, "TOWN", {}); w.add(12, "TOWN", {})
	w.state.data = { core = { on = { delivery_rating_off = true }, subs = {} },
		f = { delivery_rating_off = { towns = { ["11"] = 5, ["12"] = 5, ["99"] = 5 }, month = 0 } },
		v = { delivery_rating_off = 1 } }
	T.gameScript({}, w).update(nil, w.state, 1)
	T.eq(#w.sent, 2, "gone town 99 skipped")
	for _, c in ipairs(w.sent) do
		T.eq(c.name, "setTownRatingSensitivity"); T.eq(c.p.rating, "cargo_delivery"); T.eq(c.p.sensitivity, nil)
	end
	T.eq(w.state.data.core.on.delivery_rating_off, nil)
	T.eq(w.state.data.f.delivery_rating_off, nil)
	T.eq(w.state.data.v.delivery_rating_off, nil)
	T.eq(w.logsWith("[AgeOfMobility] retired delivery_rating_off: 2 towns restored"), 1)
	T.gameScript({}, w).update(nil, w.state, 1)
	T.eq(#w.sent, 2, "once")
	T.eq(w.logsWith("retired delivery_rating_off:"), 1, "one line, never again")
end)

T.test("retired: a save without the feature on sends nothing", function()
	local w = T.mock.world()
	w.add(11, "TOWN", {})
	w.state.data = { core = { on = {}, subs = {} }, f = { delivery_rating_off = { towns = {} } }, v = { delivery_rating_off = 1 } }
	T.gameScript({}, w).update(nil, w.state, 1)
	T.eq(#w.sent, 0)
	T.eq(w.logsWith("retired "), 0, "no undo, no line")
end)

-- people_happiness_off was taken out (D-20261117-24): a save made with it on
-- keeps people_happiness sensitivity 0 per recorded town until this undo runs
T.test("retired: people_happiness_off's towns get the difficulty value back once, slice dropped", function()
	local w = T.mock.world()
	w.add(11, "TOWN", {}); w.add(12, "TOWN", {})
	w.state.data = { core = { on = { people_happiness_off = true, exposure_pollution_rating = true }, subs = {} },
		f = { people_happiness_off = { towns = { ["11"] = 5, ["12"] = 5, ["99"] = 5, bad = 5 }, month = 3 },
			exposure_pollution_rating = { keep = 1 } },
		v = { people_happiness_off = 1, exposure_pollution_rating = 1 } }
	T.gameScript({}, w).update(nil, w.state, 1)
	T.eq(#w.sent, 2, "gone town 99 and a bad key skipped")
	local seen = {}
	for _, c in ipairs(w.sent) do
		T.eq(c.name, "setTownRatingSensitivity"); T.eq(c.p.rating, "people_happiness"); T.eq(c.p.sensitivity, nil)
		seen[c.p.townEntity] = true
	end
	T.truthy(seen[11] and seen[12])
	-- the mark: out of core.on, its slice gone; nothing else touched
	T.eq(w.state.data.core.on.people_happiness_off, nil)
	T.eq(w.state.data.f.people_happiness_off, nil)
	T.eq(w.state.data.v.people_happiness_off, nil)
	T.eq(w.state.data.core.on.exposure_pollution_rating, true)
	T.eq(w.state.data.f.exposure_pollution_rating.keep, 1)
	-- next load (new worker) and next tick: nothing sent again
	T.eq(w.logsWith("[AgeOfMobility] retired people_happiness_off: 2 towns restored"), 1, "gone and bad keys not counted")
	T.gameScript({}, w).update(nil, w.state, 1)
	T.gameScript({}, w).update(nil, w.state, 1)
	T.eq(#w.sent, 2, "once")
	T.eq(w.logsWith("retired people_happiness_off:"), 1, "one line, never again")
end)

T.test("retired: people_happiness_off and delivery_rating_off in one save each restore their own rating", function()
	local w = T.mock.world()
	w.add(11, "TOWN", {})
	w.state.data = { core = { on = { people_happiness_off = true, delivery_rating_off = true }, subs = {} },
		f = { people_happiness_off = { towns = { ["11"] = 5 } }, delivery_rating_off = { towns = { ["11"] = 5 } } },
		v = { people_happiness_off = 1, delivery_rating_off = 1 } }
	T.gameScript({}, w).update(nil, w.state, 1)
	local ratings = {}
	for _, c in ipairs(w.sent) do ratings[c.p.rating] = (ratings[c.p.rating] or 0) + 1 end
	T.eq(ratings.people_happiness, 1); T.eq(ratings.cargo_delivery, 1); T.eq(#w.sent, 2)
	T.eq(next(w.state.data.core.on), nil)
	T.eq(w.logsWith("retired people_happiness_off: 1 towns restored"), 1)
	T.eq(w.logsWith("retired delivery_rating_off: 1 towns restored"), 1)
end)

T.test("retired: people_happiness_off without a slice, or a broken one, sends nothing and is marked done", function()
	for _, slice in ipairs({ "none", "number", "string", "towns not a table" }) do
		local w = T.mock.world()
		w.add(11, "TOWN", {})
		local f, v = {}, {}
		if slice == "number" then f.people_happiness_off, v.people_happiness_off = 42, 1
		elseif slice == "string" then f.people_happiness_off, v.people_happiness_off = "x", 1
		elseif slice == "towns not a table" then f.people_happiness_off, v.people_happiness_off = { towns = 7 }, 1 end
		w.state.data = { core = { on = { people_happiness_off = true }, subs = {} }, f = f, v = v }
		T.gameScript({}, w).update(nil, w.state, 1)
		T.eq(#w.sent, 0, slice)
		T.eq(w.state.data.core.on.people_happiness_off, nil, slice)
		T.eq(w.state.data.f.people_happiness_off, nil, slice)
		-- the line still says it is done, with nothing to restore
		T.eq(w.logsWith("retired people_happiness_off: 0 towns restored"), 1, slice)
	end
end)

T.test("retired: people_happiness_off a send fails: retried, restored towns not sent again", function()
	local w = T.mock.world()
	w.add(11, "TOWN", {}); w.add(12, "TOWN", {})
	w.state.data = { core = { on = { people_happiness_off = true }, subs = {} },
		f = { people_happiness_off = { towns = { ["11"] = 5, ["12"] = 5 } } }, v = { people_happiness_off = 1 } }
	local real = api.cmd.sendCommand
	local calls = 0
	api.cmd.sendCommand = function(cmd, ...)
		calls = calls + 1
		if calls == 1 then error("refused") end
		return real(cmd, ...)
	end
	local s = T.gameScript({}, w)
	s.update(nil, w.state, 1)
	T.eq(#w.sent, 1, "one of two")
	T.eq(w.state.data.core.on.people_happiness_off, true, "kept for the retry")
	T.eq(w.logsWith("towns restored"), 0, "no success line while a town is left")
	T.eq(w.logsWith("people_happiness_off: onDisable failed (1)"), 1)
	api.cmd.sendCommand = real
	-- the core looks again at its next bookkeeping
	for _ = 1, D.CORE_CHECK_EVERY do s.update(nil, w.state, 1) end
	T.eq(#w.sent, 2, "the other one only")
	T.eq(w.state.data.core.on.people_happiness_off, nil)
	T.eq(w.state.data.f.people_happiness_off, nil)
	-- the count spans both tries
	T.eq(w.logsWith("[AgeOfMobility] retired people_happiness_off: 2 towns restored"), 1)
end)

T.test("retired: people_happiness_off is out of the index, the settings and every text", function()
	for _, id in ipairs(dofile(T.root .. "/content/features/index.lua")) do T.truthy(id ~= "people_happiness_off") end
	local files = { "content/features/aom_window/tabs.lua", "content/features/passenger_speed_xp.lua", "tools/generate.lua",
		"docs/modio_description.md", "mod.json", "strings.json", "_metadata/modinfo.json", "README.md" }
	for _, p in ipairs(files) do
		local fh = io.open(T.root .. "/" .. p, "rb")
		if fh then
			local s = fh:read("*a"); fh:close()
			for _, needle in ipairs({ "people_happiness_off", "住民の満足の評価を無効化", "No vanilla resident happiness rating", "一本化", "leaving the speed rating alone", "rated once", "gives way to the speed rating", "at its best in every town", "as the one passenger rating" }) do
				T.eq(s:find(needle, 1, true), nil, p .. ": " .. needle)
			end
		end
	end
	local fh = io.open(T.root .. "/content/features/people_happiness_off.lua", "rb")
	T.eq(fh, nil, "the feature file is gone")
	if fh then fh:close() end
end)

T.test("retired: delivery_rating_off is out of the index and every text", function()
	for _, id in ipairs(dofile(T.root .. "/content/features/index.lua")) do T.truthy(id ~= "delivery_rating_off") end
	local files = { "content/features/aom_window/tabs.lua", "content/features/cargo_freshness.lua", "tools/generate.lua",
		"docs/modio_description.md", "res/config/mod.lua", "README.md" }
	for _, p in ipairs(files) do
		local fh = io.open(T.root .. "/" .. p, "rb")
		if fh then
			local s = fh:read("*a"); fh:close()
			for _, needle in ipairs({ "delivery_rating_off", "配送遅れの評価を無効化", "No late-delivery rating" }) do
				T.eq(s:find(needle, 1, true), nil, p .. ": " .. needle)
			end
		end
	end
end)
