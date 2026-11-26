local T = ...

local f = T.feature("passenger_speed_xp")
local model = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

-- every worker starts its one-in-N count at 0 in these tests, so the first
-- arrival of a key is the sampled one (the random offset has its own test)
local randomOffset = model.offset
model.offset = function() return 0 end
-- one game month in ms: long enough for trips of minutes inside a month
local MONTH = 1e9
local EVENT = "OnToArriveAtDestination"
local CONFIG = "::/game_mechanics/towns/town_growth_config.res"

-- the feature as a new worker's Lua state loads it: its module locals
-- (buffer, caches) start empty
local function worker(w)
	return T.worker({ "passenger_speed_xp", "dev_tests" }, w)
end

-- TUNING changed for one test only
local function withTuning(changes, fn)
	local old = {}
	for k, v in pairs(changes) do old[k], model.TUNING[k] = model.TUNING[k], v end
	local ok, err = pcall(fn)
	for k, v in pairs(old) do model.TUNING[k] = v end
	if not ok then error(err, 0) end
end

-- Towns 1, 2 (neighbour of 1), 3 (far); buildings 101/102 in town 1, 201 in
-- town 2, 301 in town 3, 401 an industry. 202 in town 2 is 4800 m from 102:
-- 202 -> 102 (tier 1) rates as 101 -> 102 did when trips within a town
-- were rated (2000 m vs 13.89/3 m/s, 4800 m vs 22.22/2 m/s). Year 1965; the game script
-- tests below rate against a flat table (in town 13.89/3 m/s, out of town
-- 22.22/2 m/s, see flatTable).
local function world()
	local w = T.mock.world()
	w.year = 1965
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	w.neighbours(1, 2)
	for _, t in ipairs({ 1, 2, 3 }) do w.add(t, "TOWN", { developmentActive = true }) end
	local function building(e, town, x)
		w.add(e, "TOWN_BUILDING", { town = town })
		w.add(e, "BOUNDING_VOLUME", { bbox = { min = { x = x - 5, y = -5 }, max = { x = x + 5, y = 5 } } })
	end
	building(101, 1, 0)
	building(102, 1, 2000)
	building(201, 2, 10000)
	building(202, 2, 6800)
	building(301, 3, 50000)
	w.add(401, "BOUNDING_VOLUME", { bbox = { min = { x = -5, y = -5 }, max = { x = 5, y = 5 } } })
	w.gameTime = 10 * MONTH + MONTH / 2
	w.rep = w.genericRep({ { CONFIG, { expPerPersonArriveAtTown = 5 } } })
	w.nextPerson = 1000
	return w
end

-- A resident arriving now at `to` from `from` by public transport: left the
-- building tripSecs ago, rode `rides` vehicles. opts.mode, opts.noLog,
-- opts.noDeparture (log starts mid-trip), opts.home (coming home: the
-- origin is the work slot).
local function person(w, from, to, tripSecs, rides, opts)
	opts = opts or {}
	w.nextPerson = w.nextPerson + 1
	local p = w.nextPerson
	local now = w.gameTime
	local dep = now - tripSecs * 1000
	local dests = opts.home and { to, from, -1 } or { from, to, -1 }
	w.add(p, "SIM_PERSON", { targetOrAtEntity = to, lastMoveMode = opts.mode or 2,
		destinations = T.mock.userdata(dests), lastNonResType = opts.home and 1 or 0 })
	if not opts.noLog then
		local buildingLog = { times = T.mock.userdata(opts.noDeparture and {} or { dep - 5000000, dep }), values = T.mock.userdata({ 50, 50 }) }
		local walk = { times = T.mock.userdata({ dep + 60000, now }), values = T.mock.userdata({ 50, 50 }) }
		local ref = {}
		for i = 1, rides do
			local t = dep + 60000 + i * (tripSecs * 1000 - 120000) / (rides + 1)
			ref[9000 + i] = { happiness_vehicle = { times = T.mock.userdata({ t }), values = T.mock.userdata({ 50 }) } }
		end
		w.add(p, "LOG_BOOK", { name2log = { happiness_residential = buildingLog, happiness_walk = walk }, refEntity2name2log = ref })
	end
	return p
end

local function arrive(gs, w, list)
	return gs.handleEvent(nil, w.state, "", "SimPersonSystem", EVENT, { entities = T.mock.userdata(list) })
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.passenger_speed_xp
end

-- the experience commands sent, by town
local function sentXp(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.name == "_debugAddExperience" then out[c.p.entity] = (out[c.p.entity] or 0) + c.p.amount end
	end
	return out
end

local function nextMonth(w, gs)
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
end

------------------------------------------------------------------------
-- model
------------------------------------------------------------------------

T.test("options: on by default", function()
	T.eq(T.options({ f }, {}).passenger_speed_xp.enabled, true)
	T.eq(T.options({ f }, { passenger_speed_xp = 1 }).passenger_speed_xp.enabled, false)
end)

-- base's town cars (build 40444, base/content/vehicle/car/*.mdl:
-- metadata.availability, metadata.car.spawnWeight, landVehicle.topSpeed)
local BASE_CARS = {
	{ "coach_01", 1900, 1920, 4.72222, 1 }, { "coach_02", 1900, 1920, 4.72222, 1 }, { "coach_03", 1900, 1920, 4.72222, 1 },
	{ "coach_04", 1905, 1925, 5.55556, 1 }, { "coach_05", 1905, 1925, 5.55556, 1 }, { "coach_06", 1905, 1925, 5.55556, 1 },
	{ "benz_car", 1908, 1928, 6.94444, 1 }, { "model_t", 1915, 1940, 8.33333, 1 }, { "austin7", 1925, 1945, 9.72222, 1 },
	{ "duesenberg", 1930, 1960, 13.8889, 0.4 }, { "v8", 1934, 1964, 13.8889, 1 }, { "avant", 1947, 1977, 16.6667, 1 },
	{ "juvaquatra", 1947, 1977, 16.6667, 1 }, { "tatra_t600", 1948, 1978, 16.6667, 1 }, { "2cv", 1952, 1982, 19.4444, 1 },
	{ "pickup", 1955, 1985, 19.4444, 1 }, { "t1_samba", 1960, 1990, 22.2222, 1 }, { "fiat500", 1963, 1993, 22.2222, 1 },
	{ "beetle", 1966, 1996, 22.2222, 1 }, { "mustang", 1968, 1998, 26.3889, 0.4 }, { "c3", 1969, 1999, 26.3889, 0.2 },
	{ "trabant_601", 1975, 2005, 23.6111, 1 }, { "datsun_240z", 1978, 2008, 25, 1 }, { "slc_c107", 1984, 2014, 27.7778, 0.8 },
	{ "caprice", 1986, 2016, 27.7778, 1 }, { "civic", 1988, 2018, 27.7778, 1 }, { "golf2", 1991, 2021, 30.5556, 1 },
	{ "hilux", 1995, 2025, 30.5556, 1 }, { "v70", 1999, 2029, 30.5556, 1 }, { "skyline", 2002, 0, 33.3333, 0.4 },
	{ "yaris", 2003, 2033, 33.3333, 1 }, { "grand_cherokee", 2004, 2034, 33.3333, 1 }, { "488gtb", 2005, 0, 33.3333, 0.2 },
	{ "e_class", 2010, 0, 33.3333, 1 }, { "duesenberg_oldtimer", 2010, 0, 33.3333, 0.01 }, { "508_sw", 2011, 2041, 33.3333, 1 },
	{ "grand_voyager", 2011, 2041, 33.3333, 1 }, { "911_carrera", 2013, 0, 33.3333, 0.3 }, { "octavia", 2013, 2043, 33.3333, 1 },
	{ "delorean", 2015, 0, 33.3333, 0.0001 }, { "polo", 2018, 0, 33.3333, 1 }, { "model3", 2019, 0, 33.3333, 1 },
	{ "bronco", 2022, 0, 33.3333, 0.7 }, { "fiesta", 2022, 0, 33.3333, 1 }, { "corolla", 2023, 0, 33.3333, 1 },
	{ "sealion", 2024, 0, 33.3333, 1 },
}
local function carList(extra)
	local out = {}
	for _, c in ipairs(BASE_CARS) do out[#out + 1] = { name = c[1], yearFrom = c[2], yearTo = c[3], topSpeed = c[4], spawnWeight = c[5] } end
	for _, c in ipairs(extra or {}) do out[#out + 1] = c end
	return out
end
local KMH = 1 / 3.6

-- year -> km/h of a car row list (to compare tables in one line)
local function rowsText(rows)
	local t = {}
	for _, r in ipairs(rows) do t[#t + 1] = string.format("%d %.0f", r.year, r.speed * 3.6) end
	return table.concat(t, ", ")
end

T.test("cars: base's town cars give the fastest car by year, rare collector cars left out", function()
	local rows = model.carRows(carList())
	T.eq(rowsText(rows), "1900 17, 1905 20, 1908 25, 1915 30, 1925 35, 1930 50, 1947 60, 1952 70, 1960 80, 1968 95, 1984 100, 1991 110, 2002 120")
	-- the car that set the speed; an earlier car first among equals
	T.eq(rows[1].name, "coach_01")
	T.eq(rows[6].name, "duesenberg")
	T.eq(rows[13].name, "skyline")
	T.near(model.carSpeed(1935, rows), 13.8889, 1e-9)
	T.eq(select(2, model.carSpeed(1935, rows)).name, "duesenberg")
	-- before the first car: the first row; far in the future: the last
	T.near(model.carSpeed(1850, rows), 4.72222, 1e-9)
	T.near(model.carSpeed(2100, rows), 33.3333, 1e-9)
end)

T.test("cars: nil, empty and odd entries; years without any car keep the speed before", function()
	T.eq(model.carRows(nil), nil)
	T.eq(model.carRows({}), nil)
	T.eq(model.carRows("x"), nil)
	-- no top speed, zero, inf, a rare car, a car that ends before it starts
	T.eq(model.carRows({ { name = "a", yearFrom = 1900 }, { name = "b", yearFrom = 1900, topSpeed = 0 },
		{ name = "c", yearFrom = 1900, topSpeed = math.huge }, { name = "d", yearFrom = 1900, topSpeed = 10, spawnWeight = 0.05 },
		{ name = "e", yearFrom = 1950, yearTo = 1940, topSpeed = 10 }, "junk" }), nil)
	-- a gap 1920-1930 with no car: 10 m/s holds, then 5 m/s (slower) starts
	local rows = model.carRows({ { name = "a", yearFrom = 1900, yearTo = 1920, topSpeed = 10 }, { name = "b", yearFrom = 1930, topSpeed = 5 } })
	T.eq(#rows, 2)
	T.near(model.carSpeed(1925, rows), 10, 1e-9)
	T.near(model.carSpeed(1935, rows), 5, 1e-9)
	-- no spawnWeight (a model without that field): counted
	T.eq(#model.carRows({ { name = "a", yearFrom = 1900, topSpeed = 10 } }), 1)
end)

T.test("cars: a MOD car joins the table (faster from its year, and only while it is sold)", function()
	local rows = model.carRows(carList({ { name = "mod_racer", yearFrom = 1920, yearTo = 1935, topSpeed = 80 * KMH, spawnWeight = 1 } }))
	T.eq(rowsText(rows), "1900 17, 1905 20, 1908 25, 1915 30, 1920 80, 1935 50, 1947 60, 1952 70, 1960 80, 1968 95, 1984 100, 1991 110, 2002 120")
	T.eq(rows[5].name, "mod_racer")
end)

T.test("cars: useCars makes calls with a year only use the read cars (the window's car column)", function()
	local rows = model.carRows(carList())
	T.eq(model.useCars(rows), true)
	T.near(model.carSpeed(1950), 60 * KMH, 1e-3)
	T.eq(model.carSpeedTable()[1].fallback, false)
	T.eq(#model.carSpeedTable(), 13)
	-- the state's copy (plain tables) works the same
	T.eq(model.useCars({ { year = 1900, speed = 10, name = "a" } }), true)
	T.near(model.carSpeed(1990), 10, 1e-9)
	-- nil / empty / junk: back to the fallback
	T.eq(model.useCars(nil), false)
	T.eq(model.current, nil)
	T.eq(model.useCars({ 5 }), false)
	T.near(model.carSpeed(1990), 100 * KMH, 1e-9)
	T.eq(rowsText(model.carSpeedTable()), "1900 17, 1915 30, 1930 50, 1960 87, 1980 100, 2000 120")
	T.eq(model.carSpeedTable()[1].fallback, true)
	T.eq(model.carSpeedTable()[1].name, nil)
end)

-- the table's three regions as era_and_region names them
local REGIONS = { "north_america", "europe", "japan" }
local function kmhOf(year, class, r) return model.expected(year, class, r) * 3.6 end

T.test("expected speed: the table's value of the year's decade, region and class", function()
	T.eq(model.decadeOf(1987), 1980)
	T.eq(model.decadeOf(1980), 1980)
	T.eq(model.decadeOf(1989.99), 1980)
	local e = model.expectedFor(1987, "europe")
	T.eq(e.decade, 1980); T.eq(e.region, "europe"); T.eq(e.year, 1987)
	T.near(e.townKmh, 4.2, 1e-9); T.near(e.intercityKmh, 15.0, 1e-9)
	T.near(e.town, 4.2 / 3.6, 1e-12); T.near(e.intercity, 15.0 / 3.6, 1e-12)
	T.near(kmhOf(1955, "i", "north_america"), 4.2, 1e-9)
	T.near(kmhOf(1955, "o", "north_america"), 9.9, 1e-9)
	T.near(kmhOf(1955, "o", "japan"), 6.4, 1e-9)
	T.near(kmhOf(1934, "i", "europe"), 2.5, 1e-9)
	-- "o" and anything but "i" are between towns, as the arrival classes
	T.near(model.expected(1934, "o", "europe"), model.expectedFor(1934, "europe").intercity, 1e-12)
	T.eq(model.classOf(0), "i")
	T.eq(model.classOf(1), "o")
	T.eq(model.classOf(2), "o")
	T.eq(model.classOf(-1), nil)
end)

T.test("expected speed: changes only at decade boundaries (every year 1900-2060)", function()
	for _, r in ipairs(REGIONS) do
		for _, c in ipairs({ "i", "o" }) do
			local last = model.expected(1900, c, r)
			for y = 1901, 2060 do
				local v = model.expected(y, c, r)
				if math.abs(v - last) > 1e-12 then T.eq(y % 10, 0, r .. " " .. c .. " changes in " .. y) end
				last = v
			end
		end
	end
end)

T.test("expected speed: never falls with the years, in each region and class", function()
	for _, r in ipairs(REGIONS) do
		for _, c in ipairs({ "i", "o" }) do
			for y = 1901, 2060 do
				T.truthy(model.expected(y, c, r) >= model.expected(y - 1, c, r) - 1e-12, r .. " " .. c .. " falls in " .. y)
			end
		end
	end
end)

T.test("expected speed: every region ends on the same values from 2050 on", function()
	for _, y in ipairs({ 2050, 2055, 2060, 2100 }) do
		for _, c in ipairs({ "i", "o" }) do
			local eu = model.expected(y, c, "europe")
			T.near(model.expected(y, c, "north_america"), eu, 1e-12, y .. c .. " north_america")
			T.near(model.expected(y, c, "japan"), eu, 1e-12, y .. c .. " japan")
		end
	end
end)

-- first decade from which a region and class stay at their 2050 value
local function flatFrom(r, c)
	local top, from = model.expected(2050, c, r), 2050
	for d = 2040, 1900, -10 do
		if math.abs(model.expected(d, c, r) - top) > 1e-12 then break end
		from = d
	end
	return from
end

T.test("expected speed: levels off (motorways commonplace between towns, the town-road ceiling in town)", function()
	T.eq(flatFrom("north_america", "o"), 1970)
	T.eq(flatFrom("europe", "o"), 1980)
	T.eq(flatFrom("japan", "o"), 1990)
	T.eq(flatFrom("north_america", "i"), 1950)
	T.eq(flatFrom("europe", "i"), 1960)
	T.eq(flatFrom("japan", "i"), 1970)
	-- and still rising the decade before
	for _, x in ipairs({ { "north_america", "o", 1960 }, { "europe", "o", 1970 }, { "japan", "o", 1980 } }) do
		T.truthy(model.expected(x[3], x[2], x[1]) < model.expected(x[3] + 10, x[2], x[1]), x[1] .. " " .. x[3])
	end
end)

T.test("expected speed: the regions reach the ceiling in the order North America, Europe, Japan", function()
	for _, c in ipairs({ "i", "o" }) do
		T.truthy(flatFrom("north_america", c) <= flatFrom("europe", c), c .. " north_america <= europe")
		T.truthy(flatFrom("europe", c) <= flatFrom("japan", c), c .. " europe <= japan")
	end
end)

T.test("expected speed: before 1900 the 1900 values, after 2050 the 2050 values, no year 1900", function()
	for _, r in ipairs(REGIONS) do
		for _, c in ipairs({ "i", "o" }) do
			T.eq(model.expected(1850, c, r), model.expected(1900, c, r))
			T.eq(model.expected(0, c, r), model.expected(1900, c, r))
			T.eq(model.expected(-5, c, r), model.expected(1900, c, r))
			T.eq(model.expected(2051, c, r), model.expected(2050, c, r))
			T.eq(model.expected(3000, c, r), model.expected(2050, c, r))
			T.eq(model.expected(nil, c, r), model.expected(1900, c, r))
			T.eq(model.expected("x", c, r), model.expected(1900, c, r))
			T.eq(model.expected(0 / 0, c, r), model.expected(1900, c, r))
		end
	end
	T.eq(model.expectedFor(nil, "japan").decade, 1900)
	T.eq(model.expectedFor(2077, "japan").decade, 2050)
end)

T.test("expected speed: an unknown or missing region is Europe; useRegion sets the region of calls without one", function()
	T.eq(model.region, nil)
	for _, r in ipairs({ "mars", "", 5, {}, false }) do
		T.eq(model.expectedFor(1965, r).region, "europe", tostring(r))
		T.eq(model.expected(1965, "o", r), model.expected(1965, "o", "europe"), tostring(r))
	end
	T.eq(model.expectedFor(1965).region, "europe")
	-- era_and_region's names and the table's own keys both work
	T.eq(model.regionKey("north_america"), "northAmerica")
	T.eq(model.regionKey("northAmerica"), "northAmerica")
	T.eq(model.regionKey("japan"), "japan")
	T.eq(model.regionKey(nil), "europe")
	-- every era_and_region region has a row in the table
	local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
	for _, r in ipairs(region.REGIONS) do
		T.truthy(model.REGION_KEYS[r] and model.TABLE[model.REGION_KEYS[r]], r .. " in the table")
	end
	T.eq(model.regionKey(region.DEFAULT), model.DEFAULT_REGION)
	-- useRegion: calls with a year only follow it, an explicit region wins
	T.eq(model.useRegion("japan"), "japan")
	T.eq(model.expected(1965, "o"), model.expected(1965, "o", "japan"))
	T.eq(model.expected(1965, "o", "north_america"), model.expected(1965, "o", "north_america"))
	T.eq(model.useRegion("mars"), "europe")
	T.eq(model.useRegion(nil), "europe")
	T.eq(model.region, nil)
	T.eq(model.expected(1965, "o"), model.expected(1965, "o", "europe"))
	-- old callers passed car rows / road tables in the region's place
	T.eq(model.expected(1965, "o", { { year = 1900 } }), model.expected(1965, "o", "europe"))
	T.eq(model.expectedFor(1965, model.carRows(carList())).region, "europe")
end)

T.test("expected speed: the window's table, one row per decade 1900-2030 for a region", function()
	local t = model.expectedTable("japan")
	T.eq(#t, 14)
	T.eq(t[1].decade, 1900); T.eq(t[14].decade, 2030); T.eq(t[1].year, 1900)
	local parts = {}
	for _, e in ipairs(t) do parts[#parts + 1] = string.format("%d %.1f/%.1f", e.decade, e.townKmh, e.intercityKmh) end
	T.eq(table.concat(parts, ", "), "1900 1.4/2.4, 1910 1.5/2.6, 1920 1.7/2.9, 1930 2.1/3.6, 1940 2.5/4.3, 1950 3.3/6.4, 1960 3.8/7.9, "
		.. "1970 4.2/10.4, 1980 4.2/12.8, 1990 4.2/15.0, 2000 4.2/15.0, 2010 4.2/15.0, 2020 4.2/15.0, 2030 4.2/15.0")
	-- the 2040s and 2050s stay in the rating (a game past 2035): the 2030s values
	T.eq(model.expectedFor(2045, "japan").intercityKmh, 15.0); T.eq(model.expectedFor(2071, "japan").townKmh, 4.2)
	for _, e in ipairs(t) do T.eq(e.region, "japan") end
	-- no region: as expectedFor (useRegion's, else Europe)
	T.eq(model.expectedTable()[1].region, "europe")
	model.useRegion("north_america")
	T.eq(model.expectedTable()[5].region, "northAmerica")
	model.useRegion(nil)
end)

T.test("expected speed: the same whether car data was read or not (cars do not set it)", function()
	local function all()
		local t = {}
		for _, r in ipairs(REGIONS) do
			for y = 1890, 2060, 5 do t[#t + 1] = string.format("%.9f/%.9f", model.expected(y, "i", r), model.expected(y, "o", r)) end
		end
		return table.concat(t, " ")
	end
	model.useCars(nil)
	local fallback = all()
	model.useCars(model.carRows(carList({ { name = "rocket", yearFrom = 1900, topSpeed = 500 * KMH } })))
	T.eq(all(), fallback)
	model.useCars({ { year = 1900, speed = 1 } })
	T.eq(all(), fallback)
	model.useCars(nil)
	-- the old road table and factors are gone (aom_window lists the table)
	T.eq(model.ROAD_SPEEDS, nil)
	T.eq(model.TUNING.factorTown, nil); T.eq(model.TUNING.factorIntercity, nil)
end)

-- the source table the mod's copy was made from (outside the mod: the game
-- cannot read it, and it is not in the repository). AOM_SPEED_TABLE_DRAFT
-- names it; without it, or with no file there, the comparison is skipped
-- (one line says so), so a checkout elsewhere does not fail on it
local DRAFT = os.getenv("AOM_SPEED_TABLE_DRAFT")
if DRAFT == "" then DRAFT = nil end

T.test("expected speed: the mod's table matches the draft in AOM_SPEED_TABLE_DRAFT", function()
	local f = DRAFT and io.open(DRAFT, "r")
	if not f then
		print("SKIP expected speed draft comparison: " .. (DRAFT and ("no file at " .. DRAFT) or "AOM_SPEED_TABLE_DRAFT not set"))
		T.truthy(type(model.TABLE.europe) == "table", "the mod's table is there (draft not compared)")
		return
	end
	f:close()
	local fn, err = loadfile(DRAFT, "t", {})
	-- there but unreadable is a broken draft, not a missing one
	T.truthy(fn, "draft not loadable: " .. tostring(err))
	local draft = fn()
	local n = 0
	for _, key in ipairs({ "northAmerica", "europe", "japan" }) do
		for d = 1900, 2050, 10 do
			local a, b = draft[key][d], model.TABLE[key][d]
			T.truthy(b, key .. " " .. d .. " in the mod's table")
			T.eq(b.town, a.town, key .. " " .. d .. " town")
			T.eq(b.intercity, a.intercity, key .. " " .. d .. " intercity")
			n = n + 1
		end
	end
	-- nothing extra on either side
	for _, t in ipairs({ draft, model.TABLE }) do
		local regions = 0
		for _, rows in pairs(t) do
			regions = regions + 1
			local c = 0
			for _ in pairs(rows) do c = c + 1 end
			T.eq(c, 16)
		end
		T.eq(regions, 3)
	end
	T.eq(n, 48)
end)

T.test("expected speed: the surveyed level (aom_survey) against the table", function()
	local full = model.TUNING.fullWeightSamples
	-- 3.9 km/h in town, 10.2 km/h between towns (European 1934-1980 saves):
	-- in 1934 both are over the table (2.5 / 4.3), a bonus
	for _, c in ipairs({ "i", "o" }) do
		local r = ((c == "i" and 3.9 or 10.2) / 3.6) / model.expected(1934, c, "europe")
		T.truthy(model.multiplier(r, full) > 1, "1934 " .. c .. " ratio " .. r)
	end
	-- from 1980 (4.2 / 15.0) the same speeds stay under 1
	for _, c in ipairs({ "i", "o" }) do
		local r = ((c == "i" and 3.9 or 10.2) / 3.6) / model.expected(1980, c, "europe")
		T.truthy(r < 1, "1980 " .. c .. " ratio " .. r)
		T.eq(model.multiplier(r, full), 1)
	end
end)

T.test("trip: from the last departure, rides counted after it", function()
	local B, W, V = "happiness_residential", "happiness_walk", "happiness_vehicle"
	-- an earlier trip (ride at 1000) before the building record at 5000
	local recs = { { t = 1000, n = V }, { t = 2000, n = W }, { t = 5000, n = B }, { t = 6000, n = W },
		{ t = 8000, n = V }, { t = 9000, n = V }, { t = 10000, n = W } }
	local secs, rides, lower = model.trip(recs, 10000)
	T.eq(secs, 5)
	T.eq(rides, 2)
	T.eq(lower, false)
	-- no departure in the log: at least since the oldest record
	secs, rides, lower = model.trip({ { t = 1000, n = V }, { t = 3000, n = W } }, 4000)
	T.eq(secs, 3)
	T.eq(rides, 1)
	T.eq(lower, true)
	T.eq(select(2, model.trip({ { t = 1, n = W }, { t = 2, n = B } }, 3)), "atBuilding")
	T.eq(select(2, model.trip({}, 3)), "empty")
	T.eq(select(2, model.trip(nil, 3)), "empty")
end)

T.test("ratio: change penalty, cap, bad input", function()
	-- 1000 m in 100 s against 5 m/s: 2
	T.near(model.ratio(1000, 100, 1, 5), 2, 1e-9)
	-- 2 rides = 1 change = +300 s: 1000 / 400 / 5
	T.near(model.ratio(1000, 100, 2, 5), 0.5, 1e-9)
	T.near(model.ratio(1000, 100, 3, 5), 1000 / 700 / 5, 1e-9)
	-- no ride counted (walked to a stop and the log lost it): no penalty
	T.near(model.ratio(1000, 100, 0, 5), 2, 1e-9)
	T.eq(model.ratio(100000, 1, 1, 1), model.TUNING.ratioCap)
	T.eq(model.ratio(nil, 100, 1, 5), nil)
	T.eq(model.ratio(0, 100, 1, 5), nil)
	T.eq(model.ratio(1000, 0, 1, 5), nil)
	T.eq(model.ratio(1000, 100, 1, 0), nil)
end)

T.test("multiplier: x1 at ratio <= 1, x1.5 at the top, weaker with few samples", function()
	local full = model.TUNING.fullWeightSamples
	T.eq(model.multiplier(0.5, full), 1)
	T.eq(model.multiplier(1, full), 1)
	T.near(model.multiplier(1.5, full), 1.25, 1e-9)
	T.eq(model.multiplier(2, full), 1.5)
	T.eq(model.multiplier(10, full * 3), 1.5)
	-- a quarter of the samples: a quarter of the effect
	T.near(model.multiplier(2, full / 4), 1.125, 1e-9)
	T.eq(model.multiplier(nil, 10), 1)
	T.eq(model.multiplier(2, 0), 1)
end)

T.test("bonus: count x base exp x 2^tier x factor x (m - 1)", function()
	-- tier 0: 10 x 5 x 1 x 0.2; tier 1: 2 x 5 x 2 x 0.4; tier 2: 1 x 5 x 4 x 0.4
	T.near(model.bonus({ 10, 2, 1 }, 5, 1, 1.2, 1.4), 10 + 8 + 8, 1e-9)
	T.near(model.bonus({ 10, 0, 0 }, 5, 1.5, 1.2, 1), 15, 1e-9)
	T.eq(model.bonus({ 10, 2, 1 }, 5, 1, 1, 1), 0)
	T.eq(model.bonus(nil, 5, 1, 1.5, 1.5), 0)
	T.eq(model.bonus({}, 5, 1, 1.5, 1.5), 0)
end)

T.test("baseXp: what base gives for the same arrivals (count x exp x 2^tier x factor)", function()
	T.near(model.baseXp({ 7, 5, 4 }, 5, 0.2), 7 + 10 + 16, 1e-9)
	T.eq(model.baseXp(nil, 5, 1), 0)
	T.eq(model.baseXp({}, 5, 1), 0)
	-- the bonus is (m - 1) of it when both classes share one multiplier
	T.near(model.bonus({ 7, 5, 4 }, 5, 0.2, 1.2, 1.2), 0.2 * model.baseXp({ 7, 5, 4 }, 5, 0.2), 1e-9)
end)

T.test("sampling: one in N from last month's count, capped per worker", function()
	local k = model.TUNING.samplesPerMonth
	T.eq(model.step(10 * k), 10)
	T.eq(model.step(1), 1)
	T.eq(model.step(0), nil)
	T.eq(model.step(nil), nil)
	local n = 0
	for seen = 1, 40 do if model.sampled(seen, 10, 0) then n = n + 1 end end
	T.eq(n, 4)
	-- unknown step: the default
	T.truthy(model.sampled(1, nil, 0))
	T.eq(model.sampled(2, nil, 0), model.TUNING.defaultStep == 1)
	T.eq(model.sampled(1, 1, model.TUNING.maxSamplesPerWorker), false)
end)

T.test("history: the last 12 months only", function()
	local h
	for m = 1, 15 do h = model.push(h, 1, m) end
	T.eq(#h, 12)
	local mean, n = model.mean(h)
	T.eq(n, 12)
	-- months 4..15
	T.near(mean, (4 + 15) / 2, 1e-9)
	T.eq(model.mean(nil), nil)
	T.eq(select(2, model.mean({})), 0)
end)

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

-- The scenarios below were built (trip lengths, times, caps, slow towns)
-- around the first expected speeds of 1965 (in town 13.89 / 3 m/s, out of
-- town 22.22 / 2); they test the wiring, not the values, so they keep them
-- as a flat table (every region and decade). The real table is checked
-- above; tests of the region swap the real one back in (realTable).
local realTable = model.TABLE
local function flatTable(townMs, outMs)
	local t = {}
	for _, key in ipairs({ "northAmerica", "europe", "japan" }) do
		t[key] = {}
		for d = model.FIRST_DECADE, model.LAST_DECADE, 10 do t[key][d] = { town = townMs * 3.6, intercity = outMs * 3.6 } end
	end
	return t
end
model.TABLE = flatTable(13.89 / 3, 22.22 / 2)
local function withTable(t, fn)
	local old = model.TABLE
	model.TABLE = t
	local ok, err = pcall(fn)
	model.TABLE = old
	model.useRegion(nil)
	if not ok then error(err, 0) end
end

T.test("representative: fast transit town gets x1.5 experience next month", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- from the neighbour, 4800 m in 200 s on one bus: 24 m/s vs 11.11
		-- expected -> ratio 2.16
		local list = {}
		for i = 1, 4 do list[i] = person(w, 202, 102, 200, 1) end
		arrive(gs, w, list)
		local s = slice(w)
		T.eq(s.cur.counts["1"][2], 4)
		T.eq(s.cur.samples["1"].o[1], 1)
		T.near(s.cur.samples["1"].o[2], 4800 / 200 / (22.22 / 2), 1e-6)
		nextMonth(w, gs)
		-- 4 arrivals x 5 x 2 (tier 1) x (1.5 - 1)
		T.eq(sentXp(w)[1], 20)
		T.eq(w.logsWith("passenger_speed_xp: transit arrivals 4 > 0"), 1)
		T.eq(w.logsWith("e1 in 0/0 - x1.00, out 4/1 2.16 x1.50, +20;"), 1)
		s = slice(w)
		T.eq(s.hist["1"].o[1][1], 1)
		T.eq(s.hist["1"].i, nil)
		T.eq(next(s.cur.counts), nil)
	end)
end)

-- D-20261126-04: trips within a town are not rated ("市内の上乗せは外します")
T.test("model: only out of town is rated", function()
	T.eq(model.rated("o"), true)
	T.eq(model.rated("i"), false)
	T.eq(model.rated(nil), false)
	T.eq(model.rated(model.classOf(0)), false)
	T.eq(model.rated(model.classOf(1)), true)
	T.eq(model.rated(model.classOf(2)), true)
	T.eq(#model.RATED, 1)
end)

-- regression (D-20261126-04): before, fast trips within a town got up to
-- x1.5 (4 arrivals x 5 x 0.5 = 10 sent) and each sample read a LOG_BOOK
T.test("in town: however fast, x1 and nothing sent; counted, but no LOG_BOOK read", function()
	withTuning({ fullWeightSamples = 1, defaultStep = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local get, logReads = api.engine.getComponent, 0
		api.engine.getComponent = function(e, t)
			if t == api.type.ComponentType.LOG_BOOK then logReads = logReads + 1 end
			return get(e, t)
		end
		-- 2000 m in 20 s: a ratio far over the cap, were it rated
		local list = {}
		for i = 1, 12 do list[i] = person(w, 101, 102, 20, 1) end
		local ok, err = pcall(function()
			arrive(gs, w, list)
			nextMonth(w, gs)
		end)
		api.engine.getComponent = get
		if not ok then error(err, 0) end
		T.eq(logReads, 0, "no in-town sample read")
		T.eq(next(sentXp(w)), nil)
		local s = slice(w)
		T.eq(s.last.transit, 12, "counted (prosperity_xp's extra rides on them)")
		T.eq(s.last.sampled, 0); T.eq(s.last.measured, 0)
		T.eq(s.last.towns["1"].c[1], 12)
		T.eq(s.last.towns["1"].m[1], 1)
		T.eq(s.hist["1"], nil, "no history without a rated sample")
		-- the step still paces in town's flushes (no reads)
		T.eq(s.steps["1i"], model.step(12))
		T.eq(s.steps["1o"], nil)
		T.eq(w.logsWith("e1 in 12/0 - x1.00, out 0/0 - x1.00, +0;"), 1)
		T.eq(w.logsWith("bonus breakdown"), 0)
	end)
end)

-- review (2026-11-26): in town's arrivals still reach the state through
-- the month at their one-in-N, without a read, so a town served in town
-- only does not wait for the month's end (another worker closing first
-- would shift them into the next month)
T.test("in town only: counts flushed at the one-in-N, no read, no sample counted", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local sets = w.state.sets
	-- one event each; default step 4: the 1st and 5th flush, the last
	-- three wait in the buffer
	for _ = 1, 8 do arrive(gs, w, { person(w, 101, 102, 200, 1) }) end
	T.eq(slice(w).cur.counts["1"][1], 5)
	T.truthy(w.state.sets > sets)
	T.eq(slice(w).cur.stats.sampled, nil)
	T.eq(slice(w).cur.stats.flushes, 2)
	-- a second worker closes the month: what reached the state is counted
	local b = worker(w)
	w.gameTime = w.gameTime + MONTH
	b.update(nil, w.state, 1)
	T.eq(slice(w).last.towns["1"].c[1], 5)
	T.eq(slice(w).last.sampled, 0)
end)

-- out of town, an origin without a bounding volume cannot give a distance
T.test("out of town: an origin without a position is counted as no distance", function()
	local w = world()
	w.add(203, "TOWN_BUILDING", { town = 2 })
	local gs = worker(w)
	arrive(gs, w, { person(w, 203, 102, 300, 1) })
	local s = slice(w)
	T.eq(s.cur.counts["1"][2], 1)
	T.eq(s.cur.stats.sampled, 1)
	T.eq(s.cur.stats.noDistance, 1)
	T.eq(s.cur.samples["1"], nil)
end)

-- the design's direction: in-town speed changes nothing, out-of-town speed
-- does (towns 1 and 3 get the same arrivals, one network fast, one slow)
T.test("design: fast or slow in town gives the same (no) bonus; fast out of town more than slow", function()
	withTuning({ fullWeightSamples = 1, defaultStep = 1 }, function()
		local function run(inSecs, outSecs)
			local w = world()
			local gs = worker(w)
			gs.update(nil, w.state, 1)
			local list = {}
			for i = 1, 6 do list[#list + 1] = person(w, 101, 102, inSecs, 1) end
			if outSecs then for i = 1, 6 do list[#list + 1] = person(w, 202, 102, outSecs, 1) end end
			arrive(gs, w, list)
			nextMonth(w, gs)
			return sentXp(w)[1] or 0
		end
		T.eq(run(50), 0, "fast in town only")
		T.eq(run(5000), 0, "slow in town only")
		T.eq(run(50), run(5000))
		local fastOut, slowOut = run(5000, 200), run(50, 5000)
		T.eq(slowOut, 0, "slow out of town, fast in town: nothing")
		-- 6 x 5 x 2 x 0.5
		T.eq(fastOut, 30)
		T.truthy(fastOut > slowOut)
	end)
end)

T.test("in and out of town: base's tiers, out = neighbour and further", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	arrive(gs, w, {
		person(w, 101, 102, 200, 1),                    -- same town: tier 0
		person(w, 201, 102, 600, 1),                    -- neighbour: tier 1
		person(w, 301, 102, 900, 2),                    -- far: tier 2
		person(w, 401, 102, 300, 1),                    -- from an industry: ignored
		person(w, 555, 102, 300, 1),                    -- origin gone: tier 0, as base
		person(w, 102, 201, 600, 1, { home = true }),   -- coming home from work in town 1 to town 2: tier 1
	})
	local s = slice(w)
	T.eq(s.cur.counts["1"][1], 2)
	T.eq(s.cur.counts["1"][2], 1)
	T.eq(s.cur.counts["1"][3], 1)
	T.eq(s.cur.counts["2"][2], 1)
	-- out of town measured against the intercity speed: 8000 m / 600 s
	-- vs 11.11 m/s (home is 201, the trip came from work at 102)
	T.near(s.cur.samples["2"].o[2], 8000 / 600 / (22.22 / 2), 1e-6)
	T.near(s.cur.samples["1"].o[2], 8000 / 600 / (22.22 / 2), 1e-6)
	-- the first of each town and class is sampled (default step); in
	-- town is counted only, never sampled (D-20261126-04)
	T.eq(s.cur.samples["1"].i, nil)
	T.eq(s.cur.samples["1"].o[1], 1)
	T.eq(s.cur.stats.sampled, 2)
end)

T.test("tier edge cases: gone origin, cached town of a torn-down origin, town -1, home slot -1", function()
	local w = world()
	local gs = worker(w)
	-- gone origin: tier 0, counted (first of its key: flushed), never
	-- measured (in town is not rated), so no distance asked
	arrive(gs, w, { person(w, 555, 102, 300, 1) })
	local s = slice(w)
	T.eq(s.cur.counts["1"][1], 1)
	T.eq(s.cur.stats.sampled, nil)
	-- 201 is cached as town 2, then torn down: base says tier 0, so do we
	-- (every arrival sampled here, so each one reaches the state)
	withTuning({ defaultStep = 1 }, function()
		arrive(gs, w, { person(w, 201, 102, 600, 1) })
		T.eq(slice(w).cur.counts["1"][1], 1, "the gone origin's")
		T.eq(slice(w).cur.counts["1"][2], 1)
		w.entities[201], w.components[201] = nil, nil
		-- tier 0 now: counted, not measured
		arrive(gs, w, { person(w, 201, 102, 600, 1), person(w, 202, 102, 600, 1) })
		T.eq(slice(w).cur.counts["1"][1], 2)
		T.eq(slice(w).cur.counts["1"][2], 2)
	end)
	-- a TOWN_BUILDING with town -1: base compares it as another town
	w.add(601, "TOWN_BUILDING", { town = -1 })
	w.add(601, "BOUNDING_VOLUME", { bbox = { min = { x = 0, y = 0 }, max = { x = 0, y = 0 } } })
	gs = worker(w)
	arrive(gs, w, { person(w, 601, 102, 600, 1) })
	T.eq(slice(w).cur.counts["1"][3], 1)
	-- coming home with the work slot -1: tier 0 as base (origin "gone"),
	-- the distance from the other slot as the probe did
	local p = person(w, 101, 102, 200, 1, { home = true })
	w.components[p].SIM_PERSON.destinations = T.mock.userdata({ 102, -1, 101 })
	gs = worker(w)
	arrive(gs, w, { p, person(w, 202, 102, 600, 1) })
	s = slice(w)
	T.eq(s.cur.counts["1"][1], 3)
	-- none of the tier 0 arrivals was read: no in-town sample, no
	-- distance asked of a gone origin
	T.eq(s.cur.samples["1"].i, nil)
	T.eq(s.cur.samples["1"].o[1], 4)
	T.eq(s.cur.stats.noDistance, nil)
end)

T.test("out-of-town bonus through the game script: 2^tier", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- fast enough out of town: 8000 m in 300 s vs 11.11 -> 2.4 -> x1.5
		arrive(gs, w, { person(w, 201, 102, 300, 1), person(w, 301, 102, 300, 1) })
		nextMonth(w, gs)
		-- tier 1: 5 x 2 x 0.5, tier 2: 5 x 4 x 0.5; in town nothing sampled
		T.eq(sentXp(w)[1], 15)
	end)
end)

T.test("random offset: workers do not all sample their first arrival", function()
	T.truthy(randomOffset() >= 0)
	local hits = 0
	for off = 0, 9 do if model.sampled(1 + off, 10, 0) then hits = hits + 1 end end
	T.eq(hits, 1)
end)

T.test("change penalty: 5 minutes per change in the stored ratio", function()
	local w = world()
	local gs = worker(w)
	arrive(gs, w, { person(w, 202, 102, 200, 3) })
	local s = slice(w)
	T.near(s.cur.samples["1"].o[2], 4800 / (200 + 2 * 300) / (22.22 / 2), 1e-6)
	T.eq(s.cur.stats.changes, 2)
end)

T.test("sampling in game: one in N from last month's arrivals", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local list = {}
	for i = 1, 40 do list[i] = person(w, 202, 102, 200, 1) end
	arrive(gs, w, list)
	-- default step 4, first month
	T.eq(slice(w).cur.stats.sampled, 40 / model.TUNING.defaultStep)
	nextMonth(w, gs)
	T.eq(slice(w).steps["1o"], model.step(40))
	T.eq(slice(w).steps["1i"], nil, "in town is never sampled: no step")
	list = {}
	for i = 1, 40 do list[i] = person(w, 202, 102, 200, 1) end
	arrive(gs, w, list)
	T.eq(slice(w).cur.stats.sampled, math.ceil(40 / model.step(40)))
	-- past the per-worker cap nothing more is sampled, and an unsampled
	-- batch costs no state write
	local sets = w.state.sets
	arrive(gs, w, { person(w, 202, 102, 200, 1), person(w, 202, 102, 200, 1) })
	T.eq(w.state.sets, sets)
end)

T.test("few samples: the multiplier is pulled towards x1", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local list = {}
	for i = 1, 40 do list[i] = person(w, 202, 102, 100, 1) end
	arrive(gs, w, list)
	nextMonth(w, gs)
	-- ratio 4.3 -> full x1.5, but 10 samples of 40: x1.125; 40 x 5 x 2 x 0.125
	T.eq(w.logsWith("out 40/10 4.00 x1.12"), 1)
	T.eq(sentXp(w)[1], 50)
end)

T.test("slow towns and fractional bonuses: nothing sent, the rest carried", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- slow: 4800 m in 1000 s -> ratio 0.43 -> x1
		arrive(gs, w, { person(w, 202, 102, 1000, 1) })
		nextMonth(w, gs)
		T.eq(sentXp(w)[1], nil)
		T.eq(slice(w).carry["1"], nil)
	end)
	withTuning({ fullWeightSamples = 1, maxMultiplier = 1.05 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- 1 arrival x 5 x 2 (tier 1) x 0.05 = 0.5 a month: sent on the second month
		arrive(gs, w, { person(w, 202, 102, 100, 1) })
		nextMonth(w, gs)
		T.eq(sentXp(w)[1], nil)
		T.near(slice(w).carry["1"], 0.5, 1e-9)
		arrive(gs, w, { person(w, 202, 102, 100, 1) })
		nextMonth(w, gs)
		T.eq(sentXp(w)[1], 1)
	end)
end)

T.test("base factors: exp per arrival from the config, town xp factor, stopped towns", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		w.rep = w.genericRep({ { CONFIG, { expPerPersonArriveAtTown = 8 } } })
		w.modules["/game_mechanics/towns/town_util.tl"] = { getXpFactor = function(town) return town == 1 and 2 or 1 end }
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		arrive(gs, w, { person(w, 202, 102, 100, 1), person(w, 202, 101, 100, 1) })
		-- town 3 does not develop: base gives it nothing, neither do we
		w.components[3].TOWN.developmentActive = false
		arrive(gs, w, { person(w, 101, 301, 100, 1) })
		nextMonth(w, gs)
		T.eq(w.required[1], "::/game_mechanics/towns/town_util.tl")
		-- 2 x 8 x 2 (tier 1) x 2 (factor) x 0.5
		T.eq(sentXp(w)[1], 32)
		T.eq(sentXp(w)[3], nil)
	end)
end)

-- the closed month's summary (s.last) for readers outside the game
-- script (the telemetry recorder): transit arrivals by tier, measured
-- trips and those at or above the expected speed, multipliers, xp sent
T.test("summary of the closed month: arrivals, measured trips at the expected speed, multipliers, xp", function()
	withTuning({ fullWeightSamples = 1, maxMultiplier = 1.2, defaultStep = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local closed = slice(w).month
		arrive(gs, w, {
			person(w, 101, 102, 200, 1),   -- in town, fast: counted, never measured
			person(w, 101, 102, 1200, 1),  -- in town, slow: the same
			person(w, 201, 102, 600, 1),   -- from the neighbour: out of town, ratio 1.2, met
		})
		T.eq(slice(w).last, nil, "nothing before the first close")
		nextMonth(w, gs)
		local last = slice(w).last
		T.eq(last.month, closed)
		T.eq(last.transit, 3); T.eq(last.measured, 1)
		local nSent = 0
		for _ in pairs(sentXp(w)) do nSent = nSent + 1 end
		T.eq(last.sent, nSent)
		local t = last.towns["1"]
		T.eq(t.c[1], 2); T.eq(t.c[2], 1); T.eq(t.c[3], 0)
		-- in town: kept in the summary's shape, nothing measured, x1
		-- (D-20261126-04); readers outside the game script see zeros and 1
		T.eq(t.n[1], 0); T.eq(t.met[1], 0); T.eq(t.r[1], 0); T.eq(t.m[1], 1)
		T.eq(t.n[2], 1); T.eq(t.met[2], 1)
		T.truthy(t.m[2] > 1, "out of town above 1")
		T.eq(t.p, 0); T.eq(t.xp, sentXp(w)[1] or 0)
		T.eq(last.towns["2"], nil, "no arrivals, no samples: not listed")
		T.eq(last.arrivals, slice(w).last.arrivals); T.eq(last.year, slice(w).year)
		T.near(last.bonus, sentXp(w)[1] or 0, 1e-9)
		-- a month without anything: the summary is replaced, towns empty
		nextMonth(w, gs)
		T.eq(slice(w).last.transit, 0); T.eq(next(slice(w).last.towns), nil)
	end)
end)

-- a save from before the met count: samples of two values merge and close
T.test("summary: samples saved without the met count still merge and close", function()
	withTuning({ fullWeightSamples = 1, defaultStep = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local s = slice(w)
		s.cur.samples["1"] = { o = { 2, 3 } }
		s.cur.counts["1"] = { 0, 2, 0 }
		arrive(gs, w, { person(w, 202, 102, 200, 1) })
		T.eq(slice(w).cur.samples["1"].o[1], 3); T.eq(slice(w).cur.samples["1"].o[3], 1)
		nextMonth(w, gs)
		local t = slice(w).last.towns["1"]
		T.eq(t.n[2], 3); T.eq(t.met[2], 1, "the old samples count as not known to be met")
		T.eq(t.c[2], 3)
	end)
end)

-- after the game's case of 2026-11-16 (Royal Wootton Bassett, month 1642:
-- 7 arrivals in town at x1.20, a low town factor 0.2, "Poor"); in town is
-- not rated any more (D-20261126-04), so here they come from the
-- neighbour: 7 x 5 x 2 x 0.2 x 0.2 = 2.8 a month, so +2 and 0.8 carried is
-- right, and the line says why
T.test("bonus breakdown line: counts, factor, what base gave, bonus and carry; every arrival counted, not the samples", function()
	withTuning({ fullWeightSamples = 1, maxMultiplier = 1.2, defaultStep = 1000 }, function()
		local w = world()
		w.modules["/game_mechanics/towns/town_util.tl"] = { getXpFactor = function() return 0.2 end }
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local list = {}
		for _ = 1, 7 do list[#list + 1] = person(w, 202, 102, 100, 1) end
		arrive(gs, w, list)
		local before = #w.logs
		nextMonth(w, gs)
		-- one in 1000 sampled: 1 sample, all 7 arrivals counted
		T.eq(sentXp(w)[1], 2)
		T.near(slice(w).carry["1"], 0.8, 1e-9)
		local found
		for i = before + 1, #w.logs do
			if w.logs[i]:find("bonus breakdown", 1, true) then found = w.logs[i] end
		end
		T.truthy(found, "breakdown line")
		T.truthy(found:find("0/7/0 x1.00/x1.20, xp/arrival 5 x factor 0.20, base 14.0, bonus 2.80 + carry 0.00 -> +2, carry 0.80;", 1, true), found)
		-- next month the carry shows
		arrive(gs, w, { person(w, 202, 102, 100, 1) })
		before = #w.logs
		nextMonth(w, gs)
		local second
		for i = before + 1, #w.logs do
			if w.logs[i]:find("bonus breakdown", 1, true) then second = w.logs[i] end
		end
		T.truthy(second and second:find("bonus 0.40 + carry 0.80 -> +1, carry 0.20;", 1, true), second)
	end)
end)

T.test("bonus breakdown line: out of town by tier (2^tier), an unreadable factor marked, a month without arrivals left out", function()
	withTuning({ fullWeightSamples = 1, maxMultiplier = 1.2 }, function()
		local w = world()
		-- no town_util module: the factor cannot be read, x1
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- into town 1 from its neighbour (tier 1) and from far (tier 2), fast
		arrive(gs, w, { person(w, 201, 101, 100, 1), person(w, 301, 101, 300, 1) })
		local before = #w.logs
		nextMonth(w, gs)
		local found
		for i = before + 1, #w.logs do
			if w.logs[i]:find("bonus breakdown", 1, true) then found = w.logs[i] end
		end
		-- base 5 x 2 + 5 x 4 = 30, bonus 0.2 of it
		T.truthy(found and found:find("0/1/1 x1.00/x1.20, xp/arrival 5 x factor 1.00?, base 30.0, bonus 6.00 + carry 0.00 -> +6, carry 0.00;", 1, true), found)
		T.eq(sentXp(w)[1], 6)
		-- nothing arrives: the multiplier stays, but no breakdown line
		before = #w.logs
		nextMonth(w, gs)
		for i = before + 1, #w.logs do T.truthy(not w.logs[i]:find("bonus breakdown", 1, true), w.logs[i]) end
	end)
end)

T.test("bonus breakdown line: none while every multiplier is x1; a stopped town is named", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		-- slow: ratio 0.43 -> x1
		arrive(gs, w, { person(w, 202, 102, 1000, 1) })
		nextMonth(w, gs)
		T.eq(w.logsWith("bonus breakdown"), 0)
		-- fast, but the town does not develop
		w.components[1].TOWN.developmentActive = false
		for _ = 1, 12 do
			arrive(gs, w, { person(w, 202, 102, 100, 1) })
			nextMonth(w, gs)
		end
		T.truthy(w.logsWith("not developing (base gives no xp)") > 0)
		T.eq(sentXp(w)[1], nil)
	end)
end)

T.test("another worker: buffered counts reach the state and the month close", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local a = worker(w)
		a.update(nil, w.state, 1)
		-- a samples (flushes) the first, buffers the next two (default step 4)
		arrive(a, w, { person(w, 202, 102, 200, 1) })
		arrive(a, w, { person(w, 202, 102, 200, 1), person(w, 202, 102, 200, 1) })
		T.eq(slice(w).cur.counts["1"][2], 1)
		-- b closes the month: only what reached the state is paid
		local b = worker(w)
		w.gameTime = w.gameTime + MONTH
		b.update(nil, w.state, 1)
		T.eq(sentXp(w)[1], math.floor(1 * 5 * 2 * 0.5))
		T.eq(slice(w).hist["1"].o[1][1], 1)
		-- a's late counts go into the open month instead of being lost, and
		-- the month is not closed (paid) a second time
		a.update(nil, w.state, 1)
		T.eq(slice(w).cur.counts["1"][2], 2)
		T.eq(sentXp(w)[1], 5)
		-- two workers flushing in one month add up
		local c = worker(w)
		arrive(c, w, { person(w, 202, 102, 200, 1) })
		T.eq(slice(w).cur.counts["1"][2], 3)
	end)
end)

T.test("edge cases: nil, empty, userdata, gone entities, other modes", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(gs.handleEvent(nil, w.state, "", "SimPersonSystem", EVENT, nil), nil)
	T.eq(gs.handleEvent(nil, w.state, "", "SimPersonSystem", EVENT, {}), nil)
	T.eq(arrive(gs, w, {}), nil)
	-- another system's event of the same name
	T.eq(gs.handleEvent(nil, w.state, "", "Other", EVENT, { entities = T.mock.userdata({ person(w, 101, 102, 200, 1) }) }), nil)
	local walker = person(w, 101, 102, 200, 0, { mode = 0 })
	local car = person(w, 101, 102, 200, 0, { mode = 1 })
	local noLog = person(w, 202, 102, 200, 1, { noLog = true })
	local toIndustry = person(w, 101, 401, 200, 1)
	arrive(gs, w, { 77777, walker, car, toIndustry, noLog })
	local s = slice(w)
	T.eq(s.cur.stats.gone, 1)
	T.eq(s.cur.counts["1"][2], 1)
	T.eq(s.cur.counts["1"][1], 0, "walkers and cars are not transit")
	T.eq(s.cur.stats.noLog, 1)
	T.eq(s.cur.samples["1"], nil)
	-- the log starts mid-trip: counted as a lower bound
	local long = person(w, 202, 102, 3000, 1, { noDeparture = true })
	gs = worker(w)
	arrive(gs, w, { long })
	T.eq(slice(w).cur.stats.lowerBound, 1)
	-- a town that is gone at the month close leaves the history, nothing sent
	w.entities[1] = nil
	nextMonth(w, gs)
	T.eq(slice(w).hist["1"], nil)
	T.eq(sentXp(w)[1], nil)
end)

T.test("month close: saved before sending, so a failure cannot pay twice", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		arrive(gs, w, { person(w, 202, 102, 200, 1) })
		w.gameTime = w.gameTime + MONTH
		-- the command fails: the month is closed all the same
		-- when the command goes out, the closed month is already saved
		local send, calls = api.cmd.sendCommand, 0
		api.cmd.sendCommand = function()
			calls = calls + 1
			T.eq(w.state.data.f.passenger_speed_xp.month, 11, "saved before sending")
			error("boom")
		end
		gs.update(nil, w.state, 1)
		api.cmd.sendCommand = send
		T.eq(calls, 1)
		T.eq(slice(w).month, 11)
		worker(w).update(nil, w.state, 1)
		T.eq(next(sentXp(w)), nil)
	end)
end)

T.test("skipped months go into the history as empty months", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	w.gameTime = w.gameTime + 3 * MONTH
	gs.update(nil, w.state, 1)
	local h = slice(w).hist["1"].o
	T.eq(#h, 3)
	T.eq(h[1][1], 1)
	T.eq(h[3][1], 0)
end)

T.test("older save in the same Lua state: the buffer of a later month is dropped", function()
	local w = world()
	local gs = worker(w)
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	-- back in time by a month (an older save), new state
	w.state = T.mock.engineState()
	w.gameTime = w.gameTime - MONTH
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	T.eq(slice(w).cur.counts["1"][2], 1)
end)

T.test("monthly line: one line, cut to fit, counters", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	for i = 1, 30 do
		w.add(700 + i, "TOWN", { developmentActive = true })
		-- from town 3 (far: tier 2), 6000 m in 200 s: fast
		w.add(800 + i, "TOWN_BUILDING", { town = 3 })
		w.add(800 + i, "BOUNDING_VOLUME", { bbox = { min = { x = 0, y = 0 }, max = { x = 0, y = 0 } } })
		w.add(900 + i, "TOWN_BUILDING", { town = 700 + i })
		w.add(900 + i, "BOUNDING_VOLUME", { bbox = { min = { x = 6000, y = 0 }, max = { x = 6000, y = 0 } } })
		arrive(gs, w, { person(w, 800 + i, 900 + i, 200, 1) })
	end
	local before = #w.logs
	nextMonth(w, gs)
	-- the counters' line and the bonus breakdown (every town is fast here)
	T.eq(#w.logs - before, 2)
	local line = w.logs[before + 1]
	T.truthy(#line <= 1000, "line length")
	T.truthy(#w.logs[before + 2] <= 1000, "breakdown length")
	-- whole towns only, and the header counts the ones shown
	local b = w.logs[before + 2]
	local shown = tonumber(b:match("bonus breakdown, (%d+) of 30 towns"))
	T.truthy(shown and shown > 0, b)
	local entries = 0
	for _ in b:gmatch("carry left%): ") do end
	for _ in b:gmatch(", carry %d+%.%d%d;") do entries = entries + 1 end
	T.eq(entries, shown, b)
	T.truthy(line:find("(sample): arrivals 30, transit 30, read 30", 1, true), line)
	T.truthy(line:find("state writes 30,", 1, true), line)
	T.truthy(line:find("top 10 of 30 towns", 1, true), line)
end)

T.test("full method: every transit arrival read, no cap; counters", function()
	local w = world()
	-- the full method is a development setting: with dev_tests on
	w.modParams = { passenger_speed_xp__method = 2, dev_tests = 2 }
	T.eq(T.options({ f }, w.modParams).passenger_speed_xp.method, "full")
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local n = model.TUNING.maxSamplesPerWorker * 3
	local list = {}
	for i = 1, n do list[i] = person(w, 202, 102, 200, 1) end
	-- one walker: an arrival, not transit, not read
	list[#list + 1] = person(w, 101, 102, 200, 0, { mode = 0 })
	arrive(gs, w, list)
	local st = slice(w).cur.stats
	T.eq(st.arrivals, n + 1)
	T.eq(st.lines, n)
	T.eq(st.sampled, n)
	T.eq(slice(w).cur.samples["1"].o[1], n)
	T.eq(st.flushes, 1)
	-- engine calls: 2 for the game time; per arrival SIM_PERSON; per transit
	-- arrival origin exists, target TOWN_BUILDING (first only, then cached),
	-- origin TOWN_BUILDING (202 cached after the first), the neighbour
	-- check (once a month) and per read 2 bounding volumes + LOG_BOOK
	T.eq(st.reads, 2 + (n + 1) + n + 2 + 1 + 3 * n)
	-- both methods name themselves in the monthly line
	nextMonth(w, gs)
	T.eq(w.logsWith("(full): arrivals " .. (n + 1) .. ", transit " .. n .. ", read " .. n), 1)
	-- the same arrivals sampled (a new world installs its own api): capped
	local w2 = world()
	local gs2 = worker(w2)
	local list2 = {}
	for i = 1, n do list2[i] = person(w2, 202, 102, 200, 1) end
	withTuning({ defaultStep = 1 }, function() arrive(gs2, w2, list2) end)
	T.eq(slice(w2).cur.stats.sampled, model.TUNING.maxSamplesPerWorker)
end)

T.test("full method with dev_tests off (the default): sampled as with sample, named sample", function()
	local w = world()
	w.modParams = { passenger_speed_xp__method = 2 }
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local n = model.TUNING.maxSamplesPerWorker * 3
	local list = {}
	for i = 1, n do list[i] = person(w, 202, 102, 200, 1) end
	withTuning({ defaultStep = 1 }, function() arrive(gs, w, list) end)
	T.eq(slice(w).cur.stats.sampled, model.TUNING.maxSamplesPerWorker, "capped: not the full method")
	nextMonth(w, gs)
	T.eq(w.logsWith("(full)"), 0)
	T.eq(w.logsWith("(sample): arrivals " .. n), 1)
end)

T.test("a buffer from another save is dropped", function()
	local w = world()
	local gs = worker(w)
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	-- the Lua state outlives a load: a new save in the same month. Seen 2-5:
	-- the 5th is sampled and flushes into a state of another token
	w.state = T.mock.engineState()
	local list = {}
	for i = 1, 4 do list[i] = person(w, 202, 102, 200, 1) end
	arrive(gs, w, list)
	T.eq(slice(w).cur.counts["1"], nil)
	-- the buffer starts over on the new save
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	T.eq(slice(w).cur.counts["1"][2], 1)
end)

T.test("switched off: no reads, no state, onDisable starts over", function()
	withTuning({ fullWeightSamples = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		arrive(gs, w, { person(w, 202, 102, 200, 1) })
		T.truthy(slice(w).cur.counts["1"])
		w.modParams = { passenger_speed_xp = 1 }
		-- a new worker's first update runs the core's on/off check
		gs = worker(w)
		gs.update(nil, w.state, 1)
		T.eq(next(slice(w).cur.counts), nil)
		local sets = w.state.sets
		T.eq(arrive(gs, w, { person(w, 202, 102, 200, 1) }), nil)
		nextMonth(w, gs)
		T.eq(w.state.sets, sets)
		T.eq(next(sentXp(w)), nil)
	end)
end)

T.test("broken state: no experience sent from a worker that cannot read the state", function()
	local w = world()
	local gs = worker(w)
	w.state.get = function() error("busy") end
	gs.update(nil, w.state, 1)
	arrive(gs, w, { person(w, 101, 102, 100, 1) })
	for _ = 1, 3 do nextMonth(w, gs) end
	T.eq(next(sentXp(w)), nil)
	T.eq(w.state.data, nil)
end)

------------------------------------------------------------------------
-- the LOG_BOOK as the game has it (mechanics probe P4 raw dumps,
-- 2026-11-15) and the game's Lua
------------------------------------------------------------------------

local SHORT = {
	residential = "happiness_residential", commercial = "happiness_commercial", industrial = "happiness_industrial",
	walk = "happiness_walk", car = "happiness_car", station = "happiness_station", vehicle = "happiness_vehicle",
}

-- A LINES arrival at `to` from `from` whose LOG_BOOK holds `recs`, written
-- as P4 dumped them: { name, seconds before now[, station / vehicle
-- entity] }. As in game: one userdata time list per log name, the station
-- and vehicle logs in a map keyed by entity (a ref with several records,
-- e.g. arriving at and leaving a station, has them in one list).
local function gamePerson(w, from, to, recs, editRefs)
	w.nextPerson = w.nextPerson + 1
	local p = w.nextPerson
	local now = w.gameTime
	local logs, refs = {}, {}
	for _, r in ipairs(recs) do
		local name = SHORT[r[1]]
		local into = logs
		if r[3] then
			refs[r[3]] = refs[r[3]] or {}
			into = refs[r[3]]
		end
		into[name] = into[name] or {}
		table.insert(into[name], now + r[2] * 1000)
	end
	local function wrap(t)
		local out = {}
		for name, times in pairs(t) do
			local values = {}
			for i = 1, #times do values[i] = 72506 end
			out[name] = { times = T.mock.userdata(times), values = T.mock.userdata(values) }
		end
		return out
	end
	local refMap = {}
	for e, t in pairs(refs) do refMap[e] = wrap(t) end
	-- editRefs: may change the map or return another one
	if editRefs then refMap = editRefs(refMap) or refMap end
	w.add(p, "SIM_PERSON", { targetOrAtEntity = to, lastMoveMode = 2,
		destinations = T.mock.userdata({ from, to, -1 }), lastNonResType = 0 })
	w.add(p, "LOG_BOOK", { name2log = wrap(logs), refEntity2name2log = refMap })
	return p
end

-- P4 raw person 156334 (LINES, 3607 m): no building record left in the log
local LONG = { { "station", -1127, 84713 }, { "vehicle", -788, 116523 }, { "walk", -586 }, { "station", -531, 143564 },
	{ "station", -529, 143564 }, { "vehicle", -397, 114188 }, { "station", -192, 112820 }, { "station", -189, 112820 },
	{ "vehicle", -70, 76614 }, { "walk", 0 } }
-- left the house 900 s ago, two rides with a change; the last record is the
-- final walk, stamped at the arrival (P4: records mark the end of a state)
local CHANGE = { { "industrial", -2100 }, { "walk", -1800 }, { "residential", -900 }, { "walk", -800 },
	{ "station", -700, 50 }, { "station", -690, 50 }, { "vehicle", -400, 60 }, { "station", -390, 51 },
	{ "station", -380, 51 }, { "vehicle", -60, 61 }, { "walk", 0 } }
-- ends at a building: would be the trip before this one
local AT_BUILDING = { { "residential", -900 }, { "walk", -800 }, { "vehicle", -400, 60 }, { "walk", -100 },
	{ "commercial", 0 } }

T.test("regression: the game's Lua (no table.maxn) reads the LOG_BOOK, so samples are not all 'no trip'", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	arrive(gs, w, { person(w, 202, 102, 200, 1) })
	local st = slice(w).cur.stats
	T.eq(st.sampled, 1)
	T.eq(st.noTrip, nil, "the in-game symptom: every sample 'no trip'")
	T.eq(st.logErrors, nil)
	T.eq(slice(w).cur.samples["1"].o[1], 1)
end)

T.test("game LOG_BOOK shapes: long trip as a lower bound, a change, the final walk at now", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	-- three keys (out to 1, 2 and 3) so each is sampled first
	arrive(gs, w, { gamePerson(w, 202, 102, CHANGE), gamePerson(w, 101, 201, LONG), gamePerson(w, 102, 301, AT_BUILDING) })
	local s = slice(w)
	local st = s.cur.stats
	T.eq(st.sampled, 3)
	T.eq(st.lowerBound, 1, "LONG: the log starts mid-trip")
	-- LONG 3 rides (2 changes), CHANGE 2 rides (1 change)
	T.eq(st.changes, 3)
	T.eq(st.noTrip, 1)
	T.eq(st.noTripAtBuilding, 1)
	T.eq(st.noTripEmpty, nil)
	T.eq(st.noTripNoTime, nil)
	-- CHANGE: 4800 m in 900 s + 1 change x 300 s, expected 22.22 / 2 m/s
	T.near(s.cur.samples["1"].o[2], 4800 / 1200 / (22.22 / 2), 1e-9)
	-- LONG: 10000 m in at least 1127 s + 2 x 300 s, expected 22.22 / 2
	T.near(s.cur.samples["2"].o[2], 10000 / (1127 + 600) / (22.22 / 2), 1e-9)
	T.eq(s.cur.samples["3"], nil)
	-- a log ending at a building is a normal shape: counted, not dumped
	nextMonth(w, gs)
	T.eq(w.logsWith("no trip 1 [empty 0, at building 1, no time 0]"), 1)
	T.eq(w.logsWith("LOG_BOOK person"), 0)
end)

T.test("model.trip on the game shapes", function()
	local function recs(spec)
		local out = {}
		for _, r in ipairs(spec) do out[#out + 1] = { t = 1e6 + r[2] * 1000, n = SHORT[r[1]] } end
		table.sort(out, function(a, b) return a.t < b.t end)
		return out
	end
	local secs, rides, lower = model.trip(recs(LONG), 1e6)
	T.eq(secs, 1127)
	T.eq(rides, 3)
	T.eq(lower, true)
	secs, rides, lower = model.trip(recs(CHANGE), 1e6)
	T.eq(secs, 900)
	T.eq(rides, 2)
	T.eq(lower, false)
	T.eq(select(2, model.trip(recs(AT_BUILDING), 1e6)), "atBuilding")
	-- a log stamped after now (another clock): no time
	T.eq(select(2, model.trip(recs({ { "residential", 5 }, { "walk", 10 } }), 1e6)), "noTime")
end)

T.test("diagnostics: reasons apart, read errors counted, dumps capped per month", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	-- an empty LOG_BOOK, a log whose times throw, a future-stamped log
	local function add(p, lb)
		w.add(p, "SIM_PERSON", { targetOrAtEntity = 102, lastMoveMode = 2,
			destinations = T.mock.userdata({ 202, 102, -1 }), lastNonResType = 0 })
		w.add(p, "LOG_BOOK", lb)
		return p
	end
	local bad = setmetatable({}, { __index = function() error("no times") end })
	local list = {
		add(5001, { name2log = {}, refEntity2name2log = {} }),
		add(5002, { name2log = { happiness_walk = bad }, refEntity2name2log = {} }),
		add(5003, { name2log = { happiness_residential = { times = T.mock.userdata({ w.gameTime + 5000 }) },
			happiness_walk = { times = T.mock.userdata({ w.gameTime + 9000 }) } }, refEntity2name2log = {} }),
	}
	for i = 1, 4 do list[#list + 1] = add(5003 + i, { name2log = {}, refEntity2name2log = {} }) end
	withTuning({ defaultStep = 1 }, function() arrive(gs, w, list) end)
	local st = slice(w).cur.stats
	T.eq(st.noTrip, 7)
	T.eq(st.noTripEmpty, 6)
	T.eq(st.noTripNoTime, 1)
	T.eq(st.logErrors, 1)
	T.eq(#slice(w).cur.raw, 3, "capped per worker")
	-- another worker's failures: the month keeps 3 in all
	local gs2 = worker(w)
	arrive(gs2, w, { add(5100, { name2log = {}, refEntity2name2log = {} }) })
	T.eq(#slice(w).cur.raw, 3, "capped per month")
	nextMonth(w, gs)
	T.eq(w.logsWith("LOG_BOOK person"), 3)
	T.eq(w.logsWith("read error happiness_walk: "), 1)
	T.eq(w.logsWith("log errors 1,"), 1)
	-- a new month dumps again
	arrive(gs, w, { add(5200, { name2log = {}, refEntity2name2log = {} }) })
	T.eq(#slice(w).cur.raw, 1)
end)

T.test("a state saved before the dumps existed (cur without raw) still merges", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local d = w.state:get()
	d.f.passenger_speed_xp.cur.raw = nil
	w.state:set(d)
	w.add(6001, "SIM_PERSON", { targetOrAtEntity = 102, lastMoveMode = 2,
		destinations = T.mock.userdata({ 202, 102, -1 }), lastNonResType = 0 })
	w.add(6001, "LOG_BOOK", { name2log = {}, refEntity2name2log = {} })
	arrive(gs, w, { 6001 })
	T.eq(#slice(w).cur.raw, 1)
	nextMonth(w, gs)
	T.eq(w.logsWith("LOG_BOOK person 6001 empty, 0 records"), 1)
end)

T.test("dumps: in P4's form; a read error with a trip still samples; a broken ref map is counted", function()
	local w = world()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	-- CHANGE plus a ref entry whose log throws: the trip still counts
	local p = gamePerson(w, 202, 102, CHANGE, function(m)
		m[99] = setmetatable({}, { __index = function() error("gone") end })
	end)
	arrive(gs, w, { p })
	local s = slice(w)
	T.eq(s.cur.stats.logErrors, nil, "a ref whose byName throws reads as no log of it")
	T.eq(s.cur.samples["1"].o[1], 1)
	-- a ref map that cannot be walked: counted, the dump names it, the
	-- trip from the other logs is still used
	local q = gamePerson(w, 101, 201, CHANGE, function()
		return setmetatable({}, { __pairs = function() error("no walk") end,
			__index = function() error("no walk") end })
	end)
	arrive(gs, w, { q })
	s = slice(w)
	T.eq(s.cur.stats.logErrors, 1)
	T.eq(s.cur.samples["2"].o[1], 1)
	nextMonth(w, gs)
	T.eq(w.logsWith("read error, 5 records, read error refEntity2name2log: "), 1)
	T.eq(w.logsWith("industrial@-2100 walk@-1800 residential@-900 walk@-800 walk@0"), 1)
end)

------------------------------------------------------------------------
-- residents' cars read in game (api.res.modelRep)
------------------------------------------------------------------------

-- api.res.modelRep with base's cars plus extra ({ name, from, to, kmh,
-- weight }), a bus and a building; opts.userdata: getAll as a userdata
-- list of names (find by name). Counts the gets.
local function modelRep(extra, opts)
	opts = opts or {}
	local files, meta = {}, {}
	local function add(file, md) files[#files + 1] = file; meta[#files] = md end
	for _, c in ipairs(BASE_CARS) do
		add("vehicle/car/" .. c[1] .. ".mdl", { availability = { yearFrom = c[2], yearTo = c[3] }, car = { spawnWeight = c[5], arrivalDelay = 2000 },
			landVehicle = { topSpeed = c[4] } })
	end
	for _, c in ipairs(extra or {}) do
		add("vehicle/car/" .. c[1] .. ".mdl", { availability = { yearFrom = c[2], yearTo = c[3] }, car = { spawnWeight = c[5] or 1 },
			landVehicle = { topSpeed = c[4] / 3.6 } })
	end
	-- a bus (no metadata.car) and a building (not opened at all)
	add("vehicle/bus/fast_bus.mdl", { availability = { yearFrom = 1900, yearTo = 0 }, landVehicle = { topSpeed = 50 } })
	add("building/house.mdl", { car = { spawnWeight = 1 }, availability = {}, landVehicle = { topSpeed = 99 } })
	local rep = { gets = 0 }
	function rep.getAll()
		if opts.userdata then return T.mock.userdata(files) end
		local t = {}
		for i, f in ipairs(files) do t[i - 1] = f end
		return t
	end
	function rep.find(name)
		for i, f in ipairs(files) do if f == name then return i - 1 end end
		return -1
	end
	function rep.get(id)
		rep.gets = rep.gets + 1
		if files[id + 1] == "building/house.mdl" then error("a building was opened") end
		return { metadata = meta[id + 1] }
	end
	api.res.modelRep = rep
	return rep
end

-- the expected speeds of the worker's next sample: what the model uses now
local function expectedNow(year, class) return model.expected(year, class) end
-- the flat wiring table's out-of-town value (see flatTable)
local OUT = 22.22 / 2

T.test("cars in game: read once per worker from modelRep, saved in the state, logged once", function()
	local w = world()
	local rep = modelRep()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local s = slice(w)
	T.eq(#s.cars, 13)
	T.eq(s.cars[1].year, 1900); T.near(s.cars[1].speed, 4.72222, 1e-9); T.eq(s.cars[1].name, "coach_01")
	T.eq(s.cars[13].name, "skyline")
	T.eq(w.logsWith("residents' cars: 46 of 47 vehicle models; fastest from (year km/h model): 1900 17 coach_01, 1905 20 coach_04"), 1)
	-- the bus has no metadata.car; the building is never opened
	T.eq(rep.gets, 47)
	-- they do not move the expected speed
	T.near(expectedNow(1950, "o"), OUT, 1e-9)
	-- the next updates do not read again, another worker reads its own
	-- but finds the state the same: no second line, no write
	gs.update(nil, w.state, 1)
	T.eq(rep.gets, 47)
	local sets = w.state.sets
	local gs2 = worker(w)
	gs2.update(nil, w.state, 1)
	T.eq(rep.gets, 94)
	T.eq(w.state.sets, sets)
	T.eq(w.logsWith("residents' cars:"), 1)
	model.useCars(nil)
end)

T.test("cars in game: a sample is rated the same with or without the cars read (no repository read for it)", function()
	withTable(realTable, function()
		local ratios = {}
		for _, cars in ipairs({ "read", "fast MOD car", "none" }) do
			local w = world()
			w.year = 1950
			local rep
			if cars == "read" then rep = modelRep() elseif cars == "fast MOD car" then rep = modelRep({ { "rocket", 1900, 0, 500 } }) else api.res.modelRep = nil end
			if rep then worker(w).update(nil, w.state, 1) end
			local gets = rep and rep.gets
			local gs = worker(w)
			-- out of town, 8000 m in 3000 s against Europe's 1950 (7.9 km/h)
			arrive(gs, w, { person(w, 201, 102, 3000, 1) })
			ratios[#ratios + 1] = slice(w).cur.samples["1"].o[2]
			if rep then T.eq(rep.gets, gets, cars .. ": the sample read no car") end
			model.useCars(nil)
		end
		T.near(ratios[1], 8000 / 3000 / (7.9 / 3.6), 1e-9)
		T.eq(ratios[2], ratios[1])
		T.eq(ratios[3], ratios[1])
	end)
end)

T.test("cars in game: a MOD car is in the table; a car MOD removed later is logged again", function()
	local w = world()
	modelRep({ { "mod_racer", 1920, 1935, 80 } })
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local s = slice(w)
	T.eq(s.cars[5].name, "mod_racer"); T.eq(s.cars[5].year, 1920)
	T.eq(w.logsWith("1920 80 mod_racer"), 1)
	-- the next load without the MOD: a new worker sees other rows, saves them
	modelRep()
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	T.eq(w.logsWith("residents' cars:"), 2)
	model.useCars(nil)
end)

T.test("car entries: every usable car kept (rare ones out), by year then fastest; odd input nil", function()
	local list = model.carEntries(carList())
	T.eq(#list, 44, "46 base cars less the DeLorean and the Duesenberg oldtimer")
	for _, c in ipairs(list) do T.truthy(c.name ~= "delorean" and c.name ~= "duesenberg_oldtimer", c.name) end
	T.eq(list[1].year, 1900); T.eq(list[1].name, "coach_01")
	T.eq(list[#list].name, "sealion")
	T.eq(model.carEntries(nil), nil); T.eq(model.carEntries({}), nil); T.eq(model.carEntries("x"), nil)
	T.eq(model.carEntries({ { name = "a", yearFrom = 1900 }, { name = "b", topSpeed = 0 }, 5,
		{ name = "c", yearFrom = 1950, yearTo = 1940, topSpeed = 10 } }), nil)
	-- same year: the faster first
	local two = model.carEntries({ { name = "slow", yearFrom = 1958, topSpeed = 20 }, { name = "fast", yearFrom = 1958, topSpeed = 30 } })
	T.eq(two[1].name, "fast"); T.eq(two[2].name, "slow")
end)

T.test("cars by decade: all cars of a decade, decades without cars left out, ends clamped", function()
	local decades = {}
	for d = 1900, 2050, 10 do decades[#decades + 1] = d end
	local g = model.carsByDecade(decades, model.carEntries(carList()))
	local n = 0
	for _, e in ipairs(g) do n = n + #e.cars end
	T.eq(n, 44, "no car lost")
	T.eq(g[1].decade, 1900); T.eq(#g[1].cars, 7, "three + three coaches and the Benz from 1900-1908")
	T.eq(g[2].decade, 1910); T.eq(#g[2].cars, 1)
	T.near(g[2].cars[1].kmh, 30, 1e-3); T.eq(g[2].cars[1].year, 1915)
	local seen = {}
	for _, e in ipairs(g) do seen[e.decade] = #e.cars end
	T.eq(seen[2030], nil, "no base car appears in the 2030s")
	-- always available (0) and later than the table: first / last decade
	local c = model.carsByDecade(decades, { { name = "old", year = 0, speed = 5 }, { name = "far", year = 2100, speed = 9 } })
	T.eq(c[1].decade, 1900); T.eq(c[1].cars[1].name, "old")
	T.eq(c[2].decade, 2050); T.eq(c[2].cars[1].name, "far")
	-- nothing read: nil (the window says so)
	model.useCarEntries(nil)
	T.eq(model.carsByDecade(decades), nil)
	T.eq(model.carsByDecade(nil, model.carEntries(carList())), nil)
	T.eq(model.useCarEntries({ { year = 1900 } }), false)
end)

T.test("cars in game: every car saved for the window (name, year, speed); a save without them gets them; the GUI takes them", function()
	local w = world()
	modelRep({ { "mod_racer", 1920, 1935, 80 }, { "mod_van", 1920, 0, 50 } })
	worker(w).update(nil, w.state, 1)
	local s = slice(w)
	T.eq(#s.carEntries, 46)
	local names = {}
	for _, c in ipairs(s.carEntries) do
		names[c.name] = c
		local k = 0
		for _ in pairs(c) do k = k + 1 end
		T.eq(k, 3, "only name, year, speed are saved")
	end
	T.eq(names.mod_racer.year, 1920); T.near(names.mod_racer.speed, 80 / 3.6, 1e-9); T.truthy(names.mod_van)
	-- a save from before (rows, no entries), next load: saved again
	s.carEntries = nil
	s.carsStamp = "old"
	model.useCarEntries(nil)
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).carEntries, 46)
	-- the GUI state: takes them from the game script's state
	model.useCarEntries(nil)
	local st = slice(w)
	for _ = 1, 400 do
		f.gui.update({ gameState = { get = function() return st end } })
		if model.currentEntries then break end
	end
	T.eq(#model.currentEntries, 46)
	-- a save from before the entries (rows only): the last list is dropped
	for _ = 1, 400 do
		f.gui.update({ gameState = { get = function() return { cars = st.cars } end } })
		if not model.currentEntries then break end
	end
	T.eq(model.currentEntries, nil)
	model.useCarEntries(st.carEntries)
	-- the game script found no usable car: the GUI shows none
	for _ = 1, 400 do
		f.gui.update({ gameState = { get = function() return { cars = false } end } })
		if not model.currentEntries then break end
	end
	T.eq(model.currentEntries, nil)
	model.useCars(nil)
end)

T.test("cars in game: getAll as a userdata list (ids by find)", function()
	local w = world()
	modelRep(nil, { userdata = true })
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	model.useCars(nil)
end)

T.test("cars in game: no modelRep / getAll failing / no cars: the design's table, a warning", function()
	local w = world()
	api.res.modelRep = nil
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(slice(w).cars, false)
	T.eq(w.logsWith("residents' cars: 0 of 0 vehicle models, no modelRep; none usable, the design's table is used"), 1)
	T.near(expectedNow(1915, "o"), OUT, 1e-9)
	-- the fallback was saved (no rows): another worker does not warn again
	worker(w).update(nil, w.state, 1)
	T.eq(w.logsWith("residents' cars:"), 1)
	-- a rep whose getAll throws
	local w2 = world()
	api.res.modelRep = { getAll = function() error("restricted") end }
	worker(w2).update(nil, w2.state, 1)
	T.eq(w2.logsWith("getAll: "), 1)
	-- an empty repository, and models whose metadata cannot be read
	local w3 = world()
	api.res.modelRep = { getAll = function() return { [0] = "vehicle/car/x.mdl" } end, get = function() return {} end }
	worker(w3).update(nil, w3.state, 1)
	T.eq(w3.logsWith("residents' cars: 0 of 1 vehicle models; none usable"), 1)
	T.eq(model.current, nil)
end)

T.test("cars in game: a worker that cannot read the state does not log or save the cars", function()
	local w = world()
	modelRep()
	local gs = worker(w)
	w.state.get = function() error("busy") end
	gs.update(nil, w.state, 1)
	T.eq(w.logsWith("residents' cars:"), 0)
	T.eq(w.state.data, nil)
	model.useCars(nil)
end)

T.test("cars in game: switched off and on again, the cars are saved again", function()
	local w = world()
	modelRep()
	local gs, loaded = worker(w)
	gs.update(nil, w.state, 1)
	loaded[1].gameScript.onDisable({ state = { set = function(_, t) local d = w.state:get(); d.f.passenger_speed_xp = t; w.state:set(d) end } })
	T.eq(slice(w).cars, nil)
	gs.update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	model.useCars(nil)
end)

T.test("cars in the GUI: the game script's rows reach the model (aom_window's calls with a year only)", function()
	local w = world()
	modelRep({ { "mod_racer", 1920, 1935, 80 } })
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	-- the GUI is another Lua state: its model starts on the fallback
	model.useCars(nil)
	api.res.modelRep = nil
	gs.guiUpdate(nil, w.state, w.guiState)
	T.near(model.carSpeed(1925), 80 / 3.6, 1e-9)
	T.eq(model.carSpeedTable()[5].name, "mod_racer")
	-- the next frames do not read the state again until GUI_CAR_FRAMES
	model.useCars(nil)
	for _ = 1, 10 do gs.guiUpdate(nil, w.state, w.guiState) end
	T.eq(model.current, nil)
	-- no state yet (a new game): the fallback stays, no error
	local w2 = world()
	local g2 = worker(w2)
	g2.guiUpdate(nil, w2.state, w2.guiState)
	T.eq(model.current, nil)
	model.useCars(nil)
end)

-- the load marker postRunFn writes (core/load_marker.lua): stamp = this load
local MARKER = "hummer_age_of_mobility::/core/aom_load_marker.res"
local function withLoad(w, stamp)
	w.rep = w.genericRep({ { CONFIG, { expPerPersonArriveAtTown = 5 } }, { MARKER, { status = "applied", stamp = stamp } } })
end

T.test("cars in game: one worker of a load reads, the others take the state's rows", function()
	local w = world()
	withLoad(w, "L1")
	local rep = modelRep()
	worker(w).update(nil, w.state, 1)
	T.eq(rep.gets, 47)
	T.eq(slice(w).carsStamp, "L1")
	model.useCars(nil)
	worker(w).update(nil, w.state, 1)
	T.eq(rep.gets, 47, "the second worker did not read")
	T.near(model.carSpeed(1950), 16.6667, 1e-9, "and rates with the saved rows")
	T.eq(w.logsWith("residents' cars:"), 1)
	-- the next load (same save): read again, a car MOD added
	withLoad(w, "L2")
	modelRep({ { "mod_racer", 1920, 1935, 80 } })
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).carsStamp, "L2")
	T.eq(slice(w).cars[5].name, "mod_racer")
	model.useCars(nil)
end)

T.test("cars in game: a Lua state kept across loads syncs again (another save, the same worker)", function()
	local w = world()
	local rep = modelRep()
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	-- another save loaded into the same Lua state: a new token, no cars yet
	local d = w.state:get()
	d.f.passenger_speed_xp.token, d.f.passenger_speed_xp.cars = "other-save", nil
	w.state:set(d)
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	T.eq(rep.gets, 94, "read again: the cars of that load may differ")
	model.useCars(nil)
end)

T.test("cars in game: switched off in one worker, another worker saves the cars again", function()
	local w = world()
	modelRep()
	local gs1, loaded1 = worker(w)
	local gs2 = worker(w)
	gs1.update(nil, w.state, 1)
	gs2.update(nil, w.state, 1)
	loaded1[1].gameScript.onDisable({ state = { set = function(_, t) local d = w.state:get(); d.f.passenger_speed_xp = t; w.state:set(d) end } })
	T.eq(slice(w).cars, nil)
	-- gs2 did not run onDisable; it sees the new token at its next state read
	w.gameTime = w.gameTime + MONTH
	gs2.update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	model.useCars(nil)
end)

T.test("cars in game: a worker whose read fails keeps the saved rows and does not log", function()
	local w = world()
	modelRep()
	worker(w).update(nil, w.state, 1)
	api.res.modelRep = { getAll = function() error("restricted") end }
	model.useCars(nil)
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).cars, 13)
	T.eq(w.logsWith("residents' cars:"), 1)
	T.near(model.carSpeed(1950), 16.6667, 1e-9)
	model.useCars(nil)
end)

T.test("cars in game: a worker that only takes events does not read the repository", function()
	local w = world()
	w.year = 1950
	local rep = modelRep()
	worker(w).update(nil, w.state, 1)
	model.useCars(nil)
	local gets = rep.gets
	local gs = worker(w)
	arrive(gs, w, { person(w, 201, 102, 600, 1) })
	T.eq(rep.gets, gets)
	T.near(slice(w).cur.samples["1"].o[2], 8000 / 600 / OUT, 1e-9)
	-- nor takes the saved rows: they are only shown, never rated with
	T.eq(model.current, nil)
	model.useCars(nil)
end)

T.test("cars in game: a model without availability counts from the start", function()
	local w = world()
	local rep = modelRep()
	local get = rep.get
	local all = rep.getAll
	rep.getAll = function() local t = all(); t[999] = "vehicle/car/timeless.mdl"; return t end
	rep.get = function(id)
		if id == 999 then return { metadata = { car = { spawnWeight = 1 }, landVehicle = { topSpeed = 40 / 3.6 } } } end
		return get(id)
	end
	worker(w).update(nil, w.state, 1)
	local c = slice(w).cars
	T.eq(c[1].year, 0); T.eq(c[1].name, "timeless")
	T.near(model.carSpeed(1910), 40 / 3.6, 1e-9)
	model.useCars(nil)
end)

T.test("cars in the GUI: the game script's fallback (cars = false) resets the shown rows", function()
	local w = world()
	api.res.modelRep = nil
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(slice(w).cars, false)
	model.useCars({ { year = 1900, speed = 99 } })
	gs.guiUpdate(nil, w.state, w.guiState)
	T.eq(model.current, nil)
end)

-- era_and_region's saved slice (region recorded, decade noticed: it has
-- nothing to do) and a worker of both features
local function withRegion(w, r)
	w.state.data = { f = { era_and_region = { region = r, setting = "auto", decade = 1960, recordedYear = 1900 } }, v = { era_and_region = 1 } }
	return T.worker({ "passenger_speed_xp", "era_and_region" }, w)
end

T.test("region: a sample is rated against the table row of era_and_region's region", function()
	withTable(realTable, function()
		local function ratio(r)
			local w = world()
			local gs = r and withRegion(w, r) or worker(w)
			-- 8000 m in 3000 s out of town, 1965 (the 1960 row)
			arrive(gs, w, { person(w, 201, 102, 3000, 1) })
			T.eq(r and w.state.data.f.era_and_region.region or nil, r, "the peek changed nothing")
			return slice(w).cur.samples["1"].o[2]
		end
		local v = 8000 / 3000 * 3.6
		T.near(ratio("japan"), v / 7.9, 1e-9)
		T.near(ratio("north_america"), v / 12.5, 1e-9)
		T.near(ratio("europe"), v / 10.4, 1e-9)
		-- no era_and_region in the worker, an unknown region: Europe
		T.near(ratio(nil), v / 10.4, 1e-9)
		T.near(ratio("mars"), v / 10.4, 1e-9)
	end)
end)

T.test("region: out of town, a switch counts from the next month's buffer", function()
	withTable(realTable, function()
		local w = world()
		local gs = withRegion(w, "japan")
		gs.update(nil, w.state, 1)
		-- 8000 m in 3000 s from the neighbour: japan 1960 7.9 km/h
		arrive(gs, w, { person(w, 201, 102, 3000, 1) })
		T.near(slice(w).cur.samples["1"].o[2], 8000 / 3000 / (7.9 / 3.6), 1e-9)
		w.state.data.f.era_and_region.region = "north_america"
		nextMonth(w, gs)
		arrive(gs, w, { person(w, 201, 102, 3000, 1) })
		T.near(slice(w).cur.samples["1"].o[2], 8000 / 3000 / (12.5 / 3.6), 1e-9)
		T.eq(w.state.data.f.era_and_region.region, "north_america")
	end)
end)

T.test("region: a switch in the middle of a month leaves that month's samples on the old region", function()
	-- every arrival sampled
	withTuning({ defaultStep = 1 }, function() withTable(realTable, function()
		local w = world()
		local gs = withRegion(w, "japan")
		gs.update(nil, w.state, 1)
		arrive(gs, w, { person(w, 201, 102, 3000, 1) })
		w.state.data.f.era_and_region.region = "north_america"
		arrive(gs, w, { person(w, 201, 102, 3000, 1) })
		local o = slice(w).cur.samples["1"].o
		T.eq(o[1], 2)
		T.near(o[2], 2 * 8000 / 3000 / (7.9 / 3.6), 1e-9)
	end) end)
end)

T.test("expected speed: a decade missing from the table takes the one before, then Europe's", function()
	local t = flatTable(1, 2)
	t.japan[1970] = nil
	t.japan[1900] = nil
	t.northAmerica = nil
	withTable(t, function()
		T.near(model.expected(1975, "o", "japan"), 2, 1e-9)
		T.near(model.expected(1905, "i", "japan"), 1, 1e-9, "Europe's 1900")
		T.near(model.expected(1905, "i", "north_america"), 1, 1e-9)
	end)
	withTable({}, function()
		T.eq(model.expected(1950, "o", "japan"), 0)
		T.eq(model.ratio(1000, 100, 1, model.expected(1950, "o", "japan")), nil)
	end)
end)

T.test("region in the GUI: era_and_region's region reaches the model (aom_window's calls with a year only)", function()
	withTable(realTable, function()
		local w = world()
		local gs = withRegion(w, "japan")
		model.useRegion(nil)
		gs.guiUpdate(nil, w.state, w.guiState)
		T.eq(model.region, "japan")
		T.eq(model.expected(1965, "o"), model.expected(1965, "o", "japan"))
		-- no slice (a new game, or era_and_region not in the index): Europe
		local w2 = world()
		worker(w2).guiUpdate(nil, w2.state, w2.guiState)
		T.eq(model.region, "europe")
	end)
end)

model.TABLE = realTable

-- the ratio histogram (month_summary) keeps the ratios before the cap, to
-- choose the multiplier's curve from game data; the multiplier is unchanged
T.test("ratio histogram: bin edges, nil / 0 / negative / infinite, raw ratio before the cap", function()
	local b = model.ratioBin
	T.eq(b(nil), nil); T.eq(b(-0.1), nil); T.eq(b(0 / 0), nil); T.eq(b("x"), nil)
	T.eq(b(0), 1); T.eq(b(0.4999), 1); T.eq(b(0.5), 2); T.eq(b(1), 3); T.eq(b(1.5), 4)
	T.eq(b(2), 5); T.eq(b(3), 6); T.eq(b(4), 7); T.eq(b(6), 8); T.eq(b(7.999), 8)
	T.eq(b(8), 9); T.eq(b(1e300), 9); T.eq(b(math.huge), 9)
	T.eq(#model.RATIO_BIN_KEYS, #model.RATIO_BINS + 1)
	local r, raw = model.ratio(100000, 1, 1, 1)
	T.eq(r, model.TUNING.ratioCap); T.eq(raw, 100000)
	r, raw = model.ratio(1000, 100, 1, 5)
	T.near(r, 2, 1e-9); T.near(raw, 2, 1e-9)
	T.eq(select("#", model.ratio(nil, 100, 1, 5)), 1)
end)

local function histKeys(c)
	local out = {}
	for _, n in ipairs(model.RATIO_BIN_KEYS) do out[#out + 1] = "ratio_" .. c .. "_" .. n end
	return out
end

T.test("ratio histogram: in / out of town, capped trips, month_summary keys, reset each month", function()
	withTuning({ fullWeightSamples = 1, defaultStep = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local closed = slice(w).month
		arrive(gs, w, {
			-- this world rates 202 -> 102 at about 1662 / s (1965 Europe
			-- 10.4 km/h between towns)
			person(w, 202, 102, 6000, 1),  -- 0.28 -> lt05
			person(w, 202, 102, 1000, 1),  -- 1.66 -> 15_2
			person(w, 202, 102, 300, 1),   -- 5.5 -> 4_6, capped
			person(w, 202, 102, 150, 1),   -- 11.1 -> ge8, capped
			person(w, 201, 102, 600, 1),   -- 4.6 -> 4_6, capped
			person(w, 101, 102, 150, 1),   -- in town: not measured, in no bin
		})
		local before = slice(w).last and slice(w).last.towns["1"] and slice(w).last.towns["1"].m
		nextMonth(w, gs)
		local ms = slice(w).month_summary
		T.eq(ms.month, closed)
		local v = ms.v
		T.eq(v.measured, 5)
		T.eq(v.ratio_o_lt05, 1); T.eq(v.ratio_o_15_2, 1); T.eq(v.ratio_o_4_6, 2); T.eq(v.ratio_o_ge8, 1)
		T.eq(v.ratio_o_capped, 3); T.eq(v.ratio_o_05_1, 0); T.eq(v.ratio_o_2_3, 0)
		-- the in-town keys stay (readers keep their columns), at 0
		for _, k in ipairs(histKeys("i")) do T.eq(v[k], 0, k) end
		T.eq(v.ratio_i_capped, 0)
		local n = 0
		for k, x in pairs(v) do T.eq(type(x), "number", k); n = n + 1 end
		T.eq(n, 1 + 2 * 10, "measured + 9 bins and capped, in and out")
		for _, c in ipairs({ "i", "o" }) do for _, k in ipairs(histKeys(c)) do T.truthy(v[k] ~= nil, k) end end
		-- the capped trips still rate at the cap in the multiplier's sum
		T.near(slice(w).last.towns["1"].r[2], 1662 / 6000 + 1662 / 1000 + 3 * model.TUNING.ratioCap, 0.01)
		T.eq(slice(w).last.towns["1"].r[1], 0)
		T.eq(before, nil)
		-- the next month starts from zero
		nextMonth(w, gs)
		v = slice(w).month_summary.v
		for _, c in ipairs({ "i", "o" }) do
			for _, k in ipairs(histKeys(c)) do T.eq(v[k], 0, k) end
			T.eq(v["ratio_" .. c .. "_capped"], 0)
		end
	end)
end)

T.test("ratio histogram: a state saved before it (no rh / rc) merges and closes", function()
	withTuning({ fullWeightSamples = 1, defaultStep = 1 }, function()
		local w = world()
		local gs = worker(w)
		gs.update(nil, w.state, 1)
		local s = slice(w)
		s.cur.rh, s.cur.rc = nil, nil
		nextMonth(w, gs)
		T.eq(slice(w).month_summary.v.ratio_o_lt05, 0)
		s = slice(w)
		s.cur.rh, s.cur.rc = nil, nil
		arrive(gs, w, { person(w, 202, 102, 6000, 1) })
		T.eq(slice(w).cur.rh.o[1], 1)
		nextMonth(w, gs)
		T.eq(slice(w).month_summary.v.ratio_o_lt05, 1)
	end)
end)

T.test("texts: the description and the method tooltip speak of arrivals from other towns only (D-20261126-04)", function()
	local F = f.F or f
	local d = F.description
	T.truthy(d.ja:find("ほかの町から公共交通で着いた住民", 1, true), "ja: from other towns")
	-- the in-town sentence went (D-20261126-13): "from other towns" says it
	T.eq(d.ja:find("同じ町の中の移動", 1, true), nil, "ja: no in-town sentence")
	-- "faster than the expected speed", not a ratio (D-20261126, aom-design)
	T.truthy(d.ja:find("直近12か月の平均で、着く速さが期待速度を上回る町ほど", 1, true), "ja: faster than expected")
	T.truthy(d.ja:find("期待速度の2倍で最大です", 1, true), "ja: the most at twice")
	T.eq(d.ja:find("比が1を超え", 1, true), nil)
	T.eq(d.ja:find("市内と市外で別", 1, true), nil)
	T.truthy(d.en:find("arriving by public transport from another town", 1, true), "en: from another town")
	T.eq(d.en:find("Trips within one town", 1, true), nil, "en: no in-town sentence")
	T.truthy(d.en:find("Towns faster than the expected speed over the last 12 months", 1, true), "en: faster than expected")
	T.eq(d.en:find("ratio", 1, true), nil)
	T.eq(d.en:find("separate for trips in and between towns", 1, true), nil)
	local tip = F.params[1].tooltip
	T.truthy(tip.ja:find("市外から着いた住民を月約10人", 1, true), "ja tooltip")
	T.truthy(tip.ja:find("市内の到着は数えるだけで読みません", 1, true), "ja tooltip: in town counted only")
	T.eq(tip.ja:find("市内／市外ごと", 1, true), nil)
	T.truthy(tip.en:find("arriving from other towns are read per town and month", 1, true), "en tooltip")
	T.eq(tip.en:find("per town, class and month", 1, true), nil)
end)
