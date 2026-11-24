-- Vehicle ageing (decisions D-20261115-08, D-20261116-62): in vanilla a
-- vehicle costs the same and pollutes the same after a hundred years as on
-- its first day. Here nothing changes until its lifespan is over; then,
-- over about ten years (a setting), its running cost rises to at most x2
-- (a monthly surcharge) and its noise and pollution to at most x1.5
-- (makeVehicleSetModifiersCmd). Speed and comfort stay as they are. The
-- numbers are provisional (settings).
--
-- How (vehicle_aging/model.lua has the arithmetic):
-- 1. Once a game month (game time / (default year duration / 12), as
--    passenger_speed_xp counts months) every transport vehicle is looked
--    at. Each part's factor is its time past the lifespan / the ramp (0..1);
--    the consist's factor is the mean of its parts', rounded up to 0.05, so
--    a vehicle's modifiers change 20 times over the ramp at most (twice a
--    year at 10 years) and only the
--    vehicles whose factor changed get a command (at most MAX_SENDS per
--    update; the rest in the next updates of the month).
-- 2. Noise and pollution scales: the vehicle's scale = base x (1 + 0.5 f),
--    base being whatever else set the scale (1 in vanilla). What this
--    feature multiplied in is kept per vehicle in the save, so the base is
--    the scale divided by it while the scale is the one written last; a
--    scale written by someone else since is taken as the base as it is
--    (model.plan). topSpeedScale and comfortScale are sent back as they are.
--    Switched off, each vehicle whose scales are still ours gets them
--    divided back (onDisable).
-- 3. Running cost: getRunningCost (a year, what the engine charges) x
--    (maintenance scale - 1) / 12 a month, booked in MAINTENANCE / VEHICLE
--    of the vehicle's carrier, the row of vanilla's running costs.
--    Not x the price index: with price_index on, getRunningCost holds it
--    already (price_index writes nominal x index into the models'
--    runningCosts, D-20261124-05; getRunningCost gave the written value in
--    game 2026-11-24), and price_index puts no surcharge on that row any
--    more (bill.BILL_RUNNING), so the index goes on this bill once.
--    Multiplying here as well would put it on twice (P x P). With
--    price_index off, getRunningCost is vanilla's nominal amount (from
--    the next load: until then the models keep the index last written).
-- 4. Vanilla's maintenance state (depots, maintenanceState of the parts)
--    has penalties of its own in C++ (getMaintenanceEmissionPenalty, ...).
--    Nothing was found that makes them depend on age; the first months'
--    log lines compare new and old vehicles' maintenanceState to check it
--    in game. The two multiply.
-- 5. Between two month passes the vehicles with this feature's scales are
--    looked at CHECKS_A_MONTH - 1 more times (by game time). A vehicle
--    whose scales are no longer the ones written gets them again then,
--    not only at the next month: in game (2046-11 .. 2047-03, 2026-11-16)
--    4 to 10 ships a month, a different few each month, were back at 1 / 1
--    by the next pass, and nothing else (no other carrier, no other mod's
--    command, no base Lua: base's vehicle_modifier script writes only for
--    missions). What resets them is in C++ and not known; these looks put
--    the scales back within a few game days and their log line says what
--    the vehicle was doing when it was found (state, load state, stop,
--    depot), to find the moment in game.
-- Commands go from update only, without a callback, and not between a
-- build's pre and post event (price_index.lua).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local lifespansModel = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"

local F = {}

F.id = "vehicle_aging"
F.name = { ja = "車両の経年劣化", en = "Vehicle ageing" }
F.description = {
	ja = "耐用年数を過ぎた車両は、そこから約10年（設定）かけて運行費が最大2倍（設定、毎月の上乗せ請求）に、騒音と公害が最大1.5倍（設定）になります。耐用年数までは何も変わらず、速さも変わりません。車両を買い替えれば元に戻ります。オフにすると、付けた騒音・公害の倍率を元に戻します。",
	en = "Vehicles past their lifespan get dearer to run and noisier and dirtier: over about 10 years (a setting) their running cost rises to at most x2 (a setting, billed monthly) and their noise and pollution to at most x1.5 (a setting). Nothing changes before the lifespan, and speed never changes. Replacing the vehicle resets it. Switched off, the noise and pollution scales it set are put back.",
}
F.defaultEnabled = true

-- Provisional values (D-20261116-62): x2 running cost and x1.5 emissions
-- over 10 years are the decision's numbers.
F.params = {
	{
		key = "maintenance",
		name = { ja = "運行費の最大倍率", en = "Running cost, at most" },
		tooltip = {
			ja = "耐用年数を過ぎてから、下の年数をかけてこの倍率まで上がる（購入画面に出る運行費に対して）。差額を毎月請求する。購入画面の運行費は物価指数で上がるので、請求額も一緒に上がる。",
			en = "Reached over the years below after the lifespan (against the running cost shown when buying). The difference is billed monthly. That running cost rises with the price index, and the bill with it.",
		},
		values = {
			{ value = 1.5, ja = "×1.5", en = "x1.5" },
			{ value = 2, ja = "×2", en = "x2" },
			{ value = 3, ja = "×3", en = "x3" },
		},
		default = 2,
	},
	{
		key = "emissions",
		name = { ja = "騒音・公害の最大倍率", en = "Noise and pollution, at most" },
		tooltip = {
			ja = "耐用年数を過ぎてから、下の年数をかけてこの倍率まで上がる。",
			en = "Reached over the years below after the lifespan.",
		},
		values = {
			{ value = 1.25, ja = "×1.25", en = "x1.25" },
			{ value = 1.5, ja = "×1.5", en = "x1.5" },
			{ value = 2, ja = "×2", en = "x2" },
		},
		default = 2,
	},
	{
		key = "ramp_years",
		name = { ja = "最大になるまでの年数", en = "Years to the maximum" },
		tooltip = {
			ja = "耐用年数を過ぎてから最大倍率になるまでの年数。その間は年数に比例して上がる。",
			en = "Years from the end of the lifespan to the maximum; the scales rise in proportion in between.",
		},
		values = {
			{ value = 5, ja = "5年", en = "5 years" },
			{ value = 10, ja = "10年", en = "10 years" },
			{ value = 20, ja = "20年", en = "20 years" },
		},
		default = 2,
	},
}

-- the vehicle window's card (model.vehicleView)
F.strings = {
	card_title = { ja = "経年劣化", en = "Ageing" },
	-- {1}: the age in whole years, {2}: the lifespan
	card_age = { ja = "{1}年（耐用年数 {2}年）", en = "{1} years (lifespan {2} years)" },
	card_cost_tip = { ja = "ランニングコストの上乗せ", en = "Running cost surcharge" },
	card_emission_tip = { ja = "公害・騒音の増加", en = "More pollution and noise" },
	-- the bar: years past the lifespan / years to the maximum
	card_bar = { ja = "{1}/{2}年", en = "{1}/{2} years" },
	card_bar_tip = {
		ja = "耐用年数を過ぎてから{1}年で最大（ランニングコスト +{2}%、公害・騒音 +{3}%）",
		en = "At the maximum {1} years after the lifespan (running cost +{2}%, pollution and noise +{3}%)",
	},
	card_renew = { ja = "買い替えると元に戻ります。", en = "Replacing the vehicle sets this back." },
	card_left = { ja = "耐用年数まで あと {1}年", en = "{1} years left of its lifespan" },
}

local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"
-- GUI events (model.lua: the vehicle window's script reads them too)
local EV_READ = model.EV_READ
local EV_TICK = model.EV_TICK

-- commands a single update may send (the rest go in the next updates)
local MAX_SENDS = 200
-- months (passes) after switching on with the measurement lines
local MEASURE_MONTHS = 3
-- real seconds a build's pre event may hold the commands back (a pre
-- without its post must not stop them for good; price_index.lua)
local BUILD_HOLD_SECONDS = 30
-- a "new" vehicle for the maintenanceState comparison: its oldest part
-- under this share of its lifespan
local NEW_SHARE = 0.25
-- the month's pass: a line when it takes longer (s, os.time)
local SLOW_PASS_SECONDS = 1
-- the month line: vehicles shown by id when their scales were changed
-- by someone else, at most this many; ids kept to tell the same ones
-- next month, at most this many
local FOREIGN_EXAMPLES = 5
local FOREIGN_KEEP = 50
-- the lifespan line: distinct lifespans shown, at most this many
local SPAN_VALUES = 12
-- looks a month at the vehicles with our scales, the month pass being the
-- first (6: about every 5 game days)
local CHECKS_A_MONTH = 6
-- a scale written less than this many days ago (of the default year) is
-- not looked at between the passes: its command may not be in yet
local HOLD_DAYS = 2
-- GUI: seconds between two ticks of the vehicle window
local TICK_SECONDS = 2
local TICK_FRAMES = 120

local CARRIERS = { "ROAD", "RAIL", "TRAM", "WATER", "AIR", "OTHER" }

------------------------------------------------------------------------
-- engine reads
------------------------------------------------------------------------

local function field(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

local function CT()
	return api.type.ComponentType
end

local function yearMs()
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	return y and y > 0 and y or nil
end

-- per Lua state: model id -> lifespan in game ms (false: none). Models do
-- not change while the game runs; a cache any worker may rebuild.
local lifespans = {}
local function lifespanMs(modelId)
	if modelId == nil then return nil end
	local c = lifespans[modelId]
	if c ~= nil then return c or nil end
	local ok, v = pcall(function() return api.res.modelRep.get(modelId).metadata.maintenance.lifespan end)
	v = ok and tonumber(v) or nil
	-- vehicle_util.getLifespan (vanilla): lifespan * 1000 against game ms
	local ms = v and v > 0 and v * 1000 or false
	lifespans[modelId] = ms
	return ms or nil
end

-- per Lua state: model id -> file name (false: unreadable): placeholders
-- and the measuring lines
local names = {}
local function modelName(modelId)
	if modelId == nil then return nil end
	local c = names[modelId]
	if c ~= nil then return c or nil end
	local ok, n = pcall(function() return api.res.modelRep.getName(modelId) end)
	n = ok and type(n) == "string" and n or false
	names[modelId] = n
	return n or nil
end

-- base's stand-ins for models missing from the game (a vehicle of a mod
-- no longer installed): ::/placeholders/missing_*.mdl, lifespan 1 s (rail,
-- tram, water) or 1e6 / 1e7 s (road, air). The same test as
-- vehicle_lifespans, which leaves them alone at load.
local isPlaceholder = lifespansModel.isPlaceholder

-- The lifespan a part ages by: none for a placeholder (the coordinator's
-- decision 2026-11-16: a removed mod's vehicle got the full ageing from
-- its stand-in's 1 s, which is not the player's doing), so it is left out
-- of the consist's factor like a model without a lifespan: no surcharge
-- and no scale from it, and a vehicle of placeholders only has factor 0
-- (the scales written before are put back by model.plan). A model whose
-- name cannot be read is taken as a real one: it ages by its lifespan.
local function ageLifespanMs(modelId)
	if isPlaceholder(modelName(modelId)) then return nil end
	return lifespanMs(modelId)
end

-- { { purchase, lifespan, state, model } ... } of a TRANSPORT_VEHICLE
local function partsOf(tv)
	local list = engine.vec(field(field(tv, "transportVehicleConfig"), "vehicles"))
	local out = {}
	for i = 1, engine.maxn(list) do
		local v = list[i]
		if v ~= nil then
			local id = field(field(v, "part"), "modelId")
			out[#out + 1] = {
				purchase = tonumber(field(v, "purchaseTime")),
				lifespan = ageLifespanMs(id),
				state = tonumber(field(v, "maintenanceState")),
				model = id,
			}
		end
	end
	return out
end

local function scalesOf(tv)
	local m = field(tv, "modifiers")
	return m, {
		pollutionScale = tonumber(field(m, "pollutionScale")) or 1,
		noiseScale = tonumber(field(m, "noiseScale")) or 1,
	}
end

local function carrierName(v)
	local E = field(field(api.type, "enum"), "Carrier")
	if E == nil or v == nil then return "OTHER" end
	for _, name in ipairs(CARRIERS) do
		if field(E, name) == v then return name end
	end
	return "OTHER"
end

local function runningCost(vehicle)
	local ok, v = pcall(function() return api.engine.util.vehicle.getRunningCost(vehicle) end)
	v = ok and tonumber(v) or nil
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return math.abs(v)
end

local function gameYear()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

------------------------------------------------------------------------
-- commands
------------------------------------------------------------------------

-- The vehicle's modifiers with new noise and pollution scales; speed and
-- comfort as the vehicle has them now (copied, then set again in case the
-- copy did not take them).
local function sendScales(vehicle, mods, pollution, noise)
	return pcall(function()
		local Mod = field(field(api.type, "TransportVehicle"), "Modifiers")
		local m
		if Mod and mods ~= nil then
			local ok, c = pcall(Mod.new, mods)
			if ok then m = c end
		end
		if m == nil and Mod then m = Mod.new() end
		if m == nil then m = api.type.Modifiers.new() end
		m.topSpeedScale = tonumber(field(mods, "topSpeedScale")) or 1
		m.comfortScale = tonumber(field(mods, "comfortScale")) or 1
		m.pollutionScale = pollution
		m.noiseScale = noise
		-- no callback: not allowed from a game script's update
		api.cmd.sendCommand(api.cmd.makeVehicleSetModifiersCmd(vehicle, m))
	end)
end

-- one journal entry (amount positive money, booked as a cost)
local function book(carrier, amount)
	return pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = -amount
		entry.time = -1
		entry.category.type = J.Type.MAINTENANCE
		entry.category.maintenance = J.Maintenance.VEHICLE
		entry.category.carrier = J.Carrier[carrier]
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
end

------------------------------------------------------------------------
-- the month's pass
------------------------------------------------------------------------

local function money(v)
	v = math.floor((tonumber(v) or 0) + 0.5)
	local s = tostring(math.abs(v))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then out = out:sub(2) end
	return (v < 0 and "-" or "") .. out
end

local function inBuild(s)
	local since = tonumber(s.inBuild)
	if not since then return false end
	local t = os.time()
	return t >= since and t - since < BUILD_HOLD_SECONDS
end

local function avg(a)
	return a.n > 0 and string.format("%.3f", a.sum / a.n) or "-"
end

-- The lifespan line of the measuring months. models: { [model id] =
-- parts counted }. The figures are by part (the old line took the median
-- of the distinct values, which says nothing), and the placeholders of
-- missing models are kept apart: their 1 s / 1e6 s lifespans showed as
-- "min 0.0, max 684.5 years" (in-game check 2026-11-16).
local function lifespanLine(month, models, yMs)
	local byMs, place, parts, placeParts = {}, {}, {}, 0
	local modelsN = 0
	for id, n in pairs(models) do
		modelsN = modelsN + 1
		local ms = lifespanMs(id)
		local name = modelName(id)
		if ms then
			if isPlaceholder(name) then
				placeParts = placeParts + n
				place[#place + 1] = string.format("%s x%d (%s s)", tostring(name), n, string.format("%.0f", ms / 1000))
			else
				local b = byMs[ms]
				if not b then
					b = { ms = ms, n = 0, name = name or ("model " .. tostring(id)) }
					byMs[ms] = b
				end
				b.n = b.n + n
				for _ = 1, n do parts[#parts + 1] = ms end
			end
		end
	end
	local list = {}
	for _, b in pairs(byMs) do list[#list + 1] = b end
	table.sort(list, function(a, b) return a.ms < b.ms end)
	table.sort(parts)
	table.sort(place)
	local function years(ms) return string.format("%.1f", ms / yMs) end
	local vals = {}
	for i = 1, math.min(#list, SPAN_VALUES) do
		vals[#vals + 1] = string.format("%s x%d (e.g. %s)", years(list[i].ms), list[i].n, list[i].name)
	end
	if #list > SPAN_VALUES then vals[#vals + 1] = string.format("... %d more", #list - SPAN_VALUES) end
	local median = #parts > 0 and (#parts % 2 == 1 and parts[(#parts + 1) / 2] or (parts[#parts / 2] + parts[#parts / 2 + 1]) / 2) or nil
	return string.format("measure month %d: lifespans of the parts (years = lifespan s x 1000 / default year %d ms): %d parts of %d models with a lifespan; by part: min %s, median %s, max %s years; years x parts: %s | placeholders of missing models (not in the figures, not aged): %d parts%s",
		month, yMs, #parts + placeParts, modelsN, parts[1] and years(parts[1]) or "-", median and years(median) or "-",
		parts[1] and years(parts[#parts]) or "-", #vals > 0 and table.concat(vals, ", ") or "none",
		placeParts, #place > 0 and (": " .. table.concat(place, ", ")) or "")
end

local function measureLines(ctx, s, month, st, yMs, prevBill)
	-- s.measured already counts this pass (pass() adds it before the lines)
	ctx.log.info(string.format("measure month %d (%d of %d): maintenanceState new (oldest part under %d%% of its lifespan) avg %s over %d, past lifespan avg %s over %d",
		month, tonumber(s.measured) or 0, MEASURE_MONTHS, math.floor(NEW_SHARE * 100), avg(st.stNew), st.stNew.n, avg(st.stOld), st.stOld.n))
	local pi = ctx.peek and ctx.peek("price_index") or nil
	local last = type(pi) == "table" and type(pi.last) == "table" and pi.last or nil
	local tableMonth = last and tonumber(last.vehicle) and tonumber(last.to) and tonumber(last.from) and
		tonumber(last.vehicle) / math.max(1, last.to - last.from) or nil
	local perMonth = st.rcAll / 12
	ctx.log.info(string.format("measure month %d: getRunningCost x vehicles = %s a year over %d vehicles (%d unreadable) = %s a month; finance table vehicle running costs %s a month%s -> ratio %s",
		month, money(st.rcAll), st.rcCount, st.rcFail, money(perMonth),
		tableMonth and money(tableMonth) or "-",
		tableMonth and (" (price_index's last bill, months " .. tostring(last.from) .. ".." .. tostring(last.to) ..
			", includes this feature's surcharge booked then: " .. money(tonumber(prevBill) or 0) .. " last month, not taken out)") or " (no price_index bill to compare with)",
		(tableMonth and tableMonth > 0) and string.format("%.3f", perMonth / tableMonth) or "-"))
	ctx.log.info(lifespanLine(month, st.models, yMs))
end

local function newStats()
	return { total = 0, aged = 0, buckets = { 0, 0, 0, 0 }, sent = 0, failed = 0, firstErr = nil, foreign = 0,
		kept = 0, recs = 0, more = false, bill = {}, billTotal = 0, rcAll = 0, rcCount = 0, rcFail = 0,
		stNew = { sum = 0, n = 0 }, stOld = { sum = 0, n = 0 }, models = {}, foreignIds = {}, foreignEx = {}, foreignAgain = 0 }
end

-- A vehicle whose scales are not the ones this feature wrote last: its id
-- for the month line (docs/vehicle_aging_ingame.md 4: every month 9-10 of
-- them, in game 2026-11-16) with what it has and what was written, its
-- state, line and models, to tell a reset (1, 1), another writer, a
-- command the engine did not take, or a missing model; and whether it was
-- one last month too.
local function foreignNote(s, st, key, tv, parts, cur, rec)
	if #st.foreignIds < FOREIGN_KEEP then st.foreignIds[#st.foreignIds + 1] = key end
	local last = type(s.foreign) == "table" and s.foreign or {}
	for _, k in ipairs(last) do
		if k == key then
			st.foreignAgain = st.foreignAgain + 1
			break
		end
	end
	if #st.foreignEx >= FOREIGN_EXAMPLES then return end
	local first, place = nil, false
	for _, p in ipairs(parts) do
		local n = modelName(p.model)
		first = first or n
		if isPlaceholder(n) then place = true end
	end
	local function f4(v) return tonumber(v) and string.format("%.4f", tonumber(v)) or tostring(v) end
	st.foreignEx[#st.foreignEx + 1] = string.format("%s (now p %s n %s, written p %s n %s x%s in month %s; state %s, line %s, %d parts, %s%s)",
		key, f4(cur.pollutionScale), f4(cur.noiseScale), f4(rec and rec.p), f4(rec and rec.n), f4(rec and rec.k), tostring(rec and rec.m),
		tostring(field(tv, "state")), tostring(field(tv, "line")), #parts, tostring(first), place and ", placeholder model" or "")
end

-- what this pass does with one vehicle
local function vehicleStep(ctx, s, v, month, now, rampMs, first, measure, st)
	local o = ctx.options
	local key = tostring(v)
	local tv = engine.getComp(v, CT().TRANSPORT_VEHICLE)
	if not tv then return end
	st.total = st.total + 1
	local parts = partsOf(tv)
	local f = model.vehicleFactor(parts, now, rampMs)
	local rec = s.veh[key]
	local mods, cur = scalesOf(tv)
	if f > 0 then
		st.aged = st.aged + 1
		local b = model.bucket(f)
		st.buckets[b] = st.buckets[b] + 1
	end
	if first then
		-- did the scales written in an earlier month stay (a load between)?
		if rec and tonumber(rec.m) and tonumber(rec.m) < month then
			st.recs = st.recs + 1
			if model.same(cur.pollutionScale, tonumber(rec.p)) and model.same(cur.noiseScale, tonumber(rec.n)) then st.kept = st.kept + 1 end
		end
		local rc
		if f > 0 or measure then
			rc = runningCost(v)
			if not rc then st.rcFail = st.rcFail + 1 end
		end
		if f > 0 and rc then
			local c = model.monthlyCharge(rc, f, o.maintenance)
			if c > 0 then
				local carrier = carrierName(field(tv, "carrier"))
				st.bill[carrier] = (st.bill[carrier] or 0) + c
				st.billTotal = st.billTotal + c
			end
		end
		if measure then
			if rc then st.rcAll, st.rcCount = st.rcAll + rc, st.rcCount + 1 end
			local oldest, sum, n = nil, 0, 0
			for _, p in ipairs(parts) do
				if p.model ~= nil and lifespanMs(p.model) then st.models[p.model] = (st.models[p.model] or 0) + 1 end
				if p.state then sum, n = sum + p.state, n + 1 end
				if p.purchase and p.lifespan then
					local share = (now - p.purchase) / p.lifespan
					if oldest == nil or share > oldest then oldest = share end
				end
			end
			if n > 0 then
				local bucket = (f > 0 and st.stOld) or (oldest and oldest < NEW_SHARE and st.stNew) or nil
				if bucket then bucket.sum, bucket.n = bucket.sum + sum / n, bucket.n + 1 end
			end
		end
	end
	-- a vehicle written this month waits: its command may not be in yet
	if rec and tonumber(rec.m) == month then return end
	local plan = model.plan(rec, cur, f, o.emissions, month)
	if not plan then return end
	if plan.foreign then
		st.foreign = st.foreign + 1
		foreignNote(s, st, key, tv, parts, cur, rec)
	end
	-- t: when it was written (game ms), for the looks between the passes
	if plan.rec then plan.rec.t = now end
	if plan.pollution == nil then
		s.veh[key] = plan.rec
		return
	end
	if st.sent >= MAX_SENDS then
		st.more = true
		return
	end
	local ok, err = sendScales(v, mods, plan.pollution, plan.noise)
	if ok then
		st.sent = st.sent + 1
		s.veh[key] = plan.rec
	else
		st.failed = st.failed + 1
		st.firstErr = st.firstErr or err
	end
end

local function summary(ctx, month, st, yMs, o)
	local per = {}
	for _, c in ipairs(CARRIERS) do
		if st.bill[c] then per[#per + 1] = c .. " " .. money(st.bill[c]) end
	end
	ctx.log.info(string.format("month %d (%s): %d vehicles, %d past their lifespan (factor <=0.25: %d, <=0.5: %d, <=0.75: %d, <=1: %d) | modifiers: %d sent%s%s, %d of %d kept since they were written, %d changed by someone else%s | ageing bill %s%s (%s) | x%s running cost, x%s emissions over %s years (%d ms a year)",
		month, tostring(gameYear() or "?"), st.total, st.aged, st.buckets[1], st.buckets[2], st.buckets[3], st.buckets[4],
		st.sent, st.more and " (more in the next updates)" or "", st.failed > 0 and (", " .. st.failed .. " failed: " .. tostring(st.firstErr)) or "",
		st.kept, st.recs, st.foreign, (tonumber(st.between) or 0) > 0 and (" (and " .. st.between .. " found and put back between last month's passes)") or "", money(st.billTotal), #per > 0 and (" = " .. table.concat(per, ", ")) or "",
		ctx.isOn("price_index") == true and "price index in it: getRunningCost holds it, price_index writes it into the models" or "nominal",
		tostring(o.maintenance), tostring(o.emissions), tostring(o.ramp_years), yMs))
	if st.foreign > 0 then
		ctx.log.info(string.format("month %d: changed by someone else: %d (%d of them last month too), e.g. %s",
			month, st.foreign, st.foreignAgain, table.concat(st.foreignEx, "; ")))
	end
end

local function pass(ctx, s, now, month, yMs)
	local o = ctx.options
	local rampMs = (tonumber(o.ramp_years) or 10) * yMs
	local first = tonumber(s.month) ~= month
	local measure = first and (tonumber(s.measured) or 0) < MEASURE_MONTHS
	local t0 = os.time()
	s.veh = type(s.veh) == "table" and s.veh or {}
	local ok, ids = pcall(engine.entitiesWith, CT().TRANSPORT_VEHICLE)
	if not ok then
		ctx.log.warn("vehicles not read: " .. tostring(ids))
		return
	end
	local st = newStats()
	local listed = {}
	for _, v in ipairs(ids) do
		listed[tostring(v)] = true
		local okV, err = pcall(vehicleStep, ctx, s, v, month, now, rampMs, first, measure, st)
		if not okV then
			st.failed = st.failed + 1
			st.firstErr = st.firstErr or err
		end
	end
	-- vehicles sold or gone: nothing to put back. Only those not listed (or
	-- no longer there): a vehicle that could not be read this once keeps its
	-- record, else next month its scale would count as the base and ours
	-- would be multiplied in twice
	for key in pairs(s.veh) do
		if not listed[key] and not engine.exists(tonumber(key)) then s.veh[key] = nil end
	end
	local prevBill = type(s.last) == "table" and s.last.bill or nil
	if first then
		st.between = tonumber(s.between)
		s.between = nil
		s.last = { month = month, year = gameYear(), total = st.total, aged = st.aged, bill = st.billTotal }
		-- the month line's numbers for the telemetry recorder (the same st
		-- as summary() logs below); a later pass of the month (the rest of
		-- the commands) leaves it as the first pass counted, like s.last
		local v = {}
		for k, x in pairs({ vehicles = st.total, past_life = st.aged, f025 = st.buckets[1], f050 = st.buckets[2],
			f075 = st.buckets[3], f100 = st.buckets[4], bill = st.billTotal, maintenance_x = o.maintenance,
			emissions_x = o.emissions, ramp_years = o.ramp_years, sent = st.sent, failed = st.failed, foreign = st.foreign }) do
			x = tonumber(x)
			if x ~= nil and x == x then v[k] = x end
		end
		s.month_summary = { month = month, v = v }
		-- for next month's "last month too" (ids only, at most FOREIGN_KEEP)
		s.foreign = #st.foreignIds > 0 and st.foreignIds or nil
		if measure then s.measured = (tonumber(s.measured) or 0) + 1 end
	end
	s.month = month
	s.more = st.more or nil
	-- the month is marked done before the bill goes out: the core writes the
	-- state when the hook returns, so a raise in the logs below does not
	-- send the bill again every second (a lost bill is less harm than a
	-- doubled one; price_index does the same)
	ctx.state:set(s)
	if first then
		for _, c in ipairs(CARRIERS) do
			local a = st.bill[c]
			if a and a > 0 then
				local okB, errB = book(c, a)
				if not okB then ctx.log.warn("ageing bill for " .. c .. " not sent: " .. tostring(errB)) end
			end
		end
		summary(ctx, month, st, yMs, o)
		if measure then measureLines(ctx, s, month, st, yMs, prevBill) end
	elseif not st.more then
		ctx.log.info(string.format("month %d: the rest of the modifier commands sent (%d)", month, st.sent))
	end
	ctx.log.over("month pass seconds", os.time() - t0, SLOW_PASS_SECONDS, st.total .. " vehicles")
end

-- a field as it is (false stays false, unlike field); "?" when unreadable
local function raw(t, k)
	if t == nil then return "?" end
	local ok, v = pcall(function() return t[k] end)
	return ok and tostring(v) or "?"
end

local function num4(v)
	return tonumber(v) and string.format("%.4f", tonumber(v)) or tostring(v)
end

-- What a vehicle found reset between the passes was doing, for the line:
-- the moment of a reset is what is looked for (docs/vehicle_aging_ingame.md)
local function resetNote(key, tv, parts, cur, rec, now, dayMs, again)
	local first, states = nil, {}
	for _, p in ipairs(parts) do
		first = first or modelName(p.model)
		states[#states + 1] = p.state and string.format("%.2f", p.state) or "?"
	end
	local function days(t)
		t = tonumber(t)
		if not t or not now or not dayMs or dayMs <= 0 then return "?" end
		return string.format("%.1f", (now - t) / dayMs)
	end
	-- lastLineStopDeparture: game ms like purchaseTime (engine.d.tl says
	-- "timestamp"; not checked in game): a wrong unit shows as odd days
	return string.format("%s (%s, %s%s; now p %s n %s, written p %s n %s %s days ago; line %s, state %s, load state %s, stop %s, days at terminal %s, depot %s, days in depot %s, maintenance station %s, doors open %s, stopped %s, sell on arrival %s, last departure %s days ago (%s), maintenance %s)",
		key, tostring(first), carrierName(field(tv, "carrier")), again and ", reset before" or "", num4(cur.pollutionScale), num4(cur.noiseScale),
		num4(rec.p), num4(rec.n), days(rec.t), raw(tv, "line"), raw(tv, "state"), raw(tv, "loadState"),
		raw(tv, "stopIndex"), raw(tv, "daysAtTerminal"), raw(tv, "depot"), raw(tv, "daysInDepot"), raw(tv, "maintenanceStation"),
		raw(tv, "doorsOpen"), raw(tv, "userStopped"), raw(tv, "sellOnArrival"),
		days(field(tv, "lastLineStopDeparture")), raw(tv, "lastLineStopDeparture"), table.concat(states, "/"))
end

-- A look between the passes: only the vehicles with our scales, only those
-- written HOLD_DAYS ago or more; one whose scales are not the ones written
-- gets them again (model.plan, someone else's scale as the base, as in the
-- month pass). Nothing is billed here. slot: the look's number (game time /
-- (month / CHECKS_A_MONTH)), saved so that another worker does not look again.
local function recheck(ctx, s, now, month, slot, yMs)
	local o = ctx.options
	local rampMs = (tonumber(o.ramp_years) or 10) * yMs
	local dayMs = yMs / 365
	local holdMs = HOLD_DAYS * dayMs
	s.veh = type(s.veh) == "table" and s.veh or {}
	local t0 = os.time()
	local found, sent, failed, firstErr, ex, more, again, other = 0, 0, 0, nil, {}, false, 0, 0
	-- ids reset before (the last month pass's and this month's looks'), and
	-- those found now go to the same list: the next month line's "last month
	-- too" then counts the looks' finds as well
	s.foreign = type(s.foreign) == "table" and s.foreign or {}
	local before = {}
	for _, k in ipairs(s.foreign) do before[k] = true end
	for key, rec in pairs(s.veh) do
		local v = tonumber(key)
		local tv = type(rec) == "table" and v and engine.exists(v) and engine.getComp(v, CT().TRANSPORT_VEHICLE) or nil
		local t = type(rec) == "table" and tonumber(rec.t) or nil
		-- no t: written before this version; then only when from an earlier month
		local old = tv and ((t and (now < t or now - t >= holdMs)) or (not t and tonumber(rec.m) and tonumber(rec.m) < month))
		if old then
			local mods, cur = scalesOf(tv)
			if not (model.same(cur.pollutionScale, tonumber(rec.p)) and model.same(cur.noiseScale, tonumber(rec.n))) then
				found = found + 1
				local wasBefore = before[key] == true
				if wasBefore then
					again = again + 1
				elseif #s.foreign < FOREIGN_KEEP then
					s.foreign[#s.foreign + 1] = key
					before[key] = true
				end
				local parts = partsOf(tv)
				if #ex < FOREIGN_EXAMPLES then ex[#ex + 1] = resetNote(key, tv, parts, cur, rec, now, dayMs, wasBefore) end
				-- put back here only a reset to the base (1 / 1, or the scale
				-- before ours): any other value taken as a base again and again
				-- (an engine going back to an older value of ours) would pile
				-- our factor up five times a month; that waits for the month pass
				local k = tonumber(rec.k) or 1
				local toBase = (model.same(cur.pollutionScale, 1) and model.same(cur.noiseScale, 1)) or
					(k > 0 and model.same(cur.pollutionScale, (tonumber(rec.p) or 0) / k) and model.same(cur.noiseScale, (tonumber(rec.n) or 0) / k))
				local plan = toBase and model.plan(rec, cur, model.vehicleFactor(parts, now, rampMs), o.emissions, month) or nil
				if not toBase then other = other + 1 end
				if plan then
					if plan.rec then plan.rec.t = now end
					if plan.pollution == nil then
						s.veh[key] = plan.rec
					elseif sent >= MAX_SENDS then
						more = true
					else
						local ok, err = sendScales(v, mods, plan.pollution, plan.noise)
						if ok then
							sent = sent + 1
							s.veh[key] = plan.rec
						else
							failed = failed + 1
							firstErr = firstErr or err
						end
					end
				end
			end
		end
	end
	if #s.foreign == 0 then s.foreign = nil end
	-- the rest (more than a batch) wait for the next look or the next month
	s.check = slot
	if found > 0 then s.between = (tonumber(s.between) or 0) + found end
	ctx.state:set(s)
	if found > 0 then
		ctx.log.info(string.format("month %d, look %d of %d between the passes: %d vehicles' scales found changed by someone else (%d of them reset before), %d sent again%s%s%s, e.g. %s",
			month, slot % CHECKS_A_MONTH, CHECKS_A_MONTH - 1, found, again, sent, more and " (more next look)" or "",
			other > 0 and (", " .. other .. " not back at their base, left to the month pass") or "",
			failed > 0 and (", " .. failed .. " failed: " .. tostring(firstErr)) or "", table.concat(ex, "; ")))
	end
	ctx.log.over("look between the passes seconds", os.time() - t0, SLOW_PASS_SECONDS, tostring(found) .. " found")
end

-- per worker, only to skip work: the month and the look this worker saw
-- done, and its last look (os.time) while one is still open
local doneMonth, doneSlot, lastLook = nil, nil, nil

local function update(ctx)
	local now = engine.gameTime()
	local yMs = yearMs()
	if not now or not yMs then return end
	local month = math.floor(now / (yMs / 12))
	local slot = math.floor(now / (yMs / 12 / CHECKS_A_MONTH))
	if doneMonth == month and doneSlot == slot then return end
	local t = os.time()
	if lastLook == t then return end
	lastLook = t
	local s = ctx.state:get()
	-- nothing set here would be written, and the commands would go again
	if ctx.state:broken() then return end
	if not (tonumber(s.month) == month and not s.more) then
		if inBuild(s) then return end
		-- the month pass looks at every vehicle: its look needs no other
		s.check = slot
		pass(ctx, s, now, month, yMs)
		if not s.more then doneMonth, doneSlot = month, slot end
		return
	end
	doneMonth = month
	if tonumber(s.check) == slot then
		doneSlot = slot
		return
	end
	if inBuild(s) then return end
	recheck(ctx, s, now, month, slot, yMs)
	doneSlot = slot
end

local function markBuild(ctx, name)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if name == PRE_BUILD then
		s.inBuild = os.time()
	else
		if not s.inBuild then return end
		s.inBuild = nil
	end
	ctx.state:set(s)
end

local function init(_ctx)
	return {}
end

-- switched off: the scales this feature multiplied in come out again,
-- where they are still the ones it wrote
local function disable(ctx)
	local s = ctx.state:get()
	if ctx.state:broken() then error("game state unreadable: the scales are put back on a later try") end
	if inBuild(s) then error("a build is in progress: the scales are put back on a later try") end
	local back, left, failed = 0, 0, 0
	local firstErr
	for key, rec in pairs(type(s.veh) == "table" and s.veh or {}) do
		local v = tonumber(key)
		local tv = v and engine.exists(v) and engine.getComp(v, CT().TRANSPORT_VEHICLE) or nil
		if tv then
			local mods, cur = scalesOf(tv)
			local r = model.restore(rec, cur)
			if r then
				local ok, err = sendScales(v, mods, r.pollution, r.noise)
				if ok then back = back + 1 else
					failed = failed + 1
					firstErr = firstErr or err
				end
			else
				left = left + 1
			end
		end
	end
	ctx.state:set(init(ctx))
	doneMonth, doneSlot, lastLook = nil, nil, nil
	ctx.log.info(string.format("switched off: %d vehicles' noise and pollution scales put back, %d left (changed by someone else since)%s",
		back, left, failed > 0 and (", " .. failed .. " failed: " .. tostring(firstErr)) or ""))
end

F.gameScript = {
	events = { PRE_BUILD, POST_BUILD, EV_READ },
	-- veh: { [tostring(vehicle)] = { k, p, n, m, t } } for the vehicles
	-- this feature scaled (model.plan; t: game ms written, added later, so
	-- older records have none); month: the last month passed; check: the
	-- last look (slot) between the passes; between: resets those looks found
	-- since the month pass (its line); more:
	-- that month still has commands to send; last: the month's figures for
	-- the AoM window ({ month, year, total, aged, bill }); measured: passes
	-- with the measurement lines; inBuild: os.time of a build's pre event
	-- without its post yet; foreign: ids of last month's vehicles whose
	-- scales someone else had changed (the month line, at most FOREIGN_KEEP)
	stateVersion = 1,
	init = init,
	update = function(ctx, _dt)
		update(ctx)
	end,
	handleEvent = function(ctx, _src, _id, name, _param)
		if name == PRE_BUILD or name == POST_BUILD then markBuild(ctx, name) end
		return nil
	end,
	onDisable = disable,
}

------------------------------------------------------------------------
-- GUI: the vehicle window's line
------------------------------------------------------------------------

-- The card's data for one vehicle ({ aging = model.vehicleView, f });
-- {} when it cannot be read or never ages. Main thread only (from
-- fireGuiScriptEvent).
local function fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) local v = args[tonumber(i)] return v ~= nil and tostring(v) or "" end))
end

local function vehicleLine(ctx, entity, lang)
	local v = tonumber(entity)
	if not v or not engine.exists(v) then return {} end
	local tv = engine.getComp(v, CT().TRANSPORT_VEHICLE)
	local now, yMs = engine.gameTime(), yearMs()
	if not tv or not now or not yMs then return {} end
	local o = ctx.options
	lang = lang or text.language()
	local view = model.vehicleView({
		parts = partsOf(tv), now = now, yMs = yMs,
		ramp = tonumber(o.ramp_years) or 10, maint = o.maintenance, em = o.emissions,
	}, function(k) return text.get(F.id, k, F.strings[k], lang) end, fill)
	if not view then return {} end
	return { aging = view, f = view.bar and view.bar.value or 0 }
end

-- per GUI Lua state, only to skip work: by the clock, by frames without one
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES)

F.gui = {
	update = function(_ctx)
		if not tick() then return end
		if api and api.gui and api.gui.fireReactEvent then pcall(api.gui.fireReactEvent, EV_TICK, {}) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= EV_READ then return nil end
		local e = type(param) == "table" and param.entity or nil
		return vehicleLine(ctx, e)
	end,
}

return F
