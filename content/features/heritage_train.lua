-- The heritage train: the first passenger train to run ten years on one
-- line. When it is sold or its leading vehicle replaced, its town asks for
-- it to be kept. The player pays for that and may place a display of it, or
-- goes through with the sale and loses the town's reputation.
--
-- The slice's phase goes watch -> named -> choice -> place, never back,
-- which is what makes it happen once a game:
--   watch   each train's months are counted, once a calendar month and
--           PER_UPDATE trains an update (heritage_train/logic.lua)
--   named   only the heritage train is looked at
--   choice  it was given up: what the player has to decide on is in
--           train and given. The petition's window asks (petition.lua,
--           petition_window.lua), once by itself, then from the AoM
--           window's era tab
--   place   a display is due: the build menu's item can be used
--           (heritage_train/place_tool.lua)
--   placed  it stands (built): its town's reputation recovers faster
--           (display/recovery.lua). Removed, it is due again
-- or choice -> forced: the sale was gone through with, nothing comes after
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/live.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local state = require "hummer_age_of_mobility::/core/state.lua"
local switch = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local choice = require "hummer_age_of_mobility::/features/heritage_train/display/choice.lua"
local logic = require "hummer_age_of_mobility::/features/heritage_train/logic.lua"
local petition = require "hummer_age_of_mobility::/features/heritage_train/petition.lua"
local placing = require "hummer_age_of_mobility::/features/heritage_train/placing.lua"
local recovery = require "hummer_age_of_mobility::/features/heritage_train/display/recovery.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local world = require "hummer_age_of_mobility::/features/heritage_train/world.lua"

local F = {}

F.id = "heritage_train"
F.name = { ja = "記念の列車", en = "Heritage train" }
F.description = {
	ja = table.concat({
		"同じ路線で最初に10年走った旅客列車を売却すると、町で署名運動が起きます。",
		"お金を払って列車を保存するか、売却を強行するかを選びます。",
		"保存すると、記念展示を1つ設置できます。強行すると、町の評判が0%になります。",
	}, "\n"),
	en = table.concat({
		"Selling the first passenger train to run 10 years",
		"on the same line starts a petition in a town.",
		"You can pay to preserve the train or go through with the sale.",
		"Preserving it lets you place one heritage display.",
		"Going through with the sale drops your reputation in the town to 0%.",
	}, "\n"),
}
F.defaultEnabled = true
-- the display's name and description, in the build menu and on the building:
-- in the game's own catalogue, which its .con is read with
F.strings = {
	place_name = { ja = "記念展示", en = "Heritage display" },
	place_desc = {
		ja = "10年以上走り続けた列車の記念展示です。最寄りの町は、評判が1.5倍の速さで回復し、経験値が5%増えます。",
		en = "A heritage display of a train that ran for 10 years or more. In the nearest town, your reputation recovers 1.5 times as fast, and the town gains 5% more experience.",
	},
}
-- why the build menu's item cannot be used
F.runtimeStrings = {
	tip_none = { ja = "保存した列車がありません", en = "No train preserved yet" },
	tip_placed = { ja = "すでに設置しています", en = "Already placed" },
}
for k, t in pairs(petition.STRINGS) do F.runtimeStrings[k] = t end

-- test events (dev_tests)
local ADD_MONTHS = "heritage_train.add_months"
local RESET = "heritage_train.reset"
local PLACE = "heritage_train.place"
-- the build menu's item asks the GUI script (place_tool.script.lua)
local PLACE_STATUS = "heritage_train.place_status"
local POST_BUILD = "onPostBuildProposal"

-- trains read in one update. Twenty of them took 0.75 ms on average and up
-- to 5 ms (company_look.lua's, measured 2026-12-26), 1 ms is the limit
local PER_UPDATE = 5
-- calendar months the first train with ten years is waited for (finish)
local WAIT_MONTHS = 12
-- Updates of one worker between two readings of the save while it knows of
-- nothing to do: each copies all of AoM's state. Counted in updates, not in
-- game time, as a train can be sold while the game is paused
local AGAIN = 8
-- the same once the player had the train taken away by force: nothing comes
-- after it. Not never: a test event may have started over
local AGAIN_OVER = 600
-- a jump of the clock this long is a load
local JUMP_MS = 60 * 1000

-- This worker's: what the save held when last read (phase, month: the last
-- one done, id and rev of the heritage train, the display and when its town
-- gets its next bit of reputation), and the figures not saved
-- yet. Only to save work: whatever is decided is decided on the save
local L
local function forget() L = { calls = 0, n = 0, us = 0, maxUs = 0 } end
forget()

local function due(now, month)
	if L.now and (now < L.now or now - L.now > JUMP_MS) then L.phase = nil end
	L.now = now
	L.calls = L.calls + 1
	if L.phase == nil or L.calls >= (L.phase == "forced" and AGAIN_OVER or AGAIN) then return true end
	if L.phase == "watch" then return month ~= L.month end
	if L.phase == "named" then
		if month ~= nil and month ~= L.month then return true end
		local num, changes = world.revision(L.id)
		return num ~= L.num or changes ~= L.changes
	end
	if L.phase == "placed" then
		return L.nextAt ~= nil and now >= L.nextAt or recovery.look(L.entity) == "gone"
	end
	return false
end

local function remember(s)
	L.calls, L.phase, L.month = 0, s.phase, nil
	if s.phase == "watch" and s.todo == nil then L.month = s.month end
	if s.phase == "named" then
		L.id, L.month = s.train.id, s.train.counted
		L.num, L.changes = world.revision(L.id)
	end
	if s.phase == "placed" then
		L.entity = s.built.entity
		local at = tonumber(s.built.last)
		at = at and at + recovery.EVERY_MS
		-- overdue: its town could not be read. Asked again after AGAIN
		-- updates, not at every one
		L.nextAt = at and L.now and at > L.now and at or nil
	end
end

-- a month's look is over: the first train with ten years becomes the
-- heritage train. One that cannot be read, or whose town or line's name
-- cannot, is waited for (s.waits since s.waitsFrom), for WAIT_MONTHS at
-- most: its station may be gone for good, and nobody else would ever be
-- the heritage train. After that whoever can be read is taken, the one
-- waited for still asked first. Off its line it is not waited for at all:
-- the line may be deleted.
-- s.tried: how many were asked so far, PER_UPDATE an update
local function finish(ctx, s)
	local ripe = logic.ripe(s.next, s.waits)
	local from = s.tried or 0
	if not (ripe[1] and ripe[1].id == s.waits) then s.waitsFrom = nil end
	local over = s.waitsFrom ~= nil and s.month - s.waitsFrom >= WAIT_MONTHS
	for i = from + 1, math.min(#ripe, from + PER_UPDATE) do
		local e = ripe[i]
		local t = world.train(e.id)
		local unread = t == nil or not t.gone and #(t.parts or {}) == 0
		-- (nil: sold or its lead changed since it was read)
		local lead = not unread and not t.gone and logic.leadOf(e, t) or nil
		local place = lead and world.place(e.line)
		if place then
			-- (the unit's name only where the lead is at an end of the train:
			-- else it may be the one of an engine put in front of it)
			local mu = (t.parts[1] == lead or t.parts[#t.parts] == lead) and t.mu or nil
			s.train = { id = e.id, num = t.num or e.num, lead = lead.model, bought = lead.bought, parts = logic.packParts(t.parts),
				price = logic.price(t.parts, world.price), lineName = place.lineName, town = place.town, townName = place.townName, month = s.month,
				line = e.line, months = e.months, counted = s.month, mu = mu, name = world.nameOf({ model = lead.model, mu = mu }) }
			s.phase = "named"
			s.months, s.next, s.todo, s.tried, s.waits, s.waitsFrom = nil, nil, nil, nil, nil, nil
			ctx.log.info(string.format("the heritage train is %s (%s), line %s, town %s", tostring(e.id), lead.model, place.lineName, place.townName))
			return
		end
		if unread or lead and t.line == e.line then
			if not over then
				if e.id ~= s.waits or s.waitsFrom == nil then s.waits, s.waitsFrom = e.id, s.month end
				s.months, s.next, s.todo, s.tried = s.next, nil, nil, nil
				return
			end
		elseif e.id == s.waits then
			-- (s.waits stays until the end: the order goes by it)
			s.waitsFrom, over = nil, false
		end
	end
	if #ripe > from + PER_UPDATE then
		s.tried = from + PER_UPDATE
		return
	end
	if s.waitsFrom == nil then s.waits = nil end
	s.months, s.next, s.todo, s.tried = s.next, nil, nil, nil
end

-- returns whether s changed
local function watch(ctx, s, month)
	if s.todo == nil then
		if month == nil or month == s.month then return false end
		if s.month ~= nil then
			local ids = world.trains()
			if ids == nil then return false end
			s.todo, s.next = table.concat(ids, ","), ""
		end
		-- (the month the watching begins in is no month run)
		s.month = month
		return true
	end
	if s.todo == "" then
		finish(ctx, s)
		return true
	end
	local ids
	ids, s.todo = logic.take(s.todo, PER_UPDATE)
	local out = { s.next }
	for _, id in ipairs(ids) do
		local e = logic.month(logic.find(s.months, id), world.train(id))
		if e then out[#out + 1] = logic.pack(e) end
	end
	s.next = table.concat(out)
	return true
end

-- Whether the town's reputation falls, as the game script reads it: what the
-- window tells (s.falls). The GUI's own reading is not taken for it: were the
-- two to differ, every press would be refused. Read when the train is given
-- up and whenever the window asks (LOOK), not by the updates: without the
-- native call each reading copies the state of every town, and how often
-- one worker's turn comes goes by how many there are. Returns whether s
-- changed
local function told(s)
	if s.phase ~= "choice" or not petition.waits(s) then return false end
	local falls = world.falls(s.train.town)
	if falls == s.falls then return false end
	s.falls = falls
	return true
end

-- returns whether s changed
local function guard(ctx, s, month)
	local h = s.train
	local t = world.train(h.id)
	local fate = logic.fate(h, t)
	if fate == "changed" then
		h.num = t.num or h.num
		h.parts = logic.packParts(t.parts)
		h.price = logic.price(t.parts, world.price, h.price)
	end
	if fate ~= "sold" and fate ~= "replaced" then return logic.serve(h, t, month) or fate == "changed" end
	-- the vehicles as they were before, at today's prices; h.price only when
	-- one of them has none any more
	local before = logic.parts(h.parts)
	local price = world.infiniteMoney() and 0 or logic.price(before, world.price, h.price)
	-- chosen now and kept: it takes the vehicles' seats, which cannot be read
	-- any more once their mod is gone
	s.given = { how = fate, price = price, month = month, date = world.date(), display = choice.pick(before, h.lead, h.bought, choice.seats) }
	s.phase = "choice"
	told(s)
	ctx.log.info(string.format("the heritage train %s was given up (%s), price %s", tostring(h.id), fate, tostring(price)))
	if price == nil then ctx.log.warn("the heritage train's price could not be read") end
	return true
end

-- What the player pressed in the petition's window (s.ask, handleEvent),
-- looked at again now: the money may be gone, the town no longer (or only
-- now) lose its reputation. Then nothing is done, the window hears of it
-- (refusals) and shows how it stands. For the town only once (s.corrected):
-- the next press is done as the window said, or it might never end. Returns
-- whether s changed
local function answer(ctx, s)
	local ask = s.ask
	if not ask then return false end
	s.ask = nil
	local why
	if not petition.waits(s) then
		why = "no train in the save"
	elseif ask.how == "keep" then
		local price = petition.price(s)
		if not world.canPay(price) then
			why = "not enough money for " .. price
		elseif price > 0 and not world.pay(price) then
			why = "the payment did not go"
		else
			s.phase, s.given.paid = "place", price
			ctx.log.info("the heritage train is kept: paid " .. price .. ", a display is due")
		end
	else
		local falls, said = world.falls(s.train.town), ask.falls == true
		if falls ~= said and not s.corrected then
			s.falls, s.corrected = falls, true
			why = "the town's reputation " .. (falls and "would fall" or "would not fall") .. ", the window said otherwise"
		else
			-- (never more than the window said)
			falls = falls and said
			s.phase, s.given.fell = "forced", falls
			if falls and not world.takeReputation(s.train.town) then ctx.log.warn("the town's reputation could not be taken") end
			ctx.log.info("the sale was gone through with: the reputation in " .. s.train.townName .. (falls and " falls" or " does not fall"))
		end
	end
	if why then
		s.refusals = (tonumber(s.refusals) or 0) + 1
		ctx.log.info("the choice (" .. ask.how .. ") is not done: " .. why)
	end
	return true
end

-- The display is due: is there one on the map? Looked for, not only heard of
-- (POST_BUILD): a save may be made between the building and its being seen.
-- Of more than one only the first counts. Returns whether s changed
local function place(ctx, s, now)
	local there = placing.displays()
	local entity = there and there[1]
	if not entity then return false end
	s.phase, s.built = "placed", { entity = entity, last = now }
	local vehicles = placing.built(entity)
	ctx.log.info("the display stands: " .. tostring(entity) .. ", " .. placing.text(vehicles))
	if not vehicles then ctx.log.warn("the display has no vehicles in its params: they did not get through the build tool") end
	if #there > 1 then ctx.log.warn(#there .. " displays on the map, only " .. tostring(entity) .. " counts") end
	return true
end

-- returns whether s changed
local function placed(ctx, s, now)
	local b = s.built
	if recovery.look(b.entity) == "gone" then
		s.phase, s.built = "place", nil
		ctx.log.info("the display " .. tostring(b.entity) .. " was removed: it can be placed again")
		place(ctx, s, now)
		return true
	end
	local last, what, town, amount = recovery.tick(b.entity, b.last)
	if what == "gone" or last == b.last then return false end
	b.last = last
	if what == "sent" then b.sent = { town = town, amount = amount, at = last, n = (type(b.sent) == "table" and tonumber(b.sent.n) or 0) + 1 } end
	return true
end

-- this worker's figures into the slice, and the write to come timed: its
-- time is known at this worker's next update
local function figures(s, t0)
	local t1 = t0 and perf.now()
	if not t1 then return end
	L.last = t1 - t0
	L.n, L.us, L.maxUs = L.n + 1, L.us + L.last, math.max(L.maxUs, L.last)
	local f = type(s.look) == "table" and s.look or {}
	s.look = { n = (tonumber(f.n) or 0) + L.n, us = (tonumber(f.us) or 0) + L.us, maxUs = math.max(tonumber(f.maxUs) or 0, L.maxUs), lastUs = L.last }
	L.n, L.us, L.maxUs = 0, 0, 0
	L.wrote, state.timeWrite, state.writeUs = true, true, nil
end

local function wrote()
	if not L.wrote then return end
	L.wrote = nil
	local us = state.writeUs
	if us then L.us, L.maxUs = L.us + us, math.max(L.maxUs, L.last + us) end
end

F.gameScript = {
	events = { ADD_MONTHS, RESET, PLACE, PLACE_STATUS, POST_BUILD, placing.CREATE, placing.PREPARE, placing.APPLY,
		petition.CHOOSE, petition.SEEN, petition.LOOK, petition.READ, petition.STATE },
	stateVersion = 1,
	-- { phase, month (the calendar month last looked at), months (the
	--   trains' months, logic.lua), todo and next (a look under way: the ids
	--   left, the months so far), waits (the train with ten years that comes
	--   first, while it or its town cannot be read) and waitsFrom (the month
	--   that began in), tried (finish),
	--   train = { id, num, lead and bought (the leading vehicle), parts,
	--     price (the last read), lineName, town, townName, month (named in),
	--     line, months (on it so far), counted (the last month looked at) and
	--     left (it was on another line since: no more months) (logic.serve),
	--     mu (its multiple unit) and name (by then) },
	--   given = { how ("sold" / "replaced"), price (what keeping it costs),
	--     month, date = { y, m, d }, display = { lead, car, turned }
	--     (display/choice.lua), seen (the petition's window was closed: it
	--     does not open by itself again), paid or fell (what was chosen) },
	--   falls (whether the town's reputation would, as the window tells)
	--   (told), ask = { how ("keep" / "force"), falls } (pressed, not done
	--   yet), refusals (how many were not done) and corrected (one of them for
	--   what the window said of the town) (answer),
	--   built = { entity, last (the game time of the last bit of
	--     reputation), sent = { town, amount, at, n } (that bit) },
	--   look = { n, us, maxUs, lastUs } (the time of the updates that saved) }
	init = function(_ctx) return logic.fresh() end,
	update = function(ctx, _dt)
		wrote()
		local now = engine.gameTime()
		if now == nil then return end
		local month = world.month(now)
		if not due(now, month) then return end
		local t0 = perf.now()
		local s = logic.clean(ctx.state:get())
		if ctx.state:broken() then return end
		local changed = false
		if s.phase == "watch" then
			changed = watch(ctx, s, month)
		elseif s.phase == "named" then
			changed = guard(ctx, s, month)
		elseif s.phase == "choice" then
			changed = answer(ctx, s)
			-- (a save from before it was kept)
			if s.falls == nil then changed = told(s) or changed end
		elseif s.phase == "place" then
			changed = place(ctx, s, now)
		elseif s.phase == "placed" then
			changed = placed(ctx, s, now)
		end
		remember(s)
		if changed then
			figures(s, t0)
			ctx.state:set(s)
		end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == POST_BUILD then
			-- Many come, from the towns' building too: the state is read only
			-- for one that adds a display, or takes away the one this worker
			-- knows of. The updates would see both by themselves, but each
			-- worker only after AGAIN of its own
			local adds, removes = placing.changes(param)
			if not adds then
				if not removes or L.phase ~= nil and L.phase ~= "placed" then return nil end
				if L.entity and recovery.look(L.entity) ~= "gone" then return nil end
			end
			local s, now = logic.clean(ctx.state:get()), engine.gameTime()
			if ctx.state:broken() or now == nil then return nil end
			local changed = false
			if s.phase == "place" and adds then
				changed = place(ctx, s, now)
			elseif s.phase == "placed" and recovery.look(s.built.entity) == "gone" then
				changed = placed(ctx, s, now)
			end
			if changed then
				L.phase = nil
				ctx.state:set(s)
			end
			return nil
		end
		if name == petition.LOOK then
			local s = logic.clean(ctx.state:get())
			if ctx.state:broken() or not told(s) then return nil end
			ctx.state:set(s)
			return true
		end
		if name == petition.CHOOSE or name == petition.SEEN then
			if type(param) ~= "table" or name == petition.CHOOSE and not logic.HOW[param.how] then return nil end
			local s = logic.clean(ctx.state:get())
			if ctx.state:broken() or not petition.waits(s) then return nil end
			if name == petition.SEEN then
				-- (without the AoM window its tab cannot bring it back: it
				-- comes by itself after the next load)
				if s.given.seen or not live.tabThere(ctx) then return nil end
				s.given.seen = true
			else
				-- the first press counts, until it was looked at
				if s.ask then return nil end
				s.ask = { how = param.how, falls = param.falls == true }
				L.phase = nil
			end
			ctx.state:set(s)
			return true
		end
		if name ~= ADD_MONTHS and name ~= RESET and name ~= PLACE then return nil end
		if not switch.on(ctx) then
			switch.refuse(name)
			return nil
		end
		local s = logic.clean(ctx.state:get())
		if ctx.state:broken() then return nil end
		L.phase = nil
		if name == RESET then
			ctx.state:set(logic.fresh())
			ctx.log.info("reset: watching from the start")
			return true
		end
		param = type(param) == "table" and param or {}
		if name == PLACE then
			local display = type(param.lead) == "string" and { lead = param.lead, car = type(param.car) == "string" and param.car or nil, turned = param.turned == true }
				or logic.display(s)
			if not display then
				ctx.log.info("place: no lead given, and no train was kept")
				return nil
			end
			for _, model in ipairs({ display.lead, display.car }) do
				if not world.known(model) then
					ctx.log.info("place: no such model: " .. model)
					return nil
				end
			end
			s = { phase = "place", train = s.train, look = s.look, given = { how = "test", price = 0, display = display } }
			ctx.state:set(s)
			ctx.log.info("place: a display is due, " .. placing.text(display))
			return true
		end
		local id, add = tonumber(param.id), tonumber(param.months)
		-- a look under way has the train in next once it was read
		local where = logic.find(s.next, id) and "next" or "months"
		local e = s.phase == "watch" and add and logic.find(s[where], id)
		if not e then
			ctx.log.info("add_months: train " .. tostring(param.id) .. " is not being counted (phase " .. tostring(s.phase) .. ")")
			return nil
		end
		e.months = math.max(0, math.floor(e.months + add))
		s[where] = logic.replace(s[where], e)
		ctx.state:set(s)
		ctx.log.info("add_months: train " .. tostring(id) .. " has " .. e.months .. " months")
		return true
	end,
}

local function words()
	local lang, out = text.language(), {}
	for k, t in pairs(F.runtimeStrings) do out[k] = text.runtime(F.id, k, t, lang) end
	return out
end

local BUILDER = { [placing.CREATE] = true, [placing.PREPARE] = true, [placing.APPLY] = true }

-- what the petition's window shows now, and whether the reputation falls as
-- read here (the readout has both); main thread only
local function petitionNow(ctx, s)
	local lang, price = text.language(), petition.price(s)
	local own = world.falls(s.train.town)
	local falls = s.falls
	if falls == nil then falls = own end
	return petition.view(s, {
		lang = lang, font = live.fontSize(), money = world.moneyText(price, lang), enough = world.canPay(price), falls = falls, tab = live.tabThere(ctx),
		date = world.dateText(type(s.given.date) == "table" and s.given.date or {}),
		vehicle = world.nameOf({ model = s.train.lead, mu = s.train.mu, name = s.train.name }), picture = world.pictureOf({ model = s.train.lead }),
	}), own
end

-- the window as the GUI script knows it, for the readout: { open, shown,
-- falls (as the GUI script reads it) }
local function window()
	local S = perf.shared()
	if type(S.heritageWindow) ~= "table" then S.heritageWindow = { open = false } end
	return S.heritageWindow
end

local second = clock.ticker(1, 60)

F.gui = {
	-- By the application's time, not the game's: a train is sold while the
	-- game is paused too. SHOW every second while there is a choice to make
	-- (due: until the window has opened, it waits for AoM's other windows)
	-- and while it is open. It carries the test tools' switch as the AoM
	-- window's TICK does, which does not come while that is off
	update = function(ctx)
		if not second() then return end
		local s = logic.clean(ctx.gameState:get())
		local waits, open = petition.waits(s), window().open
		if not waits and not open then return end
		local due = waits and (s.given.seen ~= true or not live.tabThere(ctx)) and ctx.guiState:get().petitionShown ~= true
		pcall(function() api.gui.fireReactEvent(petition.SHOW, { due = due, open = open, devTests = switch.gameOn(ctx) }) end)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == petition.READ then
			local s = logic.clean(ctx.gameState:get())
			if not petition.waits(s) then return { none = true } end
			local w, shown, own = window(), petitionNow(ctx, s)
			w.falls = own
			if w.open then w.shown = shown end
			return shown
		end
		if name == petition.STATE then
			local open = type(param) == "table" and param.open == true
			perf.shared().heritageWindow = { open = open, falls = window().falls }
			if open then
				local g = ctx.guiState:get()
				g.petitionShown = true
				ctx.guiState:set(g)
			end
			return nil
		end
		if BUILDER[name] then
			return placing.answer(name, param, function() return logic.clean(ctx.gameState:get()).phase end, words)
		end
		if name ~= PLACE_STATUS then return nil end
		local s = logic.clean(ctx.gameState:get())
		local why = placing.refusal(s.phase)
		local display = not why and logic.display(s) or nil
		if not why and not display then why = "tip_none" end
		return { reason = why and words()[why] or nil, display = display }
	end,
}

return F
