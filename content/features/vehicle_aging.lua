-- Vehicle ageing (decisions D-20261115-08, D-20261116-62, D-20261215-07):
-- in vanilla a vehicle costs the same and pollutes the same after a
-- hundred years as on its first day. Here nothing changes until its
-- lifespan is over; then its running cost rises by 3% for every year past
-- it, without a cap (a monthly surcharge), its pollution to x2 over 10
-- years and its noise to x1.25 over 5, both staying there (an entry in
-- vanilla's vehicle modifier table). Speed and comfort stay as they are.
-- The values are fixed (model.RATES, read through model.rates): the three
-- settings of the old maxima are gone (the player's answer "A",
-- 2026-12-15); a save's leftover values are not read.
--
-- How (vehicle_aging/model.lua has the arithmetic):
-- 1. Once a game month (game time / (default year duration / 12), as
--    passenger_speed_xp counts months) every transport vehicle is looked
--    at. Each part's years past its lifespan (0 before, no cap) are
--    averaged over the consist's powered parts (all parts when that cannot
--    be told or none is powered; model.agingParts, D-20261128-10) and
--    rounded up to half a year: y. The three scales come from y, so a
--    vehicle's entry changes twice a year at most (and no more once noise
--    and pollution are at their maxima), and only the vehicles whose
--    entry changed get an event (at most MAX_SENDS per update; the rest
--    in the next updates of the month).
-- 2. Noise and pollution: not written here. Vanilla's vehicle_modifier
--    script (base content/vehicle/vehicle_modifier.script.tl) keeps per
--    vehicle one entry per sender and writes the vehicle's four scales from
--    its entries alone (1 + sum(value - 1)) whenever one changes; it does so
--    for the landmarks (landmarks.script: when a landmark's effect changes
--    and whenever a vehicle's closest town changes, the C++ event
--    OnVehicleClosestTownChanged) and for missions. A scale written by
--    anyone else is gone at its next write, as this feature's own writes
--    were: in game 2026-11-16 4 to 10 ships a month were back at 1 / 1,
--    which ships passing lighthouse towns (WATER speed x1.2) would explain
--    (not measured).
--    So the scales at y go in as this feature's entry (model.MODIFIER_ID,
--    the event "VehicleModifier" / "ChangeModifier"), Noise and Pollution
--    only, each its own value; vanilla adds them to the others (a
--    landmark's -20 % and ours +25 % make +5 %, not x1.25 x0.8). y back at
--    0 (replaced parts), or the feature switched off (onDisable): an empty
--    entry, which takes ours out. Vehicles sold or gone: vanilla's script
--    drops their entries itself (its update). s.veh holds the values sent
--    per vehicle, so an entry is sent once, not every month; vanilla's
--    script also skips an entry equal to the one it has (deepEquals).
--    Vanilla's script subscribes to the event at initNewGame: a new game
--    (AoM's target) has it.
-- 3. Running cost: getRunningCost (a year, what the engine charges) x
--    (cost scale - 1) / 12 a month, booked in MAINTENANCE / VEHICLE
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
-- 5. The month line counts the vehicles with our entry whose scales read
--    1 / 1 at the next month (an entry not in effect: vanilla's script not
--    subscribed, or the event not taken), with a few ids.
-- Commands go from update only, without a callback, and not between a
-- build's pre and post event (price_index.lua).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local partsReader = require "hummer_age_of_mobility::/features/vehicle_aging/parts.lua"
-- the react state's report of the age in vanilla's windows, kept here for
-- the readout (age_display.remember)
local ageDisplay = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"
local lifespansModel = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"

local F = {}

F.id = "vehicle_aging"
F.name = { ja = "車両の経年劣化", en = "Vehicle ageing" }
F.description = {
	ja = "耐用年数を過ぎた車両は、運行費が、過ぎた1年ごとに元の額の3%ずつ増えます（上限なし、毎月の上乗せ請求）。公害は10年で2倍、騒音は5年で1.25倍まで増え、そこで止まります。耐用年数までは何も変わらず、速さも変わりません。車両を買い替えれば元に戻ります。オフにすると、付けた騒音・公害の倍率を元に戻します。",
	en = "Vehicles past their lifespan get dearer to run, dirtier and noisier. Their running cost goes up without limit, by 3% of the base running cost for each year past the lifespan (billed monthly). Their pollution grows to x2 over 10 years and their noise to x1.25 over 5 years, and both stay there. Nothing changes before the lifespan, and speed never changes. Replacing the vehicle resets it. Switched off, the noise and pollution scales it set are put back.",
}
F.defaultEnabled = true

-- the vehicle window's card (model.vehicleView)
F.strings = {
	card_title = { ja = "経年劣化", en = "Ageing" },
	card_cost_tip = { ja = "ランニングコストの上乗せ", en = "Running cost surcharge" },
	card_pollution_tip = { ja = "公害の増加", en = "More pollution" },
	card_noise_tip = { ja = "騒音の増加", en = "More noise" },
	-- the bar (D-20261216-01): {1} the age in whole years, not stopped at
	-- the lifespan ("66/35"), {2} the lifespan (model.yearsText, "22.5"),
	-- both of the part whose lifespan ends first (model.vehicleView)
	card_bar = { ja = "{1}/{2}年", en = "{1}/{2} years" },
	-- the bar's tooltip (D-20261216-15), before and past the lifespan
	-- alike: {1} the running cost's rise a year, {2} pollution's years to
	-- its maximum, {3} that maximum, {4} noise's years, {5} its maximum
	-- (percent from model.rates; years as model.yearsText writes them)
	card_bar_tip = {
		ja = "耐用年数を過ぎると、ランニングコストが年に元の額の+{1}%ずつ上がり続け、\n公害は{2}年で+{3}%、騒音は{4}年で+{5}%まで増えます。",
		en = "Once past its lifespan, the vehicle's running cost rises by {1}% of its base every year, without limit;\nits pollution grows to +{3}% over {2} years and its noise to +{5}% over {4} years.",
	},
	-- after card_bar_tip, only for a consist whose years leave parts out
	-- (model.agingParts: the unpowered ones)
	card_bar_tip_unpowered = { ja = "動力のない客車・貨車・付随車の年数は数えません。", en = "Unpowered coaches, wagons and trailers do not count towards the age." },
	card_renew = { ja = "買い替えると元に戻ります。", en = "Replacing the vehicle sets this back." },
}

local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"
-- GUI events (model.lua: the vehicle window's script reads them too)
local EV_READ = model.EV_READ
local EV_TICK = model.EV_TICK

-- events a single update may send (the rest go in the next updates)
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
-- the month line: vehicles with our entry but at 1 / 1, shown by id, at
-- most this many
local UNSCALED_EXAMPLES = 5
-- the lifespan line: distinct lifespans shown, at most this many
local SPAN_VALUES = 12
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

-- The parts' reads (vehicle_aging/parts.lua, shared with the age in
-- vanilla's windows, age_display.lua): lifespans, names, powered, the
-- parts of a consist. Per Lua state, a cache any worker may rebuild.
local reader = partsReader.new()
local lifespanMs = reader.lifespanMs
local modelName = reader.modelName
local partsOf = reader.partsOf

-- base's stand-ins for models missing from the game (parts.lua)
local isPlaceholder = lifespansModel.isPlaceholder

-- the vehicle's scales now (the month line's check of our entries)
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

-- This feature's entry in vanilla's vehicle modifier table: noise and
-- pollution, or (both nil) taken out (model.changer). Vanilla's
-- vehicle_modifier script writes the scales.
local function sendEntry(vehicle, noise, pollution)
	return pcall(function()
		-- no callback: not allowed from a game script's update
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "VehicleModifier", "ChangeModifier", model.changer(vehicle, noise, pollution)))
	end)
end

-- A vehicle's record in s.veh as { n, p, y, yr, c } (or nil): n, p the
-- entry's values sent (nil: none in vanilla's table), y and yr the month's
-- y (rounded, raw), c the month's bill. A number is the layout before
-- D-20261215-07 (one value sent for noise and pollution alike): read as
-- that entry, so the next pass sends the new values (or takes it out).
-- Anything else unreadable counts as no entry.
local function record(v)
	if type(v) == "number" then return { n = v, p = v } end
	if type(v) ~= "table" then return nil end
	return { n = tonumber(v.n), p = tonumber(v.p), y = tonumber(v.y), yr = tonumber(v.yr), c = tonumber(v.c) }
end

-- the record's entry as the month line writes it
local function entryText(rec)
	return string.format("p x%.4f n x%.4f", rec.p or 1, rec.n or 1)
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
	-- a month of the game's clock, as the costs; an older version's bill
	-- does not say how many it was for
	local months = last and tonumber(last.months) or 0
	local tableMonth = months > 0 and tonumber(last.vehicle) and tonumber(last.vehicle) / months or nil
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
	return { total = 0, aged = 0, buckets = { 0, 0, 0, 0 }, sent = 0, removed = 0, failed = 0, firstErr = nil,
		entries = 0, unscaled = 0, unscaledEx = {}, more = false, bill = {}, billTotal = 0, rcAll = 0, rcCount = 0, rcFail = 0,
		stNew = { sum = 0, n = 0 }, stOld = { sum = 0, n = 0 }, models = {} }
end

-- what this pass does with one vehicle
local function vehicleStep(ctx, s, v, month, now, yMs, rates, first, measure, st)
	local key = tostring(v)
	local tv = engine.getComp(v, CT().TRANSPORT_VEHICLE)
	if not tv then return end
	st.total = st.total + 1
	local parts = partsOf(tv)
	local y, yRaw = model.overYears(parts, now, yMs)
	local rec = record(s.veh[key])
	-- the entry in vanilla's table as far as this feature knows (nil, nil: none)
	local hasN, hasP = rec and rec.n or nil, rec and rec.p or nil
	if y > 0 then
		st.aged = st.aged + 1
		local b = model.bucket(y)
		st.buckets[b] = st.buckets[b] + 1
	end
	local charge
	if first then
		-- our entry, sent in an earlier pass: does the vehicle show it? 1 / 1
		-- with an entry above 1 means it is not in effect (vanilla's landmarks
		-- each change one scale, none cancels both). It is sent again below:
		-- the record alone would keep it from ever going again, and vanilla's
		-- script skips an entry it already has
		if hasN or hasP then
			st.entries = st.entries + 1
			local _, cur = scalesOf(tv)
			-- one vehicle's entry and scales as they are, for the in-game check
			-- (vanilla adds the entries: a landmark's 0.8 and ours 1.25 read 1.05)
			st.sample = st.sample or string.format("%s %s: entry %s, now p %.4f n %.4f",
				carrierName(field(tv, "carrier")), key, entryText(rec), cur.pollutionScale, cur.noiseScale)
			if model.same(cur.pollutionScale, 1) and model.same(cur.noiseScale, 1) then
				st.unscaled = st.unscaled + 1
				if #st.unscaledEx < UNSCALED_EXAMPLES then
					st.unscaledEx[#st.unscaledEx + 1] = string.format("%s (entry %s, %s)", key, entryText(rec), carrierName(field(tv, "carrier")))
				end
				hasN, hasP = nil, nil
			end
		end
		local rc
		if y > 0 or measure then
			rc = runningCost(v)
			if not rc then st.rcFail = st.rcFail + 1 end
		end
		charge = 0
		if y > 0 and rc then
			charge = model.monthlyCharge(rc, model.costScale(y, rates))
			if charge > 0 then
				local carrier = carrierName(field(tv, "carrier"))
				st.bill[carrier] = (st.bill[carrier] or 0) + charge
				st.billTotal = st.billTotal + charge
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
				local bucket = (y > 0 and st.stOld) or (oldest and oldest < NEW_SHARE and st.stNew) or nil
				if bucket then bucket.sum, bucket.n = bucket.sum + sum / n, bucket.n + 1 end
			end
		end
	end
	-- the record: the entry as sent so far, the month's y and bill (the
	-- read-out's figures, model.EV_READ and docs/vehicle_aging_ingame.md);
	-- a later pass of the month keeps the first pass's y and bill
	local out = { n = rec and rec.n or nil, p = rec and rec.p or nil, y = rec and rec.y or nil, yr = rec and rec.yr or nil, c = rec and rec.c or nil }
	if first then out.y, out.yr, out.c = y, model.round(yRaw, 3), charge end
	local function keep()
		if out.n or out.p or (out.y or 0) > 0 then s.veh[key] = out else s.veh[key] = nil end
	end
	-- the entry: sent when one of its values changes (both nil: taken out)
	local tn, tp = model.entryValues(y, rates)
	local function eq(a, b) return (a == nil and b == nil) or (a ~= nil and b ~= nil and model.same(a, b)) end
	if eq(tn, hasN) and eq(tp, hasP) then
		keep()
		return
	end
	if st.sent >= MAX_SENDS then
		st.more = true
		keep()
		return
	end
	local ok, err = sendEntry(v, tn, tp)
	if ok then
		st.sent = st.sent + 1
		if tn == nil and tp == nil then st.removed = st.removed + 1 end
		out.n, out.p = tn, tp
	else
		st.failed = st.failed + 1
		st.firstErr = st.firstErr or err
	end
	keep()
end

local function summary(ctx, month, st, yMs, r)
	local per = {}
	for _, c in ipairs(CARRIERS) do
		if st.bill[c] then per[#per + 1] = c .. " " .. money(st.bill[c]) end
	end
	ctx.log.info(string.format("month %d (%s): %d vehicles, %d past their lifespan (years past <=5: %d, <=10: %d, <=20: %d, >20: %d) | modifier entries: %d sent (%d of them taken out)%s%s, %d of %d entries from earlier months at 1 / 1 (sent again)%s%s | ageing bill %s%s (%s) | running cost +%s%% a year, pollution x%s over %s years, noise x%s over %s years (%d ms a year)",
		month, tostring(gameYear() or "?"), st.total, st.aged, st.buckets[1], st.buckets[2], st.buckets[3], st.buckets[4],
		st.sent, st.removed, st.more and " (more in the next updates)" or "", st.failed > 0 and (", " .. st.failed .. " failed: " .. tostring(st.firstErr)) or "",
		st.unscaled, st.entries, #st.unscaledEx > 0 and (" (e.g. " .. table.concat(st.unscaledEx, ", ") .. ")") or "",
		st.sample and ("; " .. st.sample) or "",
		money(st.billTotal), #per > 0 and (" = " .. table.concat(per, ", ")) or "",
		ctx.isOn("price_index") == true and "price index in it: getRunningCost holds it, price_index writes it into the models" or "nominal",
		model.percentText(1 + r.costPerYear), model.scaleText(r.pollutionMax), model.yearsText(r.pollutionYears),
		model.scaleText(r.noiseMax), model.yearsText(r.noiseYears), yMs))
end

local function pass(ctx, s, now, month, yMs)
	local rates = model.rates()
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
		local okV, err = pcall(vehicleStep, ctx, s, v, month, now, yMs, rates, first, measure, st)
		if not okV then
			st.failed = st.failed + 1
			st.firstErr = st.firstErr or err
		end
	end
	-- vehicles sold or gone: vanilla's script drops their entries (its
	-- update), the records go here. Only those not listed (or no longer
	-- there): a vehicle that could not be read this once keeps its record
	-- (its entry is still in vanilla's table)
	for key in pairs(s.veh) do
		if not listed[key] and not engine.exists(tonumber(key)) then s.veh[key] = nil end
	end
	local prevBill = type(s.last) == "table" and s.last.bill or nil
	if first then
		s.last = { month = month, year = gameYear(), total = st.total, aged = st.aged, bill = st.billTotal }
		-- the month line's numbers for the telemetry recorder (the same st
		-- as summary() logs below); a later pass of the month (the rest of
		-- the commands) leaves it as the first pass counted, like s.last
		local v = {}
		-- (D-20261215-07: the buckets are y's years, the fixed rates replace
		-- the former settings' maintenance_x / emissions_x / ramp_years)
		for k, x in pairs({ vehicles = st.total, past_life = st.aged, y05 = st.buckets[1], y10 = st.buckets[2],
			y20 = st.buckets[3], y20plus = st.buckets[4], bill = st.billTotal, cost_per_year = rates.costPerYear,
			pollution_max = rates.pollutionMax, pollution_years = rates.pollutionYears, noise_max = rates.noiseMax,
			noise_years = rates.noiseYears, sent = st.sent, failed = st.failed, entries = st.entries, unscaled = st.unscaled }) do
			x = tonumber(x)
			if x ~= nil and x == x then v[k] = x end
		end
		s.month_summary = { month = month, v = v }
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
				if not okB then
					ctx.log.warn("ageing bill for " .. c .. " not sent: " .. tostring(errB))
				else
					-- the journal's sign: a cost is negative (core/bill_ring.lua)
					billRing.note(ctx, c, "aging", -a)
				end
			end
		end
		summary(ctx, month, st, yMs, rates)
		if measure then measureLines(ctx, s, month, st, yMs, prevBill) end
	elseif not st.more then
		ctx.log.info(string.format("month %d: the rest of the modifier entries sent (%d)", month, st.sent))
	end
	ctx.log.over("month pass seconds", os.time() - t0, SLOW_PASS_SECONDS, st.total .. " vehicles")
end

-- per worker, only to skip work: the month this worker saw done, and its
-- last look (os.time) while one is still open
local doneMonth, lastLook = nil, nil

local function update(ctx)
	local now = engine.gameTime()
	local yMs = yearMs()
	if not now or not yMs then return end
	local month = math.floor(now / (yMs / 12))
	if doneMonth == month then return end
	local t = os.time()
	if lastLook == t then return end
	lastLook = t
	local s = ctx.state:get()
	-- nothing set here would be written, and the events would go again
	if ctx.state:broken() then return end
	if tonumber(s.month) == month and not s.more then
		doneMonth = month
		return
	end
	if inBuild(s) then return end
	pass(ctx, s, now, month, yMs)
	if not s.more then doneMonth = month end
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

-- switched off: this feature's entries come out of vanilla's table, which
-- then writes the vehicles' scales from the others' entries (or 1)
local function disable(ctx)
	local s = ctx.state:get()
	if ctx.state:broken() then error("game state unreadable: the entries are taken out on a later try") end
	if inBuild(s) then error("a build is in progress: the entries are taken out on a later try") end
	local out, failed = 0, 0
	local firstErr
	for key, x in pairs(type(s.veh) == "table" and s.veh or {}) do
		local v = tonumber(key)
		local rec = record(x)
		-- a gone vehicle's entry vanilla drops itself (and an event for it
		-- would log an error there); a record without an entry has nothing
		-- to take out
		if v and engine.exists(v) and rec and (rec.n or rec.p) then
			local ok, err = sendEntry(v, nil, nil)
			if ok then out = out + 1 else
				failed = failed + 1
				firstErr = firstErr or err
			end
		end
	end
	ctx.state:set(init(ctx))
	doneMonth, lastLook = nil, nil
	ctx.log.info(string.format("switched off: %d vehicles' noise and pollution entries taken out%s",
		out, failed > 0 and (", " .. failed .. " failed: " .. tostring(firstErr)) or ""))
end

-- 2 -> 3: veh's numbers (one value for noise and pollution) become
-- records (record() reads them so too); the rest is kept, so a month
-- already billed is not billed again. Older layouts start over, as before.
local function migrate(fs, from, ctx)
	if from ~= 2 or type(fs) ~= "table" then return init(ctx) end
	local veh = {}
	for k, x in pairs(type(fs.veh) == "table" and fs.veh or {}) do veh[k] = record(x) end
	fs.veh = veh
	return fs
end

F.gameScript = {
	events = { PRE_BUILD, POST_BUILD, EV_READ },
	-- veh: { [tostring(vehicle)] = { n, p, y, yr, c } } (record()): the
	-- values of this feature's entry in vanilla's vehicle modifier table
	-- (noise, pollution; nil when none was sent), and the month's y (rounded
	-- and raw) and bill, for the vehicles past their lifespan or with an
	-- entry; month: the last month passed; more: that month still has
	-- events to send; last: the month's figures for the AoM window ({ month,
	-- year, total, aged, bill }); month_summary: the month line's numbers for
	-- the telemetry; measured: passes with the measurement lines; inBuild:
	-- os.time of a build's pre event without its post yet. 2: veh held one
	-- number (noise and pollution alike); 1: the scales written
	-- ({ k, p, n, m, t }) when this feature wrote them itself
	stateVersion = 3,
	init = init,
	migrate = migrate,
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

local function fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) local v = args[tonumber(i)] return v ~= nil and tostring(v) or "" end))
end

-- The card's data for one vehicle (model.vehicleView), its parts, the
-- game time and the year's length; nil when it cannot be read or never
-- ages. Reads only.
local function view(entity, lang)
	local v = tonumber(entity)
	if not v or not engine.exists(v) then return nil end
	local tv = engine.getComp(v, CT().TRANSPORT_VEHICLE)
	local now, yMs = engine.gameTime(), yearMs()
	if not tv or not now or not yMs then return nil end
	lang = lang or text.language()
	local parts = partsOf(tv)
	local card = model.vehicleView({ parts = parts, now = now, yMs = yMs, rates = model.rates(), lang = lang },
		function(k) return text.get(F.id, k, F.strings[k], lang) end, fill)
	if not card then return nil end
	return card, parts, now, yMs
end

-- The read answer for one vehicle: the card (view) and the numbers
-- behind it (the read-out, D-20261130-15): y (rounded up, as billed and
-- sent) and yRaw, the three scales at y, charge (this month's surcharge
-- at y from getRunningCost now; nil when it cannot be read), and from the
-- game script's record: entry { n, p } (the entry sent to vanilla's
-- table), billed / billedY (the bill and y of the month's first pass).
-- {} when it cannot be read or never ages. Main thread only (from
-- fireGuiScriptEvent), and from the read-only readout
-- (vehicle_aging/readout.lua calls F.gui.handleEvent, so its bar is the
-- one the window shows). The game state is read only.
local function vehicleLine(ctx, entity, lang)
	local card, parts, now, yMs = view(entity, lang)
	if not card then return {} end
	local v = tonumber(entity)
	local rates = model.rates()
	local y, yRaw = model.overYears(parts, now, yMs)
	local cost = model.costScale(y, rates)
	local rc = y > 0 and runningCost(v) or nil
	local out = { aging = card, y = y, yRaw = model.round(yRaw, 3), cost = cost,
		pollution = model.pollutionScale(y, rates), noise = model.noiseScale(y, rates),
		charge = y <= 0 and 0 or (rc and model.monthlyCharge(rc, cost) or nil) }
	local okS, s = pcall(function() return ctx.gameState and ctx.gameState:get() end)
	local rec = okS and type(s) == "table" and type(s.veh) == "table" and record(s.veh[tostring(v)]) or nil
	if rec then
		if rec.n or rec.p then out.entry = { n = rec.n, p = rec.p } end
		out.billed, out.billedY = rec.c, rec.y
	end
	return out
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
		-- a read without it (the readout's, an older window's) keeps the last
		if type(param) == "table" and type(param.display) == "table" then pcall(ageDisplay.remember, param.display, engine.gameTime()) end
		local e = type(param) == "table" and param.entity or nil
		return vehicleLine(ctx or {}, e)
	end,
}

return F
