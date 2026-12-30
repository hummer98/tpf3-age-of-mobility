-- The big events, the world's fair and the international games: once a game
-- each, a town asks the player to hold it. Whoever accepts has five years to
-- have its hall built (stages and materials as vanilla's landmarks); while
-- it is open people come to it, and each of them is experience for the town.
--
-- The rules and the phases are in expo/logic.lua, the events that go by
-- them in expo/kinds.lua, every number in expo/tuning.lua. This
-- file has when what is looked at, and the saved state. What the player is
-- told is in expo/papers.lua: the offer in a window of its own
-- (expo/offer_window.lua), the rest as papers and rows of the AoM window's.
--
-- Still being made: in a development build only (core/development.lua). The
-- hall's building is there in any (expo/site/).
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local state = require "hummer_age_of_mobility::/core/state.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/live.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local switch = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local logic = require "hummer_age_of_mobility::/features/expo/logic.lua"
local papers = require "hummer_age_of_mobility::/features/expo/papers.lua"
local placing = require "hummer_age_of_mobility::/features/expo/placing.lua"
local site = require "hummer_age_of_mobility::/features/expo/site/site.lua"
local words = require "hummer_age_of_mobility::/features/expo/words.lua"
local world = require "hummer_age_of_mobility::/features/expo/world.lua"

local F = {}

F.id = "expo"
F.name = { ja = "万国博覧会", en = "World's fair" }
F.description = {
	ja = "町から万国博覧会の開催を頼まれます。会場を建てると、来場者の数だけ町が成長します。",
	en = "A town asks you to help hold a world's fair.\nBuild the site, and the town grows with every visitor.",
}
F.defaultEnabled = true
F.hidden = true
F.developing = true
F.strings = words.strings
F.runtimeStrings = words.runtime

-- the offer's window: { kind, how = "accept" / "decline" } its buttons,
-- { kind } closed by the player, and the town to be looked at again
local CHOOSE, SEEN, LOOK = papers.CHOOSE, papers.SEEN, papers.LOOK
-- the build menu's item asks the GUI script ({ kind })
local PLACE_STATUS = "expo.place_status"
local ARRIVE = "OnToArriveAtDestination"
-- test events (dev_tests), each with kind (the fair without one)
local OFFER, OPENS_IN, CLOSES_IN, FINISH, CARS = "expo.offer", "expo.opens_in", "expo.closes_in", "expo.finish_site", "expo.allow_cars"
local TESTS = { [OFFER] = true, [OPENS_IN] = true, [CLOSES_IN] = true, [FINISH] = true, [CARS] = true }

-- The game calls update and the events in different threads (its log names
-- them), and nothing in this file goes by the two sharing a Lua state, or by
-- how many states there are: what one side is to know of the other is in the
-- save. So this file has two halves:
--   update      decides and carries out: the phases, the hall, the payment
--               (L, look)
--   the events  put the visitors into the save (E, arrive)
-- Who has come is in the save before the call he comes in is over, never
-- kept in a Lua state: the arrivals of one load were seen to go to 21 of them
-- (measured 2026-12-30, build 40464), so that what one keeps may wait for its
-- next call for minutes, and is gone with a load.

-- Updates of one worker between two readings of the save, each of which
-- copies all of AoM's state: while a hall could not be read, or with the
-- test events, whose doing is to be seen before the month is over; else.
-- Beside these every worker reads it when the month changes, which is when
-- nearly everything happens, when an event's hall is not as it was, and
-- when there is something to be done at a time known before
local AGAIN_SOON, AGAIN_IDLE = 8, 600
-- Game time a hall sent to be built anew is given before it is sent again,
-- twice as long after each time up to the most; the log is told at the
-- first time and at this one
local RESEND_MS, RESEND_MOST_MS, TELL_AT = 5000, 5 * 60 * 1000, 3
-- a jump of the clock this long is a load
local JUMP_MS = 60 * 1000
-- Game time between two times a Lua state puts the arrivals' cost into the
-- save when no visitor does: a month is about 120 s
local COST_MS = 30 * 1000
-- a load takes longer than this, in seconds of the real clock (9 at the
-- least in 15 loads of a small map, measured 2026-12-29)
local LOAD_S = 5
-- game time before the save is read again for the same open question
local ASK_MS, TOLD_MS = 1000, 10 * 1000

-- update's own. Whatever is decided is decided on the save.
--   month    the last one looked at (nil: read the save)
--   calls, soon, wakeAt (a game time)      when it is read again
--   halls    { [kind id] = { con, built } } the halls looked after, as they
--            were (world.built)
local L
local function forget() L = { calls = 0, halls = {} } end
forget()

local function due(now, month)
	-- (the Lua state outlives a load)
	if L.now and (now < L.now or now - L.now > JUMP_MS) then forget() end
	L.now = now
	L.calls = L.calls + 1
	if L.month == nil or L.month ~= month or L.wakeAt and now >= L.wakeAt then return true end
	for id, was in pairs(L.halls) do
		local built = world.built(kinds.byId[id], was.con)
		if built ~= nil and built ~= was.built then return true end
	end
	return L.calls >= (L.soon and AGAIN_SOON or AGAIN_IDLE)
end

local function resendGap(tries)
	return math.min(RESEND_MOST_MS, RESEND_MS * 2 ^ (math.max(tries or 1, 1) - 1))
end

local function remember(ctx, s, month, now, busy)
	L.month, L.calls, L.soon = month, 0, busy or switch.on(ctx)
	L.halls, L.wakeAt = {}, nil
	-- (a time gone by: what could not be done then waits for its hall)
	local function wake(at) if at > now and (L.wakeAt == nil or at < L.wakeAt) then L.wakeAt = at end end
	for _, k in ipairs(kinds.LIST) do
		local rec = s.kinds[k.id]
		if rec and (rec.phase == "open" or rec.phase == "closed" and not rec.done) then
			if rec.con then L.halls[k.id] = { con = rec.con, built = world.built(k, rec.con) } end
			if rec.sentAt then wake(rec.sentAt + resendGap(rec.tries)) end
		end
	end
end

local function clean(s)
	s = type(s) == "table" and s or {}
	local out = { kinds = {} }
	for _, k in ipairs(kinds.LIST) do
		out.kinds[k.id] = logic.clean(type(s.kinds) == "table" and s.kinds[k.id] or nil)
	end
	return out
end

-- the visitors not paid for yet become the town's experience; returns the
-- experience sent
local function pay(ctx, k, rec)
	local n = logic.owed(rec)
	if n == 0 then return 0 end
	local amount = n * k.tuning.experience
	if not world.addExperience(rec.town, amount) then
		ctx.log.warn(k.id .. ": no experience could be sent to " .. tostring(rec.townName))
		return 0
	end
	rec.paid, rec.xp = rec.paid + n, rec.xp + amount
	return amount
end

-- The hall lets in who it should: built anew when it does not, also after a
-- save made between the sending and the building. Returns whether rec
-- changed, and whether the hall could not be read
local function settle(ctx, k, rec, hall, now)
	if hall == nil or hall and hall.level == nil then return false, true end
	local wants = logic.wants(rec)
	local want = site.key(wants)
	if hall == false or site.key(hall) == want then
		if rec.sentAt == nil then return false, false end
		rec.sentAt, rec.sentFor, rec.tries = nil, nil, nil
		return true, false
	end
	if rec.sentFor ~= want then
		rec.sentFor, rec.tries = want, nil
	elseif rec.sentAt and now >= rec.sentAt and now - rec.sentAt < resendGap(rec.tries) then
		return false, false
	end
	rec.sentAt, rec.tries = now, (rec.tries or 0) + 1
	local ok, err = world.rebuild(hall.con, hall.level, wants)
	if rec.tries == 1 and ok then
		ctx.log.info(string.format("%s: the hall %d is built anew, %s%s", k.id, hall.con, wants.open and "open" or wants.after and "for after it" or "shut", wants.cars and ", cars let in" or ""))
	elseif rec.tries == 1 or rec.tries == TELL_AT then
		ctx.log.warn(string.format("%s: the hall %d built anew has not come about (sent %d times%s); tried again, ever more seldom", k.id, hall.con, rec.tries, ok and "" or ", " .. tostring(err)))
	end
	return true, false
end

-- the day the phase began, for its paper
local function dayOf(rec)
	rec.days = type(rec.days) == "table" and rec.days or {}
	rec.days[rec.phase] = world.date()
end

local function close(ctx, k, rec, how, month)
	local sent = pay(ctx, k, rec)
	-- (what was sent just now is not in the town's record yet)
	local xp = world.experience(rec.town)
	rec.levelTo = world.level(xp and xp + sent)
	rec.phase, rec.how, rec.closed, rec.cars = "closed", how, month, nil
	dayOf(rec)
	ctx.log.info(string.format("%s: closed (%s), %d visitors, experience %d, level %s -> %s", k.id, how, rec.visitors, rec.xp, tostring(rec.levelFrom), tostring(rec.levelTo)))
end

local function open(ctx, k, rec, hall, month)
	rec.phase, rec.con, rec.opened, rec.closesAt = "open", hall.con, month, month + k.tuning.openMonths
	dayOf(rec)
	rec.visitors, rec.modes, rec.paid, rec.xp = 0, {}, 0, 0
	rec.token = string.format("%d-%d", os.time(), math.random(1, 1000000000))
	rec.levelFrom = world.level(world.experience(rec.town))
	ctx.log.info(string.format("%s: open in %s", k.id, tostring(rec.townName)))
end

local function cancel(ctx, k, rec, month)
	rec.phase, rec.cancelled = "cancelled", month
	dayOf(rec)
	local falls, score = world.falls(rec.town), world.reputation(rec.town)
	if falls and score and score > 0 then
		local left = score * k.tuning.reputationLeft
		if world.takeReputation(k, rec.town, score - left) then rec.fell = { from = score, to = left } end
	end
	ctx.log.info(string.format("%s: called off in %s, reputation %s", k.id, tostring(rec.townName),
		rec.fell and string.format("%.3f -> %.3f", rec.fell.from, rec.fell.to) or falls and "could not be taken" or "does not fall"))
end

-- One kind's look. records: every kind's, by its id. Returns its record,
-- whether that changed, and whether something is under way that wants
-- another look soon
local function look(ctx, k, records, month, now)
	local rec = records[k.id]
	if rec == nil then
		rec = logic.start(k, month, world.draw)
		ctx.log.info(k.id .. ": " .. (rec.offerAt and "the offer comes in month " .. rec.offerAt or "too late for one in this game"))
		if rec.phase == "none" then return rec, true, false end
		records[k.id] = rec
		return look(ctx, k, records, month, now), true, false
	end
	local p = rec.phase
	if p == "wait" then
		if month < rec.offerAt then return rec, false, false end
		if logic.late(k, month) then return { phase = "none" }, true, false end
		local towns = world.towns()
		local out = towns and logic.candidates(k, towns, logic.taken(k, records)) or {}
		-- (none: asked again next month)
		if #out == 0 then return rec, false, false end
		local town = out[world.draw(#out)]
		rec = logic.offer(k, town, world.nameOf(town), month)
		rec.falls = world.falls(town)
		ctx.log.info(string.format("%s: %s asks for it, to open in month %d", k.id, rec.townName, rec.opensAt))
		return rec, true, false
	end
	if p == "offer" then
		if month - rec.offered < k.tuning.answerMonths then return rec, false, false end
		rec.phase, rec.how = "declined", "silence"
		return rec, true, false
	end
	if p == "prep" then
		if month < rec.opensAt then return rec, false, false end
		local hall = world.hallOf(k, rec.town)
		-- not to be told: neither opened nor called off
		if hall == nil then return rec, false, true end
		if hall and hall.complete then
			open(ctx, k, rec, hall, month)
			local _, busy = settle(ctx, k, rec, hall, now)
			return rec, true, busy
		end
		cancel(ctx, k, rec, month)
		return rec, true, false
	end
	if p == "open" then
		local hall = world.hallFor(k, rec)
		local changed = false
		if hall and hall.con ~= rec.con then rec.con, changed = hall.con, true end
		if hall == false or month >= rec.closesAt then
			close(ctx, k, rec, hall == false and "removed" or "time", month)
			return look(ctx, k, records, month, now), true, hall == nil
		elseif month ~= (rec.paidIn or rec.opened) then
			rec.paidIn, changed = month, true
			pay(ctx, k, rec)
		end
		local settled, busy = settle(ctx, k, rec, hall, now)
		return rec, changed or settled, busy
	end
	if p == "closed" then
		-- (nothing sent, the hall shut: nothing left to look after)
		if rec.done then return rec, false, false end
		local paid = pay(ctx, k, rec) > 0
		local changed, busy = settle(ctx, k, rec, world.hallFor(k, rec), now)
		if not busy and rec.sentAt == nil and logic.owed(rec) == 0 then rec.done, changed = true, true end
		return rec, paid or changed, busy
	end
	return rec, false, false
end

------------------------------------------------------------------------
-- the arrivals
------------------------------------------------------------------------

-- The events' own.
--   now, month   of the last arrival; month nil: read the save
--   syncedAt     the game time the save was last read
--   failedAt     the game time it could not be
--   tests        whether the test events are on
--   open         { [kind id] = { con, closesAt, token, seen (it stood open) } }
--                the events visitors are counted for
--   opens        { [kind id] = month } those being prepared
--   told         { [construction] = game time } halls that stand open with
--                no event known for them, when the save was read for it
--   cost         of the arrivals, not in the save yet
--   wroteUs, ownUs   the last writing's time and that of the rest of its call
local E
local function newCost() return { events = 0, people = 0, maxPeople = 0, found = 0, us = 0, maxUs = 0, writes = 0, writeUs = 0 } end
local function forgetArrivals() E = { open = {}, opens = {}, told = {}, cost = newCost() } end
forgetArrivals()

-- Whether another save has been loaded since the last arrival this Lua state
-- heard of (it outlives a load): the load's own mark tells. Reading that is
-- not for free either, so only after a pause as long as a load
local heardAt, loadSeen
local function loaded()
	local at, was = os.time(), heardAt
	heardAt = at
	if was and at - was < LOAD_S then return false end
	local ok, marker = pcall(loadMarker.read)
	local stamp, seen = ok and type(marker) == "table" and marker.stamp or nil, loadSeen
	loadSeen = stamp or seen
	return stamp ~= nil and seen ~= nil and stamp ~= seen
end

-- Whether the save is to be read for an opening: a hall stands open that no
-- open event is known for. From the month of the opening on; with the test
-- events, which open one in any month, always, but not at every arrival.
-- And when none has opened a while into that month: called off by then, the
-- halls need not be gone through at each arrival any more
local function opened(month, now)
	local ask = E.tests and not (E.askedAt and now - E.askedAt < ASK_MS)
	if ask then E.askedAt = now end
	for _, k in ipairs(kinds.LIST) do
		local at = E.opens[k.id]
		if not E.open[k.id] and (ask or at and month >= at) then
			for _, con in ipairs(world.halls(k) or {}) do
				if not (E.told[con] and now - E.told[con] < TOLD_MS) and (world.built(k, con) or ""):find("^open") then
					E.told[con] = now
					return true
				end
			end
			if at and month >= at and now - E.syncedAt >= ASK_MS then return true end
		end
	end
	return false
end

local function plusTime(us)
	E.cost.us, E.cost.maxUs = E.cost.us + us, math.max(E.cost.maxUs, us)
end

-- the last writing's time, whose end is only known at the next call
local function costOfWriting()
	if not E.wroteUs then return end
	local c, us = E.cost, E.wroteUs + (state.writeUs or 0)
	c.writes, c.writeUs, c.us, c.maxUs = c.writes + 1, c.writeUs + us, c.us + us, math.max(c.maxUs, us + (E.ownUs or 0))
	E.wroteUs = nil
end

-- Reads the save: what is open is known from it. Returns it, and whether an
-- event or its hall is another than was known; nil when it cannot be read
local function sync(ctx, now, month)
	local s = clean(ctx.state:get())
	if ctx.state:broken() then
		E.failedAt = now
		return nil
	end
	local was, other = E.open, false
	E.open, E.opens = {}, {}
	for _, k in ipairs(kinds.LIST) do
		local rec, o = s.kinds[k.id], was[k.id]
		if rec and rec.phase == "open" then
			local same = o and o.token == rec.token
			local sameHall = same and o.con == rec.con
			E.open[k.id] = { con = rec.con, closesAt = rec.closesAt, token = rec.token, seen = sameHall and o.seen or nil }
			if not same then ctx.log.info(k.id .. ": the arrivals are counted from now on") end
			other = other or not sameHall
		else
			if rec and rec.phase == "prep" then E.opens[k.id] = rec.opensAt end
			other = other or o ~= nil
		end
	end
	E.month, E.syncedAt, E.failedAt, E.tests = month, now, nil, switch.on(ctx)
	if next(E.open) == nil then E.cost = newCost() end
	return s, other
end

-- the cost so far goes into the first open event's record
local function handInCost(s, now)
	for _, k in ipairs(kinds.LIST) do
		if E.open[k.id] then
			local rec, c = s.kinds[k.id], E.cost
			local sum = type(rec.cost) == "table" and rec.cost or {}
			local function plus(key) return (sum[key] or 0) + c[key] end
			rec.cost = { events = plus("events"), people = plus("people"), found = plus("found"), us = plus("us"), writes = plus("writes"), writeUs = plus("writeUs"),
				maxPeople = math.max(sum.maxPeople or 0, c.maxPeople), maxUs = math.max(sum.maxUs or 0, c.maxUs), at = now }
			E.cost = newCost()
			return
		end
	end
end

-- The buildings people are counted at now: { [kind id] = building },
-- { [building] = true }; and whether one of the events known is over, or its
-- hall not the one known any more: the save has more to say
local function doors(month)
	local subs, wanted, over = {}, {}, false
	for id, o in pairs(E.open) do
		local built = world.built(kinds.byId[id], o.con)
		local isOpen = built ~= nil and built:find("^open") ~= nil
		o.seen = o.seen or isOpen
		if month >= o.closesAt or built == "gone" or built ~= nil and o.seen and not isOpen then
			over = true
		elseif built ~= nil then
			local sub = world.sub(o.con)
			if sub then subs[id], wanted[sub] = sub, true end
		end
	end
	return subs, wanted, over
end

-- Many come, from the whole map, ten times a second. The save, all of AoM's
-- state to read and to write, is only gone to for those at an open hall
local function arrive(ctx, param)
	local now = engine.gameTime()
	local month = now and world.month(now)
	if month == nil then return end
	-- (a clock gone back tells of a load too, without its mark)
	if loaded() or E.now and now < E.now then forgetArrivals() end
	E.now = now
	local t0 = perf.now()
	costOfWriting()
	local failed = E.failedAt and now - E.failedAt < ASK_MS
	if not failed and (E.month ~= month or opened(month, now)) then sync(ctx, now, month) end
	if next(E.open) == nil then return end
	local subs, wanted, over = doors(month)
	if over and now - E.syncedAt >= ASK_MS then
		sync(ctx, now, month)
		subs, wanted = doors(month)
	end
	if next(wanted) == nil then return end
	local found, people = world.arrivals(param, wanted)
	local c = E.cost
	c.events, c.people, c.maxPeople = c.events + 1, c.people + people, math.max(c.maxPeople, people)
	local t1 = perf.now()
	if t0 then
		E.ownUs = t1 - t0
		plusTime(E.ownUs)
	end
	if next(found) == nil and now - E.syncedAt < COST_MS then return end
	local s, other = sync(ctx, now, month)
	if s == nil or next(E.open) == nil then return end
	-- the save decides who counts, not what was known of it
	subs, wanted = doors(month)
	if other then found = world.arrivals(param, wanted) end
	for _, k in ipairs(kinds.LIST) do
		local came = subs[k.id] and found[subs[k.id]]
		if came then
			local rec = s.kinds[k.id]
			local n = logic.arrive(rec, came)
			E.cost.found = E.cost.found + n
			-- (to be held against what the save says in the end)
			if E.tests then ctx.log.info(string.format("%s: %d visitors added, %d in the save", k.id, n, rec.visitors)) end
		end
	end
	handInCost(s, now)
	ctx.state:set(s)
	if t1 then
		E.wroteUs = perf.now() - t1
		state.timeWrite, state.writeUs = true, nil
	end
end

------------------------------------------------------------------------
-- the player's answer, and the test events
------------------------------------------------------------------------

local function choose(ctx, k, rec, param)
	if not rec or rec.phase ~= "offer" then return nil end
	if param.how == "accept" then
		rec.phase = "prep"
	elseif param.how == "decline" then
		rec.phase, rec.how = "declined", "player"
	else
		return nil
	end
	ctx.log.info(string.format("%s: %s by the player", k.id, param.how == "accept" and "accepted" or "turned down"))
	return rec
end

-- the offer's window was closed: it does not come by itself again. Without
-- the AoM window, whose tab brings it back, it does after the next load
local function seen(ctx, rec)
	if not papers.waits(rec) or rec.seen or not live.tabThere(ctx) then return nil end
	rec.seen = true
	return rec
end

-- Whether the town's reputation can fall, as the game script sees it: that
-- is who takes it. For the offer's window, which asks while it is open
local function lookAgain(rec)
	if not papers.waits(rec) then return nil end
	local falls = world.falls(rec.town)
	if falls == nil or falls == rec.falls then return nil end
	rec.falls = falls
	return rec
end

local function wholeMonths(param)
	local n = tonumber(param.months)
	return n and n >= 0 and n % 1 == 0 and n or nil
end

-- each returns the record to save, or nil and why not
local tests = {
	[OFFER] = function(k, rec, param, month, records)
		-- (its hall would be left as it is, open to ten thousand)
		local p = rec and rec.phase
		if p == "prep" or p == "open" or p == "closed" and not rec.done then
			return nil, "the last one is " .. (p == "prep" and "being prepared" or p == "open" and "open" or "being wound up")
		end
		local town = tonumber(param.town)
		if town == nil then
			local out = logic.candidates(k, world.towns() or {}, logic.taken(k, records))
			town = out[1] and out[world.draw(#out)]
		end
		if not world.isTown(town) then return nil, "no town " .. tostring(param.town) end
		local out = logic.offer(k, town, world.nameOf(town), month, rec and rec.offered and (tonumber(rec.n) or 1) + 1 or 1)
		out.falls = world.falls(town)
		return out
	end,
	[OPENS_IN] = function(_k, rec, param, month)
		local n = wholeMonths(param)
		if not n then return nil, "months is to be a whole number" end
		if not rec or rec.phase ~= "offer" and rec.phase ~= "prep" then return nil, "nothing is being prepared" end
		rec.opensAt = month + n
		return rec
	end,
	[CLOSES_IN] = function(_k, rec, param, month)
		local n = wholeMonths(param)
		if not n then return nil, "months is to be a whole number" end
		if not rec or rec.phase ~= "open" then return nil, "it is not open" end
		rec.closesAt = month + n
		return rec
	end,
	[FINISH] = function(k, rec)
		local hall = rec and rec.town and world.hallFor(k, rec)
		if not hall then return nil, "no hall near the town" end
		if hall.complete then return nil, "it is complete" end
		local ok, err = world.rebuild(hall.con, k.looks.levels, logic.wants(rec))
		if not ok then return nil, tostring(err) end
		return rec
	end,
	[CARS] = function(_k, rec, param)
		if not rec or rec.phase ~= "open" then return nil, "it is not open" end
		rec.cars = param.on ~= false and param.on ~= 0 or nil
		return rec
	end,
}

F.gameScript = {
	events = { ARRIVE, CHOOSE, SEEN, LOOK, papers.READ, papers.STATE, OFFER, OPENS_IN, CLOSES_IN, FINISH, CARS, placing.CREATE, placing.PREPARE, placing.APPLY, PLACE_STATUS },
	stateVersion = 1,
	-- { kinds = { [kind id] = {
	--   phase (logic.lua), offerAt (wait), town, townName, offered, opensAt,
	--   n (which offer of this game), seen (its window was closed by the
	--   player), falls (whether the town's reputation can fall), days =
	--   { open / closed / cancelled = { y, m, d } } (its papers' dates),
	--   how (declined, closed), cancelled and fell = { from, to } (the
	--   town's reputation, when it was taken),
	--   con (the hall), token (this opening's, by which the events' side
	--   tells it from another save's), opened, closesAt, closed, paidIn (the last month the
	--   visitors were paid for in), visitors, modes = { WALK, LINES, DRIVE,
	--   ? }, paid (visitors paid for), xp (the experience sent), levelFrom,
	--   levelTo, cars (a test lets them in), sentAt (the game time the hall
	--   was last sent to be built anew), sentFor (site.lua key), tries, done
	--   (closed, nothing left to do), cost = { events, people,
	--   maxPeople (at once), found (of the people, at a hall), us, maxUs,
	--   writes, writeUs (of us), at (game time of the last writing) } (the
	--   arrivals, written by the events' side) } } }
	init = function(_ctx) return { kinds = {} } end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		local month = now and world.month(now)
		if month == nil or not due(now, month) then return end
		local s = clean(ctx.state:get())
		if ctx.state:broken() then return end
		local changed, busy = false, false
		for _, k in ipairs(kinds.LIST) do
			local rec, c, b = look(ctx, k, s.kinds, month, now)
			s.kinds[k.id] = rec
			changed, busy = changed or c, busy or b
		end
		remember(ctx, s, month, now, busy)
		if changed then ctx.state:set(s) end
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name == ARRIVE then
			-- (cargo's arrivals have the same name)
			if id == "SimPersonSystem" then arrive(ctx, param) end
			return nil
		end
		if name ~= CHOOSE and name ~= SEEN and name ~= LOOK and not TESTS[name] then return nil end
		if TESTS[name] and not switch.on(ctx) then
			switch.refuse(name)
			return nil
		end
		param = type(param) == "table" and param or {}
		local k = kinds.byId[param.kind or kinds.LIST[1].id]
		local now = engine.gameTime()
		local month = now and world.month(now)
		if not k or month == nil then return nil end
		local s = clean(ctx.state:get())
		if ctx.state:broken() then return nil end
		local rec, why = s.kinds[k.id], nil
		if name == SEEN or name == LOOK then
			if name == SEEN then rec = seen(ctx, rec) else rec = lookAgain(rec) end
			if not rec then return nil end
			ctx.state:set(s)
			return true
		end
		if name == CHOOSE then rec = choose(ctx, k, rec, param) else rec, why = tests[name](k, rec, param, month, s.kinds) end
		if not rec then
			ctx.log.info(name .. ": not done" .. (why and ", " .. why or ""))
			return nil
		end
		s.kinds[k.id] = rec
		L.month, E.month = nil, nil
		ctx.state:set(s)
		if why == nil and name ~= CHOOSE then ctx.log.info(name .. ": done") end
		return true
	end,
}

------------------------------------------------------------------------
-- the GUI script: the build menu's item and the offers' windows
------------------------------------------------------------------------

local function recordOf(ctx, k)
	local s = ctx.gameState:get()
	return logic.clean(type(s) == "table" and type(s.kinds) == "table" and s.kinds[k.id] or nil)
end

-- a reason in the player's language
local function reason(k, name, town)
	local key = words.key(k.id, name)
	return text.fill(text.runtime(F.id, key, words.runtime[key], text.language()), town or "")
end

local BUILDER = { [placing.CREATE] = true, [placing.PREPARE] = true, [placing.APPLY] = true }

-- what the offer's window shows; sample: a test view (papers.lua TEST), made
-- up but for the settings. Main thread only
local function offerNow(ctx, k, rec, sample)
	local lang = text.language()
	local date, falls, free, factor
	if sample then
		rec = papers.sampleOffer(k, sample)
		date, falls, free = { y = k.tuning.offerFrom, m = 3, d = 1 }, sample.still ~= true, sample.free == true
		-- (a view of the materials in a game that needs none: the tuning's own)
		factor = world.free(k) and 1 or nil
	else
		local d = logic.ym(rec.offered)
		date, falls, free = { y = d.y, m = d.m, d = 1 }, rec.falls, world.free(k)
		if falls == nil then falls = world.falls(rec.town) end
	end
	return papers.offer(k, rec, {
		lang = lang, title = text.get("aom_window", "extra_title", tabs.UI.extra_title, lang), date = world.dateText(date),
		free = free, falls = falls ~= false, tab = live.tabThere(ctx), materials = not free and world.materials(k, factor) or nil,
	})
end

-- the offers' windows as the GUI script knows them, for the readout: by
-- kind { open, shown, test }
local function windowOf(k)
	local S = perf.shared()
	S.expoWindows = type(S.expoWindows) == "table" and S.expoWindows or {}
	S.expoWindows[k.id] = S.expoWindows[k.id] or { open = false }
	return S.expoWindows[k.id]
end

local function shownKey(k, rec) return k.id .. ":" .. tostring(rec.n or 1) end
local second = clock.ticker(1, 60)

F.gui = {
	-- as the heritage train's petition (heritage_train.lua): SHOW every
	-- second, the game paused too, while an offer waits or its window is open
	update = function(ctx)
		if not second() then return end
		for _, k in ipairs(kinds.LIST) do
			local rec, open = recordOf(ctx, k), windowOf(k).open
			local waits = papers.waits(rec)
			if waits or open then
				local g = waits and ctx.guiState:get()
				local due = waits and (rec.seen ~= true or not live.tabThere(ctx)) and not (type(g.offers) == "table" and g.offers[shownKey(k, rec)])
				pcall(function() api.gui.fireReactEvent(papers.SHOW, { kind = k.id, due = due, open = open, devTests = switch.gameOn(ctx) }) end)
			end
		end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if BUILDER[name] then
			return placing.answer(name, param, function(k) return recordOf(ctx, k) end, reason)
		end
		local k = type(param) == "table" and kinds.byId[param.kind]
		if not k then return nil end
		if name == papers.READ then
			local rec, w = recordOf(ctx, k), windowOf(k)
			local sample = param.sample and (type(param.sample) == "table" and param.sample or {}) or nil
			if not sample and not papers.waits(rec) then return { none = true } end
			local shown = offerNow(ctx, k, rec, sample)
			if w.open then w.shown = shown end
			return shown
		end
		if name == papers.STATE then
			local w = windowOf(k)
			w.open, w.test, w.shown = param.open == true, param.test, nil
			local rec = recordOf(ctx, k)
			if param.open == true and not param.test and papers.waits(rec) then
				local g = ctx.guiState:get()
				g.offers = type(g.offers) == "table" and g.offers or {}
				g.offers[shownKey(k, rec)] = true
				ctx.guiState:set(g)
			end
			return nil
		end
		if name ~= PLACE_STATUS then return nil end
		local why = placing.refusal(k, recordOf(ctx, k))
		return { reason = why and reason(k, why) or nil }
	end,
}

return F
