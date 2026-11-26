-- express_fare: lines rated by their scheduled speed (straight line
-- between stops over a lap with stops) against the era's car speed x a
-- factor; rated lines' passengers pay +15% / +30-60% by era / +100% (super express, railways from 1981).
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

T.test("reference: the era's car speed is the expected speed table's intercity x 7, by region and decade", function()
	T.eq(model.carKmh(1900, "europe"), 17)
	T.eq(model.carKmh(1975, "europe"), 90)
	T.eq(model.carKmh(1980, "europe"), 105)
	T.eq(model.carKmh(1980, "japan"), 90)
	T.eq(model.carKmh(1970, "north_america"), 105)
	T.eq(model.carKmh(2050, "japan"), 105, "the same end everywhere")
	T.eq(model.carKmh(1980, nil), 105, "nil: Europe")
	T.eq(model.carKmh(1980, "mars"), 105, "unknown: Europe")
	-- it moves in the decades the expected speed between towns moves, so
	-- the regions' timing is the same
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for d = 1910, 2050, 10 do
			local a, b = psx.expectedFor(d - 10, r).intercityKmh, psx.expectedFor(d, r).intercityKmh
			T.eq(model.carKmh(d, r) ~= model.carKmh(d - 10, r), a ~= b, r .. " " .. d)
			T.truthy(model.carKmh(d, r) >= model.carKmh(d - 10, r), "never falls " .. r .. " " .. d)
		end
	end
end)

T.test("tiers: express from 0.8 of the threshold, limited express from 1.0, with the factor", function()
	local th = model.thresholds(1980, "europe", 0.8)
	T.eq(th.car, 105)
	T.near(th.limited, 84, 1e-9)
	T.near(th.express, 67.2, 1e-9)
	local function tier(v) return (model.tier(v, th)) end
	T.eq(tier(84), "limited")
	T.eq(select(2, model.tier(84, th)), 1.60)
	T.eq(tier(83.99), "express")
	T.eq(tier(67.2), "express")
	T.eq(select(2, model.tier(70, th)), 1.15)
	T.eq(tier(67.19), nil)
	T.eq(select(2, model.tier(10, th)), 1)
	T.eq(tier(nil), nil)
	T.eq(select(2, model.tier(90, nil)), 1)
	-- the factor moves both
	local th1 = model.thresholds(1980, "europe", 1.0)
	T.near(th1.limited, 105, 1e-9)
	T.eq((model.tier(90, th1)), "express")
	-- a factor that is not a positive number: the default
	T.near(model.thresholds(1980, "europe", "x").limited, 105 * model.DEFAULT_COEF, 1e-9)
	T.near(model.thresholds(1980, "europe", 0).limited, 105 * model.DEFAULT_COEF, 1e-9)
end)

T.test("floor: the limited express threshold is never below 50 km/h, express 40 (D-20261117-59)", function()
	T.eq(model.LIMITED_FLOOR_KMH, 50)
	-- 1900: a horse carriage's 17 km/h x 0.8 = 13.6, the floor instead
	local th = model.thresholds(1900, "europe", 0.8)
	T.eq(th.car, 17)
	T.eq(th.coef, 0.8)
	T.near(th.limited, 50, 1e-9)
	T.near(th.express, 40, 1e-9)
	T.eq(th.floor, true)
	-- the measured Mogul line (54.6 km/h): a limited express, near its low end
	T.eq((model.tier(54.6, th)), "limited")
	T.eq((model.tier(45, th)), "express")
	T.eq((model.tier(40, th)), "express")
	T.eq((model.tier(39.9, th)), nil)
	-- 1980: the car is above, no floor
	local th80 = model.thresholds(1980, "europe", 0.8)
	T.near(th80.limited, 84, 1e-9)
	T.eq(th80.floor, false)
	-- the decade the car x factor passes it: Europe 1950 55 x 0.8 = 44
	-- (floor), 1960 73 x 0.8 = 58.4
	T.near(model.thresholds(1950, "europe", 0.8).limited, 50, 1e-9)
	T.eq(model.thresholds(1950, "europe", 0.8).floor, true)
	T.near(model.thresholds(1960, "europe", 0.8).limited, 58.4, 1e-9)
	T.near(model.thresholds(1960, "europe", 0.8).express, 58.4 * 0.8, 1e-9)
	T.eq(model.thresholds(1960, "europe", 0.8).floor, false)
	T.near(model.thresholds(1950, "north_america", 0.8).limited, 55.2, 1e-9)
	T.eq(model.thresholds(1940, "north_america", 0.8).floor, true)
	T.eq(model.thresholds(1960, "japan", 0.8).floor, true)
	T.near(model.thresholds(1970, "japan", 0.8).limited, 58.4, 1e-9)
	-- the factor is on the car only, not on the floor
	T.near(model.thresholds(1900, "europe", 0.6).limited, 50, 1e-9)
	T.near(model.thresholds(1900, "europe", 1.0).limited, 50, 1e-9)
	T.near(model.thresholds(1960, "europe", 0.6).limited, 50, 1e-9, "73 x 0.6 = 43.8: still the floor")
	T.near(model.thresholds(1970, "europe", 0.6).limited, 54, 1e-9)
	T.near(model.thresholds(1950, "europe", 1.0).limited, 55, 1e-9)
	-- exactly at the floor (Europe 1940, 50 x 1.0): car x factor, the same value
	local at = model.thresholds(1940, "europe", 1.0)
	T.near(at.limited, 50, 1e-9)
	T.eq(at.floor, false)
	-- everywhere: max(floor, car x factor), express 0.8 of it
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for _, c in ipairs({ 0.6, 0.8, 1.0 }) do
			for d = 1900, 2050, 10 do
				local t = model.thresholds(d, r, c)
				local want = math.max(50, model.carKmh(d, r) * c)
				T.near(t.limited, want, 1e-9, r .. " " .. d .. " " .. c)
				T.near(t.express, want * model.EXPRESS_RATIO, 1e-9)
				T.eq(t.floor, model.carKmh(d, r) * c < 50)
			end
		end
	end
	-- a th saved before the flag existed (to 0.1 km/h) is read from its numbers
	T.eq(model.isFloor({ car = 17, coef = 0.8, limited = 50, express = 40 }), true)
	T.eq(model.isFloor({ car = 105, coef = 0.8, limited = 84, express = 67.2 }), false)
	T.eq(model.isFloor({ car = 17, coef = 0.8, limited = 13.6, express = 10.9 }), false, "saved before the floor: as rated then")
	T.eq(model.isFloor({ car = 1, coef = 0.3, limited = 0.3 }), false, "rounded to 0.1 up: not the floor")
	T.eq(model.isFloor({ car = 105, coef = 0.8, limited = 84, floor = true }), true, "the flag wins")
	T.eq(model.isFloor(nil), false)
	T.eq(model.isFloor({}), false)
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

T.test("lap: from the departures with the stops in them, the missing section by its share", function()
	-- 3 stops, newest at stop 2: left 1 at 100, 2 at 400, 3 at -200 (a lap before)
	local lap, sum = model.vehicleLap({ 100, 400, 0 }, { 3, 3, 3 }, 3, nil)
	T.eq(lap, nil, "a stop never left: unvisited")
	T.eq(sum, "unvisited")
	T.eq(select(2, model.vehicleLap({ 100, -5, 50 }, { 3, 3, 3 }, 3)), "unvisited")
	-- even: 3 sections of 1000 ms, newest at 2: dep2 = 5000, dep1 = 4000, dep3 = 3000
	lap = model.vehicleLap({ 4000, 5000, 3000 }, { 1, 1, 1 }, 3, 5100)
	T.near(lap, 3000, 1e-9)
	-- uneven: the sections with the stops 1000, 2000, 3000 (1->2, 2->3,
	-- 3->1); newest at 1 (t = 10000): left 3 at 7000, 2 at 5000. Missing:
	-- section 1 (1->2, 1000): lap = 5000 x 6 / 5 = 6000, exact
	lap, sum = model.vehicleLap({ 10000, 5000, 7000 }, { 1, 2, 3 }, 3, 10000)
	T.near(lap, 6000, 1e-9)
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
	local th = model.thresholds(1980, "europe", 0.8)
	local r = model.lineMonth(nil, 90, 10, th)
	T.eq(r.v, 90)
	T.eq(r.tier, "limited")
	T.eq(r.at, 10)
	r = model.lineMonth(r, 70, 11, th)
	T.eq(r.v, 80)
	T.eq(r.tier, "express")
	T.eq(r.raw, 70)
	-- no sample: kept for STALE_MONTHS, then gone
	local k = model.lineMonth(r, nil, 11 + model.STALE_MONTHS, th)
	T.eq(k.v, 80)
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
	fastLine(w, 7, 90)
	fastLine(w, 8, 40)
	local s = T.worker("express_fare", w)
	update(s, w)
	local st = slice(w)
	T.eq(st.month, 10)
	T.near(st.lines["7"].v, 90, 0.05)
	T.eq(st.lines["7"].tier, "limited")
	T.eq(st.express["7"], 1.60)
	T.eq(st.express["8"], nil)
	T.eq(st.lines["8"].tier, nil)
	T.eq(st.th.car, 105)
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

T.test("game script: express at 0.8, the next month smoothed, a new worker reads the rating from the state", function()
	local w = world()
	fastLine(w, 7, 70)
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.15)
	-- the next month the line runs at 98: (70 + 98) / 2 = 84 -> limited
	w.gameTime = 11 * MONTH + 1
	w.lineVehicles[7] = {}
	for i = 1, 2 do addVehicle(w, 700 + i, 7, 2, lapFor(20000, 98)) end
	local s2 = T.worker("express_fare", w)
	update(s2, w)
	T.near(slice(w).lines["7"].v, 84, 0.05)
	T.eq(slice(w).express["7"], 1.60)
	-- another worker, its own cache: the same answer
	local s3 = T.worker("express_fare", w)
	T.eq(s3.handleEvent(nil, w.state, "", PAX, FARE, { ride(7) })[1], 1.60)
	-- the card shows the smoothed value it is rated on and this month's
	local c = s3.guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = 7 })
	T.eq(c.speed, "84 km/h")
	T.truthy(c.speedTip:find("Average speed with stops: 84 km/h (measured monthly, smoothed with the month before; rated on this), this month's measurement 98 km/h", 1, true), c.speedTip)
	-- a month without a sample: the kept value, said so
	w.gameTime = 12 * MONTH + 1
	for _, v in ipairs(w.lineVehicles[7]) do w.components[v].TRANSPORT_VEHICLE.userStopped = true end
	update(T.worker("express_fare", w), w)
	c = T.worker("express_fare", w).guiHandleEvent(nil, w.state, w.guiState, "", "", model.EV_READ, { line = 7 })
	T.truthy(c.speedTip:find("not measured this month", 1, true), c.speedTip)
end)

T.test("game script: stopped, depot and incomplete vehicles are not counted; a line with none keeps its value two months", function()
	local w = world()
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 90))
	addVehicle(w, 72, 7, 2, lapFor(20000, 30), { stopped = true })
	addVehicle(w, 73, 7, 2, lapFor(20000, 30), { state = 3 })
	addVehicle(w, 74, 7, 2, lapFor(20000, 30), { state = 0 })
	addVehicle(w, 75, 7, 2, lapFor(20000, 30), { sections = {} })
	update(T.worker("express_fare", w), w)
	T.near(slice(w).lines["7"].v, 90, 0.05, "only the running, complete vehicle")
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
	addVehicle(w2, 71, 7, 2, lapFor(20000, 90), { depot = 555 })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.60)
end)

T.test("game script: no year, no measuring (the next update tries again); a line left without vehicles keeps its value", function()
	local w = world()
	w.year = nil
	fastLine(w, 7, 90)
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

T.test("game script: the setting picks the factor and the kinds of line rated", function()
	local w = world()
	fastLine(w, 7, 90)
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60)
	T.eq(slice(w).express["8"], nil, "buses: not by default")
	T.eq(slice(w).other["8"], true)
	-- factor 1.0 (threshold 105, express 84) and rail, tram and bus
	local w2 = world()
	w2.modParams = { express_fare__coef = 5, express_fare__modes = 2 }
	fastLine(w2, 7, 90)
	addLine(w2, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w2, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.15)
	T.eq(slice(w2).express["8"], 1.15)
	T.near(slice(w2).th.limited, 105, 1e-9)
	local o = T.options({ f }, {})
	T.eq(o.express_fare.coef, model.DEFAULT_COEF)
	T.eq(o.express_fare.modes, "rail")
	T.eq(o.express_fare.enabled, true)
end)

T.test("game script: the region and the decade move the threshold", function()
	-- 1980: Europe 105 x 0.8 = 84, Japan 90 x 0.8 = 72; a line at 80
	local era = T.feature("era_and_region")
	local function rated(regionName, y)
		local w = world()
		w.year = y
		fastLine(w, 7, 80)
		w.state.data = { f = { era_and_region = { region = regionName } }, v = { era_and_region = era.gameScript.stateVersion }, core = {} }
		update(T.worker({ "era_and_region", "express_fare" }, w), w)
		return slice(w).express["7"], slice(w).th
	end
	local eu, the = rated("europe", 1980)
	T.eq(eu, 1.15)
	T.eq(the.car, 105)
	local jp, thj = rated("japan", 1980)
	T.eq(jp, 1.50, "Japan 1980: a car of 90, +50%")
	T.eq(thj.car, 90)
	T.eq((rated("europe", 1975)), 1.50, "the 1970s: 90 x 0.8 = 72, a car of 85-100: +50%")
end)

T.test("game script: switched off, no fares and the ratings go", function()
	local w = world()
	fastLine(w, 7, 90)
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
	fastLine(w, 7, 90)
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
	fastLine(w, 7, 90)
	fastLine(w, 8, 20)
	update(T.worker("express_fare", w), w)
	T.eq(w.logsWith("express_fare: month 10 (year 1980, europe): thresholds car 105 km/h x 0.8 = limited 84.0 / express 67.2 km/h"), 1)
	T.eq(w.logsWith("lines 2 (rated kind 2, measured 2: limited 1, express 0; freight only 0; same departures as last month 0)"), 1)
	T.eq(w.logsWith("month 10 top 1 of 1 lines"), 1)
	T.eq(w.logsWith("e7 #7 limited: 90.0 km/h"), 1)
	T.eq(w.logsWith("lap with stops 800.0 s"), 1)
	T.eq(w.logsWith("e8 #8"), 0, "far below the threshold")
	-- no line to rate: no month line
	local w2 = world()
	update(T.worker("express_fare", w2), w2)
	T.eq(w2.logsWith("express_fare: month"), 0)
end)

T.test("month summary: the month line's numbers in the state for the telemetry, also with nothing to rate", function()
	local w = world()
	fastLine(w, 7, 90)
	fastLine(w, 8, 20)
	update(T.worker("express_fare", w), w)
	local ms = slice(w).month_summary
	T.eq(ms.month, 10)
	local v = ms.v
	T.eq(v.lines, 2); T.eq(v.eligible, 2); T.eq(v.measured, 2); T.eq(v.limited, 1); T.eq(v.express, 0)
	T.eq(v.freight, 0); T.eq(v.repeated, 0); T.eq(v.year, 1980)
	T.eq(v.car_kmh, 105); T.eq(v.coef, 0.8)
	T.eq(string.format("%.1f", v.limited_kmh), "84.0"); T.eq(string.format("%.1f", v.express_kmh), "67.2")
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

T.test("game script: a line whose vehicle did not leave a stop since last month keeps its value; a long stop slows it", function()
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
	-- now - oldest = 1000 s + 401 s > 800 s: the lap in progress, slower
	update(T.worker("express_fare", w), w)
	local r2 = slice(w).lines["7"]
	T.near(r2.raw, 20000 / ((MONTH + 401000) / 1000) * 3.6, 0.05)
	T.eq(w.logsWith("1 in a lap longer than the departures say"), 1, w.logs[#w.logs])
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
	fastLine(w, 7, 90)
	fastLine(w, 8, 70)
	fastLine(w, 9, 50)
	update(T.worker("express_fare", w), w)
	local c7 = card(w, 7)
	T.eq(c7.title, "Express fare")
	T.eq(c7.state, "rated")
	T.eq(c7.speed, "90 km/h")
	T.truthy(c7.speedTip:find("Average speed with stops = ", 1, true), "how it is measured in the tooltip")
	-- the name, with the railway term and what it is not (D-20261118-03)
	T.truthy(c7.speedTip:find("(what railways call the scheduled speed). It is not the top speed or the current speed.", 1, true), c7.speedTip)
	T.eq(c7.tier, "Limited express")
	T.eq(c7.fare.label, "+60%")
	T.eq(c7.fare.on, true)
	T.truthy(c7.fare.tooltip:find("Surcharge on passenger fares", 1, true) and c7.fare.tooltip:find("not to freight", 1, true), c7.fare.tooltip)
	T.eq(c7.bar.tooltip, "Thresholds: limited express 84 km/h, express 67 km/h\nThe thresholds are the era's car speed x a factor; while cars are still slow, a floor of limited express 50 km/h, express 40 km/h holds.")
	-- the limited threshold at 3/4 of the bar, the express one at 0.8 of that
	T.near(c7.bar.marks[1], 0.6, 1e-9)
	T.near(c7.bar.marks[2], 0.75, 1e-9)
	T.near(c7.bar.value, 90 / (84 / 0.75), 0.01)
	T.eq(c7.notes[1], "6 km/h above the limited express threshold")
	T.eq(#c7.notes, 1)
	local th = model.thresholds(1980, "europe", 0.8)
	local at = model.lineView({ rec = { v = 84.2 }, th = th }, function(k) return f.strings[k].en end, function(x) return x end)
	T.eq(at.notes[1], "Right at the limited express threshold")
	-- far above: the bar full, not past it
	local fast = model.lineView({ rec = { v = 400 }, th = th }, function(k) return f.strings[k].en end, function(x) return x end)
	T.eq(fast.bar.value, 1)
	local c8 = card(w, 8)
	T.eq(c8.tier, "Express")
	T.eq(c8.fare.label, "+15%")
	T.eq(c8.notes[1], "14 km/h more for a limited express")
	local c9 = card(w, 9)
	T.eq(c9.tier, "No surcharge")
	T.eq(c9.fare.label, "+0%")
	T.eq(c9.fare.on, false)
	T.eq(c9.notes[1], "18 km/h more for an express (34 km/h for a limited express)")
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

T.test("line window: a kind of line not rated says so; off: no card; before any month: the thresholds of now", function()
	local w = world()
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 81, 8, 2, lapFor(20000, 90), { carrier = ROAD })
	update(T.worker("express_fare", w), w)
	local c = card(w, 8)
	T.eq(c.state, "not_eligible")
	T.eq(#c.notes, 1)
	T.truthy(c.notes[1]:find("not rated", 1, true))
	-- switched off: the GUI hook is not called
	w.modParams = { express_fare = 1 }
	T.eq(card(w, 8), nil)
	-- no month measured yet: the thresholds from the year and the factor
	local w2 = world()
	local c2 = card(w2, 7)
	T.truthy(c2.notesTip:find("limited express 84 km/h", 1, true), c2.notesTip)
end)

T.test("line window: a freight-only line: the note alone (no bar, no fare effect), rated or not", function()
	local w = world()
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	addLine(w, 7, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 71, 7, 2, lapFor(20000, 90), { capacities = { 0, 40 } })
	fastLine(w, 8, 90, 1, { capacities = { 120, 0 } })
	-- a vehicle whose seats cannot be read counts as carrying passengers
	fastLine(w, 9, 90, 1)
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
	local v = model.lineView({ rec = { v = 70 }, th = model.thresholds(1980, "europe", 0.8), freight = true }, tr, fill)
	T.eq(v.notes[1], "割増は旅客だけです。この路線は旅客を運ばないので収入は変わりません。")
	-- not rated (the in-game case, 2026-11-17: a logs/planks line got the
	-- bar): the note alone too; not measured: the same
	v = model.lineView({ rec = { v = 10 }, th = model.thresholds(1980, "europe", 0.8), freight = true }, tr, fill)
	T.eq(v.state, "freight")
	T.eq(v.bar, nil)
	T.eq(#v.notes, 1)
	T.eq(model.lineView({ th = model.thresholds(1980, "europe", 0.8), freight = true }, tr, fill).state, "freight")
	-- a kind of line not rated stays so, freight or not
	T.eq(model.lineView({ th = model.thresholds(1980, "europe", 0.8), freight = true, eligible = false }, tr, fill).state, "not_eligible")
end)

T.test("line window: the Japanese texts", function()
	local th = model.thresholds(1980, "europe", 0.8)
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end
	local v = model.lineView({ rec = { v = 80, raw = 78 }, th = th, eligible = true }, tr, fill)
	T.eq(v.title, "特急料金")
	T.eq(v.speed, "80 km/h")
	T.eq(v.tier, "急行")
	T.eq(v.fare.label, "+15%")
	T.truthy(v.fare.tooltip:find("^乗客の運賃の割増\n"), v.fare.tooltip)
	T.truthy(v.speedTip:find("今月の測定 78 km/h", 1, true), v.speedTip)
	T.eq(v.bar.tooltip, "基準: 特急 84 km/h・急行 67 km/h\n基準は、その時代の自家用車の速さ × 係数です。自家用車がまだ遅い時代は、下限の特急 50 km/h・急行 40 km/h になります。")
	T.eq(v.notes[1], "特急まで あと 4 km/h")
	T.eq(model.lineView(nil, tr, fill), nil)
	T.eq(model.lineView({ rec = {} }, tr, fill), nil, "no thresholds")
	-- a record without a value: not measured
	T.eq(model.lineView({ rec = {}, th = th }, tr, fill).state, "not_measured")
end)

T.test("line window: while the floor holds the thresholds say so, the card's numbers follow it", function()
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)]) end)) end
	local th = model.thresholds(1900, "europe", 0.8)
	local v = model.lineView({ rec = { v = 45, raw = 45 }, th = th, eligible = true }, tr, fill)
	-- only the mark: today's car x factor read as "about to pass it"
	T.eq(v.bar.tooltip, "基準: 特急 50 km/h・急行 40 km/h（下限）\n基準は、その時代の自家用車の速さ × 係数です。自家用車がまだ遅い時代は、下限の特急 50 km/h・急行 40 km/h になります。")
	T.eq(v.bar.tooltip:find("17 km/h", 1, true), nil, "no car speed of today while the floor holds")
	T.eq(v.tier, "急行")
	T.eq(v.notes[1], "特急まで あと 5 km/h")
	T.near(v.bar.value, 45 / (50 / 0.75), 1e-9)
	local slow = model.lineView({ rec = { v = 30 }, th = th }, tr, fill)
	T.eq(slow.notes[1], "急行まで あと 10 km/h（特急まで 20 km/h）")
	-- not measured: the tooltip of the note
	T.truthy(model.lineView({ th = th }, tr, fill).notesTip:find("（下限）\n基準は、", 1, true))
	T.truthy(model.lineView({ th = th }, tr, fill).notesTip:find("下限の特急 50 km/h・急行 40 km/h になります。\n割増は乗客全員", 1, true), "the basis, then how the surcharge applies")
	T.truthy(model.lineView({ th = th }, function(k) return f.strings[k].en end, fill).notesTip:find("(floor)\nThe thresholds are the era's car speed", 1, true), "in English too")
	-- English
	local en = model.lineView({ rec = { v = 60 }, th = th }, function(k) return f.strings[k].en end, fill)
	T.eq(en.bar.tooltip, "Thresholds: limited express 50 km/h, express 40 km/h (floor)\nThe thresholds are the era's car speed x a factor; while cars are still slow, a floor of limited express 50 km/h, express 40 km/h holds.")
	T.eq(en.tier, "Limited express")
	-- above it: the car x factor, as before
	local v80 = model.lineView({ rec = { v = 80 }, th = model.thresholds(1980, "europe", 0.8) }, tr, fill)
	T.eq(v80.bar.tooltip, "基準: 特急 84 km/h・急行 67 km/h\n基準は、その時代の自家用車の速さ × 係数です。自家用車がまだ遅い時代は、下限の特急 50 km/h・急行 40 km/h になります。")
end)

T.test("game script: 1900 rates against the floor, saves it flagged; the card and the log say so", function()
	local w = world()
	w.year = 1902
	fastLine(w, 7, 54.6)
	fastLine(w, 8, 45)
	fastLine(w, 9, 30)
	update(T.worker("express_fare", w), w)
	local th = slice(w).th
	T.eq(th.car, 17)
	T.eq(th.limited, 50)
	T.eq(th.express, 40)
	T.eq(th.floor, true)
	T.eq(th.year, 1902)
	T.eq(slice(w).express["7"], 1.30)
	T.eq(slice(w).express["8"], 1.15)
	T.eq(slice(w).express["9"], nil)
	T.eq(w.logsWith("thresholds car 17 km/h x 0.8 = limited 50.0 (floor) / express 40.0 km/h"), 1)
	T.truthy(card(w, 7).bar.tooltip:find("express 40 km/h (floor)", 1, true))
	-- 1980: no floor in the log
	local w2 = world()
	fastLine(w2, 7, 90)
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).th.floor, false)
	T.eq(w2.logsWith("(floor)"), 0)
	-- the telemetry summary carries it as a number
	T.eq(slice(w).month_summary.v.floor, 1)
	T.eq(slice(w).month_summary.v.limited_kmh, 50)
	T.eq(slice(w2).month_summary.v.floor, 0)
end)

T.test("floor: the texts that state it in figures follow the constant", function()
	local fl, ex = tostring(model.LIMITED_FLOOR_KMH), tostring(model.LIMITED_FLOOR_KMH * model.EXPRESS_RATIO)
	local tip = f.params[1].key == "coef" and f.params[1].tooltip or nil
	for _, p in ipairs(f.params) do if p.key == "coef" then tip = p.tooltip end end
	T.truthy(tip.ja:find("特急 " .. fl .. " km/h・急行 " .. ex .. " km/h", 1, true), tip.ja)
	T.truthy(tip.en:find("limited express " .. fl .. " km/h, express " .. ex .. " km/h", 1, true), tip.en)
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local found = false
	local function walk(t, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if type(t.ja) == "string" and t.ja:find("自家用車がまだ遅い時代は", 1, true) then
			found = true
			T.truthy(t.ja:find("特急 " .. fl .. " km/h・急行 " .. ex .. " km/h", 1, true), t.ja)
			T.truthy(t.en:find("limited express " .. fl .. " km/h, express " .. ex .. " km/h", 1, true), t.en)
		end
		for _, v in pairs(t) do walk(v, seen) end
	end
	walk(tabs, {})
	T.truthy(found, "the rules row")
end)

T.test("era lines: the save's first introduction states the threshold even under the floor", function()
	-- Europe 1930: under the floor, no change, so no line ...
	T.eq(#model.eraLines("europe", 1930, 0.8).ja, 0)
	-- ... but the first introduction of a save started then says it, without an arrow
	local l = model.eraLines("europe", 1930, 0.8, true).ja[1]
	T.eq(l, "特急料金の基準 50km/h： 停車込みの平均速度がこれ以上の路線は特急で運賃 +30%、40km/h以上なら急行で +15%。")
	-- a decade it changes: the arrow as before
	T.truthy(model.eraLines("europe", 1960, 0.8, true).ja[1]:find("50 → 58km/h", 1, true))
	T.eq(#model.eraLines("europe", 1990, 0.8, true).ja, 2, "after the motorways too, and the super tier's (a game started after 1981)")
	T.eq(model.eraLines("europe", 1990, 0.8, true).ja[1]:find("→", 1, true), nil)
	T.truthy(model.eraLines("europe", 1990, 0.8, true).ja[2]:find("超特急 1981年から：", 1, true))
	-- through the era texts
	T.eq(#texts.runtimeLines("europe", 1930, { speeds = false, emissions = false, express = 0.8 }).ja, 0)
	T.truthy(table.concat(texts.runtimeLines("europe", 1930, { speeds = false, emissions = false, express = 0.8, expressFirst = true }).ja, "\n"):find("特急料金の基準 50km/h：", 1, true))
	-- the notification carries it
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.truthy(build({ kind = "era", region = "europe", decade = 1930, express = true, expressCoef = 0.8, expressFirst = true }, "ja").description:find("特急料金の基準 50km/h", 1, true))
	T.eq(build({ kind = "era", region = "europe", decade = 1930, express = true, expressCoef = 0.8 }, "ja").description:find("特急料金", 1, true), nil)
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
	local th = model.thresholds(1980, "europe", 0.8)
	local answer = model.lineView({ rec = { v = 90, raw = 95 }, th = th }, function(k) return f.strings[k].ja end,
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
	T.eq(top[2].text, "90 km/h")
	T.eq(top[2].meta.class, "font-scale-headline")
	T.eq(top[2].meta.tooltip, answer.speedTip)
	for _, c in ipairs(top) do T.truthy(c.text ~= "停車込みの平均速度", "the speed's name off the top row") end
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
	T.eq(rows[2].text, "停車込みの平均速度")
	T.eq(rows[2].meta.class, "font-scale-annotation, aom-note, aom-fare-speed-name")
	T.eq(rows[2].meta.tooltip, answer.speedTip)
	-- 3: base's bar with the two thresholds
	T.eq(rows[3].w, "ProgressBar")
	T.eq(rows[3].meta.class, "aom-fare-bar, font-scale-annotation")
	T.eq(#rows[3].thresholds, 2)
	T.eq(rows[3].meta.tooltip, answer.bar.tooltip)
	-- 4: how far from the threshold, an annotation
	T.eq(rows[4].text, "特急の基準を 6 km/h 上回っています")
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

T.test("estimate: the laps' speed first, the frequency's lap only without one, nil without either", function()
	T.eq(model.estimate(nil, 100), nil)
	local e = model.estimate({ speed = 72, used = 3, total = 3, straight = 20000 }, 100)
	T.eq(e.kmh, 72)
	T.eq(e.source, "laps")
	T.eq(e.used, 3)
	-- no lap: 20 km over a 1000 s lap from the frequency = 72 km/h
	e = model.estimate({ used = 0, total = 2, straight = 20000 }, 1000)
	T.near(e.kmh, 72, 1e-9)
	T.eq(e.source, "frequency")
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

T.test("line window estimate: 0, 1 and many vehicles, none lapped, the frequency only", function()
	local w = world()
	frequencies(w, { [5] = 1 / 500, [6] = 1 / 500, [3] = 1 / 500 })
	-- 0 vehicles: no estimate (no lap, no vehicle for the frequency)
	addLine(w, 4, { { 0, 0 }, { 10000, 0 } })
	-- 1 vehicle at 60 km/h
	fastLine(w, 7, 60, 1)
	-- 3 vehicles at 60, 80, 100: the median
	addLine(w, 8, { { 0, 0 }, { 10000, 0 } })
	for i, kmh in ipairs({ 60, 100, 80 }) do addVehicle(w, 80 + i, 8, 2, lapFor(20000, kmh)) end
	-- a vehicle that has not run a lap (a stop never left), a frequency
	-- of one every 500 s with 2 vehicles: a lap of 1000 s = 72 km/h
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
	-- one train running but not lapped, one in a depot: the lap is the
	-- interval (500 s) x the one running = 144 km/h over 20 km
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
	local c5 = card(w, 5)
	T.eq(c5.estimate.value, "72 km/h", "from the frequency")
	T.eq(c5.estimate.note, "No vehicle has run a full lap yet, so this estimate comes from the line's interval. The first rating comes at the start of next month.")
	T.eq(card(w, 9).estimate, nil, "no lap, no frequency")
	T.eq(card(w, 6).estimate, nil, "no train running")
	T.eq(card(w, 3).estimate.value, "144 km/h", "the one running x 500 s: 20 km in a lap of 500 s")
	-- the frequency is read only for a line without a lap
	w.freqReads = 0
	card(w, 7)
	card(w, 8)
	T.eq(w.freqReads, 0)
	-- after the month: on the rated card, with the mark on the bar
	update(T.worker("express_fare", w), w)
	local r8 = card(w, 8)
	T.eq(r8.state, "rated")
	T.eq(r8.estimate.value, "80 km/h")
	T.eq(r8.estimate.tier, "(on course for an express)")
	T.near(r8.bar.est, 80 / (84 / 0.75), 1e-9)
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
	T.eq(card(w, 8).state, "not_eligible")
	T.eq(card(w, 8).estimate, nil)
	api.res.cargoTypeRep = nil
	-- the texts of the spec
	local th = model.thresholds(1980, "europe", 0.8)
	local v = model.lineView({ rec = { v = 80 }, th = th, est = { kmh = 90, source = "laps" } }, ja, fillJa)
	T.eq(v.speedName, "停車込みの平均速度")
	T.eq(v.estimate.label, "今の運行での見込み")
	T.eq(v.estimate.value, "90 km/h")
	T.eq(v.estimate.tier, "（特急の基準に届く見込み）")
	T.eq(v.estimate.note, "見込みは、走っている車両の直近の1周の中央値です（止めた車両・車庫の車両は数えません）。認定は月ごとに測って前の月と均すので、見込みとずれることがあります。")
	-- rated, from the frequency: its note alone
	T.eq(model.lineView({ rec = { v = 80 }, th = th, est = { kmh = 70, source = "frequency" } }, ja, fillJa).estimate.note, "1周した車両がまだ無いので、運行間隔から出した見込みです。")
	-- not rated yet: the first rating's note instead; from the frequency, after its note
	T.eq(model.lineView({ th = th, est = { kmh = 70, source = "laps" } }, ja, fillJa).estimate.note, "認定は、次の月のはじめに初めて決まります。")
	T.eq(model.lineView({ th = th, est = { kmh = 70, source = "frequency" } }, ja, fillJa).estimate.note, "1周した車両がまだ無いので、運行間隔から出した見込みです。認定は、次の月のはじめに初めて決まります。")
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
	fastLine(w, 7, 90)
	update(T.worker("express_fare", w), w)
	-- a rail vehicle of line 7: the line's card under its name, no estimate
	local c = vcard(w, 71).fare
	T.eq(c.state, "rated")
	T.eq(c.title, "Express fare")
	T.eq(c.speed, "90 km/h")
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
	local th = model.thresholds(1980, "europe", 0.8)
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
	local th = model.thresholds(1980, "europe", 0.8)
	local answer = { fare = model.vehicleView({ kind = true, line = 7, lineName = "本線", view = model.lineView({ rec = { v = 90 }, th = th }, ja, fillJa) }, ja, fillJa) }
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
	T.eq(rows[2].children[2].text, "90 km/h")
	T.eq(rows[2].children[3].text, "特急")
	T.eq(rows[3].text, "停車込みの平均速度")
	T.eq(rows[4].w, "ProgressBar", "no mark: the plain bar")
	T.eq(rows[5].text, "特急の基準を 6 km/h 上回っています")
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
	local th = model.thresholds(1980, "europe", 0.8)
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
	T.near(fl.children[2].h, model.markH(90 / (84 / 0.75)), 1e-12)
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
	answer = model.lineView({ th = th, est = { kmh = 50, source = "frequency" } }, ja, fillJa)
	hooks[model.EV_TICK]()
	cc = render().children[1].children[2]
	T.eq(#cc.extraChildrenPermanent[1].children, 1)
	T.eq(cc.extraChildrenPermanent[2].children[1].layout.children[3].text, "50 km/h")
	T.eq(cc.extraChildrenPermanent[2].children[3].text, "1周した車両がまだ無いので、運行間隔から出した見込みです。認定は、次の月のはじめに初めて決まります。")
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

T.test("era lines: in the decades the threshold changes, with the setting's factor", function()
	local eu80 = model.eraLines("europe", 1980, 0.8)
	-- the values only (N15, N16): how the threshold is made is the AoM window's
	T.eq(eu80.ja[1], "特急料金の基準 72 → 84km/h： 停車込みの平均速度がこれ以上の路線は特急で運賃 +50% → +60%、67km/h以上なら急行で +15%。")
	T.eq(eu80.en[1], "Express fare threshold 72 → 84km/h: lines at or above it in average speed with stops are limited expresses (fares +50% → +60%), from 67km/h expresses (+15%).")
	T.eq(#model.eraLines("europe", 1990, 0.8).ja, 0, "no change after the motorways")
	T.eq(#model.eraLines("japan", 1990, 0.8).ja, 1, "Japan gets there later")
	T.truthy(model.eraLines("europe", 1900, 0.8).ja[1]:find("^特急料金の基準 50km/h："), "the first decade: no arrow")
	-- the factor shows in the numbers only (factor 1: 105 km/h)
	T.truthy(model.eraLines("europe", 1980, 1).ja[1]:find("→ 105km/h", 1, true), model.eraLines("europe", 1980, 1).ja[1])
	T.eq(model.eraLines("europe", 1980, 1).ja[1]:find("係数", 1, true), nil)
	T.eq(#model.eraLines("europe", nil, 0.8).ja, 0)
	-- wrap-friendly like the expected speed lines: short runs, the unit on
	-- its number, no space after 。 or 、 (the game's textAutoWrap wraps it;
	-- a space showed as a gap)
	local function chars(s) local _, n = s:gsub("[^\128-\191]", "") return n end
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for d = 1900, 2050, 10 do
			for _, l in ipairs(model.eraLines(r, d, 0.8).ja) do
				T.eq(l:find("%d km/h"), nil, l)
				T.eq(l:find("[。、]%s"), nil, l)
				-- the floor's reason is one approved sentence without a space
				-- (D-20261119-15), like the pollution control lines: the
				-- window wraps it (textAutoWrap); what must not happen is a
				-- line starting with punctuation or a unit
				for run in l:gmatch("%S+") do
					T.truthy(chars(run) <= 24, run)
					for _, bad in ipairs({ "。", "、", "：", "km/h" }) do T.truthy(run:sub(1, #bad) ~= bad, run) end
				end
			end
		end
	end
end)

T.test("era lines: the floor, and no change announced while it holds", function()
	local eu00 = model.eraLines("europe", 1900, 0.8)
	T.eq(eu00.ja[1], "特急料金の基準 50km/h： 停車込みの平均速度がこれ以上の路線は特急で運賃 +30%、40km/h以上なら急行で +15%。")
	T.eq(eu00.en[1], "Express fare threshold 50km/h: lines at or above it in average speed with stops are limited expresses (fares +30%), from 40km/h expresses (+15%).")
	-- the car rises in 1910-1950, the threshold does not: no line
	for d = 1910, 1950, 10 do T.eq(#model.eraLines("europe", d, 0.8).ja, 0, "europe " .. d) end
	-- the decade the car x factor passes it: from the floor, as the car
	local eu60 = model.eraLines("europe", 1960, 0.8).ja[1]
	T.eq(eu60, "特急料金の基準 50 → 58km/h： 停車込みの平均速度がこれ以上の路線は特急で運賃 +30% → +40%、47km/h以上なら急行で +15%。")
	T.truthy(model.eraLines("north_america", 1950, 0.8).ja[1]:find("50 → 55km/h", 1, true))
	T.eq(#model.eraLines("north_america", 1940, 0.8).ja, 0)
	T.truthy(model.eraLines("japan", 1970, 0.8).ja[1]:find("50 → 58km/h", 1, true))
	T.eq(#model.eraLines("japan", 1960, 0.8).ja, 0)
	-- factor 0.6: Europe passes it in 1970 (90 x 0.6 = 54); in 1960 the
	-- threshold stays at the floor but the fare goes by the car (73: +40%),
	-- so the decade has its line, the fare's arrow without the threshold's
	local eu60f = model.eraLines("europe", 1960, 0.6).ja[1]
	T.truthy(eu60f:find("特急料金の基準 50km/h：", 1, true), eu60f)
	T.truthy(eu60f:find("運賃 +30% → +40%、", 1, true), eu60f)
	T.truthy(model.eraLines("europe", 1970, 0.6).ja[1]:find("50 → 54km/h", 1, true))
	-- factor 1.0: Europe 1940 reaches 50 exactly (the same threshold: no
	-- line), 1950 55
	T.eq(#model.eraLines("europe", 1940, 1.0).ja, 0)
	T.truthy(model.eraLines("europe", 1950, 1.0).ja[1]:find("50 → 55km/h", 1, true))
	-- no line ever announces a change that is none, nor the car x factor
	-- while the floor holds
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for _, c in ipairs({ 0.6, 0.8, 1.0 }) do
			for d = 1900, 2050, 10 do
				for _, l in ipairs(model.eraLines(r, d, c).ja) do
					local a, b = l:match("基準 (%d+) → (%d+)km/h")
					T.truthy(a == nil or a ~= b, l)
					-- the floor and the car x factor are not told here (N15, N16)
					T.eq(l:find("下限", 1, true), nil, l); T.eq(l:find("自家用車", 1, true), nil, l)
				end
			end
		end
	end
	-- through era_and_region (the popup's text)
	T.truthy(texts.expressLines("europe", 1900, 0.8).ja[1]:find("^特急料金の基準 50km/h："))
	T.eq(#texts.expressLines("europe", 1930, 0.8).ja, 0)
end)

T.test("era lines: in the popup and the notification only while express_fare is on", function()
	local function systems(t) return table.concat(t.impacts.systems.ja, "\n") end
	T.truthy(systems(texts.decadeText("europe", 1980, { speeds = true, express = true })):find("特急料金の基準 72 → 84km/h", 1, true))
	T.eq(systems(texts.decadeText("europe", 1980, { speeds = true })):find("特急料金", 1, true), nil, "not asked: none")
	T.eq(systems(texts.decadeText("europe", 1990, { speeds = true, express = true })):find("特急料金", 1, true), nil, "no change that decade")
	-- passenger_speed_xp off, express_fare on: the express line alone
	local only = systems(texts.decadeText("europe", 1980, { speeds = false, express = true }))
	T.truthy(only:find("特急料金", 1, true))
	T.eq(only:find("期待速度", 1, true), nil)
	-- the setting's factor
	local w = world()
	w.modParams = { express_fare__coef = 5 }
	T.truthy(texts.expressLines("europe", 1980).ja[1]:find("90 → 105km/h", 1, true))
	w.paramsFail = true
	T.truthy(texts.expressLines("europe", 1980).ja[1]:find("72 → 84km/h", 1, true), "unreadable: the default")
	-- the notification
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.truthy(build({ kind = "era", region = "europe", decade = 1980, express = true }, "en").description:find("Express fare threshold", 1, true))
	T.eq(build({ kind = "era", region = "europe", decade = 1980 }, "en").description:find("Express fare", 1, true), nil)
	-- the factor sent along is used, not the current setting
	w.paramsFail = false
	w.modParams = {}
	T.truthy(build({ kind = "era", region = "europe", decade = 1980, express = true, expressCoef = 1 }, "en").description:find("90 → 105km/h", 1, true))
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
	-- the factor the game script rated with reaches the popup, also when
	-- this GUI cannot read the setting
	w.paramsFail = true
	local p = view.popup({
		lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
		isOn = function(id) return id == "express_fare" or id == "era_and_region" or id == "aom_window" end,
		era = { region = "europe" }, texts = texts, region = region, decade = 1980, expressCoef = 1,
	})
	local found = false
	for _, sec in ipairs(p.sections) do
		for _, l in ipairs(sec.lines) do if l:find("90 → 105km/h", 1, true) then found = true end end
	end
	T.truthy(found, "factor 1 from the game script")
	-- the save's first introduction under the floor: the threshold said once
	local function popupAt(recorded, decade)
		return has(view.popup({
			lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
			isOn = function(id) return id == "express_fare" or id == "era_and_region" or id == "aom_window" end,
			era = { region = "europe", recordedYear = recorded }, texts = texts, region = region, decade = decade, expressCoef = 0.8,
		}))
	end
	T.eq(popupAt(1930, 1930), true, "started in 1930: told")
	T.eq(popupAt(1925, 1930), true, "started mid-1920s: the 1930s are its first")
	T.eq(popupAt(1900, 1930), false, "started in 1900: told then, nothing new in 1930")
	T.truthy(table.concat(texts.decadeText("europe", 1980, { speeds = false, express = 1 }).impacts.systems.ja, "\n"):find("90 → 105km/h", 1, true))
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
	T.eq(on.expressCoef, model.DEFAULT_COEF)
	-- the save's first introduction (recorded in 1980, the 1980s): marked
	T.eq(on.expressFirst, true)
	-- the factor express_fare rated with, before the setting
	T.eq(sent({ era_and_region__notices = NOTIFICATION }, { th = { coef = 1 } }).expressCoef, 1)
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
	-- its rows under the fourth heading, after the speed bonus's three
	T.eq(speed.groups[4].title.ja, "特急料金（路線の運賃）")
	T.eq(speed.groups[4].rows[1].needs[1], "express_fare")
	local line, modes
	for _, r in ipairs(rows.rows) do
		if r.option then line = r end
		if r.cond.ja == "対象の路線" then modes = r end
	end
	T.truthy(line, "a rule row with the factor")
	T.eq(line.option[2], "coef")
	T.truthy(line.res.ja:find("{1}", 1, true) and line.res.en:find("{1}", 1, true))
	-- the lines rated: railways by default, the setting widens them (J-5)
	T.truthy(modes and modes.res.ja:find("初期設定は鉄道", 1, true))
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
	T.truthy(t.ja:find("停車込みの平均で " .. kmh .. " km/h", 1, true), t.ja)
	T.truthy(t.en:find(kmh .. " km/h", 1, true), t.en)
	-- no other speed in it
	for _, s in ipairs({ t.ja, t.en }) do
		for n in s:gmatch("(%d+) km/h") do T.eq(n, kmh, s) end
	end
	T.eq(tabs.BACKGROUNDS.TAB["E-B6"], "speed")
	local super
	for _, r in ipairs(tabs.rowsOf("express_fare").rows) do
		if r.res and r.res.ja:find("超特急", 1, true) then super = r end
	end
	T.truthy(super, "the super express row")
	for _, s in ipairs({ super.cond.ja, super.cond.en, super.res.ja, super.res.en }) do
		for n in s:gmatch("(%d+) km/h") do T.eq(n, kmh, s) end
	end
end)

------------------------------------------------------------------------
-- the tiers by era and the super express (D-20261121-01)
------------------------------------------------------------------------

T.test("rates: the limited express's fare by the era's car before the factor, the edges of the table", function()
	T.eq(model.limitedMult(64), 1.30); T.eq(model.limitedMult(65), 1.40)
	T.eq(model.limitedMult(84), 1.40); T.eq(model.limitedMult(85), 1.50)
	T.eq(model.limitedMult(99), 1.50); T.eq(model.limitedMult(100), 1.60); T.eq(model.limitedMult(105), 1.60)
	T.eq(model.limitedMult(nil), 1.30, "not a number: the first row's")
	T.eq(model.limitedMult(0 / 0), 1.30, "NaN")
	T.eq(model.limitedMult("x"), 1.30)
	-- the spec's table, by region and decade
	local want = {
		europe = { [1950] = 1.30, [1960] = 1.40, [1970] = 1.50, [1980] = 1.60 },
		north_america = { [1940] = 1.30, [1950] = 1.40, [1960] = 1.50, [1970] = 1.60 },
		japan = { [1960] = 1.30, [1970] = 1.40, [1980] = 1.50, [1990] = 1.60 },
	}
	for r, t in pairs(want) do
		for d, m in pairs(t) do T.eq(model.thresholds(d, r, 0.8).limitedMult, m, r .. " " .. d) end
	end
	-- the factor does not move it: every factor reaches +60%
	for _, c in ipairs({ 0.6, 0.8, 1.0 }) do
		T.eq(model.thresholds(2050, "japan", c).limitedMult, 1.60, "factor " .. c)
		T.eq(model.thresholds(1900, "europe", c).limitedMult, 1.30, "factor " .. c)
	end
	-- the rate the tier pays is the era's
	local th = model.thresholds(1970, "europe", 0.8)
	T.eq(select(2, model.tier(th.limited, th)), 1.50)
	-- a th saved before the rates went by era: from its car speed
	T.eq(model.limitedMultOf({ car = 90, limited = 72, express = 57.6 }), 1.50)
	T.eq(select(2, model.tier(80, { car = 90, limited = 72, express = 57.6 })), 1.50)
	T.eq(model.limitedMultOf(nil), 1.30)
	-- the table is the one place: a changed row changes the rate
	local old = model.LIMITED_RATES[4].mult
	model.LIMITED_RATES[4].mult = 1.70
	T.eq(model.thresholds(1980, "europe", 0.8).limitedMult, 1.70)
	model.LIMITED_RATES[4].mult = old
end)

T.test("super express: 150 km/h from 1981, railways only, the edge 149.9 / 150, a th of its own per line", function()
	-- D-20261123-17: 150 km/h (160 was a placeholder)
	T.eq(model.SUPER_KMH, 150); T.eq(model.SUPER_MULT, 2.00); T.eq(model.SUPER_YEAR, 1981)
	T.eq(model.thresholds(1980, "europe", 0.8).super, nil, "1980: not yet")
	local th = model.thresholds(1981, "europe", 0.8)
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
	T.eq((model.tier(200, model.forLine(model.thresholds(1980, "europe", 0.8), true))), "limited")
	-- odd input
	T.eq(model.forLine(nil, true), nil)
	T.eq(model.superOf(nil), nil); T.eq(model.superOf({ super = "x" }), nil); T.eq(model.superOf({ super = 0 }), nil)
	T.eq(model.superOpen(nil), false); T.eq(model.superOpen(1980), false); T.eq(model.superOpen(1981), true)
	-- lineMonth rates with the line's th
	T.eq(model.lineMonth(nil, 165, 1, rail).tier, "super")
	T.eq(model.lineMonth(nil, 165, 1, other).tier, "limited")
end)

T.test("bar: the old scale without the super tier; with it the right end at 200 km/h and three marks (proposal A)", function()
	local th80 = model.thresholds(1980, "europe", 0.8)
	local top, marks = model.barScale(model.forLine(th80, true))
	T.near(top, 112, 1e-9); T.eq(#marks, 2); T.near(marks[1], 0.6, 1e-9); T.near(marks[2], 0.75, 1e-9)
	local th81 = model.thresholds(1981, "europe", 0.8)
	top, marks = model.barScale(model.forLine(th81, true))
	T.eq(top, 200); T.eq(#marks, 3)
	T.near(marks[1], 67.2 / 200, 1e-9); T.near(marks[2], 84 / 200, 1e-9); T.near(marks[3], 150 / 200, 1e-9)
	-- not a railway: as before
	top, marks = model.barScale(model.forLine(th81, false))
	T.near(top, 112, 1e-9); T.eq(#marks, 2)
end)

T.test("super express: its threshold is above the limited express one in every region, decade and factor of the setting", function()
	local coefs = {}
	for _, v in ipairs(f.params[1].values) do coefs[#coefs + 1] = v.value end
	T.eq(#coefs, 5, "the setting's factors")
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		for _, c in ipairs(coefs) do
			for y = model.SUPER_YEAR, 2100 do
				local th = model.thresholds(y, r, c)
				T.eq(th.super, model.SUPER_KMH, r .. " " .. c .. " " .. y)
				T.truthy(th.super > th.limited and th.limited > th.express, r .. " " .. c .. " " .. y .. ": " .. th.limited)
			end
			-- before SUPER_YEAR: none, whatever the region and the factor
			T.eq(model.thresholds(model.SUPER_YEAR - 1, r, c).super, nil, r .. " " .. c)
			T.eq(model.thresholds(1900, r, c).super, nil, r .. " " .. c)
		end
	end
end)

T.test("bar: the third mark and the card follow SUPER_KMH (one source)", function()
	local keep = model.SUPER_KMH
	model.SUPER_KMH = 170
	-- put back even when a check fails, so the later tests see the real one
	local ok, err = pcall(function()
		local th = model.forLine(model.thresholds(1981, "europe", 0.8), true)
		local _, marks = model.barScale(th)
		T.near(marks[3], 170 / 200, 1e-9)
		local function tr(k) return f.strings[k].en end
		local function fillEn(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)] or "") end)) end
		local c = model.lineView({ th = th, eligible = true, superOk = true, rec = { v = 160, raw = 160 } }, tr, fillEn)
		T.eq(c.tier, "Limited express")
		T.eq(c.notes[1], fillEn(tr("line_to_super"), 10))
		T.truthy(c.bar.tooltip:find("super express 170 km/h", 1, true), c.bar.tooltip)
		T.truthy(c.bar.tooltip:find("is 170 km/h whatever", 1, true), c.bar.tooltip)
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
	trainLine(w, 7, 90)
	-- light rail only
	fastLine(w, 8, 90, nil, { modes = LIGHTRAIL_MODES })
	-- a train and a light rail vehicle on one line
	addLine(w, 9, { { 0, 0 }, { 10000, 0 } })
	addVehicle(w, 91, 9, 2, lapFor(20000, 90), { modes = TRAIN_MODES })
	addVehicle(w, 92, 9, 2, lapFor(20000, 90), { modes = { [TM.TRAM] = true } })
	-- a tram line: the setting's reason
	fastLine(w, 6, 90, nil, { carrier = 2 })
	update(T.worker("express_fare", w), w)
	local st = slice(w)
	T.eq(st.express["7"], 1.60, "a train (metro): rated")
	T.eq(st.other["8"], "lightrail"); T.eq(st.other["9"], "lightrail", "one vehicle is enough")
	T.eq(st.other["6"], true)
	T.eq(st.express["8"], nil); T.eq(st.express["9"], nil)
	T.eq(st.month_summary.v.lightrail, 2)
	-- the line window: grey notes, each its reason, no numbers
	local c8 = card(w, 8)
	T.eq(c8.state, "not_eligible"); T.eq(#c8.notes, 1)
	T.eq(c8.notes[1], f.strings.line_not_eligible_lightrail.en)
	T.eq(c8.bar, nil); T.eq(c8.speed, nil); T.eq(c8.estimate, nil)
	T.eq(card(w, 6).notes[1], f.strings.line_not_eligible.en)
	-- the decided Japanese
	T.eq(f.strings.line_not_eligible_lightrail.ja, "ライトレールが含まれる路線は特急料金の対象外です。")
	-- the vehicle window: no card for either vehicle of the mixed line
	T.eq(vcard(w, 91).fare, false)
	T.eq(vcard(w, 92).fare, false)
	T.eq(vcard(w, 81).fare, false)
	T.eq(vcard(w, 71).fare.state, "rated")
	-- an old save's mark (true): the setting's note
	st.other["8"] = true
	T.eq(card(w, 8).notes[1], f.strings.line_not_eligible.en)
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
	fastLine(w2, 7, 90, nil, { modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w2), w2)
	T.eq(slice(w2).express["7"], 1.60)
	T.eq(slice(w2).month_summary.v.modes_unread, 2)
	-- a 1 for a mode counts as having it; 0 as not
	local w3 = world()
	fastLine(w3, 7, 90, nil, { modes = { [TM.ELECTRIC_TRAIN] = 1, [TM.TRAM] = 0 } })
	fastLine(w3, 8, 90, nil, { modes = { [TM.ELECTRIC_TRAIN] = 1, [TM.TRAM_TRACK] = 1 } })
	update(T.worker("express_fare", w3), w3)
	T.eq(slice(w3).express["7"], 1.60)
	T.eq(slice(w3).other["8"], "lightrail")
end)

T.test("log and summary: the tiers' rates, the super tier and the light rail count after the old fields", function()
	local w = world()
	w.year = 1981
	trainLine(w, 7, 170)
	fastLine(w, 8, 90, nil, { modes = LIGHTRAIL_MODES })
	update(T.worker("express_fare", w), w)
	-- the old part as it was
	T.eq(w.logsWith("express_fare: month 10 (year 1981, europe): thresholds car 105 km/h x 0.8 = limited 84.0 / express 67.2 km/h | lines 2 (rated kind 1, measured 1: limited 0, express 0;"), 1, w.logs[#w.logs - 1])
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
	trainLine(w, 9, 70)
	fastLine(w, 5, 160, nil, { carrier = ROAD })
	w.modParams = { express_fare__modes = 2 }
	update(T.worker("express_fare", w), w)
	local c7 = card(w, 7)
	T.eq(c7.tier, "Super express")
	T.eq(c7.fare.label, "+100%"); T.eq(c7.fare.on, true)
	T.eq(#c7.bar.marks, 3); T.near(c7.bar.marks[3], 150 / 200, 1e-9)
	T.near(c7.bar.value, 170 / 200, 1e-3)
	T.eq(c7.notes[1], "20 km/h above the super express threshold")
	T.eq(c7.bar.tooltip:find("Thresholds: super express 150 km/h, limited express 84 km/h, express 67 km/h", 1, true), 1, c7.bar.tooltip)
	T.truthy(c7.bar.tooltip:find("The super express, from 1981, is 150 km/h whatever the era", 1, true), c7.bar.tooltip)
	-- a line without the super tier: the basis as before, no 150
	T.eq(card(w, 5).bar.tooltip:find("150", 1, true), nil)
	-- a limited express: how far to the super express, in place of "above"
	local c8 = card(w, 8)
	T.eq(c8.tier, "Limited express"); T.eq(c8.fare.label, "+60%")
	T.eq(#c8.notes, 1); T.eq(c8.notes[1], "10 km/h more for a super express")
	-- an express: as before, no super express figure
	local c9 = card(w, 9)
	T.eq(c9.notes[1], "14 km/h more for a limited express")
	-- not a railway: the old card
	local c5 = card(w, 5)
	T.eq(c5.tier, "Limited express"); T.eq(#c5.bar.marks, 2)
	T.eq(c5.notes[1], "76 km/h above the limited express threshold")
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
	T.eq(c.notes[1], "86 km/h above the limited express threshold")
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
	addVehicle(w, 91, 9, 2, lapFor(20000, 90))
	addVehicle(w, 92, 9, 2, lapFor(20000, 90), { modes = LIGHTRAIL_MODES })
	-- a map read off by one (a list from 1) shows neither: not a railway told apart
	fastLine(w, 8, 90, nil, { modes = { [TM.PERSON] = true } })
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
		for _, c in ipairs({ 0.6, 0.8, 1.0 }) do
			local l = model.eraLines(r, 1980, c)
			local last = l.ja[#l.ja]
			T.eq(last, "超特急 1981年から： 停車込みの平均速度が 150km/h以上の鉄道の路線は超特急、運賃 +100%。", r .. " " .. c)
			T.eq(l.en[#l.en], "From 1981 there is a super express tier: railway lines at 150km/h or more in average speed with stops (fares +100%).")
			T.eq(#l.ja, #l.en)
			-- the 1970s and the 1990s: not by itself
			for _, d in ipairs({ 1970, 1990, 2000 }) do
				for _, x in ipairs(model.eraLines(r, d, c).ja) do T.eq(x:find("超特急", 1, true), nil, r .. " " .. d) end
			end
			-- a game started later: its first introduction has it; one started before 1980 not
			T.truthy(table.concat(model.eraLines(r, 2000, c, true).ja, "\n"):find("超特急", 1, true), r .. " 2000 first")
			T.eq(table.concat(model.eraLines(r, 1970, c, true).ja, "\n"):find("超特急", 1, true), nil, r .. " 1970 first")
		end
	end
	-- Japan 1980 at 0.8: the threshold and the fare change too (72, +50%): both lines, threshold first
	local jp = model.eraLines("japan", 1980, 0.8).ja
	T.eq(#jp, 2); T.truthy(jp[1]:find("58 → 72km/h", 1, true), jp[1]); T.truthy(jp[1]:find("+40% → +50%", 1, true), jp[1])
	-- the numbers come from the constants
	local keep = model.SUPER_KMH
	model.SUPER_KMH = 170
	T.truthy(model.eraLines("europe", 1980, 0.8).ja[2]:find("170km/h", 1, true))
	model.SUPER_KMH = keep
end)

T.test("light rail: modes read off by one (a list from 1) never take a railway off; electric ones come out unreadable", function()
	local function shifted(m) local o = {} for k, v in pairs(m) do o[k + 1] = v end return o end
	local w = world()
	-- an electric train and electric light rail, shifted: none of the train
	-- or tram modes reads as had
	fastLine(w, 7, 90, nil, { modes = shifted(TRAIN_MODES) })
	fastLine(w, 8, 90, nil, { modes = shifted(LIGHTRAIL_MODES) })
	-- a diesel train shifted reads ELECTRIC_TRAIN: still a railway
	fastLine(w, 9, 90, nil, { modes = shifted({ [TM.PERSON] = true, [TM.TRAIN] = true }) })
	update(T.worker("express_fare", w), w)
	T.eq(slice(w).express["7"], 1.60); T.eq(slice(w).express["8"], 1.60); T.eq(slice(w).express["9"], 1.60)
	T.eq(slice(w).other["7"], nil); T.eq(slice(w).other["9"], nil)
	T.eq(slice(w).month_summary.v.modes_unread, 4, "the electric ones, counted")
end)

T.test("lineView alone with the super tier (1981, Europe): the notes, tier, fare, estimate, marks and tooltip; superOk false as before", function()
	local function tr(k) return f.strings[k].en end
	local function fillEn(s, ...) local a = { ... } return (s:gsub("{(%d)}", function(i) return tostring(a[tonumber(i)] or "") end)) end
	local th = model.thresholds(1981, "europe", 0.8)
	local function view(v, superOk, est)
		return model.lineView({ th = th, eligible = true, superOk = superOk, rec = { v = v, raw = v }, est = est and { kmh = est, source = "laps", used = 2 } or nil }, tr, fillEn)
	end
	-- (1) a limited express at 120: how far to the super express
	local c = view(120, true)
	T.eq(c.tier, "Limited express")
	T.eq(c.notes[1], fillEn(tr("line_to_super"), 30)); T.eq(#c.notes, 1)
	-- (2) 165: super express, +100%
	c = view(165, true)
	T.eq(c.tier, tr("line_tier_super")); T.eq(c.fare.label, "+100%"); T.eq(c.fare.on, true)
	T.eq(c.notes[1], fillEn(tr("line_above_super"), 15))
	-- (3) right at 150
	T.eq(view(150, true).notes[1], tr("line_at_super"))
	-- (4) the estimate at 170
	c = view(120, true, 170)
	T.eq(c.estimate.tier, tr("line_est_super"))
	T.near(c.bar.est, 170 / 200, 1e-9)
	-- (5) three marks, the tooltip starting with the super thresholds
	T.eq(#c.bar.marks, 3)
	local head = fillEn(tr("line_threshold_super"), 150, 84, 67)
	T.eq(c.bar.tooltip:sub(1, #head), head)
	-- (6) not a railway (a plane): the limited express's card as before
	c = view(120, false, 170)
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
	-- D1: one TGV at 165 km/h; C: one train at 120 km/h, never re-equipped
	trainLine(w, 35, 165, { vehicles = 1 })
	trainLine(w, 36, 120, { vehicles = 1 })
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
		local lapC = lapFor(20000, 120)
		w.components[361].TRANSPORT_VEHICLE.lineStopDepartures = T.mock.userdata({ w.gameTime - 1000, w.gameTime - 1000 - lapC / 2 })
	end
	-- kept STALE_MONTHS, then gone: not measured, the estimate from the interval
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
	T.eq(gone.estimate.note, "No vehicle has run a full lap yet, so this estimate comes from the line's interval. The first rating comes at the start of next month.")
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
	T.eq(c36.speed, "120 km/h")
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
