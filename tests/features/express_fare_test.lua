-- express_fare: lines rated by their running speed (straight line
-- between stops over the sum of sectionTimes, the stops not counted:
-- D-20261221-10) against the thresholds by decade (D-20261201-12,
-- D-20261221-10); rated lines' passengers pay +15% / +30-60% by decade / +100% (super express, railways from 1981).
local T = ...

local f = T.feature("express_fare")
local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"
local psx = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"

local FARE = "OnCalcTicketPrice"
local PAX = "SimEntityAtVehicleSystem"
local MONTH = 1e6
local RAIL, ROAD = 1, 0
-- api.type.enum.TransportMode (the values are the mock's own)
local TM = { PERSON = 0, CARGO = 1, CAR = 2, BUS = 3, TRUCK = 4, TRAM = 5, ELECTRIC_TRAM = 6, TRAIN = 7, ELECTRIC_TRAIN = 8,
	AIRCRAFT = 9, SHIP = 10, SMALL_AIRCRAFT = 11, SMALL_SHIP = 12, TRAM_TRACK = 13, ELECTRIC_TRAM_TRACK = 14 }
-- config.transportModes as vanilla's GUI reads it: by the enum value
local TRAIN_MODES = { [TM.PERSON] = true, [TM.ELECTRIC_TRAIN] = true }
local LIGHTRAIL_MODES = { [TM.PERSON] = true, [TM.ELECTRIC_TRAIN] = true, [TM.ELECTRIC_TRAM_TRACK] = true }

local function world()
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	w.gameTime = 10 * MONTH + 1
	w.year = 1980
	api.type.enum.Carrier = { ROAD = ROAD, RAIL = RAIL, TRAM = 2, AIR = 3, WATER = 4, OTHER = 5 }
	api.type.enum.TransportVehicleState = { IN_DEPOT = 0, EN_ROUTE = 1, AT_TERMINAL = 2, GOING_TO_DEPOT = 3 }
	api.type.enum.TransportMode = TM
	w.lineVehicles = {}
	api.engine.system.transportVehicleSystem = {
		getLineVehicles = function(l) return T.mock.userdata(w.lineVehicles[l] or {}) end,
	}
	return w
end

-- a line through points { {x, y}, ... } (one station each, in a group)
local function addLine(w, id, pts)
	local stops = {}
	for i, p in ipairs(pts) do
		local sg, st = id * 100 + i, id * 100 + 50 + i
		w.add(st, "BOUNDING_VOLUME", { bbox = { min = { x = p[1] - 5, y = p[2] - 5, z = 0 }, max = { x = p[1] + 5, y = p[2] + 5, z = 9 } } })
		w.add(sg, "STATION_GROUP", { stations = T.mock.userdata({ st }) })
		stops[i] = { stationGroup = sg, station = 0, terminal = 0 }
	end
	w.add(id, "LINE", { stops = T.mock.userdata(stops) })
	w.lineVehicles[id] = w.lineVehicles[id] or {}
end

-- a vehicle that runs the line's n stops in lapMs, evenly, its newest
-- departure at stop opts.s (default 1) opts.age ms ago
local function addVehicle(w, id, line, n, lapMs, opts)
	opts = opts or {}
	local s = opts.s or 1
	local newest = w.gameTime - (opts.age or 1000)
	local dep, sec = {}, {}
	for k = 0, n - 1 do dep[(s - 1 - k) % n + 1] = newest - k * lapMs / n end
	for i = 1, n do sec[i] = lapMs / n / 1000 end
	local tv = {
		carrier = opts.carrier or RAIL, userStopped = opts.stopped or false, state = opts.state or 1, depot = opts.depot or -1,
		noPath = false, line = line, stopIndex = 0,
		config = (opts.capacities or opts.modes) and { capacities = opts.capacities and T.mock.userdata(opts.capacities) or nil,
			transportModes = opts.modes and T.mock.userdata(opts.modes) or nil } or nil,
		lineStopDepartures = T.mock.userdata(dep), sectionTimes = T.mock.userdata(opts.sections or sec),
	}
	w.add(id, "TRANSPORT_VEHICLE", tv)
	table.insert(w.lineVehicles[line], id)
	return tv
end

-- lap ms of a line of lapLength m at kmh
local function lapFor(lapLength, kmh)
	return lapLength / (kmh / 3.6) * 1000
end

local function update(s, w) s.update(nil, w.state, 1) end

local function slice(w) return w.state.data and w.state.data.f.express_fare end

local function ride(line, i)
	return { vehicleEntity = 1, lineEntity = line, simEntity = 1000 + (i or 0), basePrice = 5000, distance = 1000 }
end

------------------------------------------------------------------------
-- the reference
------------------------------------------------------------------------

-- the table of D-20261221-10 (the thresholds; the rates of D-20261201-12
-- kept), written out here as the goal has it: decade, express, limited,
-- the limited express's multiplier
local SPEC = {
	{ 1900, 44, 55, 1.30 }, { 1910, 49, 60, 1.30 }, { 1920, 54, 64, 1.30 }, { 1930, 62, 75, 1.30 },
	{ 1940, 70, 85, 1.40 }, { 1950, 75, 88, 1.40 }, { 1960, 80, 90, 1.50 }, { 1970, 80, 92, 1.50 },
	{ 1980, 80, 94, 1.60 },
}

T.test("table: every decade's thresholds and rate as the goal's table (D-20261221-10), the express its own column", function()
	T.eq(#model.DECADES, #SPEC)
	for i, r in ipairs(SPEC) do
		local d, ex, lim, m = r[1], r[2], r[3], r[4]
		for _, y in ipairs({ d, d + 5, d + 9 }) do
			local th = model.thresholds(y)
			T.eq(th.decade, d, "decade of " .. y)
			T.eq(th.limited, lim, "limited " .. y)
			T.eq(th.express, ex, "express " .. y)
			T.eq(th.limitedMult, m, "rate " .. y)
		end
		local row = model.decadeRows()[i]
		T.eq(row.decade, d); T.eq(row.limited, lim); T.eq(row.express, ex); T.eq(row.mult, m)
	end
	-- whole km/h: the rating's numbers are the ones shown
	for _, row in ipairs(model.decadeRows()) do
		T.eq(row.express, math.floor(row.express)); T.eq(row.limited, math.floor(row.limited))
	end
	-- the express is a column of the table, no longer a ratio of the limited
	-- express (D-20261221-10 replaces D-20261201-12's x 0.8)
	T.eq(model.EXPRESS_RATIO, nil)
	for _, x in ipairs(model.DECADES) do T.truthy(tonumber(x.express), "express column, " .. x.decade) end
	-- the super tier unchanged: 150 km/h from 1981, +100%
	T.eq(model.SUPER_KMH, 150); T.eq(model.SUPER_YEAR, 1981); T.eq(model.SUPER_MULT, 2.00)
	T.eq(model.thresholds(1980).super, nil); T.eq(model.thresholds(1981).super, 150)
end)

T.test("table: the edges of the decades and of the rates; before 1900, nil and after 1990", function()
	local function lim(y) return model.thresholds(y).limited end
	local function rate(y) return model.thresholds(y).limitedMult end
	T.eq(lim(1909), 55); T.eq(lim(1910), 60)
	T.eq(lim(1939), 75); T.eq(lim(1940), 85)
	T.eq(rate(1939), 1.30); T.eq(rate(1940), 1.40)
	T.eq(rate(1959), 1.40); T.eq(rate(1960), 1.50)
	T.eq(rate(1979), 1.50); T.eq(rate(1980), 1.60)
	T.eq(lim(1989), 94)
	-- from 1990 the 1980s' row holds
	for _, y in ipairs({ 1990, 1999, 2000, 2035, 2100 }) do
		local th = model.thresholds(y)
		T.eq(th.decade, 1980, tostring(y)); T.eq(th.limited, 94); T.eq(th.express, 80); T.eq(th.limitedMult, 1.60)
	end
	-- the game starts in 1900 (D-20261124-07): before it, nil or not a
	-- number, the first row, never an error
	for _, y in ipairs({ 1850, 1899 }) do T.eq(model.thresholds(y).limited, 55) end
	T.eq(model.thresholds(nil).limited, 55)
	T.eq(model.thresholds(nil).express, 44)
	T.eq(model.thresholds("x").limited, 55)
	T.eq(model.thresholds(0 / 0).limited, 55)
	T.eq(model.thresholds(nil).super, nil)
	-- a year given as a string of digits reads as the number
	T.eq(model.thresholds("1945").limited, 85)
end)

T.test("table: the same in every cultural region; a region or a factor passed along is not read", function()
	for y = 1900, 2040, 7 do
		local base = model.thresholds(y)
		for _, r in ipairs({ "europe", "north_america", "japan", "mars", nil }) do
			for _, c in ipairs({ 0.6, 1.0, "x" }) do
				local th = model.thresholds(y, r, c)
				T.eq(th.limited, base.limited); T.eq(th.express, base.express); T.eq(th.limitedMult, base.limitedMult)
				T.eq(th.super, base.super)
			end
		end
	end
	-- nothing of the car, the factor or the floor is left in the model
	for _, k in ipairs({ "carKmh", "CAR_SCALE", "LIMITED_RATES", "LIMITED_FLOOR_KMH", "DEFAULT_COEF", "coefOf", "coefText", "currentCoef", "isFloor", "limitedMult" }) do
		T.eq(model[k], nil, k)
	end
	local th = model.thresholds(1980)
	T.eq(th.car, nil); T.eq(th.coef, nil); T.eq(th.floor, nil)
end)

T.test("table: tuning a row moves the thresholds and the rating together", function()
	local saved = model.DECADES[5]
	model.DECADES[5] = { decade = 1940, express = 73, limited = 91, mult = 1.45 }
	local ok, err = pcall(function()
		local th = model.thresholds(1944)
		T.eq(th.limited, 91); T.eq(th.express, 73); T.eq(th.limitedMult, 1.45)
		T.eq((model.tier(91, th)), "limited")
		T.eq(select(2, model.tier(91, th)), 1.45)
		T.eq((model.tier(90.9, th)), "express")
		T.eq((model.tier(73, th)), "express")
		T.eq((model.tier(72.9, th)), nil)
	end)
	model.DECADES[5] = saved
	if not ok then error(err, 0) end
end)

T.test("tiers: at the express threshold an express, at the limited one a limited express (the value itself the tier above)", function()
	local th = model.thresholds(1980)
	local function tier(v) return (model.tier(v, th)) end
	T.eq(tier(94), "limited")
	T.eq(select(2, model.tier(94, th)), 1.60)
	T.eq(tier(93.99), "express")
	T.eq(tier(80), "express")
	T.eq(select(2, model.tier(85, th)), 1.15)
	T.eq(tier(79.99), nil)
	T.eq(select(2, model.tier(10, th)), 1)
	T.eq(tier(nil), nil)
	T.eq(select(2, model.tier(90, nil)), 1)
	-- 1900: 55 / 44 (D-20261221-10)
	local th00 = model.thresholds(1900)
	T.eq((model.tier(55, th00)), "limited")
	T.eq(select(2, model.tier(55, th00)), 1.30)
	T.eq((model.tier(54.9, th00)), "express")
	T.eq((model.tier(44, th00)), "express")
	T.eq((model.tier(43.9, th00)), nil)
	-- 1953: 88 / 75
	local th53 = model.thresholds(1953)
	for _, v in ipairs({ 52.5, 74.9 }) do T.eq((model.tier(v, th53)), nil, tostring(v)) end
	T.eq((model.tier(87.9, th53)), "express")
	-- the super tier unchanged: 150 from 1981, railways only
	T.eq(model.thresholds(1980).super, nil)
	T.eq(model.thresholds(1981).super, 150)
	T.eq((model.tier(150, model.thresholds(1981))), "super")
	T.eq(select(2, model.tier(150, model.thresholds(1981))), 2.00)
	T.eq((model.tier(150, model.thresholds(1980))), "limited")
	T.eq((model.tier(150, model.forLine(model.thresholds(1981), false))), "limited")
end)

T.test("decade change: the same smoothed speed changes its tier and fare at the turn of the decade (lineMonth)", function()
	-- 80 km/h: a limited express in 1939 (75), an express in 1940 (70..85)
	local prev = { v = 80, at = 10 }
	local r39 = model.lineMonth(prev, nil, 11, model.forLine(model.thresholds(1939), true))
	T.eq(r39.tier, "limited"); T.eq(r39.m, 1.30)
	local r40 = model.lineMonth(prev, nil, 11, model.forLine(model.thresholds(1940), true))
	T.eq(r40.tier, "express"); T.eq(r40.m, 1.15)
	T.eq(r40.v, 80)
	-- 89 km/h: limited +40% in 1959 (88), express in 1960 (80..90)
	local r59 = model.lineMonth({ v = 89, at = 10 }, nil, 11, model.thresholds(1959))
	T.eq(r59.tier, "limited"); T.eq(r59.m, 1.40)
	local r60 = model.lineMonth({ v = 89, at = 10 }, nil, 11, model.thresholds(1960))
	T.eq(r60.tier, "express"); T.eq(r60.m, 1.15)
	-- 93 km/h: limited +50% in 1979 (92), express in 1980 (80..94)
	T.eq(model.lineMonth({ v = 93, at = 10 }, nil, 11, model.thresholds(1979)).m, 1.50)
	T.eq(model.lineMonth({ v = 93, at = 10 }, nil, 11, model.thresholds(1980)).m, 1.15)
	-- a fast line keeps its tier, the rate goes up: 130 km/h 1979 +50%, 1980 +60%
	T.eq(model.lineMonth({ v = 130, at = 10 }, nil, 11, model.thresholds(1979)).m, 1.50)
	T.eq(model.lineMonth({ v = 130, at = 10 }, nil, 11, model.thresholds(1980)).m, 1.60)
	-- and an express can drop to none: 60 km/h in 1929 (54..64) and 1930 (62..)
	T.eq(model.lineMonth({ v = 60, at = 10 }, nil, 11, model.thresholds(1929)).tier, "express")
	T.eq(model.lineMonth({ v = 60, at = 10 }, nil, 11, model.thresholds(1930)).tier, nil)
end)

T.test("expected speeds: untouched by the express fare's table (passenger_speed_xp's values as before D-20261201-12)", function()
	-- town / intercity per decade 1900..2050, as the table was before the
	-- express fare stopped reading it
	local WANT = {
		north_america = "1.4/2.4,1.8/3.1,2.5/4.3,3.3/5.7,3.8/7.1,4.2/9.9,4.2/12.5,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15",
		europe = "1.4/2.4,1.7/2.9,2.1/3.6,2.5/4.3,3.3/7.1,3.8/7.9,4.2/10.4,4.2/12.8,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15",
		japan = "1.4/2.4,1.5/2.6,1.7/2.9,2.1/3.6,2.5/4.3,3.3/6.4,3.8/7.9,4.2/10.4,4.2/12.8,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15,4.2/15",
	}
	for r, want in pairs(WANT) do
		local row = {}
		for d = 1900, 2050, 10 do
			local e = psx.expectedFor(d, r)
			row[#row + 1] = tostring(e.townKmh) .. "/" .. tostring(e.intercityKmh)
		end
		T.eq(table.concat(row, ","), want, r)
	end
end)

T.test("limited express multiplier of a saved th: its own, else its year's row", function()
	T.eq(model.limitedMultOf({ limitedMult = 1.45 }), 1.45)
	T.eq(model.limitedMultOf({ year = 1965 }), 1.50)
	T.eq(model.limitedMultOf({ year = 1999 }), 1.60)
	T.eq(model.limitedMultOf({}), 1.30)
	T.eq(model.limitedMultOf(nil), 1.30)
	T.eq(model.limitedMultOf({ limitedMult = 0, year = 1945 }), 1.40)
end)

------------------------------------------------------------------------
-- measuring
------------------------------------------------------------------------

T.test("straight line: a lap goes back to the first stop; a missing stop or fewer than 2 give nil", function()
	T.near(model.straightLength({ { x = 0, y = 0 }, { x = 3000, y = 4000 } }), 10000, 1e-9)
	T.near(model.straightLength({ { x = 0, y = 0 }, { x = 1000, y = 0 }, { x = 1000, y = 1000 } }), 2000 + math.sqrt(2) * 1000, 1e-6)
	T.eq(model.straightLength({ { x = 0, y = 0 }, false }), nil)
	T.eq(model.straightLength({ { x = 0, y = 0 } }), nil)
	T.eq(model.straightLength(nil), nil)
	T.eq(model.straightLength({}), nil)
end)

T.test("lap: from the departures with the stops in them, the missing section by its share; the sum of the sections (s) apart", function()
	-- 3 stops, newest at stop 2: left 1 at 100, 2 at 400, 3 at -200 (a lap before)
	local lap, sum = model.vehicleLap({ 100, 400, 0 }, { 3, 3, 3 }, 3, nil)
	T.eq(lap, nil, "a stop never left: unvisited")
	T.eq(sum, "unvisited")
	T.eq(select(2, model.vehicleLap({ 100, -5, 50 }, { 3, 3, 3 }, 3)), "unvisited")
	-- sectionTimes in game s, the departures in game ms. Even: 3 sections
	-- of 1 s, no stop, newest at 2: dep2 = 5000, dep1 = 4000, dep3 = 3000
	lap, sum = model.vehicleLap({ 4000, 5000, 3000 }, { 1, 1, 1 }, 3, 5100)
	T.near(lap, 3000, 1e-9)
	T.eq(sum, 3)
	-- uneven: sections of 1, 2, 3 s (1->2, 2->3, 3->1), no stop; newest at
	-- 1 (t = 10000): left 3 at 7000, 2 at 5000. Missing: section 1 (1->2,
	-- 1 s): lap = 5000 x 6 / 5 = 6000, exact
	lap, sum = model.vehicleLap({ 10000, 5000, 7000 }, { 1, 2, 3 }, 3, 10000)
	T.near(lap, 6000, 1e-9)
	T.eq(sum, 6)
	-- the same sections with a stop of 1 s at every stop: left 2 at 3000, 3
	-- at 6000 (2 s running, 1 s at 3), 1 at 10000. The lap with the stops
	-- grows (7000 x 6 / 5, the stop at 2 not in it); the running time, the
	-- speed's (D-20261221-10), stays 6 s
	lap, sum = model.vehicleLap({ 10000, 3000, 6000 }, { 1, 2, 3 }, 3, 10000)
	T.near(lap, 8400, 1e-9)
	T.eq(sum, 6)
	-- the order is broken (a stop skipped): 2 left after 1 though 1 is newest
	T.eq(select(2, model.vehicleLap({ 10000, 9000, 7000 }, { 1, 1, 1 }, 3)), "order")
	-- the line has another number of stops than the vehicle's record
	T.eq(select(2, model.vehicleLap({ 1, 2 }, { 1, 1 }, 3)), "stops")
	T.eq(select(2, model.vehicleLap(nil, { 1, 1 }, 2)), "stops")
	T.eq(select(2, model.vehicleLap({ 1, 2 }, { 1, 1 }, 1)), "stops")
	-- sectionTimes empty, short or 0
	T.eq(select(2, model.vehicleLap({ 4000, 5000, 3000 }, {}, 3)), "sections")
	T.eq(select(2, model.vehicleLap({ 4000, 5000, 3000 }, { 1, 0, 1 }, 3)), "sections")
	T.eq(select(2, model.vehicleLap({ 4000, 5000, 3000 }, { 1, 1 }, 3)), "sections")
	-- stale: the newest departure more than STALE_LAPS laps ago
	T.eq(select(2, model.vehicleLap({ 4000, 5000, 3000 }, { 1, 1, 1 }, 3, 5000 + 3000 * model.STALE_LAPS + 1)), "stale")
	T.truthy(model.vehicleLap({ 4000, 5000, 3000 }, { 1, 1, 1 }, 3, 5000 + 3000 * model.STALE_LAPS))
	-- 2 stops (there and back)
	T.near(model.vehicleLap({ 2000, 1000 }, { 1, 1 }, 2), 2000, 1e-9)
end)

T.test("median and speed", function()
	T.eq(model.median({ 3, 1, 2 }), 2)
	T.eq(model.median({ 4, 1, 2, 3 }), 2.5)
	T.eq(model.median({}), nil)
	T.near(model.speedKmh(20000, 800000), 90, 1e-9)
	T.eq(model.speedKmh(0, 800000), nil)
	T.eq(model.speedKmh(20000, 0), nil)
end)

T.test("smoothing: the first month as measured, then half and half; kept STALE_MONTHS without a sample; a long gap starts over", function()
	local th = model.thresholds(1980)
	local r = model.lineMonth(nil, 100, 10, th)
	T.eq(r.v, 100)
	T.eq(r.tier, "limited")
	T.eq(r.at, 10)
	r = model.lineMonth(r, 80, 11, th)
	T.eq(r.v, 90)
	T.eq(r.tier, "express")
	T.eq(r.raw, 80)
	-- no sample: kept for STALE_MONTHS, then gone
	local k = model.lineMonth(r, nil, 11 + model.STALE_MONTHS, th)
	T.eq(k.v, 90)
	T.eq(k.raw, nil)
	T.eq(k.at, 11)
	T.eq(model.lineMonth(r, nil, 12 + model.STALE_MONTHS, th), nil)
	T.eq(model.lineMonth(nil, nil, 3, th), nil)
	-- after a gap longer than that, a new sample is taken as it is
	T.eq(model.lineMonth(r, 50, 13 + model.STALE_MONTHS, th).v, 50)
	-- a record from a later month (a clock gone back) is not blended
	T.eq(model.lineMonth({ v = 90, at = 20 }, 50, 10, th).v, 50)
end)

------------------------------------------------------------------------
-- the game script
------------------------------------------------------------------------

-- a 10 km two-stop line (20 km lap) at kmh, with vehicles
local function fastLine(w, id, kmh, vehicles, opts)
	addLine(w, id, { { 0, 0 }, { 10000, 0 } })
	for i = 1, vehicles or 2 do addVehicle(w, id * 10 + i, id, 2, lapFor(20000, kmh), opts) end
end

T.test("game script: a line rated in the month; its rides pay x1.60 (1980: +60%), other lines' rides nothing", function()
	local w = world()
	fastLine(w, 7, 130)
	fastLine(w, 8, 40)
	local s = T.worker("express_fare", w)
	update(s, w)
	local st = slice(w)
	T.eq(st.month, 10)
	T.near(st.lines["7"].v, 130, 0.05)
	T.eq(st.lines["7"].tier, "limited")
	T.eq(st.express["7"], 1.60)
	T.eq(st.express["8"], nil)
	T.eq(st.lines["8"].tier, nil)
	-- the saved thresholds: the 1980s' row, the year kept (events.lua and
	-- ship_rework read it), nothing of the car, the factor or the floor
	T.eq(st.th.limited, 94); T.eq(st.th.express, 80); T.eq(st.th.decade, 1980); T.eq(st.th.year, 1980)
	T.eq(st.th.limitedMult, 1.60)
	T.eq(st.th.car, nil); T.eq(st.th.coef, nil); T.eq(st.th.floor, nil)
	local res = s.handleEvent(nil, w.state, "", PAX, FARE, T.mock.userdata({ ride(7, 1), ride(8, 2), ride(7, 3) }))
	T.eq(res[1], 1.60)
	T.eq(res[2], nil)
	T.eq(res[3], 1.60)
	-- freight and other ids: nothing
	T.eq(s.handleEvent(nil, w.state, "", "TransportVehicleSystem", FARE, { ride(7) }), nil)
	-- no rated line among the rides: nothing
	T.eq(s.handleEvent(nil, w.state, "", PAX, FARE, { ride(8) }), nil)
	T.eq(s.handleEvent(nil, w.state, "", PAX, FARE, nil), nil)
	-- the same month again measures nothing
	local sets = w.state.sets
	update(T.worker("express_fare", w), w)
	T.eq(w.state.sets, sets)
end)

T.test("game script: express at the express threshold, the next month smoothed, a new worker reads the rating from the state", function()
	local w = world()
	fastLine(w, 7, 85)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.15)
	-- the next month the line runs at 103: (85 + 103) / 2 = 94 -> limited
	w.gameTime = 11 * MONTH + 1
	w.lineVehicles[7] = {}
	for i = 1, 2 do addVehicle(w, 700 + i, 7, 2, lapFor(20000, 103)) end
	local s2 = T.worker("express_fare", w)
	update(s2, w)
	T.near(slice(w).lines["7"].v, 94, 0.05)
	T.eq(slice(w).express["7"], 1.60)
	-- another worker, its own cache: the same answer
	local s3 = T.worker("express_fare", w)
	T.eq(s3.handleEvent(nil, w.state, "", PAX, FARE, { ride(7) })[1], 1.60)
	-- the card shows the smoothed value it is rated on and this month's
	local c = s3.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = 7 })
	T.eq(c.speed, "94 km/h")
	T.truthy(c.speedTip:find("Average running speed: 94 km/h (measured monthly, smoothed with the month before; rated on this)\nThis month's measurement 103 km/h", 1, true), c.speedTip)
	-- a month without a sample: the kept value, said so
	w.gameTime = 12 * MONTH + 1
	for _, v in ipairs(w.lineVehicles[7]) do w.components[v].TRANSPORT_VEHICLE.userStopped = true end
	update(T.worker("express_fare", w), w)
	c = T.worker("express_fare", w).guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = 7 })
	T.truthy(c.speedTip:find("rated on this)\nNot measured this month (the last value kept)", 1, true), c.speedTip)
end)

T.test("game script: stopped, depot and incomplete vehicles are not counted; a line with none keeps its value two months", function()
	local w = world()
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 130))
	addVehicle(w, 72, 7, 2, lapFor(20000, 30), { stopped = true })
	addVehicle(w, 73, 7, 2, lapFor(20000, 30), { state = 3 })
	addVehicle(w, 74, 7, 2, lapFor(20000, 30), { state = 0 })
	addVehicle(w, 75, 7, 2, lapFor(20000, 30), { sections = {} })
	update(T.worker("express_fare", w), w)
	T.near(slice(w).lines["7"].v, 130, 0.05, "only the running, complete vehicle")
	T.eq(w.logsWith("not used: depot 2, sections 1, stopped 1"), 1)
	-- the next months every vehicle is stopped: kept, then gone
	for _, v in ipairs(w.lineVehicles[7]) do w.components[v].TRANSPORT_VEHICLE.userStopped = true end
	for m = 11, 10 + model.STALE_MONTHS do
		w.gameTime = m * MONTH + 1
		update(T.worker("express_fare", w), w)
		T.eq(slice(w).express["7"], 1.60, "kept month " .. m)
	end
	w.gameTime = (11 + model.STALE_MONTHS) * MONTH + 1
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], nil)
	T.eq(slice(w).lines["7"], nil)
	-- the depot field alone does not exclude (its value outside a depot is
	-- not known)
	local w2 = world()
	addLine(w2, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w2, 71, 7, 2, lapFor(20000, 130), { depot = 555 })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.60)
end)

T.test("game script: no year, no measuring (the next update tries again); a line left without vehicles keeps its value", function()
	local w = world()
	w.year = nil
	fastLine(w, 7, 130)
	local s = T.worker("express_fare", w)
	update(s, w)
	T.eq(slice(w) and slice(w).month, nil, "nothing measured")
	w.year = 1980
	update(s, w)
	T.eq(slice(w).express["7"], 1.60, "the same worker, the same month: measured now")
	-- the next month the line has no vehicle: kept like an all-stopped one
	w.gameTime = 11 * MONTH + 1
	w.lineVehicles[7] = {}
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60)
	-- the window without a year and no saved thresholds: no card
	local w3 = world()
	w3.year = nil
	T.eq(T.worker("express_fare", w3).guiHandleEvent(nil, w3.state, w3.guiState, "", "", model.EV_READ, { line = 7 }), nil)
end)

T.test("game script: a line without vehicles, with one stop, or with an unreadable stop is not rated", function()
	local w = world()
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addLine(w, 8, { { 0, 0 } })
	addVehicle(w, 81, 8, 1, 1000)
	addLine(w, 9, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 91, 9, 2, lapFor(20000, 90))
	w.components[952].BOUNDING_VOLUME = nil
	update(T.worker("express_fare", w), w)
	T.eq(next(slice(w).express), nil)
	T.eq(next(slice(w).lines), nil)
end)

T.test("game script: the setting picks the kinds of line rated; a factor left from an older save is not read", function()
	local w = world()
	fastLine(w, 7, 130)
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 130), { carrier = ROAD })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60)
	T.eq(slice(w).express["8"], nil, "buses: not by default")
	T.eq(slice(w).other["8"], true)
	-- rail, tram and bus; the old factor setting's value (1.0 = index 5)
	-- still in the params: ignored, no error, the table's thresholds
	local w2 = world()
	w2.modParams = { express_fare__coef = 5, express_fare__modes = 2 }
	fastLine(w2, 7, 130)
	addLine(w2, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w2, 81, 8, 2, lapFor(20000, 130), { carrier = ROAD })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.60)
	T.eq(slice(w2).express["8"], 1.60)
	T.eq(slice(w2).th.limited, 94)
	T.eq(w2.logsWith("error"), 0)
	-- an odd value there neither
	local w3 = world()
	w3.modParams = { express_fare__coef = "x" }
	fastLine(w3, 7, 130)
	update(T.worker("express_fare", w3), w3)
	T.eq(slice(w3).express["7"], 1.60)
	-- the setting itself is gone
	for _, p in ipairs(f.params) do T.truthy(p.key ~= "coef", "no coef setting") end
	local o = T.options({ f }, {})
	T.eq(o.express_fare.coef, nil)
	T.eq(o.express_fare.modes, "rail")
	T.eq(o.express_fare.enabled, true)
end)

T.test("game script: the decade moves the threshold, the region does not", function()
	-- a line at 91: 1970s express (80..92), 1960s limited +50% (90),
	-- 1980s express (80..94)
	local era = T.feature("era_and_region")
	local function rated(regionName, y)
		local w = world()
		w.year = y
		fastLine(w, 7, 91)
		w.state.data = { f = { era_and_region = { region = regionName } }, v = { era_and_region = era.gameScript.stateVersion }, core = {} }
		update(T.worker({ "era_and_region", "express_fare" }, w), w)
		return slice(w).express["7"], slice(w).th
	end
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		local m80, th80 = rated(r, 1980)
		T.eq(m80, 1.15, r .. " 1980")
		T.eq(th80.limited, 94, r)
		T.eq((rated(r, 1975)), 1.15, r .. " 1975: 80..92, an express")
		T.eq((rated(r, 1965)), 1.50, r .. " 1965: 90, a limited express +50%")
	end
end)

T.test("game script: switched off, no fares and the ratings go", function()
	local w = world()
	fastLine(w, 7, 130)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60)
	w.modParams = { express_fare = 1 }
	local s = T.worker("express_fare", w)
	update(s, w)
	T.eq(s.handleEvent(nil, w.state, "", PAX, FARE, { ride(7) }), nil)
	T.eq(next(slice(w)), nil, "onDisable cleared the slice")
end)

T.test("fares: multiplied with the minimum-distance fare and the price index", function()
	local cff = T.feature("city_flat_fare")
	local pi = T.feature("price_index")
	local w = world()
	fastLine(w, 7, 130)
	local s = T.worker({ "city_flat_fare", "price_index", "express_fare" }, w)
	update(s, w)
	-- a 250 m ride of a 500 m minimum pays x2 for the distance; x1.60 on top
	local r = { vehicleEntity = 1, lineEntity = 7, simEntity = 5, basePrice = 5 * 250, distance = 250 }
	local old = priceIndex.source
	priceIndex.source = function() return 1.5 end
	local ok, err = pcall(function()
		local res = s.handleEvent(nil, w.state, "", PAX, FARE, { r })
		T.near(res[1], 2 * 1.5 * 1.60, 1e-9)
		-- without city_flat_fare the price index answers [0] and the line
		-- [i]: the core folds [0] into every ride (core/dispatch.lua
		-- foldFare), so the express ride pays both and a ride on another
		-- line still pays the index
		w.modParams = { city_flat_fare = 1 }
		local s2 = T.worker({ "city_flat_fare", "price_index", "express_fare" }, w)
		local other = { vehicleEntity = 1, lineEntity = 99, simEntity = 6, basePrice = 5000, distance = 1000 }
		local res2 = s2.handleEvent(nil, w.state, "", PAX, FARE, { r, other })
		T.eq(res2[0], nil)
		T.near(res2[1], 1.5 * 1.60, 1e-9)
		T.near(res2[2], 1.5, 1e-9)
		-- no rated line among the rides: the index alone, as [0]
		local res3 = s2.handleEvent(nil, w.state, "", PAX, FARE, { other })
		T.near(res3[0], 1.5, 1e-9)
		T.eq(res3[1], nil)
	end)
	priceIndex.source = old
	if not ok then error(err, 0) end
end)

T.test("log: one month line, the detail of the lines near their threshold, nothing for lines far below", function()
	local w = world()
	fastLine(w, 7, 130)
	fastLine(w, 8, 20)
	update(T.worker("express_fare", w), w)
	T.eq(w.logsWith("express_fare: month 10 (year 1980, europe): thresholds of the 1980s limited 94.0 / express 80.0 km/h"), 1)
	T.eq(w.logsWith("lines 2 (rated kind 2, measured 2: limited 1, express 0; freight only 0; same departures as last month 0)"), 1)
	T.eq(w.logsWith("month 10 top 1 of 1 lines"), 1)
	T.eq(w.logsWith("e7 #7 limited: 130.0 km/h"), 1)
	-- the lap with stops beside the running time the speed is of
	T.eq(w.logsWith("lap with stops 553.8 s, lap from frequency - s (neither in the speed), sectionTimes sum 553.8 s (the speed's running time)"), 1, w.logs[#w.logs])
	T.eq(w.logsWith("e8 #8"), 0, "far below the threshold")
	-- no line to rate: no month line
	local w2 = world()
	update(T.worker("express_fare", w2), w2)
	T.eq(w2.logsWith("express_fare: month"), 0)
end)

T.test("month summary: the month line's numbers in the state for the telemetry, also with nothing to rate", function()
	local w = world()
	fastLine(w, 7, 130)
	fastLine(w, 8, 20)
	update(T.worker("express_fare", w), w)
	local ms = slice(w).month_summary
	T.eq(ms.month, 10)
	local v = ms.v
	T.eq(v.lines, 2); T.eq(v.eligible, 2); T.eq(v.measured, 2); T.eq(v.limited, 1); T.eq(v.express, 0)
	T.eq(v.freight, 0); T.eq(v.repeated, 0); T.eq(v.year, 1980)
	-- the car, the factor and the floor gone; nothing added (spec 3.5)
	T.eq(v.car_kmh, nil); T.eq(v.coef, nil); T.eq(v.floor, nil); T.eq(v.decade, nil)
	T.eq(v.limited_kmh, 94); T.eq(v.express_kmh, 80); T.eq(v.limited_mult, 1.60)
	T.eq(type(v.used), "number")
	-- no line: no month line, but the summary says 0 lines
	local w2 = world()
	update(T.worker("express_fare", w2), w2)
	T.eq(w2.logsWith("express_fare: month"), 0)
	T.eq(slice(w2).month_summary.v.lines, 0)
	T.eq(slice(w2).month_summary.v.eligible, 0)
end)

-- a straight edge from (x0, y0) to (x1, y1), its length len (default the
-- straight distance)
local function sEdge(x0, y0, x1, y1, len)
	return { geometry = { length = len or math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2),
		straight = { pos = { { x = x0, y = y0 }, { x = x1, y = y1 } } } } }
end

T.test("log: the route length of a section from a moving vehicle's path", function()
	local w = world()
	fastLine(w, 7, 90, 1)
	-- the vehicle drives stop 1 -> 2 over 3 edges of 4 km (a detour: 12 km
	-- for 10 km of straight line), then 2 more edges past stop 2 that the
	-- path holds too; stopIndex says 1
	w.components[71].TRANSPORT_VEHICLE.stopIndex = 1
	w.add(5000, "TRANSPORT_NETWORK", { edges = T.mock.userdata({
		sEdge(0, 0, 3000, 0, 4000), sEdge(3000, 0, 7000, 0, 4000), sEdge(7000, 0, 10000, 0, 4000),
		sEdge(10000, 0, 11000, 0), sEdge(11000, 0, 12000, 0) }) })
	w.add(71, "MOVE_PATH", { path = { edges = T.mock.userdata({
		{ { entity = 5000, index = 0 }, true }, { { entity = 5000, index = 1 }, true }, { { entity = 5000, index = 2 }, true },
		{ { entity = 5000, index = 3 }, true }, { { entity = 5000, index = 4 }, true } }) } })
	api.engine.util.line = { getMaxFrequency = function() return 1 / 400 end }
	update(T.worker("express_fare", w), w)
	T.eq(w.logsWith("route section 1->2 12000 m / straight 10000 m = x1.20 (3 of 5 edges, ends 0 m / 0 m from the stops, stopIndex 1) -> route speed 108.0 km/h"), 1, w.logs[#w.logs])
	T.eq(w.logsWith("lap from frequency 400.0 s"), 1)
end)

T.test("log: an edge driven the other way counts from its end", function()
	local w = world()
	fastLine(w, 7, 90, 1)
	-- the second edge is stored 10 km -> 5 km and driven backwards
	w.add(5000, "TRANSPORT_NETWORK", { edges = T.mock.userdata({ sEdge(0, 0, 5000, 0), sEdge(10000, 0, 5000, 0, 6000) }) })
	w.add(71, "MOVE_PATH", { path = { edges = T.mock.userdata({
		{ { entity = 5000, index = 0 }, true }, { { entity = 5000, index = 1 }, false } }) } })
	update(T.worker("express_fare", w), w)
	T.eq(w.logsWith("route section 1->2 11000 m / straight 10000 m = x1.10 (2 of 2 edges, ends 0 m / 0 m from the stops"), 1, w.logs[#w.logs])
end)

T.test("log: a path not of a whole section says why instead of a ratio", function()
	local w = world()
	fastLine(w, 7, 90, 1)
	-- found again mid-way: starts 5 km from stop 1
	w.add(5000, "TRANSPORT_NETWORK", { edges = T.mock.userdata({ sEdge(5000, 0, 10000, 0) }) })
	w.add(71, "MOVE_PATH", { path = { edges = T.mock.userdata({ { { entity = 5000, index = 0 }, true } }) } })
	update(T.worker("express_fare", w), w)
	T.eq(w.logsWith("route - (path ends 5000 m / 0 m from the nearest section's stops 1->2)"), 1, w.logs[#w.logs])
	-- no vehicle with a path
	local w2 = world()
	fastLine(w2, 7, 90, 1)
	update(T.worker("express_fare", w2), w2)
	T.eq(w2.logsWith("route - (path of 0 edges)"), 1, w2.logs[#w2.logs])
end)

T.test("route section: from where the path runs, the edges between its stops only", function()
	-- in game: route section 4->5 9227 m / straight 2499 m = x3.69 (236
	-- edges), the whole path counted for stopIndex's section
	local pts = { { x = 0, y = 0 }, { x = 4000, y = 0 }, { x = 4000, y = 3000 }, { x = 0, y = 3000 } }
	local function e(x0, y0, x1, y1, len)
		return { len = len or math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2), a = { x = x0, y = y0 }, b = { x = x1, y = y1 } }
	end
	-- the train left stop 2 (40 m past its middle) for stop 3 over 3200 m
	-- of track, and the path goes on past stop 3 and towards stop 4
	local path = { e(4000, 40, 4000, 1000, 1100), e(4000, 1000, 4000, 2000, 1050), e(4000, 2000, 4000, 2990, 1050),
		e(4000, 2990, 4000, 3100), e(4000, 3100, 3000, 3000), e(3000, 3000, 1000, 3000) }
	local r = model.routeSection(path, pts, 4)
	T.eq(r.from, 2); T.eq(r.to, 3)
	T.near(r.route, 3200, 1e-9)
	T.near(r.straight, 3000, 1e-9)
	T.near(r.ratio, 3200 / 3000, 1e-9)
	T.eq(r.edges, 3); T.eq(r.total, 6); T.eq(r.first, 1); T.eq(r.last, 3)
	T.near(r.startGap, 40, 1e-9); T.near(r.endGap, 10, 1e-9)
	-- a line that comes back the same way (A B C B): sections 2->3 and
	-- 3->4 have the same stops' distance; the path decides, the hint only
	-- breaks a tie
	local back = { { x = 0, y = 0 }, { x = 5000, y = 0 }, { x = 10000, y = 0 }, { x = 5000, y = 0 } }
	local out = { e(5000, 0, 10000, 0) }
	T.eq(model.routeSection(out, back, 4).to, 3, "the path runs 2 -> 3")
	local tie = { { x = 0, y = 0 }, { x = 1000, y = 0 } }
	T.eq(model.routeSection({ e(0, 0, 1000, 0) }, tie, 2).to, 2)
	-- ends too far from any section's stops: nil, "off" and the nearest
	local r2, why, near = model.routeSection({ e(2000, 0, 4000, 0) }, pts, 2)
	T.eq(r2, nil); T.eq(why, "off"); T.eq(near.from, 1); T.near(near.startGap, 2000, 1e-9)
	-- the tolerance: 300 m, or a quarter of a long section
	local far = { { x = 0, y = 0 }, { x = 20000, y = 0 } }
	T.truthy(model.routeSection({ e(4900, 0, 20000, 0) }, far, 2), "4.9 km off a 20 km section: within a quarter")
	T.eq(model.routeSection({ e(5100, 0, 20000, 0) }, far, 2), nil)
	T.truthy(model.routeSection({ e(290, 0, 1000, 0) }, tie, 2))
	T.eq(model.routeSection({ e(310, 0, 1000, 0) }, tie, 2), nil)
	-- unusable input
	T.eq(select(2, model.routeSection({}, pts)), "edges")
	T.eq(select(2, model.routeSection({ { len = 1 } }, pts)), "edges")
	T.eq(select(2, model.routeSection({ e(0, 0, 1, 0) }, { pts[1] })), "stops")
	T.eq(select(2, model.routeSection({ e(0, 0, 1, 0) }, { false, false })), "stops")
end)

T.test("lap: a vehicle long at the stop after its newest departure: at least the lap in progress", function()
	-- in game a freight train waiting for a full load read 572 s against
	-- 1147 s from the frequency, three months the same: the wait at the
	-- next stop was not in the lap. 2 stops, sections 100 s each: left 1
	-- at 1 s, 2 at 301 s (the departures say 600 s), now 1001 s: still at 1
	local lap, sum, newest, raised = model.vehicleLap({ 1000, 301000 }, { 100, 100 }, 2, 1001000)
	T.near(lap, 1000000, 1e-9)
	T.eq(sum, 200); T.eq(newest, 301000); T.eq(raised, true)
	-- just after leaving: the departures' lap
	lap, sum, newest, raised = model.vehicleLap({ 1000, 301000 }, { 100, 100 }, 2, 311000)
	T.near(lap, 600000, 1e-9)
	T.eq(raised, false)
	-- the stale check is on the departures' lap (3 x 600 s after 300 s)
	T.eq(select(2, model.vehicleLap({ 1000, 301000 }, { 100, 100 }, 2, 301000 + 3 * 600000 + 1)), "stale")
	T.truthy(model.vehicleLap({ 1000, 301000 }, { 100, 100 }, 2, 301000 + 3 * 600000))
end)

T.test("new sample: the same departures as last month are not one", function()
	T.eq(model.newSample(nil, 100, false), true)
	T.eq(model.newSample({ v = 50 }, 100, false), true, "an older record without nd")
	T.eq(model.newSample({ nd = 100 }, 100, false), false)
	T.eq(model.newSample({ nd = 100 }, 100, true), true, "a lap that grew is new")
	T.eq(model.newSample({ nd = 100 }, 150, false), true)
	T.eq(model.newSample({ nd = 100 }, nil, false), true)
end)

T.test("game script: a line whose vehicle did not leave a stop since last month keeps its value; a long stop does not slow it", function()
	local w = world()
	-- 2 stops 10 km apart, one train, sections 400 s: it left stop 1 at
	-- t - 401 s and stop 2 at t - 1 s (800 s a lap, 90 km/h)
	fastLine(w, 7, 90, 1)
	update(T.worker("express_fare", w), w)
	local r1 = slice(w).lines["7"]
	T.near(r1.v, 90, 0.05)
	T.eq(r1.nd, w.gameTime - 1000)
	-- next month the train has not left stop 1 yet, 0.1 month later than
	-- the lap: the same departures, the lap not grown yet (now - oldest
	-- = 401 s + 0.1 month < 800 s with MONTH = 1000 s)
	w.gameTime = w.gameTime + 0.1 * MONTH
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).month, 10, "the same month: nothing")
	w.gameTime = 11 * MONTH + 1
	-- now - oldest = 1000 s + 401 s > 800 s: the lap in progress is longer
	-- (the log says so), but the speed is of the time running, which a
	-- wait at a stop does not lengthen (D-20261221-10): still 90 km/h
	update(T.worker("express_fare", w), w)
	local r2 = slice(w).lines["7"]
	T.near(r2.raw, 90, 0.05)
	T.near(r2.v, 90, 0.05)
	T.eq(w.logsWith("1 in a lap longer than the departures say"), 1, w.logs[#w.logs])
	T.eq(w.logsWith("lap with stops 1401.0 s"), 1, w.logs[#w.logs])
	-- a repeat: the departures did not change and the lap did not grow.
	-- Next month the train left stop 1 at now - 401 s and stop 2 at now -
	-- 1 s again (as fastLine set it a month ago), and last month's record
	-- holds that same newest departure
	local w2 = world()
	fastLine(w2, 7, 90, 1)
	update(T.worker("express_fare", w2), w2)
	w2.gameTime = 11 * MONTH + 1
	w2.components[71].TRANSPORT_VEHICLE.lineStopDepartures = T.mock.userdata({ w2.gameTime - 401000, w2.gameTime - 1000 })
	slice(w2).lines["7"].nd = w2.gameTime - 1000
	update(T.worker("express_fare", w2), w2)
	local r3 = slice(w2).lines["7"]
	T.eq(r3.raw, nil, "not this month's")
	T.near(r3.v, 90, 0.05)
	T.eq(r3.at, 10, "the last sample's month: STALE_MONTHS counts from it")
	T.eq(w2.logsWith("same departures as last month 1) | vehicles used 0"), 1, w2.logs[#w2.logs - 1])
	T.eq(w2.logsWith("(this month - (no departure since last month: last value kept)"), 1)
end)

------------------------------------------------------------------------
-- the line window
------------------------------------------------------------------------

local function card(w, line, features)
	local s = T.worker("express_fare", w)
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = line })
end

T.test("line window: tier, speed, the fare's effect, the bar and how far off the next tier is", function()
	local w = world()
	fastLine(w, 7, 100)
	fastLine(w, 8, 85)
	fastLine(w, 9, 50)
	update(T.worker("express_fare", w), w)
	local c7 = card(w, 7)
	T.eq(c7.title, "Express fare")
	T.eq(c7.state, "rated")
	T.eq(c7.speed, "100 km/h")
	T.truthy(c7.speedTip:find("Average running speed = ", 1, true), "how it is measured in the tooltip")
	-- the name, with how it is measured and what it is not (D-20261118-03)
	T.truthy(c7.speedTip:find("(time at stops not counted).\nIt is not the top speed or the current speed.\nAfter a line is sped up", 1, true), c7.speedTip)
	T.eq(c7.tier, "Limited express")
	T.eq(c7.fare.label, "+60%")
	T.inLanguage("fr", function() T.eq(card(w, 7).fare.label, "+60\194\160%", "the player's language") end)
	T.eq(c7.fare.on, true)
	T.truthy(c7.fare.tooltip:find("Surcharge on passenger fares", 1, true) and c7.fare.tooltip:find("not to freight", 1, true), c7.fare.tooltip)
	T.eq(c7.bar.tooltip, "Thresholds: limited express 94 km/h, express 80 km/h\nThe thresholds are set by decade (the table in the AoM window's \"Expected speed\" tab).")
	-- the limited threshold at 3/4 of the bar, the express one where its
	-- whole km/h is (80 / 94 of that)
	T.near(c7.bar.marks[1], 0.75 * 80 / 94, 1e-9)
	T.near(c7.bar.marks[2], 0.75, 1e-9)
	T.near(c7.bar.value, 100 / (94 / 0.75), 0.01)
	T.eq(c7.notes[1], "6 km/h above the limited express threshold")
	T.eq(#c7.notes, 1)
	local th = model.thresholds(1980)
	local at = model.lineView({ rec = { v = 94.2 }, th = th }, function(k) return f.strings[k].en end, function(x) return x end)
	T.eq(at.notes[1], "Right at the limited express threshold")
	-- far above: the bar full, not past it
	local fast = model.lineView({ rec = { v = 400 }, th = th }, function(k) return f.strings[k].en end, function(x) return x end)
	T.eq(fast.bar.value, 1)
	local c8 = card(w, 8)
	T.eq(c8.tier, "Express")
	T.eq(c8.fare.label, "+15%")
	T.eq(c8.notes[1], "9 km/h more for a limited express")
	local c9 = card(w, 9)
	T.eq(c9.tier, "No surcharge")
	T.eq(c9.fare.label, "+0%")
	T.eq(c9.fare.on, false)
	T.eq(c9.notes[1], "30 km/h more for an express (44 km/h for a limited express)")
	-- a line not measured (yet): said so, and the thresholds
	local c5 = card(w, 5)
	T.eq(c5.state, "not_measured")
	T.eq(c5.speed, nil)
	T.eq(c5.bar, nil)
	T.truthy(c5.notes[1]:find("not measured yet", 1, true))
	T.eq(#c5.notes, 1)
	T.truthy(c5.notesTip:find("Thresholds", 1, true), "the thresholds in the tooltip")
	T.truthy(c5.notesTip:find("not to freight", 1, true), "and how the surcharge applies")
	-- other events: nothing
	T.eq(T.worker("express_fare", w).guiHandleEvent(nil, w.state, w.guiState, "", "", "x", { line = 7 }), nil)
	T.eq(T.worker("express_fare", w).guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, nil), nil)
end)

T.test("line window: a kind of line not rated: no card; off: no card; before any month: the thresholds of now", function()
	local w = world()
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).other["8"], true)
	T.eq(card(w, 8), nil)
	-- switched off: the GUI hook is not called (a rated line, which has a
	-- card while on)
	fastLine(w, 7, 90)
	T.eq(card(w, 7).state, "not_measured")
	w.modParams = { express_fare = 1 }
	T.eq(card(w, 7), nil)
	-- no month measured yet: the thresholds from the year
	local w2 = world()
	local c2 = card(w2, 7)
	T.truthy(c2.notesTip:find("limited express 94 km/h", 1, true), c2.notesTip)
end)

T.test("line window: a freight-only line: the note alone (no bar, no fare effect), rated or not", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 130), { capacities = { 0, 40 } })
	fastLine(w, 8, 130, 1, { capacities = { 120, 0 } })
	-- a vehicle whose seats cannot be read counts as carrying passengers
	fastLine(w, 9, 130, 1)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).freight["7"], true)
	T.eq(slice(w).freight["8"], nil)
	T.eq(slice(w).freight["9"], nil)
	T.eq(w.logsWith("freight only 1;"), 1)
	local c7 = card(w, 7)
	T.eq(c7.state, "freight")
	T.eq(c7.bar, nil, "no bar")
	T.eq(c7.fare, nil, "no fare effect")
	T.eq(c7.speed, nil)
	T.eq(#c7.notes, 1)
	T.eq(c7.notes[1], "Only passengers pay the surcharge; this line carries no passengers, so its income does not change.")
	-- a passenger line: the rated card, no such note
	T.eq(card(w, 8).state, "rated")
	T.eq(card(w, 8).fare.on, true)
	T.eq(#card(w, 8).notes, 1)
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end
	local v = model.lineView({ rec = { v = 70 }, th = model.thresholds(1980), freight = true }, tr, fill)
	T.eq(v.notes[1], "割増は旅客だけです。この路線は旅客を運ばないので収入は変わりません。")
	-- not rated (the in-game case, 2026-11-17: a logs/planks line got the
	-- bar): the note alone too; not measured: the same
	v = model.lineView({ rec = { v = 10 }, th = model.thresholds(1980), freight = true }, tr, fill)
	T.eq(v.state, "freight")
	T.eq(v.bar, nil)
	T.eq(#v.notes, 1)
	T.eq(model.lineView({ th = model.thresholds(1980), freight = true }, tr, fill).state, "freight")
	-- a railway line left out for light rail stays so, freight or not
	T.eq(model.lineView({ th = model.thresholds(1980), freight = true, eligible = false }, tr, fill).state, "not_eligible")
end)

T.test("line window: the Japanese texts", function()
	local th = model.thresholds(1980)
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end
	local v = model.lineView({ rec = { v = 90, raw = 78 }, th = th, eligible = true }, tr, fill)
	T.eq(v.title, "特急料金")
	T.eq(v.speed, "90 km/h")
	T.eq(v.tier, "急行")
	T.eq(v.fare.label, "+15%")
	T.truthy(v.fare.tooltip:find("^乗客の運賃の割増\n"), v.fare.tooltip)
	T.truthy(v.speedTip:find("今月の測定 78 km/h", 1, true), v.speedTip)
	T.eq(v.bar.tooltip, "基準: 特急 94 km/h・急行 80 km/h\n基準は年代ごとに決まります（AoM ウィンドウの「期待速度と速達性」の表）。")
	T.eq(v.notes[1], "特急まで あと 4 km/h")
	T.eq(model.lineView(nil, tr, fill), nil)
	T.eq(model.lineView({ rec = {} }, tr, fill), nil, "no thresholds")
	-- a record without a value: not measured
	T.eq(model.lineView({ rec = {}, th = th }, tr, fill).state, "not_measured")
end)

T.test("line window: 1900's row (55 / 44) as any other: no floor mark, the basis without figures", function()
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end
	local th = model.thresholds(1900)
	local v = model.lineView({ rec = { v = 50, raw = 50 }, th = th, eligible = true }, tr, fill)
	T.eq(v.bar.tooltip, "基準: 特急 55 km/h・急行 44 km/h\n基準は年代ごとに決まります（AoM ウィンドウの「期待速度と速達性」の表）。")
	T.eq(v.tier, "急行")
	T.eq(v.notes[1], "特急まで あと 5 km/h")
	T.near(v.bar.value, 50 / (55 / 0.75), 1e-9)
	local slow = model.lineView({ rec = { v = 34 }, th = th }, tr, fill)
	T.eq(slow.notes[1], "急行まで あと 10 km/h（特急まで 21 km/h）")
	-- not measured: the thresholds, the basis, then how the surcharge applies
	T.truthy(model.lineView({ th = th }, tr, fill).notesTip:find("基準: 特急 55 km/h・急行 44 km/h\n基準は年代ごとに", 1, true))
	T.truthy(model.lineView({ th = th }, tr, fill).notesTip:find("の表）。\n割増は乗客全員", 1, true))
	local en = model.lineView({ rec = { v = 60 }, th = th }, function(k) return f.strings[k].en end, fill)
	T.eq(en.bar.tooltip, "Thresholds: limited express 55 km/h, express 44 km/h\nThe thresholds are set by decade (the table in the AoM window's \"Expected speed\" tab).")
	T.eq(en.tier, "Limited express")
	-- the keys of the floor are gone
	T.eq(f.strings.line_threshold_floor, nil)
	-- a th saved before (with the car, the factor and the floor flag): its
	-- numbers as they are, no floor mark, no error
	local old = model.lineView({ rec = { v = 45 }, th = { car = 17, coef = 0.8, limited = 50, express = 40, floor = true } }, tr, fill)
	T.eq(old.bar.tooltip, "基準: 特急 50 km/h・急行 40 km/h\n基準は年代ごとに決まります（AoM ウィンドウの「期待速度と速達性」の表）。")
end)

T.test("game script: 1902 rates against the 1900s' row (55 / 44, +30%); the card and the log say the row", function()
	local w = world()
	w.year = 1902
	fastLine(w, 7, 56)
	fastLine(w, 8, 45)
	fastLine(w, 9, 30)
	update(T.worker("express_fare", w), w)
	local th = slice(w).th
	T.eq(th.limited, 55)
	T.eq(th.express, 44)
	T.eq(th.decade, 1900)
	T.eq(th.year, 1902)
	T.eq(th.floor, nil)
	T.eq(slice(w).express["7"], 1.30)
	T.eq(slice(w).express["8"], 1.15)
	T.eq(slice(w).express["9"], nil)
	T.eq(w.logsWith("thresholds of the 1900s limited 55.0 / express 44.0 km/h"), 1)
	T.eq(w.logsWith("(floor)"), 0)
	T.eq(card(w, 7).bar.tooltip:find("(floor)", 1, true), nil)
	T.eq(slice(w).month_summary.v.limited_kmh, 55)
	T.eq(slice(w).month_summary.v.express_kmh, 44)
end)

T.test("era lines: the save's first introduction states the threshold even where it does not change", function()
	-- the 1990s: the 1980s' row holds, no change, so no line ...
	T.eq(#model.eraLines("europe", 1990).ja, 0)
	T.eq(#model.eraLines("europe", 2000).ja, 0)
	-- ... but the first introduction of a save started then says it, without
	-- an arrow, with the super tier's line (a game started after 1981)
	local l = model.eraLines("europe", 1990, true).ja
	T.eq(#l, 2)
	T.eq(l[1], "特急料金の基準 94km/h： 走行時の平均速度がこれ以上の路線は特急で運賃 +60%、80km/h以上なら急行で +15%。")
	T.eq(l[1]:find("→", 1, true), nil)
	T.truthy(l[2]:find("超特急 1981年から：", 1, true))
	-- the first decade: no arrow, first or not
	T.eq(model.eraLines("europe", 1900, true).ja[1], "特急料金の基準 55km/h： 走行時の平均速度がこれ以上の路線は特急で運賃 +30%、44km/h以上なら急行で +15%。")
	T.eq(model.eraLines("europe", 1900).ja[1], model.eraLines("europe", 1900, true).ja[1])
	-- a first introduction in a decade it changes: still no arrow
	T.eq(model.eraLines("europe", 1940, true).ja[1], "特急料金の基準 85km/h： 走行時の平均速度がこれ以上の路線は特急で運賃 +40%、70km/h以上なら急行で +15%。")
	-- through the era texts
	T.eq(#texts.runtimeLines("europe", 1990, { speeds = false, emissions = false, express = true }).ja, 0)
	T.truthy(table.concat(texts.runtimeLines("europe", 1990, { speeds = false, emissions = false, express = true, expressFirst = true }).ja, "\n"):find("特急料金の基準 94km/h：", 1, true))
	-- an old notice's factor (a number) is the same as true
	T.eq(table.concat(texts.runtimeLines("europe", 1950, { speeds = false, emissions = false, express = 0.6 }).ja, "\n"),
		table.concat(texts.runtimeLines("europe", 1950, { speeds = false, emissions = false, express = true }).ja, "\n"))
	-- the notification carries it; an old notice's expressCoef is not read
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.truthy(build({ kind = "era", region = "europe", decade = 1990, express = true, expressFirst = true }, "ja").description:find("特急料金の基準 94km/h", 1, true))
	T.truthy(build({ kind = "era", region = "europe", decade = 1990, express = true, expressCoef = 0.6, expressFirst = true }, "ja").description:find("特急料金の基準 94km/h", 1, true))
	T.eq(build({ kind = "era", region = "europe", decade = 1990, express = true }, "ja").description:find("特急料金", 1, true), nil)
end)

-- every widget of kind w in a tree
local function find(tree, w, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == w then out[#out + 1] = tree end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then find(v, w, out) end
	end
	return out
end

T.test("line window: the plugin resource and its script (the design's rows from the GUI script's answer, empty without one)", function()
	T.eq(T.mock.useFn("hummer_age_of_mobility::/features/express_fare/line.res@type"), "react-plugin ::LineEowExtensionPoint")
	local d = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/line.res@data")
	T.eq(d.filePath, "hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine")
	T.eq(d.condition, "::/gui/entity_window/line/line_eow.script@conditionPlayerOwned")
	T.eq(d.order, 25)
	-- the script with base's GUI modules faked
	local w = world()
	local hooks = {}
	local state = { v = nil }
	w.modules["/gui/main/react.lua"] = {
		RegisterPluginRecipe = function(ep, name, fn) return { ep = ep, name = name, fn = fn } end,
		useState = function(init)
			return { old = function() return state.v end, set = function(_, v) state.v = v end }
		end,
		onMount = function(fn) hooks.mount = fn end,
		onEvent = function(name, fn) hooks[name] = fn end,
	}
	local function widget(kind) return function(t) t.w = kind return t end end
	local builtin = { TextView = widget("TextView"), BoxLayout = widget("BoxLayout"), Component = widget("Component"), ImageView = widget("ImageView"),
		ProgressBar = widget("ProgressBar"), type = { Orientation = { Vertical = "V", Horizontal = "H" } } }
	w.modules["/gui/main/builtin.lua"] = builtin
	w.modules["/gui/main/content_card.tl"] = { ContentCard = widget("ContentCard") }
	w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = widget("IconLabelIndicator") }
	w.modules["/gui/entity_window/line/line_eow.script.tl"] = { LineEowExtensionPoint = "EP" }
	local th = model.thresholds(1980)
	local answer = model.lineView({ rec = { v = 130, raw = 135 }, th = th }, function(k) return f.strings[k].ja end,
		function(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end)
	api.gui = { fireGuiScriptEvent = function(id, name, p)
		T.eq(id, "hummer_age_of_mobility")
		T.eq(name, model.EV_READ)
		T.eq(p.line, 42)
		return answer
	end }
	local recipe = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine")
	T.eq(recipe.ep, "EP")
	local tree = recipe.fn({ entityId = 42 })
	T.eq(tree.w, "BoxLayout")
	T.eq(#tree.children, 0, "nothing until read")
	hooks.mount()
	tree = recipe.fn({ entityId = 42 })
	T.eq(tree.meta.class, "box-plugin-vertical-space")
	-- the title with the AoM tag above the card (logo.lua cardHeading):
	-- ContentCard's own title is a string only
	local box = tree.children[1]
	T.eq(box.children[1].meta.class, "aom-card-heading")
	T.eq(box.children[1].layout.children[1].text, "特急料金")
	local cc = box.children[2]
	T.eq(cc.w, "ContentCard")
	T.eq(cc.title, nil, "no second title")
	T.eq(cc.meta.localKey, "aomExpressFare")
	local rows = cc.extraChildrenPermanent[1].children
	-- 1: speed icon, the speed (headline), the tier (taking the free
	-- width), the effect; the speed's name is not in it (in English the
	-- tier was cut to "Lim" beside it)
	local top = rows[1].children
	T.eq(top[1].path, "::/gui/entity_window/icons/symbol_speed.tga")
	T.eq(top[2].text, "130 km/h")
	T.eq(top[2].meta.class, "font-scale-headline")
	T.eq(top[2].meta.tooltip, answer.speedTip)
	for _, c in ipairs(top) do T.truthy(c.text ~= "走行時の平均速度", "the speed's name off the top row") end
	-- the tier takes the free width with a gap after the speed; the
	-- fare's effect and its check right after it, at the right end
	T.eq(top[3].text, "特急")
	T.eq(top[3].meta.class, "font-scale-body, aom-fare-tier")
	T.eq(#top, 4, "no spacer")
	local effect = top[4]
	T.eq(effect.meta.class, "booster-widget, aom-effect")
	T.eq(#effect.layout.children, 2, "the fare and the check side by side")
	local ili = find(effect, "IconLabelIndicator")[1]
	T.eq(ili.iconPath, "::/gui/entity_window/icons/preference_price.tga")
	T.eq(ili.label, "+60%")
	T.eq(ili.meta.class, "boost-factor-indicator")
	T.eq(effect.layout.children[1].meta.class, "boosted")
	-- 2: the speed's name, grey, right under the speed
	T.eq(rows[2].text, "走行時の平均速度")
	T.eq(rows[2].meta.class, "font-scale-annotation, aom-note, aom-fare-speed-name")
	T.eq(rows[2].meta.tooltip, answer.speedTip)
	-- 3: base's bar with the two thresholds
	T.eq(rows[3].w, "ProgressBar")
	T.eq(rows[3].meta.class, "aom-fare-bar, font-scale-annotation")
	T.eq(#rows[3].thresholds, 2)
	T.eq(rows[3].meta.tooltip, answer.bar.tooltip)
	-- 4: how far from the threshold, an annotation
	T.eq(rows[4].text, "特急の基準を 36 km/h 上回っています")
	T.eq(rows[4].meta.class, "font-scale-annotation", "the rated card's distance stays white")
	-- without a speed name: no row for it
	answer.speedName = nil
	hooks[model.EV_TICK]()
	local plain = recipe.fn({ entityId = 42 }).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(plain[2].w, "ProgressBar", "the bar right under the top row")
	T.eq(#plain[1].children, 4)
	-- not rated: the effect grey
	answer = model.lineView({ rec = { v = 30 }, th = th }, function(k) return f.strings[k].ja end,
		function(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end)
	hooks[model.EV_TICK]()
	rows = recipe.fn({ entityId = 42 }).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(rows[1].children[4].layout.children[1].meta.class, "")
	-- a freight-only line: the note alone, no bar
	answer = { title = "特急料金", state = "freight", notes = { "旅客だけ" } }
	hooks[model.EV_TICK]()
	rows = recipe.fn({ entityId = 42 }).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(#rows, 1)
	T.eq(rows[1].text, "旅客だけ")
	T.eq(rows[1].meta.class, "font-scale-annotation, aom-note")
	T.eq(#find(rows, "ProgressBar"), 0)
	-- not eligible: one annotation
	answer = { title = "特急料金", state = "not_eligible", notes = { "対象外" } }
	hooks[model.EV_TICK]()
	rows = recipe.fn({ entityId = 42 }).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(#rows, 1)
	T.eq(rows[1].text, "対象外")
	-- a state the player cannot change: grey (aom-note)
	T.eq(rows[1].meta.class, "font-scale-annotation, aom-note")
	T.eq(rows[1].meta.tooltip, nil)
	-- not measured: the thresholds as the line's tooltip
	answer = { title = "特急料金", state = "not_measured", notes = { "まだ" }, notesTip = "基準" }
	hooks[model.EV_TICK]()
	rows = recipe.fn({ entityId = 42 }).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(rows[1].meta.tooltip, "基準")
	T.eq(rows[1].meta.class, "font-scale-annotation, aom-note", "not measured: grey too")
	-- the tick reads again; nobody answering empties the card
	answer = nil
	hooks[model.EV_TICK]()
	T.eq(#recipe.fn({ entityId = 42 }).children, 0)
end)

------------------------------------------------------------------------
-- the estimate and the vehicle window (D-20261118-03)
------------------------------------------------------------------------

local function ja(k) return f.strings[k].ja end
local function fillJa(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end

-- the line's frequency (vanilla's getMaxFrequency, 1/s) by line
local function frequencies(w, map)
	api.engine.util.line = { getMaxFrequency = function(l)
		w.freqReads = (w.freqReads or 0) + 1
		return map[l]
	end }
end

T.test("estimate: the laps' speed, nil without one (no estimate from the frequency, D-20261221-10)", function()
	T.eq(model.estimate(nil, 100), nil)
	local e = model.estimate({ speed = 72, used = 3, total = 3, straight = 20000 }, 100)
	T.eq(e.kmh, 72)
	T.eq(e.source, "laps")
	T.eq(e.used, 3)
	-- no lap: nothing, whatever the frequency
	T.eq(model.estimate({ used = 0, total = 2, straight = 20000 }, 1000), nil)
	-- no vehicle, no frequency, no straight line: nothing
	T.eq(model.estimate({ total = 0, straight = 20000 }, 1000), nil)
	T.eq(model.estimate({ total = 2, straight = 20000 }, nil), nil)
	T.eq(model.estimate({ total = 2 }, 1000), nil)
	T.eq(model.estimate({ speed = 0 / 0, total = 2 }, nil), nil, "NaN is no speed")
	T.eq(model.estimate({ speed = math.huge, total = 2 }, nil), nil)
end)

T.test("estimate: the mark's place in the bar's holder (its middle at the value)", function()
	-- h places like gravity: x / (W - 3) for the mark 3 wide; the bar runs
	-- from 2 to W - 2. At any width the mark's middle is within a pixel of
	-- the value's place on the bar
	for _, W in ipairs({ 300, 380, 520 }) do
		for _, v in ipairs({ 0, 0.25, 0.6, 0.75, 1 }) do
			local middle = model.markH(v) * (W - 3) + 1.5
			local at = 2 + v * (W - 4)
			T.truthy(math.abs(middle - at) <= 1, W .. "/" .. v .. ": " .. middle .. " vs " .. at)
		end
	end
	-- outside 0..1 or none: at an end
	T.eq(model.markH(-3), 0)
	T.eq(model.markH(7), 1)
	T.eq(model.markH(nil), 0)
end)

T.test("line window estimate: 0, 1 and many vehicles, none lapped (no estimate, the frequency not read)", function()
	local w = world()
	-- the 1940s (express 70, limited 85): 60 none, 80 an express, 120 a limited express
	w.year = 1945
	frequencies(w, { [5] = 1 / 500, [6] = 1 / 500, [3] = 1 / 500 })
	-- 0 vehicles: no estimate (no lap, no vehicle for the frequency)
	addLine(w, 4, { { 0, 0 }, { 10000, 0 } })
	-- 1 vehicle at 60 km/h
	fastLine(w, 7, 60, 1)
	-- 3 vehicles at 60, 80, 100: the median
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	for i, kmh in ipairs({ 60, 100, 80 }) do addVehicle(w, 80 + i, 8, 2, lapFor(20000, kmh)) end
	-- a vehicle that has not run a lap (a stop never left), a frequency
	-- of one every 500 s with 2 vehicles: no estimate (D-20261221-10; it
	-- was a lap of 1000 s with the stops, 72 km/h)
	addLine(w, 5, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 51, 5, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, w.gameTime - 1000 })
	addVehicle(w, 52, 5, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, 0 })
	-- no lap and no frequency: nothing
	addLine(w, 9, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 91, 9, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, 0 })
	-- every train in a depot or stopped: no estimate, even with a frequency
	addLine(w, 6, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 61, 6, 2, lapFor(20000, 90), { state = 0 })
	addVehicle(w, 62, 6, 2, lapFor(20000, 90), { stopped = true })
	-- one train running but not lapped, one in a depot: no estimate either
	addLine(w, 3, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 31, 3, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, 0 })
	addVehicle(w, 32, 3, 2, lapFor(20000, 90), { state = 0 })
	-- before the first month: the estimate on the not-measured card
	T.eq(card(w, 4).estimate, nil, "no vehicle")
	local c7 = card(w, 7)
	T.eq(c7.state, "not_measured")
	T.eq(c7.estimate.value, "60 km/h")
	T.eq(c7.estimate.tier, "(not on course for any yet)")
	-- not rated yet: when the first rating comes, not why the two differ
	T.eq(c7.estimate.note, "The first rating comes at the start of next month.")
	T.eq(card(w, 8).estimate.value, "80 km/h", "the median of 60, 80, 100")
	w.freqReads = 0
	local c5 = card(w, 5)
	T.eq(c5.state, "not_measured")
	T.eq(c5.estimate, nil, "no lap: none from the frequency")
	T.eq(card(w, 9).estimate, nil, "no lap, no frequency")
	T.eq(card(w, 6).estimate, nil, "no train running")
	T.eq(card(w, 3).estimate, nil, "one running, not lapped")
	-- the frequency is not read for the estimate
	card(w, 7)
	card(w, 8)
	T.eq(w.freqReads, 0)
	-- after the month: on the rated card, with the mark on the bar
	update(T.worker("express_fare", w), w)
	local r8 = card(w, 8)
	T.eq(r8.state, "rated")
	T.eq(r8.estimate.value, "80 km/h")
	T.eq(r8.estimate.tier, "(on course for an express)")
	T.near(r8.bar.est, 80 / (85 / 0.75), 1e-9)
	T.near(r8.bar.est, r8.estimate.mark, 1e-12)
	-- rated: why the estimate and the rating can differ
	T.truthy(r8.estimate.note:find("can differ from the estimate", 1, true), r8.estimate.note)
	-- a train sped up after the month: the estimate follows, the rating not yet
	for i = 1, 3 do
		local tv = w.components[80 + i].TRANSPORT_VEHICLE
		local lap = lapFor(20000, 120)
		tv.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lap / 2 })
		tv.sectionTimes = T.mock.userdata({ lap / 2000, lap / 2000 })
	end
	r8 = card(w, 8)
	T.eq(r8.speed, "80 km/h", "the rating as measured")
	T.eq(r8.estimate.value, "120 km/h")
	T.eq(r8.estimate.tier, "(on course for a limited express)")
	T.eq(r8.bar.est, 1, "past the bar's end: at the end")
end)

------------------------------------------------------------------------
-- the running time (D-20261221-10): the speed is the straight line over
-- the sum of sectionTimes (s, the sections without the stops), not over
-- the lap with stops from the departures
------------------------------------------------------------------------

-- EP025's VSE as read in game 2026-12-21 (express_fare_ep025_read): a
-- 9,759 m lap of 2 stops, running 192.4 + 195.2 s; the departures say a
-- lap of lapS s with the stops
local RUN_SECTIONS = { 192.4, 195.2 }
local RUN_STRAIGHT = 9759
local function runningVehicle(w, id, line, lapS)
	local tv = addVehicle(w, id, line, 2, lapS * 1000)
	-- newest at stop 1: the lap from the departures is span x sum / (sum -
	-- sections[1]) (model.vehicleLap), so span is set for a lap of lapS
	local span = lapS * 1000 * RUN_SECTIONS[2] / (RUN_SECTIONS[1] + RUN_SECTIONS[2])
	local newest = w.gameTime - 1000
	tv.lineStopDepartures = T.mock.userdata({ newest, newest - span })
	tv.sectionTimes = T.mock.userdata(RUN_SECTIONS)
	return tv
end

T.test("running time: straight / sum of sectionTimes, not the lap with stops (C1: 90.6 km/h, an express in 2012)", function()
	local w = world()
	w.year = 2012
	addLine(w, 7, { { 0, 0 }, { RUN_STRAIGHT / 2, 0 } })
	local tv = runningVehicle(w, 71, 7, 510)
	-- the lap from the departures is 510 s as set, not one in progress
	local lap, sum, _, raised = model.vehicleLap({ tv.lineStopDepartures[1], tv.lineStopDepartures[2] }, RUN_SECTIONS, 2, w.gameTime)
	T.near(lap, 510000, 1e-6); T.near(sum, 387.6, 1e-9); T.eq(raised, false)
	-- the old measure (the lap with stops) would say about 69 km/h
	T.near(model.speedKmh(RUN_STRAIGHT, lap), 68.9, 0.05)
	update(T.worker("express_fare", w), w)
	local rec = slice(w).lines["7"]
	T.near(rec.v, 90.6, 1e-9)
	T.near(RUN_STRAIGHT / 387.6 * 3.6, 90.64, 0.005)
	-- 2012: express 80, limited 94
	T.eq(rec.tier, "express"); T.eq(rec.m, 1.15)
	T.eq(slice(w).th.express, 80); T.eq(slice(w).th.limited, 94)
	-- the line window's estimate measures the same way
	T.eq(card(w, 7).estimate.value, "91 km/h")
end)

T.test("running time: the same sectionTimes with longer stops give the same speed (C2)", function()
	local w = world()
	w.year = 2012
	addLine(w, 7, { { 0, 0 }, { RUN_STRAIGHT / 2, 0 } })
	addLine(w, 8, { { 0, 0 }, { RUN_STRAIGHT / 2, 0 } })
	runningVehicle(w, 71, 7, 510)
	-- stops of 300 s more over the lap: the departures differ, the sections not
	runningVehicle(w, 81, 8, 810)
	update(T.worker("express_fare", w), w)
	local a, b = slice(w).lines["7"], slice(w).lines["8"]
	T.near(a.v, 90.6, 1e-9)
	T.eq(b.v, a.v)
	T.eq(b.tier, a.tier)
	T.eq(card(w, 8).estimate.value, card(w, 7).estimate.value)
	-- the line's value is the median over its vehicles' running times: a
	-- third vehicle with longer stops moves nothing
	local w2 = world()
	w2.year = 2012
	addLine(w2, 7, { { 0, 0 }, { RUN_STRAIGHT / 2, 0 } })
	runningVehicle(w2, 71, 7, 510)
	runningVehicle(w2, 72, 7, 900)
	runningVehicle(w2, 73, 7, 700)
	update(T.worker("express_fare", w2), w2)
	T.near(slice(w2).lines["7"].v, 90.6, 1e-9)
end)

T.test("running time: no estimate from the frequency without a lap; unreadable, 0 or NaN sectionTimes not counted (C4)", function()
	-- the model: no lap, a frequency given: nothing (it would be a lap with stops)
	T.eq(model.estimate({ used = 0, total = 2, straight = 20000 }, 1000), nil)
	T.eq(model.estimate({ used = 0, total = 2, straight = 20000 }), nil)
	local e = model.estimate({ speed = 72, used = 3, total = 3, straight = 20000 }, 100)
	T.eq(e.kmh, 72); T.eq(e.source, "laps")
	-- in the line window: a vehicle that has not left every stop yet
	-- (unvisited), the line's frequency readable: no estimate, the
	-- frequency not read
	local w = world()
	w.year = 2012
	frequencies(w, { [5] = 1 / 500 })
	addLine(w, 5, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 51, 5, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, w.gameTime - 1000 })
	addVehicle(w, 52, 5, 2, lapFor(20000, 90)).lineStopDepartures = T.mock.userdata({ 0, 0 })
	w.freqReads = 0
	local c = card(w, 5)
	T.eq(c.state, "not_measured")
	T.eq(c.estimate, nil)
	T.eq(w.freqReads, 0)
	-- sectionTimes unreadable, 0 or NaN: the vehicle is not counted
	for _, sec in ipairs({ { "x", 1 }, { 0, 100 }, { 0 / 0, 100 }, { math.huge, 100 }, { -1, 100 } }) do
		T.eq(select(2, model.vehicleLap({ 2000, 1000 }, sec, 2)), "sections", tostring(sec[1]))
	end
	local w2 = world()
	addLine(w2, 6, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w2, 61, 6, 2, lapFor(20000, 90), { sections = { 0 / 0, 400 } })
	addVehicle(w2, 62, 6, 2, lapFor(20000, 90), { sections = { 0, 400 } })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).lines["6"], nil, "no vehicle counted: not measured")
end)

T.test("line window estimate: none for a freight line or a kind not rated; Japanese texts", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 90), { capacities = { 0, 40 } })
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	-- before the first month the line is not told freight yet: no estimate either
	T.eq(card(w, 7).state, "not_measured")
	T.eq(card(w, 7).estimate, nil, "freight only, before the month")
	update(T.worker("express_fare", w), w)
	T.eq(card(w, 7).state, "freight")
	T.eq(card(w, 7).estimate, nil)
	T.eq(card(w, 8), nil)
	api.res.cargoTypeRep = nil
	-- the texts of the spec
	-- the 1930s (express 62, limited 75)
	local th = model.thresholds(1935)
	local v = model.lineView({ rec = { v = 80 }, th = th, est = { kmh = 90, source = "laps" } }, ja, fillJa)
	T.eq(v.speedName, "走行時の平均速度")
	T.eq(v.estimate.label, "今の運行での見込み")
	T.eq(v.estimate.value, "90 km/h")
	T.eq(v.estimate.tier, "（特急の基準に届く見込み）")
	T.eq(v.estimate.note, "見込みは、走っている車両の直近の1周の中央値です（止めた車両・車庫の車両は数えません）。認定は月ごとに測って前の月と均すので、見込みとずれることがあります。")
	-- not rated yet: the first rating's note instead
	T.eq(model.lineView({ th = th, est = { kmh = 70, source = "laps" } }, ja, fillJa).estimate.note, "認定は、次の月のはじめに初めて決まります。")
	T.eq(model.lineView({ rec = { v = 80 }, th = th, est = { kmh = 70 } }, ja, fillJa).estimate.tier, "（急行の基準に届く見込み）")
	T.eq(model.lineView({ rec = { v = 80 }, th = th, est = { kmh = 30 } }, ja, fillJa).estimate.tier, "（まだどの基準にも届かない見込み）")
	-- without an estimate: no row, no mark
	local none = model.lineView({ rec = { v = 80 }, th = th }, ja, fillJa)
	T.eq(none.estimate, nil)
	T.eq(none.bar.est, nil)
end)

T.test("line window estimate: read again at most every few seconds per line", function()
	local w = world()
	local clock = 100
	api.util.getApplicationTime = function() return clock end
	fastLine(w, 7, 60, 1)
	local s = T.worker("express_fare", w)
	local function read() return s.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = 7 }).estimate end
	T.eq(read().value, "60 km/h")
	local tv = w.components[71].TRANSPORT_VEHICLE
	local lap = lapFor(20000, 90)
	tv.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lap / 2 })
	tv.sectionTimes = T.mock.userdata({ lap / 2000, lap / 2000 })
	clock = 102
	T.eq(read().value, "60 km/h", "2 s later: the one read before")
	clock = 106
	T.eq(read().value, "90 km/h", "6 s later: read again")
	-- a slow read is logged once per line, and again only when slower
	local us = 0
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local step = 30000
	perf._setClock(function() us = us + step return us end)
	for k = 1, 4 do clock = 106 + 6 * k; read() end
	T.eq(w.logsWith("estimate ms"), 1, "30 ms four times: one line")
	step = 60000
	clock = 200; read()
	T.eq(w.logsWith("estimate ms"), 2, "slower: one more")
	perf._setClock(nil)
	api.gui = nil
end)

-- the vehicle window's answer for vehicle
local function vcard(w, vehicle)
	local s = T.worker("express_fare", w)
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_VEHICLE, { entity = vehicle })
end

T.test("vehicle window: a rated kind on a line shows its line's card; another kind none; on no line a grey line", function()
	local w = world()
	fastLine(w, 7, 130)
	update(T.worker("express_fare", w), w)
	-- a rail vehicle of line 7: the line's card under its name, no estimate
	local c = vcard(w, 71).fare
	T.eq(c.state, "rated")
	T.eq(c.title, "Express fare")
	T.eq(c.speed, "130 km/h")
	T.eq(c.tier, "Limited express")
	T.eq(c.line.entity, 7)
	T.eq(c.line.text, "Rating of line e7 (as in the line window)")
	T.eq(c.line.tip, "Opens the line's window")
	T.eq(c.estimate, nil, "the line's estimate is the line window's")
	T.eq(c.bar.est, nil)
	-- the same as the line window's card otherwise
	local l = card(w, 7)
	T.eq(c.notes[1], l.notes[1])
	T.eq(c.bar.tooltip, l.bar.tooltip)
	-- a bus (not rated by default): no card
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	T.eq(vcard(w, 81).fare, false)
	-- a rail vehicle on no line (line -1): the grey line of D-42
	local tv = addVehicle(w, 99, 7, 2, lapFor(20000, 90))
	tv.line = -1
	local n = vcard(w, 99).fare
	T.eq(n.state, "no_line")
	T.eq(#n.notes, 1)
	T.eq(n.notes[1], "Not on a line, so no express fare.")
	T.eq(n.line, nil)
	-- a line that is gone counts as none
	tv.line = 12345
	T.eq(vcard(w, 99).fare.state, "no_line")
	-- a bus on no line: no card
	w.components[81].TRANSPORT_VEHICLE.line = -1
	T.eq(vcard(w, 81).fare, false)
	-- not a vehicle: no card
	T.eq(vcard(w, 424242).fare, false)
	T.eq(vcard(w, nil), nil)
	-- the setting "all": the bus gets its line's card
	w.modParams = { express_fare__modes = 3 }
	w.components[81].TRANSPORT_VEHICLE.line = 8
	T.eq(vcard(w, 81).fare.line.entity, 8)
	-- a vehicle whose carrier cannot be read: its line's kind as the month told it
	w.modParams = {}
	w.components[81].TRANSPORT_VEHICLE.line = 8
	w.components[99].TRANSPORT_VEHICLE.line = 7
	w.gameTime = w.gameTime + MONTH
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).other["8"], true)
	w.components[81].TRANSPORT_VEHICLE.carrier = 77
	T.eq(vcard(w, 81).fare, false, "line 8 rated as another kind")
	w.components[71].TRANSPORT_VEHICLE.carrier = 77
	T.eq(vcard(w, 71).fare.line.entity, 7, "line 7 rated")
	-- switched off: nobody answers
	w.modParams = { express_fare = 1 }
	T.eq(vcard(w, 71), nil)
end)

T.test("vehicle window: freight and not-measured lines as in the line window; the Japanese texts", function()
	local w = world()
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 90))
	-- before any month: not measured, as the line window says
	local c = vcard(w, 71).fare
	T.eq(c.state, "not_measured")
	T.eq(c.estimate, nil)
	T.eq(c.notes[1], card(w, 7).notes[1])
	-- the texts of the spec
	local tr, fill = ja, fillJa
	local th = model.thresholds(1980)
	local v = model.vehicleView({ kind = true, line = 7, lineName = "東海道線", view = model.lineView({ rec = { v = 90 }, th = th, est = { kmh = 95 } }, tr, fill) }, tr, fill)
	T.eq(v.line.text, "路線 東海道線 の認定（路線ウィンドウと同じ）")
	T.eq(v.estimate, nil)
	T.eq(v.bar.est, nil)
	T.eq(model.vehicleView({ kind = true }, tr, fill).notes[1], "路線に入っていないので、特急料金はありません。")
	T.eq(model.vehicleView({ kind = false, line = 7 }, tr, fill), nil)
	T.eq(model.vehicleView(nil, tr, fill), nil)
	-- the line's kind not rated (the month's "other"): no card either
	T.eq(model.vehicleView({ kind = true, line = 7, view = { state = "not_eligible" } }, tr, fill), nil)
end)

-- the nodes builtin B made since before that root does not hold (base
-- warns "Preserved props ... not attached to the tree" for each)
local function strays(B, before, root)
	local held, seen = {}, {}
	local function walk(x)
		if type(x) == "number" and B.nodes[x] and not held[x] then
			held[x] = true
			walk(B.nodes[x].p)
		elseif type(x) == "table" and getmetatable(x) == nil and not seen[x] then
			seen[x] = true
			for _, v in pairs(x) do walk(v) end
		end
	end
	walk(root)
	local out = {}
	for id, n in pairs(B.nodes) do
		if not before[id] and not held[id] then out[#out + 1] = tostring(n.w) end
	end
	return out
end
local function nodeIds(B)
	local s = {}
	for id in pairs(B.nodes) do s[id] = true end
	return s
end

T.test("vehicle window: the plugin resource at order 12 and its script (the line's row opens the line window)", function()
	T.eq(T.mock.useFn("hummer_age_of_mobility::/features/express_fare/vehicle_eow.res@type"), "react-plugin ::VehicleEowExtensionPoint")
	local d = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/vehicle_eow.res@data")
	T.eq(d.filePath, "hummer_age_of_mobility::/features/express_fare/vehicle_eow.script@AoM_ExpressFareVehicle")
	T.eq(d.order, 12)
	-- between freshness (11) and the ageing line (54)
	T.truthy(T.mock.useFn("hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.res@data").order < d.order)
	T.truthy(T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.res@data").order > d.order)
	local w = world()
	local B = T.mock.builtin()
	local hooks, state, fired = {}, { v = nil }, {}
	w.modules["/gui/main/react.lua"] = {
		RegisterPluginRecipe = function(ep, name, fn) return { ep = ep, name = name, fn = fn } end,
		useState = function(init)
			if state.v == nil then state.v = init end
			return { old = function() return state.v end, set = function(_, v) state.v = v end }
		end,
		onMount = function(fn) hooks.mount = fn end,
		onEvent = function(name, fn) hooks[name] = fn end,
		fireEvent = function(_, name, p) fired[#fired + 1] = { name = name, p = p } end,
	}
	w.modules["/gui/main/builtin.lua"] = B.b
	local cardRecipe = B.recipe("ContentCard")
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return cardRecipe(p) end }
	w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = B.recipe("IconLabelIndicator") }
	w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEP" }
	local th = model.thresholds(1980)
	local answer = { fare = model.vehicleView({ kind = true, line = 7, lineName = "本線", view = model.lineView({ rec = { v = 130 }, th = th }, ja, fillJa) }, ja, fillJa) }
	answer.fare.line.tip = "開く"
	api.gui = { fireGuiScriptEvent = function(id, name, p)
		T.eq(id, "hummer_age_of_mobility")
		T.eq(name, model.EV_VEHICLE)
		T.eq(p.entity, 42)
		return answer
	end }
	local recipe = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/vehicle_eow.script@AoM_ExpressFareVehicle")
	T.eq(recipe.ep, "VEP")
	local function render(params)
		local before = nodeIds(B)
		local root = recipe.fn(params or { entityId = 42, gameCtx = {} })
		local out = strays(B, before, root)
		T.eq(#out, 0, "no node outside the tree: " .. table.concat(out, ", "))
		return B.tree(root)
	end
	T.eq(#render().children, 0, "nothing until read")
	hooks.mount()
	local tree = render()
	T.eq(tree.w, "BoxLayout")
	T.eq(tree.meta.class, "box-plugin-vertical-space")
	local box = tree.children[1]
	T.eq(box.children[1].layout.children[1].text, "特急料金")
	local cc = box.children[2]
	T.eq(cc.w, "ContentCard")
	T.eq(cc.meta.localKey, "aomExpressFareVehicle")
	T.eq(cc.separatorBetweenExtraChildren, nil, "no estimate part")
	local rows = cc.extraChildrenPermanent[1].children
	-- 1: the line's row, a button with the grey text
	T.eq(rows[1].w, "Button")
	T.eq(rows[1].content.children[1].text, "路線 本線 の認定（路線ウィンドウと同じ）")
	T.eq(rows[1].content.children[1].meta.class, "font-scale-annotation, aom-note")
	T.eq(rows[1].meta.tooltip, "開く")
	-- then the line window's rows: the speed row (the tier whole), the
	-- speed's name under it, the bar, the distance
	T.eq(rows[2].children[2].text, "130 km/h")
	T.eq(rows[2].children[3].text, "特急")
	T.eq(rows[3].text, "走行時の平均速度")
	T.eq(rows[4].w, "ProgressBar", "no mark: the plain bar")
	T.eq(rows[5].text, "特急の基準を 36 km/h 上回っています")
	T.eq(#rows, 5)
	-- the click opens the line's window as base's vehicle window does
	rows[1].onClick()
	T.eq(#fired, 1)
	T.eq(fired[1].name, "selectEntity")
	T.eq(fired[1].p.entity, 7)
	T.eq(fired[1].p.stack, true)
	-- on no line: the grey line alone
	answer = { fare = model.vehicleView({ kind = true }, ja, fillJa) }
	hooks[model.EV_TICK]()
	rows = render().children[1].children[2].extraChildrenPermanent[1].children
	T.eq(#rows, 1)
	T.eq(rows[1].text, "路線に入っていないので、特急料金はありません。")
	T.eq(rows[1].meta.class, "font-scale-annotation, aom-note")
	-- not rated kind: no card
	answer = { fare = false }
	hooks[model.EV_TICK]()
	T.eq(#render().children, 0)
	-- another company's vehicle: no card
	answer = { fare = model.vehicleView({ kind = true }, ja, fillJa) }
	hooks[model.EV_TICK]()
	T.eq(#render({ entityId = 42, ownershipState = "AI" }).children, 0)
	-- another company's vehicle is not read at all
	local asked = 0
	local fire = api.gui.fireGuiScriptEvent
	api.gui.fireGuiScriptEvent = function(...) asked = asked + 1 return fire(...) end
	render({ entityId = 42, ownershipState = "AI" })
	hooks[model.EV_TICK]()
	T.eq(asked, 0)
	render()
	hooks[model.EV_TICK]()
	T.eq(asked, 1)
	api.gui.fireGuiScriptEvent = fire
	-- an odd answer keeps the old card
	answer = 5
	hooks[model.EV_TICK]()
	T.eq(#render().children, 1)
	-- nobody answering (the feature off): the card goes, as the line window's
	answer = nil
	hooks[model.EV_TICK]()
	T.eq(#render().children, 0)
	api.gui = nil
end)

-- Regression: base's react.lua hands on api.gui.react.fireEvent, which in
-- the game (build 40460, BHP's e2e of 2026-12-12) is a callable engine
-- value whose type() is "table". The card checked type() == "function", so
-- the line's row never became the button that opens the line's window.
T.test("vehicle window: the line's row is a button for any fireEvent but nil (a function, a callable table); a raising one is logged once", function()
	local function setup(fireEvent)
		local w = world()
		local B = T.mock.builtin()
		local hooks, state = {}, { v = nil }
		local reactMod = {
			RegisterPluginRecipe = function(ep, name, fn) return { ep = ep, name = name, fn = fn } end,
			useState = function(init)
				if state.v == nil then state.v = init end
				return { old = function() return state.v end, set = function(_, v) state.v = v end }
			end,
			onMount = function(fn) hooks.mount = fn end,
			onEvent = function(name, fn) hooks[name] = fn end,
			fireEvent = fireEvent,
		}
		w.modules["/gui/main/react.lua"] = reactMod
		w.modules["/gui/main/builtin.lua"] = B.b
		local cardRecipe = B.recipe("ContentCard")
		w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return cardRecipe(p) end }
		w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = B.recipe("IconLabelIndicator") }
		w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEP" }
		local th = model.thresholds(1980)
		local answer = { fare = model.vehicleView({ kind = true, line = 7, lineName = "本線", view = model.lineView({ rec = { v = 130 }, th = th }, ja, fillJa) }, ja, fillJa) }
		api.gui = { fireGuiScriptEvent = function() return answer end }
		local recipe = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/vehicle_eow.script@AoM_ExpressFareVehicle")
		local params = { entityId = 42, gameCtx = {} }
		recipe.fn(params)
		hooks.mount()
		local tree = B.tree(recipe.fn(params))
		local rows = tree.children[1].children[2].extraChildrenPermanent[1].children
		return w, rows[1], reactMod
	end
	local fired = {}
	local function record(_, name, p) fired[#fired + 1] = { name = name, p = p } end
	local function check(what)
		T.eq(#fired, 1, what)
		T.eq(fired[1].name, "selectEntity", what)
		T.eq(fired[1].p.entity, 7, what)
		T.eq(fired[1].p.stack, true, what)
	end
	-- a Lua function (the tests' react, older bases)
	local _, row = setup(record)
	T.eq(row.w, "Button", "function")
	row.onClick()
	check("function")
	-- a callable table, as the game's api.gui.react.fireEvent
	fired = {}
	local callable = setmetatable({}, { __call = function(_, ...) return record(...) end })
	T.eq(type(callable), "table")
	_, row = setup(callable)
	T.eq(row.w, "Button", "callable table")
	T.eq(row.meta.class, "aom-fare-line-link")
	row.onClick()
	check("callable table")
	-- none: the grey text alone, nothing to press
	local w
	w, row = setup(nil)
	T.eq(row.w, "TextView", "nil")
	T.eq(row.text, "路線 本線 の認定（路線ウィンドウと同じ）")
	T.eq(row.onClick, nil)
	T.eq(w.logsWith("open line"), 0)
	-- one that raises: the click does not raise, the window stays; logged once
	local calls = 0
	w, row = setup(function() calls = calls + 1 error("no window here") end)
	T.eq(row.w, "Button", "raising")
	T.eq(select("#", row.onClick()), 1, "the click returns (nil), no error")
	local ok = pcall(row.onClick)
	T.truthy(ok, "a second click does not raise either")
	T.eq(calls, 2, "fireEvent was called on each click")
	T.eq(w.logsWith("AoM_ExpressFareVehicle (vehicle window, entity 42) open line failed"), 1, "one log line for the same error")
	T.eq(w.logsWith("no window here"), 1)
	api.gui = nil
end)

T.test("line window: the estimate under base's separator, the white mark over the bar", function()
	local w = world()
	local B = T.mock.builtin()
	local hooks, state = {}, { v = nil }
	w.modules["/gui/main/react.lua"] = {
		RegisterPluginRecipe = function(ep, name, fn) return { ep = ep, name = name, fn = fn } end,
		useState = function() return { old = function() return state.v end, set = function(_, v) state.v = v end } end,
		onMount = function(fn) hooks.mount = fn end,
		onEvent = function(name, fn) hooks[name] = fn end,
	}
	w.modules["/gui/main/builtin.lua"] = B.b
	local cardRecipe = B.recipe("ContentCard")
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return cardRecipe(p) end }
	w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = B.recipe("IconLabelIndicator") }
	w.modules["/gui/entity_window/line/line_eow.script.tl"] = { LineEowExtensionPoint = "EP" }
	-- the 1930s (express 62, limited 75): 70 an express, 90 a limited express
	local th = model.thresholds(1935)
	local answer = model.lineView({ rec = { v = 70 }, th = th, est = { kmh = 90, source = "laps" } }, ja, fillJa)
	api.gui = { fireGuiScriptEvent = function() return answer end }
	local recipe = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine")
	recipe.fn({ entityId = 7, gameCtx = {} })
	hooks.mount()
	local function render()
		local before = nodeIds(B)
		local root = recipe.fn({ entityId = 7, gameCtx = {} })
		local out = strays(B, before, root)
		T.eq(#out, 0, "no node outside the tree: " .. table.concat(out, ", "))
		return B.tree(root)
	end
	local tree = render()
	local cc = tree.children[1].children[2]
	T.eq(cc.separatorBetweenExtraChildren, true)
	T.eq(#cc.extraChildrenPermanent, 2)
	local rows = cc.extraChildrenPermanent[1].children
	-- the bar with the mark: a FloatingLayout, the bar filling it, the mark at the estimate
	T.eq(rows[2].meta.class, "font-scale-annotation, aom-note, aom-fare-speed-name")
	local holder = rows[3]
	T.eq(holder.meta.class, "aom-fare-barbox")
	local fl = holder.layout
	T.eq(fl.w, "FloatingLayout")
	T.eq(fl.children[1].h, -1)
	T.eq(fl.children[1].item.w, "ProgressBar")
	T.eq(fl.children[1].item.meta.class, "aom-fare-bar, font-scale-annotation")
	T.eq(#fl.children[1].item.thresholds, 2)
	T.near(fl.children[2].h, model.markH(90 / (75 / 0.75)), 1e-12)
	T.eq(fl.children[2].item.meta.class, "aom-fare-est-mark")
	T.eq(fl.children[2].item.mouseTransparent, true, "the bar keeps its tooltip")
	-- under the separator: the clock row and the grey note
	local est = cc.extraChildrenPermanent[2].children
	T.eq(#est, 3)
	local row = est[1].layout.children
	T.eq(est[1].meta.class, "aom-fare-est")
	T.eq(row[1].path, "::/gui/entity_window/icons/symbol_stop_watch.tga")
	T.eq(row[1].meta.class, "aom-fare-est-clock")
	T.eq(row[2].text, "今の運行での見込み")
	T.eq(row[3].text, "90 km/h")
	T.eq(row[3].meta.class, "font-scale-annotation, aom-fare-est-value")
	T.eq(#row, 3, "the clock, the label, the speed: the tier off the row")
	T.eq(est[2].text, "（特急の基準に届く見込み）")
	T.eq(est[2].meta.class, "font-scale-annotation, aom-fare-est-tier")
	T.eq(est[3].meta.class, "font-scale-annotation, aom-note")
	T.truthy(est[3].text:find("^見込みは、走っている車両の直近の1周の中央値です"), est[2].text)
	-- not measured yet, with an estimate: the note, then the estimate part
	answer = model.lineView({ th = th, est = { kmh = 50, source = "laps" } }, ja, fillJa)
	hooks[model.EV_TICK]()
	cc = render().children[1].children[2]
	T.eq(#cc.extraChildrenPermanent[1].children, 1)
	T.eq(cc.extraChildrenPermanent[2].children[1].layout.children[3].text, "50 km/h")
	T.eq(cc.extraChildrenPermanent[2].children[3].text, "認定は、次の月のはじめに初めて決まります。")
	-- without an estimate: one part, the plain bar
	answer = model.lineView({ rec = { v = 70 }, th = th }, ja, fillJa)
	hooks[model.EV_TICK]()
	cc = render().children[1].children[2]
	T.eq(#cc.extraChildrenPermanent, 1)
	T.eq(cc.separatorBetweenExtraChildren, nil)
	T.eq(cc.extraChildrenPermanent[1].children[3].w, "ProgressBar")
	api.gui = nil
end)

------------------------------------------------------------------------
-- the era introduction and the AoM window
------------------------------------------------------------------------

T.test("era lines: every decade of the table 1910-1980 has its line with the arrow, none from 1990; the same in every region", function()
	local eu80 = model.eraLines("europe", 1980)
	-- the values only (N15, N16): how the threshold is made is the AoM window's
	T.eq(eu80.ja[1], "特急料金の基準 92 → 94km/h： 走行時の平均速度がこれ以上の路線は特急で運賃 +50% → +60%、80km/h以上なら急行で +15%。")
	T.eq(eu80.en[1], "Express fare threshold 92 → 94km/h: lines at or above it in average running speed are limited expresses (fares +50% → +60%), from 80km/h expresses (+15%).")
	-- the 1980s: with the super tier's line after it
	T.eq(#eu80.ja, 2)
	T.truthy(eu80.ja[2]:find("超特急 1981年から：", 1, true))
	-- each decade from the row before, the fare's arrow where it changes
	local want = {
		[1910] = { "55 → 60km/h", "運賃 +30%、", "49km/h以上" },
		[1920] = { "60 → 64km/h", "運賃 +30%、", "54km/h以上" },
		[1930] = { "64 → 75km/h", "運賃 +30%、", "62km/h以上" },
		[1940] = { "75 → 85km/h", "運賃 +30% → +40%、", "70km/h以上" },
		[1950] = { "85 → 88km/h", "運賃 +40%、", "75km/h以上" },
		[1960] = { "88 → 90km/h", "運賃 +40% → +50%、", "80km/h以上" },
		[1970] = { "90 → 92km/h", "運賃 +50%、", "80km/h以上" },
		[1980] = { "92 → 94km/h", "運賃 +50% → +60%、", "80km/h以上" },
	}
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for d = 1910, 1980, 10 do
			local l = model.eraLines(r, d).ja
			T.truthy(#l >= 1, r .. " " .. d)
			for _, piece in ipairs(want[d]) do T.truthy(l[1]:find(piece, 1, true), r .. " " .. d .. ": " .. l[1]) end
			T.eq(l[1], model.eraLines("europe", d).ja[1], "the same in every region")
		end
		for d = 1990, 2050, 10 do T.eq(#model.eraLines(r, d).ja, 0, r .. " " .. d) end
	end
	T.truthy(model.eraLines("europe", 1900).ja[1]:find("^特急料金の基準 55km/h："), "the first decade: no arrow")
	T.eq(#model.eraLines("europe", nil).ja, 0)
	T.eq(#model.eraLines("europe", "x").ja, 0)
	-- no car, factor or floor in any line
	for d = 1900, 2050, 10 do
		for _, first in ipairs({ false, true }) do
			for _, l in ipairs(model.eraLines("europe", d, first).ja) do
				for _, w in ipairs({ "係数", "下限", "自家用車" }) do T.eq(l:find(w, 1, true), nil, l) end
			end
		end
	end
	-- wrap-friendly like the expected speed lines: short runs, the unit on
	-- its number, no space after 。 or 、 (the game's textAutoWrap wraps it;
	-- a space showed as a gap)
	local function chars(s) local _, n = s:gsub("[^\128-\191]", "") return n end
	for d = 1900, 2050, 10 do
		for _, l in ipairs(model.eraLines("europe", d, true).ja) do
			T.eq(l:find("%d km/h"), nil, l)
			T.eq(l:find("[。、]%s"), nil, l)
			for run in l:gmatch("%S+") do
				T.truthy(chars(run) <= 24, run)
				for _, bad in ipairs({ "。", "、", "：", "km/h" }) do T.truthy(run:sub(1, #bad) ~= bad, run) end
			end
		end
	end
	-- through era_and_region (the popup's text)
	T.truthy(texts.expressLines("europe", 1900).ja[1]:find("^特急料金の基準 55km/h："))
	T.eq(#texts.expressLines("europe", 1990).ja, 0)
	T.truthy(texts.expressLines("japan", 1940).ja[1]:find("75 → 85km/h", 1, true))
end)

T.test("era lines: in the popup and the notification only while express_fare is on", function()
	local function systems(t) return table.concat(t.impacts.systems.ja, "\n") end
	T.truthy(systems(texts.decadeText("europe", 1980, { speeds = true, express = true })):find("特急料金の基準 92 → 94km/h", 1, true))
	T.eq(systems(texts.decadeText("europe", 1980, { speeds = true })):find("特急料金", 1, true), nil, "not asked: none")
	T.eq(systems(texts.decadeText("europe", 1990, { speeds = true, express = true })):find("特急料金", 1, true), nil, "no change that decade")
	-- passenger_speed_xp off, express_fare on: the express line alone
	local only = systems(texts.decadeText("europe", 1980, { speeds = false, express = true }))
	T.truthy(only:find("特急料金", 1, true))
	T.eq(only:find("期待速度", 1, true), nil)
	-- an old factor setting left in the params, or params that cannot be
	-- read: the table's numbers all the same
	local w = world()
	w.modParams = { express_fare__coef = 5 }
	T.truthy(texts.expressLines("europe", 1980).ja[1]:find("92 → 94km/h", 1, true))
	w.paramsFail = true
	T.truthy(texts.expressLines("europe", 1980).ja[1]:find("92 → 94km/h", 1, true), "unreadable: the same")
	-- the notification
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.truthy(build({ kind = "era", region = "europe", decade = 1980, express = true }, "en").description:find("Express fare threshold", 1, true))
	T.eq(build({ kind = "era", region = "europe", decade = 1980 }, "en").description:find("Express fare", 1, true), nil)
	-- a factor an older notice sent along is not read
	w.paramsFail = false
	w.modParams = {}
	T.truthy(build({ kind = "era", region = "europe", decade = 1980, express = true, expressCoef = 1 }, "en").description:find("92 → 94km/h", 1, true))
	-- the popup (aom_window view)
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local function popup(on)
		return view.popup({
			lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
			isOn = function(id) if id == "express_fare" then return on end return id == "era_and_region" or id == "aom_window" end,
			era = { region = "europe" }, texts = texts, region = region, decade = 1980,
		})
	end
	local function has(p)
		for _, sec in ipairs(p.sections) do
			for _, l in ipairs(sec.lines) do if l:find("特急料金", 1, true) then return true end end
		end
		return false
	end
	T.eq(has(popup(true)), true)
	T.eq(has(popup(false)), false)
	-- the popup reads no factor (an old expressCoef in the input is ignored),
	-- also when this GUI cannot read the settings
	w.paramsFail = true
	local p = view.popup({
		lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
		isOn = function(id) return id == "express_fare" or id == "era_and_region" or id == "aom_window" end,
		era = { region = "europe" }, texts = texts, region = region, decade = 1980, expressCoef = 1,
	})
	local found = false
	for _, sec in ipairs(p.sections) do
		for _, l in ipairs(sec.lines) do if l:find("92 → 94km/h", 1, true) then found = true end end
	end
	T.truthy(found, "the table's numbers")
	-- the save's first introduction where the threshold does not change (the
	-- 1990s): said once
	local function popupAt(recorded, decade)
		return has(view.popup({
			lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
			isOn = function(id) return id == "express_fare" or id == "era_and_region" or id == "aom_window" end,
			era = { region = "europe", recordedYear = recorded }, texts = texts, region = region, decade = decade,
		}))
	end
	T.eq(popupAt(1990, 1990), true, "started in 1990: told")
	T.eq(popupAt(1985, 1990), true, "started in the late 1980s: the 1990s are its first")
	T.eq(popupAt(1900, 1990), false, "started in 1900: nothing new in 1990")
	T.eq(popupAt(1900, 1930), true, "every decade up to 1980 changes")
end)

T.test("era notice: the game script marks whether express_fare is on", function()
	local era = T.feature("era_and_region")
	local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
	local NOTIFICATION = 4
	local function sent(params, seed)
		local w = world()
		w.configDict = { nameList = "::/names/europe/europe.names" }
		w.modParams = params
		if seed then w.state.data = { f = { express_fare = seed }, v = { express_fare = f.gameScript.stateVersion }, core = {} } end
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		T.worker({ "era_and_region", "express_fare" }, w).update(nil, w.state, 1)
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then return c.p.params end
		end
		return nil
	end
	local on = sent({ era_and_region__notices = NOTIFICATION })
	T.truthy(on, "a notice was sent")
	T.eq(on.express, true)
	-- no factor sent along any more (D-20261201-12), also with an old
	-- slice that still has one
	T.eq(on.expressCoef, nil)
	T.eq(sent({ era_and_region__notices = NOTIFICATION }, { th = { coef = 1 } }).expressCoef, nil)
	-- the save's first introduction (recorded in 1980, the 1980s): marked
	T.eq(on.expressFirst, true)
	T.eq(sent({ era_and_region__notices = NOTIFICATION, express_fare = 1 }).express, false)
	T.eq(sent({ era_and_region__notices = NOTIFICATION, express_fare = 1 }).expressFirst, nil, "off: not marked")
end)

-- the speed tab since D-20261126-18 (express fares reward speed too); the
-- economy tab keeps neither rows nor a hint nor the feature
T.test("AoM window: the speed tab has the feature's line and why", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local eco, speed
	for _, t in ipairs(tabs.TABS) do
		if t.key == "economy" then eco = t end
		if t.key == "speed" then speed = t end
	end
	local rows = tabs.rowsOf("express_fare")
	T.eq(rows.tab, "speed")
	for _, g in ipairs(eco.groups) do
		for _, r in ipairs(g.rows) do T.truthy(r.needs[1] ~= "express_fare", "no express row in economy: " .. r.cond.ja) end
	end
	for _, h in ipairs(eco.hints) do for _, n in ipairs(h.needs) do T.truthy(n ~= "express_fare", "no express hint in economy") end end
	for _, it in ipairs(eco.features) do T.truthy(it.id ~= "express_fare", "not listed in economy") end
	for _, p in ipairs(eco.background) do T.truthy(not (p.needs and p.needs[1] == "express_fare"), "no express paragraph in economy") end
	-- its rows under the third heading, after the trip speed's two
	T.eq(speed.groups[3].title.ja, "特急料金")
	T.eq(speed.groups[3].rows[1].needs[1], "express_fare")
	local modes
	for _, r in ipairs(rows.rows) do
		T.eq(r.option, nil, "no row with a setting (the factor is gone)")
		if r.cond.ja == "急行・特急・超特急の認定" then modes = r end
	end
	-- the thresholds by decade under the rows (view.lua groupTables)
	T.eq(speed.groups[3].table, "express")
	-- the lines rated: railways by default, the setting widens them (J-5)
	T.truthy(modes and modes.res.ja:find("対象は鉄道の路線です", 1, true) and modes.res.ja:find("設定「対象の路線」で", 1, true))
	local why = false
	for _, p in ipairs(speed.background) do
		if p.needs and p.needs[1] == "express_fare" and not p.bg then
			why = true
			T.truthy(p.ja:find("バニラ", 1, true))
			T.eq(p.ja:find("本体", 1, true), nil)
		end
	end
	T.truthy(why, "why paragraph")
	for _, s in pairs(f.strings) do T.eq(s.ja:find("本体", 1, true), nil) end
	T.eq(f.description.ja:find("本体", 1, true), nil)
end)

-- the background paragraph E-B6 (written in aom-text's draft, generated
-- into backgrounds.lua) and the super express's row give the threshold as
-- a number: it must be the model's
T.test("AoM window: E-B6 and the super express row say the model's SUPER_KMH", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local t = tabs.BACKGROUNDS.TEXTS["E-B6"]
	local kmh = tostring(model.SUPER_KMH)
	T.truthy(t.ja:find("超特急の基準は " .. kmh .. " km/h", 1, true), t.ja)
	T.truthy(t.en:find(kmh .. " km/h", 1, true), t.en)
	-- no other speed in it
	for _, s in ipairs({ t.ja, t.en }) do
		for n in s:gmatch("(%d+) km/h") do T.eq(n, kmh, s) end
	end
	T.eq(tabs.BACKGROUNDS.TAB["E-B6"], "speed")
	local super
	for _, r in ipairs(tabs.rowsOf("express_fare").rows) do
		if r.cond.ja:find("^超特急") then super = r end
	end
	T.truthy(super, "the super express row")
	for _, s in ipairs({ super.cond.ja, super.cond.en, super.res.ja, super.res.en }) do
		for n in s:gmatch("(%d+) km/h") do T.eq(n, kmh, s) end
	end
end)

------------------------------------------------------------------------
-- the tiers by era and the super express (D-20261121-01)
------------------------------------------------------------------------

T.test("super express: 150 km/h from 1981, railways only, the edge 149.9 / 150, a th of its own per line", function()
	-- D-20261123-17: 150 km/h (160 was a placeholder)
	T.eq(model.SUPER_KMH, 150); T.eq(model.SUPER_MULT, 2.00); T.eq(model.SUPER_YEAR, 1981)
	T.eq(model.thresholds(1980).super, nil, "1980: not yet")
	local th = model.thresholds(1981)
	T.eq(th.super, 150)
	-- fixed: region and factor do not move it
	T.eq(model.thresholds(1981, "japan", 0.6).super, 150)
	T.eq(model.thresholds(2050, "north_america", 1.0).super, 150)
	local rail = model.forLine(th, true)
	T.eq((model.tier(149.9, rail)), "limited")
	T.eq(select(2, model.tier(149.9, rail)), 1.60)
	T.eq((model.tier(150, rail)), "super")
	T.eq(select(2, model.tier(150, rail)), 2.00)
	T.eq((model.tier(150 - 1e-12, rail)), "super", "a hair under from floating point")
	-- not a railway: limited express however fast (a plane on the straight line)
	local other = model.forLine(th, false)
	T.eq(other.super, nil)
	T.eq(th.super, 150, "the month's th is not changed")
	T.eq((model.tier(500, other)), "limited")
	-- before 1981 a railway past 150 stays a limited express
	T.eq((model.tier(200, model.forLine(model.thresholds(1980), true))), "limited")
	-- odd input
	T.eq(model.forLine(nil, true), nil)
	T.eq(model.superOf(nil), nil); T.eq(model.superOf({ super = "x" }), nil); T.eq(model.superOf({ super = 0 }), nil)
	T.eq(model.superOpen(nil), false); T.eq(model.superOpen(1980), false); T.eq(model.superOpen(1981), true)
	-- lineMonth rates with the line's th
	T.eq(model.lineMonth(nil, 165, 1, rail).tier, "super")
	T.eq(model.lineMonth(nil, 165, 1, other).tier, "limited")
end)

T.test("bar: the old scale without the super tier; with it the right end at 200 km/h and three marks (proposal A)", function()
	local th80 = model.thresholds(1980)
	local top, marks = model.barScale(model.forLine(th80, true))
	T.near(top, 94 / 0.75, 1e-9); T.eq(#marks, 2); T.near(marks[1], 0.75 * 80 / 94, 1e-9); T.near(marks[2], 0.75, 1e-9)
	local th81 = model.thresholds(1981)
	top, marks = model.barScale(model.forLine(th81, true))
	T.eq(top, 200); T.eq(#marks, 3)
	T.near(marks[1], 80 / 200, 1e-9); T.near(marks[2], 94 / 200, 1e-9); T.near(marks[3], 150 / 200, 1e-9)
	-- not a railway: as before
	top, marks = model.barScale(model.forLine(th81, false))
	T.near(top, 94 / 0.75, 1e-9); T.eq(#marks, 2)
	-- the express mark from the table's own column (1930s: 62 of 75)
	local _, m30 = model.barScale(model.thresholds(1935))
	T.near(m30[1], 0.75 * 62 / 75, 1e-12)
	-- a th without its express: the first row's share, no error
	local _, mNone = model.barScale({ limited = 100 })
	T.near(mNone[1], 0.75 * 44 / 55, 1e-12)
	-- every row: the mark sits where its own number is on the bar
	for _, r in ipairs(model.decadeRows()) do
		local t, mk = model.barScale(model.thresholds(r.decade))
		T.near(mk[1] * t, r.express, 1e-9, tostring(r.decade)); T.near(mk[2] * t, r.limited, 1e-9)
	end
end)

T.test("super express: its threshold is above the limited express one in every year from 1981", function()
	for y = model.SUPER_YEAR, 2100 do
		local th = model.thresholds(y)
		T.eq(th.super, model.SUPER_KMH, tostring(y))
		T.truthy(th.super > th.limited and th.limited > th.express, y .. ": " .. th.limited)
	end
	T.eq(model.thresholds(model.SUPER_YEAR - 1).super, nil)
	T.eq(model.thresholds(1900).super, nil)
end)

T.test("bar: the third mark and the card follow SUPER_KMH (one source)", function()
	local keep = model.SUPER_KMH
	model.SUPER_KMH = 170
	-- put back even when a check fails, so the later tests see the real one
	local ok, err = pcall(function()
		local th = model.forLine(model.thresholds(1981), true)
		local _, marks = model.barScale(th)
		T.near(marks[3], 170 / 200, 1e-9)
		local function tr(k) return f.strings[k].en end
		local function fillEn(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)] or "") end)) end
		local c = model.lineView({ th = th, eligible = true, superOk = true, rec = { v = 160, raw = 160 } }, tr, fillEn)
		T.eq(c.tier, "Limited express")
		T.eq(c.notes[1], fillEn(tr("line_to_super"), 10))
		T.truthy(c.bar.tooltip:find("super express 170 km/h", 1, true), c.bar.tooltip)
		T.truthy(c.bar.tooltip:find("is 170 km/h in every era", 1, true), c.bar.tooltip)
	end)
	model.SUPER_KMH = keep
	if not ok then error(err, 0) end
end)

-- a fast railway line (vanilla's modes of an electric train)
local function trainLine(w, id, kmh, opts)
	opts = opts or {}
	opts.modes = opts.modes or TRAIN_MODES
	fastLine(w, id, kmh, opts.vehicles, opts)
end

T.test("game script: 1981 rates a railway at 150 km/h a super express (x2), 1980 a limited express; a bus line never", function()
	for _, y in ipairs({ 1980, 1981 }) do
		local w = world()
		w.year = y
		w.modParams = { express_fare__modes = 3 }
		trainLine(w, 7, 165)
		trainLine(w, 8, 149.9)
		fastLine(w, 9, 200, nil, { carrier = ROAD })
		local s = T.worker("express_fare", w)
		update(s, w)
		local st = slice(w)
		T.eq(st.lines["7"].tier, y == 1981 and "super" or "limited", tostring(y))
		T.eq(st.express["7"], y == 1981 and 2.00 or 1.60, tostring(y))
		T.eq(st.lines["7"].rail, true)
		T.eq(st.lines["8"].tier, "limited", "149.9 " .. y)
		T.eq(st.lines["9"].tier, "limited", "a road line stays a limited express " .. y)
		T.eq(st.lines["9"].rail, nil)
		T.eq(st.th.super, y == 1981 and 150 or nil)
		T.eq(st.th.limitedMult, 1.60)
		T.eq(s.handleEvent(nil, w.state, "", PAX, FARE, { ride(7) })[1], y == 1981 and 2.00 or 1.60)
	end
end)

T.test("light rail: a railway line with one light rail vehicle is left out by default, with its reason; metro stays", function()
	local w = world()
	trainLine(w, 7, 130)
	-- light rail only
	fastLine(w, 8, 130, nil, { modes = LIGHTRAIL_MODES })
	-- a train and a light rail vehicle on one line
	addLine(w, 9, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 91, 9, 2, lapFor(20000, 130), { modes = TRAIN_MODES })
	addVehicle(w, 92, 9, 2, lapFor(20000, 130), { modes = { [TM.TRAM] = true } })
	-- a tram line: left out by the setting
	fastLine(w, 6, 130, nil, { carrier = 2 })
	update(T.worker("express_fare", w), w)
	local st = slice(w)
	T.eq(st.express["7"], 1.60, "a train (metro): rated")
	T.eq(st.other["8"], "lightrail"); T.eq(st.other["9"], "lightrail", "one vehicle is enough")
	T.eq(st.other["6"], true)
	T.eq(st.express["8"], nil); T.eq(st.express["9"], nil)
	T.eq(st.month_summary.v.lightrail, 2)
	-- the line window: a grey note, no numbers; the tram line no card
	local c8 = card(w, 8)
	T.eq(c8.state, "not_eligible"); T.eq(#c8.notes, 1)
	T.eq(c8.notes[1], f.strings.line_not_eligible_lightrail.en)
	T.eq(c8.bar, nil); T.eq(c8.speed, nil); T.eq(c8.estimate, nil)
	T.eq(card(w, 6), nil)
	-- the decided Japanese
	T.eq(f.strings.line_not_eligible_lightrail.ja, "ライトレールが含まれる路線は特急料金の対象外です。")
	-- the vehicle window: no card for either vehicle of the mixed line
	T.eq(vcard(w, 91).fare, false)
	T.eq(vcard(w, 92).fare, false)
	T.eq(vcard(w, 81).fare, false)
	T.eq(vcard(w, 71).fare.state, "rated")
end)

T.test("light rail: rated where trams are (\"Rail, tram and bus\"), but never a super express", function()
	local w = world()
	w.year = 1990
	w.modParams = { express_fare__modes = 2 }
	fastLine(w, 8, 170, nil, { modes = LIGHTRAIL_MODES })
	trainLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	local st = slice(w)
	T.eq(st.other and st.other["8"], nil)
	T.eq(st.lines["8"].tier, "limited")
	T.eq(st.lines["8"].rail, nil)
	T.eq(st.lines["7"].tier, "super")
	T.eq(vcard(w, 81).fare.tier, "Limited express")
	-- its card: the old bar, no super line
	local c8 = card(w, 8)
	T.eq(#c8.bar.marks, 2)
	T.eq(c8.bar.tooltip:find("super", 1, true), nil)
end)

T.test("light rail: modes that cannot be read count as a railway's, and the month says how many", function()
	local w = world()
	w.year = 1985
	-- no config at all (the test world's default vehicle)
	fastLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).lines["7"].tier, "super")
	T.eq(slice(w).month_summary.v.modes_unread, 2)
	T.eq(w.logsWith("light rail lines left out 0, vehicles with unreadable modes 2"), 1)
	-- modes readable but the enum missing: unreadable too
	local w2 = world()
	api.type.enum.TransportMode = nil
	fastLine(w2, 7, 130, nil, { modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.60)
	T.eq(slice(w2).month_summary.v.modes_unread, 2)
	-- a 1 for a mode counts as having it; 0 as not
	local w3 = world()
	fastLine(w3, 7, 130, nil, { modes = { [TM.ELECTRIC_TRAIN] = 1, [TM.TRAM] = 0 } })
	fastLine(w3, 8, 130, nil, { modes = { [TM.ELECTRIC_TRAIN] = 1, [TM.TRAM_TRACK] = 1 } })
	update(T.worker("express_fare", w3), w3)
	T.eq(slice(w3).express["7"], 1.60)
	T.eq(slice(w3).other["8"], "lightrail")
end)

T.test("log and summary: the tiers' rates, the super tier and the light rail count after the old fields", function()
	local w = world()
	w.year = 1981
	trainLine(w, 7, 170)
	fastLine(w, 8, 130, nil, { modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w), w)
	-- the old part as it was
	T.eq(w.logsWith("express_fare: month 10 (year 1981, europe): thresholds of the 1980s limited 94.0 / express 80.0 km/h | lines 2 (rated kind 1, measured 1: limited 0, express 0;"), 1, w.logs[#w.logs - 1])
	T.eq(w.logsWith("| tiers: super 1 (super 150 km/h +100% (railways only)), limited +60%, express +15% | light rail lines left out 1, vehicles with unreadable modes 0"), 1)
	T.eq(w.logsWith("e7 #7 super: 170.0 km/h"), 1)
	T.eq(w.logsWith("| fare +100%"), 1)
	local v = slice(w).month_summary.v
	T.eq(v.super, 1); T.eq(v.super_kmh, 150); T.eq(v.super_open, 1)
	T.eq(v.limited_mult, 1.60); T.eq(v.express_mult, 1.15); T.eq(v.super_mult, 2.00)
	T.eq(v.lightrail, 1); T.eq(v.modes_unread, 0)
	-- before 1981
	local w2 = world()
	trainLine(w2, 7, 170)
	update(T.worker("express_fare", w2), w2)
	T.eq(w2.logsWith("| tiers: super 0 (super closed until 1981), limited +60%, express +15%"), 1)
	local v2 = slice(w2).month_summary.v
	T.eq(v2.super, 0); T.eq(v2.super_kmh, 0); T.eq(v2.super_open, 0)
end)

T.test("line window: the super tier once open for a railway: its tier, +100%, the bar to 200 km/h, the notes and the tooltip", function()
	local w = world()
	w.year = 1981
	trainLine(w, 7, 170)
	trainLine(w, 8, 140.2)
	trainLine(w, 9, 90)
	fastLine(w, 5, 160, nil, { carrier = ROAD })
	w.modParams = { express_fare__modes = 2 }
	update(T.worker("express_fare", w), w)
	local c7 = card(w, 7)
	T.eq(c7.tier, "Super express")
	T.eq(c7.fare.label, "+100%"); T.eq(c7.fare.on, true)
	T.eq(#c7.bar.marks, 3); T.near(c7.bar.marks[3], 150 / 200, 1e-9)
	T.near(c7.bar.value, 170 / 200, 1e-3)
	T.eq(c7.notes[1], "20 km/h above the super express threshold")
	T.eq(c7.bar.tooltip:find("Thresholds: super express 150 km/h, limited express 94 km/h, express 80 km/h", 1, true), 1, c7.bar.tooltip)
	T.truthy(c7.bar.tooltip:find("The super express, from 1981, is 150 km/h in every era", 1, true), c7.bar.tooltip)
	-- a line without the super tier: the basis as before, no 150
	T.eq(card(w, 5).bar.tooltip:find("150", 1, true), nil)
	-- a limited express: how far to the super express, in place of "above"
	local c8 = card(w, 8)
	T.eq(c8.tier, "Limited express"); T.eq(c8.fare.label, "+60%")
	T.eq(#c8.notes, 1); T.eq(c8.notes[1], "10 km/h more for a super express")
	-- an express: as before, no super express figure
	local c9 = card(w, 9)
	T.eq(c9.notes[1], "4 km/h more for a limited express")
	-- not a railway: the old card
	local c5 = card(w, 5)
	T.eq(c5.tier, "Limited express"); T.eq(#c5.bar.marks, 2)
	T.eq(c5.notes[1], "66 km/h above the limited express threshold")
	-- right at 150
	local w2 = world()
	w2.year = 1981
	trainLine(w2, 7, 150.2)
	update(T.worker("express_fare", w2), w2)
	T.eq(card(w2, 7).notes[1], "Right at the super express threshold")
	-- Japanese
	T.eq(f.strings.line_tier_super.ja, "超特急")
	T.eq(fillJa(ja("line_to_super"), 10), "超特急まで あと 10 km/h")
end)

T.test("line window: before 1981 a railway past 150 km/h is a limited express with the old bar and notes", function()
	local w = world()
	trainLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	local c = card(w, 7)
	T.eq(c.tier, "Limited express"); T.eq(c.fare.label, "+60%")
	T.eq(#c.bar.marks, 2); T.eq(c.bar.value, 1)
	T.eq(c.notes[1], "76 km/h above the limited express threshold")
	T.eq(c.bar.tooltip:find("super", 1, true), nil)
	-- the estimate's tier and mark on the same th as the bar
	T.eq(c.estimate.tier, "(on course for a limited express)")
end)

T.test("line window estimate: the super tier's words on a railway once open, also before the first rating", function()
	local w = world()
	w.year = 1981
	trainLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	local c = card(w, 7)
	T.eq(c.estimate.tier, "(on course for a super express)")
	T.near(c.bar.est, 170 / 200, 1e-3)
	-- not rated yet: the estimate tells the railway from the vehicles of now
	local w2 = world()
	w2.year = 1981
	trainLine(w2, 7, 170)
	local c2 = card(w2, 7)
	T.eq(c2.state, "not_measured")
	T.eq(c2.estimate.tier, "(on course for a super express)")
	T.truthy(c2.notesTip:find("super express 150 km/h", 1, true), c2.notesTip)
	-- a saved th of before the tier: no super until the next month
	local w3 = world()
	w3.year = 1981
	trainLine(w3, 7, 170)
	update(T.worker("express_fare", w3), w3)
	slice(w3).th.super, slice(w3).th.limitedMult = nil, nil
	local c3 = card(w3, 7)
	-- (only a save of before this version has such a th, and none of its
	-- lines a super record: the card rates on the saved th, as the month does)
	T.eq(#c3.bar.marks, 2); T.eq(c3.fare.label, "+60%", "the rate from its car")
	T.eq(c3.tier, "Limited express", "the card rates on the saved th")
end)

T.test("super express: the vehicle window shows the same super card as the line window (no estimate)", function()
	local w = world()
	w.year = 1981
	trainLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	local c = vcard(w, 71).fare
	T.eq(c.state, "rated"); T.eq(c.tier, "Super express"); T.eq(c.fare.label, "+100%")
	T.eq(#c.bar.marks, 3); T.near(c.bar.marks[3], 150 / 200, 1e-9)
	T.eq(c.estimate, nil); T.eq(c.bar.est, nil)
end)

T.test("super express: December 1980 to January 1981 in one worker: the limited express becomes a super express", function()
	local w = world()
	w.year = 1980
	w.gameTime = 11 * MONTH + 1
	trainLine(w, 7, 170)
	local s = T.worker("express_fare", w)
	update(s, w)
	T.eq(slice(w).lines["7"].tier, "limited")
	T.eq(s.handleEvent(nil, w.state, "", PAX, FARE, { ride(7) })[1], 1.60)
	-- a record of before this version: no rail flag; the next month writes it
	slice(w).lines["7"].rail = nil
	w.year = 1981
	w.gameTime = 12 * MONTH + 1
	-- the vehicles ran on: their departures a month on
	for _, id in ipairs({ 71, 72 }) do
		local tv = w.components[id].TRANSPORT_VEHICLE
		local dep = {}
		for i, x in ipairs({ tv.lineStopDepartures[1], tv.lineStopDepartures[2] }) do dep[i] = x + MONTH end
		tv.lineStopDepartures = T.mock.userdata(dep)
	end
	update(s, w)
	T.eq(slice(w).month, 12)
	T.eq(slice(w).lines["7"].tier, "super")
	T.eq(slice(w).lines["7"].rail, true)
	T.eq(slice(w).th.super, 150)
	-- the fares (another worker: this one's cache is per second)
	T.eq(T.worker("express_fare", w).handleEvent(nil, w.state, "", PAX, FARE, { ride(7) })[1], 2.00, "x2 from the new month")
end)

T.test("old save: thresholds without the rates and super, records without rail: the cards read as before", function()
	local w = world()
	w.year = 1985
	trainLine(w, 7, 170)
	w.state.data = { f = { express_fare = {
		month = 9, th = { car = 105, coef = 0.8, limited = 84, express = 67.2, year = 1980 },
		lines = { ["7"] = { v = 170, raw = 170, at = 9, tier = "limited", m = 1.30 } }, express = { ["7"] = 1.30 }, other = {},
	} }, v = { express_fare = 1 }, core = {} }
	local c = card(w, 7)
	T.eq(c.state, "rated"); T.eq(c.tier, "Limited express"); T.eq(c.fare.label, "+60%", "the rate from the saved car")
	T.eq(#c.bar.marks, 2, "no super until the month rates with the flag")
	T.eq(vcard(w, 71).fare.tier, "Limited express")
	-- the next month's rating (month 10, the world's) writes the new fields
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).month, 10)
	T.eq(slice(w).th.super, 150); T.eq(slice(w).th.limitedMult, 1.60)
	T.eq(slice(w).lines["7"].tier, "super")
	T.eq(#card(w, 7).bar.marks, 3)
end)

T.test("light rail: a line mixing a light rail vehicle and one with unreadable modes is left out; modes with neither train nor tram are unreadable", function()
	local w = world()
	addLine(w, 9, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 91, 9, 2, lapFor(20000, 130))
	addVehicle(w, 92, 9, 2, lapFor(20000, 130), { modes = LIGHTRAIL_MODES })
	-- a map read off by one (a list from 1) shows neither: not a railway told apart
	fastLine(w, 8, 130, nil, { modes = { [TM.PERSON] = true } })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).other["9"], "lightrail")
	T.eq(slice(w).express["8"], 1.60, "unreadable: a railway's, as before")
	T.eq(slice(w).month_summary.v.modes_unread, 3)
end)

T.test("super express: a line left without vehicles keeps its rail flag and tier while its value is kept", function()
	local w = world()
	w.year = 1985
	trainLine(w, 7, 170)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).lines["7"].tier, "super")
	w.lineVehicles[7] = {}
	w.gameTime = 11 * MONTH + 1
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).lines["7"].tier, "super")
	T.eq(slice(w).lines["7"].rail, true)
end)

T.test("era lines: the super tier's line in the 1980s in every region, and in a later save's first introduction only", function()
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		local l = model.eraLines(r, 1980)
		local last = l.ja[#l.ja]
		T.eq(last, "超特急 1981年から： 走行時の平均速度が 150km/h以上の鉄道の路線は超特急、運賃 +100%。", r)
		T.eq(l.en[#l.en], "From 1981 there is a super express tier: railway lines at 150km/h or more in average running speed (fares +100%).")
		T.eq(#l.ja, #l.en)
		-- the threshold's line first (92 → 94, +50% → +60%), then the super tier's
		T.eq(#l.ja, 2); T.truthy(l.ja[1]:find("92 → 94km/h", 1, true), l.ja[1]); T.truthy(l.ja[1]:find("+50% → +60%", 1, true), l.ja[1])
		-- the 1970s and the 1990s: not by itself
		for _, d in ipairs({ 1970, 1990, 2000 }) do
			for _, x in ipairs(model.eraLines(r, d).ja) do T.eq(x:find("超特急", 1, true), nil, r .. " " .. d) end
		end
		-- a game started later: its first introduction has it; one started before 1980 not
		T.truthy(table.concat(model.eraLines(r, 2000, true).ja, "\n"):find("超特急", 1, true), r .. " 2000 first")
		T.eq(table.concat(model.eraLines(r, 1970, true).ja, "\n"):find("超特急", 1, true), nil, r .. " 1970 first")
	end
	-- the numbers come from the constants
	local keep = model.SUPER_KMH
	model.SUPER_KMH = 170
	T.truthy(model.eraLines("europe", 1980).ja[2]:find("170km/h", 1, true))
	model.SUPER_KMH = keep
end)

T.test("light rail: modes read off by one (a list from 1) never take a railway off; electric ones come out unreadable", function()
	local function shifted(m) local o = {} for k, v in pairs(m) do o[k + 1] = v end return o end
	local w = world()
	-- an electric train and electric light rail, shifted: none of the train
	-- or tram modes reads as had
	fastLine(w, 7, 130, nil, { modes = shifted(TRAIN_MODES) })
	fastLine(w, 8, 130, nil, { modes = shifted(LIGHTRAIL_MODES) })
	-- a diesel train shifted reads ELECTRIC_TRAIN: still a railway
	fastLine(w, 9, 130, nil, { modes = shifted({ [TM.PERSON] = true, [TM.TRAIN] = true }) })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60); T.eq(slice(w).express["8"], 1.60); T.eq(slice(w).express["9"], 1.60)
	T.eq(slice(w).other["7"], nil); T.eq(slice(w).other["9"], nil)
	T.eq(slice(w).month_summary.v.modes_unread, 4, "the electric ones, counted")
end)

T.test("lineView alone with the super tier (1981, Europe): the notes, tier, fare, estimate, marks and tooltip; superOk false as before", function()
	local function tr(k) return f.strings[k].en end
	local function fillEn(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)] or "") end)) end
	local th = model.thresholds(1981)
	local function view(v, superOk, est)
		return model.lineView({ th = th, eligible = true, superOk = superOk, rec = { v = v, raw = v }, est = est and { kmh = est, source = "laps", used = 2 } or nil }, tr, fillEn)
	end
	-- (1) a limited express at 130: how far to the super express
	local c = view(130, true)
	T.eq(c.tier, "Limited express")
	T.eq(c.notes[1], fillEn(tr("line_to_super"), 20)); T.eq(#c.notes, 1)
	-- (2) 165: super express, +100%
	c = view(165, true)
	T.eq(c.tier, tr("line_tier_super")); T.eq(c.fare.label, "+100%"); T.eq(c.fare.on, true)
	T.eq(c.notes[1], fillEn(tr("line_above_super"), 15))
	-- (3) right at 150
	T.eq(view(150, true).notes[1], tr("line_at_super"))
	-- (4) the estimate at 170
	c = view(130, true, 170)
	T.eq(c.estimate.tier, tr("line_est_super"))
	T.near(c.bar.est, 170 / 200, 1e-9)
	-- (5) three marks, the tooltip starting with the super thresholds
	T.eq(#c.bar.marks, 3)
	local head = fillEn(tr("line_threshold_super"), 150, 94, 80)
	T.eq(c.bar.tooltip:sub(1, #head), head)
	-- (6) not a railway (a plane): the limited express's card as before
	c = view(130, false, 170)
	T.eq(c.tier, "Limited express"); T.eq(c.fare.label, "+60%")
	T.eq(c.notes[1], fillEn(tr("line_above"), 36))
	T.eq(#c.bar.marks, 2)
	T.eq(c.estimate.tier, tr("line_est_limited"))
	T.eq(c.bar.tooltip:find("150", 1, true), nil)
end)

-- In game 2026-11-23 (aom_e2e_20261123/super150): a line whose only train
-- was sold and another bought for it lost its value after STALE_MONTHS,
-- was rated again once the new train had run a lap, and its card was
-- seen saying "not measured yet". The line's record is keyed by the line,
-- not by its vehicles: once the month rates it again, the card shows that
-- rating, as on a line never re-equipped. (The window in that check had
-- been open since before the new rating, its vehicle age as old: a card
-- not read again, not a record lost; this pins the record's path only.)
T.test("line window: a line re-equipped (its train sold, another bought) shows the month's new rating, not 'not measured'", function()
	local w = world()
	w.year = 1981
	frequencies(w, { [35] = 1 / 558, [36] = 1 / 217 })
	-- D1: one TGV at 165 km/h; C: one train at 130 km/h, never re-equipped
	trainLine(w, 35, 165, { vehicles = 1 })
	trainLine(w, 36, 130, { vehicles = 1 })
	update(T.worker("express_fare", w), w)
	T.eq(card(w, 35).tier, "Super express")
	-- the TGV sold, another train bought: no section times yet (in game
	-- its first months read 'sections')
	w.lineVehicles[35] = {}
	w.components[351] = nil
	addVehicle(w, 352, 35, 2, lapFor(20000, 156.3), { modes = TRAIN_MODES, sections = { 0, 0 } })
	-- C's train keeps running: a new lap every month
	local function month(m)
		w.gameTime = m * MONTH + 1
		local lapC = lapFor(20000, 130)
		w.components[361].TRANSPORT_VEHICLE.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lapC / 2 })
	end
	-- kept STALE_MONTHS, then gone: not measured, no estimate (none from
	-- the interval since D-20261221-10)
	for m = 11, 10 + model.STALE_MONTHS do
		month(m)
		update(T.worker("express_fare", w), w)
		T.eq(card(w, 35).state, "rated", "kept in month " .. m)
	end
	month(11 + model.STALE_MONTHS)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).lines["35"], nil)
	local gone = card(w, 35)
	T.eq(gone.state, "not_measured")
	T.eq(gone.estimate, nil)
	T.eq(card(w, 36).state, "rated", "the line never re-equipped keeps its rating meanwhile")
	-- the new train has run a lap: the next month rates the line again
	local tv = w.components[352].TRANSPORT_VEHICLE
	local lap = lapFor(20000, 156.3)
	month(12 + model.STALE_MONTHS)
	tv.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lap / 2 })
	tv.sectionTimes = T.mock.userdata({ lap / 2000, lap / 2000 })
	update(T.worker("express_fare", w), w)
	T.near(slice(w).lines["35"].v, 156.3, 0.05)
	T.eq(slice(w).express["35"], 2.00)
	local c = card(w, 35)
	T.eq(c.state, "rated")
	T.eq(c.speed, "156 km/h")
	T.eq(c.tier, "Super express")
	T.eq(c.fare.label, "+100%")
	T.eq(c.notes[1], "6 km/h above the super express threshold")
	for _, s in ipairs(c.notes) do T.eq(s:find("not measured", 1, true), nil, s) end
	T.eq(c.estimate.value, "156 km/h", "the estimate from the new train's lap")
	-- the vehicle window of the new train: the same rating
	T.eq(vcard(w, 352).fare.state, "rated")
	-- the line never re-equipped: as before
	local c36 = card(w, 36)
	T.eq(c36.state, "rated")
	T.eq(c36.tier, "Limited express")
	T.eq(c36.speed, "130 km/h")
end)

-- In game 2026-11-23 (aom_e2e_20261123/super150, S150c): a line window
-- opened before the line's first rating kept "not measured yet" and its
-- first estimate for months of play at speed 4, until reopened. The card
-- reads again on the GUI script's tick, and the tick counted only
-- api.gui.util's clock, which base's GUI never reads (it reads
-- api.util.getApplicationTime): no clock, no tick. Here the open card,
-- the GUI script and the tick are wired as in game, with base's clock.
local function openLineCard(w, s, line)
	local hooks, state = {}, { v = nil }
	w.modules["/gui/main/react.lua"] = {
		RegisterPluginRecipe = function(ep, name, fn) return { ep = ep, name = name, fn = fn } end,
		useState = function() return { old = function() return state.v end, set = function(_, v) state.v = v end } end,
		onMount = function(fn) hooks.mount = fn end,
		onEvent = function(name, fn) hooks[name] = fn end,
	}
	local function widget(kind) return function(t) t.w = kind return t end end
	w.modules["/gui/main/builtin.lua"] = { TextView = widget("TextView"), BoxLayout = widget("BoxLayout"), Component = widget("Component"), ImageView = widget("ImageView"),
		ProgressBar = widget("ProgressBar"), Button = widget("Button"), FloatingLayout = widget("FloatingLayout"), FloatingLayoutChild = widget("FloatingLayoutChild"),
		type = { Orientation = { Vertical = "V", Horizontal = "H" } } }
	w.modules["/gui/main/content_card.tl"] = { ContentCard = widget("ContentCard") }
	w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = widget("IconLabelIndicator") }
	w.modules["/gui/entity_window/line/line_eow.script.tl"] = { LineEowExtensionPoint = "EP" }
	local reads = 0
	api.gui = {
		fireGuiScriptEvent = function(_id, name, p)
			reads = reads + 1
			return s.guiHandleEvent(nil, w.state, w.guiState, "", "", name, p)
		end,
		fireReactEvent = function(name, p) if hooks[name] then hooks[name](nil, p) end end,
	}
	local recipe = T.mock.useFn("hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine")
	recipe.fn({ entityId = line })
	hooks.mount()
	-- every text of the card as rendered now
	local function texts()
		local out = {}
		local function walk(t)
			if type(t) ~= "table" then return end
			if type(t.text) == "string" then out[#out + 1] = t.text end
			if type(t.label) == "string" then out[#out + 1] = t.label end
			for k, v in pairs(t) do if type(v) == "table" and k ~= "type" then walk(v) end end
		end
		walk(recipe.fn({ entityId = line }))
		return table.concat(out, "\n")
	end
	return texts, function() return reads end
end

local function has(s, x) return s:find(x, 1, true) ~= nil end

T.test("line window left open: the card shows the month's new rating after the next tick, the estimate after its cache time", function()
	local w = world()
	w.year = 1981
	-- D1: one 0 Series, its laps at 113 km/h so far; not rated yet
	trainLine(w, 35, 113, { vehicles = 1 })
	local clock = 100
	api.util.getApplicationTime = function() return clock end
	local s = T.worker("express_fare", w)
	local texts, reads = openLineCard(w, s, 35)
	local t0 = texts()
	T.truthy(has(t0, "113 km/h"), t0)
	T.eq(has(t0, "Super express"), false, t0)
	T.eq(card(w, 35).state, "not_measured")
	s.guiUpdate(nil, w.state, w.guiState)
	local n = reads()
	-- the train now runs its laps at 156.3 km/h, and the month rates it
	local tv = w.components[351].TRANSPORT_VEHICLE
	local lap = lapFor(20000, 156.3)
	tv.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lap / 2 })
	tv.sectionTimes = T.mock.userdata({ lap / 2000, lap / 2000 })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).lines["35"].tier, "super")
	-- within the tick's 2 s: not read again
	clock = 101
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(reads(), n, "no tick within 2 s")
	T.eq(texts(), t0)
	-- the next tick: the rating; the estimate still the one read 2.5 s ago
	clock = 102.5
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(reads(), n + 1)
	local t1 = texts()
	T.truthy(has(t1, "156 km/h") and has(t1, "Super express") and has(t1, "+100%"), t1)
	T.truthy(has(t1, "113 km/h"), "the estimate kept its 5 s: " .. t1)
	-- a tick after the estimate's cache time: the estimate read again
	clock = 105.5
	s.guiUpdate(nil, w.state, w.guiState)
	local t2 = texts()
	T.eq(has(t2, "113 km/h"), false, t2)
	T.truthy(has(t2, "Super express"), t2)
	api.util.getApplicationTime = nil
	api.gui = nil
end)

T.test("GUI update: a TICK every 2 s by base's clock (api.util), every 120 frames with no clock (api.gui.util is not one)", function()
	local w = world()
	local fired = {}
	local t = 1000
	-- base's clock alone (as base's GUI reads it)
	api.util.getApplicationTime = function() return t end
	api.gui = { fireReactEvent = function(name) fired[#fired + 1] = name end }
	local s = T.worker("express_fare", w)
	s.guiUpdate(nil, w.state, w.guiState)
	t = t + 1
	s.guiUpdate(nil, w.state, w.guiState)
	t = t + 1
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 2)
	T.eq(fired[1], model.EV_TICK)
	-- no clock at all: by frames; a clock under api.gui.util (not in
	-- base's API) is not asked
	fired = {}
	api.util.getApplicationTime = nil
	local g = 50
	api.gui.util = { getApplicationTime = function() g = g + 2 return g end }
	s = T.worker("express_fare", w)
	for _ = 1, 119 do s.guiUpdate(nil, w.state, w.guiState) end
	T.eq(#fired, 0)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 1)
	for _ = 1, 120 do s.guiUpdate(nil, w.state, w.guiState) end
	T.eq(#fired, 2)
	T.eq(g, 50, "api.gui.util not read")
	api.gui = nil
end)

------------------------------------------------------------------------
-- the line window: no card for a kind of line not rated (D-20261224-03)
------------------------------------------------------------------------

local TRAM, AIR, WATER = 2, 3, 4

-- stationGroupSystem.getCarriers of the lines' stops (addLine's groups):
-- map = { [line] = { the carriers of stop 1, of stop 2, ... } }; a line
-- not in it raises. Returns the calls made, by station group.
local function stopCarriers(map)
	local calls = { n = 0 }
	api.engine.system.stationGroupSystem = {
		getCarriers = function(sg, station, terminal)
			calls.n = calls.n + 1
			calls[sg] = (calls[sg] or 0) + 1
			T.eq(station, 0); T.eq(terminal, 0)
			local stops = map[math.floor(sg / 100)]
			if not stops then error("no such station group") end
			return T.mock.userdata({ T.mock.userdata(stops[sg % 100]), T.mock.userdata({}) })
		end,
	}
	return calls
end

-- a worker kept open, with base's clock at at.t
local function reader(w, at)
	api.util.getApplicationTime = function() return at.t end
	local s = T.worker("express_fare", w)
	return function(line) return s.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = line }) end, s
end

-- the line's vehicles all sold
local function sell(w, line)
	for _, v in ipairs(w.lineVehicles[line]) do w.components[v] = nil end
	w.lineVehicles[line] = {}
end

local KINDS = { [21] = ROAD, [22] = TRAM, [23] = WATER, [24] = AIR }

T.test("not rated kinds: no card for a bus, tram, ship or plane line, before and after the month, read twice and after the cache time (C1)", function()
	local w = world()
	for id, c in pairs(KINDS) do fastLine(w, id, 130, 1, { carrier = c }) end
	local at = { t = 100 }
	local read = reader(w, at)
	for id in pairs(KINDS) do
		T.eq(read(id), nil, "before the month " .. id)
		T.eq(read(id), nil, "kept " .. id)
	end
	at.t = 106
	for id in pairs(KINDS) do T.eq(read(id), nil, "after the cache time " .. id) end
	update(T.worker("express_fare", w), w)
	for id in pairs(KINDS) do
		T.eq(slice(w).other[tostring(id)], true)
		T.eq(read(id), nil, "after the month " .. id)
	end
	at.t = 112
	for id in pairs(KINDS) do
		T.eq(read(id), nil); T.eq(read(id), nil)
	end
	T.eq(w.logsWith("error"), 0)
end)

T.test("not rated kinds: the setting decides which lines have a card (C2)", function()
	for modes, shown in pairs({ [2] = { [ROAD] = true, [TRAM] = true }, [3] = { [ROAD] = true, [TRAM] = true, [WATER] = true, [AIR] = true } }) do
		local w = world()
		w.modParams = { express_fare__modes = modes }
		for id, c in pairs(KINDS) do fastLine(w, id, 130, 1, { carrier = c }) end
		for id, c in pairs(KINDS) do
			local v = card(w, id)
			T.eq(v and v.state, shown[c] and "not_measured" or nil, modes .. "/" .. id)
		end
		update(T.worker("express_fare", w), w)
		for id, c in pairs(KINDS) do
			local v = card(w, id)
			T.eq(v and v.state, shown[c] and "rated" or nil, modes .. "/" .. id)
		end
	end
end)

T.test("not rated kinds: a railway line with light rail keeps its one note, in both languages (C3)", function()
	local w = world()
	trainLine(w, 9, 130, { vehicles = 1 })
	addVehicle(w, 92, 9, 2, lapFor(20000, 130), { modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).other["9"], "lightrail")
	local c = card(w, 9)
	T.eq(c.title, "Express fare"); T.eq(c.state, "not_eligible"); T.eq(#c.notes, 1)
	T.eq(c.notes[1], "Lines with light rail vehicles are not rated for express fares.")
	for _, k in ipairs({ "speed", "tier", "fare", "bar", "estimate", "notesTip" }) do T.eq(c[k], nil, k) end
	local lang = api.util.getLanguage
	api.util.getLanguage = function() return { code = "ja" } end
	local v = card(w, 9)
	api.util.getLanguage = lang
	T.eq(v.title, "特急料金"); T.eq(v.state, "not_eligible"); T.eq(#v.notes, 1)
	T.eq(v.notes[1], "ライトレールが含まれる路線は特急料金の対象外です。")
end)

T.test("not rated kinds: the railway's cards as before: rated, not measured, freight only, no vehicle, no stop (C4)", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	local calls = stopCarriers({ [4] = { { RAIL }, { RAIL } } })
	fastLine(w, 7, 130)
	fastLine(w, 6, 130, 1, { capacities = { 0, 40 } })
	update(T.worker("express_fare", w), w)
	-- made after the month: not measured yet
	fastLine(w, 8, 90, 1)
	addLine(w, 4, { { 0, 0 }, { 10000, 0 } })
	w.add(3, "LINE", { stops = T.mock.userdata({}) })
	local c7 = card(w, 7)
	T.eq(c7.state, "rated"); T.eq(c7.speed, "130 km/h"); T.eq(c7.tier, "Limited express"); T.eq(c7.fare.label, "+60%")
	T.eq(c7.notes[1], "36 km/h above the limited express threshold"); T.eq(c7.estimate.value, "130 km/h")
	local c8 = card(w, 8)
	T.eq(c8.state, "not_measured"); T.eq(c8.notes[1], f.strings.line_not_measured.en); T.eq(c8.estimate.value, "90 km/h")
	local c6 = card(w, 6)
	T.eq(c6.state, "freight"); T.eq(#c6.notes, 1); T.eq(c6.notes[1], f.strings.line_freight.en); T.eq(c6.estimate, nil)
	T.eq(calls.n, 0, "with vehicles the stops are not asked")
	-- no vehicle (its stations railway ones); no stop: the kind cannot be told
	for _, id in ipairs({ 4, 3 }) do
		local c = card(w, id)
		T.eq(c.state, "not_measured", tostring(id)); T.eq(#c.notes, 1); T.eq(c.notes[1], f.strings.line_not_measured.en); T.eq(c.estimate, nil)
	end
	api.res.cargoTypeRep = nil
end)

T.test("not rated kinds: a line without vehicles goes by its stops, asked once per cache time (C5)", function()
	local w = world()
	local calls = stopCarriers({ [21] = { { ROAD }, { ROAD } }, [23] = { { WATER }, { WATER } }, [22] = { { ROAD, TRAM }, { ROAD } },
		[31] = { { ROAD, RAIL }, { RAIL, ROAD } }, [32] = { { ROAD }, { RAIL } }, [33] = { {}, { ROAD } } })
	for _, id in ipairs({ 21, 22, 23, 31, 32, 33, 34 }) do addLine(w, id, { { 0, 0 }, { 10000, 0 } }) end
	local at = { t = 100 }
	local read = reader(w, at)
	T.eq(read(21), nil, "bus stops only"); T.eq(read(21), nil)
	T.eq(calls[2101], 1, "kept")
	at.t = 106
	T.eq(read(21), nil)
	T.eq(calls[2101], 2, "asked again after the cache time")
	T.eq(read(23), nil, "harbours only")
	T.eq(read(22), nil, "buses and trams, none rated")
	-- railways among the kinds every stop takes: shown
	T.eq(read(31).state, "not_measured")
	-- no kind common to every stop, a stop taking none, getCarriers raising
	for _, id in ipairs({ 32, 33, 34 }) do T.eq(read(id).state, "not_measured", tostring(id)) end
	-- no such system at all
	api.engine.system.stationGroupSystem = nil
	at.t = 112
	T.eq(read(21).state, "not_measured")
	T.eq(w.logsWith("error"), 0)
end)

T.test("not rated kinds: a stop with a negative station group is never asked for its carriers (C5)", function()
	local w = world()
	local calls = stopCarriers({ [21] = { { ROAD }, { ROAD } } })
	addLine(w, 21, { { 0, 0 }, { 10000, 0 } })
	w.add(21, "LINE", { stops = T.mock.userdata({ { stationGroup = 2101, station = 0, terminal = 0 }, { stationGroup = -1, station = -1, terminal = -1 } }) })
	T.eq(card(w, 21).state, "not_measured")
	-- the month's mark still says it
	w.lineVehicles[21] = {}
	addVehicle(w, 211, 21, 2, lapFor(20000, 90), { carrier = ROAD })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).other["21"], true)
	sell(w, 21)
	T.eq(card(w, 21), nil)
	T.eq(calls[-1], nil)
end)

T.test("not rated kinds: a bus line sold out stays without a card past the month; the month keeps what it kept (C5)", function()
	local w = world()
	local calls = stopCarriers({ [21] = { { ROAD }, { ROAD } } })
	fastLine(w, 21, 90, 2, { carrier = ROAD })
	fastLine(w, 7, 130)
	update(T.worker("express_fare", w), w)
	T.eq(card(w, 21), nil)
	sell(w, 21)
	T.eq(card(w, 21), nil, "sold, the month's mark still there")
	w.gameTime = 11 * MONTH + 1
	calls.n = 0
	update(T.worker("express_fare", w), w)
	T.eq(calls.n, 0, "the month does not ask the stops")
	-- the state of a line without vehicles as it was: no mark, no record,
	-- counted as a kind rated
	local st = slice(w)
	T.eq(st.other["21"], nil); T.eq(st.lines["21"], nil); T.eq(st.express["21"], nil)
	T.eq(st.month_summary.v.lines, 2); T.eq(st.month_summary.v.eligible, 2)
	local sets = w.state.sets
	T.eq(card(w, 21), nil, "past the month")
	T.eq(w.state.sets, sets, "reading the card saves nothing")
end)

T.test("not rated kinds: vehicles replaced by another kind: the kind of now, not the month's mark (C6)", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	fastLine(w, 21, 90, 1, { carrier = ROAD, capacities = { 50, 0 } })
	trainLine(w, 7, 130, { vehicles = 1, capacities = { 120, 0 } })
	fastLine(w, 9, 130, 1, { modes = LIGHTRAIL_MODES, capacities = { 120, 0 } })
	fastLine(w, 6, 90, 1, { capacities = { 0, 40 } })
	local at = { t = 100 }
	local read = reader(w, at)
	update(T.worker("express_fare", w), w)
	T.eq(read(21), nil); T.eq(read(7).state, "rated"); T.eq(read(9).state, "not_eligible"); T.eq(read(6).state, "freight")
	for _, id in ipairs({ 21, 7, 9, 6 }) do sell(w, id) end
	addVehicle(w, 215, 21, 2, lapFor(20000, 90), { modes = TRAIN_MODES, capacities = { 120, 0 } })
	for _, id in ipairs({ 7, 9 }) do addVehicle(w, id * 10 + 5, id, 2, lapFor(20000, 90), { carrier = ROAD, capacities = { 50, 0 } }) end
	addVehicle(w, 65, 6, 2, lapFor(20000, 90), { carrier = ROAD, capacities = { 0, 20 } })
	-- within the cache time the answer holds, then the kind of now
	T.eq(read(21), nil)
	at.t = 106
	T.eq(slice(w).other["21"], true)
	local c = read(21)
	T.eq(c.state, "not_measured", "bus -> train"); T.eq(c.estimate.value, "90 km/h")
	T.eq(read(7), nil, "a rated train -> bus")
	T.eq(read(9), nil, "light rail -> bus")
	T.eq(read(6), nil, "a freight train -> truck")
	api.res.cargoTypeRep = nil
end)

T.test("not rated kinds: a mark gone within the cache time: the estimate is read though the kind is kept", function()
	local w = world()
	fastLine(w, 9, 130, 1, { modes = LIGHTRAIL_MODES })
	local read = reader(w, { t = 100 })
	update(T.worker("express_fare", w), w)
	T.eq(read(9).state, "not_eligible")
	sell(w, 9)
	w.gameTime = 11 * MONTH + 1
	addVehicle(w, 95, 9, 2, lapFor(20000, 130), { modes = TRAIN_MODES })
	update(T.worker("express_fare", w), w)
	T.eq(read(9).state, "rated")
	T.eq(read(9).estimate.value, "130 km/h")
end)

T.test("not rated kinds: an open line window's card goes when its line becomes a bus line (C7)", function()
	local w = world()
	trainLine(w, 7, 130, { vehicles = 1 })
	update(T.worker("express_fare", w), w)
	local at = { t = 100 }
	local _, s = reader(w, at)
	local texts = openLineCard(w, s, 7)
	T.truthy(has(texts(), "Limited express"), texts())
	s.guiUpdate(nil, w.state, w.guiState)
	sell(w, 7)
	addVehicle(w, 75, 7, 2, lapFor(20000, 130), { carrier = ROAD })
	at.t = 106
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(texts(), "", "no title, no note")
	api.gui = nil
end)

T.test("not rated kinds: the vehicle window goes by the vehicle and the month's mark, as before (C8)", function()
	local w = world()
	local calls = stopCarriers({ [21] = { { ROAD }, { ROAD } } })
	fastLine(w, 21, 90, 1, { carrier = ROAD })
	trainLine(w, 7, 130, { vehicles = 1 })
	update(T.worker("express_fare", w), w)
	T.eq(vcard(w, 211).fare, false)
	T.eq(vcard(w, 71).fare.state, "rated")
	-- a railway vehicle on a line the month marked: no card, though the
	-- line window already says not measured
	sell(w, 21)
	addVehicle(w, 215, 21, 2, lapFor(20000, 90), { modes = TRAIN_MODES })
	T.eq(slice(w).other["21"], true)
	T.eq(vcard(w, 215).fare, false)
	-- a bus first on a rated railway line: the train's card stays
	table.insert(w.lineVehicles[7], 1, 75)
	addVehicle(w, 75, 7, 2, lapFor(20000, 90), { carrier = ROAD })
	T.eq(vcard(w, 71).fare.state, "rated")
	T.eq(vcard(w, 75).fare, false)
	T.eq(calls.n, 0, "the stops are not asked")
end)

T.test("news: the fastest railway line of each tier and of all, for the AoM window; the ratings are not touched by it", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	local SEATS, FREIGHT = { 120, 0 }, { 0, 40 }
	api.engine.util.getCalendarDate = function() return { year = 1980, month = 6, day = 9 } end
	fastLine(w, 1, 85, 1, { capacities = SEATS })
	fastLine(w, 2, 90, 1, { capacities = SEATS })
	fastLine(w, 3, 130, 1, { capacities = FREIGHT, modes = TRAIN_MODES })
	fastLine(w, 4, 125, 1, { capacities = SEATS, carrier = ROAD })
	fastLine(w, 5, 126, 1, { capacities = SEATS, modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w), w)
	local n = slice(w).news
	T.eq(n.month, slice(w).month); T.eq(n.y, 1980); T.eq(n.m, 6); T.eq(n.d, 9)
	T.eq(n.tiers.express.kmh, 90); T.eq(n.tiers.express.line, "e2")
	T.eq(n.tiers.limited, nil, "freight, a bus and light rail are no limited express here")
	T.eq(n.top.kmh, 130, "freight counts for the highest"); T.eq(n.top.line, "e3")
	T.eq(slice(w).lines["3"].tier, "limited", "rated as before")
	-- the next month without a new measurement: no news of a line
	w.gameTime = 11 * MONTH + 1
	for l = 1, 5 do
		for _, v in ipairs(w.lineVehicles[l]) do w.components[v].TRANSPORT_VEHICLE.userStopped = true end
	end
	update(T.worker("express_fare", w), w)
	n = slice(w).news
	T.eq(n.month, slice(w).month)
	T.eq(n.top, nil); T.eq(next(n.tiers), nil)
	T.eq(slice(w).lines["2"].tier, "express", "its value is kept all the same")
end)

T.test("news: the speed is the rated one, smoothed with the month before, not the month's own", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	fastLine(w, 7, 85, 1, { capacities = { 120, 0 } })
	update(T.worker("express_fare", w), w)
	w.gameTime = 11 * MONTH + 1
	w.components[71], w.entities[71] = nil, nil
	addVehicle(w, 72, 7, 2, lapFor(20000, 125), { capacities = { 120, 0 } })
	update(T.worker("express_fare", w), w)
	local rec, n = slice(w).lines["7"], slice(w).news
	T.truthy(rec.raw - rec.v > 5, "raw " .. rec.raw .. ", rated " .. rec.v)
	T.near(n.top.kmh, rec.v, 0.051)
	T.near(n.tiers[rec.tier].kmh, rec.v, 0.051)
end)

T.test("news: no line at all: the month alone", function()
	local w = world()
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).news.month, slice(w).month)
	T.eq(slice(w).news.top, nil)
end)
