-- Pure Lua (no api) part of passenger_speed_xp: the era table, the curve,
-- the trip read from a LOG_BOOK copy and the bookkeeping of the 12-month
-- history. The feature file does the engine reads; everything that decides
-- a number lives here so the tests and later tuning touch one file.
local M = {}

------------------------------------------------------------------------
-- tuning: every coefficient of the feature, in one place
------------------------------------------------------------------------

-- The era's expected speeds (km/h): [region][decade] = { town, intercity },
-- see expected_speed.lua for how the table was drawn up. M.expectedFor
-- reads it; nothing else (cars, roads) goes into the expectation.
M.TABLE = require "hummer_age_of_mobility::/features/passenger_speed_xp/expected_speed.lua"
M.FIRST_DECADE = 1900
M.LAST_DECADE = 2050
-- the window shows 1900..2030 only (the game is taken to end about 2035,
-- D-20261116-68); the 2040s and 2050s rows stay so a longer game keeps
-- its expectation (the same values as the 2030s)
M.SHOWN_LAST_DECADE = 2030

-- era_and_region's region names (era_and_region/region.lua M.REGIONS) ->
-- the table's keys. The table was drawn up with the same three presets
-- (europe, north_america, japan); only the spelling of North America
-- differs. A region missing here or from the table counts as Europe, as
-- era_and_region's own default (region.lua M.DEFAULT) does.
M.REGION_KEYS = { europe = "europe", north_america = "northAmerica", japan = "japan" }
M.DEFAULT_REGION = "europe"

-- The residents' own cars, shown in a table of their own in aom_window's
-- speed tab (they do not set the expectation: M.TABLE does). Base's town cars are the
-- models with metadata.car (spawnWeight, arrivalDelay); build 40444 has 46
-- of them in base/content/vehicle/car (coaches 17-20 km/h from 1900, the
-- Model T 30 from 1915, ... 120 km/h from 2002). The game script reads
-- them from the model repository (MOD cars too) into M.carRows; this table
-- is the design's figures, used when that read finds nothing.
-- kmh only: speed (m/s) is filled in below.
M.CAR_FALLBACK = {
	{ year = 1900, kmh = 17 },
	{ year = 1915, kmh = 30 },
	{ year = 1930, kmh = 50 },
	{ year = 1960, kmh = 87 },
	{ year = 1980, kmh = 100 },
	{ year = 2000, kmh = 120 },
}
for _, r in ipairs(M.CAR_FALLBACK) do r.speed = r.kmh / 3.6 end

-- Cars rarer than this in base's town traffic are collector pieces (the
-- DeLorean 0.0001, the Duesenberg oldtimer 0.01) and do not set what
-- residents drive; base's rarest everyday cars are 0.2.
M.MIN_SPAWN_WEIGHT = 0.1

M.TUNING = {
	-- effective trip time = trip time + changes x this (game seconds; the
	-- design's "5 minutes", the same in every era)
	transferPenalty = 300,
	-- one odd trip (a log gap, a lucky timing) must not carry a small town:
	-- a trip's ratio counts at most this much
	ratioCap = 4,
	-- curve: ratio <= 1 -> x1, ratio >= ratioFull -> maxMultiplier, linear
	-- in between (shape provisional)
	ratioFull = 2,
	maxMultiplier = 1.5,
	-- months in the average, and the samples over them that give the full
	-- effect: fewer pull the multiplier towards x1 in proportion
	months = 12,
	fullWeightSamples = 40,
	-- sampling, per town and class (in / out of town): about this many a
	-- month; one in N, N from last month's arrivals of that town and class
	samplesPerMonth = 10,
	-- one in N while last month's count is unknown (new town, first month)
	defaultStep = 4,
	-- per worker, key and month: caps the extra reads if traffic jumps
	maxSamplesPerWorker = 10,
	-- base's experience per arrival when its config cannot be read:
	-- arrivals.lua EXP_PER_ARRIVAL_DEFAULT (shared with prosperity_xp)
}

------------------------------------------------------------------------
-- expected speed
------------------------------------------------------------------------

-- class of base's arrival tier (town_growth.script.tl): same town = 0 is
-- "in" town, neighbour = 1 and further = 2 are "out" of town
function M.classOf(tier)
	if tier == 0 then return "i" end
	if tier == 1 or tier == 2 then return "o" end
	return nil
end

-- Classes whose speed is rated (sampled, kept in the history, given a
-- multiplier). In town is not (D-20261126-04): trips within a town leave
-- little choice of speed (fast trams spread noise, stops are close), so
-- its arrivals stay at x1 and are only counted (prosperity_xp's extra
-- still applies to them). The in-town column of M.TABLE stays but rates
-- nothing.
M.RATED = { "o" }
local RATED = { o = true }
function M.rated(class)
	return RATED[class] == true
end

-- Car speed table from the models residents drive: models is a list of
-- { name, yearFrom, yearTo, topSpeed (m/s), spawnWeight } (yearTo 0 or nil:
-- no end, as in base's availability). Returns rows { year, speed (m/s),
-- kmh, name } sorted by year, one row each time the fastest available car
-- changes speed (name: the car that set it); nil when no model is usable.
-- Years with no car at all keep the speed before them.
function M.carRows(models)
	if type(models) ~= "table" then return nil end
	local cars, years = {}, {}
	for _, m in ipairs(models) do
		local top, from = tonumber(type(m) == "table" and m.topSpeed), tonumber(type(m) == "table" and m.yearFrom) or 0
		local to, w = tonumber(m and m.yearTo) or 0, tonumber(m and m.spawnWeight)
		if top and top > 0 and top < math.huge and (w == nil or w >= M.MIN_SPAWN_WEIGHT) and (to <= 0 or to > from) then
			cars[#cars + 1] = { name = tostring(m.name or "?"), from = from, to = to, top = top }
			years[from] = true
			if to > 0 then years[to] = true end
		end
	end
	if #cars == 0 then return nil end
	-- the earlier car first among equals: it set that speed
	table.sort(cars, function(a, b) if a.from ~= b.from then return a.from < b.from end return a.name < b.name end)
	local list = {}
	for y in pairs(years) do list[#list + 1] = y end
	table.sort(list)
	local rows, last = {}, nil
	for _, y in ipairs(list) do
		local best = nil
		for _, c in ipairs(cars) do
			if c.from <= y and (c.to <= 0 or y < c.to) and (not best or c.top > best.top + 1e-6) then best = c end
		end
		if best and (not last or math.abs(best.top - last.speed) > 1e-6) then
			last = { year = y, speed = best.top, kmh = best.top * 3.6, name = best.name }
			rows[#rows + 1] = last
		end
	end
	return rows
end

-- Every car residents drive, for aom_window's table of the cars by decade
-- (decision 2026-11-16: all cars of a decade, not only the fastest).
-- models as for M.carRows, kept by the same test (a top speed, spawnWeight
-- >= M.MIN_SPAWN_WEIGHT or none, sold for some year). Returns a list
-- { name, year (yearFrom, 0: always), speed (m/s) } sorted by year, then
-- fastest first, then name; nil when no model is usable.
local function carOrder(a, b)
	if a.year ~= b.year then return a.year < b.year end
	if math.abs(a.speed - b.speed) > 1e-6 then return a.speed > b.speed end
	return a.name < b.name
end

function M.carEntries(models)
	if type(models) ~= "table" then return nil end
	local out = {}
	for _, m in ipairs(models) do
		if type(m) ~= "table" then m = {} end
		local top, from = tonumber(m.topSpeed), tonumber(m.yearFrom) or 0
		local to, w = tonumber(m.yearTo) or 0, tonumber(m.spawnWeight)
		if top and top > 0 and top < math.huge and (w == nil or w >= M.MIN_SPAWN_WEIGHT) and (to <= 0 or to > from) then
			out[#out + 1] = { name = tostring(m.name or "?"), year = from, speed = top }
		end
	end
	if #out == 0 then return nil end
	table.sort(out, carOrder)
	return out
end

-- car entries as saved in the state, checked: nil when unusable
local function validEntries(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	for _, c in ipairs(list) do
		if type(c) ~= "table" or not tonumber(c.year) or not tonumber(c.speed) or tonumber(c.speed) <= 0 then return nil end
	end
	return list
end

-- The entries this Lua state shows (set like M.current; nil: not read)
M.currentEntries = nil

function M.useCarEntries(list)
	M.currentEntries = validEntries(list)
	return M.currentEntries ~= nil
end

-- The cars by the decade they appear in: { { decade, cars = { { name,
-- year, kmh }, ... } }, ... } for the decades given (ascending), only those
-- with a car. A car before the first decade (yearFrom 0 or earlier) counts
-- for the first, one after the last for the last, so none is left out.
-- list: entries of M.carEntries; nil -> M.currentEntries. nil when there
-- are none (not read, or only the design's fallback figures).
function M.carsByDecade(decades, list)
	list = validEntries(list) or M.currentEntries
	if not list or type(decades) ~= "table" or #decades == 0 then return nil end
	local first, last = tonumber(decades[1]), tonumber(decades[#decades])
	local by = {}
	for _, c in ipairs(list) do
		local y = tonumber(c.year)
		local d = math.floor(y / 10) * 10
		if d < first then d = first elseif d > last then d = last end
		by[d] = by[d] or {}
		by[d][#by[d] + 1] = { name = c.name ~= nil and tostring(c.name) or "?", year = y, speed = tonumber(c.speed) }
	end
	-- in the entries' order even when a saved list was not sorted
	for _, cars in pairs(by) do
		table.sort(cars, carOrder)
		for _, c in ipairs(cars) do c.kmh, c.speed = c.speed * 3.6, nil end
	end
	local out = {}
	for _, d in ipairs(decades) do
		d = tonumber(d)
		if d and by[d] then out[#out + 1] = { decade = d, cars = by[d] }; by[d] = nil end
	end
	return #out > 0 and out or nil
end

-- Car rows as saved in the state (plain tables), checked: nil when unusable
local function validRows(rows)
	if type(rows) ~= "table" or #rows == 0 then return nil end
	for _, r in ipairs(rows) do
		if type(r) ~= "table" or not tonumber(r.year) or not tonumber(r.speed) or tonumber(r.speed) <= 0 then return nil end
	end
	return rows
end

-- The car rows this Lua state uses when a caller passes none: set by the
-- feature (game script: read from the model repository; GUI: from the
-- game script's state), so aom_window's calls with a year only show the
-- same numbers the game script rates with.
M.current = nil

function M.useCars(rows)
	M.current = validRows(rows)
	return M.current ~= nil
end

local function carsOr(cars)
	return validRows(cars) or M.current or M.CAR_FALLBACK
end

-- Top speed (m/s) of the residents' fastest car in year, and its row
-- ({ year, speed, kmh, name }; name nil in the fallback table).
-- cars: rows of M.carRows; nil -> M.current, else the design's figures.
function M.carSpeed(year, cars)
	local rows = carsOr(cars)
	year = tonumber(year) or 0
	local row = rows[1]
	for _, r in ipairs(rows) do
		if year >= tonumber(r.year) then row = r end
	end
	return tonumber(row.speed), row
end

-- The car table as shown to players: a copy of the rows in use, each
-- { year, kmh, speed (m/s), name (nil in the fallback), fallback }.
function M.carSpeedTable(cars)
	local rows = carsOr(cars)
	local fallback = rows == M.CAR_FALLBACK
	local out = {}
	for i, r in ipairs(rows) do
		local v = tonumber(r.speed)
		out[i] = { year = tonumber(r.year), speed = v, kmh = v * 3.6, name = r.name, fallback = fallback }
	end
	return out
end

-- The region this Lua state uses when a caller passes none: set by the
-- feature from era_and_region's saved region (game script: per buffer;
-- GUI: every few frames), so aom_window's calls with a year only show the
-- numbers the game script rates with. nil: the default region.
M.region = nil

-- an era_and_region region (or a table key) -> the table's key; anything
-- unknown -> M.DEFAULT_REGION
function M.regionKey(region)
	if type(region) ~= "string" then return M.DEFAULT_REGION end
	local key = M.REGION_KEYS[region] or region
	if type(M.TABLE) == "table" and type(M.TABLE[key]) == "table" then return key end
	return M.DEFAULT_REGION
end

-- region: an era_and_region name; returns the table key in use
function M.useRegion(region)
	M.region = region ~= nil and M.regionKey(region) or nil
	return M.region or M.DEFAULT_REGION
end

-- the table's decade of a year: 1987 -> 1980; before the first decade the
-- first, after the last the last, no year the first
function M.decadeOf(year)
	local y = tonumber(year)
	if not y or y ~= y then return M.FIRST_DECADE end
	local d = math.floor(y / 10) * 10
	return math.max(M.FIRST_DECADE, math.min(M.LAST_DECADE, d))
end

-- The expected speeds of a year (m/s unless *Kmh):
--   year, decade, region (the table's key)
--   town, intercity        the expected speeds
--   townKmh, intercityKmh  the same in km/h (the table's values)
-- region: an era_and_region name; nil -> M.region (see M.useRegion), else
-- Europe. Any other argument (old callers passed car rows) is ignored.
function M.expectedFor(year, region)
	local key = M.regionKey(type(region) == "string" and region or M.region)
	local decade = M.decadeOf(year)
	-- a decade missing from the table (a hand edit) takes the one before,
	-- then Europe's: aom_window calls this without pcall
	local row = nil
	for _, k in ipairs({ key, M.DEFAULT_REGION }) do
		local rows = M.TABLE[k]
		for d = decade, M.FIRST_DECADE, -10 do
			row = type(rows) == "table" and rows[d] or nil
			if type(row) == "table" and tonumber(row.town) and tonumber(row.intercity) then break end
			row = nil
		end
		if row then break end
	end
	row = row or { town = 0, intercity = 0 }
	local town, intercity = tonumber(row.town), tonumber(row.intercity)
	return { year = tonumber(year), decade = decade, region = key,
		town = town / 3.6, intercity = intercity / 3.6, townKmh = town, intercityKmh = intercity }
end

-- expected speed (m/s) in year for class "i" (in town) / "o" (between
-- towns), from the table (see M.expectedFor)
function M.expected(year, class, region)
	local e = M.expectedFor(year, region)
	if class == "i" then return e.town end
	return e.intercity
end

-- M.expectedFor of every shown decade (FIRST_DECADE..SHOWN_LAST_DECADE),
-- for one region (nil: as M.expectedFor): the era table of the window
function M.expectedTable(region)
	local out = {}
	for d = M.FIRST_DECADE, M.SHOWN_LAST_DECADE, 10 do
		out[#out + 1] = M.expectedFor(d, type(region) == "string" and region or nil)
	end
	return out
end

------------------------------------------------------------------------
-- the trip from the LOG_BOOK
------------------------------------------------------------------------

M.LOGS = { "happiness_walk", "happiness_car", "happiness_residential", "happiness_commercial", "happiness_industrial" }
M.REFLOGS = { "happiness_station", "happiness_vehicle" }
M.BUILDING = { happiness_residential = true, happiness_commercial = true, happiness_industrial = true }

-- Trip that just ended, from records {t = game ms, n = log name} sorted by
-- t. A record is stamped when its state ends (mechanics probe P4), so the
-- trip starts at the last building record followed by a trip record.
-- Returns secs, rides, lowerBound; nil + reason when there is no trip:
--   "empty"       no records
--   "atBuilding"  the log ends at a building (would be the trip before)
-- No departure in the log (it keeps ~1500 s): the trip is longer than the
-- log, counted from the oldest record as "at least" (lowerBound = true),
-- its rides too. Leaving those out would bias towns fast (1-2 in 10
-- transit trips in game).
function M.trip(recs, now)
	if type(recs) ~= "table" or #recs == 0 then return nil, "empty" end
	if M.BUILDING[recs[#recs].n] then return nil, "atBuilding" end
	local dep, lower = nil, false
	for i = #recs - 1, 1, -1 do
		if M.BUILDING[recs[i].n] and not M.BUILDING[recs[i + 1].n] then dep = recs[i].t break end
	end
	if not dep then dep, lower = recs[1].t, true end
	local rides = 0
	for _, r in ipairs(recs) do
		-- the oldest record itself may be a ride when the log starts mid-trip
		if r.n == "happiness_vehicle" and (r.t > dep or (lower and r.t >= dep)) then rides = rides + 1 end
	end
	local secs = ((tonumber(now) or 0) - dep) / 1000
	if secs <= 0 then return nil, "noTime" end
	return secs, rides, lower
end

-- effective speed / expected speed of one trip, nil when it cannot be told
function M.ratio(dist, secs, rides, expected, tuning)
	tuning = tuning or M.TUNING
	dist, secs, expected = tonumber(dist), tonumber(secs), tonumber(expected)
	if not dist or not secs or not expected or dist <= 0 or secs <= 0 or expected <= 0 then return nil end
	local changes = math.max(0, (tonumber(rides) or 0) - 1)
	local r = dist / (secs + changes * tuning.transferPenalty) / expected
	-- second value: the ratio before the cap, for the month's histogram only
	return math.min(r, tuning.ratioCap), r
end

-- Histogram of the ratios before the cap, kept to decide the shape of the
-- multiplier's curve from game data (where trips really fall, how many the
-- cap cuts). RATIO_BINS: upper bounds (exclusive) of bins 1..8, bin 9 is
-- 8 and above; RATIO_BIN_KEYS: their names in the month summary.
M.RATIO_BINS = { 0.5, 1, 1.5, 2, 3, 4, 6, 8 }
M.RATIO_BIN_KEYS = { "lt05", "05_1", "1_15", "15_2", "2_3", "3_4", "4_6", "6_8", "ge8" }

-- bin index of a raw ratio; nil for nil / NaN / a negative value (not a trip)
function M.ratioBin(r)
	r = tonumber(r)
	if not r or r ~= r or r < 0 then return nil end
	for i, b in ipairs(M.RATIO_BINS) do
		if r < b then return i end
	end
	return #M.RATIO_BINS + 1
end

------------------------------------------------------------------------
-- sampling
------------------------------------------------------------------------

-- one in N next month from this month's count of a town and class
function M.step(count, tuning)
	tuning = tuning or M.TUNING
	count = tonumber(count) or 0
	if count <= 0 then return nil end
	return math.max(1, math.floor(count / tuning.samplesPerMonth + 0.5))
end

-- Where a worker's one-in-N count starts. With every worker sampling its
-- own first arrival, ~18 workers would sample ~18 more per key and month
-- than the step asks for (review 2026-11-15).
-- Each worker's Lua state seeds once: with the default seed every worker
-- would draw the same offset. A fresh table's address differs per state.
local seeded = false
function M.offset()
	if not seeded then
		seeded = true
		local addr = tonumber((tostring({}):match("0x(%x+)") or "0"), 16) or 0
		math.randomseed((os.time() + addr) % 2147483647)
	end
	return math.random(0, 1000000)
end

-- seen: this worker's count for the key this month (1 = first), plus the
-- worker's offset
function M.sampled(seen, step, taken, tuning)
	tuning = tuning or M.TUNING
	if (taken or 0) >= tuning.maxSamplesPerWorker then return false end
	step = step or tuning.defaultStep
	return (seen - 1) % step == 0
end

------------------------------------------------------------------------
-- history, multiplier, experience
------------------------------------------------------------------------

-- hist: list of {n, r} (count, sum of ratios) per month, newest last
function M.push(hist, n, r, tuning)
	tuning = tuning or M.TUNING
	hist = type(hist) == "table" and hist or {}
	hist[#hist + 1] = { n or 0, r or 0 }
	while #hist > tuning.months do table.remove(hist, 1) end
	return hist
end

-- mean ratio and count over the history; nil mean without samples
function M.mean(hist)
	local n, r = 0, 0
	for _, m in ipairs(type(hist) == "table" and hist or {}) do
		n, r = n + (tonumber(m[1]) or 0), r + (tonumber(m[2]) or 0)
	end
	if n <= 0 then return nil, 0 end
	return r / n, n
end

-- multiplier from the mean ratio and its sample count
function M.multiplier(ratio, n, tuning)
	tuning = tuning or M.TUNING
	ratio, n = tonumber(ratio), tonumber(n) or 0
	if not ratio or n <= 0 then return 1 end
	local x = (ratio - 1) / (tuning.ratioFull - 1)
	x = math.max(0, math.min(1, x))
	local weight = math.min(1, n / tuning.fullWeightSamples)
	return 1 + (tuning.maxMultiplier - 1) * x * weight
end

-- Extra experience for one town and month: base gives each LINES arrival
-- expPerArrival x 2^tier x xpFactor (town_growth.script.tl addExperience);
-- the bonus is that times (multiplier of the arrival's class - 1).
-- counts: {[1] = tier 0, [2] = tier 1, [3] = tier 2}
-- What base itself gave for the same arrivals (multiplier 1 on every
-- tier, before base's random rounding): the monthly breakdown line puts the
-- bonus next to it, so a small bonus can be told from a wrong one.
function M.baseXp(counts, expPerArrival, xpFactor)
	if type(counts) ~= "table" then return 0 end
	local total = 0
	for tier = 0, 2 do
		total = total + (tonumber(counts[tier + 1]) or 0) * expPerArrival * (2 ^ tier) * xpFactor
	end
	return total
end

function M.bonus(counts, expPerArrival, xpFactor, multIn, multOut)
	if type(counts) ~= "table" then return 0 end
	local total = 0
	for tier = 0, 2 do
		local c = tonumber(counts[tier + 1]) or 0
		local m = tier == 0 and multIn or multOut
		total = total + c * expPerArrival * (2 ^ tier) * xpFactor * ((tonumber(m) or 1) - 1)
	end
	return math.max(0, total)
end

return M
