-- An attraction under way (the refined attraction, D-20261128-07, its
-- spec's 3.1 and 3.4): paid when applied for, then a wait of 30 to 45 days, then the
-- search for a spot, then built or failed (and refunded). One for the
-- whole map: while it runs no other attraction can be applied for.
--
-- The search: vanilla's spot for the type near the town
-- (makeIndustrySpawnProposal) is drawn once a game day, never twice in
-- one: the engine hands the same spot back within one tick and another
-- once the simulation has moved on (measured in game 2026-11-28: 10 calls
-- with 20 steps between them gave 10 spots, 10 in one tick the same one).
-- Being in game days, a paused game draws nothing. A spot outside the
-- band (band.lua) is dropped; one inside is built at once, which is the
-- same as picking one at random in the band since vanilla's spot is
-- random. A build the engine refuses (a collision: the game script cannot
-- see it beforehand, makeProposalData answers nothing there, measured) is
-- told by no new industry after M.BUILD_DAYS; then the next draw. A
-- round ends after M.DRAWS draws or M.SENDS builds; the second round
-- drops the outer limit (the inner one stays); after it, the attraction
-- has failed and the money goes back. Only counts are kept between two
-- draws, never a spot: a proposal is not saved and may not hold a day
-- later.
--
-- Pure: the time, the day's length, the random numbers and the engine
-- (env) come in, so the tests drive every step.
local M = {}

-- the wait, game days (each application draws its own in this range)
M.WAIT_DAYS = { 30, 45 }
-- draws and builds sent a round at most (provisional, the spec's 3.4)
M.DRAWS = 20
M.SENDS = 6
M.ROUNDS = 2
-- game days between two draws, and that a sent build may take before it
-- counts as refused (provisional: 2 days; how long a build takes is read
-- from the log line of an in-game test)
M.DRAW_DAYS = 1
M.BUILD_DAYS = 2

-- a game day in ms: the default calendar's (a default year / 365.25), as
-- the old cooldown counted its years; nil when it cannot be read
function M.dayMs()
	local ok, y = pcall(function() return api.util.getDefaultYearDuration() end)
	y = ok and tonumber(y) or nil
	if not y or y <= 0 then return nil end
	return y / 365.25
end

-- the wait's random numbers (the tests set their own)
M.random = function(a, b) return math.random(a, b) end

-- where a draw fell: no spot from vanilla, a spot too near some town's
-- buildings, nearer another town's buildings than the town's (the first
-- round only, counted as "far"), a build sent and refused. All but "far"
-- are the failure's possible reasons; "far" tells nothing the player can
-- act on and is counted for the log only.
M.FAILS = { "none", "near", "refused" }

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- (unread: vanilla gave a spot whose position could not be read, counted
-- as none for the reason, apart in the log)
local function counts()
	return { draws = 0, none = 0, unread = 0, near = 0, far = 0, sent = 0, refused = 0 }
end

-- A new attraction applied for at game time now: req = { town, tag, name
-- (the town's), typeName, cost (paid), P }, dayMs = a game day in ms (the
-- default calendar's, as the old cooldown counted), random(a, b) = an
-- integer in [a, b] (math.random). nil when the time or the day cannot be
-- told (nothing could be counted).
function M.new(req, now, dayMs, random)
	now, dayMs = num(now), num(dayMs)
	if not now or not dayMs or dayMs <= 0 or type(req) ~= "table" then return nil end
	local lo, hi = M.WAIT_DAYS[1], M.WAIT_DAYS[2]
	local ok, d = pcall(random or math.random, lo, hi)
	d = ok and num(d) or nil
	if not d then d = lo end
	d = math.max(lo, math.min(hi, math.floor(d)))
	return {
		town = req.town, tag = req.tag, name = req.name, typeName = req.typeName, cost = req.cost, P = req.P,
		at = now, day = dayMs, days = d, due = now + d * dayMs,
		phase = "wait", round = 1, r = counts(),
		-- both rounds' failures, for the reason (M.reason)
		fails = { none = 0, near = 0, refused = 0 },
	}
end

-- the failure's reason: the place most draws fell in (M.FAILS but "far"),
-- a tie to the one the player can do the most about (refused: clear the
-- ground; near: the town's own buildings; none: nothing but another town)
function M.reason(fails)
	fails = type(fails) == "table" and fails or {}
	local best, n = "none", -1
	for _, k in ipairs({ "refused", "near", "none" }) do
		local v = num(fails[k]) or 0
		if v > n then best, n = k, v end
	end
	return best
end

-- is the round used up (its draws or its builds)
local function spent(r)
	return (r.draws or 0) >= M.DRAWS or (r.sent or 0) >= M.SENDS
end

-- the round over: the next one, or the attraction failed. Returns the
-- events it adds.
local function endRound(job, out)
	out[#out + 1] = { kind = "round", round = job.round, r = job.r }
	if job.round < M.ROUNDS then
		job.round = job.round + 1
		job.r = counts()
		return
	end
	job.phase = "failed"
	out[#out + 1] = { kind = "failed", reason = M.reason(job.fails) }
end

-- One look at game time now. env:
--   draw(job)          a spot { x, y, ... } of vanilla's, or nil (none);
--                      nil, "unread" for a spot whose position is unknown
--   judge(job, spot)   "in", "near" or "far" (band.lua, the job's round)
--   send(job, spot)    true when the build went out
--   built(job)         the new industry's id once it stands, else nil
-- Returns a list of events ({ kind = "due" | "sent" | "refused" |
-- "round" | "built" | "failed", ... }), empty when nothing happened, and
-- whether the job changed (false on a look that only waited: the caller
-- writes the state only when it did).
-- The job is changed in place (its phase, counts and times).
function M.advance(job, now, env)
	local out = {}
	now = num(now)
	if type(job) ~= "table" or not now or type(env) ~= "table" then return out, false end
	local day = num(job.day) or 0
	if day <= 0 then return out, false end
	if job.phase == "wait" then
		if now < (num(job.due) or now) then return out, false end
		job.phase = "search"
		out[#out + 1] = { kind = "due" }
	end
	if job.phase == "build" then
		local id = env.built(job)
		if id ~= nil then
			job.phase = "built"
			out[#out + 1] = { kind = "built", industry = id, days = (now - (num(job.sentAt) or now)) / day }
			return out, true
		end
		if now - (num(job.sentAt) or now) < M.BUILD_DAYS * day then return out, false end
		job.fails.refused = job.fails.refused + 1
		job.r.refused = job.r.refused + 1
		job.phase = "search"
		out[#out + 1] = { kind = "refused", x = job.x, y = job.y }
			if spent(job.r) then
				endRound(job, out)
			if job.phase == "failed" then return out, true end
		end
	end
	-- (changed: a due wait or a refusal just counted)
	local changed = #out > 0
	if job.phase ~= "search" then return out, changed end
	local last = num(job.lastDraw)
	-- a clock gone back (not seen) counts from now
	if last and now >= last and now - last < M.DRAW_DAYS * day then return out, changed end
	job.lastDraw = now
	job.r.draws = job.r.draws + 1
	local spot, why = env.draw(job)
	if type(spot) ~= "table" then
		job.fails.none = job.fails.none + 1
		if why == "unread" then
			job.r.unread = (job.r.unread or 0) + 1
		else
			job.r.none = job.r.none + 1
		end
	else
		local v = env.judge(job, spot)
		if v == "near" then
			job.fails.near = job.fails.near + 1
			job.r.near = job.r.near + 1
		elseif v == "far" then
			job.r.far = job.r.far + 1
		else
			job.r.sent = job.r.sent + 1
			if env.send(job, spot) then
				job.phase = "build"
				job.sentAt, job.x, job.y = now, spot.x, spot.y
				out[#out + 1] = { kind = "sent", x = spot.x, y = spot.y }
				return out, true
			end
			-- not sent at all: refused as far as the player can tell
			job.fails.refused = job.fails.refused + 1
			job.r.refused = job.r.refused + 1
		end
	end
	if spent(job.r) then endRound(job, out) end
	return out, true
end

-- the days a wait of d default-calendar days reads in the calendar now
-- (spans: cooldown.spans; the dialog's "30-45 days" in a slower calendar)
function M.shownDays(d, dayMs, spans)
	d, dayMs = num(d), num(dayMs)
	local cur = type(spans) == "table" and num(spans.day) or nil
	if not d or not dayMs or dayMs <= 0 or not cur or cur <= 0 then return d end
	return math.max(1, math.floor(d * dayMs / cur + 0.5))
end

-- the round's counts in one line for the log (read by an in-game test)
function M.roundLine(round, r)
	r = type(r) == "table" and r or {}
	return string.format("round %s: drawn %d, none %d, position unread %d, near %d, nearer another town %d, in the band %d, refused %d",
		tostring(round), r.draws or 0, r.none or 0, r.unread or 0, r.near or 0, r.far or 0, r.sent or 0, r.refused or 0)
end

return M
