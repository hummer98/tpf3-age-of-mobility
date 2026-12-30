-- The company's records and milestones (the extra editions, 0.11.0): the
-- top speed one of its trains has reached and the highest average running
-- speed one of its railway lines has been rated with, and the first
-- express, limited express, super express, 100, 200 and 300 km/h. Pure (no
-- api): company_look.lua reads the trains, aom_window.lua keeps the table
-- in its slice (s.company), extras.lua and the statistics tab show it.
--
-- The table (all of it saved; nothing in it leans on an entity that may be
-- sold, but the runs' ids):
--   speed, service  the two records: { kmh, y, m, d, line, model, mu, name };
--                   speed also from, to: the stations the train was
--                   between, by their names of then (both or none: they
--                   could not be told, or the save is from before them)
--   marks           { [key] = the same fields, n (the order they were
--                   decided in), skipped (passed over: no edition, no
--                   button) }
--   runs            { [train id] = the same fields, since (game ms) }: a
--                   train that has reached a milestone not decided yet and
--                   has not stopped, kept so that a save in the middle of
--                   the run decides it all the same
--   rated           the month of the last rating taken in (M.rate)
--   n               milestones decided
--   look            what the reading costs, for the readout
--                   (company_look.lua)
-- line: the line's name, nil for a train on none; model: the .mdl whose
-- picture stands for the train, mu: the multiple unit's file (nil: none),
-- name: the train's name as it was in the language of then.
local M = {}

-- the milestones of a kind, the highest first
M.TIERS = { "super", "limited", "express" }
M.SPEEDS = { "speed300", "speed200", "speed100" }
M.KMH = { speed100 = 100, speed200 = 200, speed300 = 300 }
-- every key, a tier before a speed (two of one day open in this order)
M.ORDER = { "express", "limited", "super", "speed100", "speed200", "speed300" }
-- default days a run may last before it is decided without a stop
M.RUN_DAYS = 60
-- runs kept at once: the fastest (every train of a big fleet may pass
-- 100 km/h before the first one stops); company_look.lua follows no more
M.MAX_RUNS = 15

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

-- m/s as km/h to one decimal: compared, kept and shown as this one number
-- (a train of 300 km/h may have 83.333 m/s, 299.9988 km/h)
function M.kmh(v)
	if not finite(v) then return nil end
	return math.floor(v * 36 + 0.5) / 10
end

-- one record, milestone or run, only what can be used; nil without a speed
local function entry(e)
	if type(e) ~= "table" or not finite(e.kmh) or e.kmh <= 0 then return nil end
	local function int(v) return finite(v) and math.floor(v) or nil end
	return { kmh = e.kmh, y = int(e.y), m = int(e.m), d = int(e.d), line = str(e.line), model = str(e.model), mu = str(e.mu), name = str(e.name) }
end

-- The top speed's two stations put on e from from (a saved record, or who):
-- not in entry, as the milestones, runs and the average running speed,
-- which have the same fields, are not of one place. e may be nil
local function withEnds(e, from)
	local a, b = str(from.from), str(from.to)
	if e and a and b then e.from, e.to = a, b end
	return e
end

-- a saved table (nil, half of one, another shape) as one the functions
-- below can work on; a copy
function M.clean(c)
	c = type(c) == "table" and c or {}
	local out = { speed = withEnds(entry(c.speed), type(c.speed) == "table" and c.speed or {}), service = entry(c.service), marks = {}, runs = {},
		rated = finite(c.rated) and c.rated or nil, n = 0, look = nil }
	if type(c.look) == "table" then
		out.look = {}
		for k, v in pairs(c.look) do out.look[k] = v end
	end
	for _, key in ipairs(M.ORDER) do
		local mark = entry(type(c.marks) == "table" and c.marks[key] or nil)
		if mark then
			mark.n = finite(c.marks[key].n) and c.marks[key].n or 0
			mark.skipped = c.marks[key].skipped == true or nil
			out.marks[key] = mark
			out.n = math.max(out.n, mark.n)
		end
	end
	for id, r in pairs(type(c.runs) == "table" and c.runs or {}) do
		local run = tonumber(id) and entry(r) or nil
		if run then
			run.since = finite(r.since) and r.since or nil
			out.runs[tostring(id)] = run
		end
	end
	return out
end

local function write(kmh, who, date)
	who, date = who or {}, date or {}
	return entry({ kmh = kmh, y = date.y, m = date.m, d = date.d, line = who.line, model = who.model, mu = who.mu, name = who.name })
end

-- The record field ("speed" or "service") raised to kmh when it is higher;
-- it never goes down. who: { line, model, mu, name; for speed from, to }.
-- Returns whether it was.
function M.raise(c, field, kmh, who, date)
	if not finite(kmh) or kmh <= (c[field] and c[field].kmh or 0) then return false end
	c[field] = write(kmh, who, date)
	-- (a new table: the stations of the record before go with it)
	if field == "speed" then withEnds(c[field], who or {}) end
	return true
end

-- the highest speed milestone kmh reaches that is not decided, or nil
function M.openSpeed(c, kmh)
	for _, key in ipairs(M.SPEEDS) do
		if finite(kmh) and kmh >= M.KMH[key] and not c.marks[key] then return key end
	end
	return nil
end

-- key decided by e (an entry), and the ones under it in list not decided
-- yet passed over with the same day; list: highest first
local function decide(c, list, key, e)
	local at
	for i, k in ipairs(list) do if k == key then at = i end end
	-- from the lowest up, so the order (n) is theirs
	for i = #list, at, -1 do
		local k = list[i]
		if not c.marks[k] then
			c.n = c.n + 1
			local mark = entry(e)
			mark.n, mark.skipped = c.n, k ~= key or nil
			c.marks[k] = mark
		end
	end
end

-- A train followed was read at kmh: its run is kept (or its best raised)
-- once that reaches a milestone not decided. now: game ms. Returns whether
-- c changed.
function M.follow(c, id, kmh, who, date, now)
	id = tostring(id)
	local run = c.runs[id]
	if run then
		if kmh <= run.kmh then return false end
		local since = run.since
		c.runs[id] = write(kmh, who, date)
		c.runs[id].since = since
		return true
	end
	if not M.openSpeed(c, kmh) then return false end
	local count, slowest = 0, nil
	for k, r in pairs(c.runs) do
		count = count + 1
		if not slowest or r.kmh < c.runs[slowest].kmh or (r.kmh == c.runs[slowest].kmh and k > slowest) then slowest = k end
	end
	if count >= M.MAX_RUNS then
		if kmh <= c.runs[slowest].kmh then return false end
		c.runs[slowest] = nil
	end
	c.runs[id] = write(kmh, who, date)
	c.runs[id].since = now
	return true
end

-- The runs of these trains are over (a stop, sold, unreadable, RUN_DAYS):
-- each decides the highest milestone its best reached, the fastest run
-- first. Runs with nothing left to decide are dropped. Returns the keys
-- decided (not the ones passed over), and whether c changed.
function M.finish(c, ids)
	local over, keys = {}, {}
	for _, id in ipairs(ids) do
		id = tostring(id)
		if c.runs[id] then
			over[#over + 1] = { id = id, run = c.runs[id] }
			c.runs[id] = nil
		end
	end
	if #over == 0 then return keys, false end
	table.sort(over, function(a, b)
		if a.run.kmh ~= b.run.kmh then return a.run.kmh > b.run.kmh end
		return a.id < b.id
	end)
	for _, o in ipairs(over) do
		local key = M.openSpeed(c, o.run.kmh)
		if key then
			decide(c, M.SPEEDS, key, o.run)
			keys[#keys + 1] = key
		end
	end
	local gone = {}
	for id, r in pairs(c.runs) do if not M.openSpeed(c, r.kmh) then gone[#gone + 1] = id end end
	for _, id in ipairs(gone) do c.runs[id] = nil end
	return keys, true
end

-- A month's rating taken in, once: news is express_fare's slice.news
-- ({ month, y, m, d, tiers = { [tier] = entry }, top = entry }, the
-- fastest passenger railway line of each tier and the fastest railway line
-- of all). The highest tier of the month is the milestone. Returns the key
-- decided or nil, and whether c changed.
function M.rate(c, news)
	if type(news) ~= "table" or not finite(news.month) or c.rated == news.month then return nil, false end
	c.rated = news.month
	local date = { y = news.y, m = news.m, d = news.d }
	local top = entry(news.top)
	if top then M.raise(c, "service", top.kmh, top, date) end
	for _, tier in ipairs(M.TIERS) do
		local e = entry(type(news.tiers) == "table" and news.tiers[tier] or nil)
		if e then
			if c.marks[tier] then return nil, true end
			decide(c, M.TIERS, tier, write(e.kmh, e, date))
			return tier, true
		end
	end
	return nil, true
end

local function day(e) return (e.y or 0) * 10000 + (e.m or 0) * 100 + (e.d or 0) end

local PLACE = {}
for i, k in ipairs(M.ORDER) do PLACE[k] = i end

-- The milestones with an edition as { key, mark }, by day, a tier before a
-- speed on the same day. tiersOn: whether express fares are on (off: the
-- three tiers are left out)
function M.editions(c, tiersOn)
	local out = {}
	for _, key in ipairs(M.ORDER) do
		local mark = c.marks[key]
		if mark and not mark.skipped and (M.KMH[key] or tiersOn) then out[#out + 1] = { key = key, mark = mark } end
	end
	table.sort(out, function(a, b)
		local x, y = day(a.mark), day(b.mark)
		if x ~= y then return x < y end
		return PLACE[a.key] < PLACE[b.key]
	end)
	return out
end

-- The company's way up to a milestone (the limited express's paper): the
-- last count milestones decided before it, passed over or not, the oldest
-- first. By the order they were decided in, so the paper says the same
-- whenever it is opened again.
function M.past(c, key, count)
	local own, list = c.marks[key], {}
	if not own then return list end
	for _, k in ipairs(M.ORDER) do
		local mark = c.marks[k]
		if mark and mark.n < own.n then list[#list + 1] = { key = k, mark = mark } end
	end
	table.sort(list, function(a, b)
		local x, y = day(a.mark), day(b.mark)
		if x ~= y then return x < y end
		return a.mark.n < b.mark.n
	end)
	while #list > count do table.remove(list, 1) end
	return list
end

return M
