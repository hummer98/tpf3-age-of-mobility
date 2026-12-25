-- Pure Lua (no api) part of express_fare: the thresholds by decade, the
-- tiers, a vehicle's lap from its departures, a line's month and the texts
-- made from them. The feature file does the engine reads; everything that
-- decides a number lives here so the tests and later tuning touch one file.
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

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

-- The thresholds by decade (D-20261201-12; the numbers and the express
-- column by D-20261221-10): a line's running speed (the straight line
-- between its stops over the time running, the stops not counted: M.vehicleLap)
-- against a table of its own, apart from the expected speed. The speed is
-- measured without the stops since D-20261221-10: on the game's map the
-- stations lie closer than real ones, so the stops weighed far more than in
-- a real scheduled speed and the rating followed how long the passengers
-- took to board more than the train and the line. The express rises with
-- the ordinary train of the decade and levels off where those stop getting
-- faster (80 from the 1960s); the limited express asks the decade's fastest
-- trains and a good line; the super express a large, well planned project.
-- The numbers are provisional (aom-design: what the decade's trains ran in
-- a flat test, x 0.75 for a real line, a guess from one measured line
-- (EP025), not confirmed; the table "1b" of 2026-12-21): to be tuned from
-- test play, here only. Every place reads them from here (the
-- rating, the line window, the era introduction, the AoM window's table).
-- The same in every cultural region.
--   decade   the first year of the row; a year takes the last row whose
--            decade it has reached (1990 on: the 1980s), a year before the
--            first or none the first row
--   express  the express threshold (km/h, whole)
--   limited  the limited express threshold (km/h, whole)
--   mult     the limited express's fare multiplier
M.DECADES = {
	{ decade = 1900, express = 44, limited = 55, mult = 1.30 },
	{ decade = 1910, express = 49, limited = 60, mult = 1.30 },
	{ decade = 1920, express = 54, limited = 64, mult = 1.30 },
	{ decade = 1930, express = 62, limited = 75, mult = 1.30 },
	{ decade = 1940, express = 70, limited = 85, mult = 1.40 },
	{ decade = 1950, express = 75, limited = 88, mult = 1.40 },
	{ decade = 1960, express = 80, limited = 90, mult = 1.50 },
	{ decade = 1970, express = 80, limited = 92, mult = 1.50 },
	{ decade = 1980, express = 80, limited = 94, mult = 1.60 },
}

-- the tiers (D-20261116-61): at or above the express threshold an
-- "express", at or above the limited express threshold a "limited express"
M.EXPRESS_MULT = 1.15

-- The third tier, "super" (D-20261121-01; 150 by D-20261123-17): a running speed of
-- SUPER_KMH or more, measured as the other two (the straight line between
-- stops over the time running, D-20261221-10), pays SUPER_MULT. Fixed: neither the decade's table nor the
-- region moves it. From
-- SUPER_YEAR on: a fixed year, not read from the vehicles loaded (the
-- official mod's TGV PSE of 1981 at 300 km/h; the year the high-speed race
-- began). Railways only (M.forLine), whatever "Lines rated" says:
-- measured on the straight line, a plane always passes 150 km/h. A line
-- past it before SUPER_YEAR stays a limited express.
M.SUPER_KMH = 150
M.SUPER_MULT = 2.00
M.SUPER_YEAR = 1981

-- a month's sample against the smoothed value: v = a x new + (1 - a) x old
M.SMOOTH = 0.5
-- months a line keeps its last value without a usable sample (a month
-- with every vehicle in a depot, a line being rebuilt) before it loses
-- its tier
M.STALE_MONTHS = 2
-- a vehicle whose newest departure is older than this many of its laps is
-- stuck or waiting somewhere: its departures are not this month's
M.STALE_LAPS = 3

-- the carriers a setting counts (api.type.enum.Carrier names): the table
-- was set with trains in mind, so rail (metro included) by default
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

-- whether the super tier is open in year (M.SUPER_YEAR)
function M.superOpen(year)
	year = tonumber(year)
	return year ~= nil and year >= M.SUPER_YEAR
end

-- the row of M.DECADES for year as { decade, limited, express, mult };
-- the first row for a year
-- before it or none (the game starts in 1900, D-20261124-07), the last from
-- its decade on
function M.decadeRow(year)
	year = tonumber(year)
	local rows = M.DECADES
	local r = rows[1]
	if year and year == year then
		for _, x in ipairs(rows) do
			if year >= x.decade then r = x end
		end
	end
	return { decade = r.decade, limited = r.limited, express = r.express, mult = r.mult }
end

-- every row of M.DECADES as M.decadeRow gives it, in order (the AoM
-- window's table)
function M.decadeRows()
	local out = {}
	for i, x in ipairs(M.DECADES) do out[i] = M.decadeRow(x.decade) end
	return out
end

-- { decade, limited, express, limitedMult, super } (km/h) of year: the
-- decade's row (M.decadeRow); super = SUPER_KMH from SUPER_YEAR on, else
-- nil. The same in every region: no region argument (a caller passing one
-- more is ignored)
function M.thresholds(year)
	local r = M.decadeRow(year)
	return { decade = r.decade, limited = r.limited, express = r.express, limitedMult = r.mult,
		super = M.superOpen(year) and M.SUPER_KMH or nil }
end

-- th's limited express multiplier: its own, else (a th saved without one)
-- its year's row
function M.limitedMultOf(th)
	if type(th) ~= "table" then return M.DECADES[1].mult end
	local m = tonumber(th.limitedMult)
	if m and m > 0 then return m end
	return M.decadeRow(th.year).mult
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

-- One vehicle's lap, from the line it serves:
--   dep       lineStopDepartures as a plain list (the last departure at
--             each stop, game ms)
--   sections  sectionTimes as a plain list (game s; sectionTimes[i] runs
--             from the departure at stop i to the doors opening at the
--             next, the stop not in it, the latest run only: measured by
--             aom-ops, D1, build 40464, 2026-12-21)
--   n         the line's number of stops
--   now       game ms (nil: no stale check)
-- The speed is the sum of the sections, the time running (D-20261221-10):
-- the lap from the departures, with the stops, only tells whether the
-- vehicle has run a whole lap in order and lately, and goes to the log.
-- The newest departure is at stop s; going back from s, every stop was
-- left earlier, back to stop s + 1, left one lap ago less one section. So
-- dep[s] - dep[s + 1] is a lap without section s (s -> s + 1, with the
-- stop at s + 1). That section is added by its share of the sections: lap
-- = span x sum / (sum - sections[s]); the stop at s + 1 is left out of it
-- (the stops of the other n - 1 sections are measured, not estimated).
-- What that leaves out is the stop at s + 1: a freight train waiting
-- there for a full load had its laps read as half the line's (572 s
-- against 1147 s from the frequency, in game 2026-11-16), the same three
-- months running, as it did not leave in between. The vehicle left s + 1
-- at dep[s + 1] and has not left it again, so the lap it is on has lasted
-- now - dep[s + 1] at least: the lap is never taken shorter than that
-- (raised). The stale check is on the lap from the departures. A wait does
-- not lengthen the running time, so raised moves the lap only, not the
-- speed.
-- Returns lap (with the stops, game ms), sectionSum (the time running,
-- game s), newest (the newest departure, game ms),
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

-- km/h of length (m) over a time (game ms); nil when either is unusable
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

-- (lang nil: the logs')
local function pct(m, lang)
	return "+" .. number.percent(round(((tonumber(m) or 1) - 1) * 100), lang)
end
M.pctText = pct

-- the pieces of the line (this feature's run-time texts, core/text.lua):
-- {1} "from → " or "", {2} the limited express threshold, {3} its fare
-- ("+30% → +40%" in a decade it changes),
-- {4} the express threshold, {5} its fare. The values only (N15-N17,
-- 2026-11-26): how the threshold is made (the table by decade) is told
-- once, in the AoM window's rules
M.ERA_TEXT = {
	line = {
		ja = "特急料金の基準 {1}{2}km/h： 走行時の平均速度がこれ以上の路線は特急で運賃 {3}、{4}km/h以上なら急行で {5}。",
		en = "Express fare threshold {1}{2}km/h: lines at or above it in average running speed are limited expresses (fares {3}), from {4}km/h expresses ({5}).",
	},
	-- the super tier's line, a line of its own (D-20261121-01): {1} the
	-- year it opens, {2} its km/h, {3} its fare
	super = {
		ja = "超特急 {1}年から： 走行時の平均速度が {2}km/h以上の鉄道の路線は超特急、運賃 {3}。",
		en = "From {1} there is a super express tier: railway lines at {2}km/h or more in average running speed (fares {3}).",
	},
}

-- M.ERA_TEXT as { key = { ja, en } } for the feature's F.runtimeStrings
function M.runtimeStrings()
	local out = {}
	for k, t in pairs(M.ERA_TEXT) do out["era_" .. k] = t end
	return out
end

-- The era introduction's line for decade: { ja = {lines}, en = {lines} }
-- (and lang's, core/l10n.lua langsOf), empty when neither the limited
-- express threshold (as shown, whole km/h) nor its fare changes that
-- decade (M.DECADES: from the 1990s on the 1980s' row holds, and the line
-- would announce a change that is none). first = true: the save's first
-- introduction, which states the threshold even then, and never with an
-- arrow (a decade before the save is not one the player saw).
-- region: not read (the table is the same in every region); kept first as
-- the other run-time lines take it. The unit sticks to its number and, as
-- in era_and_region's expected speed lines, no space follows 。 or 、: the
-- window wraps with the game's textAutoWrap, and such a space showed as a
-- gap mid-text (integrate2, uifix).
-- The super tier's line on a condition of its own, after the threshold's:
-- the decade it opens in, and a save's first introduction in a later
-- decade (a game started after it).
function M.eraLines(_region, decade, first, lang)
	local langs = l10n.langsOf(lang)
	local out = {}
	for _, l in ipairs(langs) do out[l] = {} end
	local d = tonumber(decade)
	if not d or d ~= d then return out end
	local firstDecade = M.DECADES[1].decade
	d = math.max(firstDecade, math.floor(d / 10) * 10)
	local now = M.thresholds(d)
	local before = d > firstDecade and M.thresholds(d - 10) or nil
	-- whether the decade has a line goes by the limited express's threshold
	-- and rate only: a tuned table whose express alone changes in a decade
	-- (a column of its own since D-20261221-10) shows no line there, as the
	-- line has no arrow for the express (its text is aom-text's); every
	-- decade of today's table moves the limited express
	local same = before and kmh(before.limited) == kmh(now.limited)
	-- the fare can change in a decade the threshold stays (a tuned table):
	-- that decade has its line too, with the fare's arrow in {3}
	local sameFare = before and pct(before.limitedMult) == pct(now.limitedMult)
	local superDecade = math.floor(M.SUPER_YEAR / 10) * 10
	local superLine = d == superDecade or (first == true and d > superDecade)
	local thresholdLine = not (same and sameFare) or first == true
	if not thresholdLine and not superLine then return out end
	-- no arrow in a save's first introduction (spec 3.4): the decade before
	-- was never this game's
	local arrows = before and first ~= true
	local from = (arrows and not same) and (kmh(before.limited) .. " → ") or ""
	for _, l in ipairs(langs) do
		local function tr(k) return text.runtime("express_fare", "era_" .. k, M.ERA_TEXT[k], l) end
		if thresholdLine then
			local fare = pct(now.limitedMult, l)
			if arrows and not sameFare then fare = pct(before.limitedMult, l) .. " → " .. fare end
			out[l][#out[l] + 1] = text.fill(tr("line"), from, kmh(now.limited), fare, kmh(now.express), pct(M.EXPRESS_MULT, l))
		end
		if superLine then out[l][#out[l] + 1] = text.fill(tr("super"), tostring(M.SUPER_YEAR), kmh(M.SUPER_KMH), pct(M.SUPER_MULT, l)) end
	end
	return out
end

------------------------------------------------------------------------
-- the estimate (the line window, while it is open)
------------------------------------------------------------------------

-- The line's speed as it runs now (D-20261118-03): the month's measure
-- (the straight line over the median of its vehicles' last running times)
-- read on the spot, so a player who changes the line or its trains sees
-- where it is heading before the next month's rating. sample: the
-- feature's line sample of now (speed, used: the vehicles counted).
-- Returns { kmh, source = "laps", used }, nil without a speed (no vehicle
-- has run a whole lap yet, unreadable stops). A line none of whose
-- vehicles has run a lap gets no estimate since D-20261221-10: the one
-- from the line's frequency is a lap with the stops, another measure than
-- the rating's (the card then says it is not measured yet). A second
-- argument (the old lap from the frequency) is not read.
function M.estimate(sample)
	if type(sample) ~= "table" then return nil end
	local v = tonumber(sample.speed)
	if v and v > 0 and v == v and v ~= math.huge then
		return { kmh = v, source = "laps", used = tonumber(sample.used) or 0 }
	end
	return nil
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
-- bar's right end is the threshold / this): the express one in proportion,
-- from th's own whole km/h (the mark sits where the number the card shows
-- is; D-20261201-12 3.1) (UI design, the design
-- draft's "3. 路線の窓")
M.BAR_LIMITED = 0.75
-- Once the super tier is open for the line (th of M.forLine), the bar's
-- right end is fixed at this (km/h), still in proportion to the speed, with
-- a third mark at the super threshold (SUPER_KMH / this: 150 at 0.75):
-- the UI design's proposal A, a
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
	local limited, express = tonumber(th.limited) or 0, tonumber(th.express)
	-- a th without its express (none is saved so): the first row's share
	local first = M.DECADES[1]
	local e = (limited > 0 and express) and M.BAR_LIMITED * express / limited or M.BAR_LIMITED * first.express / first.limited
	return limited / M.BAR_LIMITED, { e, M.BAR_LIMITED }
end

local EST_TIER = { super = "line_est_super", limited = "line_est_limited", express = "line_est_express" }
local LINE_TIER = { super = "line_tier_super", limited = "line_tier_limited", express = "line_tier_express" }

-- the estimate's row of the line window (M.lineView), nil without one
-- unrated: the line has no rating yet (not measured), so the note says
-- when the first comes instead of why the two can differ
local function estimateView(est, th, top, tr, fill, unrated)
	if type(est) ~= "table" or not tonumber(est.kmh) then return nil end
	local v = tonumber(est.kmh)
	local tier = M.tier(v, th)
	return {
		label = tr("line_est_label"),
		value = fill(tr("line_speed_value"), kmh(v)),
		tier = tr(EST_TIER[tier] or "line_est_none"),
		note = tr(unrated and "line_est_note_unrated" or "line_est_note"),
		-- where the estimate sits on the bar (0..1 of it, as bar.value)
		mark = top > 0 and math.max(0, math.min(1, v / top)) or 0,
	}
end

-- The line window's card as data, in lang (line.script.lua lays it out,
-- after the UI design: the design draft's "3. 路線の窓・車両の窓", D-20261117-12).
-- info (feature's gui.handleEvent): { rec = the line's record or nil,
-- th = M.thresholds of now, eligible = false for a railway line left out
-- for a light rail vehicle (a kind of line the setting does not rate has no
-- card and does not come here, D-20261224-03),
-- freight = the line carries no passengers,
-- superOk = the line is a railway (the super tier's, M.forLine),
-- est = M.estimate or nil }.
-- tr(key): the feature's string (F.strings via core/text.lua), {n}
-- filled by fill; lang: the language its figures are written in.
-- Returns { title, state = "rated" | "not_measured" | "not_eligible" | "freight",
--   speed, speedTip, tier, fare = { label, tooltip, on },
--   speedName,
--   bar = { value, marks = { express, limited[, super] }, tooltip, est },   -- rated
--   notes = { text ... }, notesTip = the notes' tooltip (not measured),
--   estimate = { label, value, tier, note, mark } (rated, not measured;
--   with info.est) }
function M.lineView(info, tr, fill, lang)
	if type(info) ~= "table" or type(info.th) ~= "table" then return nil end
	-- the super tier only for a railway line, once open: from here on th
	-- says it (M.forLine), for the bar, its marks, the tier and the estimate
	local th = M.forLine(info.th, info.superOk == true)
	local sup = M.superOf(th)
	local top, marks = M.barScale(th)
	local out = { title = tr("line_title"), notes = {} }
	local function note(key, ...) out.notes[#out.notes + 1] = fill(tr(key), ...) end
	-- with the super tier its own line: {1} super, {2} limited, {3}
	-- express
	local thresholds
	if sup then
		thresholds = fill(tr("line_threshold_super"), kmh(sup), kmh(th.limited), kmh(th.express))
	else
		thresholds = fill(tr("line_threshold"), kmh(th.limited), kmh(th.express))
	end
	-- the tooltip of the thresholds: the values, then how they are made
	-- (line_basis takes nothing; line_basis_super {1} the super tier's km/h,
	-- {2} its year: fixed, not the decade's table)
	local thresholdsTip = thresholds .. "\n" .. fill(tr(sup and "line_basis_super" or "line_basis"), kmh(M.SUPER_KMH), tostring(M.SUPER_YEAR))
	if info.eligible == false then
		out.state = "not_eligible"
		note("line_not_eligible_lightrail")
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
	out.fare = { label = pct(m, lang), tooltip = tr("line_fare_tip") .. "\n" .. tr("line_how"), on = tier ~= nil }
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
