-- vehicle_aging: past its lifespan a vehicle's running cost rises to x2
-- (a monthly surcharge) and its noise and pollution to x1.5 over 10 years;
-- before that nothing changes, speed never.
local T = ...

local f = T.feature("vehicle_aging")
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"

-- the mock's default year: 1200 game ms, a month 100 ms
local YEAR = 1200
local MONTH = YEAR / 12
-- a model with a 30-year lifespan (vanilla: lifespan * 1000 = game ms)
local LIFE_YEARS = 30
local LIFESPAN = LIFE_YEARS * YEAR / 1000
local MODEL, MODEL_SHORT, MODEL_NONE = 1, 2, 3

local J = {
	Type = { MAINTENANCE = 4 },
	Maintenance = { VEHICLE = 0, INFRASTRUCTURE = 1, VEHICLE_MAINTENANCE = 3 },
	Construction = { STREET = 0, TRACK = 1 },
	Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, OTHER = 3, AIR = 4, WATER = 5 },
}
local CARRIER_ENUM = { ROAD = 10, RAIL = 11, TRAM = 12, OTHER = 13, AIR = 14, WATER = 15 }

local function world()
	local w = T.mock.world()
	w.year = 1990
	w.runningCost = {}
	w.lifespans = { [MODEL] = LIFESPAN, [MODEL_SHORT] = LIFESPAN / 2, [MODEL_NONE] = 0 }
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.JournalEntry = {
		Type = J.Type, Maintenance = J.Maintenance, Construction = J.Construction, Carrier = J.Carrier,
		new = function() return { category = {} } end,
	}
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.cmd.makeJournalBookAssetCmd = function(player, entry, pos)
		return { kind = "journal", player = player, entry = entry, pos = pos }
	end
	-- the engine's Modifiers: new() at 1.0, new(other) a copy
	api.type.TransportVehicle = { Modifiers = { new = function(o)
		local m = { topSpeedScale = 1, noiseScale = 1, pollutionScale = 1, comfortScale = 1 }
		if o then for _, k in ipairs({ "topSpeedScale", "noiseScale", "pollutionScale", "comfortScale" }) do m[k] = o[k] end end
		return m
	end } }
	api.cmd.makeVehicleSetModifiersCmd = function(v, m) return { kind = "vehmod", v = v, m = m } end
	api.res.modelRep = { get = function(id)
		if w.lifespans[id] == nil then error("no model " .. tostring(id)) end
		return { metadata = { maintenance = { lifespan = w.lifespans[id] } } }
	end }
	api.engine.util.vehicle = { getRunningCost = function(e)
		if w.runningCost[e] == nil then error("no vehicle") end
		return w.runningCost[e]
	end }
	-- the clock at the end of a 30-year lifespan from 0: a vehicle bought
	-- at -5 years is 5 years past (factor 0.5 exactly)
	w.gameTime = LIFE_YEARS * YEAR
	return w
end

-- a transport vehicle of parts { { model, bought (ms) } ... }; the parts'
-- list is userdata, as in the engine
local function vehicle(w, e, parts, opts)
	opts = opts or {}
	local list = {}
	for i, p in ipairs(parts) do
		list[i] = { purchaseTime = p[2] or 0, maintenanceState = p[3] or 0.8, part = { modelId = p[1] } }
	end
	w.add(e, "TRANSPORT_VEHICLE", {
		carrier = CARRIER_ENUM[opts.carrier or "RAIL"],
		modifiers = opts.modifiers or { topSpeedScale = 1, noiseScale = 1, pollutionScale = 1, comfortScale = 1 },
		transportVehicleConfig = { vehicles = T.mock.userdata(list) },
	})
	w.runningCost[e] = opts.cost or 12000
end

-- one update in a new worker (the feature file read again: its per-worker
-- locals start empty)
local function tick(w)
	local gs = T.worker("vehicle_aging", w)
	gs.update(nil, w.state, 1)
	return gs
end

-- Vanilla's vehicle_modifier script (base content/vehicle/
-- vehicle_modifier.script.tl, handleEvent and getVehicleModifiers) in Lua:
-- per vehicle one entry per sender id; on a change the vehicle's four
-- scales become 1 + sum(value - 1) of its entries, written over whatever
-- the vehicle had; an empty entry is taken out, the last one out writes
-- Modifiers.new(). w.vmod: { [entity] = { [id] = { Modification = v } } }.
local function deepEq(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function vanillaWrite(w, e, entries)
	local c = { TopSpeed = 1, Noise = 1, Pollution = 1, Comfort = 1 }
	for _, mods in pairs(entries or {}) do
		for k, v in pairs(mods) do
			if c[k] then c[k] = c[k] + (v - 1) end
		end
	end
	w.components[e].TRANSPORT_VEHICLE.modifiers = { topSpeedScale = c.TopSpeed, noiseScale = c.Noise, pollutionScale = c.Pollution, comfortScale = c.Comfort }
	w.vwrites = (w.vwrites or 0) + 1
end

local function vanillaEvent(w, p)
	w.vmod = w.vmod or {}
	if not w.entities[p.entity] then
		w.vmodErrors = (w.vmodErrors or 0) + 1
		return
	end
	local cur = w.vmod[p.entity]
	local new = p.modifications
	if next(new) == nil then new = nil end
	if deepEq(cur and cur[p.id] or nil, new) then return end
	if not new then
		cur[p.id] = nil
		if next(cur) == nil then
			w.vmod[p.entity] = nil
			vanillaWrite(w, p.entity, nil)
			return
		end
	end
	if not cur then
		cur = {}
		w.vmod[p.entity] = cur
	end
	cur[p.id] = new
	vanillaWrite(w, p.entity, cur)
end

-- the engine runs the events sent so far through vanilla's script
local function apply(w)
	for _, c in ipairs(w.sent) do
		if c.kind == "event" and c.id == "VehicleModifier" and not c.applied then
			c.applied = true
			T.eq(c.src, ""); T.eq(c.name, "ChangeModifier")
			vanillaEvent(w, c.p)
		end
	end
end

-- landmarks.script's entry for a vehicle (its closest town changed)
local function landmark(w, e, mods)
	vanillaEvent(w, { entity = e, id = "landmarks.script", modifications = mods })
end

local function sent(w, kind)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.kind == kind then out[#out + 1] = c end
	end
	return out
end

-- this feature's entries sent (the events to vanilla's script)
local function entries(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.kind == "event" and c.id == "VehicleModifier" then out[#out + 1] = c end
	end
	return out
end

local function scales(w, e)
	return w.components[e].TRANSPORT_VEHICLE.modifiers
end

local function slice(w)
	return w.state.data and w.state.data.f.vehicle_aging
end

local function nextMonth(w, months)
	w.gameTime = w.gameTime + (months or 1) * MONTH
end

------------------------------------------------------------------------
-- the arithmetic
------------------------------------------------------------------------

T.test("options: defaults are the decision's provisional values", function()
	local o = T.options({ f }, {}).vehicle_aging
	T.eq(o.enabled, true)
	T.eq(o.maintenance, 2)
	T.eq(o.emissions, 1.5)
	T.eq(o.ramp_years, 10)
end)

T.test("age_factor: 0 before the lifespan, linear to 1 at the ramp's end, 1 after", function()
	T.eq(model.ageFactor(-5, 100), 0)
	T.eq(model.ageFactor(0, 100), 0)
	T.near(model.ageFactor(25, 100), 0.25, 1e-12)
	T.near(model.ageFactor(50, 100), 0.5, 1e-12)
	T.eq(model.ageFactor(100, 100), 1)
	T.eq(model.ageFactor(1000, 100), 1)
	T.eq(model.ageFactor(nil, 100), 0)
	T.eq(model.ageFactor(0 / 0, 100), 0)
	-- the scales of the decision
	T.eq(model.scale(1, 1.5), 1.5); T.eq(model.scale(1, 2), 2)
	T.near(model.scale(0.5, 1.5), 1.25, 1e-12); T.eq(model.scale(0, 2), 1)
end)

T.test("part factor: lifespan in game ms; a model without one never ages", function()
	local ramp = 10 * YEAR
	T.eq(model.partFactor(0, LIFESPAN * 1000, LIFESPAN * 1000 - 1, ramp), 0)
	T.near(model.partFactor(0, LIFESPAN * 1000, LIFESPAN * 1000 + 5 * YEAR, ramp), 0.5, 1e-12)
	T.eq(model.partFactor(0, LIFESPAN * 1000, LIFESPAN * 1000 + 10 * YEAR, ramp), 1)
	T.eq(model.partFactor(0, nil, 1e9, ramp), nil)
	T.eq(model.partFactor(0, 0, 1e9, ramp), nil)
	T.eq(model.partFactor(nil, 1000, 1e9, ramp), nil)
end)

T.test("vehicle factor: the mean of the parts, rounded up to 0.05; parts without a lifespan left out", function()
	local L = 1000
	local parts = { { purchase = 0, lifespan = L }, { purchase = 0, lifespan = L }, { purchase = 500, lifespan = L } }
	-- now 1500, ramp 1000: 0.5, 0.5, 0 -> mean 1/3 -> 0.35
	local q, mean, n = model.vehicleFactor(parts, 1500, 1000)
	T.near(mean, 1 / 3, 1e-12); T.eq(n, 3); T.near(q, 0.35, 1e-12)
	-- an exact step stays (0.15, not 0.2)
	T.near(model.quantize(0.15), 0.15, 1e-12)
	T.eq(model.quantize(0), 0); T.eq(model.quantize(-1), 0); T.eq(model.quantize(1.2), 1)
	T.near(model.quantize(0.0001), 0.05, 1e-12)
	parts[#parts + 1] = { purchase = 0, lifespan = nil }
	T.eq(select(3, model.vehicleFactor(parts, 1500, 1000)), 3)
	T.eq(model.vehicleFactor({}, 1500, 1000), 0)
	T.eq(model.vehicleFactor(nil, 1500, 1000), 0)
end)

T.test("entry: 1 + (max - 1) f on noise and pollution only; none at f 0; empty takes it out", function()
	T.eq(model.target(0.5, 1.5), 1.25)
	T.eq(model.target(1, 1.5), 1.5)
	T.eq(model.target(1, 2), 2)
	T.eq(model.target(0, 1.5), nil)
	T.eq(model.target(-1, 1.5), nil)
	T.eq(model.target(nil, 1.5), nil)
	T.eq(model.target(0.5, 1), nil, "a scale of 1 adds nothing: no entry")
	-- 4 decimals, as written
	T.eq(model.target(1 / 3, 1.5), 1.1667)
	local c = model.changer(7, 1.25)
	T.eq(c.entity, 7)
	T.eq(c.id, "hummer_age_of_mobility.vehicle_aging")
	T.eq(c.modifications.Noise, 1.25)
	T.eq(c.modifications.Pollution, 1.25)
	T.eq(c.modifications.TopSpeed, nil)
	T.eq(c.modifications.Comfort, nil)
	local n = 0
	for _ in pairs(c.modifications) do n = n + 1 end
	T.eq(n, 2)
	local e = model.changer(7, nil)
	T.eq(e.id, "hummer_age_of_mobility.vehicle_aging")
	T.eq(next(e.modifications), nil)
end)

T.test("monthly charge: running cost x (scale - 1) / 12, nothing before the lifespan", function()
	T.eq(model.monthlyCharge(12000, 1, 2), 1000)
	T.eq(model.monthlyCharge(12000, 0.5, 2), 500)
	T.eq(model.monthlyCharge(-12000, 0.5, 3), 1000)
	T.eq(model.monthlyCharge(12000, 0, 2), 0)
	T.eq(model.monthlyCharge(nil, 1, 2), 0)
	T.eq(model.percentText(1.35), "35"); T.eq(model.scaleText(1.175), "1.18"); T.eq(model.scaleText(1.5), "1.5")
end)

------------------------------------------------------------------------
-- the game script
------------------------------------------------------------------------

T.test("regression: the scales go in as an entry of vanilla's vehicle modifier table, never written directly", function()
	-- vanilla's vehicle_modifier script writes all four scales from its own
	-- entries whenever a landmark (or a mission) changes one: scales written
	-- directly were lost (ships back at 1 / 1 in game 2026-11-16)
	local w = world()
	-- 5 years past (factor 0.5), with another mod's speed / comfort / pollution
	vehicle(w, 1, { { MODEL, -5 * YEAR } }, { modifiers = { topSpeedScale = 0.9, comfortScale = 1.1, pollutionScale = 0.8, noiseScale = 1 } })
	-- new
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	-- no lifespan in its model
	vehicle(w, 3, { { MODEL_NONE, -100 * YEAR } })
	tick(w)
	T.eq(#sent(w, "vehmod"), 0, "no makeVehicleSetModifiersCmd")
	local cmds = entries(w)
	T.eq(#cmds, 1)
	T.eq(cmds[1].src, "")
	T.eq(cmds[1].name, "ChangeModifier")
	T.eq(cmds[1].p.entity, 1)
	T.eq(cmds[1].p.id, "hummer_age_of_mobility.vehicle_aging")
	T.eq(cmds[1].p.modifications.Noise, 1.25)
	T.eq(cmds[1].p.modifications.Pollution, 1.25)
	-- speed and comfort are not ours
	T.eq(cmds[1].p.modifications.TopSpeed, nil)
	T.eq(cmds[1].p.modifications.Comfort, nil)
	T.eq(slice(w).veh["1"], 1.25)
	T.eq(slice(w).veh["2"], nil)
	T.eq(w.logsWith("3 vehicles, 1 past their lifespan"), 1)
	-- vanilla writes the vehicle's scales from its entries
	apply(w)
	T.eq(scales(w, 1).noiseScale, 1.25)
	T.eq(scales(w, 1).pollutionScale, 1.25)
	T.eq(scales(w, 1).topSpeedScale, 1)
end)

T.test("a landmark rewriting the vehicle keeps the ageing entry: vanilla adds the two", function()
	local w = world()
	-- factor 1: x1.5
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { carrier = "WATER" })
	tick(w)
	apply(w)
	T.eq(scales(w, 1).pollutionScale, 1.5)
	-- the ship comes near a town with the statue of liberty (WATER pollution
	-- 0.8): 1 + 0.5 - 0.2
	landmark(w, 1, { Pollution = 0.8 })
	T.near(scales(w, 1).pollutionScale, 1.3, 1e-9)
	T.eq(scales(w, 1).noiseScale, 1.5)
	-- a town with the lighthouse (WATER speed 1.2): ours stay as they were
	landmark(w, 1, { TopSpeed = 1.2 })
	T.eq(scales(w, 1).pollutionScale, 1.5)
	T.eq(scales(w, 1).noiseScale, 1.5)
	T.near(scales(w, 1).topSpeedScale, 1.2, 1e-9)
	-- a town without a landmark: the landmark's entry out, ours stay
	landmark(w, 1, {})
	T.eq(scales(w, 1).pollutionScale, 1.5)
	T.eq(scales(w, 1).noiseScale, 1.5)
	T.eq(scales(w, 1).topSpeedScale, 1)
	-- the next month: nothing to send (the entry is in vanilla's table), and
	-- the line has the vehicle's entry and scales
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 1)
	T.eq(w.logsWith("0 of 1 entries from earlier months at 1 / 1 (sent again); WATER 1: entry x1.5000, now p 1.5000 n 1.5000"), 1, w.logs[#w.logs])
end)

T.test("month summary: the month line's numbers in the state for the telemetry; no vehicles reads 0", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	vehicle(w, 3, { { MODEL_NONE, -100 * YEAR } })
	tick(w)
	local ms = slice(w).month_summary
	T.eq(ms.month, slice(w).last.month)
	local v = ms.v
	-- as the line "3 vehicles, 1 past their lifespan"
	T.eq(v.vehicles, 3); T.eq(v.past_life, 1)
	T.eq(v.f025 + v.f050 + v.f075 + v.f100, 1)
	T.eq(v.bill, slice(w).last.bill); T.eq(v.sent, 1); T.eq(v.failed, 0); T.eq(v.entries, 0); T.eq(v.unscaled, 0)
	for k, x in pairs(v) do T.eq(type(x), "number", k) end
	local w2 = world()
	tick(w2)
	T.eq(slice(w2).month_summary.v.vehicles, 0)
	T.eq(slice(w2).month_summary.v.past_life, 0)
	T.eq(slice(w2).month_summary.v.bill, 0)
end)

T.test("month pass: only the vehicles whose value changed get an event", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	vehicle(w, 2, { { MODEL, -2 * YEAR } })
	tick(w)
	T.eq(#entries(w), 2)
	apply(w)
	-- the same month again: nothing
	tick(w)
	T.eq(#entries(w), 2)
	-- a month on: both factors move by less than a step from their rounded
	-- value (0.5 -> 0.508, 0.2 -> 0.208 round up to 0.55 / 0.25): both again;
	-- the month after: still within the step, nothing
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 4)
	apply(w)
	T.near(scales(w, 1).pollutionScale, 1.275, 1e-9, "the new value replaces ours, not on top")
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 4)
	-- a summary line a month, none for the repeat
	T.eq(w.logsWith("past their lifespan"), 3)
end)

T.test("parts: the factor is the mean of the parts' (oldest and newest together)", function()
	local w = world()
	-- a 10-years-past locomotive (1) and a new wagon (0) -> 0.5
	vehicle(w, 1, { { MODEL, -10 * YEAR }, { MODEL, w.gameTime - YEAR } })
	tick(w)
	T.eq(entries(w)[1].p.modifications.Pollution, 1.25)
	T.eq(slice(w).veh["1"], 1.25)
end)

T.test("bill: running cost x (scale - 1) / 12 a month per carrier, nominal (no price index)", function()
	local w = world()
	-- factor 1 (10 years past) and 0.5; 12,000 and 24,000 a year; RAIL / ROAD
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	vehicle(w, 2, { { MODEL, -5 * YEAR } }, { cost = 24000, carrier = "ROAD" })
	vehicle(w, 3, { { MODEL, w.gameTime } }, { cost = 99999 })
	tick(w)
	local j = sent(w, "journal")
	T.eq(#j, 2)
	local by = {}
	for _, c in ipairs(j) do
		T.eq(c.entry.category.type, J.Type.MAINTENANCE)
		T.eq(c.entry.category.maintenance, J.Maintenance.VEHICLE)
		by[c.entry.category.carrier] = c.entry.amount
	end
	T.eq(by[J.Carrier.RAIL], -1000)
	T.eq(by[J.Carrier.ROAD], -1000)
	T.eq(slice(w).last.bill, 2000)
	T.eq(slice(w).last.aged, 2)
	-- once a month
	tick(w)
	T.eq(#sent(w, "journal"), 2)
	nextMonth(w)
	tick(w)
	T.eq(#sent(w, "journal"), 4)
end)

T.test("bill: no double index with price_index (the index is in getRunningCost, the row gets no surcharge)", function()
	-- price_index writes nominal x P into the models' runningCosts
	-- (D-20261124-05), so vanilla's running costs in the row are V x P and
	-- getRunningCost gives the written value (in game 2026-11-24). This
	-- feature's surcharge A comes from getRunningCost: A = V x P x (scale -
	-- 1), the index once. price_index puts no surcharge on the row, so the
	-- total stays V x P + A; had it billed (V x P + A) x (P - 1) as before,
	-- the index would be on twice.
	local V, Pidx = 12000, 3
	local A = V * Pidx * (2 - 1) / 12
	local prev = { month = 100, year = 1990, read = true, ytd = { ["RAIL.vehicle"] = { y1990 = -50000 } } }
	local now = { month = 101, year = 1990, read = true, ytd = { ["RAIL.vehicle"] = { y1990 = -50000 - V * Pidx / 12 - A } } }
	local res = bill.compute(prev, now, {}, Pidx, 1, 0)
	T.eq(res.nominal.vehicle, V * Pidx / 12 + A)
	T.eq(res.surcharge, 0, "no surcharge on the running cost row")
	-- and the feature books A off getRunningCost as it is, not x P again
	local w = world()
	w.year = 2040
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = V * Pidx })
	tick(w)
	T.eq(sent(w, "journal")[1].entry.amount, -A)
end)

T.test("more than a batch: the rest go in the next updates, the bill once", function()
	local w = world()
	for e = 1, 250 do vehicle(w, e, { { MODEL, -5 * YEAR } }, { cost = 1200 }) end
	tick(w)
	T.eq(#entries(w), 200)
	T.eq(slice(w).more, true)
	T.eq(#sent(w, "journal"), 1)
	tick(w)
	T.eq(#entries(w), 250)
	T.eq(slice(w).more, nil)
	T.eq(#sent(w, "journal"), 1)
	-- no vehicle twice
	local seen = {}
	for _, c in ipairs(entries(w)) do
		T.eq(seen[c.p.entity], nil); seen[c.p.entity] = true
	end
	T.eq(w.logsWith("the rest of the modifier entries sent (50)"), 1)
end)

T.test("an entry is sent once: not again before the engine has taken it, nor at the next month", function()
	local w = world()
	-- factor 1 (20 years past): the value stays the same month after month
	for e = 1, 201 do vehicle(w, e, { { MODEL, -20 * YEAR } }) end
	tick(w)
	-- the first 200 not applied yet (the engine is behind): the next update
	-- sends only the 201st
	tick(w)
	T.eq(#entries(w), 201)
	T.eq(slice(w).veh["1"], 1.5)
	-- a vehicle whose entry is not in effect (vanilla's table without it):
	-- counted with its id and sent again once
	apply(w)
	vehicle(w, 202, { { MODEL, -20 * YEAR } }, { carrier = "WATER" })
	local d = w.state:get()
	d.f.vehicle_aging.veh["202"] = 1.5
	w.state:set(d)
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 202)
	T.eq(entries(w)[202].p.entity, 202)
	T.eq(w.logsWith("1 of 202 entries from earlier months at 1 / 1 (sent again) (e.g. 202 (entry x1.5000, WATER))"), 1, w.logs[#w.logs])
	T.eq(slice(w).month_summary.v.unscaled, 1)
	T.eq(slice(w).month_summary.v.entries, 202)
	-- in effect now: the month after, nothing
	apply(w)
	T.eq(scales(w, 202).pollutionScale, 1.5)
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 202)
	T.eq(w.logsWith("0 of 202 entries from earlier months at 1 / 1"), 1)
end)

T.test("onDisable: our entries come out, a landmark's stays; the state starts over", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	vehicle(w, 2, { { MODEL, -10 * YEAR } })
	-- a gone vehicle with a record: no event for it (vanilla would log an error)
	vehicle(w, 3, { { MODEL, -10 * YEAR } })
	tick(w)
	apply(w)
	w.entities[3] = nil
	landmark(w, 1, { Pollution = 0.8 })
	T.near(scales(w, 1).pollutionScale, 1.3, 1e-9)
	local before = #entries(w)
	w.modParams = { vehicle_aging = 1 }
	tick(w)
	local cmds = entries(w)
	T.eq(#cmds, before + 2)
	for i = before + 1, #cmds do
		T.eq(cmds[i].p.id, "hummer_age_of_mobility.vehicle_aging")
		T.eq(next(cmds[i].p.modifications), nil, "empty: taken out")
	end
	apply(w)
	T.eq(w.vmodErrors, nil)
	-- vehicle 1: the landmark's alone; vehicle 2: vanilla's Modifiers.new()
	T.near(scales(w, 1).pollutionScale, 0.8, 1e-9)
	T.eq(scales(w, 1).noiseScale, 1)
	T.eq(scales(w, 2).pollutionScale, 1)
	T.eq(scales(w, 2).noiseScale, 1)
	T.eq(w.vmod[2], nil)
	T.eq(w.vmod[1]["hummer_age_of_mobility.vehicle_aging"], nil)
	T.eq(next(slice(w)), nil)
	T.eq(w.logsWith("switched off: 2 vehicles' noise and pollution entries taken out"), 1)
	-- off: no more passes
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), before + 2)
	T.eq(#sent(w, "journal"), 1)
end)

T.test("a build in progress holds the pass; its post lets it go; a lost post 30 s later", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	-- the core subscribes on the first update
	local gs = tick(w)
	apply(w)
	T.eq(#entries(w), 1)
	-- half a year on the factor steps from 0.5 to 0.55..: a command is due
	nextMonth(w, 6)
	gs.handleEvent(nil, w.state, "", "", "onPreBuildProposal", {})
	T.truthy(slice(w).inBuild)
	tick(w)
	T.eq(#entries(w), 1)
	T.eq(#sent(w, "journal"), 1)
	gs.handleEvent(nil, w.state, "", "", "onPostBuildProposal", {})
	tick(w)
	T.eq(#entries(w), 2)
	T.eq(#sent(w, "journal"), 2)
	-- a pre without its post holds 30 s only
	apply(w)
	nextMonth(w, 6)
	local d = w.state:get()
	d.f.vehicle_aging.inBuild = os.time() - 31
	w.state:set(d)
	tick(w)
	T.eq(#entries(w), 3)
end)

T.test("switched off during a build: put back on a later try", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	tick(w)
	apply(w)
	local d = w.state:get()
	d.f.vehicle_aging.inBuild = os.time()
	w.state:set(d)
	w.modParams = { vehicle_aging = 1 }
	tick(w)
	T.eq(#entries(w), 1)
	T.truthy(slice(w).veh["1"])
	d = w.state:get()
	d.f.vehicle_aging.inBuild = nil
	w.state:set(d)
	tick(w)
	T.eq(#entries(w), 2)
	T.eq(next(entries(w)[2].p.modifications), nil)
	apply(w)
	T.eq(scales(w, 1).pollutionScale, 1)
end)

T.test("a vehicle unreadable for one pass keeps its record; its next value replaces ours", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	tick(w)
	apply(w)
	-- listed, but its component cannot be read this once
	local comp = w.components[1].TRANSPORT_VEHICLE
	w.components[1].TRANSPORT_VEHICLE = nil
	nextMonth(w)
	tick(w)
	T.eq(slice(w).veh["1"], 1.25)
	w.components[1].TRANSPORT_VEHICLE = comp
	nextMonth(w)
	tick(w)
	-- 0.5 -> 0.55 (two months on): 1.275 in vanilla's table, not on top of 1.25
	T.eq(entries(w)[#entries(w)].p.modifications.Pollution, 1.275)
	apply(w)
	T.near(scales(w, 1).pollutionScale, 1.275, 1e-9)
end)

T.test("replaced parts take the entry out; a sold vehicle's record goes without an event; a new setting re-sends", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	vehicle(w, 2, { { MODEL, -10 * YEAR } })
	tick(w)
	apply(w)
	-- vehicle 1 renewed in place (its parts bought now), vehicle 2 sold
	w.components[1].TRANSPORT_VEHICLE.transportVehicleConfig = { vehicles = T.mock.userdata({ { purchaseTime = w.gameTime, maintenanceState = 1, part = { modelId = MODEL } } }) }
	w.byType.TRANSPORT_VEHICLE[2] = nil
	w.components[2] = nil
	w.entities[2] = nil
	nextMonth(w)
	tick(w)
	local cmds = entries(w)
	T.eq(#cmds, 3)
	T.eq(cmds[3].p.entity, 1)
	T.eq(next(cmds[3].p.modifications), nil)
	apply(w)
	T.eq(w.vmodErrors, nil)
	T.eq(scales(w, 1).pollutionScale, 1)
	T.eq(slice(w).veh["1"], nil)
	T.eq(slice(w).veh["2"], nil)
	T.eq(w.logsWith("1 sent (1 of them taken out)"), 1)
	-- the emissions setting changed (x2): the old vehicle's value again
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } })
	tick(w2)
	w2.modParams = { vehicle_aging__emissions = 3 }
	nextMonth(w2)
	tick(w2)
	T.eq(#entries(w2), 2)
	T.eq(entries(w2)[2].p.modifications.Noise, 2)
end)

T.test("regression: a raise after the bill's month is marked does not bill again", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	local msg = log.message
	local raised = false
	_G.log.message = function(m)
		if not raised and m:find("past their lifespan", 1, true) then
			raised = true
			error("log failed")
		end
		msg(m)
	end
	tick(w)
	T.truthy(raised)
	T.eq(#sent(w, "journal"), 1)
	tick(w)
	tick(w)
	T.eq(#sent(w, "journal"), 1)
	_G.log.message = msg
end)

T.test("settings: x3 running cost, x2 emissions over 5 years; English window line", function()
	local w = world()
	-- 1-based indices: maintenance 3 = x3, emissions 3 = x2, ramp 1 = 5 years
	w.modParams = { vehicle_aging__maintenance = 3, vehicle_aging__emissions = 3, vehicle_aging__ramp_years = 1 }
	vehicle(w, 1, { { MODEL, -5 * YEAR } }, { cost = 12000 })
	vehicle(w, 2, { { MODEL, -2.5 * YEAR } }, { cost = 12000 })
	tick(w)
	local by = {}
	for _, c in ipairs(entries(w)) do by[c.p.entity] = c.p.modifications.Pollution end
	T.eq(by[1], 2); T.eq(by[2], 1.5)
	-- 12,000 x 2 / 12 + 12,000 x 1 / 12
	T.eq(sent(w, "journal")[1].entry.amount, -3000)
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "en" } end } end }
	local gs = T.worker("vehicle_aging", w)
	local r = gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = 2 })
	T.eq(r.aging.title, "Ageing")
	T.eq(r.aging.cost.label, "+100%")
	T.eq(r.aging.emission.label, "+50%")
	T.eq(r.aging.bar.text, "2.5/5 years")
	T.eq(r.aging.bar.tooltip, "At the maximum 5 years after the lifespan (running cost +200%, pollution and noise +100%)")
	_G.app = nil
end)

T.test("with price_index: the ageing bill stays out of price_index's own bookings", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	local gs = T.worker({ "price_index", "vehicle_aging" }, w)
	gs.update(nil, w.state, 1)
	T.eq(#sent(w, "journal"), 1)
	local pi = w.state.data.f.price_index
	-- price_index counts only what it booked itself; this feature's entry is
	-- booked as it is (the index is in getRunningCost), and price_index puts
	-- no surcharge on that row (D-20261124-05)
	T.eq(pi == nil or pi.bookedLog == nil or #pi.bookedLog == 0, true)
	T.eq(w.logsWith("(price index in it: getRunningCost holds it, price_index writes it into the models)"), 1)
	-- price_index off: nominal
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } })
	tick(w2)
	T.eq(w2.logsWith("price index in it"), 0)
	T.eq(w2.logsWith("(nominal) |"), 1)
end)

T.test("measure line: the price_index comparison with last month's ageing bill", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	tick(w)
	local d = w.state:get()
	d.f.price_index = { last = { from = 359, to = 360, vehicle = 2000 } }
	d.v = d.v or {}
	d.v.price_index = 1
	w.state:set(d)
	nextMonth(w)
	local gs = T.worker({ "price_index", "vehicle_aging" }, w)
	gs.update(nil, w.state, 1)
	-- 12,000 a year = 1,000 a month against the table's 2,000; last month's bill 1,000
	T.eq(w.logsWith("= 1,000 a month; finance table vehicle running costs 2,000 a month (price_index's last bill, months 359..360, includes this feature's surcharge booked then: 1,000 last month, not taken out) -> ratio 0.500"), 1)
end)

T.test("edge cases: broken state, no vehicles, unreadable parts, vehicles gone", function()
	local w = world()
	w.state.get = function() error("busy") end
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	tick(w)
	T.eq(#w.sent, 0)
	-- no vehicles
	local w2 = world()
	tick(w2)
	T.eq(#w2.sent, 0)
	T.eq(w2.logsWith("0 vehicles, 0 past their lifespan"), 1)
	-- a vehicle without a parts list, one whose model is unknown, a gone one
	local w3 = world()
	w3.add(5, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM.ROAD })
	vehicle(w3, 6, { { 99, -100 * YEAR } })
	vehicle(w3, 7, { { MODEL, -10 * YEAR } })
	tick(w3)
	T.eq(#entries(w3), 1)
	apply(w3)
	w3.byType.TRANSPORT_VEHICLE[7] = nil
	w3.components[7] = nil
	w3.entities[7] = nil
	nextMonth(w3)
	tick(w3)
	T.eq(slice(w3).veh["7"], nil)
	-- no running cost readable: no bill, the scales still go
	local w4 = world()
	vehicle(w4, 1, { { MODEL, -10 * YEAR } })
	w4.runningCost[1] = nil
	tick(w4)
	T.eq(#sent(w4, "journal"), 0)
	T.eq(#entries(w4), 1)
end)

T.test("measurement lines for the first 3 months only", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR, 0.5 } })
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR, 0.95 } })
	for _ = 1, 5 do
		tick(w)
		nextMonth(w)
	end
	T.eq(w.logsWith("measure month"), 9)
	T.eq(w.logsWith("new (oldest part under 25% of its lifespan) avg 0.950 over 1, past lifespan avg 0.500 over 1"), 3)
	T.eq(w.logsWith("by part: min 30.0, median 30.0, max 30.0 years; years x parts: 30.0 x2 (e.g. model 1)"), 3)
	T.eq(w.logsWith("(no price_index bill to compare with)"), 3)
	T.eq(w.logsWith("past their lifespan"), 5)
	-- the count is of the passes done: 1, 2 and 3 of 3, never "4 of 3"
	-- (in game 2026-11-16 the third pass said 4 of 3)
	T.eq(w.logsWith("(1 of 3)"), 1)
	T.eq(w.logsWith("(2 of 3)"), 1)
	T.eq(w.logsWith("(3 of 3)"), 1)
	T.eq(w.logsWith("(4 of 3)"), 0)
end)

T.test("measurement: lifespans by part, the placeholders of missing models apart", function()
	-- in game the line said "10 distinct, min 0.0, median 22.5, max 684.5
	-- years": the median of the distinct values, and base's placeholders
	-- (missing_rail_vehicle 1 s, missing_road_vehicle 1e6 s) as min and max
	local w = world()
	local RAIL35, ROAD15, PL_RAIL, PL_ROAD = 10, 11, 12, 13
	w.lifespans[RAIL35] = 35 * YEAR / 1000
	w.lifespans[ROAD15] = 15 * YEAR / 1000
	w.lifespans[PL_RAIL] = 1
	w.lifespans[PL_ROAD] = 1000000
	local names = {
		[RAIL35] = "::/vehicle/train/a.mdl", [ROAD15] = "::/vehicle/bus/b.mdl",
		[PL_RAIL] = "::/placeholders/missing_rail_vehicle.mdl", [PL_ROAD] = "::/placeholders/missing_road_vehicle.mdl",
	}
	api.res.modelRep.getName = function(id) return names[id] end
	vehicle(w, 1, { { RAIL35, 0 }, { RAIL35, 0 }, { RAIL35, 0 } })
	vehicle(w, 2, { { ROAD15, 0 } })
	vehicle(w, 3, { { PL_RAIL, 0 }, { PL_RAIL, 0 } })
	vehicle(w, 4, { { PL_ROAD, 0 } })
	-- a part without a lifespan is not counted
	vehicle(w, 5, { { MODEL_NONE, 0 } })
	tick(w)
	local line = w.logs[#w.logs]
	T.eq(w.logsWith("lifespans of the parts (years = lifespan s x 1000 / default year 1200 ms): 7 parts of 4 models with a lifespan; by part: min 15.0, median 35.0, max 35.0 years; years x parts: 15.0 x1 (e.g. ::/vehicle/bus/b.mdl), 35.0 x3 (e.g. ::/vehicle/train/a.mdl) | placeholders of missing models (not in the figures, not aged): 3 parts: ::/placeholders/missing_rail_vehicle.mdl x2 (1 s), ::/placeholders/missing_road_vehicle.mdl x1 (1000000 s)"), 1, line)
	-- no getName: the models by id, none taken for a placeholder
	local w2 = world()
	vehicle(w2, 1, { { MODEL, 0 } })
	vehicle(w2, 2, { { MODEL_SHORT, 0 } })
	tick(w2)
	T.eq(w2.logsWith("by part: min 15.0, median 22.5, max 30.0 years; years x parts: 15.0 x1 (e.g. model 2), 30.0 x1 (e.g. model 1) | placeholders of missing models (not in the figures, not aged): 0 parts"), 1, w2.logs[#w2.logs])
end)

T.test("placeholders of missing models do not age: no bill, no scales, an entry sent before taken out", function()
	-- a removed mod's vehicle stands on base's placeholder (lifespan 1 s):
	-- it got the full ageing at once, not the player's doing
	local w = world()
	local PL = 20
	w.lifespans[PL] = 1
	local names = { [PL] = "::/placeholders/missing_rail_vehicle.mdl", [MODEL] = "::/vehicle/train/a.mdl" }
	api.res.modelRep.getName = function(id) return names[id] end
	vehicle(w, 1, { { PL, 0 }, { PL, 0 } })
	-- mixed: the placeholder part left out, the real one 5 years past (0.5)
	vehicle(w, 2, { { PL, 0 }, { MODEL, -5 * YEAR } })
	-- an entry sent when its model was still there (its mod since removed)
	vehicle(w, 3, { { PL, 0 } })
	w.state.data = { f = { vehicle_aging = { veh = { ["3"] = 1.5 } } }, v = { vehicle_aging = f.gameScript.stateVersion }, core = {} }
	w.vmod = { [3] = { ["hummer_age_of_mobility.vehicle_aging"] = { Noise = 1.5, Pollution = 1.5 } } }
	vanillaWrite(w, 3, w.vmod[3])
	tick(w)
	local mods = {}
	for _, c in ipairs(entries(w)) do mods[c.p.entity] = c.p.modifications end
	T.eq(mods[1], nil, "placeholders only: nothing sent")
	T.eq(mods[2].Pollution, 1.25)
	T.eq(next(mods[3]), nil, "taken out")
	apply(w)
	T.eq(scales(w, 3).pollutionScale, 1)
	T.eq(slice(w).veh["3"], nil)
	T.eq(slice(w).veh["1"], nil)
	-- the bill is vehicle 2's half only: 12000 x 0.5 / 12
	local j = sent(w, "journal")
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -500)
	T.eq(w.logsWith("2 past their lifespan"), 0)
	T.eq(w.logsWith("1 past their lifespan"), 1)
	-- no name to read: taken as a real model (ages by its 1 s)
	local w2 = world()
	w2.lifespans[PL] = 1
	api.res.modelRep.getName = nil
	vehicle(w2, 1, { { PL, 0 } })
	tick(w2)
	T.eq(#entries(w2), 1)
end)

T.test("placeholder test shared with vehicle_lifespans: load names and getName names", function()
	local lm = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"
	T.eq(lm.isPlaceholder("::/placeholders/missing_rail_vehicle.mdl"), true)
	T.eq(lm.isPlaceholder("placeholders/missing_road_vehicle.mdl"), true)
	T.eq(lm.isPlaceholder("res/models/model/placeholders/missing_tram.mdl"), true)
	T.eq(lm.isPlaceholder("::/vehicle/train/placeholders_fan.mdl"), false)
	T.eq(lm.isPlaceholder("mymod::/vehicle/placeholders/tram.mdl"), false)
	T.eq(lm.isPlaceholder("::/vehicle/bus/a.mdl"), false)
	T.eq(lm.isPlaceholder(nil), false)
end)

------------------------------------------------------------------------
-- GUI: the vehicle window and the AoM window
------------------------------------------------------------------------

local function guiRead(w, entity)
	local gs = T.worker("vehicle_aging", w)
	return gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = entity })
end

T.test("vehicle window: the card's data past the lifespan and before it; none for a vehicle that never ages", function()
	local w = world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	vehicle(w, 3, { { MODEL_NONE, -5 * YEAR } })
	-- a train: one part past (factor 1 at 15 years over), one new: the mean
	vehicle(w, 4, { { MODEL, -15 * YEAR }, { MODEL, w.gameTime } })
	local a = guiRead(w, 1).aging
	T.eq(a.title, "経年劣化")
	T.eq(a.state, "aged")
	T.eq(a.age, "35年（耐用年数 30年）")
	T.eq(a.cost.label, "+50%")
	T.eq(a.cost.tooltip, "ランニングコストの上乗せ")
	T.eq(a.emission.label, "+25%")
	T.eq(a.emission.tooltip, "公害・騒音の増加")
	T.eq(a.bar.value, 0.5)
	T.eq(a.bar.text, "5/10年")
	T.eq(a.bar.tooltip, "耐用年数を過ぎてから10年で最大（ランニングコスト +100%、公害・騒音 +50%）")
	T.eq(a.note, "買い替えると元に戻ります。")
	T.eq(guiRead(w, 1).f, 0.5)
	local y = guiRead(w, 2).aging
	T.eq(y.state, "young")
	T.eq(y.note, "耐用年数まで あと 29年")
	T.eq(y.bar, nil)
	T.eq(guiRead(w, 2).f, 0)
	-- the train: the old part's age and lifespan, the factor the mean (0.5)
	local t = guiRead(w, 4).aging
	T.eq(t.age, "45年（耐用年数 30年）")
	T.eq(t.bar.text, "5/10年")
	-- no lifespan, gone, none: no card
	T.eq(guiRead(w, 3).aging, nil)
	T.eq(guiRead(w, 99).aging, nil)
	T.eq(guiRead(w, nil).aging, nil)
	-- other events: nothing
	local gs = T.worker("vehicle_aging", w)
	T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", "x", "other.read", { entity = 1 }), nil)
	_G.app = nil
end)

T.test("vehicle window: the card's data (model.vehicleView), edge cases", function()
	local function tr(k) return f.strings[k].ja end
	local function fill(s, ...) local x = { ... } return (s:gsub("{(%d)}", function(i) return tostring(x[tonumber(i)]) end)) end
	local Y = 1000
	T.eq(model.vehicleView(nil, tr, fill), nil)
	T.eq(model.vehicleView({ parts = {}, now = 10, yMs = Y }, tr, fill), nil, "no parts")
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 10, yMs = 0 }, tr, fill), nil, "no year length")
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, yMs = Y }, tr, fill), nil, "no time")
	T.eq(model.vehicleView({ parts = { { purchase = 0 }, 7 }, now = 10, yMs = Y }, tr, fill), nil, "no lifespan")
	-- a part just bought: the whole lifespan left; just under a year left: 1
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 0, yMs = Y }, tr, fill).note, "耐用年数まで あと 5年")
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 4.9 * Y, yMs = Y }, tr, fill).note, "耐用年数まで あと 1年")
	-- just past: the first step (0.05) of a 10-year ramp, default scales x1
	local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 5.01 * Y, yMs = Y, ramp = 10 }, tr, fill)
	T.eq(v.state, "aged")
	T.eq(v.bar.text, "0.5/10年")
	T.eq(v.cost.label, "+0%")
	-- far past: the bar full
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 50 * Y, yMs = Y, ramp = 10, maint = 2, em = 1.5 }, tr, fill)
	T.eq(v.bar.value, 1)
	T.eq(v.bar.text, "10/10年")
	T.eq(v.cost.label, "+100%")
	T.eq(v.emission.label, "+50%")
	T.eq(v.age, "50年（耐用年数 5年）")
end)

T.test("vehicle window: the GUI script ticks every 2 s", function()
	local w = world()
	local fired = {}
	local t = 1000
	api.util.getApplicationTime = function() return t end
	api.gui = {
		fireReactEvent = function(name) fired[#fired + 1] = name end,
	}
	local gs = T.worker("vehicle_aging", w)
	gs.guiUpdate(nil, w.state, w.guiState)
	t = t + 1
	gs.guiUpdate(nil, w.state, w.guiState)
	t = t + 2
	gs.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 2)
	T.eq(fired[1], model.EV_TICK)
	api.gui = nil
end)

-- every widget of kind w in a tree
local function find(tree, w, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == w then out[#out + 1] = tree end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then find(v, w, out) end
	end
	return out
end

local AGED = { title = "経年劣化", state = "aged", age = "22年（耐用年数 15年）",
	cost = { label = "+70%", tooltip = "rc" }, emission = { label = "+35%", tooltip = "em" },
	bar = { value = 0.7, text = "7/10年", tooltip = "bar" }, note = "買い替えると元に戻ります。" }

local function pluginWorld(withBase)
	local w = world()
	local R = { handlers = {}, mounts = {}, cell = nil }
	R.RegisterPluginRecipe = function(ext, _name, fn) R.ext = ext; R.fn = fn; return fn end
	R.useState = function(init)
		if R.cell == nil then R.cell = { v = init } end
		return { old = function() return R.cell.v end, set = function(_, x) R.cell.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.handlers[name] = fn end
	local function widget(kind) return function(t) local o = { w = kind } for k, v in pairs(t or {}) do o[k] = v end return o end end
	local B = { type = { Orientation = { Vertical = "V", Horizontal = "H" } } }
	for _, k in ipairs({ "TextView", "BoxLayout", "Component", "ImageView", "ProgressBar" }) do B[k] = widget(k) end
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B
	w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEP" }
	if withBase then
		w.modules["/gui/main/content_card.tl"] = { ContentCard = widget("ContentCard") }
		w.modules["/gui/main/gui_react_util.tl"] = { IconLabelIndicator = widget("IconLabelIndicator") }
		w.modules["/gui/entity_window/entity_window_util.tl"] = { ProgressDisplay = widget("ProgressDisplay") }
	end
	return w, R
end

T.test("vehicle window plugin: res and recipe read the card from events only; the design's rows", function()
	local env = setmetatable({}, { __index = _G })
	local chunk = assert(loadfile(T.root .. "/content/features/vehicle_aging/vehicle_eow.res.lua", "t", env))
	chunk()
	local d = env.data()
	T.eq(d.type, "react-plugin ::VehicleEowExtensionPoint")
	T.eq(d.data.filePath, "hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging")
	-- after vanilla's condition card (50), before UI Overhaul's performance
	-- card (55) and vanilla's balance (70); 52 is left free, the freshness card
	-- sits at 11; vanilla's 0 / 10 / 50 / 70 untouched
	T.eq(d.data.order, 54)
	for _, taken in ipairs({ 0, 10, 11, 50, 55, 70 }) do T.truthy(d.data.order ~= taken, "not tied with " .. taken) end
	local _, R = pluginWorld(true)
	local calls = 0
	local answer = { aging = AGED, f = 0.7 }
	api.gui = { fireGuiScriptEvent = function(id, name, p)
		calls = calls + 1
		T.eq(id, "hummer_age_of_mobility"); T.eq(name, model.EV_READ); T.eq(p.entity, 7)
		return answer
	end }
	T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging")
	T.eq(R.ext, "VEP")
	local params = { entityId = 7, ownershipState = "Player", gameCtx = {} }
	-- the render itself asks nothing
	local tree = R.fn(params)
	T.eq(calls, 0)
	T.eq(tree.w, "BoxLayout")
	T.eq(#tree.children, 0)
	R.mounts[1]()
	T.eq(calls, 1)
	tree = R.fn(params)
	T.eq(tree.meta.class, "box-plugin-vertical-space")
	local box = tree.children[1]
	T.eq(box.children[1].meta.class, "aom-card-heading")
	T.eq(box.children[1].layout.children[1].text, "経年劣化")
	local cc = box.children[2]
	T.eq(cc.w, "ContentCard")
	local rows = cc.extraChildrenPermanent[1].children
	-- 1: the age (taking the free width), the two surcharges in base's negative colour
	T.eq(rows[1].children[1].text, "22年（耐用年数 15年）")
	-- the age takes the free width; the surcharges right after it
	T.eq(rows[1].children[1].meta.class, "font-scale-body, aom-grow")
	T.eq(#rows[1].children, 2, "no spacer")
	-- the two surcharges together in one holder that takes no free width
	local holder = rows[1].children[2]
	T.eq(holder.meta.class, "aom-effect")
	T.eq(holder.w, "Component")
	T.eq(holder.layout.w, "BoxLayout")
	-- each surcharge in its own cell Component (the fare's shape)
	T.eq(holder.layout.children[1].w, "Component")
	local cost, em = holder.layout.children[1].layout.children[1], holder.layout.children[2].layout.children[1]
	T.eq(cost.w, "IconLabelIndicator")
	T.eq(cost.iconPath, "::/gui/entity_window/icons/symbol_dollar_gear.tga")
	T.eq(cost.label, "+70%")
	T.eq(cost.tooltip, "rc")
	T.eq(cost.labelFontColor, "Negative")
	T.eq(cost.meta.class, "aom-negative-indicator")
	T.eq(em.iconPath, "::/gui/entity_window/icons/symbol_pollution.tga")
	T.eq(em.label, "+35%")
	-- 2: base's ProgressDisplay in the warning class
	T.eq(rows[2].meta.class, "aom-aging-bar")
	local pd = rows[2].layout.children[1]
	T.eq(pd.w, "ProgressDisplay")
	T.eq(pd.value, 0.7)
	T.eq(pd.text, "7/10年")
	T.eq(pd.tooltip, "bar")
	-- 3: the note, an annotation
	T.eq(rows[3].text, "買い替えると元に戻ります。")
	T.eq(rows[3].meta.class, "font-scale-annotation")
	-- a tick reads again; an unreadable answer keeps the card
	answer = nil
	R.handlers[model.EV_TICK]()
	T.eq(calls, 2)
	T.eq(#R.fn(params).children, 1)
	-- within the lifespan: the years left, and a rail line under it
	answer = { aging = { title = "経年劣化", state = "young", note = "耐用年数まで あと 3年" }, f = 0, rail = "鉄道" }
	R.handlers[model.EV_TICK]()
	rows = R.fn(params).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(#rows, 2)
	T.eq(rows[1].text, "耐用年数まで あと 3年")
	T.eq(rows[2].text, "鉄道")
	-- within the lifespan: grey (aom-note); the aged card's note stays white
	T.eq(rows[1].meta.class, "font-scale-annotation, aom-note")
	T.eq(rows[2].meta.class, "font-scale-annotation, aom-note")
	-- ageing off, the rail line alone: as before, no card
	answer = { rail = "鉄道" }
	R.handlers[model.EV_TICK]()
	tree = R.fn(params)
	T.eq(tree.children[1].w, "TextView")
	T.eq(tree.children[1].text, "鉄道")
	T.eq(tree.children[1].meta.class, "font-scale-body, aom-note", "grey alone too")
	-- nothing to show (no lifespan): empty
	answer = {}
	R.handlers[model.EV_TICK]()
	T.eq(#R.fn(params).children, 0)
	-- not the player's: no card
	answer = { aging = AGED }
	R.handlers[model.EV_TICK]()
	T.eq(#R.fn({ entityId = 7, ownershipState = "Other" }).children, 0)
	-- the params wrapped in a ref info first
	T.eq(#R.fn({ is_react_ref_info = true }, params).children, 1)
	-- another vehicle in the same window: nothing until its read
	T.eq(#R.fn({ entityId = 8, ownershipState = "Player" }).children, 0)
	api.gui = nil
end)

T.test("vehicle window plugin without base's widgets: plain icons, label and bar; odd data does not raise", function()
	local _, R = pluginWorld(false)
	local answer = { aging = AGED }
	api.gui = { fireGuiScriptEvent = function() return answer end }
	T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging")
	local params = { entityId = 7 }
	R.fn(params)
	R.mounts[1]()
	local tree = R.fn(params)
	T.eq(#find(tree, "IconLabelIndicator"), 0)
	T.eq(#find(tree, "ProgressBar"), 1, "builtin's bar")
	local labels = {}
	for _, t in ipairs(find(tree, "TextView")) do labels[#labels + 1] = t.text end
	T.truthy(table.concat(labels, "|"):find("+70%|", 1, true), table.concat(labels, "|"))
	for _, t in ipairs(find(tree, "TextView")) do
		if t.text == "+70%" then T.eq(t.meta.class, "font-scale-annotation, negative") end
	end
	for _, a in ipairs({ { aging = { title = "x", state = "aged" } }, { aging = { title = "x" } }, { aging = 5 }, { rail = 3 }, 7 }) do
		answer = a
		R.handlers[model.EV_TICK]()
		T.eq(R.fn(params).w, "BoxLayout")
	end
	api.gui = nil
end)

T.test("AoM window: the economy tab has the line and this game's figures", function()
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local function input(on, aging)
		return {
			lang = "ja",
			tr = function(_id, _key, fallback) return fallback and fallback.ja end,
			isOn = function(id)
				if id == "vehicle_aging" then return on end
				return nil
			end,
			featureName = function(id) return id == "vehicle_aging" and f.name or nil end,
			optionLabel = function(id, key) return id == "vehicle_aging" and key == "maintenance" and "×2" or nil end,
			year = 1990,
			aging = aging,
		}
	end
	local function economy(snap)
		for _, t in ipairs(snap.tabs) do
			if t.key == "economy" then return t end
		end
	end
	local function joined(tab)
		local out = {}
		for _, b in ipairs(tab.blocks) do
			out[#out + 1] = (b.text or "") .. (b.name or "")
			-- this game's values: name | value rows
			if b.kind == "values" then for _, r in ipairs(b.rows) do out[#out + 1] = r[1] .. ": " .. r[2] end end
		end
		return (table.concat(out, "|"):gsub("\n", ""))
	end
	local s = joined(economy(view.snapshot(input(true, { last = { total = 12, aged = 3, bill = 1234567, year = 1990 } }))))
	T.truthy(s:find("車両の経年劣化", 1, true), s)
	T.truthy(s:find("最大×2", 1, true), s)
	T.truthy(s:find("耐用年数を過ぎた車両の運行費 →", 1, true), "its rule row")
	T.truthy(s:find("耐用年数を過ぎた車両: 3台（全12台）", 1, true), s)
	T.truthy(s:find("$1,234,567", 1, true), s)
	-- nothing counted yet
	s = joined(economy(view.snapshot(input(true, nil))))
	T.truthy(s:find("まだありません", 1, true), s)
	-- off: the line with its state, no figures
	s = joined(economy(view.snapshot(input(false, { last = { total = 12, aged = 3, bill = 5, year = 1990 } }))))
	T.eq(s:find("耐用年数を過ぎた車両:", 1, true), nil)
	-- the texts are in aom_window's strings (strings.json)
	T.truthy(tabs.rowsOf("vehicle_aging") and tabs.rowsOf("vehicle_aging").tab == "economy")
	T.truthy(tabs.strings().value_aged and tabs.strings().aging_none)
end)

T.test("vehicle window: the rail line of vehicle_lifespans, also with ageing off; with ageing on, under its card", function()
	local w = world()
	-- 35-year rail models (the setting), a 20-year one left alone
	w.lifespans[10] = 35 * 1461
	w.lifespans[11] = 20 * 1461
	w.lifespans[12] = 40 * 1461
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	-- a two-part train: the shorter part's lifespan counts
	vehicle(w, 1, { { 12, w.gameTime }, { 10, w.gameTime } })
	vehicle(w, 2, { { 10, w.gameTime } }, { carrier = "ROAD" })
	vehicle(w, 3, { { 11, w.gameTime } })
	-- past its (test) lifespan: the ageing line wins
	vehicle(w, 4, { { MODEL, -5 * YEAR } })
	local features = { T.feature("vehicle_aging"), T.feature("vehicle_lifespans") }
	local function read(e, raw)
		w.modParams = raw or {}
		local gs = T.gameScript(features, w)
		local res = gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = e })
		local ui = T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@_testing")
		api.gui = { fireGuiScriptEvent = function() return res end }
		local line = ui.read(e)
		api.gui = nil
		return line
	end
	w.modules["/gui/main/react.lua"] = { RegisterPluginRecipe = function() return {} end }
	w.modules["/gui/main/builtin.lua"] = {}
	w.modules["/gui/entity_window/vehicle/vehicle_eow.script.tl"] = { VehicleEowExtensionPoint = "VEP" }
	local r1 = read(1)
	T.eq(r1.rail, "鉄道の車両は長持ちします（耐用年数 35年）")
	T.eq(r1.aging.state, "young", "the card with the rail line under it")
	T.eq(read(2).rail, nil)
	T.eq(read(2).aging.state, "young")
	-- a rail vehicle this feature did not lengthen (another mod's, or before a restart)
	T.eq(read(3).rail, nil)
	-- past its (test) lifespan: the ageing card
	T.eq(read(4).aging.state, "aged")
	-- ageing off: the rail line still, no card
	local off = read(1, { vehicle_aging = 1 })
	T.eq(off.rail, "鉄道の車両は長持ちします（耐用年数 35年）")
	T.eq(off.aging, nil)
	-- lifespans off: nothing for rail
	T.eq(read(1, { vehicle_lifespans = 1 }).rail, nil)
	-- both off: no answer at all
	T.eq(read(1, { vehicle_aging = 1, vehicle_lifespans = 1 }), nil)
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "en" } end } end }
	T.eq(read(1).rail, "Rail vehicles last long (lifespan 35 years)")
	_G.app = nil
end)
