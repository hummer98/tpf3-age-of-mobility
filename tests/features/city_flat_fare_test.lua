-- city_flat_fare: minimum-distance fare. A ride of D or less pays
-- vanilla's price for D (basePrice x m = rate x D x price index), a longer
-- one vanilla's price x price index, each ride on its own, no town test.
local T = ...

local f = T.feature("city_flat_fare")
local FARE_PATH = "hummer_age_of_mobility::/features/city_flat_fare/fare.lua"
local fare = require(FARE_PATH)
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"

local EVENT = "OnCalcTicketPrice"
local PAX = "SimEntityAtVehicleSystem"
local MONTH = 1e6
-- a vehicle whose vanilla price per metre is not the default one (its
-- priceFactor / the difficulty in it): the minimum must follow it
local R = 5
local D = 500

-- the engine's component reads and the town lookup are counted: the
-- feature must not use them (no town test)
local function world()
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	w.gameTime = 10 * MONTH + 1
	-- reads of components other than the game clock (engine.gameTime)
	w.compReads = 0
	local getComponent = api.engine.getComponent
	api.engine.getComponent = function(e, t)
		if t ~= api.type.ComponentType.GAME_TIME then w.compReads = w.compReads + 1 end
		return getComponent(e, t)
	end
	w.getTownCalls = 0
	api.engine.system.stationSystem = { getTown = function()
		w.getTownCalls = w.getTownCalls + 1
		error("no town lookups")
	end }
	w.nextSim = 1000
	return w
end

-- the price index (core/price_index.lua) set to v while fn runs
local function withIndex(v, fn)
	local old = priceIndex.source
	priceIndex.source = function() return v end
	local ok, err = pcall(fn)
	priceIndex.source = old
	if not ok then error(err, 0) end
end

-- one ride's event item; basePrice defaults to R per metre (vanilla's
-- price is proportional to the distance)
local function ride(w, distance, basePrice)
	w.nextSim = w.nextSim + 1
	if basePrice == nil and type(distance) == "number" then basePrice = R * distance end
	return { vehicleEntity = 77, lineEntity = 900, simEntity = w.nextSim, basePrice = basePrice, distance = distance }
end

local function event(s, w, rides, id)
	return s.handleEvent(nil, w.state, "", id or PAX, EVENT, rides)
end

-- what the passenger pays for item with the answer r at i
local function paid(item, r, i)
	return item.basePrice * ((r and r[i]) or 1)
end

local function slice(w) return w.state.data.f.city_flat_fare end

-- the feature as a new worker's Lua state loads it: its module locals
-- (buffer, month closed) start empty. fare.lua stays the same table.
local function fresh()
	package.loaded[T.registry.modulePath("city_flat_fare")] = nil
	return T.feature("city_flat_fare")
end

local function worker(w)
	return T.gameScript({ fresh() }, w)
end

-- closes two months so the month line of the current one is logged
local function closeMonth(s, w)
	for _ = 1, 2 do
		w.gameTime = w.gameTime + MONTH
		s.update(nil, w.state, 1)
	end
end

-- os.time stubbed to t (s) while fn runs: the line's grace is real time
local function atClock(clock, fn)
	local old = os.time
	os.time = function(x) if x ~= nil then return old(x) end return clock.t end
	local ok, err = pcall(fn)
	os.time = old
	if not ok then error(err, 0) end
end

T.test("options: on by default, D 500 m; the old flat fare key is not read", function()
	local o = T.options({ f }, {})
	T.eq(o.city_flat_fare.enabled, true)
	T.eq(o.city_flat_fare.min_distance, 500)
	T.eq(o.city_flat_fare.fare, nil)
	T.eq(fare.DEFAULT_D, 500)
	T.eq(T.options({ f }, { city_flat_fare__min_distance = 5 }).city_flat_fare.min_distance, 1000)
	-- a save that chose the old flat amount 10,000 (index 5) keeps D 500
	T.eq(T.options({ f }, { city_flat_fare__fare = 5 }).city_flat_fare.min_distance, 500)
end)

T.test("at or under D: the same amount whatever the distance (vanilla's price for D)", function()
	local w = world()
	local s = worker(w)
	local rides = { ride(w, 1), ride(w, 50), ride(w, 120.5), ride(w, 330), ride(w, 499.9) }
	local r = event(s, w, rides)
	for i, x in ipairs(rides) do T.near(paid(x, r, i), R * D, 1e-6, "ride " .. i) end
	-- another D setting
	w.modParams = { city_flat_fare__min_distance = 1 }
	local x = ride(w, 100)
	T.near(paid(x, event(worker(w), w, { x }), 1), R * 200, 1e-6)
end)

T.test("over D: vanilla's price, no boarding charge; no jump at D", function()
	local w = world()
	local s = worker(w)
	T.eq(event(s, w, { ride(w, 501), ride(w, 3000), ride(w, 20000) }), nil)
	-- D exactly: x1 (nothing answered), the same as the minimum from below
	T.eq(event(s, w, { ride(w, D) }), nil)
	local below = ride(w, D - 1e-6)
	local above = ride(w, D + 1e-6)
	local r = event(s, w, { below, above })
	T.near(paid(below, r, 1), paid(above, r, 2), 1e-3)
	-- mixed: only the short ride gets a multiplier
	r = event(s, w, { ride(w, 2000), ride(w, 100) })
	T.eq(r[1], nil)
	T.near(r[2], 5, 1e-9)
end)

T.test("change of vehicle: two short rides pay the minimum twice", function()
	local w = world()
	local item1 = ride(w, 200)
	-- the same person, next vehicle (the engine's next event)
	local item2 = { vehicleEntity = 78, lineEntity = 901, simEntity = item1.simEntity, basePrice = R * 150, distance = 150 }
	local total = paid(item1, event(worker(w), w, { item1 }), 1) + paid(item2, event(worker(w), w, { item2 }), 1)
	T.near(total, 2 * R * D, 1e-6)
end)

T.test("price index 2: short and long rides x2", function()
	local w = world()
	withIndex(2, function()
		local rides = { ride(w, 100), ride(w, D), ride(w, 3000) }
		local r = event(worker(w), w, rides)
		T.near(paid(rides[1], r, 1), 2 * R * D, 1e-6)
		T.eq(r[2], 2)
		T.eq(r[3], 2)
	end)
end)

T.test("distance and basePrice both unusable: the index only, no error", function()
	local w = world()
	local bads = { 0, -5, 0 / 0, math.huge, -math.huge, "x", false }
	local function rides()
		local list = { { simEntity = 1 }, { basePrice = nil, distance = nil } }
		for _, b in ipairs(bads) do
			for _, d in ipairs(bads) do list[#list + 1] = { basePrice = b, distance = d } end
		end
		list[#list + 1] = 42
		return list
	end
	local n = #rides()
	T.eq(event(worker(w), w, rides()), nil)
	withIndex(2, function()
		local r = event(worker(w), w, rides())
		for i = 1, n do T.eq(r[i], 2, "ride " .. i) end
	end)
	local s = worker(w)
	T.eq(event(s, w, nil), nil)
	T.eq(event(s, w, {}), nil)
	T.eq(event(s, w, "junk"), nil)
	T.eq(event(s, w, T.mock.userdata({})), nil)
	T.eq(w.logsWith("failed"), 0)
end)

T.test("no usable distance: distance from basePrice at vanilla's default rate", function()
	local w = world()
	T.near(fare.RATE, 3.609375, 1e-12)
	-- nil, -1 (as freight sends it), 0, NaN
	local rides = {}
	for i, d in ipairs({ "nil", -1, 0, 0 / 0 }) do
		rides[#rides + 1] = { basePrice = fare.RATE * 100, distance = d ~= "nil" and d or nil }
	end
	rides[#rides + 1] = { basePrice = fare.RATE * 800, distance = -1 }
	local r = event(worker(w), w, rides)
	for i = 1, 4 do T.near(paid(rides[i], r, i), fare.RATE * D, 1e-6, "ride " .. i) end
	T.eq(r[5], nil)
end)

T.test("a usable distance wins over basePrice; distance without basePrice still answers", function()
	local w = world()
	local r = event(worker(w), w, { { basePrice = 400, distance = 100 }, { distance = 100 } })
	T.near(r[1], 5, 1e-9)
	-- the engine's price is multiplied: 0 stays 0, a price it computed
	-- without telling basePrice gets the minimum
	T.near(r[2], 5, 1e-9)
end)

T.test("userdata event list: read by index", function()
	local w = world()
	local r = event(worker(w), w, T.mock.userdata({ ride(w, 100), ride(w, 1000) }))
	T.near(r[1], 5, 1e-9)
	T.eq(r[2], nil)
end)

T.test("no town test: no component read, no town lookup", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	w.compReads = 0
	for _ = 1, 20 do event(s, w, { ride(w, 100), ride(w, 900), { basePrice = 400, distance = -1 } }) end
	closeMonth(s, w)
	T.eq(w.compReads, 0)
	T.eq(w.getTownCalls, 0)
	-- the town lookup module is gone
	T.eq(fare.townsOf, nil)
	T.eq(fare.cacheFor, nil)
end)

T.test("switched off: nothing answered, nothing saved; the index stays with the core", function()
	local w = world()
	w.modParams = { city_flat_fare = 1 }
	local s = worker(w)
	s.update(nil, w.state, 1)
	withIndex(2, function()
		T.eq(event(s, w, { ride(w, 100), ride(w, 3000) }), nil)
		T.eq(priceIndex.value(), 2)
	end)
	T.eq(w.state.data and w.state.data.f and w.state.data.f.city_flat_fare, nil)
end)

T.test("other features' multipliers multiply with ours", function()
	local w = world()
	local other = { id = "other_fare", name = { ja = "x", en = "x" }, defaultEnabled = true,
		gameScript = { events = { EVENT }, handleEvent = function() return { [0] = 0.5, [1] = 2, [2] = 3 } end } }
	local s = T.gameScript({ other, fresh() }, w)
	local r = event(s, w, { ride(w, 100), ride(w, 3000) })
	-- [0] is folded into every ride once rides have [i] (core/dispatch.lua
	-- foldFare): each ride pays it exactly once, whatever the engine does
	T.eq(r[0], nil)
	T.near(r[1], 0.5 * 2 * 5, 1e-9)
	T.near(r[2], 0.5 * 3, 1e-9)
	-- the other feature's table is not changed by the multiplication
	T.eq(other.gameScript.handleEvent()[1], 2)
end)

T.test("freight and other ids: no answer, counted in the month line", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	T.eq(event(s, w, { ride(w, 100) }, "TransportVehicleSystem"), nil)
	T.eq(event(s, w, { ride(w, 100) }, "TransportVehicleSystem"), nil)
	closeMonth(s, w)
	T.eq(w.logsWith("month 10: events 0, rides 0"), 1)
	T.eq(w.logsWith("other ids: TransportVehicleSystem=2"), 1)
end)

T.test("month line: distance sources, share under D, quantiles, histogram", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	-- 10 rides with a distance: 50, 150, 150, 250, 450, 500, 700, 1200,
	-- 2500, 5000; one from basePrice (RATE x 300 m), one with neither
	local rides = {}
	for _, d in ipairs({ 50, 150, 150, 250, 450, 500, 700, 1200, 2500, 5000 }) do rides[#rides + 1] = ride(w, d) end
	rides[#rides + 1] = { basePrice = fare.RATE * 300, distance = -1 }
	rides[#rides + 1] = { basePrice = 0, distance = 0 }
	event(s, w, rides)
	closeMonth(s, w)
	local line = w.logs[#w.logs]
	T.eq(w.logsWith("city_flat_fare: month 10: events 1, rides 12 | distance from event 10, from basePrice 1, neither 1 (distance not > 0 2, basePrice not > 0 1, distance rejected 0) | at or under D (now 500 m) 7 (63.6%) | distance m: avg 1023, p25 <200, p50 <500, p75 <1300, p90 <2600 |"), 1, line)
	-- multipliers: 10, 3.33, 3.33, 2, 1.11, 1, 1, 1, 1, 1, 1.667, 1 (12 rides)
	T.eq(w.logsWith("| multiplier avg 2.287, max 10 | basePrice/distance avg 5, min 5, max 5 | flushes 1, rides of an earlier month after its line 0 |"), 1, w.logs[#w.logs - 1])
	-- the histogram on its own line, only the bins with rides
	T.eq(w.logsWith("city_flat_fare: month 10 distance histogram (100 m bins): 0-100:1 100-200:2 200-300:1 300-400:1 400-500:1 500-600:1 700-800:1 1200-1300:1 2500-2600:1 3000+:1"), 1, line)
	T.eq(slice(w).prev and slice(w).prev.h7, nil)
end)

T.test("month summary: the month line's numbers in the state for the telemetry", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	local rides = {}
	for _, d in ipairs({ 50, 150, 150, 250, 450, 500, 700, 1200, 2500, 5000 }) do rides[#rides + 1] = ride(w, d) end
	rides[#rides + 1] = { basePrice = fare.RATE * 300, distance = -1 }
	rides[#rides + 1] = { basePrice = 0, distance = 0 }
	event(s, w, rides)
	closeMonth(s, w)
	local ms = slice(w).month_summary
	T.eq(ms.month, 10)
	local v = ms.v
	T.eq(v.events, 1); T.eq(v.rides, 12); T.eq(v.by_distance, 10); T.eq(v.by_base, 1); T.eq(v.none, 1)
	T.eq(v.bad_distance, 2); T.eq(v.bad_base, 1); T.eq(v.rejected, 0); T.eq(v.short, 7)
	-- as the line: 63.6% under D, avg 1023 m, multiplier avg 2.287, max 10
	T.near(v.short_ratio, 7 / 11, 1e-9)
	T.eq(string.format("%.4g", v.dist_avg_m), "1023")
	T.eq(string.format("%.4g", v.mul_avg), "2.287")
	T.eq(v.mul_max, 10)
	T.eq(v.rate_avg, 5); T.eq(v.rate_min, 5); T.eq(v.rate_max, 5)
	T.eq(v.d_m, D)
	-- only the filled bins, as the histogram line
	T.eq(v.h1, 1); T.eq(v.h2, 2); T.eq(v.h7, nil); T.eq(v.h26, 1); T.eq(v.hover, 1)
	T.eq(v.flushes, 1); T.eq(v.late_rides, 0)
	for k, x in pairs(v) do T.eq(type(x), "number", k) end
end)

T.test("month summary: a month without rides is 0, not missing, and logs nothing", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	closeMonth(s, w)
	T.eq(w.logsWith("city_flat_fare: month 10:"), 0)
	local ms = slice(w).month_summary
	T.eq(ms.month, 10)
	T.eq(ms.v.rides, 0); T.eq(ms.v.events, 0)
	-- no ratio over 0 rides
	T.eq(ms.v.short_ratio, nil); T.eq(ms.v.mul_avg, nil); T.eq(ms.v.dist_avg_m, nil); T.eq(ms.v.rate_avg, nil)
end)

T.test("month line: counts from several workers; a month change before the grace logs the month waiting, once", function()
	-- os.time held still: the grace (real seconds) never runs out here
	atClock({ t = 1000 }, function()
	local w = world()
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).month, 10)
	-- three workers, each with its own buffer
	local ws = {}
	for i = 1, 3 do
		ws[i] = worker(w)
		event(ws[i], w, { ride(w, 100), ride(w, 1000) })
	end
	-- month 11: a fourth worker closes month 10 before the others wrote
	-- their buffers; no line yet
	w.gameTime = w.gameTime + MONTH
	local s4 = worker(w)
	s4.update(nil, w.state, 1)
	event(s4, w, { ride(w, 100) })
	T.eq(w.logsWith("month 10:"), 0)
	-- the late workers' counts still go to month 10
	for _, s in ipairs(ws) do s.update(nil, w.state, 1) end
	-- month 12: month 10's line, with every worker's counts
	w.gameTime = w.gameTime + MONTH
	s4.update(nil, w.state, 1)
	T.eq(w.logsWith("month 10: events 3, rides 6 | distance from event 6, from basePrice 0, neither 0 (distance not > 0 0, basePrice not > 0 0, distance rejected 0) | at or under D (now 500 m) 3 (50.0%)"), 1, w.logs[#w.logs - 1])
	T.eq(w.logsWith("multiplier avg 3, max 5 |"), 1)
	-- the same month is not logged again by another worker
	worker(w).update(nil, w.state, 1)
	for _, s in ipairs(ws) do s.update(nil, w.state, 1) end
	T.eq(w.logsWith("month 10:"), 1)
	-- s4's ride of month 11 is in month 11's line
	w.gameTime = w.gameTime + MONTH
	worker(w).update(nil, w.state, 1)
	T.eq(w.logsWith("month 11: events 1, rides 1 |"), 1, w.logs[#w.logs])
	-- a month without events: no line
	w.gameTime = w.gameTime + MONTH
	worker(w).update(nil, w.state, 1)
	T.eq(w.logsWith("month 12:"), 0)
	end)
end)

T.test("month line: the closed month's own number, logged after a grace of real seconds", function()
	-- in game the line at the start of month 1644 said month 1642 (it waited
	-- a whole month for late counts): the closed month comes out instead,
	-- once the other workers had a few seconds to write their counts
	local clock = { t = 1000 }
	atClock(clock, function()
		local w = world()
		worker(w).update(nil, w.state, 1)
		local s1 = worker(w)
		event(s1, w, { ride(w, 100) })
		-- month 11 starts: month 10 closes, its line waits for the grace
		w.gameTime = w.gameTime + MONTH
		local s2 = worker(w)
		s2.update(nil, w.state, 1)
		T.eq(w.logsWith("month 10:"), 0)
		T.eq(slice(w).prevMonth, 10)
		-- a late worker's counts still go to month 10
		clock.t = 1005
		s1.update(nil, w.state, 1)
		s2.update(nil, w.state, 1)
		T.eq(w.logsWith("month 10:"), 0, "within the grace")
		event(s2, w, { ride(w, 200) })
		-- the grace is over: any worker's next update logs month 10, once
		clock.t = 1000 + 20
		s2.update(nil, w.state, 1)
		T.eq(w.logsWith("city_flat_fare: month 10: events 1, rides 1 |"), 1, w.logs[#w.logs])
		T.eq(slice(w).prev, nil)
		s1.update(nil, w.state, 1)
		worker(w).update(nil, w.state, 1)
		T.eq(w.logsWith("month 10:"), 1, "not again")
		-- month 12: month 11's line (s2's ride), its own number
		w.gameTime = w.gameTime + MONTH
		s1.update(nil, w.state, 1)
		T.eq(w.logsWith("month 11:"), 0)
		-- s2 writes its month 11 buffer at its update in month 12
		s2.update(nil, w.state, 1)
		clock.t = clock.t + 21
		-- a worker that never saw the month change reads the state once and
		-- finds the line due
		worker(w).update(nil, w.state, 1)
		T.eq(w.logsWith("city_flat_fare: month 11: events 1, rides 1 |"), 1)
	end)
end)

T.test("month line: rides of a month whose line is out are counted in the next line", function()
	local clock = { t = 1000 }
	atClock(clock, function()
		local w = world()
		worker(w).update(nil, w.state, 1)
		local sleeper = worker(w)
		event(sleeper, w, { ride(w, 100), ride(w, 200) })
		w.gameTime = w.gameTime + MONTH
		local s2 = worker(w)
		s2.update(nil, w.state, 1)
		clock.t = 1021
		s2.update(nil, w.state, 1)
		T.eq(w.logsWith("month 10: events 0, rides 0"), 0, "nothing reached month 10: no line")
		-- the sleeping worker wakes after month 10's line: its 2 rides go
		-- to month 11, counted as late
		sleeper.update(nil, w.state, 1)
		T.eq(slice(w).cur.lateRides, 2)
		w.gameTime = w.gameTime + MONTH
		s2.update(nil, w.state, 1)
		clock.t = 1100
		s2.update(nil, w.state, 1)
		T.eq(w.logsWith("month 11: events 1, rides 2 |"), 1, w.logs[#w.logs])
		T.eq(w.logsWith("rides of an earlier month after its line 2 |"), 1)
	end)
end)

T.test("month line: a month change before the grace is over logs the waiting month with its number", function()
	local clock = { t = 1000 }
	atClock(clock, function()
		local w = world()
		local s = worker(w)
		s.update(nil, w.state, 1)
		event(s, w, { ride(w, 100) })
		w.gameTime = w.gameTime + MONTH
		s.update(nil, w.state, 1)
		event(s, w, { ride(w, 100), ride(w, 100) })
		w.gameTime = w.gameTime + MONTH
		s.update(nil, w.state, 1)
		T.eq(w.logsWith("month 10: events 1, rides 1 |"), 1)
		T.eq(slice(w).prevMonth, 11)
		-- a save from before prevMonth/prevAt: the month before the open
		-- one, at once
		local sl = slice(w)
		sl.prevMonth, sl.prevAt = nil, nil
		worker(w).update(nil, w.state, 1)
		T.eq(w.logsWith("month 11: events 1, rides 2 |"), 1)
	end)
end)

T.test("month line: months skipped (a load) log the open month at once", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { ride(w, 100) })
	w.gameTime = w.gameTime + 3 * MONTH
	s.update(nil, w.state, 1)
	T.eq(w.logsWith("month 10: events 1"), 1)
	T.eq(slice(w).prev, nil)
	T.eq(slice(w).month, 13)
end)

T.test("ride samples: the first 5 events of a save, across workers, value and type", function()
	local w = world()
	worker(w).update(nil, w.state, 1)
	for _ = 1, 4 do
		local s = T.worker("city_flat_fare", w)
		event(s, w, { { basePrice = 1000 }, ride(w, 100) })
		event(s, w, { ride(w, 1000) })
	end
	T.eq(w.logsWith("ride sample "), 5)
	T.eq(w.logsWith("ride sample 1/5: 2 rides in the event; first: distance=nil (nil), basePrice=1000 (number), distance from base = 277.1 m, x1.805 (D 500 m, price index 1), line=nil"), 1, w.logs[1])
	T.eq(w.logsWith("ride sample 2/5: 1 rides in the event; first: distance=1000 (number), basePrice=5000 (number), distance from distance = 1000 m, x1 "), 1, w.logs[2])
	T.eq(w.logsWith("ride sample 5/5"), 1)
	T.eq(slice(w).first, 5)
end)

T.test("an older save's data (stateVersion 1, town counts) starts over", function()
	local w = world()
	w.state.data = { f = { city_flat_fare = { token = "old", month = 10, cur = { ["in"] = 5, groupReads = 3 }, first = 5 } },
		v = { city_flat_fare = 1 } }
	local s = worker(w)
	s.update(nil, w.state, 1)
	T.eq(slice(w).cur["in"], nil)
	T.eq(slice(w).cur.groupReads, nil)
	T.truthy(slice(w).token ~= "old")
	event(s, w, { ride(w, 100) })
	T.eq(w.logsWith("ride sample 1/5"), 1)
end)

T.test("a buffer of another save is dropped, not merged", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { ride(w, 100) })
	-- a load: the same Lua state, another save's state (fresh)
	w.state = T.mock.engineState()
	s.update(nil, w.state, 1)
	w.gameTime = w.gameTime + MONTH
	s.update(nil, w.state, 1)
	T.eq(w.logsWith("month 10: events"), 0)
end)

T.test("onDisable resets the counts; other workers' buffers are dropped", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	for _ = 1, 3 do event(s, w, { ride(w, 100) }) end
	-- s keeps 3 events buffered; another worker's buffer reached the state
	local s2 = worker(w)
	event(s2, w, { ride(w, 100) })
	s2.update(nil, w.state, 1)
	w.gameTime = w.gameTime + MONTH
	s2.update(nil, w.state, 1)
	local token = slice(w).token
	T.truthy(slice(w).first > 0)
	T.truthy(slice(w).prev ~= nil)
	w.modParams = { city_flat_fare = 1 }
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).first, 0)
	T.eq(slice(w).prev, nil)
	T.eq(slice(w).month, nil)
	T.eq(slice(w).cur.events, 0)
	T.truthy(slice(w).token ~= token)
	-- on again: s's old buffer belongs to the old token and is not merged
	w.modParams = {}
	s.update(nil, w.state, 1)
	T.eq(slice(w).cur.events, 0)
	T.eq(slice(w).cur.flushes, 0)
end)

-- the load marker postRunFn writes (core/load_marker.lua): stamp = this load
local MARKER = "hummer_age_of_mobility::/core/aom_load_marker.res"
local function withLoad(w, stamp)
	w.genericRep({ { MARKER, { status = "applied", stamp = stamp } } })
end

T.test("ride samples and counts start over with each load of the same save", function()
	local w = world()
	withLoad(w, "L1")
	local s = worker(w)
	s.update(nil, w.state, 1)
	for _ = 1, 6 do event(s, w, { ride(w, 100) }) end
	T.eq(w.logsWith("ride sample "), 5)
	-- the same save loaded again, the same Lua state (its buffer holds one
	-- event of the earlier load)
	withLoad(w, "L2")
	event(s, w, { ride(w, 100) })
	T.eq(w.logsWith("ride sample "), 5, "s's buffer is still the old load's")
	closeMonth(s, w)
	-- the old load's buffer was dropped: month 10 has only what reached
	-- the state before (no flush happened in L1: none)
	T.eq(w.logsWith("month 10: events"), 0, w.logs[#w.logs])
	local s2 = worker(w)
	event(s2, w, { ride(w, 100) })
	T.eq(w.logsWith("ride sample 1/5"), 2)
	T.eq(slice(w).firstStamp, "L2")
end)

T.test("flush: every FLUSH_ITEMS rides, and not into a month no update opened", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	local rides = {}
	for i = 1, 250 do rides[i] = ride(w, 100) end
	event(s, w, rides)
	T.eq(slice(w).cur.rides, 0)
	event(s, w, rides)
	T.eq(slice(w).cur.rides, 500)
	T.eq(slice(w).cur.h2, 500)
	T.eq(slice(w).cur.mulMax, 5)
	-- month 11 started, no update yet: the 500 rides of month 11 wait
	w.gameTime = w.gameTime + MONTH
	event(s, w, rides); event(s, w, rides)
	T.eq(slice(w).cur.rides, 500)
	T.eq(slice(w).month, 10)
	-- the update opens month 11 and the next event writes them there
	s.update(nil, w.state, 1)
	event(s, w, { ride(w, 100) })
	T.eq(slice(w).prev.rides, 500)
	T.eq(slice(w).cur.rides, 501)
	-- the maximum is merged as a maximum, not a sum
	T.eq(slice(w).cur.mulMax, 5)
end)

T.test("cost: the state is not read per event", function()
	local w = world()
	local gets = 0
	local get = w.state.get
	w.state.get = function(self) gets = gets + 1; return get(self) end
	local s = worker(w)
	s.update(nil, w.state, 1)
	for _ = 1, 10 do event(s, w, { ride(w, 100) }) end
	-- after the 5 samples, one worker with a buffer reads nothing
	gets = 0
	for _ = 1, 50 do event(s, w, { ride(w, 100), ride(w, 3000) }) end
	T.eq(gets, 0)
end)

T.test("state unreadable: fares still go, no sample lines, no error", function()
	local w = world()
	w.state.get = function() error("unreadable") end
	local s = worker(w)
	s.update(nil, w.state, 1)
	for _ = 1, 3 do
		local r = event(s, w, { ride(w, 100) })
		T.near(r[1], 5, 1e-9)
	end
	T.eq(w.logsWith("ride sample"), 0)
	T.eq(w.logsWith("failed"), 0)
end)

T.test("fare.multiplier: sources and bad inputs", function()
	T.eq(fare.multiplier(100, 500, 500, 1), 5)
	T.eq(select(2, fare.multiplier(100, 500, 500, 1)), "distance")
	T.eq(fare.multiplier(1000, 5000, 500, 3), 3)
	T.eq(select(2, fare.multiplier("100", nil, 500, 1)), "distance")
	T.near(fare.multiplier(nil, fare.RATE * 250, 500, 1), 2, 1e-9)
	T.eq(select(2, fare.multiplier(-1, fare.RATE * 250, 500, 1)), "base")
	T.eq(select(2, fare.multiplier(nil, nil, 500, 1)), "none")
	T.eq(fare.multiplier(nil, nil, 500, 2), 2)
	-- a D that is not a positive number: the index only
	for _, d in ipairs({ 0, -1, 0 / 0, "x" }) do
		T.eq(fare.multiplier(100, 500, d, 2), 2, tostring(d))
	end
end)

T.test("event distance out of the basePrice band: distance from basePrice, counted", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	-- a distance in km (0.1 for 100 m): basePrice / distance is 1000x RATE
	local km = { basePrice = fare.RATE * 100, distance = 0.1 }
	-- and one far too long for its price
	local long = { basePrice = fare.RATE * 100, distance = 100000 }
	-- inside the band (a vehicle at 3x the default rate) it is used
	local dear = { basePrice = 3 * fare.RATE * 100, distance = 100 }
	local r = event(s, w, { km, long, dear })
	T.near(paid(km, r, 1), fare.RATE * D, 1e-6)
	T.near(paid(long, r, 2), fare.RATE * D, 1e-6)
	T.near(paid(dear, r, 3), 3 * fare.RATE * D, 1e-6)
	closeMonth(s, w)
	T.eq(w.logsWith("distance from event 1, from basePrice 2, neither 0 (distance not > 0 0, basePrice not > 0 0, distance rejected 2)"), 1, w.logs[#w.logs - 1])
	T.eq(w.logsWith("basePrice/distance avg 1207, min 0.003609, max 3609"), 1, w.logs[#w.logs - 1])
end)

T.test("distance from basePrice with price index 2: the minimum and the long ride x2", function()
	local w = world()
	withIndex(2, function()
		local short = { basePrice = fare.RATE * 100, distance = -1 }
		local long = { basePrice = fare.RATE * 2000, distance = -1 }
		local r = event(worker(w), w, { short, long })
		T.near(paid(short, r, 1), 2 * fare.RATE * D, 1e-6)
		T.eq(r[2], 2)
	end)
end)

T.test("tiny distances: the multiplier stays finite (floor 1 m)", function()
	local w = world()
	local r = event(worker(w), w, { { basePrice = 1e-300, distance = 1e-310 }, { distance = 0.5 } })
	T.eq(r[1], D)
	T.eq(r[2], D)
	T.eq(fare.MIN_DISTANCE, 1)
end)

T.test("month line: every ride over 3000 m gives >=3000 quantiles", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { ride(w, 4000), ride(w, 9000) })
	closeMonth(s, w)
	T.eq(w.logsWith("distance m: avg 6500, p25 >=3000, p50 >=3000, p75 >=3000, p90 >=3000 |"), 1, w.logs[#w.logs - 1])
	T.eq(w.logsWith("at or under D (now 500 m) 0 (0.0%)"), 1)
	T.eq(w.logsWith("histogram (100 m bins): 3000+:2"), 1)
end)

-- The player-facing texts say what the fare does and nothing else: not how
-- the code finds the distance (its fallbacks are the code's business) and
-- not how it differs from the town flat fare of an unpublished version.
local OLD_WORDS = {
	"町の判定", "町の中か外か", "町の中か外", "取れるとき", "取れないとき", "初期設定の額で",
	"no town test", "town test", "Whether the stops are in a town", "gives the ride's distance",
	"otherwise the minimum is",
}

local function readFile(rel)
	local h = assert(io.open(T.root .. "/" .. rel, "r"))
	local s = h:read("*a")
	h:close()
	return s
end

T.test("player texts: the fare's gist only (no implementation, no old version); the same in every place", function()
	local texts = {
		["F.name"] = f.name, ["F.description"] = f.description,
	}
	for _, p in ipairs(f.params or {}) do
		texts["param " .. p.key .. " name"] = p.name
		texts["param " .. p.key .. " tooltip"] = p.tooltip
	end
	for k, t in pairs(texts) do
		for _, lang in ipairs({ "ja", "en" }) do
			for _, w in ipairs(OLD_WORDS) do T.eq(t[lang]:find(w, 1, true), nil, k .. " " .. lang .. ": " .. w) end
		end
	end
	-- the files the player reads (strings.json and modinfo are made from the
	-- feature and tools/generate.lua; the docs are written by hand)
	for _, rel in ipairs({ "strings.json", "mod.json", "_metadata/modinfo.json", "docs/modio_description.md", "tools/generate.lua" }) do
		local s = readFile(rel)
		for _, w in ipairs(OLD_WORDS) do T.eq(s:find(w, 1, true), nil, rel .. ": " .. w) end
	end
	-- what it says: one flat amount up to D, vanilla's distance price
	-- beyond, no boarding charge, paid on every change, the price index
	local ja, en = f.description.ja, f.description.en
	for _, w in ipairs({ "最低距離までの短い乗車は一律の額", "バニラと同じ距離比例", "初乗りなし", "乗り換えるたびに払います", "物価指数に連動" }) do
		T.truthy(ja:find(w, 1, true), w)
	end
	for _, w in ipairs({ "one flat amount", "vanilla's distance price", "no boarding charge", "every change", "price index" }) do
		T.truthy(en:find(w, 1, true), w)
	end
	local docs = readFile("docs/modio_description.md")
	T.truthy(docs:find("| 最低距離運賃（短い乗車は一律） | 最低距離（初期設定 500 m）までの短い乗車は一律の額", 1, true))
	T.truthy(docs:find("| Minimum-distance fare | A short ride up to the minimum distance (500 m by default) pays one flat amount", 1, true))
end)
