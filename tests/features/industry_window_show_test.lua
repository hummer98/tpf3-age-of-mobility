local T = ...

-- industry_window.show: the test event that opens an industry's window and
-- scrolls it to the upgrades' cards (industry_upgrades/show_test.lua), for
-- the frames of an automated in-game test. The button's side (the event,
-- the open, the TICK's asks), the card's side (its job, the refs, the two
-- scrolls), and the switch: with the development test tools off nothing
-- happens but one line.

local show = require "hummer_age_of_mobility::/features/industry_upgrades/show_test.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"

-- a world with three industries: 501 in construction 400 ("Hill Coal
-- Mine"), 511 in 410 ("Coal Mine Valley"), 521 alone ("Oil refinery");
-- 600 a town building (neither)
local function world()
	local w = T.mock.world()
	w.add(400, "CONSTRUCTION", { subconstructions = { 499, 501 } })
	w.add(499, "MODEL_INSTANCE_LIST", {})
	w.add(501, "INDUSTRY", {})
	w.add(410, "CONSTRUCTION", { subconstructions = { 511 } })
	w.add(511, "INDUSTRY", {})
	w.add(521, "INDUSTRY", {})
	w.add(600, "TOWN_BUILDING", {})
	w.add(700, "CONSTRUCTION", { subconstructions = { 499 } })
	local cons = { [501] = 400, [499] = 400, [511] = 410 }
	local names = { [400] = "Hill Coal Mine", [410] = "Coal Mine Valley", [521] = "Oil refinery" }
	api.engine.system.streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e) return cons[e] or -1 end }
	api.engine.util.getEntityName = function(e)
		if w.iterating then error("std::exception") end
		return names[e] or ("e" .. tostring(e))
	end
	return w
end

-- base's react as far as show_test.lua uses it: joins run by hand, events
-- recorded
local function fakeReact()
	local R = { joins = {}, fired = {} }
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	R.fireEvent = function(_target, name, p) R.fired[#R.fired + 1] = { name = name, p = p } end
	R.runJoins = function()
		local list = R.joins
		R.joins = {}
		for _, fn in ipairs(list) do fn() end
	end
	R.firedNamed = function(name)
		local out = {}
		for _, e in ipairs(R.fired) do if e.name == name then out[#out + 1] = e end end
		return out
	end
	return R
end

local function switch(on)
	local refused = {}
	return { guiOn = function() return on end, refuse = function(what) refused[#refused + 1] = what end, refused = refused }
end

T.test("request: industry and card read; the card upgrades by default", function()
	local r = show.request({ industry = 501 })
	T.eq(r.query, 501); T.eq(r.card, "upgrades")
	r = show.request({ industry = "511", card = "top" })
	T.eq(r.query, 511, "a number in a string is an id"); T.eq(r.card, "top")
	r = show.request({ industry = "  coal  " })
	T.eq(r.query, "coal", "a name, trimmed")
	T.eq(#show.request({ industry = string.rep("x", 200) }).query, 64, "a long name is cut")
	r = show.request({ industry = 501, card = "boost_end" })
	T.eq(r.query, 501); T.eq(r.card, "boost_end")
	local _, why = show.request({ industry = 501, card = "BOOST_END" })
	T.truthy(why:find("unknown card BOOST_END", 1, true), "the value as written, case kept")
end)

T.test("show: boost_end: opened, and the TICK asks the card with boost_end", function()
	local w = world()
	show._reset()
	local R = fakeReact()
	T.eq(show.show(R, switch(true), { industry = 501, card = "boost_end" }), true)
	R.runJoins()
	T.eq(#R.firedNamed("selectEntity"), 1)
	T.eq(w.logsWith("opening industry 501 (Hill Coal Mine), card boost_end"), 1)
	T.eq(w.logsWith("no scroll asked"), 0)
	T.eq(show._job().card, "boost_end")
	show.tick(R); R.runJoins()
	local asks = R.firedNamed(show.EV_SCROLL)
	T.eq(#asks, 1); T.eq(asks[1].p.card, "boost_end")
	show._reset()
end)

T.test("request: what is not asked right is refused with why", function()
	local _, why = show.request(nil)
	T.truthy(why:find("no params", 1, true))
	_, why = show.request("odd")
	T.truthy(why:find("no params", 1, true))
	_, why = show.request({})
	T.truthy(why:find("no industry", 1, true))
	_, why = show.request({ industry = "   " })
	T.truthy(why:find("no industry", 1, true))
	_, why = show.request({ industry = {} })
	T.truthy(why:find("no industry", 1, true))
	_, why = show.request({ industry = 501, card = "stocks" })
	T.truthy(why:find("unknown card stocks (known: upgrades, top, boost_end)", 1, true), why)
	_, why = show.request({ industry = 501, card = 3 })
	T.truthy(why:find("unknown card 3", 1, true))
	_, why = show.request({ industry = -1 })
	T.truthy(why:find("not an id", 1, true))
	_, why = show.request({ industry = 1.5 })
	T.truthy(why:find("not an id", 1, true))
	_, why = show.request({ industry = 0 / 0 })
	T.truthy(why:find("not an id", 1, true))
end)

T.test("resolve: the industry's id, its construction's id, or part of its name", function()
	world()
	local e, name, note = show.resolve(501)
	T.eq(e, 501); T.eq(name, "Hill Coal Mine", "the construction's name, as the window's title"); T.eq(note, nil)
	e, name, note = show.resolve(400)
	T.eq(e, 501, "the industry of the construction"); T.eq(name, "Hill Coal Mine"); T.eq(note, "construction 400")
	e, name = show.resolve(521)
	T.eq(e, 521); T.eq(name, "Oil refinery", "an industry without a construction: its own name")
	e, name = show.resolve("REFINERY")
	T.eq(e, 521, "case ignored"); T.eq(name, "Oil refinery")
	e, name, note = show.resolve("coal mine")
	T.eq(e, 501, "of two, the lowest id"); T.eq(name, "Hill Coal Mine")
	T.truthy(note:find("2 named like", 1, true), note)
	e = show.resolve("Valley")
	T.eq(e, 511)
	e = show.resolve("e.")
	T.eq(e, nil, "a plain find, not a pattern")
end)

T.test("resolve: no such entity, a wrong kind, a construction without an industry, no name", function()
	world()
	local e, why = show.resolve(9999)
	T.eq(e, nil); T.eq(why, "no entity 9999")
	e, why = show.resolve(600)
	T.eq(e, nil); T.truthy(why:find("not an industry", 1, true))
	e, why = show.resolve(700)
	T.eq(e, nil); T.eq(why, "construction 700 holds no industry")
	e, why = show.resolve("brewery")
	T.eq(e, nil); T.truthy(why:find("no industry named like \"brewery\"", 1, true))
	local saved = api.type
	api.type = nil
	e, why = show.resolve(501)
	api.type = saved
	T.eq(e, nil); T.eq(why, "no game API")
end)

T.test("show: dev_tests off: refused with the switch's line, nothing opened", function()
	world()
	show._reset()
	local R, sw = fakeReact(), switch(false)
	T.eq(show.show(R, sw, { industry = 501 }), false)
	T.eq(sw.refused[1], show.EV)
	T.eq(#R.joins, 0); T.eq(#R.fired, 0)
	T.eq(show._job(), nil)
	-- the TICK has nothing to ask
	show.tick(R)
	T.eq(#R.joins, 0)
end)

T.test("show: opens the window in a join with stack=true (no close-all), the TICK asks the card until it answers", function()
	local w = world()
	show._reset()
	local R, sw = fakeReact(), switch(true)
	T.eq(show.show(R, sw, { industry = 400, card = "upgrades" }), true)
	T.eq(#R.fired, 0, "nothing inside the event")
	R.runJoins()
	local sel = R.firedNamed("selectEntity")
	T.eq(#sel, 1); T.eq(sel[1].p.entity, 501, "the industry, not its construction"); T.eq(sel[1].p.stack, true, "stack: the other windows and the tools stay")
	T.eq(w.logsWith("[AgeOfMobility] industry_window: opening industry 501 (Hill Coal Mine), construction 400, card upgrades"), 1)
	local job = show._job()
	T.eq(job.industry, 501); T.eq(job.card, "upgrades")
	show.tick(R)
	T.eq(#R.firedNamed(show.EV_SCROLL), 0, "asked from a join")
	R.runJoins()
	local asks = R.firedNamed(show.EV_SCROLL)
	T.eq(#asks, 1); T.eq(asks[1].p.industry, 501); T.eq(asks[1].p.seq, job.seq); T.eq(asks[1].p.card, "upgrades")
	-- another job's answer does not end this one
	show.done({ seq = job.seq + 1 })
	show.done("odd")
	T.truthy(show._job() ~= nil)
	show.tick(R); R.runJoins()
	T.eq(#R.firedNamed(show.EV_SCROLL), 2, "asked again")
	show.done({ seq = job.seq, industry = 501, result = "scrolled" })
	T.eq(show._job(), nil)
	show.tick(R); R.runJoins()
	T.eq(#R.firedNamed(show.EV_SCROLL), 2, "not after the answer")
end)

T.test("show: no answer from the card: given up with card not found after MAX_TICKS", function()
	local w = world()
	show._reset()
	local R = fakeReact()
	show.show(R, switch(true), { industry = 521 })
	R.runJoins()
	for _ = 1, show.MAX_TICKS do show.tick(R) end
	R.runJoins()
	T.eq(#R.firedNamed(show.EV_SCROLL), show.MAX_TICKS)
	T.eq(w.logsWith("industry_window: card not found"), 0)
	show.tick(R)
	T.eq(w.logsWith("[AgeOfMobility] industry_window: card not found: upgrades of industry 521"), 1)
	T.eq(show._job(), nil)
end)

T.test("show: top only opens the window: no windows closed, no scroll asked", function()
	local w = world()
	show._reset()
	local R = fakeReact()
	show.show(R, switch(true), { industry = "oil", card = "top" })
	R.runJoins()
	T.eq(#R.firedNamed("closeAllWindows"), 0, "base's closeAll would clear every tool too")
	local sel = R.firedNamed("selectEntity")
	T.eq(#sel, 1); T.eq(sel[1].p.entity, 521)
	T.eq(show._job(), nil)
	show.tick(R); R.runJoins()
	T.eq(#R.firedNamed(show.EV_SCROLL), 0)
	T.eq(w.logsWith("opening industry 521 (Oil refinery), card top (no scroll asked)"), 1)
	T.eq(sel[1].p.stack, true)
end)

T.test("show: unknown card, no industry, a wrong id: one line each, nothing opened", function()
	local w = world()
	show._reset()
	local R = fakeReact()
	T.eq(show.show(R, switch(true), { industry = 501, card = "stocks" }), false)
	T.eq(#R.joins, 0)
	T.eq(w.logsWith("[AgeOfMobility] industry_window: show ignored: unknown card stocks"), 1)
	T.eq(show.show(R, switch(true), nil), false)
	T.eq(w.logsWith("show ignored: no params"), 1)
	show.show(R, switch(true), { industry = 600 })
	show.show(R, switch(true), { industry = "brewery" })
	R.runJoins()
	T.eq(#R.fired, 0)
	T.eq(w.logsWith("[AgeOfMobility] industry_window: industry not found: entity 600 is not an industry"), 1)
	T.eq(w.logsWith("industry not found: no industry named like"), 1)
	T.eq(show._job(), nil)
	-- the engine failing in the join: a line, not an error
	api.engine.getComponent = function() error("boom") end
	api.engine.entityExists = function() error("boom") end
	show.show(R, switch(true), { industry = 501 })
	T.eq(pcall(R.runJoins), true)
	T.eq(#R.fired, 0)
end)

T.test("forCard: only an upgrades or boost_end ask for this industry, once per job", function()
	T.eq(show.forCard({ seq = 1, industry = 501, card = "upgrades" }, 501, nil), true)
	T.eq(show.forCard({ seq = 1, industry = "501", card = "upgrades" }, 501, nil), true)
	T.eq(show.forCard({ seq = 1, industry = 511, card = "upgrades" }, 501, nil), false)
	T.eq(show.forCard({ seq = 1, industry = 501, card = "top" }, 501, nil), false)
	T.eq(show.forCard({ industry = 501, card = "upgrades" }, 501, nil), false)
	T.eq(show.forCard({ seq = 1, industry = 501, card = "upgrades" }, 501, { seq = 1 }), false, "the same job again")
	T.eq(show.forCard({ seq = 2, industry = 501, card = "upgrades" }, 501, { seq = 1, done = true }), true)
	T.eq(show.forCard(nil, 501, nil), false)
	T.eq(show.forCard({ seq = 1, card = "upgrades" }, nil, nil), false)
	T.eq(show.forCard({ seq = 1, industry = 501, card = "boost_end" }, 501, nil), true)
	T.eq(show.forCard({ seq = 1, industry = 501, card = "stocks" }, 501, nil), false)
	T.eq(show.forCard({ seq = 1, industry = 501 }, 501, nil), false, "no card: not an ask")
end)

T.test("lastIndex: the last card, or for boost_end the boost's card", function()
	local m = { cards = { { id = "pollution" }, { id = "boost" }, { id = "storage" } } }
	T.eq(show.lastIndex({ seq = 1 }, m), 3)
	T.eq(show.lastIndex({ seq = 1, card = "upgrades" }, m), 3)
	T.eq(show.lastIndex({ seq = 1, card = "boost_end" }, m), 2)
	T.eq(show.lastIndex({ seq = 1, card = "boost_end" }, { cards = { { id = "pollution" }, { id = "storage" } } }), nil)
	T.eq(show.lastIndex({ seq = 1, card = "boost_end" }, { cards = { { id = "all" } } }), nil, "the one card of an industry that cannot take them")
	T.eq(show.lastIndex({ seq = 1, card = "boost_end" }, { cards = {} }), nil)
	T.eq(show.lastIndex({ seq = 1, card = "boost_end" }, nil), nil)
	local refs = { head = {}, last = {} }
	T.eq(show.attach({ seq = 1, card = "boost_end" }, { cards = { { id = "storage" } } }, refs), false, "no ref without the boost's card")
	T.eq(show.attach({ seq = 1, card = "boost_end" }, m, refs), true)
end)

-- a node ref as base's react hands it: get() the node (a table with
-- ensureVisible here), calls recorded
local function nodeRef(calls, name, fail)
	local node = { ensureVisible = function() if fail then error(name .. " cannot scroll") end; calls[#calls + 1] = name end }
	local cell = nil
	return { get = function() return cell end, set = function(_, v) cell = v end, node = node, fill = function(self) cell = self.node end }
end

T.test("cardStep: the last card, then the heading, each in a join after the layout settled", function()
	local w = world()
	local R, calls = fakeReact(), {}
	local refs = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last") }
	refs.head:fill(); refs.last:fill()
	local m = { cards = { { id = "a" }, { id = "b" } } }
	local j = { seq = 7, steps = 0, attached = true }
	for _ = 1, show.SETTLE_STEPS - 1 do show.cardStep(R, j, 501, m, refs) end
	T.eq(#R.joins, 0, "not before the layout settled")
	show.cardStep(R, j, 501, m, refs)
	R.runJoins()
	T.eq(calls[1], "last")
	for _ = 1, show.SETTLE_STEPS do show.cardStep(R, j, 501, m, refs) end
	T.eq(j.done, true)
	R.runJoins()
	T.eq(calls[2], "head"); T.eq(#calls, 2)
	T.eq(w.logsWith("[AgeOfMobility] industry_window: scrolled to the upgrades of industry 501 (2 cards)"), 1)
	local done = R.firedNamed(show.EV_DONE)
	T.eq(#done, 1); T.eq(done[1].p.seq, 7); T.eq(done[1].p.result, "scrolled")
	-- over: nothing more
	show.cardStep(R, j, 501, m, refs)
	T.eq(#R.joins, 0)
end)

T.test("cardStep: no refs, no card, a failing scroll, no read in time", function()
	local w = world()
	local R, calls = fakeReact(), {}
	-- a react without node refs
	local j = { seq = 1, steps = 0 }
	show.cardStep(R, j, 501, { cards = { {} } }, nil)
	T.eq(j.done, true); R.runJoins()
	T.eq(w.logsWith("industry_window: scroll failed: upgrades of industry 501 (no node refs in this react)"), 1)
	T.eq(R.firedNamed(show.EV_DONE)[1].p.result, "failed")
	-- an industry without AoM cards
	local refs = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last") }
	j = { seq = 2, steps = 0 }
	show.cardStep(R, j, 501, { cards = {} }, refs)
	R.runJoins()
	T.eq(w.logsWith("industry_window: card not found: upgrades of industry 501 (the industry shows no AoM card)"), 1)
	T.eq(R.firedNamed(show.EV_DONE)[2].p.result, "no card")
	-- nothing read: waits, then gives up
	j = { seq = 3, steps = 0 }
	for _ = 1, show.MAX_WAIT_STEPS do show.cardStep(R, j, 501, nil, refs) end
	T.eq(j.done, nil, "still waiting")
	show.cardStep(R, j, 501, nil, refs)
	T.eq(j.done, true); R.runJoins()
	T.eq(w.logsWith("card not found: upgrades of industry 501 (the card had nothing to show"), 1)
	-- the heading's node not made, the last card's scroll failing: logged, no error
	local bad = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last", true) }
	bad.last:fill()
	j = { seq = 4, steps = 0, attached = true }
	for _ = 1, 2 * show.SETTLE_STEPS do show.cardStep(R, j, 501, { cards = { {} } }, bad) end
	T.eq(pcall(R.runJoins), true)
	T.eq(w.logsWith("industry_window: scroll failed: upgrades of industry 501: "), 1)
	T.eq(R.firedNamed(show.EV_DONE)[4].p.result, "failed")
	T.eq(#calls, 0)
	-- odd jobs
	T.eq(pcall(show.cardStep, R, nil, 501, nil, refs), true)
	T.eq(pcall(show.cardStep, R, "odd", 501, nil, refs), true)
end)

T.test("cardStep: boost_end: the boost's card only, once, no heading after it", function()
	local w = world()
	local R, calls = fakeReact(), {}
	local refs = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last") }
	refs.head:fill(); refs.last:fill()
	local m = { cards = { { id = "pollution" }, { id = "boost" }, { id = "storage" } } }
	local j = { seq = 8, steps = 0, attached = true, card = "boost_end" }
	for _ = 1, show.SETTLE_STEPS - 1 do show.cardStep(R, j, 501, m, refs) end
	T.eq(#R.joins, 0, "not before the layout settled")
	show.cardStep(R, j, 501, m, refs)
	T.eq(j.done, true)
	R.runJoins()
	T.eq(#calls, 1); T.eq(calls[1], "last")
	for _ = 1, 2 * show.SETTLE_STEPS do show.cardStep(R, j, 501, m, refs) end
	R.runJoins()
	T.eq(#calls, 1, "not back to the heading")
	T.eq(w.logsWith("[AgeOfMobility] industry_window: scrolled to the boost card's end of industry 501"), 1)
	local done = R.firedNamed(show.EV_DONE)
	T.eq(#done, 1); T.eq(done[1].p.seq, 8); T.eq(done[1].p.result, "scrolled")
	-- its scroll failing: logged and answered failed
	local bad = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last", true) }
	bad.last:fill()
	j = { seq = 9, steps = 0, attached = true, card = "boost_end" }
	for _ = 1, show.SETTLE_STEPS do show.cardStep(R, j, 501, m, bad) end
	T.eq(pcall(R.runJoins), true)
	T.eq(w.logsWith("industry_window: scroll failed: boost card's end of industry 501: "), 1)
	T.eq(R.firedNamed(show.EV_DONE)[2].p.result, "failed")
end)

T.test("cardStep: boost_end without the boost's card: answered no card, not scrolled", function()
	local w = world()
	local R, calls = fakeReact(), {}
	local refs = { head = nodeRef(calls, "head"), last = nodeRef(calls, "last") }
	local j = { seq = 10, steps = 0, card = "boost_end" }
	local ended = nil
	show.cardStep(R, j, 501, { cards = { { id = "pollution" }, { id = "storage" } } }, refs, function(x) ended = x end)
	T.eq(j.done, true)
	R.runJoins()
	T.eq(w.logsWith("[AgeOfMobility] industry_window: card not found: boost card's end of industry 501 (the industry shows no output boost card)"), 1)
	local done = R.firedNamed(show.EV_DONE)
	T.eq(#done, 1); T.eq(done[1].p.seq, 10); T.eq(done[1].p.result, "no card")
	T.eq(ended, j); T.eq(#calls, 0)
	-- not read yet: waits as upgrades does
	j = { seq = 11, steps = 0, card = "boost_end" }
	show.cardStep(R, j, 501, nil, refs)
	T.eq(j.done, nil)
end)

T.test("attach: only a running job, cards to show and both refs", function()
	local refs = { head = {}, last = {} }
	local m = { cards = { {} } }
	T.eq(show.attach({ seq = 1 }, m, refs), true)
	T.eq(show.attach({ seq = 1, done = true }, m, refs), false)
	T.eq(show.attach(nil, m, refs), false)
	T.eq(show.attach({ seq = 1 }, { cards = {} }, refs), false)
	T.eq(show.attach({ seq = 1 }, nil, refs), false)
	T.eq(show.attach({ seq = 1 }, m, nil), false)
	T.eq(show.attach({ seq = 1 }, m, { head = {} }), false)
end)

-- The card recipe (card.script.lua) with a react that has node refs,
-- steps and events, as base's: the refs go on the first heading and the
-- last card only while a job runs.
local function cardSetup(devOn)
	local w = world()
	devTests._reset()
	w.modParams = devOn and { dev_tests = 2 } or {}
	local B = T.mock.builtin()
	local recipes, handlers, steps, mounts = {}, {}, {}, {}
	local states, n = {}, 0
	local calls = {}
	local refCells, rn = {}, 0
	local R = fakeReact()
	R.RegisterPluginRecipe = function(_ep, name, fn) recipes[name] = fn; return name end
	-- a state's value handed back as a copy (base gives no promise of the
	-- same table): what the card changes in place must live in a ref
	local function copy(v)
		if type(v) ~= "table" then return v end
		local o = {}
		for k2, x in pairs(v) do o[k2] = x end
		return o
	end
	R.useState = function(v)
		n = n + 1
		local k = n
		if states[k] == nil then states[k] = { v = v } end
		return { old = function() return copy(states[k].v) end, set = function(_, x) states[k].v = x end }
	end
	R.useRef = function(v)
		rn = rn + 1
		if refCells[rn] == nil then
			local cell = v
			refCells[rn] = { get = function() return cell end, set = function(_, x) cell = x end }
		end
		return refCells[rn]
	end
	R.useNodeRef = function()
		rn = rn + 1
		if refCells[rn] == nil then
			local cell
			refCells[rn] = { get = function() return cell end, set = function(_, v) cell = v end }
		end
		return refCells[rn]
	end
	R.ref = function(r) return { is_react_ref_info = true, data = r } end
	R.onMount = function(fn) mounts[#mounts + 1] = fn end
	R.onEvent = function(name, fn) handlers[name] = fn end
	R.onStep = function(fn) steps[#steps + 1] = fn end
	-- base's widgets and recipes with a ref info first: the ref is set to
	-- a node that records its scrolls; which widget held it is kept
	local held = {}
	local function withRef(kind, make)
		return function(a, b)
			if type(a) == "table" and a.is_react_ref_info then
				local id = make(b)
				held[#held + 1] = { kind = kind, id = id, ref = a.data }
				a.data:set({ ensureVisible = function() calls[#calls + 1] = { kind = kind, id = id } end })
				return id
			end
			return make(a)
		end
	end
	local b = setmetatable({ type = B.b.type }, { __index = function(_, k) return withRef(k, B.b[k]) end })
	local contentCard = B.recipe("ContentCard")
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = b
	w.modules["/gui/main/content_card.tl"] = { ContentCard = withRef("ContentCard", function(p) return contentCard({ p = p }) end) }
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "ep" }
	local answer = { cards = {
		{ id = "pollution", title = "Pollution control", howLink = "How", how = {}, parts = { { { t = "text", text = "x" } } } },
		{ id = "boost", title = "Output boost", howLink = "How", how = {}, parts = { { { t = "text", text = "g" } } } },
		{ id = "storage", title = "Storage", howLink = "How", how = {}, parts = { { { t = "text", text = "s" } } } },
	} }
	api.gui = { fireGuiScriptEvent = function(_id, name, _p)
		if name == view.EV_READ then return answer end
		return nil
	end }
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_upgrades/card.script.lua", "t", env))()
	local render0 = recipes[env.data().UpgradesCard]
	local S = { w = w, R = R, calls = calls, held = held, handlers = handlers, B = B }
	S.render = function()
		n, rn, steps, mounts, handlers = 0, 0, {}, {}, {}
		S.handlers = handlers
		local node = render0({ entityId = 501, gameCtx = {} })
		S.mounts, S.steps = mounts, steps
		return B.tree(node)
	end
	S.step = function(k)
		for _ = 1, k or 1 do
			for _, fn in ipairs(S.steps) do fn() end
		end
	end
	return S
end

T.test("card: no job, no refs: the render as before (release play)", function()
	local S = cardSetup(true)
	S.render()
	S.mounts[1]()
	local tree = S.render()
	T.eq(#tree.children, 3)
	T.eq(#S.held, 0, "no ref on any widget")
	T.eq(#S.steps, 0, "no step registered without a job")
	S.step(10)
	T.eq(#S.R.joins, 0, "the steps do nothing")
end)

T.test("card: an ask for this industry: refs on the first heading and the last card, scrolled, answered", function()
	local S = cardSetup(true)
	S.render()
	S.mounts[1]()
	S.render()
	-- another industry's ask, and an ask for the top: not this card's
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 1, industry = 511, card = "upgrades" })
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 1, industry = 501, card = "top" })
	S.render()
	T.eq(#S.held, 0)
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 3, industry = 501, card = "upgrades" })
	local tree = S.render()
	T.eq(#S.held, 2)
	T.eq(#S.steps, 1, "a step while the job runs")
	T.eq(S.held[1].kind, "Component"); T.eq(S.held[2].kind, "ContentCard")
	-- the heading of the first card, the ContentCard of the last
	T.eq(tree.children[1].children[1].meta.class, "aom-card-heading")
	T.eq(S.B.tree(S.held[1].id).meta.class, "aom-card-heading")
	T.eq(S.B.tree(S.held[1].id).layout.children[1].text, "Pollution control")
	T.eq(S.B.tree(S.held[2].id).p.meta.localKey, "hummer_aom_upgrades_storage")
	-- the steps: the last card, then the heading, from joins
	S.step(show.SETTLE_STEPS); S.R.runJoins()
	S.step(show.SETTLE_STEPS); S.R.runJoins()
	T.eq(#S.calls, 2)
	T.eq(S.calls[1].kind, "ContentCard"); T.eq(S.calls[2].kind, "Component")
	T.eq(S.w.logsWith("[AgeOfMobility] industry_window: scrolled to the upgrades of industry 501 (3 cards)"), 1)
	local done = S.R.firedNamed(show.EV_DONE)
	T.eq(#done, 1); T.eq(done[1].p.seq, 3); T.eq(done[1].p.industry, 501)
	-- the same ask again (the next TICK before the answer got through): once
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 3, industry = 501, card = "upgrades" })
	S.render()
	S.step(10); S.R.runJoins()
	T.eq(#S.calls, 2, "not scrolled twice")
	-- after the job, no refs any more
	local before = #S.held
	S.render()
	T.eq(#S.held, before)
	T.eq(#S.steps, 0, "the step dropped after the job")
end)

T.test("card: a boost_end ask: one ref, on the boost's card, scrolled once, answered", function()
	local S = cardSetup(true)
	S.render()
	S.mounts[1]()
	S.render()
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 4, industry = 501, card = "boost_end" })
	S.render()
	T.eq(#S.held, 1, "no ref on the heading")
	T.eq(S.held[1].kind, "ContentCard")
	T.eq(S.B.tree(S.held[1].id).p.meta.localKey, "hummer_aom_upgrades_boost")
	S.step(2 * show.SETTLE_STEPS); S.R.runJoins()
	T.eq(#S.calls, 1); T.eq(S.calls[1].kind, "ContentCard")
	T.eq(S.w.logsWith("[AgeOfMobility] industry_window: scrolled to the boost card's end of industry 501"), 1)
	local done = S.R.firedNamed(show.EV_DONE)
	T.eq(#done, 1); T.eq(done[1].p.seq, 4); T.eq(done[1].p.result, "scrolled")
	local before = #S.held
	S.render()
	T.eq(#S.held, before, "no refs after the job")
end)

T.test("card: dev_tests off: an ask is refused with the switch's line, no refs, no scroll", function()
	local S = cardSetup(false)
	S.render()
	S.mounts[1]()
	S.render()
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 1, industry = 501, card = "upgrades" })
	S.render()
	S.step(10); S.R.runJoins()
	T.eq(#S.held, 0); T.eq(#S.calls, 0)
	T.eq(S.w.logsWith("[AgeOfMobility] dev_tests: industry_window.scroll ignored"), 1)
end)

T.test("card: the window opened by the ask before the card had read: scrolled once the cards are there", function()
	local S = cardSetup(true)
	S.render()
	S.handlers[show.EV_SCROLL](show.EV_SCROLL, { seq = 5, industry = 501, card = "upgrades" })
	S.render()
	S.step(5)
	T.eq(#S.R.joins, 0, "nothing to scroll to yet")
	S.mounts[1]()
	S.render()
	T.eq(#S.held, 2)
	S.step(2 * show.SETTLE_STEPS); S.R.runJoins()
	T.eq(#S.calls, 2)
end)
