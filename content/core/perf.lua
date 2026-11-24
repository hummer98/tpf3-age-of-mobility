-- How long the features take: per feature and kind of call (game script
-- update, an event, GUI update / event, a react card's render, a load-time
-- modifier), summed per game month in memory: calls, total and longest
-- time. The telemetry mod (hummer_telemetry) writes the months out; the
-- point is a monthly trend that says whether anything needs optimising,
-- not a profile of single calls (D-20261116-79).
--
-- Cost: start/stop read the clock twice per call and add to a table that
-- exists after the first call (no strings, no tables per call). Nothing
-- is logged and nothing is written while the month runs; with the
-- perf_meter feature off, start returns nil and stop does nothing, so no
-- clock is read at all.
--
-- Clock: api.type.Clock (api/tealdef/api/type.d.tl "A very precise clock",
-- getTime = microseconds since it was made). Not os.clock (process CPU
-- time of every thread on Linux) and not api.util.getApplicationTime (GUI
-- only, and it stays the same for the whole frame: the telemetry's step
-- times were all 0 ms in game, 2026-11-16). The same Clock is used by the
-- square_* mods' SQPERF in the game script (Sim Pool N, "timer=clock" with
-- 5.3 ms, 13.4 ms ... in stdout.txt) and in the GUI. Where no Clock can be
-- made, calls are only counted. Its resolution and the cost of one
-- measured call are probed once per Lua state (describe(), in the load line).
--
-- Where the numbers live: one table per Lua state, kept on the string
-- library table (string.__hummer_aom_perf, plain indexing: the game's mod
-- sandbox has no rawget / rawset, 2026-11-16). Every file of a Lua state
-- sees that same table whether or not require hands out one module per
-- file (the os.clock patch shares its Clock that way). Nothing outside AoM
-- reads it: the game script's workers move their closed months into the
-- saved core state (core.perf, core/dispatch.lua), and the GUI sends its
-- months and the load's report to the game script once a month
-- (features/perf_meter.lua), where the telemetry reads them all.
local M = {}

M.KEY = "__hummer_aom_perf"
-- months kept (the closed ones; the GUI's here, the workers' in the state).
-- workers hand in a month late, so the telemetry sends the last few again.
-- The months are part of the saved state, which every state read and write
-- copies whole: few months, few rows. A month handed in after the newest
-- KEEP_MONTHS is dropped (a worker that slept that long).
M.KEEP_MONTHS = 3
-- detail on: a call longer than this is logged (at most DETAIL_MAX_LINES
-- lines per Lua state and month)
M.DETAIL_SLOW_US = 2000
M.DETAIL_MAX_LINES = 50
M.CALIB_N = 200

local function newShared()
	return { cur = { month = nil, b = {} }, months = {}, load = {}, on = false, detail = false, detailLines = 0 }
end

-- the shared table, made on first use; a sandbox that refuses the write
-- gets a module-local one (then a window card's file may count apart from
-- the GUI script: S.via says which)
local function shared()
	local ok, t = pcall(function()
		local s = string[M.KEY]
		if type(s) ~= "table" then
			s = newShared()
			string[M.KEY] = s
		end
		if string[M.KEY] ~= s then error("not kept") end
		return s
	end)
	if ok and type(t) == "table" then
		t.via = "string"
		return t
	end
	local s = newShared()
	s.via = "local (" .. tostring(t):sub(1, 60) .. ")"
	return s
end
local S = shared()

local logs = require "hummer_age_of_mobility::/core/log.lua"

------------------------------------------------------------------------
-- buckets: b[feature][kind] = { n = calls, us = total us, max = longest us }
------------------------------------------------------------------------
local function add(b, feature, kind, d)
	local fb = b[feature]
	if fb == nil then
		fb = {}
		b[feature] = fb
	end
	local e = fb[kind]
	if e == nil then
		e = { n = 0, us = 0, max = 0 }
		fb[kind] = e
	end
	e.n = e.n + 1
	if d then
		e.us = e.us + d
		if d > e.max then e.max = d end
	end
end

-- src's counts added to dst (both b tables); dst is changed and returned
function M.mergeBuckets(dst, src)
	if type(dst) ~= "table" then dst = {} end
	if type(src) ~= "table" then return dst end
	for feature, kinds in pairs(src) do
		if type(kinds) == "table" then
			local fb = type(dst[feature]) == "table" and dst[feature] or {}
			dst[feature] = fb
			for kind, e in pairs(kinds) do
				if type(e) == "table" then
					local o = type(fb[kind]) == "table" and fb[kind] or { n = 0, us = 0, max = 0 }
					o.n = (tonumber(o.n) or 0) + (tonumber(e.n) or 0)
					o.us = (tonumber(o.us) or 0) + (tonumber(e.us) or 0)
					local mx = tonumber(e.max) or 0
					if mx > (tonumber(o.max) or 0) then o.max = mx end
					fb[kind] = o
				end
			end
		end
	end
	return dst
end

-- months = { [YYYY-MM] = { b = buckets, w = hand-ins } }: the oldest go
-- when there are more than KEEP_MONTHS (keys sort as dates)
local function trim(months)
	local keys = {}
	for k in pairs(months) do keys[#keys + 1] = k end
	if #keys <= M.KEEP_MONTHS then return months end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for i = 1, #keys - M.KEEP_MONTHS do months[keys[i]] = nil end
	return months
end

-- src months added into dst months (the state's core.perf.months); each
-- hand-in counts once in w (with detail on a worker hands in many times,
-- so w is hand-ins, not workers)
function M.mergeMonths(dst, src)
	if type(dst) ~= "table" then dst = {} end
	for month, m in pairs(type(src) == "table" and src or {}) do
		if type(m) == "table" then
			local d = type(dst[month]) == "table" and dst[month] or { b = {}, w = 0 }
			d.b = M.mergeBuckets(d.b, m.b)
			d.w = (tonumber(d.w) or 0) + math.max(1, tonumber(m.w) or 1)
			dst[month] = d
		end
	end
	return trim(dst)
end

------------------------------------------------------------------------
-- clock
------------------------------------------------------------------------
-- tests: M._setClock(fn) with fn() -> microseconds
local testClock = nil

local function calibrate(read)
	-- resolution: the smallest step between two reads that differ
	local res
	local prev = read()
	for _ = 1, 2000 do
		local t = read()
		if t ~= prev then
			local d = t - prev
			if d > 0 and (res == nil or d < res) then res = d end
			prev = t
			if res and res <= 1 then break end
		end
	end
	S.clockResUs = res
	-- one measured call: two reads and the bookkeeping, as start/stop do
	local scratch = {}
	local t0 = read()
	for _ = 1, M.CALIB_N do
		local s = read()
		add(scratch, "_calib", "x", read() - s)
	end
	S.calibUs = (read() - t0) / M.CALIB_N
end

-- the clock object of this Lua state, nil when none can be made (tried once)
local function clock()
	if S.clock ~= nil then return S.clock end
	if S.clockTried then return nil end
	S.clockTried = true
	if testClock then
		S.clock = { getTime = function() return testClock() end }
		S.clockName = "test"
	else
		local ok, c = pcall(function() return api.type.Clock.new() end)
		if not ok or c == nil then
			S.clockName = "none"
			return nil
		end
		local okT, t = pcall(function() return c:getTime() end)
		if not okT or tonumber(t) == nil then
			S.clockName = "none"
			return nil
		end
		S.clock = c
		S.clockName = "api.type.Clock"
	end
	local c = S.clock
	pcall(calibrate, function() return c:getTime() end)
	return c
end

-- microseconds, or nil when there is no clock in this Lua state
function M.now()
	local c = clock()
	if c == nil then return nil end
	return c:getTime()
end

------------------------------------------------------------------------
-- settings (the perf_meter feature's options)
------------------------------------------------------------------------
-- opts: the options of all features; called by dispatch on every engine
-- call, so it only copies two flags
function M.configure(opts)
	local o = type(opts) == "table" and opts.perf_meter or nil
	S.on = type(o) == "table" and o.enabled == true
	S.detail = S.on and o.detail == true
end

function M.isOn() return S.on == true end
function M.isDetail() return S.detail == true end

------------------------------------------------------------------------
-- the hot path
------------------------------------------------------------------------
-- nil: off (stop ignores the call); false: on without a clock (counted
-- only); a number: the start in microseconds
function M.start()
	if not S.on then return nil end
	local c = S.clock or clock()
	if c == nil then return false end
	return c:getTime()
end

local function detailLog(feature, kind, d)
	if S.detailLines >= M.DETAIL_MAX_LINES then return end
	if logs.over("perf " .. tostring(feature) .. " " .. tostring(kind) .. " ms", math.floor(d / 100 + 0.5) / 10,
		M.DETAIL_SLOW_US / 1000) then
		S.detailLines = S.detailLines + 1
	end
end

local function finish(b, feature, kind, t0)
	if t0 == nil then return end
	local d
	if t0 then
		d = S.clock:getTime() - t0
		if d < 0 then d = 0 end
	end
	add(b, feature == nil and "?" or feature, kind == nil and "?" or kind, d)
	if d and S.detail and d > M.DETAIL_SLOW_US then detailLog(feature, kind, d) end
end

-- the call that began with t0 = start() ended: counted for this month
function M.stop(feature, kind, t0)
	finish(S.cur.b, feature, kind, t0)
end

-- the same for load time (modifiers, preRunFn, postRunFn): kept apart,
-- reported once per load through the load marker
function M.stopLoad(feature, kind, t0)
	finish(S.load, feature, kind, t0)
end

------------------------------------------------------------------------
-- months
------------------------------------------------------------------------
-- "YYYY-MM" of the running game, nil when the date cannot be read (load
-- time, or no calendar in this Lua state). tests: M._monthKeyFn
function M.monthKey()
	if M._monthKeyFn then return M._monthKeyFn() end
	local ok, key = pcall(function()
		local engine = require "hummer_age_of_mobility::/core/engine.lua"
		local t = engine.gameTime()
		if t == nil then return nil end
		local d = api.engine.util.getCalendarDate(math.floor(t))
		local y, m = tonumber(d.year), tonumber(d.month)
		if not y or not m then return nil end
		return string.format("%04d-%02d", y, m)
	end)
	return ok and key or nil
end

-- the month went from cur.month to month: the finished month moves to
-- S.months (merged when it is there already), counting starts again.
-- Returns true when a month was closed.
function M.rollover(month)
	if month == nil then return false end
	local cur = S.cur
	if cur.month == nil then
		cur.month = month
		return false
	end
	if cur.month == month then return false end
	if next(cur.b) ~= nil then
		M.mergeMonths(S.months, { [cur.month] = { b = cur.b, w = 1 } })
	end
	S.cur = { month = month, b = {} }
	S.detailLines = 0
	return true
end

-- The closed months taken out (a game script worker moves them into the
-- saved state); with current = true also what the running month has so far
-- (detail on: the state then grows during the month). nil when there is
-- nothing to hand in.
function M.drain(current)
	local out = S.months
	S.months = {}
	if current and S.cur.month ~= nil and next(S.cur.b) ~= nil then
		M.mergeMonths(out, { [S.cur.month] = { b = S.cur.b, w = 1 } })
		S.cur.b = {}
	end
	if next(out) == nil then return nil end
	return out
end

------------------------------------------------------------------------
-- load time
------------------------------------------------------------------------
-- a new load begins: the long-lived load states keep this table between loads
function M.resetLoad()
	S.load = {}
	S.loadOpen = true
end

function M.loadOpen() return S.loadOpen == true end

-- what the load measured, for the marker (plain tables); closes the load
function M.loadReport()
	S.loadOpen = false
	return { b = M.mergeBuckets({}, S.load), clock = S.clockName or "none", calibUs = S.calibUs, resUs = S.clockResUs }
end

-- GUI: the marker's report, sent on to the game script (perf_meter)
function M.setLoadReport(r)
	if type(r) == "table" then
		S.loadReport = r
		S.loadSent = false
	end
end

-- "N calls, X ms (top: feature kind Y ms)" of a load report, for the GUI's
-- load line; nil when there is none
function M.loadSummary(r)
	if type(r) ~= "table" or type(r.b) ~= "table" then return nil end
	local n, us, top, topUs, topName = 0, 0, nil, -1, nil
	for feature, kinds in pairs(r.b) do
		if type(kinds) == "table" then
			for kind, e in pairs(kinds) do
				if type(e) == "table" then
					n = n + (tonumber(e.n) or 0)
					local u = tonumber(e.us) or 0
					us = us + u
					if u > topUs then topUs, top, topName = u, tostring(feature), tostring(kind) end
				end
			end
		end
	end
	local s = string.format("load perf: %d calls, %.1f ms", n, us / 1000)
	if top then s = s .. string.format(" (top: %s %s %.1f ms)", top, topName, topUs / 1000) end
	return s
end

-- GUI: what goes to the game script now: the closed months (taken out;
-- with current also the running month so far) and the load report once
-- (with at = os.time, so a reader can tell it from a report left in the
-- save by an earlier load). nil when there is nothing. The caller keeps
-- the packet until the game state shows it taken (features/perf_meter.lua).
function M.guiPacket(current)
	local months = M.drain(current)
	local load = nil
	if S.loadReport and not S.loadSent then
		load = {}
		for k, v in pairs(S.loadReport) do load[k] = v end
		local okT, t = pcall(os.time)
		load.at = okT and t or nil
	end
	if months == nil and load == nil then return nil end
	if load then S.loadSent = true end
	return { months = months, load = load, clock = S.clockName, calibUs = S.calibUs, resUs = S.clockResUs, via = S.via }
end

------------------------------------------------------------------------
-- reading
------------------------------------------------------------------------
-- one line for the load log: which clock, its resolution, one call's cost
function M.describe()
	-- off: no clock made here (it reads the clock some 2200 times to probe
	-- it); a feature timing a slow read with M.now makes one even so
	if S.on then clock() end
	local function us(v) return v and string.format("%.2fus", v) or "?" end
	return "perf " .. (S.on and (S.detail and "on+detail" or "on") or "off") .. " clock=" .. tostring(S.clockName or "none") ..
		" res=" .. us(S.clockResUs) .. " cost=" .. us(S.calibUs) .. "/call shared=" .. tostring(S.via)
end

-- the shared table itself (the telemetry's view; tests)
function M.shared() return S end

function M._setClock(fn)
	testClock = fn
	S.clock, S.clockTried, S.clockName = nil, false, nil
end

function M._reset()
	testClock = nil
	local fresh = newShared()
	local via = S.via
	for k in pairs(S) do S[k] = nil end
	for k, v in pairs(fresh) do S[k] = v end
	S.via = via
	M._monthKeyFn = nil
end

return M
