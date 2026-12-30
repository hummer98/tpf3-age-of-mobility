-- The world expo: when the offer comes and to which town, its answer, the
-- opening, the visitors, the closing, the calling off, and that a save
-- made at any of these goes on. What the engine makes of the hall and who
-- comes is for the game to show (docs/expo_ingame.md).
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local logic = require(ROOT .. "logic.lua")
local site = require(ROOT .. "site/site.lua")
local reads = require(ROOT .. "world.lua")
local realDraw = reads.draw
local EXPO = kinds.byId.expo
local H = assert(loadfile(T.root .. "/tests/features/expo_world.lua"))(T)
local MONTH, at, transf, levelAt = H.MONTH, H.at, H.transf, H.levelAt
local world, session, prepared, opened, isOpen = H.world, H.session, H.prepared, H.opened, H.isOpen
local WALK, DRIVE, LINES = H.WALK, H.DRIVE, H.LINES

------------------------------------------------------------------------
-- X1: when and where
------------------------------------------------------------------------

T.test("X1: the month is drawn from what is left of 1960 to 1966, at both ends", function()
	local function start(y, m, d)
		local n
		local rec = logic.start(EXPO, at(y, m), function(k) n = k return d == "last" and k or 1 end)
		return rec, n
	end
	for _, x in ipairs({
		{ 1900, 1, at(1960, 1), at(1966, 12), 84 }, { 1959, 12, at(1960, 1), at(1966, 12), 84 }, { 1960, 1, at(1960, 1), at(1966, 12), 84 },
		{ 1963, 6, at(1963, 6), at(1966, 12), 43 }, { 1966, 12, at(1966, 12), at(1966, 12), 1 },
	}) do
		local rec, n = start(x[1], x[2])
		T.eq(rec.phase, "wait"); T.eq(rec.offerAt, x[3]); T.eq(n, x[5])
		T.eq(start(x[1], x[2], "last").offerAt, x[4])
	end
	T.eq(start(1967, 1).phase, "none"); T.eq(start(2000, 5).phase, "none")
end)

T.test("X1: the towns from the third to the seventh by residents, ranked before any is left out", function()
	local function towns(n) local out = {} for i = 1, n do out[i] = { id = i, residents = 1000 - i, develops = true, recorded = true } end return out end
	local function got(list) return table.concat(logic.candidates(EXPO, list), ",") end
	T.eq(got({}), ""); T.eq(got(towns(1)), ""); T.eq(got(towns(2)), "")
	T.eq(got(towns(3)), "3"); T.eq(got(towns(5)), "3,4,5"); T.eq(got(towns(7)), "3,4,5,6,7"); T.eq(got(towns(12)), "3,4,5,6,7")
	local list = towns(9)
	list[1].develops, list[4].develops, list[5].recorded = false, false, false
	T.eq(got(list), "3,6,7", "the first keeps its rank, nobody moves up")
	-- the same number of residents: the lower id first, whatever the order
	local same = {}
	for i = 9, 1, -1 do same[#same + 1] = { id = i, residents = 5, develops = true, recorded = true } end
	T.eq(got(same), "3,4,5,6,7")
end)

T.test("X1: the offer comes in the month drawn, to the town drawn, by the town window's residents, once", function()
	-- (by all the places together the order would be another: world())
	local w = world(1959, 11, { 300, 900, 100, 800, 700, 200, 400, 600, 500 })
	local S = session(w, { 5, 5 })
	T.eq(w.rec().phase, "wait"); T.eq(w.rec().offerAt, at(1960, 5))
	S.to(1960, 4)
	T.eq(w.rec().phase, "wait")
	S.to(1960, 5)
	local rec = w.rec()
	-- 900 800 [700 600 500 400 300]
	T.eq(rec.phase, "offer"); T.eq(rec.town, 1); T.eq(rec.townName, "e1")
	T.eq(rec.offered, at(1960, 5)); T.eq(rec.opensAt, at(1965, 5))
	T.eq(table.concat(S.asked, ","), "84,5")
	S.event("expo.choose", { how = "decline" })
	S.to(1972, 1)
	T.eq(w.rec().phase, "declined"); T.eq(#S.asked, 2); T.eq(#w.commands, 0)
end)

T.test("X1: none with two towns or none, nor begun in 1967; no more looked for once the years are over", function()
	for _, towns in ipairs({ {}, { 5 }, { 5, 6 } }) do
		local w = world(1966, 11, towns)
		local S = session(w)
		T.eq(w.rec().phase, "wait")
		S.to(1967, 1)
		T.eq(w.rec().phase, "none")
		S.months(3)
		T.eq(w.rec().phase, "none")
	end
	local w = world(1967, 1)
	session(w)
	T.eq(w.rec().phase, "none")
end)

T.test("X1: a month without a town to ask, or one that cannot be read, is asked again the next, to December 1966", function()
	local w = world(1966, 9, { 5, 4, 3 })
	w.components[3].TOWN.developmentActive = false
	local S = session(w)
	S.update(20)
	T.eq(w.rec().phase, "wait")
	w.components[3].TOWN.developmentActive = true
	w.xp[3] = nil
	S.months(1)
	T.eq(w.rec().phase, "wait", "no record of its growth")
	w.xp[3], w.sizes[2] = 0, nil
	S.update(2 * 8)
	T.eq(w.rec().phase, "wait", "once a month")
	S.months(1)
	T.eq(w.rec().phase, "wait", "a town's size not read: the ranks are not known")
	w.sizes[2] = T.mock.userdata({ 4 })
	S.months(1)
	T.eq(w.rec().phase, "offer"); T.eq(w.rec().town, 3); T.eq(w.rec().offered, at(1966, 12))
end)

T.test("X1: nothing is decided while the date cannot be read", function()
	local w = world(1960, 1)
	w.noDate = true
	local S = session(w)
	S.update(5)
	T.eq(w.rec(), nil)
	w.noDate = nil
	S.update()
	T.eq(w.rec().phase, "offer")
end)

T.test("the draw itself: whole, from 1 to n", function()
	local seen = {}
	for _ = 1, 400 do
		local d = realDraw(3)
		T.truthy(d == 1 or d == 2 or d == 3, d)
		seen[d] = true
	end
	T.truthy(seen[1] and seen[2] and seen[3]); T.eq(realDraw(1), 1)
end)

------------------------------------------------------------------------
-- X2: the answer
------------------------------------------------------------------------

T.test("X2: turned down is the end; no answer is one after twelve months, in silence", function()
	local w = world(1960, 1)
	local S = session(w)
	T.eq(S.event("expo.choose", { how = "decline" }), true)
	T.eq(w.rec().phase, "declined"); T.eq(w.rec().how, "player")
	T.eq(S.event("expo.choose", { how = "accept" }), nil, "too late")
	S.months(80)
	T.eq(w.rec().phase, "declined")
	w = world(1960, 1)
	S = session(w)
	S.months(11)
	T.eq(w.rec().phase, "offer")
	S.months(1)
	T.eq(w.rec().phase, "declined"); T.eq(w.rec().how, "silence"); T.eq(#w.commands, 0)
	T.eq(S.event("expo.choose", { how = "accept" }), nil)
end)

T.test("X2: accepted in the last month it opens in the same month as ever; other presses do nothing", function()
	local w = world(1960, 1)
	local S = session(w)
	T.eq(S.event("expo.choose", { how = "x" }), nil); T.eq(S.event("expo.choose"), nil); T.eq(S.event("expo.choose", { how = "accept", kind = "games" }), nil)
	S.months(11)
	T.eq(w.rec().phase, "offer")
	T.eq(S.event("expo.choose", { how = "accept" }), true)
	T.eq(w.rec().phase, "prep"); T.eq(w.rec().opensAt, at(1965, 1))
	T.eq(S.event("expo.choose", { how = "decline" }), nil)
	T.eq(w.rec().phase, "prep")
end)

------------------------------------------------------------------------
-- X5: the materials never decide how long it takes
------------------------------------------------------------------------

T.test("X5: the site uses up its materials well within the five years, at every difficulty and calendar speed", function()
	T.near(logic.buildYears(EXPO, 1, 1), 0.1)
	T.eq(logic.buildYears(EXPO, 0, 1), 0)
	for _, factor in ipairs({ 0, 0.5, 1, 2, 4 }) do
		for _, speed in ipairs({ 1, 2, 4 }) do
			for _, productivity in ipairs({ 0.5, 1 }) do
				-- the calendar's years of the game's clock, accepted a year late
				local left = (EXPO.tuning.prepareMonths - EXPO.tuning.answerMonths) / 12 / speed
				local need = logic.buildYears(EXPO, factor, productivity)
				T.truthy(need < left, factor .. " " .. speed .. " " .. productivity .. ": " .. need .. " of " .. left)
			end
		end
	end
	T.near(logic.buildYears(EXPO, 4, 0.5), 0.8)
end)

------------------------------------------------------------------------
-- X6, X7, X15: open, the visitors, closed
------------------------------------------------------------------------

T.test("X6: opened in its month when the hall is complete, shut twelve months later", function()
	local w, S = prepared()
	local hall = w.build(4, 4, { seed = 7, level = 4 })
	S.to(1965, 2)
	T.eq(w.rec().phase, "prep"); T.eq(isOpen(w, hall), false); T.eq(#w.commands, 0)
	S.to(1965, 3)
	T.eq(w.rec().phase, "open"); T.eq(w.rec().closesAt, at(1966, 3)); T.eq(isOpen(w, hall), true)
	local p = w.components[hall].CONSTRUCTION.params
	T.eq(p.seed, 7); T.eq(p.level, 4); T.eq(p.expo_cars, nil)
	S.update(300)
	T.eq(#w.sentOf("build"), 1, "once"); T.eq(w.rec().sentAt, nil)
	S.to(1966, 2)
	T.eq(w.rec().phase, "open"); T.eq(isOpen(w, hall), true)
	S.to(1966, 3)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().how, "time"); T.eq(isOpen(w, hall), false)
	T.eq(w.components[hall].CONSTRUCTION.params.level, 4)
	S.months(30)
	T.eq(#w.sentOf("build"), 2); T.eq(w.rec().done, true); T.eq(w.rec().phase, "closed")
end)

T.test("X6: a building anew that does not come about is sent again, not at every look", function()
	local w, S = prepared()
	local hall = w.build(4, 4)
	w.hold = true
	S.to(1965, 3)
	T.eq(#w.sentOf("build"), 1)
	S.update(20)
	T.eq(#w.sentOf("build"), 1, "four seconds")
	S.update(200)
	local n = #w.sentOf("build")
	T.truthy(n >= 4 and n <= 9, n .. " in 44 s")
	T.eq(isOpen(w, hall), false)
	w.letGo()
	S.update(60)
	T.eq(isOpen(w, hall), true); T.eq(#w.sentOf("build"), n)
end)

T.test("X7: only those who come to the hall while it is open count, and each is 10 experience, to the one", function()
	local w, S = prepared()
	local hall = w.build(4, 4)
	S.arrive({ { hall + 1, LINES } })
	S.to(1965, 3)
	T.eq(w.rec().visitors, 0, "before the opening")
	local xp = w.xp[4]
	S.arrive({ { hall + 1, LINES }, { 77, LINES }, { hall + 1, WALK }, { hall, LINES }, { -1, WALK } })
	S.arrive({ { hall + 1, LINES } })
	S.arrive({ { 77, DRIVE } })
	S.arrive({ { hall + 1, LINES } }, "SimCargoSystem")
	S.arrive({})
	local rec = w.rec()
	T.eq(rec.visitors, 3); T.eq(rec.modes.LINES, 2); T.eq(rec.modes.WALK, 1); T.eq(rec.modes.DRIVE, nil)
	T.eq(w.xp[4], xp, "not before the month is over")
	S.months(1)
	T.eq(w.xp[4], xp + 30); T.eq(w.rec().xp, 30)
	S.update(50)
	S.months(1)
	T.eq(#w.sentOf("_debugAddExperience"), 1, "nobody new")
	for _ = 1, 5 do S.arrive({ { hall + 1, DRIVE }, { hall + 1, 9 } }) end
	S.to(1966, 3)
	rec = w.rec()
	T.eq(rec.phase, "closed"); T.eq(rec.visitors, 13); T.eq(rec.xp, 130); T.eq(w.xp[4], xp + 130)
	T.eq(rec.modes.DRIVE, 5); T.eq(rec.modes["?"], 5)
	S.arrive({ { hall + 1, LINES } })
	S.months(2)
	T.eq(w.rec().visitors, 13, "after the closing"); T.eq(w.xp[4], xp + 130)
	for id = 1, 9 do if id ~= 4 then T.eq(w.xp[id], 4000, "town " .. id) end end
end)

T.test("X7: arrivals elsewhere write nothing, and before the opening are not even looked at", function()
	local w, S = prepared()
	S.months(1)
	local looked = 0
	local get = api.engine.getComponent
	api.engine.getComponent = function(e, t) if t == "SIM_PERSON" then looked = looked + 1 end return get(e, t) end
	for _ = 1, 30 do S.arrive({ { 77, LINES } }) end
	T.eq(looked, 0)
	w.build(4, 4)
	S.to(1965, 3)
	S.update(20)
	looked = 0
	local sets = w.state.sets
	for _ = 1, 30 do S.arrive({ { 77, LINES } }) end
	T.eq(looked, 30); T.eq(w.state.sets, sets)
end)

-- The game was seen to give the arrivals of one load to 21 Lua states, in no
-- order known (measured 2026-12-30, build 40464)
local STATES = 24

T.test("X7 (a): each visitor is in the save at once, whichever Lua state hears of them, also one never called again", function()
	local w, _, hall = opened()
	local A, before = H.states(w, STATES), w.rec().visitors
	for i = 1, STATES do
		A.arrive(i, { { hall + 1, LINES }, { 77, WALK }, { hall + 1, WALK } })
		T.eq(w.rec().visitors, before + 2 * i, "state " .. i)
		w.gameTime = w.gameTime + 100
	end
	-- and by turns
	for i = 1, 2 * STATES do
		A.arrive((i - 1) % STATES + 1, { { hall + 1, LINES } })
		T.eq(w.rec().visitors, before + 2 * STATES + i, "turn " .. i)
		w.gameTime = w.gameTime + 100
	end
	T.eq(w.rec().modes.LINES, 3 * STATES); T.eq(w.rec().modes.WALK, STATES)
end)

T.test("X7 (b): saved right after an arrival and loaded: nobody is lost, nor counted twice", function()
	local w, _, hall = opened()
	local A, before = H.states(w, STATES), w.rec().visitors
	for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
	local saved, time = T.mock.deepcopy(w.state:get()), w.gameTime
	-- played on, then that save loaded: the states outlive it, new ones come
	w.gameTime = time + 5000
	for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
	w.state.data, w.gameTime = saved, time
	T.eq(w.rec().visitors, before + STATES)
	for i = 1, STATES do A.arrive(i, { { 77, WALK } }) end
	T.eq(w.rec().visitors, before + STATES)
	local B = H.states(w, STATES)
	for i = 1, STATES do
		A.arrive(i, { { hall + 1, LINES } })
		B.arrive(i, { { hall + 1, LINES } })
	end
	T.eq(w.rec().visitors, before + 3 * STATES)
end)

T.test("X7 (c): who comes just before the month turns is in the closing and paid for; who comes after it is not", function()
	for _, when in ipairs({ "looked at", "not looked at" }) do
		local w, S, hall = opened()
		S.to(1966, 2)
		local A, before, xp = H.states(w, 3 * STATES), w.rec().visitors, w.xp[4]
		w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH - 1
		for i = 1, 2 * STATES do A.arrive(i, { { hall + 1, LINES } }) end
		w.gameTime = w.gameTime + 1
		-- (states that know the event from before the turn, and new ones)
		local function tooLate() for i = STATES + 1, 3 * STATES do A.arrive(i, { { hall + 1, LINES } }) end end
		if when == "not looked at" then tooLate() end
		S.all[1].update(nil, w.state, 0.2)
		tooLate()
		local rec = w.rec()
		T.eq(rec.visitors, before + 2 * STATES, when); T.eq(rec.phase, "closed"); T.eq(rec.paid, rec.visitors); T.eq(rec.xp, rec.visitors * 10)
		T.eq(w.xp[4], xp + 2 * STATES * 10); T.eq(isOpen(w, hall), false)
	end
end)

T.test("X7 (d): arrivals elsewhere save nothing but the cost, once in 30 s for a state", function()
	local w, _, hall = opened()
	local A = H.states(w, STATES)
	for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
	local sets, visitors, time = w.state.sets, w.rec().visitors, w.gameTime
	for n = 1, 10 do
		w.gameTime = time + n * 2900
		for i = 1, STATES do A.arrive(i, { { 77, LINES }, { 78, WALK } }) end
	end
	T.eq(w.state.sets, sets)
	w.gameTime = time + 30000
	for _ = 1, 3 do for i = 1, STATES do A.arrive(i, { { 77, LINES } }) end end
	T.eq(w.state.sets, sets + STATES); T.eq(w.rec().visitors, visitors)
end)

T.test("X7 (e): after another save is loaded a state from before it counts for that save's event only", function()
	local marker = require "hummer_age_of_mobility::/core/load_marker.lua"
	local read, clock, stamp, seconds = marker.read, os.time, "a", 1000
	marker.read = function() return { stamp = stamp } end
	os.time = function() return seconds end
	local ok, err = pcall(function()
		for _, known in ipairs({ "nothing", "another hall", "the same hall" }) do
			local w, _, hall = opened()
			-- (with the test tools a state looks for open halls by itself)
			w.modParams = { dev_tests = 1 }
			local open, time = T.mock.deepcopy(w.state:get()), w.gameTime
			local old = T.mock.deepcopy(open)
			local rec = old.f.expo.kinds.expo
			rec.token = "old"
			if known == "nothing" then old.f.expo.kinds.expo = { phase = "none" } end
			if known == "another hall" then rec.con = w.build(4, 4, { expo_open = 1 }) end
			w.state.data = old
			local A = H.states(w, STATES)
			for i = 1, STATES do A.arrive(i, { { (rec.con or 0) + 1, LINES } }) end
			if known ~= "nothing" then T.eq(w.rec().visitors, STATES, known) end
			-- (the load takes a while, and is of a time a little later)
			w.state.data, stamp, seconds, w.gameTime = open, stamp .. "+", seconds + 10, time + 200
			T.eq(w.rec().visitors, 0)
			for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
			T.eq(w.rec().visitors, STATES, known)
		end
	end)
	marker.read, os.time = read, clock
	if not ok then error(err, 0) end
end)

T.test("X7 (e): what a state knows of an event is not gone by when the load could not be told: the save's event counts", function()
	local w, _, hall = opened()
	local A = H.states(w, STATES)
	for i = 1, STATES do A.arrive(i, { { 77, WALK } }) end
	w.state.data.f.expo.kinds.expo.token = "another"
	for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
	T.eq(w.rec().visitors, STATES)
	-- its hall is another one: nobody comes to that
	w.state.data.f.expo.kinds.expo.con = w.build(4, 4, { expo_open = 1 })
	for i = 1, STATES do A.arrive(i, { { hall + 1, LINES } }) end
	T.eq(w.rec().visitors, STATES)
end)

T.test("X7 (f): both events open at once: each has its own visitors", function()
	local GAMES = kinds.byId.games
	local w = world(1990, 1, nil, true)
	local S = session(w)
	local halls = {}
	for _, k in ipairs(kinds.LIST) do
		S.event("expo.offer", { kind = k.id, town = 4 })
		S.event("expo.choose", { kind = k.id, how = "accept" })
		halls[k.id] = w.build(4, 4, nil, nil, k.con)
		S.event("expo.opens_in", { kind = k.id, months = 0 })
	end
	S.update(60)
	T.eq(w.rec("expo").phase, "open"); T.eq(w.rec("games").phase, "open")
	local A = H.states(w, STATES)
	for i = 1, STATES do
		A.arrive(i, { { halls.expo + 1, WALK }, { halls.games + 1, LINES }, { halls.games + 1, LINES }, { 77, LINES } })
		T.eq(w.rec("expo").visitors, i); T.eq(w.rec("games").visitors, 2 * i)
	end
	T.eq(w.rec("expo").modes.LINES, nil); T.eq(w.rec("games").modes.WALK, nil)
	-- one over, the other goes on
	S.event("expo.closes_in", { kind = "games", months = 0 })
	for _, u in ipairs(S.all) do for _ = 1, 8 do u.update(nil, w.state, 0.2) end end
	T.eq(w.rec("games").phase, "closed")
	for i = 1, STATES do A.arrive(i, { { halls.expo + 1, WALK }, { halls.games + 1, LINES } }) end
	T.eq(w.rec("expo").visitors, 2 * STATES); T.eq(w.rec("games").visitors, 2 * STATES)
	T.eq(GAMES.tuning.experience * 2 * STATES, w.rec("games").xp)
end)

T.test("X7: a worker that has read no save yet counts too", function()
	local w, _, hall = opened()
	local before = w.rec().visitors
	local fresh = T.worker({ "dev_tests", "expo" }, w)
	w.add(9001, "SIM_PERSON", { targetOrAtEntity = hall + 1, lastMoveMode = LINES })
	local function come() fresh.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata({ 9001 }) }) end
	come()
	w.gameTime = w.gameTime + 31000
	w.components[9001].SIM_PERSON.targetOrAtEntity = 77
	come()
	T.eq(w.rec().visitors, before + 1)
end)

T.test("X7: experience that cannot be sent is owed, not lost, and sent no town without a record", function()
	local w, S, hall = opened()
	S.arrive({ { hall + 1, LINES } })
	w.xp[4] = nil
	S.months(1)
	T.eq(w.rec().xp, 0); T.eq(w.rec().phase, "open")
	S.to(1966, 3)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().levelTo, nil); T.eq(w.rec().done, nil)
	w.xp[4] = 500
	S.months(1)
	T.eq(w.xp[4], 510); T.eq(w.rec().xp, 10); T.eq(w.rec().done, true)
end)

T.test("X15: the closing's figures: visitors, experience, the level at the opening and with the last month's experience", function()
	local w, S = prepared()
	local hall = w.build(4, 4)
	S.to(1965, 2)
	w.xp[4] = 4995
	S.to(1965, 3)
	T.eq(w.rec().levelFrom, 5)
	S.to(1966, 2)
	S.arrive({ { hall + 1, LINES } })
	-- (the command is only carried out after the look)
	w.hold = true
	S.to(1966, 3)
	T.eq(w.xp[4], 4995); T.eq(w.rec().levelTo, 6)
	w.components["hummer_age_of_mobility::/age_of_mobility.gs"] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, key) if key == "state" then return w.state:get() end end }) }
	local s = require(ROOT .. "readout.lua").readout().expo.status
	T.eq(s.levels.from, "Level 5"); T.eq(s.levels.to, "Level 6"); T.eq(s.visitors, 1); T.eq(s.experience, 10)
end)

------------------------------------------------------------------------
-- X9: called off
------------------------------------------------------------------------

T.test("X9: no hall, or one not complete, in the month of the opening: called off, half the reputation gone", function()
	for _, level in ipairs({ -1, 0, 3 }) do
		local w, S = prepared()
		local hall = level >= 0 and w.build(4, level) or nil
		S.to(1965, 3)
		local rec = w.rec()
		T.eq(rec.phase, "cancelled"); T.eq(rec.cancelled, at(1965, 3))
		T.near(w.score[4], 0.4); T.near(rec.fell.from, 0.8); T.near(rec.fell.to, 0.4)
		for id = 1, 9 do if id ~= 4 then T.eq(w.score[id], 0.8) end end
		local c = w.sentOf("decreaseReputation")
		T.eq(#c, 1); T.eq(c[1].id, "Towns"); T.eq(c[1].p.townEntity, 4); T.near(c[1].p.amount, -0.4); T.eq(c[1].p.reason, "Expo")
		-- completed afterwards it does not open
		if hall then w.components[hall].CONSTRUCTION.persistentMetadata.constructionConfig.level = 4 end
		S.months(14)
		T.eq(w.rec().phase, "cancelled"); T.eq(#w.commands, 1)
	end
end)

T.test("X9: nothing sent for a town whose reputation does not fall, or has none left", function()
	for _, how in ipairs({ "insensitive", "still", "zero", "unread" }) do
		local w, S = prepared()
		if how == "insensitive" then w.sensitivity = 0 end
		if how == "still" then w.components[4].TOWN.developmentActive = false end
		if how == "zero" then w.score[4] = 0 end
		if how == "unread" then w.score[4] = nil end
		S.to(1965, 3)
		T.eq(w.rec().phase, "cancelled", how); T.eq(w.rec().fell, nil, how); T.eq(#w.commands, 0, how)
	end
end)

T.test("X9: a hall near another town is none; one that cannot be read is waited for", function()
	local w, S = prepared()
	w.build(5, 4)
	S.to(1965, 3)
	T.eq(w.rec().phase, "cancelled")
	for _, what in ipairs({ "noHalls", "noTown", "level" }) do
		w, S = prepared()
		local hall = w.build(4, 4)
		local meta = w.components[hall].CONSTRUCTION.persistentMetadata
		if what == "level" then w.components[hall].CONSTRUCTION.persistentMetadata = nil else w[what] = true end
		S.to(1965, 3)
		S.update(50)
		T.eq(w.rec().phase, "prep", what)
		w[what], w.components[hall].CONSTRUCTION.persistentMetadata = nil, meta
		S.update(50)
		T.eq(w.rec().phase, "open", what); T.eq(w.rec().closesAt, at(1966, 3))
	end
end)

------------------------------------------------------------------------
-- X16: taken away
------------------------------------------------------------------------

T.test("X16: taken away while open it is closed there and then, with what came by then", function()
	local w, S, hall = opened()
	S.months(3)
	S.arrive({ { hall + 1, LINES }, { hall + 1, LINES } })
	w.remove(hall)
	S.update(3)
	local rec = w.rec()
	T.eq(rec.phase, "closed"); T.eq(rec.how, "removed"); T.eq(rec.visitors, 2); T.eq(rec.xp, 20); T.eq(w.xp[4], 4020)
	S.months(12)
	T.eq(w.rec().how, "removed"); T.eq(w.xp[4], 4020)
end)

T.test("X16: a hall with a new id is the same hall; one that cannot be listed is not gone", function()
	local w, S, hall = opened()
	w.remove(hall)
	hall = w.build(4, 4, { seed = 1, level = 4, expo_open = 1 })
	S.update(9)
	T.eq(w.rec().phase, "open"); T.eq(w.rec().con, hall)
	S.arrive({ { hall + 1, LINES } })
	T.eq(w.rec().visitors, 1)
	w.noHalls = true
	w.components[hall] = nil
	S.update(30)
	T.eq(w.rec().phase, "open")
	w.noHalls, w.halls = nil, {}
	S.update(100)
	T.eq(w.rec().phase, "closed")
end)

T.test("X16: taken away before the opening, another one counts; after the closing nothing happens", function()
	local w, S = prepared()
	w.remove(w.build(4, 4))
	S.months(1)
	T.eq(w.rec().phase, "prep")
	local hall = w.build(4, 4)
	S.to(1966, 3)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().how, "time")
	S.months(1)
	local before, n = w.rec(), #w.commands
	w.remove(hall)
	S.months(3)
	T.eq(w.rec().phase, "closed"); T.eq(w.rec().how, "time"); T.eq(w.rec().visitors, before.visitors); T.eq(#w.commands, n)
end)

------------------------------------------------------------------------
-- X10: saved and loaded
------------------------------------------------------------------------

T.test("X10: loaded at any point it goes on as it would have", function()
	local w = world(1960, 1)
	local S = session(w, { 2 })
	local function load(phase)
		T.eq(w.rec().phase, phase)
		local before = w.rec()
		S = session(w, {})
		T.eq(w.rec().phase, phase, "loaded"); T.eq(w.rec().offerAt, before.offerAt); T.eq(w.rec().opensAt, before.opensAt)
		T.eq(#S.asked, 0, "nothing drawn again")
	end
	load("wait")
	S.months(1)
	load("offer")
	S.event("expo.choose", { how = "accept" })
	load("prep")
	local hall = w.build(3, 2)
	S.months(20)
	load("prep")
	w.components[hall].CONSTRUCTION.persistentMetadata.constructionConfig.level = 4
	S.to(1965, 2)
	load("open")
	S.arrive({ { hall + 1, LINES } })
	S.months(2)
	S.arrive({ { hall + 1, LINES } })
	load("open")
	S.months(1)
	T.eq(w.rec().visitors, 2); T.eq(w.rec().xp, 20)
	S.to(1966, 2)
	load("closed")
	S.months(5)
	T.eq(w.rec().visitors, 2); T.eq(w.xp[3], 4020); T.eq(isOpen(w, hall), false); T.eq(#w.sentOf("build"), 2)
end)

T.test("X10: saved between the sending and the building, the hall is opened, and shut, after the load", function()
	local w, S = prepared()
	local hall = w.build(4, 4)
	w.hold = true
	S.to(1965, 3)
	T.eq(w.rec().phase, "open"); T.eq(isOpen(w, hall), false)
	-- the command is lost with the load
	w.commands, w.hold = {}, false
	S = session(w)
	S.update(60)
	T.eq(isOpen(w, hall), true)
	S.to(1966, 2)
	w.hold = true
	S.to(1966, 3)
	T.eq(isOpen(w, hall), true)
	w.commands, w.hold = {}, false
	S = session(w)
	S.update(60)
	T.eq(isOpen(w, hall), false); T.eq(w.rec().done, true)
end)

T.test("X10: another game loaded in the same run of the program: the save decides, not what a worker knew", function()
	local w, S, hall = opened()
	local early = world(1950, 1)
	-- (the same workers, the other save)
	for _, worker in ipairs(S.all) do worker.update(nil, early.state, 0.2) end
	T.eq(early.rec().phase, "wait")
	T.truthy(hall)
end)

T.test("X10: a saved record that lacks what it goes by is over, one nobody knows is left alone", function()
	for phase, keep in pairs({ wait = {}, offer = { town = 4 }, prep = { town = 4 }, open = { town = 4 } }) do
		keep.phase = phase
		T.eq(logic.clean(keep).phase, "none", phase)
	end
	T.eq(logic.clean(nil), nil); T.eq(logic.clean({}), nil); T.eq(logic.clean("x"), nil)
	T.eq(logic.clean({ phase = "later", x = 1 }).x, 1)
	local rec = logic.clean({ phase = "open", town = 1, closesAt = 5, visitors = "x", paid = -1, modes = 3 })
	T.eq(rec.visitors, 0); T.eq(rec.paid, 0); T.eq(rec.xp, 0); T.eq(next(rec.modes), nil)
	T.eq(logic.clean({ phase = "wait", offerAt = 0 / 0 }).phase, "none")
	local w = world(1960, 1)
	w.state:set({ core = {}, f = { expo = { kinds = { expo = { phase = "later" } } } }, v = { expo = 1 } })
	local S = session(w)
	S.months(20)
	T.eq(w.rec().phase, "later"); T.eq(w.logsWith("failed"), 0)
end)

------------------------------------------------------------------------
-- X12, and the test events
------------------------------------------------------------------------

T.test("X12: in a released build nothing is drawn, saved, counted or answered", function()
	T.released(function()
		local w = world(1960, 1)
		w.modParams = { dev_tests = 2, expo = 2 }
		local S = session(w)
		S.months(3)
		T.eq(w.rec(), nil); T.eq(#S.asked, 0)
		T.eq(S.event("expo.offer", {}), nil); T.eq(S.event("expo.choose", { how = "accept" }), nil)
		T.eq(w.rec(), nil)
		for _, name in ipairs(w.state.subscriptions) do T.truthy(not name:find("expo", 1, true) and name ~= "OnToArriveAtDestination", name) end
	end)
end)

T.test("the test events: an offer now, the opening moved, the hall finished, cars let in; none without the test tools", function()
	local w = world(1979, 5)
	local S = session(w, { 2 })
	T.eq(w.rec().phase, "none")
	T.eq(S.event("expo.offer", { town = 99 }), nil); T.eq(S.event("expo.opens_in", { months = 1 }), nil); T.eq(S.event("expo.finish_site"), nil); T.eq(S.event("expo.allow_cars", { on = true }), nil)
	T.eq(w.rec().phase, "none")
	T.eq(S.event("expo.offer", { town = 2 }), true)
	T.eq(w.rec().phase, "offer"); T.eq(w.rec().town, 2); T.eq(w.rec().opensAt, at(1984, 5))
	T.eq(S.event("expo.offer"), true)
	T.eq(w.rec().town, 4, "drawn as ever")
	S.event("expo.choose", { how = "accept" })
	for _, bad in ipairs({ -1, 1.5, "x" }) do T.eq(S.event("expo.opens_in", { months = bad }), nil) end
	T.eq(S.event("expo.opens_in", { months = 2 }), true)
	local hall = w.build(4, 1)
	T.eq(S.event("expo.finish_site"), true)
	T.eq(w.components[hall].CONSTRUCTION.persistentMetadata.constructionConfig.level, 4); T.eq(isOpen(w, hall), false)
	T.eq(S.event("expo.finish_site"), nil, "complete")
	S.months(1)
	T.eq(w.rec().phase, "prep")
	S.months(1)
	T.eq(w.rec().phase, "open"); T.eq(isOpen(w, hall), true)
	S.update(60)
	S.event("expo.allow_cars", { on = true })
	S.update(60)
	T.eq(w.components[hall].CONSTRUCTION.params.expo_cars, 1); T.eq(isOpen(w, hall), true)
	S.event("expo.allow_cars", { on = false })
	S.update(60)
	T.eq(w.components[hall].CONSTRUCTION.params.expo_cars, nil); T.eq(isOpen(w, hall), true)
	S.event("expo.allow_cars", { on = true })
	T.eq(S.event("expo.closes_in", { months = 0.5 }), nil); T.eq(S.event("expo.closes_in", {}), nil)
	T.eq(S.event("expo.closes_in", { months = 2 }), true)
	S.months(1)
	T.eq(w.rec().phase, "open")
	S.months(1)
	T.eq(w.rec().phase, "closed"); T.eq(S.event("expo.closes_in", { months = 1 }), nil, "over"); T.eq(isOpen(w, hall), false); T.eq(w.components[hall].CONSTRUCTION.params.expo_cars, nil)
	-- a new one over an old one
	T.eq(S.event("expo.offer", { town = 3 }), true)
	T.eq(w.rec().visitors, nil)
	w.modParams = { dev_tests = 1 }
	for _, name in ipairs({ "expo.offer", "expo.opens_in", "expo.closes_in", "expo.finish_site", "expo.allow_cars" }) do T.eq(S.event(name, { town = 1, months = 1 }), nil, name) end
	T.eq(w.rec().town, 3)
	T.eq(S.event("expo.choose", { how = "accept" }), true, "the player's answer is no test")
end)

------------------------------------------------------------------------
-- X11, X15: what is told
------------------------------------------------------------------------

T.test("X11: what the row and the papers are given goes with the state", function()
	local status = require(ROOT .. "status.lua")
	local function of(rec, live) return status.of(EXPO, rec, live) end
	T.eq(of(nil), nil)
	T.eq(of({ phase = "wait", offerAt = 1 }).stage, "wait")
	local s = of({ phase = "offer", town = 4, townName = "X", offered = at(1960, 3), opensAt = at(1965, 3) })
	T.eq(s.townName, "X"); T.eq(s.opens.y, 1965); T.eq(s.opens.m, 3); T.eq(s.answerBy.y, 1961); T.eq(s.answerBy.m, 2)
	local prep = { phase = "prep", town = 4, opensAt = at(1965, 12) }
	T.eq(of(prep, { hall = false }).hall.state, "none"); T.eq(of(prep, { hall = false, stop = false }).noStop, nil)
	T.eq(of(prep).hall.state, "unreadable"); T.eq(of(prep).opens.m, 12)
	s = of(prep, { hall = { level = 2 }, progress = { share = 0.559 }, stop = false })
	T.eq(s.hall.state, "building"); T.eq(s.hall.percent, 55); T.eq(s.noStop, true)
	s = of(prep, { hall = { level = 4, complete = true }, stop = true })
	T.eq(s.hall.state, "complete"); T.eq(s.noStop, nil)
	s = of({ phase = "open", town = 4, closesAt = at(1966, 3), visitors = 12, xp = 100 }, { hall = { level = 4, complete = true } })
	T.eq(s.visitors, 12); T.eq(s.experience, 100); T.eq(s.closes.y, 1966); T.eq(s.levels, nil); T.eq(s.noStop, nil, "not known")
	local closed = { phase = "closed", town = 4, visitors = 12, xp = 120, levelFrom = 5, levelTo = 5, how = "time" }
	T.eq(of(closed).levels, nil, "unchanged: not told"); T.eq(of(closed).removed, nil)
	closed.levelTo, closed.how = 7, "removed"
	T.eq(of(closed).levels.from, 5); T.eq(of(closed).levels.to, 7); T.eq(of(closed).removed, true)
	T.eq(of({ phase = "closed", town = 4, closed = at(1966, 3) }).closed.m, 3)
	local names = { levelName = function(level) return level >= 18 and "Large Metropolis" or "Name " .. level end }
	T.eq(of(closed, names).levels.from, "Name 5"); T.eq(of(closed, names).levels.to, "Name 7")
	closed.levelFrom, closed.levelTo = 18, 21
	T.eq(of(closed, names).levels, nil, "the same name: not told")
	closed.levelFrom = nil
	T.eq(of(closed).levels, nil)
	T.eq(of({ phase = "cancelled", town = 4 }).reputation, nil)
	T.eq(of({ phase = "cancelled", town = 4, fell = { from = 0.8, to = 0.4 } }).reputation.to, 0.4)
end)

T.test("the readout: the save, the hall, its progress, its places and stop, the town; nothing written or sent", function()
	local readout = require(ROOT .. "readout.lua").readout
	local w = world(1960, 1, nil, true)
	w.components["hummer_age_of_mobility::/age_of_mobility.gs"] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, k) if k == "state" then return w.state:get() end end }) }
	T.truthy(readout().why)
	local S = session(w)
	T.eq(readout().expo.status.stage, "offer"); T.eq(readout().expo.hall, nil)
	S.event("expo.choose", { how = "accept" })
	T.eq(readout().expo.status.hall.state, "none")
	local hall = w.build(3, 2)
	w.landmarks[hall + 1] = { [11] = 100, [12] = 900 }
	-- the entrance is 65 m in front: at (3100, -65)
	w.add(601, "STATION", { terminals = T.mock.userdata({ { passengersUnload = true } }) })
	local function box(x, y) w.components[601].BOUNDING_VOLUME = { bbox = { min = { x = x, y = y }, max = { x = x + 8, y = y + 4 } } } end
	box(3100, -130)
	local r = readout().expo
	T.eq(r.status.hall.state, "building"); T.eq(r.status.hall.percent, 62); T.eq(r.progress.used, 500); T.eq(r.progress.needed, 800)
	T.eq(r.stop, false); T.eq(r.status.noStop, true)
	box(3100, -120)
	T.eq(readout().expo.stop, true); T.eq(readout().expo.status.noStop, nil); T.eq(readout({ stations = false }).expo.stop, nil)
	w.components[601].STATION.terminals = T.mock.userdata({ { cargoUnload = true } })
	T.eq(readout().expo.stop, false, "goods only")
	w.components[601].STATION.terminals = T.mock.userdata({ { cargoUnload = true }, { passengersUnload = true } })
	-- turned by 90 degrees the entrance is at (3165, 0)
	w.components[hall].CONSTRUCTION.transf = transf(3100, 0, 90)
	T.eq(readout().expo.stop, false)
	box(3220, 0)
	T.eq(readout().expo.stop, true)
	w.factor = 0
	T.eq(readout().expo.progress.share, 1)
	w.add(hall + 1, "PERSON_CAPACITY", { capacity = 1, pathfindingPreference = { destinationWeight = 1 } })
	r = readout().expo
	T.eq(r.places.capacity, 1); T.eq(r.places.weight, 1); T.eq(r.town.experience, 4000); T.eq(r.town.level, 5); T.eq(r.town.falls, true); T.near(r.town.reputation, 0.8)
	T.eq(#w.commands, 0)
	w.noHalls = true
	T.eq(readout().expo.status.hall.state, "unreadable")
end)
