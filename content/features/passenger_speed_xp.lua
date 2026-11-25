-- Door-to-door speed of residents who reach a town by public transport,
-- against the era's expected speed: a designed table by region and decade,
-- in town and between towns (passenger_speed_xp/expected_speed.lua). The
-- better a town's ratio over the last 12 months, the more experience its
-- transit arrivals give (x1.0 - x1.5). Ported from the mechanics probe's
-- P4 (mechanics_probe_1 probe.script.lua, v62-v69), which measured it in
-- game; numbers and the curve are in passenger_speed_xp/model.lua.
-- Only arrivals from other towns (base's tier 1 and 2) are rated: trips
-- within a town stay at x1 and are counted but never sampled
-- (D-20261126-04, model.rated), so the table's in-town column rates
-- nothing.
--
-- Cost (the arrival event is very frequent): every arrival costs one read
-- (SIM_PERSON); a LINES arrival adds an entityExists on the origin (base
-- tells a gone origin by it) and the towns of target and origin through a
-- per-worker cache of building -> town, so 2 reads in steady state. About
-- samplesPerMonth per town, class and month are sampled and read in full
-- (LOG_BOOK, two bounding volumes); each worker starts its one-in-N count
-- at a random offset, so the workers together do not sample their first
-- arrival each. Counts gather in a per-worker buffer and reach the state
-- only with a sample or at a month change, so state round trips stay
-- about as many as the samples ("state writes" in the monthly line).
--
-- Experience goes out with Towns/_debugAddExperience (raw experience, as
-- the mechanics probe D1 used): base's per-source breakdown in the town
-- window does not show it as passenger experience.
--
-- The region is era_and_region's saved one (region.lua current), read once
-- per worker buffer (a month); the GUI reads it every few frames for
-- aom_window. A region switch takes effect at once, not over
-- era_and_region's transition years: the expectation changes only in steps.
--
-- The residents' cars come from the model repository (models with
-- metadata.car, MOD cars included), read once per Lua state; the game
-- script keeps the resulting year table in its state so the GUI (aom_window)
-- shows them in a table of their own. They do not set the expectation.
-- See "residents' cars" below.
--
-- Base's resident happiness rating (delays, waits at stops) stays as it is
-- (D-20261117-24): this feature only adds the reward for fast trips.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local model = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
-- prosperity_xp's multiplier rides on this feature's arrival counts (its
-- extra is added to the speed multiplier here): pure Lua, no api
local prosperity = require "hummer_age_of_mobility::/features/prosperity_xp/model.lua"
-- base's view of an arrival (town, tier, experience): shared with
-- prosperity_xp, which counts arrivals itself only while this is off
local arrivals = require "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "passenger_speed_xp"
F.name = { ja = "速達性で旅客の経験値を増やす", en = "Passenger XP by trip speed" }
F.description = {
	ja = "ほかの町から公共交通で着いた住民の、家から目的地までの速さ（歩く・待つを含み、乗り換え1回につき5分を加算）を、その時代の期待速度（文化圏ごとに10年ごとの表で決まり、高速道路が当たり前になった年代で頭打ちになる。頭打ちになる年代は文化圏で違い、北米・欧州・日本の順）と比べ、直近12か月の比が1を超えた町ほど、その到着の経験値を増やします（バニラの1件あたりの経験値に×1.0〜1.5、月1回）。同じ町の中の移動には、上乗せは付きません（停留所の間が短く、速い車両でも時間はほとんど縮まらないため）。バニラの経験値は町の評価（項目のうち最も低いもの）に応じて0〜1倍（建物のボーナスがあればその分増える）されるので、評価の低い町と到着の少ない町では増分も小さくなります。住民を抜き取って速さを測るので、測れた件数の少ない町は効果が弱まります。",
	en = "Compares the speed of residents arriving by public transport from another town, from home to destination (walking and waiting included, 5 minutes added per change), with the era's expected speed (set by decade in a table per cultural region, levelling off once motorways are commonplace: first in North America, then Europe, then Japan). Towns whose 12-month ratio is above 1 get more experience from those arrivals (vanilla's experience per arrival x1.0-1.5, monthly). Trips within one town earn no trip speed bonus: stops are close together, so a faster vehicle saves hardly any time. Vanilla's experience is scaled 0-1 by the town's rating (its lowest one; more with a building bonus), so towns with a low rating or few arrivals gain little. Speed is measured on sampled residents, so towns with few measured trips get a weaker effect.",
}
F.defaultEnabled = true

-- for measuring the cost: "full" reads every transit arrival to the
-- LOG_BOOK (no sampling, no cap), same formula; compare the game speed
-- (from an external development tool) and the counters of the monthly line between the two
F.params = {
	{
		key = "method",
		name = { ja = "計算方式（開発用）", en = "Method (development)" },
		tooltip = {
			ja = "抜き取り: 町ごとに、市外から着いた住民を月約10人読む（初期設定。市内の到着は数えるだけで読みません）。全数: 市外からの公共交通の到着をすべて LOG_BOOK まで読む（重さの比較用。経験値の式は同じ）。全数は「開発用の試験の機能」がオンのときだけ効きます。",
			en = "Sample: about 10 residents arriving from other towns are read per town and month (default; arrivals within a town are only counted, not read). Full: every transit arrival from another town is read to its LOG_BOOK (to compare the cost; same experience formula). Full works only while \"Development test tools\" is on.",
		},
		values = {
			{ value = "sample", ja = "抜き取り", en = "Sample" },
			{ value = "full", ja = "全数", en = "Full" },
		},
		default = 1,
	},
}

-- "full" is for measuring only: with the development test tools off the
-- setting reads as "sample"
local function fullMethod(ctx)
	return ctx.options.method == "full" and devTests.on(ctx)
end

local EVENT = "OnToArriveAtDestination"
-- log lines over ~1000 characters get cut in game
local LOG_CHUNK = 950
-- failed samples whose LOG_BOOK is logged at the month close (per month in
-- the state, and per worker and month): a few tell a wrong read from a real
-- gap without a line per arrival
local RAW_MAX = 3
-- records of a dump, newest last
local RAW_RECS = 12

local function CT() return api.type.ComponentType end

------------------------------------------------------------------------
-- residents' cars
------------------------------------------------------------------------

-- Base's town cars are vehicle/car/*.mdl; MOD vehicles keep the vehicle/
-- folder too. Only those are opened: getAll lists every model of the game
-- (buildings, trees, ...) and opening each would cost far more.
local CAR_NEEDLE = "vehicle/"
-- per Lua state: rows of model.carRows (false: read, nothing usable) and
-- what the read saw, for the log line
local carRowsRead, carInfo = nil, nil
-- per Lua state: every usable car (model.carEntries; false: none), read
-- with the rows, for the window's table of all cars by decade
local carEntriesRead = nil
-- per worker: the save (state token) and load (load marker stamp) whose
-- state this worker last compared its cars with. A Lua state can outlive a
-- load (see flush), and a switch off / on makes a new token: both sync again.
local carsSyncedKey = nil

-- One model's car data, nil when it is not a car residents drive (no
-- metadata.car: trucks, buses, trains have none).
local function carModel(rep, id, name)
	local ok, m = pcall(function()
		local md = rep.get(id).metadata
		local car = md.car
		if car == nil then return nil end
		local w = tonumber(car.spawnWeight)
		if not w then return nil end
		-- no availability: the game offers the model in every year
		local okA, a = pcall(function() return md.availability end)
		a = okA and a or nil
		return { name = (tostring(name):match("([^/]+)%.mdl$") or tostring(name)), yearFrom = a and tonumber(a.yearFrom) or 0,
			yearTo = a and tonumber(a.yearTo) or 0, topSpeed = tonumber(md.landVehicle.topSpeed), spawnWeight = w }
	end)
	return ok and m or nil
end

-- Reads the residents' cars from api.res.modelRep: list of models for
-- model.carRows, the number of vehicle models looked at, an error text.
local function readCarModels()
	local okR, rep = pcall(function() return api.res.modelRep end)
	if not okR or rep == nil then return {}, 0, "no modelRep" end
	local okA, all = pcall(function() return rep.getAll() end)
	if not okA or all == nil then return {}, 0, "getAll: " .. tostring(all) end
	local entries = {}
	if type(all) == "table" then
		-- id -> file name (dashboard_export reads it the same way)
		for id, name in pairs(all) do entries[#entries + 1] = { id, name } end
	else
		-- a userdata list: names only, ids looked up by name
		for _, name in pairs(engine.vec(all)) do
			if type(name) == "string" and name:find(CAR_NEEDLE, 1, true) then
				local okF, id = pcall(function() return rep.find(name) end)
				if okF and id ~= nil then entries[#entries + 1] = { id, name } end
			end
		end
	end
	local models, looked = {}, 0
	for _, e in ipairs(entries) do
		local name = e[2]
		if type(name) == "string" and name:find(CAR_NEEDLE, 1, true) then
			looked = looked + 1
			local m = carModel(rep, e[1], name)
			if m then models[#models + 1] = m end
		end
	end
	return models, looked, nil
end

-- this Lua state's car rows (nil: the design's fallback table); the first
-- call reads the repository and makes the model use them
local function carRows()
	if carRowsRead == nil then
		local t0 = os.time()
		local ok, models, looked, err = pcall(readCarModels)
		if not ok then models, looked, err = {}, 0, tostring(models) end
		local rows = model.carRows(models)
		carRowsRead = rows or false
		carEntriesRead = model.carEntries(models) or false
		model.useCarEntries(carEntriesRead or nil)
		carInfo = { cars = #models, looked = looked, err = err, secs = os.time() - t0 }
		model.useCars(rows)
	end
	return carRowsRead or nil
end

-- the rows as saved: plain numbers and names, compared as a string (km/h
-- to one decimal: a value saved in single precision compares the same)
local function carKey(rows)
	if not rows then return "fallback" end
	local parts = {}
	for _, r in ipairs(rows) do parts[#parts + 1] = string.format("%d %.1f %s", r.year, r.speed * 3.6, tostring(r.name)) end
	return table.concat(parts, ",")
end

-- the same for the entries (all cars): a save from before they were kept
-- has none, so it is saved again once
local function entriesKey(list)
	if type(list) ~= "table" then return "none" end
	local parts = {}
	for _, c in ipairs(list) do parts[#parts + 1] = string.format("%d %.1f %s", tonumber(c.year) or 0, (tonumber(c.speed) or 0) * 3.6, tostring(c.name)) end
	return table.concat(parts, ",")
end

-- the entries as saved: { name, year, speed } only
local function plainEntries(list)
	if type(list) ~= "table" then return nil end
	local out = {}
	for i, c in ipairs(list) do out[i] = { name = c.name, year = c.year, speed = c.speed } end
	return out
end

-- rows saved in the state, or nil
local function savedRows(s)
	return type(s.cars) == "table" and #s.cars > 0 and s.cars or nil
end

-- this Lua state takes the state's rows instead of reading the repository
local function adoptCars(rows, entries)
	carRowsRead = model.useCars(rows) and model.current or false
	carEntriesRead = model.useCarEntries(entries) and model.currentEntries or false
	carInfo = nil
end

-- id of this load, nil when the marker cannot be read
local function loadStamp()
	local ok, m = pcall(loadMarker.read)
	return ok and type(m) == "table" and m.stamp ~= nil and tostring(m.stamp) or nil
end

-- Puts this state's car rows into s when they differ (a first load, a car
-- MOD added or removed): true when s changed. The line it logs is the one
-- to check in game that the cars were read.
-- Once one worker of a load has saved its read (s.carsStamp = the load's
-- stamp), the others take that instead of reading the repository again.
local function syncCars(ctx, s, stamp)
	if stamp and s.carsStamp == stamp and s.cars ~= nil then
		adoptCars(savedRows(s), s.carEntries)
		return false
	end
	-- a Lua state kept from an earlier load reads again
	carRowsRead = nil
	local rows = carRows()
	-- the read failed (API restricted in this state, ...): the rows another
	-- worker read stay, and this worker rates with them
	if not rows and carInfo and carInfo.err and savedRows(s) then
		adoptCars(savedRows(s), s.carEntries)
		return false
	end
	-- s.cars: rows, false (read, none usable: the fallback) or nil (not
	-- read yet), so the fallback is told once too
	local saved = s.cars
	local savedKey = type(saved) == "table" and carKey(saved) or (saved == false and "fallback" or "none")
	local stampChanged = s.carsStamp ~= stamp
	s.carsStamp = stamp
	local entries = carEntriesRead or nil
	if carKey(rows) == savedKey and entriesKey(entries) == entriesKey(s.carEntries) then return stampChanged end
	s.carEntries = plainEntries(entries)
	s.cars = rows and model.carSpeedTable(rows) or false
	if s.cars then for _, r in ipairs(s.cars) do r.fallback, r.kmh = nil, nil end end
	local list = {}
	for _, r in ipairs(rows or {}) do list[#list + 1] = string.format("%d %.0f %s", r.year, r.kmh, r.name) end
	local info = carInfo or {}
	local head = string.format("residents' cars: %d of %d vehicle models%s%s; ", info.cars or 0, info.looked or 0,
		info.err and (", " .. info.err) or "", (info.secs or 0) > 0 and string.format(", read in %d s", info.secs) or "")
	if rows then
		ctx.log.info((head .. "fastest from (year km/h model): " .. table.concat(list, ", ")):sub(1, LOG_CHUNK))
	else
		ctx.log.warn(head .. "none usable, the design's table is used (1900 17 ... 2000 120 km/h)")
	end
	return true
end

local function monthMs()
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	return y and y > 0 and y / 12 or nil
end

local function monthOf(now)
	local ms = monthMs()
	if not now or not ms then return nil end
	return math.floor(now / ms)
end

local function year()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

------------------------------------------------------------------------
-- per-worker buffer and caches (rebuildable: losing them loses at most the
-- counts since this worker's last flush)
------------------------------------------------------------------------

local buf = nil
-- building -> town, neighbours, the LINES enum (arrivals.lua)
local cache = arrivals.newCache()
-- month this worker last saw closed in the state: update skips the state
-- read until the month changes
local knownClosed = nil

local function newCur()
	-- rh: histogram of ratios before the cap by class ({ i = { 9 bins },
	-- o = ... }); rc: trips the cap cut, by class
	return { counts = {}, samples = {}, stats = {}, raw = {}, rh = {}, rc = {} }
end

-- one measured trip into a histogram (rh / rc of a cur)
local function addRatio(cur, class, raw)
	local bin = model.ratioBin(raw)
	if not bin then return end
	-- a state saved before the histogram has neither table
	cur.rh = type(cur.rh) == "table" and cur.rh or {}
	cur.rc = type(cur.rc) == "table" and cur.rc or {}
	local h = cur.rh[class] or {}
	cur.rh[class] = h
	h[bin] = (h[bin] or 0) + 1
	if raw > model.TUNING.ratioCap then cur.rc[class] = (cur.rc[class] or 0) + 1 end
end

local function newBuf(s, month, peek)
	local steps = {}
	for k, v in pairs(type(s.steps) == "table" and s.steps or {}) do steps[k] = v end
	-- offset: see the cost note at the top
	-- region: era_and_region's, once per buffer (peek copies its slice)
	return { token = s.token, month = month, year = year() or s.year, region = region.current(peek and peek("era_and_region")), steps = steps, seen = {}, taken = {},
		offset = model.offset(), cur = newCur(), pending = false, rawTaken = 0 }
end

local function addStat(st, k, v)
	st[k] = (st[k] or 0) + (v or 1)
end

-- buffer counts into the state's current month. A buffer from a month the
-- state already closed goes into the open month: shifted by a month
-- rather than lost.
local function merge(into, from)
	for town, c in pairs(from.counts) do
		local t = into.counts[town] or { 0, 0, 0 }
		into.counts[town] = t
		for i = 1, 3 do t[i] = (t[i] or 0) + (c[i] or 0) end
	end
	for town, cls in pairs(from.samples) do
		local t = into.samples[town] or {}
		into.samples[town] = t
		for c, a in pairs(cls) do
			local x = t[c] or { 0, 0, 0 }
			t[c] = x
			x[1], x[2], x[3] = x[1] + a[1], x[2] + a[2], (x[3] or 0) + (a[3] or 0)
		end
	end
	for k, v in pairs(from.stats) do addStat(into.stats, k, v) end
	-- a state saved before the dumps existed has no list
	into.raw = type(into.raw) == "table" and into.raw or {}
	if type(from.rh) == "table" then
		into.rh = type(into.rh) == "table" and into.rh or {}
		for c, h in pairs(from.rh) do
			local t = into.rh[c] or {}
			into.rh[c] = t
			for i, v in pairs(h) do t[i] = (t[i] or 0) + v end
		end
	end
	if type(from.rc) == "table" then
		into.rc = type(into.rc) == "table" and into.rc or {}
		for c, v in pairs(from.rc) do into.rc[c] = (into.rc[c] or 0) + v end
	end
	for _, d in ipairs(from.raw or {}) do
		if #into.raw < RAW_MAX then into.raw[#into.raw + 1] = d end
	end
end

-- writes the buffer into the state; a buffer of another save (the Lua
-- state outlived a load) is dropped
local function flush(ctx)
	if not buf or not buf.pending then return end
	local s = ctx.state:get()
	if s.token ~= buf.token then
		-- loaded in the same month: what is buffered cannot be told apart,
		-- so it goes, and the buffer starts over on this save
		buf = newBuf(s, buf.month)
		return
	end
	s.cur = type(s.cur) == "table" and s.cur or newCur()
	addStat(buf.cur.stats, "flushes")
	merge(s.cur, buf.cur)
	ctx.state:set(s)
	-- steps of a month closed after this buffer started
	buf.steps = {}
	for k, v in pairs(s.steps or {}) do buf.steps[k] = v end
	buf.cur, buf.pending = newCur(), false
end

------------------------------------------------------------------------
-- engine reads (each counted, for the reads-per-arrival in the log)
------------------------------------------------------------------------

local comp = arrivals.comp
local function townOf(st, b, checkExists) return arrivals.townOf(cache, st, b, checkExists) end

-- origin for the distance only: in game the slot base reads was -1 for
-- some arrivals home (probe P4), then the other work / shop slot
local function distanceOrigin(sp, from, target)
	if from and from >= 0 and from ~= target then return from end
	local ok, alt = pcall(function()
		local ds = sp.destinations
		local a, b = tonumber(ds[2]), tonumber(ds[3])
		if a and a >= 0 and a ~= target then return a end
		return b
	end)
	alt = ok and tonumber(alt) or nil
	return alt and alt >= 0 and alt ~= target and alt or nil
end

local function posOf(st, e)
	local bv = comp(st, e, CT().BOUNDING_VOLUME)
	local ok, x, y = pcall(function()
		local a, b = bv.bbox.min, bv.bbox.max
		return (a.x + b.x) / 2, (a.y + b.y) / 2
	end)
	if ok and tonumber(x) and tonumber(y) then return { x = x, y = y } end
	return nil
end

-- LOG_BOOK -> records {t, n, r} sorted by time (r: the station / vehicle
-- entity of a ref log); nil when there is none. Second result: the first
-- read error, for the monthly dump.
-- The game runs Lua 5.2 without the 5.1 compatibility functions
-- (table.maxn, math.log10 are nil there; the binary has no "maxn"). A
-- table.maxn here failed inside the pcall, every log read as empty and all
-- samples came out "no trip" (game, 2026-11-15). Hence pairs over the copy:
-- the order does not matter, the records are sorted below.
local function records(st, person)
	local lb = comp(st, person, CT().LOG_BOOK)
	if not lb then return nil end
	local recs, err = {}, nil
	local function add(name, l, ref)
		local ok, e = pcall(function()
			for _, x in pairs(engine.vec(l.times)) do
				local t = tonumber(x)
				if t then recs[#recs + 1] = { t = t, n = name, r = ref } end
			end
		end)
		if not ok then
			addStat(st, "logErrors")
			err = err or (name .. ": " .. tostring(e))
		end
	end
	-- one pcall per name: a missing key that throws must not drop the rest
	for _, n in ipairs(model.LOGS) do
		local ok, l = pcall(function() return lb.name2log[n] end)
		if ok and l then add(n, l) end
	end
	-- a map keyed by station / vehicle entity; pairs worked on it in game
	-- (probe P4). A userdata map would read as no rides: counted.
	local okM, m = pcall(function() return lb.refEntity2name2log end)
	if okM and type(m) == "userdata" then addStat(st, "refMapUserdata") end
	local okR, eR = pcall(function()
		for ref, byName in pairs(m) do
			for _, n in ipairs(model.REFLOGS) do
				local okL, l = pcall(function() return byName[n] end)
				if okL and l then add(n, l, ref) end
			end
		end
	end)
	if not okR and m ~= nil then
		addStat(st, "logErrors")
		err = err or ("refEntity2name2log: " .. tostring(eR))
	end
	table.sort(recs, function(a, b) return a.t < b.t end)
	return recs, err
end

-- one sample's LOG_BOOK in the P4 raw form: name(ref)@seconds before now
local function rawDump(person, reason, recs, now, err)
	local r = {}
	for k = math.max(1, #recs - RAW_RECS + 1), #recs do
		local x = recs[k]
		r[#r + 1] = string.format("%s%s@%.0f", (x.n:gsub("happiness_", "")), x.r and ("(" .. tostring(x.r) .. ")") or "", (x.t - (tonumber(now) or 0)) / 1000)
	end
	return string.format("person %s %s, %d records%s: %s", tostring(person), reason, #recs,
		err and (", read error " .. err:sub(1, 120)) or "", table.concat(r, " "))
end

-- counter of each model.trip reason
local NO_TRIP = { empty = "noTripEmpty", atBuilding = "noTripAtBuilding", noTime = "noTripNoTime" }

-- ratio of one sampled arrival, nil when it cannot be measured
local function measure(st, person, from, target, now, class)
	local a, b = from and posOf(st, from), posOf(st, target)
	if not (a and b) then addStat(st, "noDistance") return nil end
	local recs, err = records(st, person)
	if not recs then addStat(st, "noLog") return nil end
	local secs, rides, lower = model.trip(recs, now)
	-- only the reads that point at a wrong read: a log ending at a building
	-- is a normal shape (P4 saw it in game) and would fill the dumps every
	-- month
	if err or (not secs and rides ~= "atBuilding") then
		local raw = buf.cur.raw
		if buf.rawTaken < RAW_MAX then
			buf.rawTaken = buf.rawTaken + 1
			raw[#raw + 1] = rawDump(person, secs and "read error" or tostring(rides), recs, now, err)
		end
	end
	if not secs then
		addStat(st, "noTrip")
		addStat(st, NO_TRIP[rides] or "noTripOther")
		return nil
	end
	if lower then addStat(st, "lowerBound") end
	if rides > 1 then addStat(st, "changes", rides - 1) end
	local dist = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
	local r, raw = model.ratio(dist, secs, rides, model.expected(buf.year, class, buf.region))
	if r then addRatio(buf.cur, class, raw) end
	return r
end

------------------------------------------------------------------------
-- arrival event
------------------------------------------------------------------------

local function ensureBuf(ctx, month)
	if buf and buf.month == month then return end
	-- an earlier month than the buffer's: an older save was loaded
	if buf and month < buf.month then buf = nil end
	if buf then flush(ctx) end
	buf = newBuf(ctx.state:get(), month, ctx.peek)
	-- neighbours can change with town growth: asked again each month
	arrivals.newMonth(cache, month)
end

local function arrival(ctx, person, now, full)
	local st = buf.cur.stats
	local town, tier, sp, from, target = arrivals.classify(cache, st, person)
	if not town then return end
	local class = model.classOf(tier)
	if not class then return end
	addStat(st, "lines")
	local key = tostring(town)
	local c = buf.cur.counts[key] or { 0, 0, 0 }
	buf.cur.counts[key] = c
	c[tier + 1] = c[tier + 1] + 1
	buf.pending = true
	local skey = key .. class
	local seen = (buf.seen[skey] or 0) + 1
	buf.seen[skey] = seen
	if not full and not model.sampled(seen + buf.offset, buf.steps[skey], buf.taken[skey]) then return end
	buf.taken[skey] = (buf.taken[skey] or 0) + 1
	-- in town is counted only (base's experience, prosperity_xp's extra) and
	-- never measured: its speed earns nothing (D-20261126-04), so its
	-- LOG_BOOK is not read. Its one-in-N still flushes the buffer (true), as
	-- a sample did, so a town with arrivals in town only gets its counts
	-- into the state through the month, not only at its end.
	if not model.rated(class) then return true end
	addStat(st, "sampled")
	local r = measure(st, person, distanceOrigin(sp, from, target), target, now, class)
	if r then
		local t = buf.cur.samples[key] or {}
		buf.cur.samples[key] = t
		local x = t[class] or { 0, 0, 0 }
		t[class] = x
		-- [3]: trips at or above the expected speed, for the summary
		-- (s.last); the multiplier uses the mean ratio only
		x[1], x[2], x[3] = x[1] + 1, x[2] + r, (x[3] or 0) + (r >= 1 and 1 or 0)
	end
	-- true for a failed sample too: its reasons belong in the monthly line
	return true
end

local function handleArrivals(ctx, param)
	local ents = param and param.entities
	local n = 0
	pcall(function() n = #ents end)
	if n == 0 then return end
	local now = engine.gameTime()
	local month = monthOf(now)
	if not month then return end
	ensureBuf(ctx, month)
	-- engine.gameTime: the world and its GAME_TIME
	addStat(buf.cur.stats, "reads", 2)
	local any = false
	local full = fullMethod(ctx)
	for i = 1, n do
		local okE, person = pcall(function() return ents[i] end)
		if okE and person ~= nil and arrival(ctx, person, now, full) then any = true end
	end
	-- the state only with a sample: unsampled counts wait in the buffer
	if any then flush(ctx) end
end

------------------------------------------------------------------------
-- month close: multipliers, experience, log
------------------------------------------------------------------------

local expPerArrival = arrivals.expPerArrival
local xpFactor = arrivals.xpFactor
local developing = arrivals.developing
local sendExperience = arrivals.send

local function fmtRatio(r) return r and string.format("%.2f", r) or "-" end

-- the town list in the monthly line: the towns with most transit arrivals
local LOG_TOWNS = 10

-- Closes the open month into s and returns the experience to send. Nothing
-- is sent here: the caller saves the closed month first, so a failure
-- after sending cannot close (and pay) the same month again.
local function closeMonth(ctx, s, month)
	local cur = type(s.cur) == "table" and s.cur or newCur()
	s.hist = type(s.hist) == "table" and s.hist or {}
	s.carry = type(s.carry) == "table" and s.carry or {}
	local exp, expKnown = expPerArrival()
	local towns = {}
	for _, t in ipairs({ cur.counts, cur.samples, s.hist, s.carry }) do
		for k in pairs(t) do towns[k] = true end
	end
	local keys = {}
	for k in pairs(towns) do keys[#keys + 1] = k end
	table.sort(keys)
	-- breakdown: towns with a multiplier above 1 (the second monthly line)
	local steps, parts, sends, breakdown = {}, {}, {}, {}
	local totalSamples, totalBonus, factorUnknown = 0, 0, false
	-- months with no close at all (the game did not run them, or no worker
	-- updated) go into the history as empty months, so it spans 12 months
	local gap = math.min(model.TUNING.months, math.max(0, month - (tonumber(s.month) or month) - 1))
	-- prosperity_xp's towns (Lv12+), read at the start of this month; its
	-- extra adds to both classes' multipliers (D-20261116-63: the two
	-- bonuses add up, they do not multiply). Off: nothing added.
	local pros = ctx.isOn("prosperity_xp") == true and ctx.peek("prosperity_xp") or nil
	-- the closed month in a few numbers a town, for readers outside the
	-- game script (the telemetry recorder): the same numbers as the two
	-- monthly lines, so a viewer need not read cur / hist. Replaced at
	-- each close, so its size is the towns with arrivals, not the history.
	local summary = { month = tonumber(s.month), year = s.year or year(), towns = {} }
	for _, key in ipairs(keys) do
		local town = tonumber(key)
		if not town or not engine.exists(town) then
			s.hist[key], s.carry[key] = nil, nil
		else
			local h = type(s.hist[key]) == "table" and s.hist[key] or {}
			local smp = cur.samples[key] or {}
			local counts = cur.counts[key] or { 0, 0, 0 }
			-- in town is not rated (model.rated): x1, no ratio, no samples,
			-- and no history kept for it
			local mult, mean, n = { i = 1, o = 1 }, {}, { i = 0, o = 0 }
			h.i = nil
			local any = false
			for _, c in ipairs(model.RATED) do
				local a = smp[c] or { 0, 0 }
				totalSamples = totalSamples + a[1]
				h[c] = model.push(h[c], a[1], a[2])
				for _ = 1, gap do h[c] = model.push(h[c], 0, 0) end
				mean[c], n[c] = model.mean(h[c])
				if n[c] > 0 then any = true end
				mult[c] = model.multiplier(mean[c], n[c])
			end
			-- a town without samples for a year leaves the history
			s.hist[key] = any and h or nil
			local lines = { i = counts[1], o = counts[2] + counts[3] }
			-- both classes: in town's one-in-N paces its flushes (arrival)
			for _, c in ipairs({ "i", "o" }) do steps[key .. c] = model.step(lines[c]) end
			local amount = 0
			local extra = prosperity.extra(pros, key)
			local multIn, multOut = prosperity.combine(mult.i, extra), prosperity.combine(mult.o, extra)
			local above = multIn > 1 or multOut > 1
			local prosText = extra > 0 and string.format(" + prosperity %.2f", extra) or ""
			if above and developing(town) then
				local f, known = xpFactor(town)
				if not known then factorUnknown = true end
				local carried = tonumber(s.carry[key]) or 0
				local b = model.bonus(counts, exp, f, multIn, multOut)
				-- a sent amount is an integer (base adds it as is); the rest
				-- waits for next month so small towns are not rounded away
				amount, s.carry[key] = arrivals.split(b, carried)
				if amount > 0 then sends[#sends + 1] = { town, amount } end
				local baseXp = model.baseXp(counts, exp, f)
				-- a month without arrivals and nothing sent says nothing new
				if amount > 0 or counts[1] + counts[2] + counts[3] > 0 then breakdown[#breakdown + 1] = { baseXp, string.format("%s %d/%d/%d x%.2f/x%.2f%s, xp/arrival %s x factor %.2f%s, base %.1f, bonus %.2f + carry %.2f -> +%d, carry %.2f;",
					engine.nameOf(town), counts[1], counts[2], counts[3], mult.i, mult.o, prosText, tostring(exp), f, known and "" or "?",
					baseXp, b, carried, amount, s.carry[key]) } end
			else
				-- a stopped town keeps its history for a year: named only in
				-- months it had arrivals
				if above and counts[1] + counts[2] + counts[3] > 0 then
					breakdown[#breakdown + 1] = { -1, string.format("%s x%.2f/x%.2f%s, not developing (base gives no xp);", engine.nameOf(town), mult.i, mult.o, prosText) }
				end
				s.carry[key] = nil
			end
			totalBonus = totalBonus + amount
			if counts[1] + counts[2] + counts[3] > 0 or (smp.i and smp.i[1] > 0) or (smp.o and smp.o[1] > 0) then
				local si, so = smp.i or { 0, 0, 0 }, smp.o or { 0, 0, 0 }
				-- c: transit arrivals by tier; n / met / r: this month's
				-- measured trips, those at or above the expected speed and
				-- their ratio sum (in, out); m: multipliers in / out over
				-- the history; p: prosperity_xp's extra; xp: sent
				summary.towns[key] = { c = { counts[1], counts[2], counts[3] }, n = { si[1], so[1] }, met = { si[3] or 0, so[3] or 0 },
					r = { si[2], so[2] }, m = { mult.i, mult.o }, p = extra, xp = amount }
			end
			if any or counts[1] + counts[2] + counts[3] > 0 then
				parts[#parts + 1] = { lines.i + lines.o, string.format("%s in %d/%d %s x%.2f, out %d/%d %s x%.2f%s, +%d;", engine.nameOf(town),
					lines.i, n.i, fmtRatio(mean.i), mult.i, lines.o, n.o, fmtRatio(mean.o), mult.o, prosText, amount) }
			end
		end
	end
	s.steps = steps
	s.cur = newCur()
	s.year = year() or s.year
	-- the monthly line, only when something was measured. Its "in"
	-- columns (and the breakdown's first multiplier) stay for the arrivals
	-- in town: always 0 samples, "-" and x1.00 since D-20261126-04, not a
	-- failed read
	local st = cur.stats or {}
	local arrivals = st.arrivals or 0
	summary.arrivals, summary.transit, summary.sampled, summary.measured = arrivals, st.lines or 0, st.sampled or 0, totalSamples
	summary.bonus, summary.sent = totalBonus, #sends
	s.last = summary
	-- month_summary (the telemetry recorder copies its flat numbers): the
	-- ratios before the cap of this month's measured trips, in town (i) /
	-- out of town (o), and how many the cap cut
	-- (in the month it first runs on a save, trips buffered before the
	-- histogram existed count in measured but in no bin)
	local rh = type(cur.rh) == "table" and cur.rh or {}
	local rc = type(cur.rc) == "table" and cur.rc or {}
	local mv = { measured = totalSamples }
	for _, c in ipairs({ "i", "o" }) do
		local h = type(rh[c]) == "table" and rh[c] or {}
		for i, name in ipairs(model.RATIO_BIN_KEYS) do mv["ratio_" .. c .. "_" .. name] = tonumber(h[i]) or 0 end
		mv["ratio_" .. c .. "_capped"] = tonumber(rc[c]) or 0
	end
	s.month_summary = { month = tonumber(s.month), v = mv }
	-- one line a month while anything was measured: the top towns only, so
	-- it stays one line on a big map
	table.sort(parts, function(a, b) return a[1] > b[1] end)
	local list = {}
	for i = 1, math.min(LOG_TOWNS, #parts) do list[i] = parts[i][2] end
	local detail = string.format("month %s (%s): arrivals %d, transit %d, read %d (lower bound %d, no trip %d [empty %d, at building %d, no time %d], no distance %d, no log %d, log errors %d, changes %d), engine calls %d (%.2f/arrival), state writes %d, exp/arrival %s%s%s, bonus xp %d to %d towns%s | top %d of %d towns (arrivals in/out this month, samples in/out over %d months, ratio, multiplier, xp): %s",
		tostring(month), fullMethod(ctx) and "full" or "sample", arrivals, st.lines or 0, st.sampled or 0, st.lowerBound or 0, st.noTrip or 0,
		st.noTripEmpty or 0, st.noTripAtBuilding or 0, st.noTripNoTime or 0, st.noDistance or 0, st.noLog or 0, st.logErrors or 0,
		st.changes or 0, st.reads or 0, arrivals > 0 and (st.reads or 0) / arrivals or 0, st.flushes or 0, tostring(exp), expKnown and "" or " (default)",
		factorUnknown and ", base xp factor unreadable (x1)" or "", totalBonus, #sends,
		st.refMapUserdata and (", vehicle log map unreadable " .. st.refMapUserdata) or "",
		#list, #parts, model.TUNING.months, table.concat(list, " "))
	-- gated on transit arrivals, not samples: a month with arrivals but no
	-- sample still belongs in a sample / full comparison. In "full" the
	-- state writes grow too (one per event with transit arrivals): the
	-- line's counters tell reads and writes apart.
	ctx.log.over("transit arrivals", st.lines or 0, 0, detail:sub(1, LOG_CHUNK))
	-- How each bonus came out, for the towns with a multiplier above 1 (none
	-- most months on a slow network): arrivals by base tier, the
	-- multipliers, base's experience per arrival and town factor, what base
	-- gave for these arrivals and the bonus with its carry. A bonus of a few
	-- points next to a base of a few dozen is the design (x1.2 on one class
	-- adds a fifth of that class), not a lost count.
	-- As many whole towns as fit (largest base first), and the header counts
	-- those: a town cut in half would read as wrong numbers. Shorter than
	-- LOG_CHUNK: the log's own prefix and label come on top.
	table.sort(breakdown, function(a, b) return a[1] > b[1] end)
	local head = "month %s bonus breakdown, %d of %d towns (arrivals tier 0/1/2, multiplier in/out [+ prosperity], xp/arrival x town factor, what base gave, bonus + carry -> sent, carry left): "
	local budget = LOG_CHUNK - 60 - #string.format(head, tostring(month), 99, 999)
	local blist, used = {}, 0
	for i = 1, #breakdown do
		local t = breakdown[i][2]
		if used + #t + 1 > budget then break end
		blist[#blist + 1] = t
		used = used + #t + 1
	end
	ctx.log.over("bonus towns", #breakdown, 0, string.format(head, tostring(month), #blist, #breakdown) .. table.concat(blist, " "))
	-- the LOG_BOOKs of a few failed samples, one line each
	local raw = type(cur.raw) == "table" and cur.raw or {}
	for i = 1, math.min(RAW_MAX, #raw) do
		ctx.log.over("failed samples logged", i, 0, ("LOG_BOOK " .. tostring(raw[i])):sub(1, LOG_CHUNK))
	end
	return sends
end

------------------------------------------------------------------------
-- hooks
------------------------------------------------------------------------

local function init()
	-- tells a buffer of this save from one a reused Lua state kept from a
	-- save loaded before
	return { token = string.format("%d-%d", os.time(), math.random(1, 1000000000)), cur = newCur(), hist = {}, steps = {}, carry = {} }
end

F.gameScript = {
	events = { EVENT },
	stateVersion = 1,
	init = function(_ctx) return init() end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		local month = monthOf(now)
		if not month then return end
		-- this worker's counts of a month that is over
		if buf and buf.pending and buf.month < month then flush(ctx) end
		if knownClosed == month and carsSyncedKey then return end
		local s = ctx.state:get()
		-- a worker that cannot read the state would log the cars again and
		-- again: it only reads them for its own samples
		local changed = false
		if not ctx.state:broken() then
			local stamp = loadStamp()
			local key = tostring(s.token) .. "/" .. tostring(stamp)
			if key ~= carsSyncedKey then
				carsSyncedKey = key
				changed = syncCars(ctx, s, stamp)
			end
		end
		if knownClosed == month then
			if changed then ctx.state:set(s) end
			return
		end
		if s.month == nil or s.month > month then
			-- first month (a partial one), or an older save: start counting
			s.month = month
			ctx.state:set(s)
		elseif s.month < month then
			local sends = closeMonth(ctx, s, month)
			s.month = month
			ctx.state:set(s)
			for _, x in ipairs(sends) do sendExperience(x[1], x[2]) end
		elseif changed then
			ctx.state:set(s)
		end
		knownClosed = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if id ~= "SimPersonSystem" or name ~= EVENT then return nil end
		handleArrivals(ctx, param)
		return nil
	end,
	-- the experience already given stays; the counts start over when the
	-- feature is switched on again rather than pay a stale month
	onDisable = function(ctx)
		ctx.state:set(init())
		buf, knownClosed, carsSyncedKey = nil, nil, nil
	end,
}

-- GUI: the region and the game script's car rows into this Lua state's
-- model, so aom_window's model.expected / model.carSpeed (year only) show
-- what the game script rates with and the cars it read. Both are read
-- every GUI_CAR_FRAMES frames (they change only with a load or a region
-- setting).
local GUI_CAR_FRAMES = 300
local guiFrames = 0

F.gui = {
	update = function(ctx)
		guiFrames = guiFrames + 1
		if guiFrames % GUI_CAR_FRAMES ~= 1 then return end
		model.useRegion(region.current(ctx.peek and ctx.peek("era_and_region")))
		local s = ctx.gameState and ctx.gameState:get()
		if type(s) ~= "table" then return end
		-- false: the game script found no usable car, it rates with the
		-- fallback; nil: not read yet in this save, what is shown stays
		if s.cars == false then model.useCars(nil) elseif s.cars then model.useCars(s.cars) end
		-- a save from before the entries: none until the game script saves
		-- them, so a list kept from the last save is not shown
		if s.cars ~= nil then model.useCarEntries(s.cars and s.carEntries or nil) end
	end,
}

return F
