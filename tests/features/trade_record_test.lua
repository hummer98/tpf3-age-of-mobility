-- trade_record: once a month every industry's shipping rating (vanilla's
-- productionRating x min(1, shipped / output)) is read, and the months at
-- or above the threshold in the last N are kept; record.hasRecord answers
-- the boost's question. Threshold and window, gaps, gone industries,
-- one pass a month across workers, nothing while off.
local T = ...

local f = T.feature("trade_record")
local record = require "hummer_age_of_mobility::/features/trade_record/record.lua"

-- game ms of one month (the mock year is 1200 ms)
local MONTH = 100

-- industries: { [id] = { prod, shipped, output } } (output nil: a read
-- that fails)
local function game(industries, modParams)
	local w = T.mock.world()
	w.modParams = modParams or {}
	w.reads = 0
	w.rates = {}
	for id, r in pairs(industries or {}) do
		w.add(id, "INDUSTRY", { stockList = id + 1000, construction = id + 5000 })
		w.add(id + 5000, "CONSTRUCTION", { timeBuilt = 1 })
		w.rates[id + 1000] = r
	end
	local function r(sl)
		w.reads = w.reads + 1
		local x = w.rates[sl]
		if not x or x.fail then error("std::exception") end
		return x
	end
	api.engine.util.stock = {
		getCargoOutputPerYear = function(sl) return r(sl)[3] end,
		getProductionRating = function(sl) return r(sl)[1] end,
		getCargoShippedPerYear = function(sl) return r(sl)[2] end,
	}
	w.tick = function()
		T.worker("trade_record", w).update(nil, w.state, 1)
	end
	-- the next month, one update
	w.month = function(n)
		w.gameTime = w.gameTime + MONTH * (n or 1)
		w.tick()
	end
	return w
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.trade_record or nil
end

------------------------------------------------------------------------
-- the pure record
------------------------------------------------------------------------

T.test("rating: production x min(1, shipped / output); nil without output", function()
	T.near(record.rating(1, 50, 100), 0.5, 1e-9)
	T.near(record.rating(0.8, 200, 100), 0.8, 1e-9)
	T.eq(record.rating(1, 0, 100), 0)
	T.eq(record.rating(1, 10, 0), nil)
	T.eq(record.rating(nil, 10, 100), nil)
	T.eq(record.rating(1, -5, 100), 0)
end)

T.test("push: oldest first, cut to the window, gaps are months without trade", function()
	T.eq(record.push(nil, true, 1, 12), "1")
	T.eq(record.push("1", false, 1, 12), "10")
	T.eq(record.push("1", true, 3, 12), "1001")
	T.eq(record.push("111111111111", false, 1, 12), "111111111110")
	-- a gap longer than the window starts afresh
	T.eq(record.push("1111", true, 20, 12), "1")
	-- a smaller window cuts the old months
	T.eq(record.push("111111111111", true, 1, 6), "111111")
	T.eq(record.push("1", true, 0, 12), "11", "gap below 1 counts as the next month")
end)

T.test("count / hasRecord: months in the window, at least the minimum", function()
	T.eq(record.count("101101", 12), 4)
	T.eq(record.count("111111000000", 6), 0, "only the last 6 months")
	T.eq(record.count(nil, 12), 0)
	local s = { window = 12, ind = { ["100"] = "000001111111", ["101"] = "000000011111" } }
	T.eq(record.months(s, 100), 7)
	T.eq(record.hasRecord(s, 100), true)
	T.eq(record.hasRecord(s, 101), false, "5 of 12 below the default 6")
	T.eq(record.hasRecord(s, 101, 5), true)
	T.eq(record.hasRecord(s, 102), false, "no entry, no record")
	T.eq(record.hasRecord(nil, 100), false, "trade_record never ran")
	T.eq(record.hasRecord({}, 100), false)
	T.eq(record.hasRecord(s, 100, 0), true, "a minimum below 1 is 1")
	T.eq(record.months(s, nil), 0)
end)

T.test("pass: threshold inclusive, all-zero and gone industries are dropped", function()
	local prev = { ["1"] = "1", ["2"] = "1", ["3"] = "1" }
	local out, st = record.pass(prev, { ["1"] = 0.5, ["2"] = 0.49, ["4"] = 0.9, ["5"] = false }, 1, 12, 0.5)
	T.eq(out["1"], "11")
	T.eq(out["2"], "10")
	T.eq(out["3"], nil, "gone")
	T.eq(out["4"], "1")
	T.eq(out["5"], nil, "never traded: not kept")
	T.eq(st.read, 3); T.eq(st.hits, 2); T.eq(st.kept, 3)
	-- after a window of months without trade the entry goes
	local f2 = "1"
	for _ = 1, 12 do f2 = record.pass({ x = f2 }, { x = 0 }, 1, 12, 0.5).x end
	T.eq(f2, nil)
	-- odd inputs
	T.eq(next((record.pass(nil, nil, 1, 12, 0.5))), nil)
end)

------------------------------------------------------------------------
-- the feature
------------------------------------------------------------------------

T.test("monthly: one pass a month, across workers; the slice says the months", function()
	local w = game({ [100] = { 1, 60, 100 }, [200] = { 1, 10, 100 } })
	w.month()
	local s = slice(w)
	T.eq(s.ind["100"], "1")
	T.eq(s.ind["200"], nil)
	T.eq(s.window, 12)
	local reads = w.reads
	-- the same month again, in other workers: nothing read
	w.tick(); w.tick()
	T.eq(w.reads, reads)
	T.eq(w.logsWith("trade_record: month"), 1)
	for _ = 1, 5 do w.month() end
	T.eq(slice(w).ind["100"], "111111")
	T.eq(record.hasRecord(slice(w), 100), true)
	T.eq(record.hasRecord(slice(w), 200), false)
	T.eq(w.logsWith("trade_record: month"), 6)
	-- the line says what was counted
	T.eq(w.logsWith("industries 2, rated 2 (no output 0, failed 0), at or above 0.50 1, on record 1"), 6)
end)

T.test("monthly: a line stopped - the record falls month by month and goes", function()
	local w = game({ [100] = { 1, 100, 100 } })
	for _ = 1, 12 do w.month() end
	T.eq(record.months(slice(w), 100), 12)
	w.rates[1100] = { 1, 0, 100 }
	for i = 1, 6 do
		w.month()
		T.eq(record.months(slice(w), 100), 12 - i)
	end
	T.eq(record.hasRecord(slice(w), 100), true, "6 of 12")
	w.month()
	T.eq(record.hasRecord(slice(w), 100), false)
	for _ = 1, 5 do w.month() end
	T.eq(slice(w).ind["100"], nil, "gone from the save")
end)

T.test("monthly: an id given again to a new industry starts without the old record", function()
	local w = game({ [100] = { 1, 100, 100 } })
	for _ = 1, 8 do w.month() end
	T.eq(record.months(slice(w), 100), 8)
	T.eq(slice(w).born["100"], 1)
	-- closed and the id taken by a new industry (another construction time)
	w.components[5100].CONSTRUCTION = { timeBuilt = 99999 }
	w.month()
	T.eq(slice(w).ind["100"], "1", "only this month")
	T.eq(record.hasRecord(slice(w), 100), false)
	-- an unreadable construction keeps the record
	w.components[5100].CONSTRUCTION = nil
	w.month()
	T.eq(slice(w).ind["100"], "11")
	T.eq(slice(w).born["100"], 99999)
end)

T.test("pass: born times - different drops the old flags, unknown keeps them", function()
	local out, _, b = record.pass({ a = "111", c = "1" }, { a = 1, c = 1 }, 1, 12, 0.5, { a = 5, c = 5 }, { a = 6 })
	T.eq(out.a, "1"); T.eq(b.a, 6)
	T.eq(out.c, "11"); T.eq(b.c, 5)
end)

T.test("monthly: months not read (game time jumped) count as without trade", function()
	local w = game({ [100] = { 1, 100, 100 } })
	w.month()
	w.month(4)
	T.eq(slice(w).ind["100"], "10001")
	T.eq(w.logsWith("3 month(s) not read before this"), 1)
end)

T.test("settings: threshold and window", function()
	local w = game({ [100] = { 1, 30, 100 } }, { trade_record__threshold = 1, trade_record__window = 1 })
	for _ = 1, 8 do w.month() end
	T.eq(slice(w).ind["100"], "111111", "0.3 >= 0.25, window 6")
	T.eq(slice(w).window, 6)
	w = game({ [100] = { 1, 70, 100 } }, { trade_record__threshold = 3 })
	w.month()
	T.eq(slice(w).ind["100"], nil, "0.7 < 0.75")
end)

T.test("no output, failed reads, gone industries, an empty map", function()
	local w = game({ [100] = { 1, 0, 0 }, [200] = { fail = true }, [300] = { 1, 100, 100 } })
	w.month()
	T.eq(slice(w).ind["100"], nil); T.eq(slice(w).ind["200"], nil); T.eq(slice(w).ind["300"], "1")
	T.eq(w.logsWith("no output 1, failed 1"), 1)
	T.eq(w.logsWith("industries failed"), 1)
	-- 300 is gone
	w.entities[300] = nil
	w.byType.INDUSTRY[300] = nil
	w.month()
	T.eq(slice(w).ind["300"], nil)
	-- no industry at all
	w = game({})
	w.month()
	T.eq(next(slice(w).ind), nil)
	T.eq(slice(w).last.industries, 0)
end)

T.test("forEach: no engine call inside the walk (the mock raises on one)", function()
	local w = game({ [100] = { 1, 100, 100 }, [101] = { 1, 100, 100 } })
	w.month()
	T.eq(slice(w).last.read, 2)
	T.eq(w.logsWith("update failed"), 0)
end)

T.test("no game time or year length: nothing read", function()
	local w = game({ [100] = { 1, 100, 100 } })
	w.gameTime = nil
	w.components[0].GAME_TIME = nil
	w.tick()
	T.eq(w.reads, 0)
	w = game({ [100] = { 1, 100, 100 } })
	api.util.getDefaultYearDuration = function() return 0 end
	w.month()
	T.eq(w.reads, 0)
end)

T.test("off: nothing read, nothing saved; switched off after on, the record goes", function()
	local w = game({ [100] = { 1, 100, 100 } }, { trade_record = 1 })
	w.month(); w.month()
	T.eq(w.reads, 0)
	T.eq(slice(w), nil)
	w = game({ [100] = { 1, 100, 100 } })
	w.month(); w.month()
	T.eq(slice(w).ind["100"], "11")
	w.modParams = { trade_record = 1 }
	w.month()
	T.eq(next(slice(w).ind), nil)
	T.eq(slice(w).month, nil)
end)

T.test("broken state: nothing read, nothing written", function()
	local w = game({ [100] = { 1, 100, 100 } })
	w.state.get = function() error("busy") end
	w.month(); w.month()
	T.eq(w.reads, 0)
	T.eq(w.state.data, nil)
end)
