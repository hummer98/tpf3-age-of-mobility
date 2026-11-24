-- Scales each town's pollution sensitivity by era and cultural region; the
-- rating itself is vanilla's, the town's total pollution over its area
-- (D-20261118-01, which replaced rating by what homes breathe: the town
-- window's breakdown and the rating are then one and the same quantity).
-- The id still says "exposure" from that design: it is kept, as saves
-- record on/off, the towns sent a value (onDisable restores them) and the
-- player's setting under it.
--
-- How: town_util.getRatingPollution rates mapClamp(areaDB + 10*log10(s),
-- 60, 74) with s the town's pollution sensitivity (towns.script.tl event
-- "setTownRatingSensitivity"). Each month every town is sent s =
-- difficulty x region/era factor; the 60/74 bounds and the area dB stay
-- vanilla.
--
-- Why a sensitivity and not a runtime patch of town_util.getRatingPollution
-- (both worked in the mechanics probe, H1): the patch has to be installed
-- on every worker Lua state towns.script may run on; the sensitivity is one
-- command per town, rated by the engine's own code.
--
-- The sensitivity replaces the difficulty value (town_util
-- getRatingSensitivity), so the difficulty is multiplied in: the one place
-- a town's pollution sensitivity is made. The region/era factor comes from
-- era_and_region's saved region (ctx.peek) and its decade table
-- (exposure.lua REGION_ERA_FACTOR, D-20261117-03: 25 % in 1900 up to 1,
-- the modern level, by the 2000s/2010s), blended over a region switch
-- (region.mix).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local X = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"

local F = {}

F.id = "exposure_pollution_rating"
F.name = { ja = "公害の感度を時代と文化圏で", en = "Pollution sensitivity by era and cultural region" }
F.description = {
	ja = "町の公害の評価はバニラと同じく、町の範囲の公害の総量（割る広さは 5〜10 km² に収められる）で決まります。この機能は、住民が公害をどれだけ気にするか（公害の感度）を時代と文化圏で変えます。1900年は現代の水準の25%から始まり、10年単位で文化圏ごとの時期に上がって、欧州は2010年代、北米・日本は2000年代に現代の水準（100%、バニラの難易度の値と同じ）に届きます（文化圏は「時代と文化圏」の設定）。町ごとの公害の感度（難易度の値×時代と文化圏の係数）として送り、評価の境界はバニラと同じです。オフにすると難易度の値に戻ります（オフにせず MOD を外すと最後の値がセーブに残ります）。",
	en = "A town's pollution rating stays vanilla's: the total pollution over the town's area (the area it is divided by is clamped to 5-10 km²). This feature changes how much residents mind pollution (the pollution sensitivity) with era and cultural region: 25% of the modern level in 1900, rising by decades at each cultural region's own pace to the modern level (100%, vanilla's difficulty value) in the 2010s in Europe and the 2000s in North America and Japan (the cultural region set in \"Era and cultural region\"). Sent as each town's pollution sensitivity (difficulty x era/cultural region factor); the rating bounds stay vanilla. Switching it off restores the difficulty value (removing the mod without switching it off first leaves the last value in the save).",
}
F.defaultEnabled = true

local RATING = "pollution"

-- towns a tick may step: a pass is a check per town and, when the value
-- changed (a new decade, a region switch, a new year), one command; each
-- command makes the town recompute its ratings, so a big map's month is
-- still spread over a few ticks
local TOWNS_PER_TICK = 10

local function gameYear()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

-- the region / era factor, from era_and_region's saved region (nil while it
-- has none: the default region's factor); nil while the year cannot be
-- read: the table would give 1900's value (25 %) to every town
local function regionEraFactor(ctx)
	local y = gameYear()
	if y == nil then return nil end
	local slice = ctx.peek and ctx.peek("era_and_region")
	return X.regionEraFactor(slice, y)
end

-- true when the command was built and queued without a Lua error (the
-- engine's own refusal is not seen here)
local function send(town, sensitivity)
	return pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "setTownRatingSensitivity",
			{ townEntity = town, rating = RATING, sensitivity = sensitivity }))
	end)
end

-- Without a sensitivity Towns stores nil for this rating only, and the
-- difficulty value applies again; resetTownRatingSensitivity would drop the
-- other ratings' values (another feature's or mod's) too.
local function restore(town)
	return send(town, nil)
end

local function yearMs()
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if y and y > 0 then return y end
	return nil
end

-- base modules, per worker (a cache: rebuilt on any worker). ug_require is
-- the game's loader; without it nothing is computed. A failed load is not
-- cached, so it is tried again on the next town.
local baseCache = {}
local function base(path)
	if baseCache[path] then return baseCache[path] end
	if type(ug_require) ~= "function" then return nil end
	for _, p in ipairs({ path, "::" .. path }) do
		local ok, r = pcall(ug_require, p)
		if ok and type(r) == "table" then
			baseCache[path] = r
			return r
		end
	end
	return nil
end

-- the difficulty value (an empty townState: the difficulty's, not the
-- town's own), once per tick (tick.difficulty)
local function difficultyOf(tick)
	if tick.difficulty ~= nil then return tick.difficulty end
	local tu = base("/game_mechanics/towns/town_util.tl")
	if not tu then error("town_util not loadable") end
	tick.calls = tick.calls + 1
	local difficulty = tonumber(tu.getRatingSensitivity({}, RATING))
	if difficulty == nil then error("no difficulty sensitivity") end
	tick.difficulty = difficulty
	return difficulty
end

-- sends sv for the town unless the value on record is the same and was sent
-- this year; records it in rec
local function put(town, rec, sv, now, yMs, tick)
	local sentThisYear = tonumber(rec.t) and math.floor(rec.t / yMs) == math.floor(now / yMs)
	-- yearly resend even when unchanged: a load of an old save, a difficulty
	-- change or another mod may have put the town's value back
	if rec.s and X.same(sv, rec.s) and sentThisYear then return end
	tick.calls, tick.sent = tick.calls + 1, tick.sent + 1
	local ok, err = send(town, sv)
	if not ok then error(err) end
	rec.s, rec.t = sv, now
end

-- one town of the month's pass: difficulty x the pass's region/era factor.
-- Errors are counted by the caller; what was recorded before one stays.
local function townStep(s, key, now, yMs, tick)
	local town = tonumber(key)
	local rec = s.towns[key]
	tick.calls = tick.calls + 1
	if town == nil or not engine.exists(town) then
		-- gone from the map: nothing left to undo
		s.towns[key] = nil
		return
	end
	-- only what is sent is kept (a record of an older version also held the
	-- homes' average)
	rec = { s = type(rec) == "table" and tonumber(rec.s) or nil, t = type(rec) == "table" and tonumber(rec.t) or nil }
	if rec.s == nil then rec.t = nil end
	local difficulty = difficultyOf(tick)
	if difficulty <= 0 then
		-- pollution is off on this difficulty: rated 1 either way
		if rec.s then
			tick.calls = tick.calls + 1
			if not restore(town) then error("restore failed") end
		end
		s.towns[key] = nil
		return
	end
	local sv = X.sensitivity(difficulty, tonumber(s.factor) or 1)
	if sv == nil then error("no sensitivity") end
	s.towns[key] = rec
	put(town, rec, sv, now, yMs, tick)
end

-- per-worker: the month this worker saw finished (only saves a state copy
-- per tick; the record is s.done)
local doneMonth

local function startPass(ctx, s, month, tick)
	-- one factor for the whole pass: towns of one month are rated alike. No
	-- year: no pass this month (tried again next month or worker)
	local factor = regionEraFactor(ctx)
	if factor == nil then
		doneMonth = month
		ctx.log.over("year unreadable", 1, 0, "no pass this month, retried next month")
		return false
	end
	tick.calls = tick.calls + 1
	local okList, towns = pcall(engine.entitiesWith, api.type.ComponentType.TOWN)
	if not okList then
		doneMonth = month
		ctx.log.over("town list failures", 1, 0, "retried next month: " .. tostring(towns))
		return false
	end
	local queue, alive = {}, {}
	for _, town in ipairs(engine.vec(towns)) do
		local key = tostring(town)
		queue[#queue + 1] = key
		alive[key] = true
	end
	for key in pairs(s.towns) do
		if not alive[key] then s.towns[key] = nil end
	end
	s.queue, s.qi, s.month, s.fails, s.err = queue, 1, month, 0, nil
	s.factor = factor
	s.stats = { sent = 0, calls = 0, ticks = 0 }
	return true
end

-- the records of a version 1 save (the homes' correction): only the value
-- each town was sent is kept, so onDisable can still restore it and the
-- first pass after the load (at once: no month is marked done) sends every
-- town the plain value. Pass, averages and counters go.
local function migrate(old, _from)
	local towns = {}
	if type(old) == "table" and type(old.towns) == "table" then
		for key, rec in pairs(old.towns) do
			local sv = type(rec) == "table" and tonumber(rec.s) or nil
			if sv then towns[key] = { s = sv, t = tonumber(rec.t) } end
		end
	end
	return { towns = towns }
end

F.gameScript = {
	-- 2: towns hold { s, t } only (1 also held the homes' average db / n /
	-- low, and the pass its sampling counters)
	stateVersion = 2,
	-- towns: { [tostring(town)] = { s = sensitivity on record (sent),
	--          t = game time it was sent } }
	-- queue/qi: the month's pass (town keys, next index), spread over ticks
	-- month: the month the pass is for; done: the last month finished
	-- fails/err: towns that failed in the pass, the first error
	-- factor: the region/era factor of the pass; stats: what the pass cost
	-- so far (commands sent, api calls, ticks), for the month's line
	init = function(_ctx)
		return { towns = {} }
	end,
	migrate = migrate,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		local yMs = yearMs()
		if now == nil or yMs == nil then return end
		local month = math.floor(now / (yMs / 12))
		if doneMonth == month then return end
		local s = ctx.state:get()
		-- an unreadable state reads as no pass and no town on record, and
		-- nothing done here is written: this worker would start the pass
		-- and send the first town's sensitivity again every tick (each send
		-- makes the town recompute its ratings)
		if ctx.state:broken() then return end
		s.towns = type(s.towns) == "table" and s.towns or {}
		local tick = { sent = 0, calls = 0 }
		if type(s.queue) ~= "table" then
			if s.done == month then
				doneMonth = month
				return
			end
			if not startPass(ctx, s, month, tick) then return end
		elseif tonumber(s.factor) == nil then
			-- a damaged pass has no factor: its other towns would get the
			-- modern level
			local factor = regionEraFactor(ctx)
			if factor == nil then return end
			s.factor = factor
		end
		local qi = tonumber(s.qi) or 1
		local stepped = 0
		while qi <= #s.queue and stepped < TOWNS_PER_TICK do
			local key = s.queue[qi]
			qi, stepped = qi + 1, stepped + 1
			local ok, err = pcall(townStep, s, key, now, yMs, tick)
			if not ok then
				s.fails = (tonumber(s.fails) or 0) + 1
				s.err = s.err or tostring(err)
			end
		end
		s.qi = qi
		local st = type(s.stats) == "table" and s.stats or {}
		for _, k in ipairs({ "sent", "calls" }) do st[k] = (tonumber(st[k]) or 0) + tick[k] end
		st.ticks = (tonumber(st.ticks) or 0) + 1
		s.stats = st
		if qi > #s.queue then
			-- one line a month: the factor the towns got and what it cost
			-- (counts, not times: os.clock is CPU time of the whole process).
			-- "engine calls" is approximate: the api functions this pass
			-- calls, town_util's as one each
			ctx.log.info(string.format("month %d: towns %d, sent %d, engine calls %d, ticks %d, region/era factor %.3g",
				tonumber(s.month) or month, #s.queue, tonumber(st.sent) or 0, tonumber(st.calls) or 0, st.ticks,
				tonumber(s.factor) or 1))
			ctx.log.over("towns failed", tonumber(s.fails) or 0, 0, "retried next month: " .. tostring(s.err))
			-- a pass that ran into a later month: ticks too few for the towns
			ctx.log.over("pass months late", month - (tonumber(s.month) or month), 1, "towns " .. #s.queue)
			s.done = tonumber(s.month) or month
			s.queue, s.qi, s.fails, s.err, s.stats, s.factor = nil, nil, nil, nil, nil, nil
			if s.done == month then doneMonth = month end
		end
		ctx.state:set(s)
	end,
	onDisable = function(ctx)
		doneMonth = nil
		local s = ctx.state:get()
		local towns = type(s.towns) == "table" and s.towns or {}
		local kept, failed, firstErr = {}, 0, nil
		for key, rec in pairs(towns) do
			local town = tonumber(key)
			if type(rec) == "table" and rec.s and town ~= nil and engine.exists(town) then
				local ok, err = restore(town)
				if not ok then
					-- only what still needs undoing is kept
					kept[key] = { s = rec.s, t = rec.t }
					failed = failed + 1
					firstErr = firstErr or err
				end
			end
		end
		-- pass cleared: switched on again, it starts afresh
		ctx.state:set({ towns = kept })
		if failed > 0 then
			-- an error makes the core call onDisable again
			error(failed .. " towns not restored: " .. tostring(firstErr))
		end
	end,
}

return F
