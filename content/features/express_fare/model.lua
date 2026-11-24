-- Pure Lua (no api) part of express_fare: the era's reference speed, the
-- tiers, a vehicle's lap from its departures, a line's month and the texts
-- made from them. The feature file does the engine reads; everything that
-- decides a number lives here so the tests and later tuning touch one file.
local psx = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local M = {}

-- line window -> GUI script (fireGuiScriptEvent): the card's data, and
-- GUI script -> line window (fireReactEvent): read again
M.EV_READ = "express_fare.read"
M.EV_TICK = "express_fare.tick"
-- vehicle window -> GUI script: the vehicle's card (the same TICK reads again)
M.EV_VEHICLE = "express_fare.vehicle"

------------------------------------------------------------------------
-- tuning
------------------------------------------------------------------------

-- The reference is the era's private car (D-20261116-61): the speed the
-- expected speed table was drawn up with. That table's intercity column is
-- the car's speed / 7 (the table's generator, made outside the mod,
-- column "same speed car, intercity x 7": 1900 17 km/h horse carriage ...
-- 105 km/h once motorways are commonplace), so x 7 gives the car back, by
-- decade and with the same regional timing (North America, then Europe,
-- then Japan) as the expected speeds. Read from the one table, so the two
-- never drift apart.
M.CAR_SCALE = 7

-- the tiers (D-20261116-61, provisional): at or above EXPRESS_RATIO of the
-- threshold an "express", at or above the threshold a "limited express"
M.EXPRESS_RATIO = 0.8
M.EXPRESS_MULT = 1.15

-- The limited express's fare by the era's car speed (D-20261121-01; the
-- rates a first draft, not measured on a line's books): the car before the
-- setting's factor, so every factor reaches +60% (a table by the threshold
-- in km/h stopped at +40% with a factor of 0.6, and moved with the factor,
-- itself to be settled from the measuring log). below: the car's km/h this
-- row is under (the last row has none: from there on). The car comes in
-- whole km/h from carKmh, so a row's edge is never a hair off.
M.LIMITED_RATES = {
	{ below = 65, mult = 1.30 },
	{ below = 85, mult = 1.40 },
	{ below = 100, mult = 1.50 },
	{ mult = 1.60 },
}

-- The third tier, "super" (D-20261121-01; 150 by D-20261123-17): an average speed with stops of
-- SUPER_KMH or more, measured as the other two (the straight line between
-- stops), pays SUPER_MULT. Fixed: neither the era, the region nor the
-- factor moves it (as the floor, it is a train's speed, not a car's). From
-- SUPER_YEAR on: a fixed year, not read from the vehicles loaded (the
-- official mod's TGV PSE of 1981 at 300 km/h; the year the high-speed race
-- began). Railways only (M.forLine), whatever "Lines rated" says:
-- measured on the straight line, a plane always passes 150 km/h. A line
-- past it before SUPER_YEAR stays a limited express.
M.SUPER_KMH = 150
M.SUPER_MULT = 2.00
M.SUPER_YEAR = 1981

-- The factor on the car's speed. Provisional; the measuring log (straight
-- line and route length) is to decide it (D-20261116-63). 0.8: the speed
-- is measured on the straight line between stops, and a railway's route
-- is about 1.2-1.3 times the straight line between its stations (the
-- detour factor of rail networks), so 1 / 1.25 keeps a train that runs
-- as fast as the car along its own tracks from being judged slower than
-- the car only for its curves. The setting offers 0.6-1.0.
M.DEFAULT_COEF = 0.8

-- The limited express threshold never goes below this (km/h; D-20261117-59).
-- Against the car alone, 1900's threshold is a horse carriage's 17 km/h x
-- 0.8 = 13.6 km/h, which every train of the era beats. Measured in a test
-- game (2026-11-17, 1902): a Mogul 2-6-0 (top speed 75 km/h) on an almost
-- straight line with two stations ran at 54.6 km/h scheduled. That line is
-- meant to be a limited express, but only just: 50 puts it at the low end
-- of the tier (express from 40). The factor applies to the car only, not to
-- this floor: the floor is a train's speed already, not a car's.
M.LIMITED_FLOOR_KMH = 50

-- a month's sample against the smoothed value: v = a x new + (1 - a) x old
M.SMOOTH = 0.5
-- months a line keeps its last value without a usable sample (a month
-- with every vehicle in a depot, a line being rebuilt) before it loses
-- its tier
M.STALE_MONTHS = 2
-- a vehicle whose newest departure is older than this many of its laps is
-- stuck or waiting somewhere: its departures are not this month's
M.STALE_LAPS = 3

-- the carriers a setting counts (api.type.enum.Carrier names): the
-- reference is a car, which a plane always beats and a bus on the same
-- roads hardly can, so rail (metro included) by default
M.MODES = {
	rail = { RAIL = true },
	land = { RAIL = true, TRAM = true, ROAD = true },
	all = { RAIL = true, TRAM = true, ROAD = true, WATER = true, AIR = true, OTHER = true },
}
M.DEFAULT_MODE = "rail"

------------------------------------------------------------------------
-- reference and tiers
------------------------------------------------------------------------

local function round(v)
	return math.floor(v + 0.5)
end
M.round = round

-- the era's car speed (whole km/h) for year and an era_and_region region
-- (nil: Europe)
function M.carKmh(year, region)
	local e = psx.expectedFor(year, type(region) == "string" and region or "europe")
	return round((tonumber(e.intercityKmh) or 0) * M.CAR_SCALE)
end

local function coefOf(coef)
	coef = tonumber(coef)
	if not coef or coef ~= coef or coef <= 0 or coef == math.huge then return M.DEFAULT_COEF end
	return coef
end
M.coefOf = coefOf

-- The factor the player set, read as the core reads it (registry.options
-- on the mod params), for texts made outside the feature's own hooks (the
-- era introduction in era_and_region / aom_window, whose ctx.options are
-- their own). DEFAULT_COEF when the params cannot be read.
function M.currentCoef()
	local ok, v = pcall(function()
		local registry = require "hummer_age_of_mobility::/core/registry.lua"
		local f = require(registry.modulePath("express_fare"))
		local all = api.engine.config.getModParams()
		local opts = registry.options({ f }, type(all) == "table" and all[registry.MOD_ID] or {})
		return opts.express_fare.coef
	end)
	return coefOf(ok and v or nil)
end

-- the limited express's multiplier for the era's car speed (km/h, before
-- the factor; M.LIMITED_RATES). Not a number: the first row's
function M.limitedMult(car)
	car = tonumber(car)
	local rates = M.LIMITED_RATES
	if not car or car ~= car then return rates[1].mult end
	for _, r in ipairs(rates) do
		if r.below == nil or car < r.below then return r.mult end
	end
	return rates[#rates].mult
end

-- whether the super tier is open in year (M.SUPER_YEAR)
function M.superOpen(year)
	year = tonumber(year)
	return year ~= nil and year >= M.SUPER_YEAR
end

-- { car, coef, limited, express, floor, limitedMult, super } (km/h) of
-- year, region and factor: limited = max(LIMITED_FLOOR_KMH, car x coef);
-- floor = true while the floor is the larger (the texts then cannot say
-- "car x factor"); limitedMult by the car (M.limitedMult); super =
-- SUPER_KMH from SUPER_YEAR on, else nil
function M.thresholds(year, region, coef)
	local car = M.carKmh(year, region)
	coef = coefOf(coef)
	local limited = car * coef
	local floor = limited < M.LIMITED_FLOOR_KMH
	if floor then limited = M.LIMITED_FLOOR_KMH end
	return { car = car, coef = coef, limited = limited, express = limited * M.EXPRESS_RATIO, floor = floor,
		limitedMult = M.limitedMult(car), super = M.superOpen(year) and M.SUPER_KMH or nil }
end

-- th's limited express multiplier: its own, else (a th saved before the
-- rates went by era) from its car speed
function M.limitedMultOf(th)
	if type(th) ~= "table" then return M.LIMITED_RATES[1].mult end
	local m = tonumber(th.limitedMult)
	if m and m > 0 then return m end
	return M.limitedMult(th.car)
end

-- th's super threshold (km/h), nil while the tier is not open or not for
-- the line (M.forLine; a th saved before the tier existed has none: the
-- next month's rating writes it)
function M.superOf(th)
	local v = type(th) == "table" and tonumber(th.super) or nil
	return v and v > 0 and v or nil
end

-- th for one line: the same, without super unless rail (the line is a
-- railway, no light rail; D-20261121-01). The one place that says whether
-- the super tier is open and for the line: the tier, the bar's end, its
-- marks and the estimate's tier all read it from the th this returns, so
-- they never disagree (the UI design's proposal, 2026-11-21, 4.)
function M.forLine(th, rail)
	if type(th) ~= "table" then return th end
	if rail == true or th.super == nil then return th end
	local out = {}
	for k, v in pairs(th) do out[k] = v end
	out.super = nil
	return out
end

-- whether th's limited threshold is the floor; a th saved before the floor
-- existed has no flag and is read from its numbers (saved to 0.1 km/h,
-- hence the margin)
function M.isFloor(th)
	if type(th) ~= "table" then return false end
	if th.floor ~= nil then return th.floor == true end
	local car, coef, limited = tonumber(th.car), tonumber(th.coef), tonumber(th.limited)
	return car ~= nil and coef ~= nil and limited ~= nil and car * coef < limited - 0.06
end

-- "super", "limited", "express" or nil, and the fare multiplier (1 for
-- none). The super tier needs th's super: open from SUPER_YEAR, and for a
-- railway only (th of M.forLine)
function M.tier(speed, th)
	speed = tonumber(speed)
	if not speed or type(th) ~= "table" or not tonumber(th.limited) or th.limited <= 0 then return nil, 1 end
	-- a hair under the threshold from floating point must not miss it
	local eps = 1e-9
	local sup = M.superOf(th)
	if sup and speed + eps >= sup then return "super", M.SUPER_MULT end
	if speed + eps >= th.limited then return "limited", M.limitedMultOf(th) end
	if speed + eps >= th.express then return "express", M.EXPRESS_MULT end
	return nil, 1
end

------------------------------------------------------------------------
-- measuring
------------------------------------------------------------------------

-- The straight-line length (m) of one lap: stop 1 -> 2 -> ... -> n -> 1
-- (a line runs in a loop; A, B, C is A -> B -> C -> A). points: a list of
-- { x, y } per stop. nil when fewer than 2 or one is missing.
function M.straightLength(points)
	if type(points) ~= "table" then return nil end
	local n = #points
	if n < 2 then return nil end
	local sum = 0
	for i = 1, n do
		local a, b = points[i], points[i % n + 1]
		local ax, ay = type(a) == "table" and tonumber(a.x), type(a) == "table" and tonumber(a.y)
		local bx, by = type(b) == "table" and tonumber(b.x), type(b) == "table" and tonumber(b.y)
		if not (ax and ay and bx and by) then return nil end
		sum = sum + math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
	end
	return sum
end

-- distance (m) between two points, nil when one is missing
function M.distance(a, b)
	local ax, ay = type(a) == "table" and tonumber(a.x), type(a) == "table" and tonumber(a.y)
	local bx, by = type(b) == "table" and tonumber(b.x), type(b) == "table" and tonumber(b.y)
	if not (ax and ay and bx and by) then return nil end
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- The route length of one section from a vehicle's path, for the log
-- (the factor is to be settled from it, D-20261116-63).
--   edges   the path's edges in order: { len (m), a = { x, y } where the
--           vehicle enters it, b = { x, y } where it leaves it }
--   points  the line's stops ({ x, y } or false)
--   hintTo  the stop the vehicle is thought to head for (1-based, from
--           stopIndex; only breaks a tie)
-- Which section the path is of is taken from the path itself, not from
-- stopIndex: for every section i -> i + 1 the edge starting nearest stop i
-- and, from there on, the edge ending nearest stop i + 1; the section
-- whose two ends lie nearest its stops wins, and only the edges between
-- them count. The path holds more than the section: edges past the stop
-- (Path.endOffset, the alternative terminals) and, while the vehicle has
-- not left yet, maybe the next one: in game a path of 236 edges was
-- counted whole against stopIndex's section, 9227 m for 2499 m of
-- straight line (x3.69, 2026-11-16). Both ends must lie within
-- ROUTE_GAP_MIN m or ROUTE_GAP_SHARE of the straight line of their stops,
-- else the path is not of a whole section (a path found again mid-way).
-- Returns { route, straight, ratio, from, to, first, last, edges, total,
-- startGap, endGap }; or nil, why ("edges", "stops", "off") and, for
-- "off", the nearest candidate.
M.ROUTE_GAP_MIN = 300
M.ROUTE_GAP_SHARE = 0.25

function M.routeSection(edges, points, hintTo)
	if type(edges) ~= "table" or #edges == 0 then return nil, "edges" end
	if type(points) ~= "table" or #points < 2 then return nil, "stops" end
	local count, n = #edges, #points
	for k = 1, count do
		local e = edges[k]
		if type(e) ~= "table" or not tonumber(e.len) or not M.distance(e.a, e.a) or not M.distance(e.b, e.b) then return nil, "edges" end
	end
	local best, bestScore, near, nearScore = nil, nil, nil, nil
	for i = 1, n do
		local j = i % n + 1
		local pi, pj = points[i], points[j]
		local straight = pi and pj and M.distance(pi, pj) or nil
		if straight and straight > 0 then
			local a, ga = nil, nil
			for k = 1, count do
				local d = M.distance(edges[k].a, pi)
				if not ga or d < ga then a, ga = k, d end
			end
			local b, gb = nil, nil
			for k = a, count do
				local d = M.distance(edges[k].b, pj)
				if not gb or d < gb then b, gb = k, d end
			end
			local c = { from = i, to = j, first = a, last = b, startGap = ga, endGap = gb, straight = straight }
			local score = ga + gb
			local tol = math.max(M.ROUTE_GAP_MIN, M.ROUTE_GAP_SHARE * straight)
			local function better(cur, curScore)
				if not cur then return true end
				if score < curScore - 1e-6 then return true end
				return math.abs(score - curScore) <= 1e-6 and j == hintTo and cur.to ~= hintTo
			end
			if ga <= tol and gb <= tol then
				if better(best, bestScore) then best, bestScore = c, score end
			elseif better(near, nearScore) then
				near, nearScore = c, score
			end
		end
	end
	if not best then return nil, near and "off" or "stops", near end
	local route = 0
	for k = best.first, best.last do route = route + tonumber(edges[k].len) end
	best.route, best.ratio = route, route / best.straight
	best.edges, best.total = best.last - best.first + 1, count
	return best
end

-- One vehicle's lap time with stops (game ms), from the line it serves:
--   dep       lineStopDepartures as a plain list (the last departure at
--             each stop, game ms)
--   sections  sectionTimes as a plain list (any unit: only their shares
--             are used)
--   n         the line's number of stops
--   now       game ms (nil: no stale check)
-- The newest departure is at stop s; going back from s, every stop was
-- left earlier, back to stop s + 1, left one lap ago less one section. So
-- dep[s] - dep[s + 1] is a lap without section s (s -> s + 1, with the
-- stop at s + 1). That section is added by its share of the sections: lap
-- = span x sum / (sum - sections[s]). sectionTimes[i] is taken as the
-- section from stop i to i + 1, and whether it holds the stop is not
-- known (2026-11-16): with or without it, the share is close, and the
-- stops of the other n - 1 sections are measured, not estimated.
-- What that leaves out is the stop at s + 1: a freight train waiting
-- there for a full load had its laps read as half the line's (572 s
-- against 1147 s from the frequency, in game 2026-11-16), the same three
-- months running, as it did not leave in between. The vehicle left s + 1
-- at dep[s + 1] and has not left it again, so the lap it is on has lasted
-- now - dep[s + 1] at least: the lap is never taken shorter than that
-- (raised). The stale check is on the lap from the departures.
-- Returns lap, sectionSum, newest (the newest departure, game ms),
-- raised (true when the lap is the one in progress); or nil and why
-- ("stops", "unvisited", "order", "sections", "stale").
function M.vehicleLap(dep, sections, n, now)
	n = tonumber(n)
	if not n or n < 2 or type(dep) ~= "table" or #dep ~= n then return nil, "stops" end
	local s, newest = nil, nil
	for i = 1, n do
		local t = tonumber(dep[i])
		if not t or t <= 0 then return nil, "unvisited" end
		if not newest or t > newest then s, newest = i, t end
	end
	-- back from s every stop was left earlier: else the vehicle skipped
	-- stops, or the line changed under it
	for k = 0, n - 2 do
		local a = (s - 1 - k) % n + 1
		local b = (s - 2 - k) % n + 1
		if not (tonumber(dep[b]) < tonumber(dep[a])) then return nil, "order" end
	end
	if type(sections) ~= "table" or #sections ~= n then return nil, "sections" end
	local sum = 0
	for i = 1, n do
		local v = tonumber(sections[i])
		if not v or v <= 0 or v ~= v or v == math.huge then return nil, "sections" end
		sum = sum + v
	end
	local oldest = tonumber(dep[s % n + 1])
	local span = newest - oldest
	local covered = sum - tonumber(sections[s])
	if span <= 0 or covered <= 0 then return nil, "order" end
	local lap = span * sum / covered
	now = tonumber(now)
	if now and now - newest > M.STALE_LAPS * lap then return nil, "stale" end
	local raised = false
	if now and now - oldest > lap then lap, raised = now - oldest, true end
	return lap, sum, newest, raised
end

function M.median(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	local c = {}
	for i = 1, #list do c[i] = list[i] end
	table.sort(c)
	local n = #c
	if n % 2 == 1 then return c[(n + 1) / 2] end
	return (c[n / 2] + c[n / 2 + 1]) / 2
end

-- km/h of length (m) over a lap (game ms); nil when either is unusable
function M.speedKmh(length, lapMs)
	length, lapMs = tonumber(length), tonumber(lapMs)
	if not length or not lapMs or length <= 0 or lapMs <= 0 then return nil end
	return length / (lapMs / 1000) * 3.6
end

-- Whether a line's sample this month is new: newest is the newest
-- departure of its vehicles counted, raised whether any of their laps is
-- one in progress (vehicleLap), prev last month's record (nd = its
-- newest). No vehicle has left a stop since the last sample and none of
-- the laps grew: the same departures read again, which are not this
-- month's (the smoothing would count them twice).
function M.newSample(prev, newest, raised)
	newest = tonumber(newest)
	local nd = type(prev) == "table" and tonumber(prev.nd) or nil
	if raised or not newest or not nd then return true end
	return newest ~= nd
end

-- A line's saved record after this month:
--   prev    last month's record (nil: none)
--   speed   this month's measured km/h (nil: no usable sample)
--   month   this month's number
--   th      M.thresholds of now, for the line (M.forLine)
-- record: { v = smoothed km/h, raw = this month's (nil without one),
-- at = month of the last sample, tier, m = multiplier }; nil when the line
-- has no value left (never measured, or stale for longer than
-- STALE_MONTHS). A gap longer than that starts the smoothing again.
function M.lineMonth(prev, speed, month, th)
	month = tonumber(month) or 0
	speed = tonumber(speed)
	local pv = type(prev) == "table" and tonumber(prev.v) or nil
	local pat = type(prev) == "table" and tonumber(prev.at) or nil
	local fresh = pv and pat and month - pat <= M.STALE_MONTHS + 1 and month >= pat
	local v, at
	if speed then
		v = fresh and (M.SMOOTH * speed + (1 - M.SMOOTH) * pv) or speed
		at = month
	elseif pv and pat and month - pat <= M.STALE_MONTHS and month >= pat then
		v, at = pv, pat
	else
		return nil
	end
	local tier, m = M.tier(v, th)
	return { v = v, raw = speed, at = at, tier = tier, m = m }
end

------------------------------------------------------------------------
-- texts
------------------------------------------------------------------------

local function kmh(v)
	return string.format("%d", round(tonumber(v) or 0))
end
M.kmhText = kmh

local function pct(m)
	return string.format("+%d%%", round(((tonumber(m) or 1) - 1) * 100))
end
M.pctText = pct

local function coefText(c)
	local s = string.format("%.2f", coefOf(c)):gsub("0+$", ""):gsub("%.$", "")
	return s
end
M.coefText = coefText

-- the pieces of the line (this feature's run-time texts, core/text.lua):
-- {1} "from → " or "", {2} the limited express threshold, {3} its fare
-- ("+30% → +40%" in a decade it changes),
-- {4} the express threshold, {5} its fare, {6} why (floor / car: {1} the
-- car speed, {2} the factor)
M.ERA_TEXT = {
	line = {
		ja = "特急料金の基準 {1}{2}km/h： 停車込みの平均速度がこれ以上の路線は特急、運賃 {3}。{4}km/h以上は急行で {5}。{6}",
		en = "Express fare threshold {1}{2}km/h: lines at or above it in average speed with stops are limited expresses (fares {3}), from {4}km/h expresses ({5}). {6}",
	},
	floor = {
		ja = "車がまだ遅いので、この値は下限です（自家用車の速さ {1}km/h × 係数 {2} がこれを超えると、そちらが基準になります）。",
		en = "Cars are still slow, so these are the floor (once the car speed {1}km/h x factor {2} passes it, that becomes the threshold).",
	},
	car = { ja = "自家用車の速さ {1}km/h × 係数 {2}。", en = "The era's car speed {1}km/h x factor {2}." },
	-- the super tier's line, a line of its own (D-20261121-01): {1} the
	-- year it opens, {2} its km/h, {3} its fare
	super = {
		ja = "超特急 {1}年から： 停車込みの平均速度が {2}km/h以上の鉄道の路線は超特急、運賃 {3}（基準は時代・文化圏・係数で一定）。",
		en = "From {1} there is a super express tier: railway lines at {2}km/h or more in average speed with stops (fares {3}; a threshold that does not change with the era, the cultural region or the factor).",
	},
}

-- M.ERA_TEXT as { key = { ja, en } } for the feature's F.runtimeStrings
function M.runtimeStrings()
	local out = {}
	for k, t in pairs(M.ERA_TEXT) do out["era_" .. k] = t end
	return out
end

-- The era introduction's line for region and decade: { ja = {lines},
-- en = {lines} } (and lang's, core/l10n.lua langsOf), empty when the limited express threshold (as shown,
-- whole km/h) does not change that decade: the car changes where the
-- expected speed between towns does, but while the floor holds (and in
-- the decade the car x factor only reaches it) the threshold stays put,
-- and the line would announce a change that is none. first = true: the
-- save's first introduction, which states the threshold even then (without
-- the arrow), so a game started under the floor learns it. coef: the
-- factor of the setting. The unit sticks to its number and, as in
-- era_and_region's expected speed lines, no space follows 。 or 、: the
-- window wraps with the game's textAutoWrap, and such a space showed as a
-- gap mid-text (integrate2, uifix).
-- The super tier's line on a condition of its own, after the threshold's:
-- the decade it opens in (the same in every region), and a save's first
-- introduction in a later decade (a game started after it). Whether a
-- railway line can get it is not the region's, so it is not by region.
function M.eraLines(region, decade, coef, first, lang)
	local langs = l10n.langsOf(lang)
	local out = {}
	for _, l in ipairs(langs) do out[l] = {} end
	local d = tonumber(decade)
	if not d then return out end
	d = math.max(psx.FIRST_DECADE, math.min(psx.LAST_DECADE, math.floor(d / 10) * 10))
	local now = M.thresholds(d, region, coef)
	local before = d > psx.FIRST_DECADE and M.thresholds(d - 10, region, coef) or nil
	local same = before and kmh(before.limited) == kmh(now.limited)
	-- the limited express's fare goes by the era's car (M.LIMITED_RATES),
	-- so it can change in a decade the threshold stays (under the floor):
	-- that decade has its line too, with the fare's arrow in {3}
	local fare = pct(now.limitedMult)
	local sameFare = before and pct(before.limitedMult) == fare
	local superDecade = math.floor(M.SUPER_YEAR / 10) * 10
	local superLine = d == superDecade or (first == true and d > superDecade)
	local thresholdLine = not (same and sameFare) or first == true
	if not thresholdLine and not superLine then return out end
	local from = (before and not same) and (kmh(before.limited) .. " → ") or ""
	if before and not sameFare then fare = pct(before.limitedMult) .. " → " .. fare end
	local c = coefText(now.coef)
	-- the floor said with its reason: cars are still too slow, and when the
	-- car speed x factor takes over (the same shape as the English,
	-- D-20261119-15). One approved sentence without a space, so its run is
	-- longer than the others; the window wraps it with textAutoWrap
	local whyKey = M.isFloor(now) and "floor" or "car"
	for _, l in ipairs(langs) do
		local function tr(k) return text.runtime("express_fare", "era_" .. k, M.ERA_TEXT[k], l) end
		if thresholdLine then
			local why = text.fill(tr(whyKey), kmh(now.car), c)
			out[l][#out[l] + 1] = text.fill(tr("line"), from, kmh(now.limited), fare, kmh(now.express), pct(M.EXPRESS_MULT), why)
		end
		if superLine then out[l][#out[l] + 1] = text.fill(tr("super"), tostring(M.SUPER_YEAR), kmh(M.SUPER_KMH), pct(M.SUPER_MULT)) end
	end
	return out
end

------------------------------------------------------------------------
-- the estimate (the line window, while it is open)
------------------------------------------------------------------------

-- The line's speed as it runs now (D-20261118-03): the month's measure
-- (the median of its vehicles' last laps) read on the spot, so a player
-- who changes the line or its trains sees where it is heading before the
-- next month's rating. sample: the feature's line sample of now
-- (speed: from the laps, straight: the lap's straight line, m, total: its
-- vehicles); freqLapS: the lap from the line's frequency (game s), for a
-- line none of whose vehicles has run a full lap yet. Returns
-- { kmh, source = "laps" | "frequency", used = vehicles counted }, nil
-- when neither gives a speed (no vehicle, no frequency, unreadable stops).
function M.estimate(sample, freqLapS)
	if type(sample) ~= "table" then return nil end
	local v = tonumber(sample.speed)
	if v and v > 0 and v == v and v ~= math.huge then
		return { kmh = v, source = "laps", used = tonumber(sample.used) or 0 }
	end
	local f = tonumber(freqLapS)
	if not f or (tonumber(sample.total) or 0) <= 0 then return nil end
	v = M.speedKmh(sample.straight, f * 1000)
	if not v or v ~= v or v == math.huge then return nil end
	return { kmh = v, source = "frequency", used = 0 }
end

-- The FloatingLayoutChild h of the estimate's mark for value (0..1 of
-- the bar). h places a child like gravity (0 left, 1 right: x / (W - w)),
-- so value itself puts the mark's middle within a pixel of the value's
-- place on the bar at any width (the bar's margin of 2 and the mark's
-- width of 3, card_ui.css.lua, nearly cancel), and needs no width
function M.markH(value)
	return math.max(0, math.min(1, tonumber(value) or 0))
end

-- where the limited express threshold sits on the line window's bar (the
-- bar's right end is the threshold / this): the express one then sits at
-- BAR_LIMITED x EXPRESS_RATIO (UI design, the design draft's "3. 路線の窓")
M.BAR_LIMITED = 0.75
-- Once the super tier is open for the line (th of M.forLine), the bar's
-- right end is fixed at this (km/h), still in proportion to the speed, with
-- a third mark at the super threshold (SUPER_KMH / this: 150 at 0.75):
-- the UI design's proposal A
-- (ui_design/express_fare_super_card_proposal_20261121.md), a
-- placeholder until the choice is made. Under the old end (limited / 0.75,
-- 112 km/h at most) 150 km/h lay past a full bar. Only M.barScale reads
-- it: another proposal replaces that one function.
M.BAR_SUPER_TOP_KMH = 200

-- the bar's right end (km/h) and its marks (0..1) for th (M.forLine)
function M.barScale(th)
	local sup = M.superOf(th)
	if sup then
		local top = M.BAR_SUPER_TOP_KMH
		return top, { (tonumber(th.express) or 0) / top, (tonumber(th.limited) or 0) / top, sup / top }
	end
	return (tonumber(th.limited) or 0) / M.BAR_LIMITED, { M.BAR_LIMITED * M.EXPRESS_RATIO, M.BAR_LIMITED }
end

-- the estimate's row of the line window (M.lineView), nil without one
-- unrated: the line has no rating yet (not measured), so the note says
-- when the first comes instead of why the two can differ; after the
-- frequency's note when the estimate is from the frequency (a full stop
-- of a Latin text gets a space after it, 。 none)
local function estimateNote(est, tr, unrated)
	local freq = est.source == "frequency"
	if not unrated then return tr(freq and "line_est_note_frequency" or "line_est_note") end
	if not freq then return tr("line_est_note_unrated") end
	local a = tr("line_est_note_frequency")
	return a .. (a:find("[%.!?]$") and " " or "") .. tr("line_est_note_unrated")
end

local EST_TIER = { super = "line_est_super", limited = "line_est_limited", express = "line_est_express" }
local LINE_TIER = { super = "line_tier_super", limited = "line_tier_limited", express = "line_tier_express" }

local function estimateView(est, th, top, tr, fill, unrated)
	if type(est) ~= "table" or not tonumber(est.kmh) then return nil end
	local v = tonumber(est.kmh)
	local tier = M.tier(v, th)
	return {
		label = tr("line_est_label"),
		value = fill(tr("line_speed_value"), kmh(v)),
		tier = tr(EST_TIER[tier] or "line_est_none"),
		note = estimateNote(est, tr, unrated),
		-- where the estimate sits on the bar (0..1 of it, as bar.value)
		mark = top > 0 and math.max(0, math.min(1, v / top)) or 0,
	}
end

-- The line window's card as data, in lang (line.script.lua lays it out,
-- after the UI design: the design draft's "3. 路線の窓・車両の窓", D-20261117-12).
-- info (feature's gui.handleEvent): { rec = the line's record or nil,
-- th = M.thresholds of now, eligible = the line's carrier counts,
-- why = why it does not ("lightrail": a light rail vehicle on a railway
-- line; else the setting), freight = the line carries no passengers,
-- superOk = the line is a railway (the super tier's, M.forLine),
-- est = M.estimate or nil }.
-- tr(key): the feature's string (F.strings via core/text.lua), {n}
-- filled by fill.
-- Returns { title, state = "rated" | "not_measured" | "not_eligible" | "freight",
--   speed, speedTip, tier, fare = { label, tooltip, on },
--   speedName,
--   bar = { value, marks = { express, limited[, super] }, tooltip, est },   -- rated
--   notes = { text ... }, notesTip = the notes' tooltip (not measured),
--   estimate = { label, value, tier, note, mark } (rated, not measured;
--   with info.est) }
function M.lineView(info, tr, fill)
	if type(info) ~= "table" or type(info.th) ~= "table" then return nil end
	-- the super tier only for a railway line, once open: from here on th
	-- says it (M.forLine), for the bar, its marks, the tier and the estimate
	local th = M.forLine(info.th, info.superOk == true)
	local sup = M.superOf(th)
	local top, marks = M.barScale(th)
	local out = { title = tr("line_title"), notes = {} }
	local function note(key, ...) out.notes[#out.notes + 1] = fill(tr(key), ...) end
	-- with the super tier its own line: {1} super, {2} limited, {3}
	-- express (from 1981 the car x factor is past the floor at any factor:
	-- no floor form)
	local thresholds
	if sup then
		thresholds = fill(tr("line_threshold_super"), kmh(sup), kmh(th.limited), kmh(th.express))
	else
		thresholds = fill(tr(M.isFloor(th) and "line_threshold_floor" or "line_threshold"), kmh(th.limited), kmh(th.express), kmh(th.car), coefText(th.coef))
	end
	-- the tooltip of the thresholds: the values, then how they are made.
	-- {1}/{2} the floor, {3}/{4} the super tier's km/h and year (the super
	-- tier is fixed, not the car x factor: a line it is open for has the
	-- sentence that says so, line_basis_super)
	local thresholdsTip = thresholds .. "\n" .. fill(tr(sup and "line_basis_super" or "line_basis"), kmh(M.LIMITED_FLOOR_KMH),
		kmh(M.LIMITED_FLOOR_KMH * M.EXPRESS_RATIO), kmh(M.SUPER_KMH), tostring(M.SUPER_YEAR))
	if info.eligible == false then
		out.state = "not_eligible"
		-- light rail on a railway line has its own note (D-20261121-01);
		-- the setting's note for every other kind
		note(info.why == "lightrail" and "line_not_eligible_lightrail" or "line_not_eligible")
		return out
	end
	-- a freight-only line: only passengers pay the surcharge, so neither
	-- the speed's bar nor the fare's effect means anything for it; the
	-- note alone (the coordinator, after the in-game check 2026-11-17)
	if info.freight == true then
		out.state = "freight"
		note("line_freight")
		return out
	end
	local rec = type(info.rec) == "table" and info.rec or nil
	local v = rec and tonumber(rec.v) or nil
	if not v then
		out.state = "not_measured"
		note("line_not_measured")
		-- the thresholds where the rated card has them: a tooltip (on the
		-- bar there, on this line here)
		out.notesTip = thresholdsTip .. "\n" .. tr("line_how")
		-- the estimate before the first rating too: what the player is to
		-- aim for, the bar coming with the first month's measure
		out.estimate = estimateView(info.est, th, top, tr, fill, true)
		return out
	end
	out.state = "rated"
	local tier, m = M.tier(v, th)
	out.speed = fill(tr("line_speed_value"), kmh(v))
	-- the smoothed value rates the line; this month's measurement in the
	-- tooltip shows a speed-up before the rating catches up
	local raw = tonumber(rec.raw)
	local measured = raw and fill(tr("line_speed"), kmh(v), kmh(raw)) or fill(tr("line_speed_noraw"), kmh(v))
	out.speedTip = measured .. "\n" .. tr("line_speed_how")
	-- what the number is, beside it (it read as the top speed)
	out.speedName = tr("line_speed_name")
	out.tier = tr(LINE_TIER[tier] or "line_tier_none")
	out.fare = { label = pct(m), tooltip = tr("line_fare_tip") .. "\n" .. tr("line_how"), on = tier ~= nil }
	out.bar = {
		value = top > 0 and math.max(0, math.min(1, v / top)) or 0,
		marks = marks,
		tooltip = thresholdsTip,
	}
	out.estimate = estimateView(info.est, th, top, tr, fill)
	if out.estimate then out.bar.est = out.estimate.mark end
	if tier == "super" then
		if round(v - sup) >= 1 then note("line_above_super", kmh(v - sup)) else note("line_at_super") end
	elseif tier == "limited" and sup then
		-- the next tier once it is open for the line, in place of how far
		-- past the limited express's threshold (no row more; the UI
		-- design's proposal, 2.)
		note("line_to_super", tostring(math.max(1, math.ceil(sup - v - 1e-9))))
	elseif tier == "limited" then
		if round(v - th.limited) >= 1 then note("line_above", kmh(v - th.limited)) else note("line_at") end
	elseif tier == "express" then
		note("line_to_limited", tostring(math.max(1, math.ceil(th.limited - v - 1e-9))))
	else
		note("line_to_express", tostring(math.max(1, math.ceil(th.express - v - 1e-9))),
			tostring(math.max(1, math.ceil(th.limited - v - 1e-9))))
	end
	return out
end

-- The vehicle window's card as data (vehicle_eow.script.lua, the design's
-- "3c", D-20261118-03): the rating of the vehicle's line as the line
-- window shows it, under a line naming that line. info:
--   kind     the vehicle's kind counts (setting "Lines rated"); false:
--            no card at all
--   line     the vehicle's line entity, nil when it serves none
--   lineName the line's name
--   view     M.lineView of the line (without the estimate: the line's
--            estimate is the line window's, the train's own last lap is
--            for later)
-- Returns nil (no card), { title, state = "no_line", notes } or the
-- line's view with line = { entity, text }.
function M.vehicleView(info, tr, fill)
	if type(info) ~= "table" or info.kind == false then return nil end
	if info.line == nil then
		return { title = tr("line_title"), state = "no_line", notes = { tr("vehicle_no_line") } }
	end
	local v = info.view
	if type(v) ~= "table" or v.state == "not_eligible" then return nil end
	v.estimate = nil
	if type(v.bar) == "table" then v.bar.est = nil end
	v.line = { entity = info.line, text = fill(tr("vehicle_line"), tostring(info.lineName or "")) }
	return v
end

return M
