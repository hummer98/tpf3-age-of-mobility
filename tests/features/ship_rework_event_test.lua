-- ship_rework's container event (stage 2): the game script keeps the year
-- in ship_rework's slice, and the 1966 window (aom_window/events.lua) opens
-- from it once per save. Not before 1966, at 1966 (and at once in a game
-- started later), once across a save and a load, never while ship_rework
-- is off; odd slices do not raise.
-- The feature is made here from the module alone (ship_rework.lua hands it
-- on as F.gameScript = event.gameScript; ship_rework_stage2_test.lua checks
-- that), the window's row is events.lua's own.
local T = ...

local ev = require "hummer_age_of_mobility::/features/ship_rework/event.lua"
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"

local TEXT = "hummer_age_of_mobility::/features/ship_rework/event_text.lua"

local function feature()
	return { id = "ship_rework", defaultEnabled = true, gameScript = ev.gameScript }
end

-- the window's row, as events.lua has it (M.LIST.container, after the
-- super express in M.ORDER; the PCC event of 1945 came later and goes
-- after it): the tests below run on it as it is
local function withRow(fn)
	T.truthy(events.LIST.container, "events.lua has the container row")
	T.eq(events.ORDER[3], "container", "container third in events.ORDER")
	fn()
end

local function world(y, modParams)
	local w = T.mock.world()
	w.year = y
	w.modParams = modParams or {}
	ev._resetForTests()
	return w
end

-- one update in a new worker, the game time moved past the look window
local function tick(w)
	w.gameTime = w.gameTime + ev.CHECK_EVERY_MS
	ev._resetForTests()
	T.gameScript({ feature() }, w).update(nil, w.state, 1)
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.ship_rework or nil
end

local function isOn(w)
	local opts = T.options({ feature() }, w.modParams)
	return function(id) return opts[id] and opts[id].enabled or nil end
end

local function peekOf(w)
	return function(id) return id == "ship_rework" and slice(w) or nil end
end

T.test("introduced: 1966 and later; nil, empty and odd slices are false", function()
	T.eq(ev.YEAR, 1966)
	T.eq(ev.introduced({ year = 1965 }), false)
	T.eq(ev.introduced({ year = 1966 }), true)
	T.eq(ev.introduced({ year = 2010 }), true, "a game started later")
	T.eq(ev.introduced({ year = "1966" }), true, "a number read back as text")
	T.eq(ev.introduced(nil), false)
	T.eq(ev.introduced({}), false, "never looked, or switched off")
	T.eq(ev.introduced({ year = "x" }), false)
	T.eq(ev.introduced("1966"), false)
	T.eq(ev.introduced(T.mock.userdata({ 1966 })), false)
	local cyc = { year = 1970 }
	cyc.self = cyc
	T.eq(ev.introduced(cyc), true)
end)

T.test("game script: the year goes into the slice, written only when it changes", function()
	local w = world(1965)
	tick(w)
	T.eq(slice(w).year, 1965)
	local sets = w.state.sets
	tick(w)
	T.eq(w.state.sets, sets, "the same year: nothing written")
	w.year = 1966
	tick(w)
	T.eq(slice(w).year, 1966)
end)

T.test("game script: no year yet writes nothing, and does not raise", function()
	local w = world(nil)
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true)
	api.engine.util.getYear = function() error("not loaded") end
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true)
end)

T.test("game script: within one worker the year is looked at once per CHECK_EVERY_MS", function()
	local w = world(1965)
	local script = T.gameScript({ feature() }, w)
	w.gameTime = 10
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1965)
	w.year = 1966
	w.gameTime = 10 + ev.CHECK_EVERY_MS - 1
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1965, "too soon")
	w.gameTime = 10 + ev.CHECK_EVERY_MS
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1966)
	-- a load in the same Lua state turns the clock back: looked at again
	w.year = 1965
	w.gameTime = 5
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1965)
end)

T.test("game script: a slice emptied elsewhere gets its year at this worker's next look, the year unchanged", function()
	local w = world(1970)
	local script = T.gameScript({ feature() }, w)
	w.gameTime = 10
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1970)
	-- another worker's onDisable (or a save loaded in this Lua state, the
	-- clock later than this worker's last look) leaves an empty slice
	w.state.data.f.ship_rework = {}
	w.gameTime = 10 + ev.CHECK_EVERY_MS
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1970, "same year, written again")
	-- the clock turned back, the year the same: looked at at once
	w.state.data.f.ship_rework = {}
	w.gameTime = 5
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1970)
end)

T.test("game script: an unreadable state is not written, and is read again at the next look", function()
	local w = world(1966)
	local get = w.state.get
	w.state.get = function() error("busy") end
	tick(w)
	tick(w)
	T.eq(w.state.data, nil, "nothing written")
	w.state.get = get
	tick(w)
	T.eq(slice(w).year, 1966)
end)

T.test("window: not up to 1965, due in 1966", function()
	withRow(function()
		local w = world(1900)
		tick(w)
		T.eq(events.due(isOn(w), peekOf(w)), nil, "1900")
		w.year = 1965
		tick(w)
		T.eq(events.due(isOn(w), peekOf(w)), nil, "1965")
		w.year = 1966
		tick(w)
		T.eq(events.due(isOn(w), peekOf(w)), "container", "1966")
	end)
end)

T.test("window: a game started after 1966 gets it at the first update", function()
	withRow(function()
		local w = world(1980)
		T.eq(events.due(isOn(w), peekOf(w)), nil, "before the first update")
		tick(w)
		T.eq(events.due(isOn(w), peekOf(w)), "container")
	end)
end)

T.test("window: once; after a save and a load it does not open again", function()
	withRow(function()
		local w = world(1966)
		tick(w)
		T.eq(events.due(isOn(w), peekOf(w)), "container")
		-- shown in this GUI session, not closed yet
		T.eq(events.due(isOn(w), peekOf(w), nil, { container = true }), nil)
		-- closed: aom_window marks it in the save
		local seen = { container = true }
		T.eq(events.due(isOn(w), peekOf(w), seen), nil)
		-- saved and loaded: the state comes back as it was saved, a new
		-- worker, the clock back at the save's time
		local saved = w.state:get()
		local w2 = world(1967)
		w2.state.data = saved
		w2.gameTime = 0
		tick(w2)
		T.truthy(ev.introduced(slice(w2)), "the slice still says it has come")
		T.eq(events.due(isOn(w2), peekOf(w2), seen), nil, "marked in the save: not again")
		w2.year = 1990
		tick(w2)
		T.eq(events.due(isOn(w2), peekOf(w2), seen), nil, "later years: not again")
	end)
end)

T.test("window: off from the start, no slice and no window", function()
	withRow(function()
		local w = world(1970, { ship_rework = 1 })
		tick(w)
		tick(w)
		T.eq(slice(w) == nil or slice(w).year == nil, true, "the game script does not run")
		T.eq(events.due(isOn(w), peekOf(w)), nil)
		-- even with a slice that says 1966 has come, off means no window
		T.eq(events.due(isOn(w), function() return { year = 1970 } end), nil)
	end)
end)

T.test("window: switched off after 1966, the slice is emptied; on again, due again from the year", function()
	withRow(function()
		local w = world(1966)
		tick(w)
		T.eq(slice(w).year, 1966)
		w.modParams = { ship_rework = 1 }
		tick(w)
		T.eq(next(slice(w)), nil, "onDisable empties the slice")
		T.eq(events.due(isOn(w), peekOf(w)), nil)
		w.modParams = { ship_rework = 2 }
		tick(w)
		T.eq(slice(w).year, 1966)
		T.eq(events.due(isOn(w), peekOf(w)), "container")
	end)
end)

T.test("window: nil, empty and odd slices do not raise and do not open it", function()
	withRow(function()
		local on = function(id) return id == "ship_rework" or nil end
		T.eq(events.due(on, function() return nil end), nil)
		T.eq(events.due(on, function() return {} end), nil)
		T.eq(events.due(on, function() return { year = "x" } end), nil)
		T.eq(events.due(on, function() return T.mock.userdata({}) end), nil)
		T.eq(events.due(on, function() error("unreadable") end), nil)
		T.eq(events.due(on, function() return { year = 1966 } end, T.mock.userdata({}), "x"), "container")
	end)
end)

T.test("window: after the other events (ORDER), one at a time", function()
	withRow(function()
		local on = function(id) return (id == "ship_rework" or id == "strawberries") or nil end
		local slices = { strawberries = { auto = { announced = true } }, ship_rework = { year = 1966 } }
		local function peek(id) return slices[id] end
		T.eq(events.due(on, peek), "strawberries")
		T.eq(events.due(on, peek, { strawberries = true }), "container")
	end)
end)

T.test("text: the fields the window reads, ja and en, the game lines of equal number", function()
	local t = require(TEXT)
	for _, k in ipairs({ "title", "background", "button" }) do
		T.eq(type(t[k].ja), "string", k .. ".ja")
		T.eq(type(t[k].en), "string", k .. ".en")
		T.truthy(t[k].ja ~= "" and t[k].en ~= "", k)
	end
	T.truthy(#t.game.ja > 0)
	T.eq(#t.game.ja, #t.game.en)
	withRow(function()
		local rs = events.runtimeStrings()
		T.truthy(rs.event_container_title, "the title's key")
		T.truthy(rs.event_container_game, "the game lines' key")
		T.eq(rs.event_container_game.ja, table.concat(t.game.ja, "\n"))
	end)
end)
