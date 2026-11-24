local T = ...

local NAME = "exposure_pollution_rating"
-- the mock's year is 1200 ms of game time: a month is 100
local YEAR, MONTH = 1200, 100
local X = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"

-- A new worker: a new Lua state also has a new copy of the feature module
-- (its per-worker caches start empty).
local function worker(w)
	return T.worker(NAME, w)
end

-- A world with what this feature reads, on tests/mock_api.lua: towns, the
-- difficulty value through town_util (ug_require) and the year.
local function world()
	local w = T.mock.world()
	w.difficulty = 1
	-- a modern year: the region / era factor is 1 (its own tests set the
	-- year), so the numbers here are the difficulty alone
	w.year = 2030
	w.tu = {
		getRatingSensitivity = function(townState, rating)
			-- the difficulty value is asked for, not the town's own
			T.eq(next(townState), nil)
			T.eq(rating, "pollution")
			return w.difficulty
		end,
		-- the area's pollution is the engine's business now: never read here
		getTownEmissionDB = function() error("getTownEmissionDB read") end,
	}
	w.modules["/game_mechanics/towns/town_util.tl"] = w.tu
	-- the homes' grid is never read either
	w.emissionAt = function() error("grid read") end
	w.town = function(town) w.add(town, "TOWN", {}) end
	return w
end

local function remove(w, e)
	w.entities[e] = nil
	w.components[e] = nil
	for _, set in pairs(w.byType) do set[e] = nil end
end

-- this feature's log lines other than the month's line
local function noise(w)
	return w.logsWith(NAME) - w.logsWith(NAME .. ": month ")
end

local function slice(w)
	return w.state.data.f[NAME]
end

-- sent sensitivities by town: { [town] = list (false = none, a restore) }
local function sentTo(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		T.eq(c.id, "Towns")
		T.eq(c.name, "setTownRatingSensitivity")
		T.eq(c.p.rating, "pollution")
		local t = c.p.townEntity
		out[t] = out[t] or {}
		local v = c.p.sensitivity
		if v == nil then v = false end
		out[t][#out[t] + 1] = v
	end
	return out
end

-- a whole month's pass: ticks on new workers until it is done
local function pass(w)
	for _ = 1, 50 do
		worker(w).update(nil, w.state, 1)
		local sl = w.state.data.f and w.state.data.f[NAME]
		if not (sl and type(sl.queue) == "table") then return end
	end
	error("pass did not finish")
end

-- a save of the version before D-20261118-01 (stateVersion 1): towns rated
-- by their homes, with the homes' average and the corrected value sent
local function oldSave(w, f)
	w.state.data = { core = { on = { [NAME] = true }, subs = {} }, f = { [NAME] = f }, v = { [NAME] = 1 } }
end

T.test("options: no settings left (the homes' offset, averaging, sampling, minimum went)", function()
	local o = T.options({ T.feature(NAME) }, {})[NAME]
	T.eq(o.enabled, true)
	for _, k in ipairs({ "offset", "window", "homes", "min_homes" }) do T.eq(o[k], nil, k) end
	local F = T.feature(NAME)
	T.eq(F.params == nil or #F.params == 0, true)
	-- no homes' helpers left in the model either
	for _, k in ipairs({ "sampleIndices", "weightedPercentile", "smooth", "correction", "plainSensitivity", "rating" }) do
		T.eq(X[k], nil, k)
	end
end)

T.test("helpers: sensitivity = difficulty x factor, clamped; same", function()
	T.near(X.sensitivity(1, 0.25), 0.25, 1e-12)
	T.near(X.sensitivity(1.7, 0.5), 0.85, 1e-12)
	T.near(X.sensitivity(1.5), 1.5, 1e-12, "factor defaults to 1")
	local s, clamped = X.sensitivity(1, 1e9)
	T.eq(s, X.MAX_SENSITIVITY)
	T.eq(clamped, true)
	s, clamped = X.sensitivity(1e-9, 1)
	T.eq(s, X.MIN_SENSITIVITY)
	T.eq(clamped, true)
	T.eq(select(2, X.sensitivity(1, 0.5)), false)
	T.eq(X.sensitivity(0, 1), nil)
	T.eq(X.sensitivity(-1, 1), nil)
	T.eq(X.sensitivity(1, 0), nil)
	T.eq(X.sensitivity(nil, 1), nil)
	T.eq(X.sensitivity(1, 0 / 0), nil)
	T.eq(X.sensitivity(1 / 0, 1), nil)
	T.eq(X.sensitivity("1", 1), nil)
	T.eq(X.same(1, 1.02), true)
	T.eq(X.same(1, 1.05), false)
	T.eq(X.same(nil, 1), false)
end)

T.test("helpers: same is 0.1 dB either way, without math.log10", function()
	T.eq(math.log10, nil, "tests run without math.log10, as the game")
	-- 10^0.01 = 1.0233: the edge of 0.1 dB
	T.eq(X.same(1, 1.0230), true)
	T.eq(X.same(1.0230, 1), true)
	T.eq(X.same(1, 1.0236), false)
	T.eq(X.same(1.0236, 1), false)
	T.eq(X.same(1e-3, 1.02e-3), true)
	T.eq(X.same(1e3, 1.05e3), false)
	T.eq(X.same(1, 0), false)
	T.eq(X.same(1, -1), false)
	T.eq(X.same(1, 1 / 0), false)
	T.eq(X.same(0 / 0, 1), false)
	T.eq(X.same(1, nil), false)
end)

T.test("first pass: every town gets difficulty x factor, nothing about homes or the area read", function()
	local w = world()
	w.year = 1905
	w.town(11)
	w.town(12)
	w.gameTime = 250
	pass(w)
	local s = sentTo(w)
	-- Europe (nothing recorded) 1900s: 25 %
	T.near(s[11][1], 0.25, 1e-12)
	T.near(s[12][1], 0.25, 1e-12)
	T.near(slice(w).towns["11"].s, 0.25, 1e-12)
	T.eq(slice(w).towns["11"].t, 250)
	T.eq(slice(w).towns["11"].db, nil)
	T.eq(slice(w).done, 2)
	T.eq(w.gridCalls, 0)
	T.eq(noise(w), 0)
	-- 2010: the modern level, vanilla's difficulty value
	local w2 = world()
	w2.year = 2010
	w2.town(11)
	w2.gameTime = 10
	pass(w2)
	T.near(sentTo(w2)[11][1], 1, 1e-12)
end)

T.test("difficulty multiplies in; difficulty 0 sends nothing and restores what was sent", function()
	local w = world()
	w.year = 1955
	w.difficulty = 1.7
	w.town(11)
	w.gameTime = 10
	pass(w)
	T.near(sentTo(w)[11][1], 1.7 * 0.38, 1e-12)
	w.difficulty = 0
	w.gameTime = 10 + MONTH
	pass(w)
	T.eq(sentTo(w)[11][2], false)
	T.eq(slice(w).towns["11"], nil)
	-- still 0: nothing on record, nothing sent
	w.gameTime = 10 + 2 * MONTH
	pass(w)
	T.eq(#sentTo(w)[11], 2)
	w.difficulty = 1
	w.gameTime = 10 + 3 * MONTH
	pass(w)
	T.near(sentTo(w)[11][3], 0.38, 1e-12)
	-- a new world on difficulty 0 from the start: nothing at all
	local w2 = world()
	w2.difficulty = 0
	w2.town(11)
	w2.gameTime = 10
	pass(w2)
	T.eq(#w2.sent, 0)
	T.eq(noise(w2), 0)
end)

T.test("unchanged: not resent until a new year; a new decade is sent at once", function()
	local w = world()
	w.year = 1905
	w.town(11)
	w.gameTime = 10
	pass(w)
	w.gameTime = 10 + MONTH
	pass(w)
	T.eq(#w.sent, 1)
	-- a new year, the same value: sent again (a load or another mod may have
	-- put the town's value back)
	w.gameTime = YEAR + 10
	pass(w)
	T.eq(#w.sent, 2)
	T.eq(slice(w).towns["11"].t, YEAR + 10)
	-- a new decade (Europe 1920s: 28 %)
	w.year = 1920
	w.gameTime = YEAR + 10 + MONTH
	pass(w)
	T.near(sentTo(w)[11][3], 0.28, 1e-12)
end)

T.test("region / era factor read from era_and_region's slice through ctx.peek; a region switch moves over five years", function()
	local w = world()
	w.difficulty = 2
	w.year = 1925
	-- recorded, decade noticed: era_and_region has nothing to do
	w.state.data = { f = { era_and_region = { region = "europe", setting = "auto", decade = 1920 } }, v = { era_and_region = 1 } }
	w.town(11)
	w.gameTime = 10
	local function run()
		for _ = 1, 8 do T.worker({ NAME, "era_and_region" }, w).update(nil, w.state, 1) end
	end
	run()
	T.near(sentTo(w)[11][1], 2 * 0.28, 1e-12)
	T.eq(w.logsWith("region/era factor 0.28"), 1)
	T.eq(w.state.data.f.era_and_region.region, "europe", "the peek changed nothing")
	-- the player switched Europe -> Japan in 1960; two years in: 40 % Japan
	w.year = 1962
	w.state.data.f.era_and_region = { region = "japan", from = "europe", switchYear = 1960, setting = "japan", decade = 1960 }
	w.modParams = { era_and_region__region = 4 }
	w.gameTime = 10 + MONTH
	run()
	local f = 0.5 + (0.30 - 0.5) * 0.4
	T.near(sentTo(w)[11][2], 2 * f, 1e-12)
	-- the switch over: Japan's value
	w.year = 1966
	w.gameTime = 10 + 2 * MONTH
	run()
	local s = sentTo(w)[11]
	T.near(s[#s], 2 * 0.30, 1e-12)
	-- without era_and_region in the index: the default region's (Europe
	-- 1955 38 %, not Japan's 25 %)
	local w2 = world()
	w2.year = 1955
	w2.state.data = { f = { era_and_region = { region = "japan" } }, v = { era_and_region = 1 } }
	w2.town(11)
	w2.gameTime = 10
	pass(w2)
	T.near(sentTo(w2)[11][1], 0.38, 1e-12)
	-- North America recorded: its own value (1945 33 %)
	local w3 = world()
	w3.year = 1945
	w3.state.data = { f = { era_and_region = { region = "north_america", setting = "auto", decade = 1940 } }, v = { era_and_region = 1 } }
	w3.town(11)
	w3.gameTime = 10
	for _ = 1, 8 do T.worker({ NAME, "era_and_region" }, w3).update(nil, w3.state, 1) end
	T.near(sentTo(w3)[11][1], 0.33, 1e-12)
end)

T.test("tick split: ten towns a tick, the state carries the pass over workers", function()
	local w = world()
	for t = 101, 125 do w.town(t) end
	w.gameTime = 10
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 10)
	T.eq(slice(w).qi, 11)
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 20)
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 25)
	T.eq(slice(w).queue, nil)
	T.eq(slice(w).done, 0)
	-- each town once
	for t = 101, 125 do T.eq(#sentTo(w)[t], 1, t) end
	T.eq(w.logsWith("month 0: towns 25, sent 25, engine calls " .. (1 + 25 + 3 + 25) .. ", ticks 3, region/era factor 1"), 1, w.logs[#w.logs])
	-- the same month: nothing more, and no state copy per tick
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 25)
	-- next month, nothing changed: no command, one line
	w.gameTime = 10 + MONTH
	pass(w)
	T.eq(#w.sent, 25)
	T.eq(w.logsWith("month 1: towns 25, sent 0"), 1)
	T.eq(w.logsWith(NAME .. ": month "), 2)
	T.eq(w.logsWith("os.clock"), 0)
end)

T.test("a pass running into a later month finishes, then the next starts", function()
	local w = world()
	for t = 101, 125 do w.town(t) end
	w.gameTime = 10
	worker(w).update(nil, w.state, 1)
	w.gameTime = 2 * MONTH + 10
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).month, 0)
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).done, 0)
	T.eq(w.logsWith("pass months late 2 > 1"), 1)
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).month, 2)
end)

T.test("a town gone mid-pass or before the switch-off: dropped, no restore", function()
	local w = world()
	for t = 101, 112 do w.town(t) end
	w.gameTime = 10
	worker(w).update(nil, w.state, 1)
	-- 112 is in the queue but gone before its tick
	remove(w, 112)
	worker(w).update(nil, w.state, 1)
	local s = sentTo(w)
	T.eq(s[112], nil)
	T.eq(slice(w).towns["112"], nil)
	T.truthy(s[111])
	-- 111 gone after it was sent: next pass drops it
	remove(w, 111)
	w.gameTime = 110
	pass(w)
	T.eq(slice(w).towns["111"], nil)
	-- switched off: the others restored, the gone one not
	w.modParams = { [NAME] = 1 }
	pass(w)
	s = sentTo(w)
	T.eq(#s[111], 1)
	T.eq(s[101][2], false)
	T.eq(next(slice(w).towns), nil)
end)

T.test("switched off: every town on record gets the difficulty value back; on again starts afresh", function()
	local w = world()
	w.year = 1905
	w.town(11)
	w.town(12)
	w.gameTime = 10
	pass(w)
	T.eq(#w.sent, 2)
	w.modParams = { [NAME] = 1 }
	pass(w)
	local s = sentTo(w)
	T.eq(s[11][2], false)
	T.eq(s[12][2], false)
	T.eq(next(slice(w).towns), nil)
	T.eq(slice(w).done, nil)
	-- off: nothing more is sent
	w.gameTime = 2 * YEAR
	pass(w)
	T.eq(#w.sent, 4)
	T.eq(w.logsWith(NAME .. ": month "), 1)
	-- on again: at once
	w.modParams = {}
	pass(w)
	T.eq(#w.sent, 6)
	T.near(sentTo(w)[11][3], 0.25, 1e-12)
end)

T.test("switched off mid-pass: the pass is dropped, recorded towns restored", function()
	local w = world()
	for t = 101, 112 do w.town(t) end
	w.gameTime = 10
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 10)
	w.modParams = { [NAME] = 1 }
	worker(w).update(nil, w.state, 1)
	local s = sentTo(w)
	T.eq(s[101][2], false)
	T.eq(s[112], nil)
	T.eq(slice(w).queue, nil)
end)

T.test("switched off with a failing restore: kept and retried by the core", function()
	local w = world()
	w.town(11)
	w.town(12)
	w.gameTime = 10
	pass(w)
	local make = api.cmd.makeScriptingSendEventCmd
	api.cmd.makeScriptingSendEventCmd = function(src, id, name, p)
		if p.townEntity == 12 then error("refused") end
		return make(src, id, name, p)
	end
	w.modParams = { [NAME] = 1 }
	pass(w)
	T.eq(slice(w).towns["11"], nil)
	T.truthy(slice(w).towns["12"].s)
	T.eq(w.state.data.core.on[NAME], true)
	api.cmd.makeScriptingSendEventCmd = make
	pass(w)
	T.eq(slice(w).towns["12"], nil)
	T.eq(w.state.data.core.on[NAME], nil)
	T.eq(#sentTo(w)[11], 2)
	T.eq(#sentTo(w)[12], 2)
end)

T.test("a failed send is not recorded, logged once, retried next month", function()
	local w = world()
	w.town(11)
	w.town(12)
	local make = api.cmd.makeScriptingSendEventCmd
	api.cmd.makeScriptingSendEventCmd = function(src, id, name, p)
		if p.townEntity == 12 then error("refused") end
		return make(src, id, name, p)
	end
	w.gameTime = 10
	pass(w)
	T.truthy(slice(w).towns["11"].s)
	T.eq(slice(w).towns["12"].s, nil)
	T.eq(w.logsWith("towns failed 1 > 0"), 1)
	T.eq(w.logsWith("refused"), 1)
	T.eq(slice(w).done, 0)
	api.cmd.makeScriptingSendEventCmd = make
	w.gameTime = 110
	pass(w)
	T.eq(slice(w).towns["12"].t, 110)
	-- 11 unchanged: not resent
	T.eq(#sentTo(w)[11], 1)
	T.eq(w.logsWith("towns failed"), 1)
end)

T.test("no town_util or no difficulty: counted, logged once, nothing sent, then normal", function()
	local w = world()
	w.town(11)
	w.town(12)
	_G.ug_require = nil
	w.gameTime = 10
	pass(w)
	T.eq(#w.sent, 0)
	T.eq(w.logsWith("towns failed 2 > 0"), 1)
	T.eq(w.logsWith("town_util not loadable"), 1)
	local w2 = world()
	w2.town(11)
	w2.tu.getRatingSensitivity = function() return nil end
	w2.gameTime = 10
	pass(w2)
	T.eq(#w2.sent, 0)
	T.eq(w2.logsWith("no difficulty sensitivity"), 1)
	w2.tu.getRatingSensitivity = function() return 1 end
	w2.gameTime = 10 + MONTH
	pass(w2)
	T.eq(#w2.sent, 1)
end)

T.test("the town list failing: no pass, tried again next month or worker", function()
	local w = world()
	w.town(11)
	local saved = T.engine.entitiesWith
	T.engine.entitiesWith = function() error("std::exception") end
	w.gameTime = 10
	local g = worker(w)
	for _ = 1, 5 do g.update(nil, w.state, 1) end
	T.eq(w.logsWith("town list failures"), 1)
	T.eq(slice(w).queue, nil)
	T.engine.entitiesWith = saved
	worker(w).update(nil, w.state, 1)
	T.eq(#w.sent, 1)
end)

T.test("userdata: the town list", function()
	local w = world()
	w.town(21)
	w.town(22)
	local saved = T.engine.entitiesWith
	T.engine.entitiesWith = function() return T.mock.userdata({ 21, 22 }) end
	w.gameTime = 10
	pass(w)
	T.engine.entitiesWith = saved
	T.eq(slice(w).towns["21"].s, 1)
	T.eq(slice(w).towns["22"].s, 1)
end)

T.test("no year readable: no pass that month (not 1900's value for every town), then normal", function()
	local w = world()
	w.year = nil
	w.town(11)
	w.gameTime = 10
	local g = worker(w)
	for _ = 1, 5 do g.update(nil, w.state, 1) end
	T.eq(#w.sent, 0)
	T.eq(w.logsWith("year unreadable"), 1, "one line per worker and month")
	T.eq(slice(w).queue, nil)
	w.year = 2030
	w.gameTime = 10 + MONTH
	pass(w)
	T.eq(sentTo(w)[11][1], 1)
	-- a pass saved without a factor (damaged) gets one, not 1
	local w2 = world()
	w2.year = 1925
	w2.town(11)
	w2.state.data = { core = { on = { [NAME] = true }, subs = {} }, f = { [NAME] = { towns = {}, queue = { "11" }, qi = 1, month = 0 } }, v = { [NAME] = 2 } }
	w2.gameTime = 10
	pass(w2)
	T.near(sentTo(w2)[11][1], 0.28, 1e-12)
end)

T.test("nil and empty: no towns, no time, no year duration, broken slice, damaged records", function()
	local w = world()
	w.gameTime = 10
	pass(w)
	T.eq(#w.sent, 0)
	T.eq(slice(w).done, 0)
	-- world unreadable
	local w2 = world()
	w2.town(11)
	w2.components[0] = nil
	pass(w2)
	T.eq(#w2.sent, 0)
	-- year duration unreadable
	local w3 = world()
	w3.town(11)
	api.util.getDefaultYearDuration = function() error("no") end
	pass(w3)
	T.eq(#w3.sent, 0)
	-- a damaged slice: towns not a table, queue not a table
	local w5 = world()
	w5.town(11)
	w5.state.data = { core = { on = { [NAME] = true }, subs = {} }, f = { [NAME] = { towns = 5, queue = "x", qi = "y" } }, v = { [NAME] = 2 } }
	w5.gameTime = 10
	pass(w5)
	T.truthy(slice(w5).towns["11"].s)
	-- damaged records: replaced, not a failure
	local w6 = world()
	w6.town(11)
	w6.town(12)
	w6.town(13)
	w6.state.data = { core = { on = { [NAME] = true }, subs = {} },
		f = { [NAME] = { towns = { ["11"] = 7, ["12"] = { s = "x", t = {} }, ["13"] = { s = 0 / 0 } } } }, v = { [NAME] = 2 } }
	w6.gameTime = 10
	pass(w6)
	for t = 11, 13 do T.eq(slice(w6).towns[tostring(t)].s, 1, t) end
	T.eq(noise(w6), 0)
	-- switched off with nothing on record
	local w7 = world()
	w7.state.data = { core = { on = { [NAME] = true }, subs = {} }, f = { [NAME] = {} }, v = { [NAME] = 2 } }
	w7.modParams = { [NAME] = 1 }
	pass(w7)
	T.eq(#w7.sent, 0)
	T.eq(w7.state.data.core.on[NAME], nil)
end)

T.test("broken state: nothing sent however many ticks, the pass starts once readable", function()
	local w = world()
	w.town(11)
	w.gameTime = 10
	local get = w.state.get
	w.state.get = function() error("busy") end
	local g = worker(w)
	for _ = 1, 10 do g.update(nil, w.state, 1) end
	T.eq(#w.sent, 0)
	w.state.get = get
	pass(w)
	T.eq(#w.sent, 1)
end)

------------------------------------------------------------------------
-- a save of the homes' correction (stateVersion 1)
------------------------------------------------------------------------

T.test("old save: the corrected values are replaced by difficulty x factor at the first update, even in a month marked done", function()
	local w = world()
	w.year = 1905
	w.town(11)
	w.town(12)
	w.town(13)
	-- month 0 done with the correction; 12 had few homes (plain value), 13
	-- had an average but nothing sent; a pass of it half-way too
	oldSave(w, {
		towns = { ["11"] = { db = 61.2, n = 6, s = 0.07, t = 5 }, ["12"] = { s = 0.25, t = 5, low = 1 }, ["13"] = { db = 50, n = 2 } },
		done = 0, queue = { "11", "12", "13" }, qi = 2, month = 0, factor = 0.25, clamped = 1, plain = 1,
		stats = { looked = 300, homes = 200, calls = 900, grid = 200, maps = 1, ticks = 2 },
	})
	w.gameTime = 50
	pass(w)
	local s = sentTo(w)
	T.near(s[11][1], 0.25, 1e-12, "the corrected 0.07 replaced")
	T.near(s[13][1], 0.25, 1e-12)
	-- 12's value was already difficulty x factor this year: not resent
	T.eq(s[12], nil)
	T.eq(w.state.data.v[NAME], 2)
	local sl = slice(w)
	T.eq(sl.towns["11"].db, nil)
	T.eq(sl.towns["11"].n, nil)
	T.eq(sl.towns["12"].low, nil)
	T.eq(sl.clamped, nil)
	T.eq(sl.plain, nil)
	T.eq(sl.done, 0)
	T.eq(noise(w), 0)
	T.eq(w.gridCalls, 0)
end)

T.test("old save: a value already right but sent in an earlier year is sent again", function()
	local w = world()
	w.year = 1905
	w.town(11)
	oldSave(w, { towns = { ["11"] = { db = 50, n = 3, s = 0.25, t = 5 } }, done = 0 })
	w.gameTime = YEAR + 10
	pass(w)
	T.near(sentTo(w)[11][1], 0.25, 1e-12)
	T.eq(slice(w).towns["11"].t, YEAR + 10)
end)

T.test("old save switched off at once: the corrected values on record are restored", function()
	local w = world()
	w.town(11)
	w.town(12)
	oldSave(w, { towns = { ["11"] = { db = 61.2, n = 6, s = 0.07, t = 5 }, ["12"] = { db = 50, n = 2 } }, done = 0 })
	w.modParams = { [NAME] = 1 }
	w.gameTime = 50
	pass(w)
	local s = sentTo(w)
	T.eq(#s[11], 1)
	T.eq(s[11][1], false)
	T.eq(s[12], nil, "nothing was sent to 12, nothing to restore")
	T.eq(w.state.data.core.on[NAME], nil)
end)

T.test("old save: damaged slices migrate to an empty record", function()
	for _, old in ipairs({ "x", { towns = "y" }, { towns = { ["11"] = "z", ["12"] = { s = "q" } } } }) do
		local w = world()
		w.town(11)
		oldSave(w, old)
		w.gameTime = 10
		pass(w)
		T.eq(sentTo(w)[11][1], 1)
		T.eq(noise(w), 0)
	end
end)

T.test("the AoM window no longer reads this feature's slice", function()
	local src = assert(io.open(T.root .. "/content/features/aom_window.lua")):read("*a")
	T.eq(src:find('peek("exposure_pollution_rating")', 1, true), nil)
end)

------------------------------------------------------------------------
-- the region / era table (D-20261117-03, plan A)
------------------------------------------------------------------------

-- the approved table by decade (the pollution sensitivity table, v2)
local PLAN_A = {
	europe = { [1900] = 0.25, [1910] = 0.25, [1920] = 0.28, [1930] = 0.30, [1940] = 0.30, [1950] = 0.38, [1960] = 0.50,
		[1970] = 0.50, [1980] = 0.70, [1990] = 0.70, [2000] = 0.85, [2010] = 1, [2020] = 1, [2030] = 1 },
	north_america = { [1900] = 0.25, [1910] = 0.25, [1920] = 0.28, [1930] = 0.30, [1940] = 0.33, [1950] = 0.35, [1960] = 0.38,
		[1970] = 0.50, [1980] = 0.70, [1990] = 0.70, [2000] = 1, [2010] = 1, [2020] = 1, [2030] = 1 },
	japan = { [1900] = 0.25, [1910] = 0.25, [1920] = 0.25, [1930] = 0.25, [1940] = 0.25, [1950] = 0.25, [1960] = 0.30,
		[1970] = 0.50, [1980] = 0.70, [1990] = 0.70, [2000] = 1, [2010] = 1, [2020] = 1, [2030] = 1 },
}

T.test("table: every region and decade as approved, the same all through the decade", function()
	for r, list in pairs(PLAN_A) do
		for d, v in pairs(list) do
			for _, y in ipairs({ d, d + 5, d + 9 }) do
				T.near(X.factorOf(r, y), v, 1e-12, r .. " " .. y)
				T.near(X.regionEraFactor({ region = r }, y), v, 1e-12, r .. " " .. y .. " (slice)")
			end
		end
		-- before 1900 and after the last decade: the ends
		T.near(X.factorOf(r, 1850), 0.25, 1e-12)
		T.near(X.factorOf(r, 2100), 1, 1e-12)
	end
	-- no region recorded yet: Europe's
	T.near(X.regionEraFactor(nil, 1955), 0.38, 1e-12)
	T.near(X.regionEraFactor({}, 2005), 0.85, 1e-12)
	-- the list itself is latest first with round decades, so the lookup
	-- (first entry at or below the year) is the table above
	for r, list in pairs(X.REGION_ERA_FACTOR) do
		for i, e in ipairs(list) do
			T.eq(e.from % 10, 0, r)
			if i > 1 then T.truthy(list[i - 1].from > e.from, r .. " latest first") end
		end
	end
end)

T.test("table: the era raises it (1900 < 1960 < 2010) and never lowers it, to the same final value everywhere", function()
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		T.truthy(X.factorOf(r, 1900) < X.factorOf(r, 1960), r)
		T.truthy(X.factorOf(r, 1960) < X.factorOf(r, 2010), r)
		local last = 0
		for y = 1850, 2100 do
			local v = X.factorOf(r, y)
			T.truthy(v >= last, r .. " " .. y .. " never lower")
			last = v
		end
		T.eq(X.factorOf(r, 1900), 0.25, r .. " starts at 25%")
		T.eq(X.factorOf(r, 2010), 1, r .. " ends at the modern level")
	end
	-- the regions differ on the way (1960s: Europe 50%, North America 38%, Japan 30%)
	T.truthy(X.factorOf("europe", 1965) > X.factorOf("north_america", 1965))
	T.truthy(X.factorOf("north_america", 1965) > X.factorOf("japan", 1965))
end)


T.test("helpers: region / era factor with a stand-in table, a switch, bad values", function()
	-- the approved table: nil slice = the default region (Europe)
	T.eq(X.regionEraFactor(nil, 1950), 0.38)
	T.eq(X.regionEraFactor({ region = "japan" }, nil), 0.25, "no year: the earliest entry")
	local saved = X.REGION_ERA_FACTOR
	X.REGION_ERA_FACTOR = {
		europe = { { from = 0, value = 1 } },
		japan = { { from = 1970, value = 2 }, { from = 0, value = 1 } },
		north_america = { { from = 0, value = -3 } },
	}
	local ok, err = pcall(function()
		T.eq(X.regionEraFactor({ region = "japan" }, 1980), 2)
		T.eq(X.regionEraFactor({ region = "japan" }, 1969), 1)
		T.eq(X.regionEraFactor({ region = "japan" }, nil), 1, "no year: the earliest entry")
		-- halfway through a switch Europe -> Japan
		T.near(X.regionEraFactor({ region = "japan", from = "europe", switchYear = 1980 - 2.5 }, 1980), 1.5)
		T.eq(X.regionEraFactor({ region = "north_america" }, 1980), 1, "a bad value reads 1")
		T.eq(X.regionEraFactor({ region = "mars" }, 1980), 1, "unknown region: the default")
	end)
	X.REGION_ERA_FACTOR = saved
	if not ok then error(err, 0) end
end)

