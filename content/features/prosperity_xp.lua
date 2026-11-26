-- Late-game prosperity (D-20261115-57, D-20261116-63): base's level curve
-- and town capacities stay as they are; from Lv12 a town's transit
-- arrivals give more experience the more of its demanded cargo types are
-- steadily delivered. Population is not the yardstick: a small town that
-- gets everything it asks for grows as well as a big one.
--
-- Once a month, at the first update of a new month, every town of Lv12 or
-- more is read (its level from base's town_cargo state, the supply and
-- demand of each demanded cargo type from base's town_util), each type's
-- share of the demand goes into a 3-month history, and the count of
-- steadily delivered types gives the multiplier (x1.0 - x1.5 in
-- proportion; the rule and numbers are in prosperity_xp/model.lua).
--
-- The bonus applies to base's experience of transit arrivals only (not to
-- cargo deliveries, D-20261116-65), counted as base counts them
-- (passenger_speed_xp/arrivals.lua: town, tier, experience per arrival,
-- the rounding carry):
-- - passenger_speed_xp on: it counts every arrival and, at its month
--   close, adds this multiplier's extra to its own (x1.5 speed + x1.5
--   prosperity = x2.0, not x2.25), one command per town. This feature does
--   not count then, so no arrival is counted twice. The index runs
--   passenger_speed_xp first, so a month's close uses the multiplier read
--   at the start of that month.
-- - passenger_speed_xp off (D-20261116-65): this feature counts the
--   arrivals of its bonus towns itself (no sampling, no LOG_BOOK: two or
--   three reads per arrival of such a town, one for the others) and sends
--   base's experience x the extra at its own month close.
--
-- Cost: once a month, per town one level read and three supply lists
-- (base's getCargoSupplyAndLimit), and one state write. With
-- passenger_speed_xp off, the arrival reads above; counts gather in a
-- per-worker buffer that reaches the state every FLUSH_ARRIVALS arrivals,
-- a tenth of a month, or the month change.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local model = require "hummer_age_of_mobility::/features/prosperity_xp/model.lua"
local card = require "hummer_age_of_mobility::/features/prosperity_xp/card.lua"
local arrivals = require "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua"
local psxModel = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

local F = {}

F.id = "prosperity_xp"
F.name = { ja = "豊かさで終盤の経験値を増やす", en = "Late-game XP by prosperity" }
F.description = {
	ja = "Lv12 以上の町で、需要している貨物のうち安定して届いている種類が多いほど、公共交通の到着の経験値を増やします（全種類で×1.5、届いている割合に比例。月1回）。「安定して」は、3か月続けて毎月届き、平均で需要の半分以上が届いていること。速達性のボーナスと足し合わせます（両方最大なら×2.0）。速達性の機能がオフでも有効です。貨物の配達の経験値には掛かりません。町ウィンドウに、届いている種類の数とまだ届いていない貨物が出ます。バニラのレベルの曲線と町の容量は変えません。",
	en = "In towns of level 12 and up, transit arrivals give more experience the more of the town's demanded cargo types are delivered steadily (x1.5 with all of them, in proportion; monthly). \"Steadily\" means delivered every month for 3 months, on average at least half the demand. It adds to the trip speed bonus (x2.0 with both at their best) and works with that one off too; cargo delivery experience is not scaled. The town window shows how many types arrive and which do not yet. Vanilla's level curve and town capacities are unchanged.",
}
F.defaultEnabled = true

F.strings = card.STRINGS

local TOWN_UTIL = "::/game_mechanics/towns/town_util.tl"
local TOWN_CARGO_UTIL = "::/game_mechanics/towns/town_cargo_util.tl"
-- log lines over ~1000 characters get cut in game
local LOG_CHUNK = 950
-- towns named in the monthly line
local LOG_TOWNS = 8
-- cargo keys kept per town of the types not yet delivered (the window's
-- icons come from the history; this list is for the month's log line)
local MISSING_MAX = 16

local function CT() return api.type.ComponentType end

local function base(path)
	if type(ug_require) ~= "function" then return nil end
	local ok, m = pcall(ug_require, path)
	return ok and type(m) == "table" and m or nil
end

local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

-- the town's level as base computes it (town_cargo_util); nil when unread
local function levelOf(tcu, town)
	if not tcu then return nil end
	local ok, level = pcall(function()
		return (tcu.getLevelAndFraction(tcu.getTownCargoState(town).experience))
	end)
	return ok and tonumber(level) and math.floor(tonumber(level)) or nil
end

-- the three land uses' supply lists (plain tables; engine lists read by
-- index); nil when base's helper cannot be read
local function supplyLists(tu, town)
	if not tu then return nil end
	local ok, sd = pcall(tu.getCargoSupplyDemands, town)
	if not ok or type(sd) ~= "table" then return nil end
	local lists = {}
	for _, lu in ipairs({ "residential", "commercial", "industrial" }) do
		local list = {}
		pcall(function()
			for _, e in ipairs(engine.vec(sd[lu])) do
				local okE, row = pcall(function() return { cargoTypeId = e.cargoTypeId, supply = e.supply, demand = e.demand } end)
				if okE then list[#list + 1] = row end
			end
		end)
		lists[#lists + 1] = list
	end
	return lists
end

local function passengerId()
	local ok, id = pcall(function() return api.res.cargoTypeRep.getPassengerCargoTypeId() end)
	return ok and id or nil
end

local function cargoName(key)
	local ok, n = pcall(function() return api.res.cargoTypeRep.get(tonumber(key)).name end)
	return ok and type(n) == "string" and n ~= "" and n or nil
end

-- the cargo's icon, as base's cargo_util.getCargoIconById reads it
local function cargoIcon(key)
	local ok, n = pcall(function() return api.res.cargoTypeRep.get(tonumber(key)).icon end)
	return ok and type(n) == "string" and n ~= "" and n or nil
end

-- one month's reading of every town into s.towns; returns the summary
local function readTowns(ctx, s)
	local tu, tcu = base(TOWN_UTIL), base(TOWN_CARGO_UTIL)
	local okL, towns = pcall(engine.entitiesWith, CT().TOWN)
	if not okL then towns = {} end
	local skip = passengerId()
	local old = type(s.towns) == "table" and s.towns or {}
	local out = {}
	local sum = { towns = #towns, counted = 0, have = 0, need = 0, noLevel = 0, noSupply = 0, list = {} }
	for _, town in ipairs(towns) do
		local key = tostring(town)
		local level = levelOf(tcu, town)
		if not level then
			sum.noLevel = sum.noLevel + 1
			-- a month without the level keeps what was known (else one bad
			-- read would cost the town its 3-month history)
			if type(old[key]) == "table" then out[key] = old[key] end
		elseif level >= model.TUNING.fromLevel then
			local lists = supplyLists(tu, town)
			if not lists then
				sum.noSupply = sum.noSupply + 1
				-- an unreadable month keeps what was known
				if type(old[key]) == "table" then out[key] = old[key] end
			else
				local prev = type(old[key]) == "table" and old[key].hist or nil
				local hist = model.push(prev, model.shares(lists, skip))
				local have, need, missing = model.count(hist)
				-- kept short: the save holds it for every town
				while #missing > MISSING_MAX do table.remove(missing) end
				local mult = model.multiplier(level, have, need)
				out[key] = { level = level, have = have, need = need, mult = mult, hist = hist, missing = missing }
				sum.counted, sum.have, sum.need = sum.counted + 1, sum.have + have, sum.need + need
				sum.list[#sum.list + 1] = { town = town, e = out[key] }
			end
		end
	end
	s.towns = out
	return sum
end

local function monthLine(ctx, month, sum, secs)
	table.sort(sum.list, function(a, b)
		if a.e.mult ~= b.e.mult then return a.e.mult > b.e.mult end
		return a.town < b.town
	end)
	local parts = {}
	for i = 1, math.min(LOG_TOWNS, #sum.list) do
		local x = sum.list[i]
		local miss = {}
		for j = 1, math.min(3, #x.e.missing) do miss[j] = cargoName(x.e.missing[j]) or x.e.missing[j] end
		parts[#parts + 1] = string.format("%s Lv%d %d/%d x%.2f%s;", engine.nameOf(x.town), x.e.level, x.e.have, x.e.need, x.e.mult,
			#miss > 0 and (" missing " .. table.concat(miss, ",")) or "")
	end
	local detail = string.format("month %s: %d of %d towns at Lv%d+, types delivered steadily %d/%d%s%s%s | top %d (level, steady/demanded, multiplier, least served): %s",
		tostring(month), sum.counted, sum.towns, model.TUNING.fromLevel, sum.have, sum.need,
		sum.noLevel > 0 and (", level unreadable " .. sum.noLevel) or "", sum.noSupply > 0 and (", supply unreadable " .. sum.noSupply) or "",
		ctx.isOn("passenger_speed_xp") == true and "" or ", own arrival count (passenger_speed_xp off)",
		#parts, table.concat(parts, " "))
	-- one line a month while a town is at the level, or a read failed
	-- (CONTRIBUTING: monthly summary lines are allowed)
	ctx.log.over("prosperity towns", sum.counted + sum.noLevel + sum.noSupply, 0, detail:sub(1, LOG_CHUNK))
	ctx.log.over("prosperity read seconds", secs, 2, string.format("%d towns", sum.towns))
end

------------------------------------------------------------------------
-- own arrival count (only while passenger_speed_xp is off)
------------------------------------------------------------------------

local ARRIVE = "OnToArriveAtDestination"
-- a worker's buffer reaches the state after this many counted arrivals
-- (or a tenth of a month): fewer state round trips than one per event,
-- and little lost if a worker is not called again
local FLUSH_ARRIVALS = 200

local cache = arrivals.newCache()
-- per worker: { token, month, counts = { [town] = { t0, t1, t2 } }, n,
-- flushedAt, want = { [town] = true } (the bonus towns of the month) }
local buf = nil

local function monthMs()
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	return y and y > 0 and y / 12 or nil
end

local function newBuf(s, month, now)
	local want = {}
	for key, e in pairs(type(s.towns) == "table" and s.towns or {}) do
		if model.extra(s, key) > 0 and type(e) == "table" then want[tonumber(key)] = true end
	end
	-- wantMonth: the month of the reading want came from. A buffer made
	-- in the first moments of a month, before an update read the towns,
	-- has last month's; it is made again once the reading is there
	return { token = s.token, month = month, counts = {}, n = 0, flushedAt = now, want = want, wantMonth = s.month }
end

local function merge(into, counts)
	for key, c in pairs(counts) do
		local t = into[key] or { 0, 0, 0 }
		into[key] = t
		for i = 1, 3 do t[i] = (tonumber(t[i]) or 0) + (c[i] or 0) end
	end
end

-- the buffer into the state's open month; one of another save (the Lua
-- state outlived a load) is dropped
local function flush(ctx, now)
	if not buf or buf.n == 0 then return end
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if s.token ~= buf.token then
		-- another save: what is buffered cannot be told apart, so it goes,
		-- and the buffer starts over on this save (as passenger_speed_xp)
		buf = newBuf(s, buf.month, now)
		return
	end
	s.cur = type(s.cur) == "table" and s.cur or {}
	merge(s.cur, buf.counts)
	ctx.state:set(s)
	buf.counts, buf.n, buf.flushedAt = {}, 0, now
	if buf.wantMonth ~= buf.month and s.month == buf.month then
		local counts, n = buf.counts, buf.n
		buf = newBuf(s, buf.month, now)
		buf.counts, buf.n = counts, n
	end
end

local function handleArrivals(ctx, param)
	local ents = param and param.entities
	local n = 0
	pcall(function() n = #ents end)
	if n == 0 then return end
	local now = engine.gameTime()
	local month = monthOf(now)
	if not month then return end
	if buf and month < buf.month then buf = nil end
	if not buf or buf.month ~= month then
		if buf then flush(ctx, now) end
		local s = ctx.state:get()
		if ctx.state:broken() then return end
		buf = newBuf(s, month, now)
		arrivals.newMonth(cache, month)
	elseif buf.wantMonth ~= month then
		-- the reading of this month may be there by now (an update ran)
		local s = ctx.state:get()
		if ctx.state:broken() then return end
		if s.month == month then
			local counts, n = buf.counts, buf.n
			buf = newBuf(s, month, buf.flushedAt)
			buf.counts, buf.n = counts, n
			if s.token ~= buf.token then buf.counts, buf.n = {}, 0 end
		end
	end
	-- no bonus town this month: nothing to count
	if next(buf.want) == nil then return end
	local function want(town) return buf.want[town] == true end
	for i = 1, n do
		local okE, person = pcall(function() return ents[i] end)
		if okE and person ~= nil then
			local town, tier = arrivals.classify(cache, nil, person, want)
			if town then
				local key = tostring(town)
				local c = buf.counts[key] or { 0, 0, 0 }
				buf.counts[key] = c
				c[tier + 1] = c[tier + 1] + 1
				buf.n = buf.n + 1
			end
		end
	end
	local ms = monthMs()
	if buf.n >= FLUSH_ARRIVALS or (ms and buf.n > 0 and now - (buf.flushedAt or now) >= ms / 10) then flush(ctx, now) end
end

-- Closes the counted month into s (passenger_speed_xp off): base's
-- experience of the arrivals x the extra of the multiplier read at the
-- start of that month. Returns the sends; the caller saves first.
local function closeMonth(ctx, s, month)
	local cur = type(s.cur) == "table" and s.cur or {}
	local carry = type(s.carry) == "table" and s.carry or {}
	s.cur, s.carry = {}, {}
	local sends, parts = {}, {}
	local exp = arrivals.expPerArrival()
	local keys = {}
	for k in pairs(cur) do keys[#keys + 1] = k end
	for k in pairs(carry) do if cur[k] == nil then keys[#keys + 1] = k end end
	table.sort(keys)
	local total = 0
	for _, key in ipairs(keys) do
		local town = tonumber(key)
		local extra = model.extra(s, key)
		if town and extra > 0 and engine.exists(town) and arrivals.developing(town) then
			local counts = cur[key] or { 0, 0, 0 }
			local f = arrivals.xpFactor(town)
			local m = 1 + extra
			local b = psxModel.bonus(counts, exp, f, m, m)
			local amount, left = arrivals.split(b, carry[key])
			if left > 0 then s.carry[key] = left end
			if amount > 0 then
				sends[#sends + 1] = { town, amount }
				total = total + amount
			end
			parts[#parts + 1] = string.format("%s %d/%d/%d x%.2f -> +%d;", engine.nameOf(town),
				tonumber(counts[1]) or 0, tonumber(counts[2]) or 0, tonumber(counts[3]) or 0, m, amount)
		end
	end
	ctx.log.over("prosperity bonus towns", #sends, 0, string.format(
		"month %s close (passenger_speed_xp off): bonus xp %d to %d towns, exp/arrival %s (arrivals tier 0/1/2, multiplier, sent): %s",
		tostring(month), total, #sends, tostring(exp), table.concat(parts, " ")):sub(1, LOG_CHUNK))
	return sends
end

-- per worker: the month this worker last saw read, so update skips the
-- state copy until the month changes. A Lua state can outlive a load: the
-- game time going back (an older save) forgets it.
local knownMonth, lastNow = nil, nil

local function newToken()
	return string.format("%d-%d", os.time(), math.random(1, 1000000000))
end

F.gameScript = {
	-- the arrivals (counted only while passenger_speed_xp is off); the
	-- card's read is a GUI event: it reaches guiHandleEvent only when the
	-- game script subscribes the name (CONTRIBUTING)
	events = { ARRIVE, card.EV_READ },
	stateVersion = 1,
	-- month: the month last read; towns: { [town] = { level, have, need,
	-- mult, hist, missing } } for the towns at fromLevel or more; cur /
	-- carry: own arrival counts and rounding carry (passenger_speed_xp
	-- off); token: tells this save's buffers from another save's
	init = function(_ctx) return { towns = {}, cur = {}, carry = {}, token = newToken() } end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		if now and lastNow and now < lastNow then knownMonth, buf = nil, nil end
		lastNow = now
		local month = monthOf(now)
		if not month then return end
		-- this worker's counts of a month that is over
		if buf and buf.month < month then flush(ctx, now) end
		if knownMonth == month then return end
		local s = ctx.state:get()
		-- a worker that cannot read the state would read every town each
		-- update and save nothing
		if ctx.state:broken() then return end
		if s.month ~= month then
			-- a slice saved before the own count existed
			if s.token == nil then s.token = newToken() end
			local sends = {}
			if ctx.isOn("passenger_speed_xp") == true then
				-- passenger_speed_xp pays this month: nothing of ours is due
				s.cur, s.carry = {}, {}
			elseif s.month ~= nil and s.month < month then
				sends = closeMonth(ctx, s, s.month)
			else
				s.cur = {}
			end
			local t0 = os.time()
			local sum = readTowns(ctx, s)
			s.month = month
			ctx.state:set(s)
			for _, x in ipairs(sends) do arrivals.send(x[1], x[2]) end
			monthLine(ctx, month, sum, os.time() - t0)
		end
		knownMonth = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if id ~= "SimPersonSystem" or name ~= ARRIVE then return nil end
		-- passenger_speed_xp counts them and adds our extra
		if ctx.isOn("passenger_speed_xp") == true then return nil end
		handleArrivals(ctx, param)
		return nil
	end,
	-- passenger_speed_xp checks isOn too; the slice goes so a switch back on
	-- does not pay on a stale count
	onDisable = function(ctx)
		ctx.state:set({ towns = {}, cur = {}, carry = {}, token = newToken() })
		knownMonth, lastNow, buf = nil, nil, nil
	end,
}

-- GUI: TICK every few seconds (the card re-reads), and the card's lines
local TICK_SECONDS = 3
local TICK_FRAMES = 120
-- by the clock; by frames (the first, then every TICK_FRAMES-th) without one
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES, { firstFrame = true })

local function cardOf(ctx, town)
	local lang = text.language()
	local s = ctx.gameState and ctx.gameState:get() or nil
	local entry = type(s) == "table" and type(s.towns) == "table" and s.towns[tostring(town)] or nil
	local level = nil
	if not entry then level = levelOf(base(TOWN_CARGO_UTIL), town) end
	return card.build({
		tr = function(key) return text.get(F.id, key, card.STRINGS[key], lang) end,
		entry = entry,
		level = level,
		names = cargoName,
		icons = cargoIcon,
	})
end

F.gui = {
	update = function(_ctx)
		if not tick() then return end
		pcall(api.gui.fireReactEvent, card.EV_TICK, {})
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= card.EV_READ then return nil end
		local town = type(param) == "table" and tonumber(param.town) or nil
		if not town then return nil end
		return cardOf(ctx, town)
	end,
}

return F
