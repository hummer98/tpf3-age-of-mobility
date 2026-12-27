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
-- Europe. Anything but a string counts as nil.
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

-- Trip that just ended, from records {t = game ms, n = log name, r = the
-- station / vehicle of a ref log} sorted by t. A record is stamped when its state ends (mechanics probe P4), so the
-- trip starts at the last building record followed by a trip record.
-- Returns secs, rides, lowerBound, parts (M.parts); nil + reason when there
-- is no trip:
--   "empty"       no records
--   "atBuilding"  the log ends at a building (would be the trip before)
-- No departure in the log (it keeps ~1500 s): the trip is longer than the
-- log, counted from the oldest record as "at least" (lowerBound = true),
-- its rides too. Leaving those out would bias towns fast (1-2 in 10
-- transit trips in game).
-- One vehicle's ride now and then comes in two records (9 of 464 rides,
-- 2026-12-27), which counted as a change: records of the same vehicle with
-- nothing between them are one ride.
function M.trip(recs, now, tuning)
	if type(recs) ~= "table" or #recs == 0 then return nil, "empty" end
	if M.BUILDING[recs[#recs].n] then return nil, "atBuilding" end
	local dep, lower = nil, false
	for i = #recs - 1, 1, -1 do
		if M.BUILDING[recs[i].n] and not M.BUILDING[recs[i + 1].n] then dep = recs[i].t break end
	end
	if not dep then dep, lower = recs[1].t, true end
	-- first, last: the records of the first and the last ride
	local rides, first, last = 0, nil, nil
	for i, r in ipairs(recs) do
		-- the oldest record itself may be a ride when the log starts mid-trip
		if r.n == "happiness_vehicle" and (r.t > dep or (lower and r.t >= dep)) then
			local before = last == i - 1 and recs[last].r or nil
			if before == nil or before ~= r.r then rides = rides + 1 end
			first, last = first or i, i
		end
	end
	now = tonumber(now) or 0
	local secs = (now - dep) / 1000
	if secs <= 0 then return nil, "noTime" end
	return secs, rides, lower, M.parts(recs, now, dep, first, last, rides, tuning)
end

-- the seconds the changes add to a trip
function M.penalty(rides, tuning)
	return math.max(0, (tonumber(rides) or 0) - 1) * (tuning or M.TUNING).transferPenalty
end

-- Where a trip's time went, for the AoM window's table: seconds { walk,
-- wait, ride, change }, together the time M.ratio divides by (the trip and
-- its changes' penalty).
--   walk    before the first ride and after the last one, to the arrival
--   wait    at a station before the first ride
--   ride    in a vehicle (a car's record too)
--   change  from the first ride's end to the last one's start, but for the
--           rides between, and the penalty
-- A record's state lasted from the record before it. With no departure in
-- the log the oldest record's own length is not known and counts nothing,
-- as in secs. No ride in the log: all of it is walk.
-- dep: the departure's time; first, last: the records of the first and the
-- last ride.
function M.parts(recs, now, dep, first, last, rides, tuning)
	local p = { walk = 0, wait = 0, ride = 0, change = M.penalty(rides, tuning) }
	if not first then
		p.walk = (now - dep) / 1000
		return p
	end
	local at = dep
	for i, r in ipairs(recs) do
		local t = math.min(r.t, now)
		if t > at then
			local k
			if r.n == "happiness_vehicle" or r.n == "happiness_car" then k = "ride"
			elseif i > last then k = "walk"
			elseif i > first then k = "change"
			else k = r.n == "happiness_station" and "wait" or "walk" end
			p[k] = p[k] + (t - at) / 1000
			at = t
		end
	end
	p.walk = p.walk + (now - at) / 1000
	return p
end

-- effective speed / expected speed of one trip, nil when it cannot be told
function M.ratio(dist, secs, rides, expected, tuning)
	tuning = tuning or M.TUNING
	dist, secs, expected = tonumber(dist), tonumber(secs), tonumber(expected)
	if not dist or not secs or not expected or dist <= 0 or secs <= 0 or expected <= 0 then return nil end
	local r = dist / (secs + M.penalty(rides, tuning)) / expected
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

-- hist: list of {n, r} (count, sum of ratios) per month, newest last (the
-- same months' travel times: M.pushTimes)
function M.push(hist, n, r, tuning)
	tuning = tuning or M.TUNING
	hist = type(hist) == "table" and hist or {}
	-- a build that was never released kept the travel times as a third value,
	-- a table a month: dropped, or it would weigh on the state for a year
	for _, m in ipairs(hist) do
		if type(m) == "table" then m[3] = nil end
	end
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

-- Travel times of rated trips as sums: a plain list, so the saved state
-- stays small. Its own count: samples saved before it have no times.
--   { trips, walk, wait, ride, change, trips without their departure, the
--     time the ratio was divided by }  (seconds)
M.TIMES = 7
function M.addTimes(sum, times)
	sum = type(sum) == "table" and sum or {}
	for i = 1, M.TIMES do sum[i] = (tonumber(sum[i]) or 0) + (tonumber(times[i]) or 0) end
	return sum
end

-- A month's sums in whole seconds, for the history: a fraction would take
-- several times the room of a whole number. The four parts are cut at their running total's rounding, so
-- that they still add up to the rounded total: rounded each by itself, they
-- could leave the ratio's time by two seconds.
function M.wholeTimes(times)
	local function v(i) return tonumber(times[i]) or 0 end
	local out, sum, done = { v(1) }, 0, 0
	for i = 2, 5 do
		sum = sum + v(i)
		local upTo = math.floor(sum + 0.5)
		out[i], done = upTo - done, upTo
	end
	out[6], out[7] = v(6), math.floor(v(7) + 0.5)
	return out
end

-- The history of travel times: one text a town, the months M.push keeps,
-- oldest first, each its sums (M.wholeTimes) with commas between and a ";"
-- after; a month without any is only its ";".
-- A text, not a list a month: the state is one table for the whole mod,
-- copied whole at every sampled arrival, and that costs by the number of
-- its tables and values. The lists more than doubled this feature's share
-- (12 months x 8 a town) and showed in the arrival event's time in game
-- (21 towns, 2026-12-27). So the text is opened at the month's close and
-- by the window only, never on the arrival's path.
local MONTH_TIMES = "^" .. ("(%d+),"):rep(M.TIMES - 1) .. "(%d+)$"

-- the text's months, each still a text; nil when it is broken or none
function M.timeMonths(text)
	if type(text) ~= "string" or (text ~= "" and text:sub(-1) ~= ";") then return nil end
	local out = {}
	for m in text:gmatch("([^;]*);") do
		if m ~= "" and not m:match(MONTH_TIMES) then return nil end
		out[#out + 1] = m
	end
	return out
end

-- The text with one more month (times: M.addTimes' sums, nil for none) and
-- gap empty ones after it, as M.push for the ratios. had: the months the
-- ratios' history held before this one. A text that is broken, or holds
-- another number of months (none at all in a save from before the travel
-- times), starts over with that many empty ones, so the two histories
-- always lose a month together.
function M.pushTimes(text, had, times, gap, tuning)
	tuning = tuning or M.TUNING
	local months = M.timeMonths(text)
	if not months or #months ~= had then
		months = {}
		for i = 1, had do months[i] = "" end
	end
	local month = ""
	if type(times) == "table" then
		local t = M.wholeTimes(times)
		-- (not %d: the game's Lua raises there on a sum that is no number)
		for i = 1, M.TIMES do t[i] = string.format("%.0f", t[i]) end
		month = table.concat(t, ",")
		-- a month that could not be read back would take the others with it
		if not month:match(MONTH_TIMES) then month = "" end
	end
	months[#months + 1] = month
	for _ = 1, gap or 0 do months[#months + 1] = "" end
	return table.concat(months, ";", math.max(1, #months - tuning.months + 1)) .. ";"
end

-- one trip's M.addTimes list
function M.tripTimes(secs, rides, lower, parts, tuning)
	return { 1, parts.walk, parts.wait, parts.ride, parts.change, lower and 1 or 0, secs + M.penalty(rides, tuning) }
end

-- The mean trip over the history (M.pushTimes' text): { n, walk, wait, ride, change, total
-- (their sum), charged (the mean of what the ratios were divided by: the
-- same as total but for the months' rounding), lower (the share of trips without their departure) };
-- nil without any
function M.timeMean(text)
	local s = {}
	for _, m in ipairs(M.timeMonths(text) or {}) do
		local t = { m:match(MONTH_TIMES) }
		if (tonumber(t[1]) or 0) > 0 then M.addTimes(s, t) end
	end
	local n = s[1]
	if not n then return nil end
	return { n = n, walk = s[2] / n, wait = s[3] / n, ride = s[4] / n, change = s[5] / n,
		total = (s[2] + s[3] + s[4] + s[5]) / n, lower = s[6] / n, charged = s[7] / n }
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
