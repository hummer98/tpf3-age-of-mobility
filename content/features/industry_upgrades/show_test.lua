-- A test event, sent by hand only (an outside tool's `event`, a react
-- event): open an industry's window and scroll it to the upgrades' cards
-- (card.script.lua, order 27), so a frame taken by an automated in-game
-- test (e2e) shows them. They sit under the vanilla cards, out of the
-- window's first view, and an e2e test sends no clicks, keys or drags
-- (D-20261117-35): without this the boost's rows could not be taken
-- (aom_e2e_20261121/r3, 2026-11-21).
--   industry_window.show { industry = <id or part of a name>, card = "upgrades" | "top" | "boost_end" }
-- The id may be the industry's entity or its construction's; a string
-- that is not a number is looked for in the industries' names (case
-- ignored, the lowest id of several). card: "upgrades" (the default)
-- scrolls to the AoM cards, "top" only opens the window and asks no
-- scroll (where an open window's scroll ends up is not checked in game),
-- "boost_end" scrolls to the bottom of the output boost's card (its buy
-- section, which "upgrades" leaves below the window at the medium and
-- large font sizes, as its top is kept in view: aom_e2e, 2026-11-23) and
-- not back up; an industry without that card is answered "no card".
-- Only with the development test tools on (dev_tests/switch.lua).
--
-- Who does what, in the react side's main Lua state:
-- - the AoM button (aom_window/window.script.lua), always mounted, takes
--   the event (M.show): the id is read and the window opened in a join (the
--   main thread: engine reads and base's "selectEntity" with stack =
--   true, as base's statistics and line windows open an entity's window,
--   so the other windows and the tools stay), and it keeps one job;
-- - aom_window's TICK (every 2 s) makes the button fire M.EV_SCROLL for
--   the job (M.tick) until the card answers M.EV_DONE (M.done), or gives
--   up after M.MAX_TICKS. Fired again each time because the card is mounted
--   only once the window is open, a frame or more after the join, and may
--   be mounted again (a new window);
-- - the card (card.script.lua) hears M.EV_SCROLL for its industry, puts
--   node refs on its first heading and its last card, and once they are
--   laid out asks the last card, then the heading, to be made visible
--   (base's node method ensureVisible, as base's tile lists do on a
--   gamepad focus: gui/main/tile_list_react_util.tl). The scroll area
--   moves no more than it must: the last card first brings the bottom of
--   the AoM cards into view, the heading after it the top, so a block
--   taller than the view starts at its top, a shorter one is all in view.
--   For "boost_end" the one ref goes on the boost's card, and only it is
--   made visible: its bottom comes into view and stays.
-- Events, not a shared table: the button's and the card's recipe scripts
-- share nothing but react's events (no reliance on one Lua state).
-- No player-visible text or widget: the refs go on only while a job runs.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

M.EV = "industry_window.show"
-- button -> card: { seq, industry, card }; card -> button: { seq, industry, result, why }
M.EV_SCROLL = "industry_window.scroll"
M.EV_DONE = "industry_window.done"
M.CARDS = { upgrades = true, top = true, boost_end = true }
M.CARD_LIST = "upgrades, top, boost_end"
-- the card asks the card side takes (top asks none)
local SCROLLS = { upgrades = true, boost_end = true }
-- the output boost's card (view.lua: its id is the kind's, boost.lua)
M.BOOST_CARD = "boost"
M.DEFAULT_CARD = "upgrades"
-- TICKs (2 s each) the button waits for the card's answer
M.MAX_TICKS = 5
-- the card's frames: wait for the layout after the refs went on, between
-- the two scrolls, and at most for its first read
M.SETTLE_STEPS = 3
M.MAX_WAIT_STEPS = 600
-- a name looked for: no more than this many characters
local MAX_QUERY = 64

local function say(msg)
	local f = log and log.message or print
	pcall(f, "[AgeOfMobility] industry_window: " .. msg)
end
M.say = say

-- the event's params as asked: { query = number | string, card } or nil
-- and why
function M.request(p)
	if type(p) ~= "table" then return nil, "no params (industry, card)" end
	local card = p.card == nil and M.DEFAULT_CARD or p.card
	if type(card) ~= "string" or not M.CARDS[card] then
		return nil, "unknown card " .. tostring(card):sub(1, 32) .. " (known: " .. M.CARD_LIST .. ")"
	end
	local q = p.industry
	if type(q) == "string" then
		local n = tonumber(q)
		if n then q = n else
			q = q:match("^%s*(.-)%s*$")
			if q == "" then return nil, "no industry given" end
			q = q:sub(1, MAX_QUERY)
		end
	end
	if type(q) == "number" then
		if q ~= q or q < 0 or q % 1 ~= 0 then return nil, "not an id: " .. tostring(q) end
	elseif type(q) ~= "string" then
		return nil, "no industry given"
	end
	return { query = q, card = card }
end

local function comp(entity, kind)
	if kind == nil then return nil end
	return engine.getComp(entity, kind)
end

local function types()
	return type(api) == "table" and type(api.type) == "table" and api.type.ComponentType or nil
end

-- the construction an industry is part of (-1 / nil: none)
local function constructionOf(industry)
	local ok, c = pcall(function()
		return api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(industry)
	end)
	if ok and type(c) == "number" and c >= 0 then return c end
	return nil
end

-- the industry's name as its window's title shows it: the construction's
-- (base renames the construction of a subconstruction, view_manager_util)
local function nameOf(industry)
	local con = constructionOf(industry)
	return engine.nameOf(con or industry), con
end

-- main thread (engine reads). The industry entity the query names, its
-- name and a note, or nil and why.
function M.resolve(q)
	local CT = types()
	if not CT then return nil, "no game API" end
	if type(q) == "number" then
		if not engine.exists(q) then return nil, "no entity " .. q end
		if comp(q, CT.INDUSTRY) then return q, (nameOf(q)) end
		local con = comp(q, CT.CONSTRUCTION)
		if con then
			for _, sub in ipairs(engine.vec(con.subconstructions)) do
				if comp(sub, CT.INDUSTRY) then return sub, engine.nameOf(q), "construction " .. q end
			end
			return nil, "construction " .. q .. " holds no industry"
		end
		return nil, "entity " .. q .. " is not an industry or an industry's construction"
	end
	local ok, list = pcall(engine.entitiesWith, CT.INDUSTRY)
	if not ok or type(list) ~= "table" then return nil, "the industries could not be listed: " .. tostring(list) end
	local want = q:lower()
	local found, foundName, n = nil, nil, 0
	for _, e in ipairs(list) do
		local name = nameOf(e)
		if type(name) == "string" and name:lower():find(want, 1, true) then
			n = n + 1
			if found == nil or e < found then found, foundName = e, name end
		end
	end
	if not found then return nil, "no industry named like \"" .. q .. "\"" end
	return found, foundName, n > 1 and (n .. " named like \"" .. q .. "\", the lowest id taken") or nil
end

-- the button's job (one at a time: a new event replaces it) and the
-- number of the last one
local job = nil
local seq = 0

-- guiOn / refuse: the development test tools' switch (dev_tests/switch.lua).
-- react: base's react module. Returns whether a job was started.
function M.show(react, devTests, p)
	if not devTests.guiOn() then
		devTests.refuse(M.EV)
		return false
	end
	local req, why = M.request(p)
	if not req then
		say("show ignored: " .. why)
		return false
	end
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			local entity, name, note = M.resolve(req.query)
			if not entity then
				say("industry not found: " .. tostring(name))
				return
			end
			seq = seq + 1
			-- base's open (view_manager.tl): stack = true, as base's
			-- statistics and line windows (statistic_vehicles.tl,
			-- entity_window_util.tl). false would close every unpinned
			-- window and clear every tool (closeAll), the forbidden
			-- close-all. It may still decline (entity windows switched off),
			-- which only the card's silence tells
			react.fireEvent(nil, "selectEntity", { entity = entity, stack = true })
			-- top: the window opened, no scroll asked
			job = req.card ~= "top" and { seq = seq, industry = entity, card = req.card, ticks = 0 } or nil
			say("opening industry " .. entity .. " (" .. tostring(name) .. ")" .. (note and (", " .. note) or "") ..
				", card " .. req.card .. (req.card == "top" and " (no scroll asked)" or ""))
		end)
		if not ok then say("show failed: " .. tostring(err)) end
	end, "industry_window.show")
	return true
end

-- aom_window's TICK: the job's scroll asked again, until the card answers
function M.tick(react)
	if not job then return end
	job.ticks = job.ticks + 1
	if job.ticks > M.MAX_TICKS then
		say("card not found: " .. job.card .. " of industry " .. job.industry ..
			" (no answer from the AoM card in " .. (2 * M.MAX_TICKS) .. " s: the window did not open, industry_upgrades is off, or the card failed)")
		job = nil
		return
	end
	-- from the main thread after this event's handlers, as the open in
	-- M.show (not an event fired inside another's handler)
	local p = { seq = job.seq, industry = job.industry, card = job.card }
	react.enqueueJoin(function()
		local ok, err = pcall(react.fireEvent, nil, M.EV_SCROLL, p)
		if not ok then say("scroll not asked: " .. tostring(err)) end
	end, "industry_window.scroll")
end

-- the card's answer: the job is over (the card logged its result)
function M.done(p)
	if job and type(p) == "table" and p.seq == job.seq then job = nil end
end

-- the card's side: whether an EV_SCROLL is for this card (entity) and new
-- to it (last: the card's job, nil for none)
function M.forCard(p, entity, last)
	if type(p) ~= "table" or p.industry == nil or tonumber(p.industry) ~= tonumber(entity) then return false end
	if not SCROLLS[p.card] or type(p.seq) ~= "number" then return false end
	return not (type(last) == "table" and last.seq == p.seq)
end

-- the card's model has cards to show (view.lua: { cards = { ... } })
function M.hasCards(m)
	return type(m) == "table" and type(m.cards) == "table" and #m.cards > 0
end

-- the index in m.cards of the card the "last" ref goes on (j: the card's
-- job): the last card, or for boost_end the boost's card (nil: none)
function M.lastIndex(j, m)
	if not M.hasCards(m) then return nil end
	if type(j) == "table" and j.card == "boost_end" then
		for i, c in ipairs(m.cards) do
			if type(c) == "table" and c.id == M.BOOST_CARD then return i end
		end
		return nil
	end
	return #m.cards
end

-- whether the card's render puts the refs on now (j: the card's job)
function M.attach(j, m, refs)
	return type(j) == "table" and not j.done and M.lastIndex(j, m) ~= nil and type(refs) == "table" and refs.head ~= nil and refs.last ~= nil
end

-- base's node behind a ref made visible in its scroll area
local function ensure(ref)
	local node = ref:get()
	if node == nil then error("its node is not made") end
	node:ensureVisible()
end

-- the card's job over: its line and the answer to the button, from the
-- main thread (no game call in a step)
local function finish(react, j, entity, result, line, ended)
	j.done = true
	react.enqueueJoin(function()
		say(line)
		pcall(react.fireEvent, nil, M.EV_DONE, { seq = j.seq, industry = entity, result = result })
		if ended then pcall(ended, j) end
	end, "industry_window.done")
end

-- one of the card's steps (react.onStep) while its job runs. j: the job
-- ({ seq, steps, attached, card }, changed in place), m: the card's model,
-- refs: { head, last } (react node refs) or nil where react has none,
-- ended(j): called from the join when the job is over (the card redraws
-- without the refs).
-- The scrolls go in joins: base's node methods from the main thread, as
-- a click or a focus change calls them.
function M.cardStep(react, j, entity, m, refs, ended)
	if type(j) ~= "table" or j.done then return end
	j.steps = (j.steps or 0) + 1
	local boostEnd = j.card == "boost_end"
	local what = (boostEnd and "boost card's end" or "upgrades") .. " of industry " .. tostring(entity)
	if not j.attached then
		if type(refs) ~= "table" or refs.head == nil or refs.last == nil then
			finish(react, j, entity, "failed", "scroll failed: " .. what .. " (no node refs in this react)", ended)
		elseif type(m) == "table" and type(m.cards) == "table" and #m.cards == 0 then
			finish(react, j, entity, "no card", "card not found: " .. what .. " (the industry shows no AoM card)", ended)
		elseif boostEnd and M.hasCards(m) and M.lastIndex(j, m) == nil then
			finish(react, j, entity, "no card", "card not found: " .. what .. " (the industry shows no output boost card)", ended)
		elseif j.steps > M.MAX_WAIT_STEPS then
			finish(react, j, entity, "no card", "card not found: " .. what .. " (the card had nothing to show in " .. M.MAX_WAIT_STEPS .. " frames)", ended)
		end
		return
	end
	j.laid = (j.laid or 0) + 1
	if boostEnd then
		-- the boost's card only, and no heading after it: its bottom stays
		if j.laid < M.SETTLE_STEPS then return end
		j.done = true
		react.enqueueJoin(function()
			local ok, err = pcall(ensure, refs.last)
			if ok then say("scrolled to the " .. what) else say("scroll failed: " .. what .. ": " .. tostring(err)) end
			pcall(react.fireEvent, nil, M.EV_DONE, { seq = j.seq, industry = entity, result = ok and "scrolled" or "failed" })
			if ended then pcall(ended, j) end
		end, "industry_window.scroll")
	elseif j.laid == M.SETTLE_STEPS then
		react.enqueueJoin(function()
			local ok, err = pcall(ensure, refs.last)
			j.lastErr = not ok and tostring(err) or nil
		end, "industry_window.scroll")
	elseif j.laid >= 2 * M.SETTLE_STEPS then
		j.done = true
		react.enqueueJoin(function()
			local ok, err = pcall(ensure, refs.head)
			local result = ok and "scrolled" or "failed"
			if ok then
				say("scrolled to the " .. what .. " (" .. #m.cards .. " cards" ..
					(j.lastErr and (", the last card's scroll failed: " .. j.lastErr) or "") .. ")")
			else
				say("scroll failed: " .. what .. ": " .. tostring(err))
			end
			pcall(react.fireEvent, nil, M.EV_DONE, { seq = j.seq, industry = entity, result = result })
			if ended then pcall(ended, j) end
		end, "industry_window.scroll")
	end
end

-- for tests
function M._job() return job end
function M._reset() job, seq = nil, 0 end

return M
