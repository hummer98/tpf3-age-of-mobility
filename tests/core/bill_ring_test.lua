-- core/bill_ring.lua: AoM's own bookings by finance month column, carrier
-- and kind (U1 of the statistics tab's plan), and ctx.ring through the
-- dispatcher.
local T = ...
local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"

local function feature(id, gs, gui)
	return { id = id, name = { ja = id, en = id }, gameScript = gs or {}, gui = gui }
end

-- a game script of these features, all switched on
local function script(w, features)
	return T.dispatch.script(features, function()
		local o = {}
		for _, f in ipairs(features) do o[f.id] = { enabled = true } end
		return o, true
	end)
end

-- the mock's year is 1200 ms: a month column is 100 ms
local MONTH = 100

T.test("column: floor(gameTime / floor(year / 12)), as the finance table's month columns", function()
	local _w = T.mock.world()
	T.eq(ring.monthMs(), 100)
	T.eq(ring.column(0, 100), 0)
	T.eq(ring.column(99, 100), 0)
	T.eq(ring.column(100, 100), 1)
	T.eq(ring.column(1250, 100), 12)
	T.eq(ring.column(nil, 100), nil)
	T.eq(ring.column(5, nil), nil)
	T.eq(ring.column(5, 0), nil)
	-- a year of 730,500 ms (vanilla's): 60,875 a column
	api.util.getDefaultYearDuration = function() return 730500 end
	T.eq(ring.monthMs(), 60875)
	api.util.getDefaultYearDuration = function() error("not ready") end
	T.eq(ring.monthMs(), nil)
	T.eq(ring.nowColumn(), nil)
end)

T.test("U1 add: by column x carrier x kind; TRAM under ROAD; no carrier under OTHER", function()
	local r = ring.add(nil, 5, "RAIL", "crew", -100)
	r = ring.add(r, 5, "RAIL", "crew", -50)
	r = ring.add(r, 5, "TRAM", "aging", -7)
	r = ring.add(r, 5, "ROAD", "aging", -3)
	r = ring.add(r, 5, nil, "upgrades", -40)
	r = ring.add(r, 6, "ROAD", "subsidy", 25)
	T.eq(r.v, ring.VERSION)
	T.eq(r.start, 5)
	T.eq(r.cols["5"].RAIL.crew, -150)
	T.eq(r.cols["5"].ROAD.aging, -10, "the tram's in ROAD")
	T.eq(r.cols["5"].TRAM, nil)
	T.eq(r.cols["5"].OTHER.upgrades, -40)
	T.eq(r.cols["6"].ROAD.subsidy, 25, "an income stays positive")
	T.eq(ring.at(r, 5, "RAIL", "crew"), -150)
	T.eq(ring.at(r, 5, "TRAM", "aging"), -10, "TRAM reads ROAD's")
	T.eq(ring.at(r, 5, nil, "aging"), -10)
	T.eq(ring.at(r, 5), -200)
	T.eq(ring.at(r, 6), 25)
	T.eq(ring.at(r, 7), 0)
	T.eq(ring.sum(r, 5, 6), -175)
	T.eq(ring.sum(r, 5, 6, "ROAD"), 15)
end)

T.test("U1 add: 0, nil, NaN, a kind not a string add nothing and do not raise", function()
	local r, added = ring.add(nil, 1, "RAIL", "crew", 0)
	T.eq(r, nil); T.eq(added, false)
	r, added = ring.add(nil, 1, "RAIL", "crew", nil)
	T.eq(added, false)
	r, added = ring.add(nil, 1, "RAIL", "crew", 0 / 0)
	T.eq(added, false)
	r, added = ring.add(nil, nil, "RAIL", "crew", -5)
	T.eq(added, false)
	r, added = ring.add(nil, 1, "RAIL", nil, -5)
	T.eq(added, false)
	r, added = ring.add(nil, 1, "RAIL", "crew", "-5")
	T.eq(added, true, "a number in a string is a number")
	T.eq(r.cols["1"].RAIL.crew, -5)
	-- a ring of another shape (an older version) starts over
	r = ring.add({ v = ring.VERSION + 1, cols = { ["1"] = { RAIL = { crew = -999 } } } }, 2, "RAIL", "crew", -1)
	T.eq(r.cols["1"], nil); T.eq(r.cols["2"].RAIL.crew, -1)
	r = ring.add({ v = ring.VERSION, cols = "junk" }, 2, "RAIL", "crew", -1)
	T.eq(r.cols["2"].RAIL.crew, -1)
end)

T.test("U1 wrap: 13 columns kept; the 14th drops the oldest; a booking older than the ring is dropped", function()
	local r
	for col = 0, 12 do r = ring.add(r, col, "RAIL", "crew", -(col + 1)) end
	local n = 0
	for _ in pairs(r.cols) do n = n + 1 end
	T.eq(n, 13)
	T.eq(ring.at(r, 0), -1, "13 columns: the first still there")
	r = ring.add(r, 13, "RAIL", "crew", -14)
	n = 0
	for _ in pairs(r.cols) do n = n + 1 end
	T.eq(n, 13)
	T.eq(r.cols["0"], nil, "the oldest is gone")
	T.eq(ring.at(r, 1), -2)
	local _, added = ring.add(r, 1, "RAIL", "crew", -100)
	T.eq(added, true, "still inside the 13")
	_, added = ring.add(r, 0, "RAIL", "crew", -100)
	T.eq(added, false, "older than the 13 kept")
	T.eq(r.cols["0"], nil)
	-- a jump of years: everything before goes
	r = ring.add(r, 100, "ROAD", "aging", -1)
	n = 0
	for _ in pairs(r.cols) do n = n + 1 end
	T.eq(n, 1)
end)

T.test("U1 recent: the 12 whole columns before the column now, n < 12 while the ring is young", function()
	local r
	for col = 0, 12 do r = ring.add(r, col, "RAIL", "crew", -10) end
	r = ring.add(r, 12, "TRAM", "aging", -1)
	r = ring.add(r, 3, nil, "upgrades", -5)
	r = ring.add(r, 4, "WATER", "subsidy", 8)
	-- now in column 12: 0..11 are whole
	local res = ring.recent(r, 12)
	T.eq(res.n, 12); T.eq(res.from, 0); T.eq(res.to, 11)
	T.eq(ring.pick(res, "RAIL", "crew"), -120)
	T.eq(ring.pick(res, "ROAD", "aging"), 0, "the month under way is left out")
	T.eq(ring.pick(res, nil, "upgrades"), -5)
	T.eq(ring.pick(res, "OTHER"), -5)
	T.eq(ring.pick(res, "WATER", "subsidy"), 8)
	T.eq(res.kinds.crew, -120)
	T.eq(res.total, -120 - 5 + 8)
	-- in column 5 the ring (from column 0) has 5 whole months
	res = ring.recent(r, 5)
	T.eq(res.n, 5); T.eq(res.from, 0); T.eq(res.to, 4)
	T.eq(ring.pick(res, "RAIL", "crew"), -50)
	-- the column now alone: nothing whole, all 0, no raise
	res = ring.recent(r, 0)
	T.eq(res.n, 0); T.eq(res.total, 0); T.eq(ring.pick(res), 0)
	-- the finance table's count given: the same months as its rows
	res = ring.recent(r, 13, 4)
	T.eq(res.n, 4); T.eq(res.from, 9); T.eq(res.to, 12)
	T.eq(ring.pick(res, "ROAD"), -1)
	-- capped at 12
	T.eq(ring.recent(r, 13, 40).n, 12)
end)

T.test("U1 recent and pick: a nil ring, a column now not known, junk in, nothing raised", function()
	local res = ring.recent(nil, 20)
	T.eq(res.n, 0); T.eq(res.total, 0)
	res = ring.recent(nil, 20, 12)
	T.eq(res.n, 12); T.eq(res.total, 0); T.eq(ring.pick(res, "RAIL", "crew"), 0)
	res = ring.recent({ v = ring.VERSION, cols = {} }, nil)
	T.eq(res.n, 0)
	T.eq(ring.pick(nil), 0)
	T.eq(ring.at(nil, 1), 0)
	T.eq(ring.sum(nil, 1, 5), 0)
	T.eq(ring.sum({ v = ring.VERSION, cols = {} }, nil, 5), 0)
	T.eq(ring.carrierKey(nil), "OTHER"); T.eq(ring.carrierKey(""), "OTHER"); T.eq(ring.carrierKey(3), "OTHER")
	T.eq(ring.carrierKey("TRAM"), "ROAD"); T.eq(ring.carrierKey("AIR"), "AIR")
end)

T.test("note: no ctx, no ring, a ring that raises: false, never raises", function()
	T.eq(ring.note(nil, "RAIL", "crew", -1), false)
	T.eq(ring.note({}, "RAIL", "crew", -1), false)
	T.eq(ring.note({ ring = { add = function() error("boom") end } }, "RAIL", "crew", -1), false)
	T.eq(ring.note({ ring = { add = function() return true end } }, "RAIL", "crew", -1), true)
end)

T.test("ctx.ring: added in the game script's column now, saved in core.ring, kept by a new worker and readable in the GUI", function()
	local w = T.mock.world()
	w.gameTime = 3 * MONTH + 50
	local f = feature("a", { update = function(ctx)
		ring.note(ctx, "TRAM", "crew", -30)
		ring.note(ctx, nil, "upgrades", -4)
		ring.note(ctx, "RAIL", "crew", 0)
	end })
	local gs = script(w, { f })
	gs.update(nil, w.state, 1)
	local saved = w.state.data.core.ring
	T.eq(saved.cols["3"].ROAD.crew, -30)
	T.eq(saved.cols["3"].OTHER.upgrades, -4)
	T.eq(saved.cols["3"].RAIL, nil, "0 adds nothing")
	-- a new worker, the next month: the ring goes on from the saved one
	w.gameTime = 4 * MONTH
	script(w, { f }).update(nil, w.state, 1)
	saved = w.state.data.core.ring
	T.eq(saved.cols["3"].ROAD.crew, -30)
	T.eq(saved.cols["4"].ROAD.crew, -30)
	-- the GUI reads a copy; add does nothing there
	local got, now, addedInGui
	local g = feature("b", nil, { update = function(ctx)
		got = ctx.ring.read()
		now = ctx.ring.now()
		addedInGui = ctx.ring.add("RAIL", "crew", -1)
		-- a change to a copy is not saved
		ctx.ring.read().cols["3"].ROAD.crew = 0
	end })
	local gui = script(w, { g })
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(got.cols["4"].ROAD.crew, -30)
	T.eq(now, 4)
	T.eq(addedInGui, false)
	T.eq(w.state.data.core.ring.cols["3"].ROAD.crew, -30, "the GUI's copy is not the saved ring")
	T.eq(ring.pick(ring.recent(got, now), "ROAD", "crew"), -30, "column 3 whole, column 4 under way")
end)

T.test("ctx.ring: handleEvent adds too; an unreadable state or clock adds nothing and raises nothing", function()
	local w = T.mock.world()
	w.gameTime = 2 * MONTH
	local results = {}
	local f = feature("a", { events = { "E" }, handleEvent = function(ctx)
		results[#results + 1] = ring.note(ctx, "WATER", "subsidy", 12)
	end })
	local gs = script(w, { f })
	gs.handleEvent(nil, w.state, "", "", "E", {})
	T.eq(results[1], true)
	T.eq(w.state.data.core.ring.cols["2"].WATER.subsidy, 12)
	-- the clock cannot be read
	api.util.getDefaultYearDuration = function() error("not ready") end
	gs.handleEvent(nil, w.state, "", "", "E", {})
	T.eq(results[2], false)
	api.util.getDefaultYearDuration = function() return 1200 end
	-- the state cannot be read: nothing written
	local es = T.mock.engineState()
	es.get = function() error("unreadable") end
	gs.handleEvent(nil, es, "", "", "E", {})
	T.eq(results[3], false)
	T.eq(es.data, nil)
end)

T.test("ctx.ring: a save without core.ring reads nil and starts empty on the first booking", function()
	local w = T.mock.world()
	w.state.data = { core = { on = {}, subs = {} }, f = {}, v = {} }
	local got = "unset"
	local g = feature("b", nil, { update = function(ctx) got = ctx.ring.read() end })
	script(w, { g }).guiUpdate(nil, w.state, w.guiState)
	T.eq(got, nil)
	-- a ring of an older shape is not handed out
	w.state.data.core.ring = { v = 0, cols = {} }
	script(w, { g }).guiUpdate(nil, w.state, w.guiState)
	T.eq(got, nil)
	local f = feature("a", { update = function(ctx) ring.note(ctx, "RAIL", "track", -9) end })
	script(w, { f }).update(nil, w.state, 1)
	T.eq(w.state.data.core.ring.v, ring.VERSION)
	T.eq(w.state.data.core.ring.cols["0"].RAIL.track, -9)
end)
