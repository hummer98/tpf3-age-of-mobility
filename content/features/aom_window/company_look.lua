-- Which trains are read when, for the company's top speed (company.lua):
-- one look per game script update, as the highest speed of a run is met
-- only when every step of it is read (read every second, up to 2.4 km/h
-- were missed, measured 2026-12-26), and at most PER_LOOK trains in it.
--
-- Read are the candidates (a top speed above the record, or not known
-- yet), the trains followed until they stop, and the runs in the save
-- (company.runs). When they are more than PER_LOOK, the runs and the
-- fastest followed go first and FAIR places stay for those longest unread.
--
-- update runs in one of some twenty worker Lua states: what is known of a
-- train here is each worker's own and only saves work or picks whom to
-- read; all that has to hold is in c, which the caller saves.
local company = require "hummer_age_of_mobility::/features/aom_window/company.lua"
local world = require "hummer_age_of_mobility::/features/aom_window/company_world.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local M = {}

M.PER_LOOK = 20
M.FAIR = 5
-- game ms between two listings of the trains, and before a train known to
-- be no candidate is read again (it may have been replaced by a faster one)
M.LIST_MS = 10 * 1000
M.AGAIN_MS = 5 * 60 * 1000
-- game ms between two readings of the save while nothing is to be read (no
-- candidate, none followed, no run): each copies the whole of it. A run
-- another worker follows by then is found that much later
M.IDLE_MS = 30 * 1000
-- m/s below which a train stands: its run is over
M.STANDING = 0.1
-- game ms between two writes of the reading's own figures (c.look)
M.FIGURES_MS = 10 * 1000
-- a jump of the clock this long is a load, not a pause between two of this
-- worker's updates
local JUMP_MS = 60 * 1000

-- this worker's: ids, listedAt, seen = { [id] = { at (last read), top
-- (km/h), topAt, own, v (m/s), followed } }, now, what the save held when it
-- was last read (gotAt, record, runs: whether there was one), and the
-- figures not written yet (since: the last zeroing they count from)
local L
local function forget() L = { ids = {}, seen = {}, looks = 0, us = 0, maxUs = 0 } end
forget()
M._resetForTests = function()
	forget()
	world._resetForTests()
end

local function known(id)
	local e = L.seen[id]
	if not e then
		e = {}
		L.seen[id] = e
	end
	return e
end

local function candidate(e, record, now)
	if not e or e.topAt == nil or now - e.topAt >= M.AGAIN_MS then return true end
	return e.own == true and e.top ~= nil and e.top > record
end

-- nothing to read by what this worker knows (the record only goes up, so
-- the last one it saw leaves out no candidate)
local function idle(now)
	if L.gotAt == nil or L.runs or now - L.gotAt >= M.IDLE_MS then return false end
	for _, id in ipairs(L.ids) do
		local e = L.seen[id]
		if e and e.followed or candidate(e, L.record, now) then return false end
	end
	return true
end

-- a look's time (us) into the figures
local function count(us)
	L.looks, L.us, L.maxUs, L.lastUs = L.looks + 1, L.us + us, math.max(L.maxUs, us), us
end

-- whom to read: every one while they are PER_LOOK or fewer. turn moves the
-- start of the never read ones on from look to look, so the workers do not
-- all begin with the same trains. Returns the ids, and how many there were.
local function pick(c, now)
	local record = c.speed and c.speed.kmh or 0
	local first, fair, taken = {}, {}, {}
	for id, r in pairs(c.runs) do
		id = tonumber(id)
		first[#first + 1] = { id = id, run = true, v = r.kmh }
		taken[id] = true
	end
	for i, id in ipairs(L.ids) do
		local e = L.seen[id]
		if not taken[id] and (e and e.followed or candidate(e, record, now)) then
			local x = { id = id, v = e and e.v or 0, at = e and e.at or -1, i = i }
			if e and e.followed then first[#first + 1] = x else fair[#fair + 1] = x end
		end
	end
	local total = #first + #fair
	table.sort(first, function(a, b)
		if (a.run or false) ~= (b.run or false) then return a.run == true end
		if a.v ~= b.v then return a.v > b.v end
		return a.id < b.id
	end)
	local out = {}
	local places = total <= M.PER_LOOK and #first or math.min(#first, M.PER_LOOK - M.FAIR)
	for i = 1, places do out[i] = first[i].id end
	-- the followed ones without a place wait with the others
	for i = places + 1, #first do
		first[i].at, first[i].i = first[i].at or -1, first[i].i or 0
		fair[#fair + 1] = first[i]
	end
	local n = #L.ids + 1
	local turn = math.floor(now / 200) * M.FAIR % n
	for _, x in ipairs(fair) do x.place = (x.i - turn) % n end
	table.sort(fair, function(a, b)
		if a.at ~= b.at then return a.at < b.at end
		if a.place ~= b.place then return a.place < b.place end
		return a.id < b.id
	end)
	for i = 1, math.min(#fair, M.PER_LOOK - places) do out[#out + 1] = fair[i].id end
	return out, total
end

-- One look at game time now. get(): the company's table (company.clean's),
-- asked for only when there may be something to read; nil when the save
-- cannot be read. Returns the table when it changed and is to be saved
-- (else nil), and the milestones decided.
function M.look(now, get)
	if now == nil or now == L.now then return nil, {} end -- paused
	if L.now and (now < L.now or now - L.now > JUMP_MS) then
		local looks, us, maxUs, since = L.looks, L.us, L.maxUs, L.since
		forget()
		L.looks, L.us, L.maxUs, L.since = looks, us, maxUs, since
	end
	L.now = now
	local t0 = perf.now()
	local listed = L.listedAt == nil or now - L.listedAt >= M.LIST_MS
	if listed then
		L.ids, L.listedAt = world.trains() or {}, now
		local here = {}
		for _, id in ipairs(L.ids) do here[id] = L.seen[id] end
		L.seen = here
	end
	if idle(now) then
		-- (an update that only finds so is no look worth a figure)
		if listed and t0 then count(perf.now() - t0) end
		return nil, {}
	end
	local c = get()
	if not c then return nil, {} end
	-- the figures were set to zero since: this worker's own are from before
	local since = c.look and c.look.since or nil
	if since ~= L.since then L.looks, L.us, L.maxUs, L.since = 0, 0, 0, since end

	local ids, total = pick(c, now)
	local changed, over, date = false, {}, nil
	local dayMs = world.dayMs()
	for _, id in ipairs(ids) do
		local run = c.runs[tostring(id)]
		local e, t = known(id), world.train(id)
		e.at = now
		local v = nil
		if t then
			if e.topAt == nil or now - e.topAt >= M.AGAIN_MS then
				e.own, e.top, e.topAt = t.own, company.kmh(t.top), now
			end
			if e.own and t.running then v = world.speed(id) end
		end
		if v == nil or v < M.STANDING then
			e.v, e.followed = 0, nil
			if run then over[#over + 1] = id end
		else
			e.v = v
			e.followed = e.followed or run ~= nil or (e.top ~= nil and e.top > (c.speed and c.speed.kmh or 0)) or nil
			if e.followed then
				local kmh = company.kmh(v)
				local record = kmh > (c.speed and c.speed.kmh or 0)
				if record or (run and kmh > run.kmh) or (not run and company.openSpeed(c, kmh)) then
					local who = t.look()
					who.line = world.lineName(t.line)
					date = date or world.date()
					if record then
						-- only now: the stops are not read at an ordinary look
						who.from, who.to = t.ends()
						company.raise(c, "speed", kmh, who, date)
					end
					local kept = company.follow(c, id, kmh, who, date, now)
					changed = changed or record or kept
				end
				run = c.runs[tostring(id)]
				if run and dayMs and now - (run.since or now) >= company.RUN_DAYS * dayMs then over[#over + 1] = id end
			end
		end
	end
	local keys, finished = company.finish(c, over)
	changed = changed or finished
	L.gotAt, L.record, L.runs = now, c.speed and c.speed.kmh or 0, next(c.runs) ~= nil

	local t1 = t0 and perf.now() or nil
	if t1 then count(t1 - t0) end
	local f = c.look
	if #L.ids > 0 and (f == nil or type(f.at) ~= "number" or now < f.at or now - f.at >= M.FIGURES_MS) then
		f = f or {}
		-- the workers' looks since each wrote last; mean and longest in ms
		local n, us = (tonumber(f.looks) or 0) + L.looks, (tonumber(f.us) or 0) + L.us
		c.look = { since = since, at = now, trains = #L.ids, candidates = total, read = #ids, looks = n, us = us,
			lastMs = t1 and (t1 - t0) / 1000 or nil, meanMs = n > 0 and us / n / 1000 or nil,
			maxMs = math.max(tonumber(f.maxMs) or 0, L.maxUs / 1000) }
		L.looks, L.us, L.maxUs = 0, 0, 0
		changed = true
	end
	return changed and c or nil, keys
end

-- The caller's writing of the table M.look returned took us: a part of that
-- look's time. (The figures in that table are written with it, so it comes
-- with the next ones.)
function M.wrote(us)
	if not us or not L.lastUs then return end
	L.us, L.maxUs = L.us + us, math.max(L.maxUs, L.lastUs + us)
end

-- the figures in c set to zero for a new measurement (a test event); the
-- workers drop their own as they see since
function M.zero(c, now) c.look = { since = now } end

return M
