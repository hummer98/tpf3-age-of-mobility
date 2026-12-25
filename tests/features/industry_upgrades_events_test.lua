-- industry_upgrades' events (the plan of 2026-12-14, U1-U10): every
-- operation on the upgrades - a request taken (the player's, or AoM's own
-- when pollution factors are off), a request refused (by a short code, one
-- for each refusal's line), a rebuild's result (built, no effect, given
-- up, not sent) and the switch-off - kept in the slice's `recent` (the
-- last RECENT_MAX, numbered by `seq`) for the telemetry recorder, which
-- reads them once a game month. Nothing the player sees changes.
local T = ...

local f = T.feature("industry_upgrades")
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"

local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local CHEM = H.CHEM
local ALL = { "emission_factors", "industry_upgrades" }
local MODULES = { "hummer_age_of_mobility::/features/industry_upgrades/world.lua" }
local FARM = "industries/farm/farm.con"

local realTime = os.time
local clock = 1000
local function tick(s) clock = clock + (s or 1) end
local function withClock(fn)
	os.time = function() return clock end
	local ok, err = pcall(fn)
	os.time = realTime
	if not ok then error(err, 0) end
end

local function update(w) T.worker(ALL, w, { modules = MODULES }).update(nil, w.state, 1) end
local function apply(w, c, kind, step)
	T.worker(ALL, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY,
		{ construction = c, kind = kind, step = step })
end
local function slice(w) return w.state.data and w.state.data.f.industry_upgrades or nil end
local function setBank(w, con, years)
	local sl = slice(w)
	sl.bank = sl.bank or {}
	sl.bank[tostring(con)] = { years = years, seed = con * 10 }
end
local function events(w) return (slice(w) or {}).recent or {} end
local function last(w) local r = events(w); return r[#r] end
local function count(w) return #events(w) end

-- the slice but for the events, as plain text (sorted keys): what a
-- refusal must leave as it was
local function dump(v, seen)
	if type(v) ~= "table" then return tostring(v) end
	seen = seen or {}
	if seen[v] then return "<cycle>" end
	seen[v] = true
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local out = {}
	for _, k in ipairs(keys) do
		if k ~= "recent" and k ~= "seq" then out[#out + 1] = tostring(k) .. "=" .. dump(v[k], seen) end
	end
	return "{" .. table.concat(out, ",") .. "}"
end

------------------------------------------------------------------------
-- U1, U2: a request and its rebuild
------------------------------------------------------------------------

T.test("events U1: the player's request (ask) and its rebuild (built) - kind, steps, ids, cost, the ask's number", function()
	withClock(function()
		local w = H.world2()
		w.gameTime = 250
		w.industry(500, 400, 0)
		update(w)
		T.eq(count(w), 0, "the monthly pass is no event")
		apply(w, 400, "pollution", 1)
		local cost = slice(w).jobs["400"].cost
		T.truthy(cost > 0)
		T.eq(count(w), 1)
		local a = last(w)
		T.eq(a.n, 1); T.eq(a.k, "ask"); T.eq(a.by, "player")
		T.eq(a.kind, "pollution"); T.eq(a.from, 0); T.eq(a.to, 1)
		T.eq(a.r, "pollution 0->1")
		T.eq(a.e, 500); T.eq(a.c, 400)
		T.eq(a.cost, cost)
		T.eq(a.name, "e500")
		T.eq(a.t, 250); T.eq(a.month, 2)
		T.eq(a.why, nil); T.eq(a.replaced, nil); T.eq(a.town, nil)
		T.eq(slice(w).seq, 1)
		tick(); update(w)
		T.eq(#w.rebuilds, 1)
		T.eq(count(w), 1, "sending the rebuild is no event")
		w.build()
		tick(); update(w)
		T.eq(count(w), 2)
		local b = last(w)
		T.eq(b.n, 2); T.eq(b.k, "built"); T.eq(b.by, "player")
		T.eq(b.kind, "pollution"); T.eq(b.from, 0); T.eq(b.to, 1); T.eq(b.r, "pollution 0->1")
		T.eq(b.e, 500); T.eq(b.e0, nil, "the same industry"); T.eq(b.c, 400)
		T.eq(b.cost, cost); T.eq(w.journal[#w.journal], -cost, "billed as before")
		-- the bill ring (U2 of the statistics tab's plan): the fitting cost,
		-- no carrier, in the column it was sent in
		local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
		local r = w.state.data.core.ring
		local sent = 0
		for _, a in ipairs(w.journal) do sent = sent + a end
		T.eq(ring.at(r, ring.column(w.gameTime, ring.monthMs()), "OTHER", "upgrades"), -cost)
		T.eq(ring.sum(r, 0, 20), sent, "the ring's sum = what was booked")
		T.eq(b.ask, 1, "the ask it answers")
		T.eq(b.used, nil); T.eq(b.cut, nil); T.eq(b.why, nil)
		T.eq(slice(w).seq, 2)
	end)
end)

T.test("events U1: a rebuild to a new construction and industry - e the new industry, e0 the old, c the new construction", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 1)
		update(w)
		apply(w, 400, "pollution", 2)
		tick(); update(w)
		w.build(900, 800)
		tick(); update(w)
		local b = last(w)
		T.eq(b.k, "built")
		T.eq(b.e, 900); T.eq(b.e0, 500); T.eq(b.c, 800)
	end)
end)

T.test("events U2: removing (to 0) costs nothing; the boost's level up spends trade volume (used), its level down cuts it (cut)", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 2)
		update(w)
		apply(w, 400, "pollution", 0)
		T.eq(last(w).to, 0); T.eq(last(w).from, 2); T.eq(last(w).cost, 0)
		T.eq(last(w).r, "pollution 2->0")
		tick(); update(w)
		w.build()
		tick(); update(w)
		T.eq(last(w).k, "built"); T.eq(last(w).cost, 0); T.eq(last(w).to, 0)
	end)
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		setBank(w, 400, 2)
		apply(w, 400, "boost", 1)
		T.eq(last(w).k, "ask"); T.eq(last(w).kind, "boost"); T.eq(last(w).cost, boost.cost(1, 1, CHEM))
		tick(); update(w)
		w.build()
		tick(); update(w)
		T.eq(last(w).k, "built"); T.eq(last(w).r, "boost 0->1")
		T.eq(last(w).used, 0.5, "bank.need(0, 1)")
		T.eq(last(w).cut, nil)
		T.near(slice(w).bank["400"].years, 1.5, 1e-9, "spent as before")
	end)
	-- a level down whose next level is not out yet: the bank cut with it
	-- (1915: level 3 from 1920)
	withClock(function()
		local w = H.world2()
		w.year = 1915
		w.industry(500, 400, 0, { boost = 3 })
		update(w)
		setBank(w, 400, 0.5)
		apply(w, 400, "boost", 2)
		T.eq(last(w).cost, 0)
		tick(); update(w)
		w.build()
		tick(); update(w)
		T.eq(last(w).k, "built"); T.eq(last(w).r, "boost 3->2")
		T.near(last(w).cut, 0.5, 1e-9)
		T.eq(last(w).used, nil)
		T.eq(w.logsWith("trade volume cut to 0.00 years with the level down (0.50 over)"), 1, "the line as before")
	end)
end)

------------------------------------------------------------------------
-- U3: refusals, one code each
------------------------------------------------------------------------

T.test("events U3: every refusal is one refuse event with its code (r: 'kind from->to: code'); nothing else in the slice changes", function()
	withClock(function()
		local function refused(w, c, kind, step, why, line)
			local before = dump(slice(w))
			local n = count(w)
			apply(w, c, kind, step)
			T.eq(count(w), n + 1, why)
			local e = last(w)
			T.eq(e.k, "refuse", why); T.eq(e.by, "player", why); T.eq(e.why, why)
			T.eq(e.kind, kind, why); T.eq(e.to, step, why); T.eq(e.c, c, why)
			T.eq(e.r, kind .. " " .. tostring(e.from) .. "->" .. step .. ": " .. why)
			T.eq(dump(slice(w)), before, why .. ": the slice as it was")
			if line then T.eq(w.logsWith(line), 1, why .. ": the line as before") end
			return e
		end
		local w = H.world2()
		-- level 2 out, level 3 not (level 2 from 1930, D-20261215-01)
		w.year = 1935
		w.industry(500, 400, 1)
		w.industry(510, 410, 0, { fileName = "other.con" })
		w.industry(520, 420, 0, { inputOff = true })
		w.industry(530, 430, 0)
		w.industry(540, 440, 2)
		w.industry(600, 590, 0, { fileName = FARM })
		update(w)
		refused(w, 999, "pollution", 1, "gone", "no such industry")
		T.eq(last(w).e, nil); T.eq(last(w).from, 0)
		refused(w, 410, "pollution", 1, "not_wrapped", "industry not wrapped")
		local e = refused(w, 420, "pollution", 1, "input_off", "its input is off")
		T.eq(e.e, 520); T.eq(e.name, "e520")
		refused(w, 400, "pollution", 1, "already", "already fitted")
		refused(w, 400, "pollution", 3, "not_yet", "step 3 not available before 1950")
		refused(w, 430, "pollution", 2, "one_step", "one step at a time (fitted 0)")
		refused(w, 430, "boost", 1, "trade_volume", "not enough shipped: 0.00 of 0.50 years")
		-- the map makes no food: the farm's boost
		refused(w, 590, "boost", 1, "unmade", "no industry on the map makes")
		-- the wrapper could not build it (too many stocks)
		local real = recipe.MAX_STOCKS
		recipe.MAX_STOCKS = 4
		w.year = 1960
		e = refused(w, 440, "pollution", 3, "plan", "too many stocks")
		recipe.MAX_STOCKS = real
		T.truthy(type(e.whyText) == "string" and #e.whyText > 0 and #e.whyText <= 120, tostring(e.whyText))
		-- money short: the cost asked
		local realFinance = api.engine.util.finance
		api.engine.util.finance = { getPlayersBalance = function() return 100 end }
		local okP, errP = pcall(refused, w, 430, "pollution", 1, "poor", "not enough money (balance $100")
		api.engine.util.finance = realFinance
		if not okP then error(errP, 0) end
		T.eq(last(w).cost, pollution.cost(1, 1, CHEM))
		-- the stock test's rebuild of the same construction
		slice(w).stockTest = { construction = 430 }
		refused(w, 430, "pollution", 1, "stock_test", "the stock test's rebuild is under way")
		slice(w).stockTest = nil
		-- another kind waits; then its rebuild is under way
		apply(w, 430, "pollution", 1)
		T.eq(last(w).k, "ask")
		refused(w, 430, "boost", 1, "other_waiting", "another upgrade (pollution) waits for its rebuild")
		tick(); update(w)
		refused(w, 430, "pollution", 1, "under_way", "its rebuild is under way")
		-- pollution factors off
		w.modParams = { emission_factors = 1 }
		refused(w, 400, "pollution", 2, "factors_off", "pollution factors are off")
		-- the numbers: one after another, none twice
		for i, x in ipairs(events(w)) do T.eq(x.n, i) end
	end)
end)

T.test("events U3: a request with bad parameters is no event (only its line)", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, "pollution", 9)
		apply(w, "x", "pollution", 1)
		apply(w, 400, "nonsense", 1)
		T.eq(w.logsWith("bad parameters"), 3)
		T.eq(count(w), 0)
		T.eq(slice(w).seq, nil)
	end)
end)

------------------------------------------------------------------------
-- U4: AoM's own (pollution factors off)
------------------------------------------------------------------------

T.test("events U4: pollution factors off - the measure's removal is AoM's ask (by auto, why factors_off), its rebuild by auto too", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 2)
		update(w)
		w.modParams = { emission_factors = 1 }
		w.gameTime = 100
		tick(); update(w)
		local a = last(w)
		T.eq(a.k, "ask"); T.eq(a.by, "auto"); T.eq(a.why, "factors_off")
		T.eq(a.kind, "pollution"); T.eq(a.from, 2); T.eq(a.to, 0); T.eq(a.cost, 0)
		T.eq(a.e, 500); T.eq(a.c, 400); T.eq(a.r, "pollution 2->0")
		T.eq(w.logsWith("pollution factors off: the measure of e500"), 1)
		tick(); update(w)
		w.build()
		tick(); update(w)
		local b = last(w)
		T.eq(b.k, "built"); T.eq(b.by, "auto"); T.eq(b.ask, a.n); T.eq(b.cost, 0)
		-- once only: the next month has nothing fitted
		w.gameTime = 200
		tick(); update(w)
		T.eq(count(w), 2)
	end)
end)

------------------------------------------------------------------------
-- U5: the other results of a rebuild
------------------------------------------------------------------------

T.test("events U5: given up after 60 s (gaveup), not sent (unsent), built without its rule (noeffect), the cost not booked (built, why not_booked)", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, "pollution", 1)
		tick(); update(w)
		tick(61); update(w)
		T.eq(last(w).k, "gaveup"); T.eq(last(w).ask, 1); T.eq(last(w).by, "player")
		T.eq(last(w).r, "pollution 0->1"); T.eq(last(w).c, 400); T.eq(last(w).e, 500)
		T.eq(#w.journal, 0, "nothing charged")
	end)
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, "pollution", 1)
		local real = api.engine.util.proposal.createProposalReplaceConstruction
		api.engine.util.proposal.createProposalReplaceConstruction = function() error("collides") end
		tick(); update(w)
		api.engine.util.proposal.createProposalReplaceConstruction = real
		T.eq(w.logsWith("not sent"), 1)
		T.eq(last(w).k, "unsent"); T.eq(last(w).ask, 1); T.eq(last(w).to, 1)
		T.eq(slice(w).jobs["400"], nil)
	end)
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, "pollution", 1)
		tick(); update(w)
		w.industry(500, 400, 0, { seed = 4000 })
		w.components[400].CONSTRUCTION.params[pollution.PARAM_KEY] = pollution.paramValue(1)
		tick(); update(w)
		T.eq(last(w).k, "noeffect"); T.eq(last(w).cost, 0); T.eq(last(w).ask, 1)
		T.eq(#w.journal, 0)
	end)
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 0)
		update(w)
		apply(w, 400, "pollution", 1)
		tick(); update(w)
		w.build()
		local real = api.cmd.makeJournalBookAssetCmd
		api.cmd.makeJournalBookAssetCmd = function() error("no journal") end
		tick(); update(w)
		api.cmd.makeJournalBookAssetCmd = real
		T.eq(w.logsWith("cost not booked: "), 1)
		T.eq(last(w).k, "built"); T.eq(last(w).cost, 0); T.eq(last(w).why, "not_booked")
	end)
end)

------------------------------------------------------------------------
-- U6: a waiting request replaced
------------------------------------------------------------------------

T.test("events U6: a request not sent yet, asked again at another level of its kind: a second ask with the level it replaced", function()
	withClock(function()
		local w = H.world2()
		w.year = 1925
		w.industry(500, 400, 2)
		update(w)
		apply(w, 400, "pollution", 1)
		T.eq(last(w).replaced, nil)
		apply(w, 400, "pollution", 0)
		T.eq(count(w), 2)
		T.eq(last(w).k, "ask"); T.eq(last(w).to, 0); T.eq(last(w).replaced, 1); T.eq(last(w).replacedAsk, 1)
		T.eq(slice(w).jobs["400"].step, 0, "the job replaced as before")
		tick(); update(w)
		w.build()
		tick(); update(w)
		T.eq(last(w).k, "built"); T.eq(last(w).ask, 2, "the answer to the second")
		T.eq(#w.rebuilds, 1)
	end)
end)

------------------------------------------------------------------------
-- U7, U8: the cap, the numbers, switching off
------------------------------------------------------------------------

T.test("events U7: at most 48 kept, the oldest go first; the numbers go on", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 1)
		update(w)
		for _ = 1, 60 do apply(w, 400, "pollution", 1) end
		T.eq(count(w), 48)
		T.eq(events(w)[1].n, 13)
		T.eq(events(w)[48].n, 60)
		for i, x in ipairs(events(w)) do T.eq(x.n, 12 + i) end
		T.eq(slice(w).seq, 60)
	end)
end)

T.test("events U8: switched off - one off event (count, failed, by auto), recent, seq and the bank kept; switched on again the numbers go on", function()
	withClock(function()
		local w = H.world2()
		w.industry(500, 400, 1)
		w.industry(510, 410, 2)
		update(w)
		setBank(w, 400, 1.25)
		apply(w, 400, "pollution", 1) -- refused: already
		T.eq(slice(w).seq, 1)
		w.modParams = { industry_upgrades = 1 }
		tick(); update(w)
		T.eq(w.logsWith("switched off: 2 fitted industries rebuilt"), 1)
		local s = slice(w)
		T.eq(#s.recent, 2)
		T.eq(s.recent[1].k, "refuse")
		local off = s.recent[2]
		T.eq(off.n, 2); T.eq(off.k, "off"); T.eq(off.by, "auto")
		T.eq(off.count, 2); T.eq(off.failed, 0); T.eq(off.dropped, 0)
		T.eq(s.seq, 2)
		T.near(s.bank["400"].years, 1.25, 1e-9, "the bank kept")
		T.eq(next(s.jobs), nil); T.eq(next(s.known), nil)
		-- on again
		w.modParams = {}
		w.rebuilds = {}
		tick(); update(w)
		apply(w, 400, "pollution", 3)
		T.eq(last(w).n, 3, "numbered on, not from 1")
		local seen = {}
		for _, x in ipairs(events(w)) do
			T.eq(seen[x.n], nil, "n " .. x.n .. " once")
			seen[x.n] = true
		end
	end)
end)

------------------------------------------------------------------------
-- U10: an unreadable state
------------------------------------------------------------------------

T.test("events U10: an unreadable state - the request writes nothing", function()
	local set = 0
	local ctx = { state = { get = function() return {} end, broken = function() return true end, set = function() set = set + 1 end },
		log = { info = function() end, warn = function() end }, isOn = function() return true end, options = { enabled = true } }
	f.gameScript.handleEvent(ctx, nil, "", view.EV_APPLY, { construction = 400, kind = "pollution", step = 1 })
	T.eq(set, 0)
end)
