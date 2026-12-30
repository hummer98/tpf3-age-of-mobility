-- The big events (feature expo) with as many workers as the game has: the
-- visitors each of them hears of, and the hall that is open,
-- whatever its nearest town, however often it has to be built anew.
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local world = require(ROOT .. "world.lua")
local H = assert(loadfile(T.root .. "/tests/features/expo_world.lua"))(T)
local at, prepared, opened, isOpen, WALK, LINES = H.at, H.prepared, H.opened, H.isOpen, H.WALK, H.LINES
local WORKERS = 16

-- how many come to the hall, two events for each worker that hears of them;
-- returns how many there were
local function everyWorker(S, hall)
	for _ = 1, 2 * #S.ears do S.arrive({ { hall + 1, LINES }, { 77, WALK } }) end
	return 2 * #S.ears
end

-- the test for each way the engine may share out its calls (expo_world.lua)
local function each(name, fn)
	for _, ears in ipairs({ 1, 3, "mixed" }) do
		T.test(name .. (ears == "mixed" and " [updates and events mixed]" or " [events apart, " .. ears .. "]"), function()
			H.ears = ears
			local ok, err = xpcall(fn, debug.traceback)
			H.ears = 1
			if not ok then error(err, 0) end
		end)
	end
end

------------------------------------------------------------------------
-- 1, 8: which hall
------------------------------------------------------------------------

T.test("1: the open hall is the event's whatever town is nearest to it now; it is shut at the closing all the same", function()
	for _, k in ipairs(kinds.LIST) do
		local w = H.world(k.tuning.offerFrom, 1, nil, true)
		local S = H.session(w)
		T.eq(S.event("expo.offer", { kind = k.id, town = 4 }), true)
		S.event("expo.choose", { kind = k.id, how = "accept" })
		local hall = w.build(4, 4, nil, nil, k.con)
		S.event("expo.opens_in", { kind = k.id, months = 1 })
		S.months(1)
		T.eq(w.rec(k.id).phase, "open")
		w.components[hall].CONSTRUCTION.transf = H.transf(5000, 0)
		S.months(1)
		S.update(200)
		T.eq(w.rec(k.id).phase, "open", k.id); T.eq(isOpen(w, hall), true)
		S.months(k.tuning.openMonths)
		S.update(100)
		T.eq(w.rec(k.id).phase, "closed"); T.eq(w.rec(k.id).how, "time"); T.eq(w.rec(k.id).done, true)
		T.eq(w.components[hall].CONSTRUCTION.params.expo_open, 2, "built for after it")
	end
end)

T.test("1: a building that cannot be read is not a missing one, before the opening and while it is open", function()
	local w, S = prepared()
	local hall = w.build(4, 4)
	local show = w.hide(hall)
	S.to(1965, 3)
	S.update(60)
	T.eq(w.rec().phase, "prep")
	T.eq(world.halls(kinds.byId.expo), nil); T.eq(world.hallOf(kinds.byId.expo, 4), nil)
	show()
	S.update(100)
	T.eq(w.rec().phase, "open")
	show = w.hide(hall)
	S.update(200)
	T.eq(w.rec().phase, "open")
	show()
	S.update(200)
	T.eq(w.rec().phase, "open"); T.eq(isOpen(w, hall), true)
	T.eq(w.thrown, nil, "no error leaves the engine's callback")
end)

T.test("8: of two halls near the town the complete one counts", function()
	local w, S = prepared()
	w.build(4, 2)
	local hall = w.build(4, 4)
	S.to(1965, 3)
	T.eq(w.rec().phase, "open"); T.eq(w.rec().con, hall); T.eq(isOpen(w, hall), true)
end)

------------------------------------------------------------------------
-- 2, 3, 5: the visitors
------------------------------------------------------------------------

each("2: each arrival at the hall is one write, and none is lost; at the closing all are paid for", function()
	local w, S, hall = opened(WORKERS)
	local sets, n = w.state.sets, 0
	-- (one a step, as measured of a large map: 40 s)
	for _ = 1, 200 do
		n = n + 1
		S.arrive({ { hall + 1, LINES }, { 77, WALK } })
		S.update(1)
	end
	T.eq(w.state.sets - sets, n)
	S.to(1966, 3)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().visitors, n); T.eq(w.rec().xp, n * 10); T.eq(w.xp[4], 4000 + n * 10)
end)

each("2: the first look after the end closes it, with everybody who came by then; who comes after it is not counted", function()
	local papers = require(ROOT .. "papers.lua")
	for _, how in ipairs({ "time", "removed", "test", "nobody" }) do
		local w, S, hall = opened(WORKERS)
		if how ~= "removed" and how ~= "test" then
			S.to(1966, 2)
			w.gameTime = (math.floor(w.gameTime / H.MONTH) + 1) * H.MONTH - 5000
		end
		local n = how == "nobody" and 0 or everyWorker(S, hall)
		if how == "removed" then
			w.remove(hall)
			S.update(1)
		elseif how == "test" then
			S.event("expo.closes_in", { months = 0 })
			-- too late, before anybody has looked at the save again
			everyWorker(S, hall)
			for _ = 1, 300 do if w.rec().phase == "open" then S.update() end end
		else
			w.gameTime = w.gameTime + 5000
			if how == "time" then everyWorker(S, hall) end
			S.update(1)
		end
		T.eq(w.rec().phase, "closed", how); T.eq(papers.due(w.state:get().f.expo), "expo_closed")
		T.eq(w.rec().visitors, n, how); T.eq(w.rec().paid, n); T.eq(w.rec().xp, n * 10); T.eq(w.xp[4], 4000 + n * 10)
		T.eq(w.rec().how, how == "removed" and "removed" or "time")
		if how ~= "removed" then
			T.eq(isOpen(w, hall), false)
			everyWorker(S, hall)
		end
		S.months(2)
		T.eq(w.rec().visitors, n, how .. ", later")
	end
end)

T.test("2: a save of the first builds, over but waiting for its closing, or with some counted too late: closed at the first look", function()
	for _, gone in ipairs({ false, true }) do
		local w, S, hall = opened()
		S.months(3)
		S.arrive({ { hall + 1, LINES } })
		local rec, month = w.state.data.f.expo.kinds.expo, w.first + math.floor(w.gameTime / H.MONTH)
		rec.ending, rec.late = { at = w.gameTime, how = gone and "removed" or "time", month = month, day = { y = 1965, m = 6, d = 1 } }, 3
		if gone then w.remove(hall) end
		S = H.session(w)
		T.eq(w.rec().phase, "closed"); T.eq(w.rec().how, gone and "removed" or "time"); T.eq(w.rec().closed, month)
		T.eq(w.rec().visitors, 1); T.eq(w.rec().paid, 1); T.eq(w.xp[4], 4010); T.eq(w.rec().ending, nil); T.eq(w.rec().late, nil)
		S.arrive({ { hall + 1, LINES } })
		T.eq(w.rec().visitors, 1)
		T.eq(w.logsWith("failed"), 0)
	end
	-- not closed yet: nobody is added; one damaged goes on as if without it
	for _, ending in ipairs({ { month = 0 }, { month = "x" }, 7 }) do
		local w, S, hall = opened()
		w.state.data.f.expo.kinds.expo.ending = ending
		S.arrive({ { hall + 1, LINES } })
		T.eq(w.rec().visitors, type(ending) == "table" and ending.month == 0 and 0 or 1)
	end
end)

T.test("2: with the test tools each saving of visitors is a line in the log, whose sum is what the save has; without them none", function()
	for _, tools in ipairs({ true, false }) do
		local w, _, hall = opened()
		if not tools then w.modParams = { dev_tests = 1 } end
		local A = H.states(w, 3)
		A.arrive(1, { { hall + 1, LINES }, { hall + 1, WALK } })
		A.arrive(2, { { 77, LINES } })
		A.arrive(3, { { hall + 1, LINES } })
		T.eq(w.rec().visitors, 3)
		T.eq(w.logsWith("expo: 2 visitors added, 2 in the save"), tools and 1 or 0); T.eq(w.logsWith("expo: 1 visitors added, 3 in the save"), tools and 1 or 0)
		T.eq(w.logsWith("visitors added"), tools and 2 or 0)
	end
end)

T.test("8: called off, the halls are soon not gone through any more at each arrival; an opening is still seen at once", function()
	local function month(level)
		local w, S = prepared()
		w.modParams = { dev_tests = 1 }
		local hall = w.build(4, level)
		S.to(1965, 2)
		local A, listed = H.states(w, 1), 0
		local each = api.engine.system.streetConnectorSystem.forEachConstructionWithMetadata
		w.gameTime = (math.floor(w.gameTime / H.MONTH) + 1) * H.MONTH
		-- (heard of before the update that decides)
		A.arrive(1, { { 77, WALK } })
		S.update(1)
		api.engine.system.streetConnectorSystem.forEachConstructionWithMetadata = function(...) listed = listed + 1 return each(...) end
		return w, A, hall, function() return listed end
	end
	local w, A, _, listed = month(2)
	T.eq(w.rec().phase, "cancelled")
	for _ = 1, 300 do
		A.arrive(1, { { 77, WALK } })
		w.gameTime = w.gameTime + 100
	end
	T.truthy(listed() <= 11, listed())
	local hall
	w, A, hall = month(4)
	T.eq(w.rec().phase, "open")
	A.arrive(1, { { hall + 1, LINES } })
	T.eq(w.rec().visitors, 1)
end)

each("5: opened by the test event within the month: not one is missed", function()
	for _, k in ipairs(kinds.LIST) do
		local w = H.world(k.tuning.offerFrom, 1, nil, true)
		local S = H.session(w, nil, WORKERS)
		S.update(WORKERS)
		-- (each has heard of an arrival before, and knows of no event)
		for _ = 1, #S.ears do S.stray() end
		S.event("expo.offer", { kind = k.id, town = 4 })
		S.event("expo.choose", { kind = k.id, how = "accept" })
		local hall = w.build(4, 4, nil, nil, k.con)
		S.event("expo.opens_in", { kind = k.id, months = 0 })
		local month, from = math.floor(w.gameTime / H.MONTH), w.gameTime
		for _ = 1, 400 do if w.rec(k.id).phase ~= "open" then S.update() end end
		T.eq(w.rec(k.id).phase, "open"); T.truthy(w.gameTime - from <= 30000, w.gameTime - from)
		local n = everyWorker(S, hall) + everyWorker(S, hall)
		T.eq(math.floor(w.gameTime / H.MONTH), month, "within the month")
		T.eq(w.rec(k.id).visitors, n, k.id)
	end
end)

each("1: opened with the turn of the month: not one is missed, without the test events too", function()
	local w, S = prepared(WORKERS)
	w.modParams = { dev_tests = 1 }
	local hall = w.build(4, 4)
	S.to(1965, 2)
	for _ = 1, #S.ears do S.stray() end
	w.gameTime = (math.floor(w.gameTime / H.MONTH) + 1) * H.MONTH
	-- one before the opening's update, then it is open
	for _ = 1, #S.ears do S.stray() end
	S.update(1)
	T.eq(w.rec().phase, "open")
	local n = everyWorker(S, hall)
	T.eq(w.rec().visitors, n)
end)

each("1: accepted where the others do not see it, without the test events: known to all by the opening", function()
	local w = H.world(1960, 3)
	w.modParams = { dev_tests = 1 }
	local S = H.session(w, { 1, 2 }, WORKERS)
	T.eq(w.rec().phase, "offer")
	for _ = 1, #S.ears do S.stray() end
	T.eq(S.event("expo.choose", { kind = "expo", how = "accept" }), true)
	local hall = w.build(4, 4)
	S.to(1965, 2)
	for _ = 1, #S.ears do S.stray() end
	S.to(1965, 3)
	local n = everyWorker(S, hall)
	T.eq(w.rec().phase, "open"); T.eq(w.rec().visitors, n)
end)

T.test("2: only people's arrivals are looked at, and of one who goes elsewhere only where", function()
	local w, S, hall = opened()
	local reads = 0
	local get = api.engine.getComponent
	api.engine.getComponent = function(e, t) reads = reads + 1 return get(e, t) end
	S.arrive({ { hall + 1, LINES } }, "SimCargoSystem")
	T.eq(reads, 0)
	local asked = {}
	w.add(9001, "SIM_PERSON", setmetatable({}, { __index = function(_, key) asked[#asked + 1] = key return key == "targetOrAtEntity" and 77 or nil end }))
	S.event("OnToArriveAtDestination", { entities = T.mock.userdata({ 9001 }) }, "SimPersonSystem")
	T.eq(table.concat(asked, ","), "targetOrAtEntity")
end)

T.test("3, X13: the cost: events, people, the most at once, the time each, the writes and theirs", function()
	local w, S, hall = opened(1)
	local us, perf = 0, require "hummer_age_of_mobility::/core/perf.lua"
	perf._setClock(function() us = us + 100 return us end)
	local set = w.state.set
	w.state.set = function(...) us = us + 7000 return set(...) end
	S.arrive({ { hall + 1, LINES } })
	local was = w.rec().cost
	for _ = 1, 3 do S.arrive({ { 77, LINES }, { 78, LINES } }) end
	S.arrive({ { hall + 1, LINES } })
	local c = w.rec().cost
	T.eq(c.events - was.events, 4); T.eq(c.people - was.people, 7); T.eq(c.found - was.found, 1); T.eq(c.maxPeople, 2)
	T.eq(c.writes - was.writes, 1, "the one before: a writing's own time is only known at the next call"); T.truthy(c.writeUs - was.writeUs >= 7000)
	T.truthy(c.us >= c.writeUs); T.truthy(c.maxUs >= 7000)
	w.components["hummer_age_of_mobility::/age_of_mobility.gs"] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, key) if key == "state" then return w.state:get() end end }) }
	local e = require(ROOT .. "readout.lua").readout().expo
	local r, a = e.cost, e.arrivals
	T.eq(r.events, c.events); T.eq(r.writes, c.writes); T.near(r.peoplePerEvent, c.people / c.events); T.eq(r.maxPeople, 2)
	T.near(r.usPerPerson, (c.us - c.writeUs) / c.people); T.near(r.writeMs, c.writeUs / 1000); T.near(r.totalMs, c.us / 1000); T.near(r.maxMs, c.maxUs / 1000)
	T.eq(a.written, true); T.eq(a.secondsAgo, 0); T.eq(a.events, c.events); T.eq(a.found, 2); T.eq(a.visitors, 2)
	w.rec().cost = nil
	w.state.data.f.expo.kinds.expo.cost = nil
	T.eq(require(ROOT .. "readout.lua").readout().expo.arrivals.written, false)
	perf._setClock(nil)
end)

T.test("3: a save that cannot be read: nothing is decided, sent or written", function()
	local w, S = prepared()
	w.build(4, 4)
	local get, sets, asked = w.state.get, w.state.sets, #S.asked
	w.state.get = function() error("unreadable") end
	w.gameTime = 60 * H.MONTH
	S.update(100)
	T.eq(w.state.sets, sets); T.eq(#w.commands, 0)
	T.eq(#S.asked, asked, "nothing drawn for a new record")
	w.state.get = get
	T.eq(w.rec().phase, "prep")
	S.update(60)
	T.eq(w.rec().phase, "open")
end)

------------------------------------------------------------------------
-- 4, 6: the hall that does not follow, and the test event over an event
------------------------------------------------------------------------

T.test("4: a building anew that never comes about: ever more seldom, two lines in the log; the closing sends at once", function()
	local w, S = prepared(WORKERS)
	local hall = w.build(4, 4)
	w.hold = true
	S.to(1965, 3)
	T.eq(#w.sentOf("build"), 1, "3.2 s")
	S.update(3000)
	local n = #w.sentOf("build")
	T.truthy(n >= 4 and n <= 9, n .. " in ten minutes")
	T.eq(w.logsWith("is built anew"), 1); T.eq(w.logsWith("has not come about"), 1)
	S.event("expo.closes_in", { months = 0 })
	S.update(400)
	T.truthy(#w.sentOf("build") > n)
	T.eq(w.logsWith("for after it"), 1)
	w.letGo()
	S.update(3000)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().done, true); T.eq(w.components[hall].CONSTRUCTION.params.expo_open, 2)
end)

T.test("6: no new offer while one is being prepared, open or not yet wound up", function()
	local w, S = prepared()
	local function refused(why)
		local rec = T.mock.deepcopy(w.rec())
		T.eq(S.event("expo.offer", { town = 3 }), nil, why); T.eq(w.rec().phase, rec.phase); T.eq(w.rec().town, 4)
	end
	refused("prep")
	local hall = w.build(4, 4)
	S.to(1965, 3)
	refused("open")
	S.event("expo.closes_in", { months = 0 })
	w.hold = true
	S.update(30)
	T.eq(w.rec().phase, "closed")
	refused("being wound up")
	w.letGo()
	T.eq(w.logsWith("expo.offer: not done, "), 3)
	S.update(100)
	T.eq(S.event("expo.offer", { town = 3 }), true); T.eq(w.rec().phase, "offer"); T.eq(isOpen(w, hall), false)
	T.eq(S.event("expo.offer", { town = 5 }), true, "nothing is built for an offer"); T.eq(w.rec().town, 5)
	T.eq(at(1960, 3), w.first)
end)

------------------------------------------------------------------------
-- the hall after a calling off, and where its entrance is
------------------------------------------------------------------------

T.test("7: called off, the hall lets one in, also completed later: neither ten thousand nor what comes after an event", function()
	local site = require(ROOT .. "site/site.lua")
	for _, k in ipairs(kinds.LIST) do
		local w = H.world(k.tuning.offerFrom, 1, nil, true)
		local S = H.session(w)
		S.event("expo.offer", { kind = k.id, town = 4 })
		S.event("expo.choose", { kind = k.id, how = "accept" })
		local hall = w.build(4, 2, nil, nil, k.con)
		S.event("expo.opens_in", { kind = k.id, months = 1 })
		S.months(1)
		T.eq(w.rec(k.id).phase, "cancelled", k.id)
		local wants = require(ROOT .. "logic.lua").wants(w.rec(k.id))
		T.eq(wants.open, false); T.eq(wants.after, false)
		for _, level in ipairs({ 2, 4 }) do
			local con = w.components[hall].CONSTRUCTION
			con.persistentMetadata.constructionConfig.level = level
			S.months(2)
			S.update(100)
			T.eq(site.places(k, w.components[hall].CONSTRUCTION.params, level).capacity, 1, k.id .. " " .. level)
		end
		T.eq(#w.sentOf("build"), 0)
	end
end)

T.test("7: a stop is looked for at each building's own entrance", function()
	-- (the y of vanilla's entrances: opera house, arena)
	for id, y in pairs({ expo = -65, games = -80 }) do
		local k = kinds.byId[id]
		local w = H.world(k.tuning.offerFrom, 1, nil, true)
		local hall = w.build(3, 4, nil, nil, k.con)
		w.add(601, "STATION", { terminals = T.mock.userdata({ { passengersUnload = true } }) })
		local function stopAt(dy) w.components[601].BOUNDING_VOLUME = { bbox = { min = { x = 3098, y = dy }, max = { x = 3102, y = dy } } } return world.stopNear(k, hall) end
		T.eq(stopAt(y - 59), true, id); T.eq(stopAt(y + 59), true, id)
		T.eq(stopAt(y - 61), false, id); T.eq(stopAt(y + 61), false, id)
	end
end)
