-- vehicle_aging: past its lifespan a vehicle's running cost rises by 3%
-- a year without a cap (a monthly surcharge), its pollution to x2 over 10
-- years and its noise to x1.25 over 5 (D-20261215-07); before that nothing
-- changes, speed never.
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
-- models with a vehicle part (D-20261128-10): a locomotive (engines with
-- power), a wagon (engines = { }, as vanilla's), a ship, and one whose
-- engine list cannot be measured (userdata without a length), and a land
-- model with no engine list at all (taken as unpowered)
local LOCO, WAGON, SHIP, ODD, NOLIST = 4, 5, 6, 7, 8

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
	w.lifespans = { [MODEL] = LIFESPAN, [MODEL_SHORT] = LIFESPAN / 2, [MODEL_NONE] = 0,
		[LOCO] = LIFESPAN, [WAGON] = LIFESPAN, [SHIP] = LIFESPAN, [ODD] = LIFESPAN, [NOLIST] = LIFESPAN }
	-- the models' vehicle parts as in build 40444's .mdl files (br_185_traxx:
	-- one ELECTRIC engine of 4200; bay_05: engines = { }); MODEL & co. have
	-- none, so their consists keep the mean of all parts
	local odd = newproxy(true)
	getmetatable(odd).__index = function() return nil end
	w.vparts = {
		[LOCO] = { landVehicle = { engines = { { power = 4200, tractiveEffort = 300, type = "ELECTRIC" } } } },
		[WAGON] = { landVehicle = { engines = {} } },
		[SHIP] = { waterVehicle = { availPower = 1e6 } },
		[ODD] = { landVehicle = { engines = odd } },
		[NOLIST] = { landVehicle = {} },
	}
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
		local md = { maintenance = { lifespan = w.lifespans[id] } }
		for k, v in pairs(w.vparts[id] or {}) do md[k] = v end
		return { metadata = md }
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

T.test("settings: the switch only; the three settings of the maxima are gone (D-20261215-07, answer A)", function()
	local o = T.options({ f }, {}).vehicle_aging
	T.eq(o.enabled, true)
	T.eq(o.maintenance, nil); T.eq(o.emissions, nil); T.eq(o.ramp_years, nil)
	T.eq(f.params == nil or #f.params == 0, true)
	-- the generated settings list (mod.json) has none of them
	local fh = assert(io.open(T.root .. "/mod.json"))
	local json = fh:read("*a")
	fh:close()
	T.truthy(json:find('"key": "vehicle_aging"', 1, true), "the switch stays")
	for _, k in ipairs({ "maintenance", "emissions", "ramp_years" }) do
		T.eq(json:find('"vehicle_aging__' .. k .. '"', 1, true), nil, k)
	end
	-- a save's params with the old values: read as nothing, no error
	o = T.options({ f }, { vehicle_aging__maintenance = 3, vehicle_aging__emissions = 3, vehicle_aging__ramp_years = 1 }).vehicle_aging
	T.eq(o.enabled, true); T.eq(o.maintenance, nil)
end)

T.test("the values are the fixed table (D-20261215-07)", function()
	local r = model.rates()
	T.eq(r.costPerYear, 0.03); T.eq(r.pollutionMax, 2); T.eq(r.pollutionYears, 10); T.eq(r.noiseMax, 1.25); T.eq(r.noiseYears, 5)
	local function row(y) return { model.costScale(y, r), model.pollutionScale(y, r), model.noiseScale(y, r) } end
	for y, want in pairs({ [5] = { 1.15, 1.5, 1.25 }, [10] = { 1.3, 2, 1.25 }, [20] = { 1.6, 2, 1.25 }, [30] = { 1.9, 2, 1.25 } }) do
		local got = row(y)
		for i = 1, 3 do T.near(got[i], want[i], 1e-12, "y " .. y .. " #" .. i) end
	end
end)

-- y in years at the decision's rates (D-20261215-07)
local R = model.rates()

T.test("U1: the running cost rises by 3% a year past the lifespan, never capped; y rounded up to half a year", function()
	-- 3% a year (the player's choice of 2026-12-16): x1.3
	-- after 10 years, x1.6 after 20, x4 after 100 (no cap)
	for _, c in ipairs({ { 0, 1 }, { 0.4, 1.015 }, { 0.5, 1.015 }, { 1, 1.03 }, { 5, 1.15 }, { 10, 1.3 }, { 20, 1.6 }, { 30, 1.9 }, { 100, 4 } }) do
		T.near(model.costScale(model.quantizeYears(c[1]), R), c[2], 1e-9, "y " .. c[1])
	end
	-- the step: 0.4 -> 0.5, an exact step stays, nothing below 0
	T.eq(model.quantizeYears(0.4), 0.5); T.eq(model.quantizeYears(1.5), 1.5); T.eq(model.quantizeYears(1.5000001), 2)
	T.eq(model.quantizeYears(0), 0); T.eq(model.quantizeYears(-3), 0); T.eq(model.quantizeYears(nil), 0); T.eq(model.quantizeYears(0 / 0), 0)
	T.eq(model.quantizeYears(100.2), 100.5, "no upper bound")
	T.eq(model.costScale(-1, R), 1)
end)

T.test("U2: pollution x2 at 10 years and noise x1.25 at 5, then flat", function()
	T.near(model.pollutionScale(5, R), 1.5, 1e-12)
	T.near(model.pollutionScale(10, R), 2, 1e-12)
	T.near(model.pollutionScale(20, R), 2, 1e-12)
	T.near(model.noiseScale(2.5, R), 1.125, 1e-12)
	T.near(model.noiseScale(5, R), 1.25, 1e-12)
	T.near(model.noiseScale(20, R), 1.25, 1e-12)
	T.eq(model.pollutionScale(0, R), 1); T.eq(model.noiseScale(0, R), 1)
	T.eq(model.noiseScale(nil, R), 1)
	-- the rates table is optional (M.RATES)
	T.near(model.pollutionScale(5), 1.5, 1e-12)
	-- the default rates are the decision's
	T.eq(R.costPerYear, 0.03); T.eq(R.pollutionMax, 2); T.eq(R.pollutionYears, 10); T.eq(R.noiseMax, 1.25); T.eq(R.noiseYears, 5)
end)

T.test("part years: lifespan in game ms; a model without one never ages", function()
	local Y = 1000
	T.eq(model.partOverYears(0, 30 * Y, 30 * Y - 1, Y), 0)
	T.near(model.partOverYears(0, 30 * Y, 35 * Y, Y), 5, 1e-12)
	T.near(model.partOverYears(0, 30 * Y, 130 * Y, Y), 100, 1e-12, "no cap")
	T.eq(model.partOverYears(0, nil, 1e9, Y), nil)
	T.eq(model.partOverYears(0, 0, 1e9, Y), nil)
	T.eq(model.partOverYears(nil, 1000, 1e9, Y), nil)
	T.eq(model.partOverYears(0, 1000, 1e9, 0), nil)
end)

T.test("U3: the consist's y is the mean of its powered parts' (D-20261128-10); all parts when unknown or none powered", function()
	local Y, L = 1000, 1000
	local now = 21 * Y
	local function loco(buy) return { purchase = buy, lifespan = L, powered = true } end
	local function wagon(buy) return { purchase = buy, lifespan = L, powered = false } end
	-- a locomotive 20 years past, wagons left out
	local y, mean, n = model.overYears({ loco(0), wagon(now), wagon(0) }, now, Y)
	T.eq(y, 20); T.near(mean, 20, 1e-12); T.eq(n, 1)
	-- two locomotives, 10 years past and new: 5
	y, mean, n = model.overYears({ loco(10 * Y), loco(now), wagon(0) }, now, Y)
	T.eq(y, 5); T.eq(n, 2)
	-- a new locomotive before old wagons: 0
	T.eq(model.overYears({ loco(now), wagon(0), wagon(0) }, now, Y), 0)
	-- no part capped: 20 and 0 -> 10, where a per-part cap of 10 gave 5
	T.eq(model.overYears({ { purchase = 0, lifespan = L }, { purchase = now, lifespan = L } }, now, Y), 10)
	-- rounded up: 5 + 0.1 years -> 5.5
	T.eq(model.overYears({ loco(10 * Y - 0.1 * Y) }, now - 5 * Y, Y), 5.5)
	-- no lifespan: not counted; placeholders come in with lifespan nil (vehicle_aging.lua)
	y, mean, n = model.overYears({ loco(0), { purchase = 0, powered = true } }, now, Y)
	T.eq(n, 1); T.eq(y, 20)
	-- powered unknown for one part: all parts (20, 0 and 20 -> 13.33 -> 13.5)
	T.eq(model.overYears({ loco(0), wagon(now), { purchase = 0, lifespan = L } }, now, Y), 13.5)
	-- no powered part: all parts (wagons 20 and 0 -> 10)
	T.eq(model.overYears({ wagon(0), wagon(now) }, now, Y), 10)
	-- nil, empty, junk
	T.eq(model.overYears(nil, now, Y), 0)
	T.eq(model.overYears({}, now, Y), 0)
	T.eq(select(3, model.overYears({ { purchase = 0 } }, now, Y)), 0)
	T.eq(model.overYears({ 7, loco(0) }, now, Y), 20, "a junk entry counts as unknown: all parts")
	T.eq(model.overYears({ loco(0) }, now, nil), 0, "no year length")
	T.eq(#model.agingParts(nil), 0)
	T.eq(#model.agingParts({}), 0)
end)

T.test("U4: the entry has noise and pollution apart; none at y 0; empty takes it out", function()
	local n, p = model.entryValues(5, R)
	T.eq(n, 1.25); T.eq(p, 1.5)
	n, p = model.entryValues(2.5, R)
	T.eq(n, 1.125); T.eq(p, 1.25)
	n, p = model.entryValues(30, R)
	T.eq(n, 1.25); T.eq(p, 2)
	n, p = model.entryValues(0, R)
	T.eq(n, nil); T.eq(p, nil)
	T.eq(model.entryValues(nil, R), nil)
	-- 4 decimals, as written
	n, p = model.entryValues(1 / 3, R)
	T.eq(n, 1.0167); T.eq(p, 1.0333)
	local c = model.changer(7, 1.25, 2)
	T.eq(c.entity, 7)
	T.eq(c.id, "hummer_age_of_mobility.vehicle_aging")
	T.eq(c.modifications.Noise, 1.25)
	T.eq(c.modifications.Pollution, 2)
	T.eq(c.modifications.TopSpeed, nil)
	T.eq(c.modifications.Comfort, nil)
	local k = 0
	for _ in pairs(c.modifications) do k = k + 1 end
	T.eq(k, 2)
	-- one of them only above 1: that one alone
	c = model.changer(7, 1, 1.3)
	T.eq(c.modifications.Noise, nil); T.eq(c.modifications.Pollution, 1.3)
	c = model.changer(7, 1.1, nil)
	T.eq(c.modifications.Noise, 1.1); T.eq(c.modifications.Pollution, nil)
	-- both nil or 1: empty
	T.eq(next(model.changer(7, nil, nil).modifications), nil)
	T.eq(next(model.changer(7, 1, 1).modifications), nil)
	T.eq(model.changer(7).id, "hummer_age_of_mobility.vehicle_aging")
end)

T.test("U5: the monthly charge is |running cost| x (scale - 1) / 12, rounded", function()
	-- running cost x 0.03 x years / 12 (3% a year)
	T.eq(model.monthlyCharge(120000, model.costScale(30, R)), 9000)
	T.eq(model.monthlyCharge(12000, model.costScale(10, R)), 300)
	T.eq(model.monthlyCharge(12000, model.costScale(1, R)), 30)
	T.eq(model.monthlyCharge(-12000, model.costScale(5, R)), 150)
	T.eq(model.monthlyCharge(1000, model.costScale(0.5, R)), 1, "1.25 -> 1")
	T.eq(model.monthlyCharge(12000, model.costScale(0, R)), 0)
	T.eq(model.monthlyCharge(0, 3), 0)
	T.eq(model.monthlyCharge(nil, 3), 0)
	T.eq(model.monthlyCharge(12000, nil), 0)
	T.eq(model.percentText(1.35), "35"); T.eq(model.scaleText(1.175), "1.18"); T.eq(model.scaleText(1.5), "1.5")
end)

T.test("U8: other rates change U1 and U2 from the one place (model.rates)", function()
	local saved = {}
	for k, v in pairs(model.RATES) do saved[k] = v end
	model.RATES.costPerYear, model.RATES.pollutionMax, model.RATES.pollutionYears = 0.2, 3, 20
	model.RATES.noiseMax, model.RATES.noiseYears = 1.5, 10
	local r = model.rates()
	T.near(model.costScale(10, r), 3, 1e-12)
	T.near(model.costScale(30, r), 7, 1e-12)
	T.near(model.pollutionScale(10, r), 2, 1e-12)
	T.near(model.pollutionScale(20, r), 3, 1e-12)
	T.near(model.pollutionScale(40, r), 3, 1e-12)
	T.near(model.noiseScale(5, r), 1.25, 1e-12)
	T.near(model.noiseScale(20, r), 1.5, 1e-12)
	local n, p = model.entryValues(20, r)
	T.eq(n, 1.5); T.eq(p, 3)
	for k, v in pairs(saved) do model.RATES[k] = v end
	-- a copy: changing it leaves the rates alone
	r = model.rates()
	r.costPerYear = 9
	T.eq(model.rates().costPerYear, 0.03)
	-- a rates table with a hole: the decision's value there
	T.near(model.costScale(10, { pollutionMax = 3 }), 1.3, 1e-12)
end)

T.test("the log's buckets: (0, 5], (5, 10], (10, 20], over 20", function()
	T.eq(model.bucket(0), nil); T.eq(model.bucket(nil), nil)
	T.eq(model.bucket(0.5), 1); T.eq(model.bucket(5), 1)
	T.eq(model.bucket(5.5), 2); T.eq(model.bucket(10), 2)
	T.eq(model.bucket(10.5), 3); T.eq(model.bucket(20), 3)
	T.eq(model.bucket(20.5), 4); T.eq(model.bucket(300), 4)
end)

------------------------------------------------------------------------
-- the game script
------------------------------------------------------------------------

T.test("regression: the scales go in as an entry of vanilla's vehicle modifier table, never written directly", function()
	-- vanilla's vehicle_modifier script writes all four scales from its own
	-- entries whenever a landmark (or a mission) changes one: scales written
	-- directly were lost (ships back at 1 / 1 in game 2026-11-16)
	local w = world()
	-- 5 years past, with another mod's speed / comfort / pollution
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
	T.eq(cmds[1].p.modifications.Pollution, 1.5)
	-- speed and comfort are not ours
	T.eq(cmds[1].p.modifications.TopSpeed, nil)
	T.eq(cmds[1].p.modifications.Comfort, nil)
	T.eq(slice(w).veh["1"].n, 1.25)
	T.eq(slice(w).veh["1"].p, 1.5)
	T.eq(slice(w).veh["2"], nil)
	T.eq(w.logsWith("3 vehicles, 1 past their lifespan"), 1)
	-- vanilla writes the vehicle's scales from its entries
	apply(w)
	T.eq(scales(w, 1).noiseScale, 1.25)
	T.eq(scales(w, 1).pollutionScale, 1.5)
	T.eq(scales(w, 1).topSpeedScale, 1)
end)

T.test("a landmark rewriting the vehicle keeps the ageing entry: vanilla adds the two", function()
	local w = world()
	-- 10 years past: pollution x2, noise x1.25
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { carrier = "WATER" })
	tick(w)
	apply(w)
	T.eq(scales(w, 1).pollutionScale, 2)
	-- the ship comes near a town with the statue of liberty (WATER pollution
	-- 0.8): 1 + 1 - 0.2
	landmark(w, 1, { Pollution = 0.8 })
	T.near(scales(w, 1).pollutionScale, 1.8, 1e-9)
	T.eq(scales(w, 1).noiseScale, 1.25)
	-- a town with the lighthouse (WATER speed 1.2): ours stay as they were
	landmark(w, 1, { TopSpeed = 1.2 })
	T.eq(scales(w, 1).pollutionScale, 2)
	T.eq(scales(w, 1).noiseScale, 1.25)
	T.near(scales(w, 1).topSpeedScale, 1.2, 1e-9)
	-- a town without a landmark: the landmark's entry out, ours stay
	landmark(w, 1, {})
	T.eq(scales(w, 1).pollutionScale, 2)
	T.eq(scales(w, 1).noiseScale, 1.25)
	T.eq(scales(w, 1).topSpeedScale, 1)
	-- the next month: nothing to send (the entry is in vanilla's table), and
	-- the line has the vehicle's entry and scales
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 1)
	T.eq(w.logsWith("0 of 1 entries from earlier months at 1 / 1 (sent again); WATER 1: entry p x2.0000 n x1.2500, now p 2.0000 n 1.2500"), 1, w.logs[#w.logs])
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
	T.eq(v.y05 + v.y10 + v.y20 + v.y20plus, 1)
	T.eq(v.y05, 1, "5 years past: the first bucket")
	-- the rates in use (model.rates), not the settings
	T.eq(v.cost_per_year, 0.03); T.eq(v.pollution_max, 2); T.eq(v.pollution_years, 10); T.eq(v.noise_max, 1.25); T.eq(v.noise_years, 5)
	T.eq(v.maintenance_x, nil); T.eq(v.emissions_x, nil); T.eq(v.ramp_years, nil)
	T.eq(v.bill, slice(w).last.bill); T.eq(v.sent, 1); T.eq(v.failed, 0); T.eq(v.entries, 0); T.eq(v.unscaled, 0)
	for k, x in pairs(v) do T.eq(type(x), "number", k) end
	local w2 = world()
	tick(w2)
	T.eq(slice(w2).month_summary.v.vehicles, 0)
	T.eq(slice(w2).month_summary.v.past_life, 0)
	T.eq(slice(w2).month_summary.v.bill, 0)
end)

T.test("U7: month pass: only the vehicles whose value changed get an event", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	vehicle(w, 2, { { MODEL, -2 * YEAR } })
	tick(w)
	T.eq(#entries(w), 2)
	apply(w)
	-- the same month again: nothing
	tick(w)
	T.eq(#entries(w), 2)
	-- a month on: y moves by a month (5 -> 5.08, 2 -> 2.08 round up to 5.5 /
	-- 2.5): both again, vehicle 1 for its pollution alone (its noise stopped
	-- at 5 years); the month after: still within the step, nothing
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 4)
	T.eq(entries(w)[3].p.modifications.Noise, 1.25)
	T.eq(entries(w)[3].p.modifications.Pollution, 1.55)
	apply(w)
	T.near(scales(w, 1).pollutionScale, 1.55, 1e-9, "the new value replaces ours, not on top")
	T.near(scales(w, 1).noiseScale, 1.25, 1e-9)
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 4)
	-- a summary line a month, none for the repeat
	T.eq(w.logsWith("past their lifespan"), 3)
end)

T.test("parts: the factor is the mean of the parts' (oldest and newest together)", function()
	local w = world()
	-- a 10-years-past part and a new one (no powered known: all parts) -> 5
	vehicle(w, 1, { { MODEL, -10 * YEAR }, { MODEL, w.gameTime - YEAR } })
	tick(w)
	T.eq(entries(w)[1].p.modifications.Pollution, 1.5)
	T.eq(slice(w).veh["1"].p, 1.5)
	T.eq(slice(w).veh["1"].y, 5)
end)

T.test("bill: running cost x (scale - 1) / 12 a month per carrier, nominal (no price index)", function()
	local w = world()
	-- 10 and 5 years past (x1.3, x1.15); 12,000 and 24,000 a year; RAIL / ROAD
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
	T.eq(by[J.Carrier.RAIL], -300)
	T.eq(by[J.Carrier.ROAD], -300)
	T.eq(slice(w).last.bill, 600)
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
	-- 10 years past at 3% a year: x1.3
	local A = V * Pidx * 3 / 10 / 12
	local prev = { month = 100, year = 1990, read = true, total = { ["RAIL.vehicle"] = -50000 } }
	local now = { month = 101, year = 1990, read = true, total = { ["RAIL.vehicle"] = -50000 - V * Pidx / 12 - A } }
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
	-- 20 years past: the entry stays the same month after month
	for e = 1, 201 do vehicle(w, e, { { MODEL, -20 * YEAR } }) end
	tick(w)
	-- the first 200 not applied yet (the engine is behind): the next update
	-- sends only the 201st
	tick(w)
	T.eq(#entries(w), 201)
	T.eq(slice(w).veh["1"].p, 2)
	T.eq(slice(w).veh["1"].n, 1.25)
	-- a vehicle whose entry is not in effect (vanilla's table without it):
	-- counted with its id and sent again once
	apply(w)
	vehicle(w, 202, { { MODEL, -20 * YEAR } }, { carrier = "WATER" })
	local d = w.state:get()
	d.f.vehicle_aging.veh["202"] = { n = 1.25, p = 2 }
	w.state:set(d)
	nextMonth(w)
	tick(w)
	T.eq(#entries(w), 202)
	T.eq(entries(w)[202].p.entity, 202)
	T.eq(w.logsWith("1 of 202 entries from earlier months at 1 / 1 (sent again) (e.g. 202 (entry p x2.0000 n x1.2500, WATER))"), 1, w.logs[#w.logs])
	T.eq(slice(w).month_summary.v.unscaled, 1)
	T.eq(slice(w).month_summary.v.entries, 202)
	-- in effect now: the month after, nothing
	apply(w)
	T.eq(scales(w, 202).pollutionScale, 2)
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
	T.near(scales(w, 1).pollutionScale, 1.8, 1e-9)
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

T.test("U10: an old-layout save from the current month: nothing that month, the new values once the next", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	local month = math.floor(w.gameTime / MONTH)
	w.state.data = { f = { vehicle_aging = { veh = { ["1"] = 1.5 }, month = month } }, v = { vehicle_aging = 2 }, core = {} }
	w.vmod = { [1] = { ["hummer_age_of_mobility.vehicle_aging"] = { Noise = 1.5, Pollution = 1.5 } } }
	vanillaWrite(w, 1, w.vmod[1])
	tick(w)
	tick(w)
	T.eq(#sent(w, "journal"), 0, "the month was billed before the save")
	T.eq(#entries(w), 0)
	T.eq(slice(w).veh["1"].p, 1.5, "migrated, not sent yet")
	nextMonth(w)
	tick(w)
	tick(w)
	T.eq(#sent(w, "journal"), 1)
	T.eq(#entries(w), 1)
	T.eq(entries(w)[1].p.modifications.Noise, 1.25)
	T.eq(entries(w)[1].p.modifications.Pollution, 2)
end)

T.test("onDisable: only vehicles with an entry get the empty one (not a record kept for a later send); an old-layout save too", function()
	local w = world()
	for e = 1, 201 do vehicle(w, e, { { MODEL, -10 * YEAR } }) end
	tick(w)
	T.eq(#entries(w), 200)
	-- the 201st has its month's y and bill recorded, no entry yet
	T.eq(slice(w).veh["201"].y, 10)
	T.eq(slice(w).veh["201"].p, nil)
	w.modParams = { vehicle_aging = 1 }
	tick(w)
	local empties = 0
	for _, c in ipairs(entries(w)) do
		if next(c.p.modifications) == nil then
			empties = empties + 1
			T.truthy(c.p.entity ~= 201, "no empty entry for a vehicle without one")
		end
	end
	T.eq(empties, 200)
	-- switched off on a save of the build before (one number per vehicle)
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } })
	-- (core.on: the feature was on in that save, so switching off takes it out)
	w2.state.data = { f = { vehicle_aging = { veh = { ["1"] = 1.5 } } }, v = { vehicle_aging = 2 }, core = { on = { vehicle_aging = true } } }
	w2.modParams = { vehicle_aging = 1 }
	tick(w2)
	T.eq(#entries(w2), 1)
	T.eq(next(entries(w2)[1].p.modifications), nil)
	T.eq(w2.logsWith("switched off: 1 vehicles' noise and pollution entries taken out"), 1)
end)

T.test("a build in progress holds the pass; its post lets it go; a lost post 30 s later", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	-- the core subscribes on the first update
	local gs = tick(w)
	apply(w)
	T.eq(#entries(w), 1)
	-- half a year on y steps from 5 to 5.5 (pollution 1.55): a command is due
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
	T.eq(slice(w).veh["1"].p, 1.5)
	w.components[1].TRANSPORT_VEHICLE = comp
	nextMonth(w)
	tick(w)
	-- 5 -> 5.5 (two months on): 1.55 in vanilla's table, not on top of 1.5
	T.eq(entries(w)[#entries(w)].p.modifications.Pollution, 1.55)
	apply(w)
	T.near(scales(w, 1).pollutionScale, 1.55, 1e-9)
end)

T.test("replaced parts take the entry out; a sold vehicle's record goes without an event; the settings do not change the values yet", function()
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
	-- an old save's emissions setting: no longer a setting, nothing changes
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } })
	tick(w2)
	apply(w2)
	w2.modParams = { vehicle_aging__emissions = 3 }
	nextMonth(w2)
	tick(w2)
	T.eq(#entries(w2), 1)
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

T.test("old settings' values left in the params change nothing; English window line", function()
	local w = world()
	-- the former settings' indices (maintenance x3, emissions x2, 5 years)
	w.modParams = { vehicle_aging__maintenance = 3, vehicle_aging__emissions = 3, vehicle_aging__ramp_years = 1 }
	vehicle(w, 1, { { MODEL, -5 * YEAR } }, { cost = 12000 })
	vehicle(w, 2, { { MODEL, -2.5 * YEAR } }, { cost = 12000 })
	tick(w)
	local by = {}
	for _, c in ipairs(entries(w)) do by[c.p.entity] = c.p.modifications end
	T.eq(by[1].Pollution, 1.5); T.eq(by[1].Noise, 1.25)
	T.eq(by[2].Pollution, 1.25); T.eq(by[2].Noise, 1.125)
	-- 12,000 x 0.15 / 12 + 12,000 x 0.075 / 12
	T.eq(sent(w, "journal")[1].entry.amount, -225)
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "en" } end } end }
	local gs = T.worker("vehicle_aging", w)
	local r = gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = 2 })
	T.eq(r.aging.title, "Ageing")
	T.eq(r.aging.cost.label, "+8%", "7.5 rounded half up")
	T.eq(r.aging.pollution.label, "+25%")
	T.eq(r.aging.noise.label, "+13%")
	-- the bar: the age over the lifespan (32.5 years, 30); its tooltip
	-- the surcharges' rules (D-20261216-15), a single vehicle: no second
	-- sentence
	T.eq(r.aging.bar.text, "32/30 years")
	T.eq(r.aging.bar.tooltip, "Once past its lifespan, the vehicle's running cost rises by 3% of its base every year, without limit;\nits pollution grows to +100% over 10 years and its noise to +25% over 5 years.")
	_G.app = nil
end)

T.test("U7: past 10 years the entry stays (nothing sent) while the bill goes on rising", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	tick(w)
	apply(w)
	T.eq(#entries(w), 1)
	T.eq(sent(w, "journal")[1].entry.amount, -300)
	-- ten years on, month by month: no event, the bill rises to x1.6
	for _ = 1, 120 do
		nextMonth(w)
		tick(w)
	end
	T.eq(#entries(w), 1, "noise and pollution flat: no event")
	local j = sent(w, "journal")
	T.eq(#j, 121)
	-- y 20 at the last month: 12,000 x 0.6 / 12
	T.eq(j[#j].entry.amount, -600)
	T.eq(slice(w).veh["1"].y, 20)
	T.eq(slice(w).veh["1"].c, 600)
	-- the noise stopped at 5 years while pollution still moved: sent then
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -5 * YEAR } })
	tick(w2)
	nextMonth(w2, 6)
	tick(w2)
	T.eq(#entries(w2), 2)
	T.eq(entries(w2)[2].p.modifications.Noise, 1.25)
	T.eq(entries(w2)[2].p.modifications.Pollution, 1.55)
end)

T.test("U10: a record of the old layout (one number for noise and pollution) is read without error and sent again", function()
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } })
	-- a vehicle renewed since: its old entry has to come out
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	-- the state of the build before (stateVersion 2): veh holds the value sent
	w.state.data = { f = { vehicle_aging = { veh = { ["1"] = 1.5, ["2"] = 1.25, ["9"] = 1.5 }, month = 1 } }, v = { vehicle_aging = 2 }, core = {} }
	w.vmod = { [1] = { ["hummer_age_of_mobility.vehicle_aging"] = { Noise = 1.5, Pollution = 1.5 } },
		[2] = { ["hummer_age_of_mobility.vehicle_aging"] = { Noise = 1.25, Pollution = 1.25 } } }
	vanillaWrite(w, 1, w.vmod[1])
	vanillaWrite(w, 2, w.vmod[2])
	tick(w)
	T.eq(w.logsWith("failed"), 0)
	T.eq(w.state.data.v.vehicle_aging, f.gameScript.stateVersion)
	local mods = {}
	for _, c in ipairs(entries(w)) do mods[c.p.entity] = c.p.modifications end
	T.eq(mods[1].Noise, 1.25); T.eq(mods[1].Pollution, 2)
	T.eq(next(mods[2]), nil, "taken out")
	apply(w)
	T.eq(scales(w, 1).pollutionScale, 2); T.eq(scales(w, 1).noiseScale, 1.25)
	T.eq(scales(w, 2).pollutionScale, 1)
	T.eq(slice(w).veh["1"].p, 2)
	T.eq(slice(w).veh["2"], nil)
	T.eq(slice(w).veh["9"], nil, "a gone vehicle's record dropped")
	-- the month marked before is kept: no bill twice for it
	T.eq(slice(w).month ~= 1, true)
	-- odd records in the current layout do not raise either
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } })
	vehicle(w2, 2, { { MODEL, -10 * YEAR } })
	w2.state.data = { f = { vehicle_aging = { veh = { ["1"] = "x", ["2"] = { n = "a" } } } }, v = { vehicle_aging = f.gameScript.stateVersion }, core = {} }
	tick(w2)
	T.eq(w2.logsWith("failed"), 0)
	T.eq(#entries(w2), 2)
	T.eq(slice(w2).veh["1"].p, 2)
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
	d.f.price_index = { last = { from = 359, to = 360, months = 2, vehicle = 4000 } }
	d.v = d.v or {}
	d.v.price_index = 1
	w.state:set(d)
	nextMonth(w)
	local gs = T.worker({ "price_index", "vehicle_aging" }, w)
	gs.update(nil, w.state, 1)
	-- 12,000 a year = 1,000 a month against the table's 2,000; last month's bill 300
	T.eq(w.logsWith("= 1,000 a month; finance table vehicle running costs 2,000 a month (price_index's last bill, months 359..360, includes this feature's surcharge booked then: 300 last month, not taken out) -> ratio 0.500"), 1)
	-- an older version's bill, without its months: nothing to compare with
	local w2 = world()
	vehicle(w2, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	tick(w2)
	d = w2.state:get()
	d.f.price_index = { last = { from = 359, to = 360, vehicle = 2000 } }
	d.v = d.v or {}
	d.v.price_index = 1
	w2.state:set(d)
	nextMonth(w2)
	T.worker({ "price_index", "vehicle_aging" }, w2).update(nil, w2.state, 1)
	T.eq(w2.logsWith("finance table vehicle running costs - a month (no price_index bill to compare with) -> ratio -"), 2, "this month too, not only the first")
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
	-- mixed: the placeholder part left out, the real one 5 years past
	vehicle(w, 2, { { PL, 0 }, { MODEL, -5 * YEAR } })
	-- an entry sent when its model was still there (its mod since removed)
	vehicle(w, 3, { { PL, 0 } })
	w.state.data = { f = { vehicle_aging = { veh = { ["3"] = { n = 1.5, p = 1.5 } } } }, v = { vehicle_aging = f.gameScript.stateVersion }, core = {} }
	w.vmod = { [3] = { ["hummer_age_of_mobility.vehicle_aging"] = { Noise = 1.5, Pollution = 1.5 } } }
	vanillaWrite(w, 3, w.vmod[3])
	tick(w)
	local mods = {}
	for _, c in ipairs(entries(w)) do mods[c.p.entity] = c.p.modifications end
	T.eq(mods[1], nil, "placeholders only: nothing sent")
	T.eq(mods[2].Pollution, 1.5)
	T.eq(next(mods[3]), nil, "taken out")
	apply(w)
	T.eq(scales(w, 3).pollutionScale, 1)
	T.eq(slice(w).veh["3"], nil)
	T.eq(slice(w).veh["1"], nil)
	-- the bill is vehicle 2's share only: 12000 x 0.15 / 12
	local j = sent(w, "journal")
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -150)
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

T.test("vehicle window: the figures of the card and of the rail line in the player's language", function()
	local w = world()
	-- 7.5 years past on average; a 35.5-year rail model
	vehicle(w, 4, { { MODEL, -15 * YEAR }, { MODEL, w.gameTime } })
	w.lifespans[10] = 35.5 * 1461
	vehicle(w, 1, { { 10, w.gameTime } })
	local want = { en = { "+%d+%%$", "lifespan 35.5 years" }, es = { "+%d+\194\160%%$", "35,5" }, de = { "+%d+\194\160%%$", "35,5" }, nl = { "+%d+%%$", "35,5" } }
	for lang, x in pairs(want) do
		T.inLanguage(lang, function()
			local a = guiRead(w, 4).aging
			for _, k in ipairs({ "cost", "pollution", "noise" }) do T.truthy(a[k].label:find("^%" .. x[1]), lang .. " " .. k .. ": " .. a[k].label) end
			-- (the initial rates are whole years: a tuned one here)
			local tip = model.barTip({}, { pollutionYears = 2.5, noiseYears = 7.5 }, function() return "{2} {4}" end,
				require("hummer_age_of_mobility::/core/text.lua").fill, lang)
			T.eq(tip, lang == "en" and "2.5 7.5" or "2,5 7,5", lang)
			local r = {}
			for k, v in pairs(model.rates()) do r[k] = v end
			r.pollutionYears = 12.5
			local bar = model.vehicleView({ now = 5000, yMs = 1000, rates = r, lang = lang, parts = { { purchase = 0, lifespan = 20000, powered = true } } },
				function(k) return f.strings[k].en end, require("hummer_age_of_mobility::/core/text.lua").fill).bar
			T.truthy(bar.tooltip:find(lang == "en" and "12.5" or "12,5", 1, true), lang .. ": " .. bar.tooltip)
			local rail = T.worker("vehicle_lifespans", w).guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = 1 }).rail
			T.truthy(rail:find(x[2], 1, true), lang .. ": " .. rail)
		end)
	end
end)

T.test("vehicle window: the card's data past the lifespan and before it; none for a vehicle that never ages", function()
	local w = world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	vehicle(w, 3, { { MODEL_NONE, -5 * YEAR } })
	-- a train: one part 15 years past, one new: the mean (7.5)
	vehicle(w, 4, { { MODEL, -15 * YEAR }, { MODEL, w.gameTime } })
	-- 14 years past: the bar's age keeps counting (44/30)
	vehicle(w, 5, { { MODEL, -14 * YEAR } })
	local a = guiRead(w, 1).aging
	T.eq(a.title, "経年劣化")
	T.eq(a.state, "aged")
	T.eq(a.age, nil, "no age line: the bar's text has it")
	T.eq(a.cost.label, "+15%")
	T.eq(a.cost.tooltip, "ランニングコストの上乗せ")
	T.eq(a.pollution.label, "+50%")
	T.eq(a.pollution.tooltip, "公害の増加")
	T.eq(a.noise.label, "+25%")
	T.eq(a.noise.tooltip, "騒音の増加")
	T.eq(a.emission, nil)
	T.eq(a.bar.value, 1)
	T.eq(a.bar.text, "35/30年")
	T.eq(a.bar.full, true)
	T.eq(a.bar.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。")
	T.eq(a.note, "買い替えると元に戻ります。")
	-- the read answer's numbers: the same y as the entry and the bill
	local r1 = guiRead(w, 1)
	T.eq(r1.y, 5); T.near(r1.yRaw, 5, 1e-9)
	T.near(r1.cost, 1.15, 1e-12); T.near(r1.pollution, 1.5, 1e-12); T.near(r1.noise, 1.25, 1e-12)
	T.eq(r1.charge, 150, "12,000 a year x 0.15 / 12")
	local y = guiRead(w, 2).aging
	T.eq(y.state, "young")
	T.eq(y.note, nil, "no years-left line")
	T.eq(y.bar.text, "1/30年")
	T.eq(y.bar.value, 0.03, "1/30 in hundredths")
	T.eq(y.bar.full, false)
	T.eq(y.bar.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。", "the same text before the lifespan")
	T.eq(guiRead(w, 2).y, 0)
	T.eq(guiRead(w, 2).charge, 0)
	-- the train: the old part's age and lifespan, y the mean (7.5)
	local t = guiRead(w, 4).aging
	T.eq(t.bar.text, "45/30年")
	T.eq(t.bar.vehicle.index, 1)
	T.eq(t.cost.label, "+23%", "22.5 rounded half up")
	-- past pollution's 10 years: the bar full, the age on, the cost on
	local o = guiRead(w, 5).aging
	T.eq(o.bar.value, 1)
	T.eq(o.bar.text, "44/30年")
	T.eq(o.cost.label, "+42%")
	T.eq(o.pollution.label, "+100%")
	T.eq(o.noise.label, "+25%")
	-- the entry sent and the month's bill, once the game script has passed
	T.eq(guiRead(w, 1).entry, nil)
	tick(w)
	r1 = guiRead(w, 1)
	T.eq(r1.entry.n, 1.25); T.eq(r1.entry.p, 1.5)
	T.eq(r1.billed, 150)
	T.eq(r1.billedY, 5)
	-- no lifespan, gone, none: no card
	T.eq(guiRead(w, 3).aging, nil)
	T.eq(guiRead(w, 99).aging, nil)
	T.eq(guiRead(w, nil).aging, nil)
	-- other events: nothing
	local gs = T.worker("vehicle_aging", w)
	T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", "x", "other.read", { entity = 1 }), nil)
	_G.app = nil
end)

T.test("consists age by their powered parts: the entry, the bill and the card read one value (D-20261128-10)", function()
	local w = world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	local old, half, new = -15 * YEAR, -5 * YEAR, w.gameTime
	-- 1: a new locomotive before 5 wagons 15 years past their lifespan
	vehicle(w, 1, { { LOCO, new }, { WAGON, old }, { WAGON, old }, { WAGON, old }, { WAGON, old }, { WAGON, old } })
	-- 2: a locomotive 5 years past (0.5) before new wagons
	vehicle(w, 2, { { LOCO, half }, { WAGON, new }, { WAGON, new } })
	-- 3: two locomotives, 0.5 and 0, before old wagons: 0.25
	vehicle(w, 3, { { LOCO, half }, { LOCO, new }, { WAGON, old } })
	-- 4: wagons only: all parts, 1 and 0 -> 0.5
	vehicle(w, 4, { { WAGON, old }, { WAGON, new } })
	-- 5: a ship 5 years past: 0.5, as before
	vehicle(w, 5, { { SHIP, half } }, { carrier = "WATER" })
	-- 6: a part whose engines cannot be read: all parts, 0 and 1 -> 0.5
	vehicle(w, 6, { { LOCO, new }, { ODD, old } })
	-- 7: a model gone from the game (no metadata): all parts as before
	vehicle(w, 7, { { LOCO, new }, { 99, old }, { WAGON, old } })
	tick(w)
	local got = {}
	for _, c in ipairs(entries(w)) do got[c.p.entity] = c.p.modifications.Pollution end
	T.eq(got[1], nil, "new locomotive: no entry, the wagons' age left out")
	T.eq(got[2], 1.5)
	T.eq(got[3], 1.25)
	T.eq(got[4], 1.75)
	T.eq(got[5], 1.5)
	T.eq(got[6], 1.75)
	T.eq(got[7], 1.75, "an unreadable part: all parts with a lifespan (0, 15)")
	-- the bill (12,000 a year, +3% a year: 30 y a month): rail 0 + 150 +
	-- 75 + 225 + 225 + 225, the ship 150
	local by = {}
	for _, c in ipairs(sent(w, "journal")) do by[c.entry.category.carrier] = c.entry.amount end
	T.eq(by[J.Carrier.RAIL], -900)
	T.eq(by[J.Carrier.WATER], -150)
	-- the card: the same y; age and years left from the locomotive
	local y = guiRead(w, 1)
	T.eq(y.y, 0)
	T.eq(y.aging.state, "young")
	T.eq(y.aging.bar.text, "0/30年", "the new locomotive's, not the old wagons'")
	T.eq(y.aging.bar.value, 0)
	local a = guiRead(w, 2)
	T.eq(a.y, 5)
	T.eq(a.aging.bar.text, "35/30年")
	T.eq(guiRead(w, 3).y, 2.5)
	T.eq(guiRead(w, 3).aging.bar.text, "35/30年")
	T.eq(guiRead(w, 3).aging.bar.vehicle.index, 1)
	T.eq(guiRead(w, 4).y, 7.5)
	T.eq(guiRead(w, 4).aging.bar.text, "45/30年", "wagons only: all parts")
	T.eq(guiRead(w, 5).y, 5)
	T.eq(guiRead(w, 6).y, 7.5)
	-- the bar's tooltip (D-20261216-15): the unpowered sentence after the
	-- rules, with nothing between in ja, only where parts were left out of
	-- the years (1, 2, 3); not for wagons only (4), a ship (5), a part whose
	-- engines cannot be read (6) or a model gone (7): all parts count there
	local TIP, UNP = "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。", "動力のない客車・貨車・付随車の年数は数えません。"
	T.eq(guiRead(w, 1).aging.bar.tooltip, TIP .. "\n" .. UNP)
	T.eq(guiRead(w, 2).aging.bar.tooltip, TIP .. "\n" .. UNP)
	T.eq(guiRead(w, 3).aging.bar.tooltip, TIP .. "\n" .. UNP)
	for e = 4, 7 do T.eq(guiRead(w, e).aging.bar.tooltip, TIP, "entity " .. e) end
	-- en: one space between
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "en" } end } end }
	T.eq(guiRead(w, 1).aging.bar.tooltip, "Once past its lifespan, the vehicle's running cost rises by 3% of its base every year, without limit;\nits pollution grows to +100% over 10 years and its noise to +25% over 5 years.\nUnpowered coaches, wagons and trailers do not count towards the age.")
	T.eq(guiRead(w, 5).aging.bar.tooltip, "Once past its lifespan, the vehicle's running cost rises by 3% of its base every year, without limit;\nits pollution grows to +100% over 10 years and its noise to +25% over 5 years.")
	_G.app = nil
end)

T.test("a land model without an engine list ages as unpowered (the shared poweredOf, read from vehicle_aging)", function()
	local w = world()
	local old, new = -15 * YEAR, w.gameTime
	-- 1: a new locomotive before an old part without an engine list: read
	-- as unpowered (false), it is left out, so no entry (were it unknown,
	-- all parts would count: 0 and 1 -> 0.5)
	vehicle(w, 1, { { LOCO, new }, { NOLIST, old } })
	-- 2: such parts only: no powered part, all parts, 15 and 0 -> 7.5
	vehicle(w, 2, { { NOLIST, old }, { NOLIST, new } })
	tick(w)
	local got = {}
	for _, c in ipairs(entries(w)) do got[c.p.entity] = c.p.modifications.Pollution end
	T.eq(got[1], nil, "unpowered, not unknown: the old part left out")
	T.eq(got[2], 1.75)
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
	-- a part just bought: 0 of its lifespan; just under it: the age floored
	local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 0, yMs = Y }, tr, fill)
	T.eq(v.bar.text, "0/5年"); T.eq(v.bar.value, 0)
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 4.9 * Y, yMs = Y }, tr, fill)
	T.eq(v.bar.text, "4/5年"); T.near(v.bar.value, 0.98, 1e-12)
	-- just past: the first step, half a year
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 5.01 * Y, yMs = Y }, tr, fill)
	T.eq(v.state, "aged")
	T.eq(v.y, 0.5)
	T.eq(v.bar.text, "5/5年")
	T.eq(v.bar.value, 1)
	T.eq(v.cost.label, "+2%", "1.5 rounded half up")
	T.eq(v.pollution.label, "+5%")
	T.eq(v.noise.label, "+3%")
	-- far past: the bar full, the running cost on (45 years: +135%)
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 50 * Y, yMs = Y }, tr, fill)
	T.eq(v.bar.value, 1)
	T.eq(v.bar.text, "50/5年")
	T.eq(v.cost.label, "+135%")
	T.eq(v.pollution.label, "+100%")
	T.eq(v.noise.label, "+25%")
	T.eq(v.age, nil)
	-- the rates given: the surcharges follow them, the bar does not
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 5 * Y } }, now = 50 * Y, yMs = Y,
		rates = { costPerYear = 0.2, pollutionMax = 3, pollutionYears = 50, noiseMax = 1.5, noiseYears = 8 } }, tr, fill)
	T.eq(v.bar.text, "50/5年")
	T.eq(v.bar.value, 1)
	-- the bar's tooltip follows the rates (D-20261216-15): +20 a year, +200
	-- over 50 years, +50 over 8 years
	T.eq(v.bar.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+20%ずつ上がり続け、\n公害は50年で+200%、騒音は8年で+50%まで増えます。")
	T.eq(v.cost.label, "+900%")
	T.eq(v.pollution.label, "+180%")
end)

-- the gauge of D-20261216-01 (addenda 1 and 2): age over lifespan, full
-- and yellow once past it; the goal's U1..U5 on model.vehicleView
local function gaugeTr(lang)
	return function(k) return f.strings[k][lang] end
end
local function gaugeFill(s, ...) local x = { ... } return (s:gsub("{(%d)}", function(i) return tostring(x[tonumber(i)]) end)) end
local GY = 1000

T.test("gauge: the running cost's mark at 3% a year, a half rounded up", function()
	for _, c in ipairs({ { 0.5, "+2%" }, { 1, "+3%" }, { 1.5, "+5%" }, { 10, "+30%" }, { 31, "+93%" } }) do
		local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = (35 + c[1]) * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
		T.eq(v.y, c[1], "y " .. c[1])
		T.eq(v.cost.label, c[2], "y " .. c[1])
	end
end)

T.test("gauge U1: within the lifespan the bar alone, age over lifespan, no text or marks, the rules' tooltip", function()
	local info = { parts = { { purchase = 0, lifespan = 35 * GY } }, now = 28 * GY, yMs = GY }
	local v = model.vehicleView(info, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "young")
	T.near(v.bar.value, 0.8, 1e-12)
	T.eq(v.bar.text, "28/35年")
	T.eq(v.bar.full, false)
	T.eq(v.bar.age, 28); T.eq(v.bar.lifespan, 35)
	T.eq(v.bar.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。", "the surcharges' rules before the lifespan too (D-20261216-15)")
	T.eq(v.note, nil, "no years-left line")
	T.eq(v.age, nil)
	T.eq(v.cost, nil); T.eq(v.pollution, nil); T.eq(v.noise, nil)
	T.eq(model.vehicleView(info, gaugeTr("en"), gaugeFill).bar.text, "28/35 years")
end)

T.test("gauge U2: past the lifespan the bar full with the age on, the three marks, the renew line", function()
	local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 66 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "aged")
	T.eq(v.bar.value, 1)
	T.eq(v.bar.full, true)
	T.eq(v.bar.text, "66/35年")
	T.eq(v.bar.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。", "the same text past the lifespan")
	-- 31 years past: +93% running cost, pollution and noise at their maxima
	T.eq(v.cost.label, "+93%"); T.eq(v.pollution.label, "+100%"); T.eq(v.noise.label, "+25%")
	T.eq(v.cost.tooltip, "ランニングコストの上乗せ")
	T.eq(v.age, nil, "no \"N years (lifespan M years)\" line")
	T.eq(v.note, "買い替えると元に戻ります。")
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 66 * GY, yMs = GY }, gaugeTr("en"), gaugeFill).bar.text, "66/35 years")
end)

T.test("gauge U3: at the lifespan still young, below full; the first month past full with +2/+5/+3; a lifespan of 22.5", function()
	local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 35 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "young")
	T.truthy(v.bar.value < 1, "not full")
	T.eq(v.bar.value, model.YOUNG_MAX)
	T.eq(v.bar.full, false)
	T.eq(v.bar.text, "35/35年")
	T.eq(v.cost, nil)
	-- a month past: the aged card
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 35 * GY + GY / 12, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "aged")
	T.eq(v.bar.value, 1); T.eq(v.bar.full, true)
	T.eq(v.bar.text, "35/35年")
	T.eq(v.cost.label, "+2%"); T.eq(v.pollution.label, "+5%"); T.eq(v.noise.label, "+3%")
	-- a lifespan that is not whole years: one decimal
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 22.5 * GY } }, now = 20.7 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.bar.text, "20/22.5年")
	T.eq(v.bar.value, 0.92, "in hundredths")
	-- past a lifespan that is not whole years: the text's age is at least
	-- the lifespan rounded up, never a numerator under the denominator on
	-- the full bar ("18/17.5", not "17/17.5"); bar.age stays the floored age
	local function at(y) return model.vehicleView({ parts = { { purchase = 0, lifespan = 17.5 * GY } }, now = y * GY, yMs = GY }, gaugeTr("ja"), gaugeFill) end
	v = at(17.6)
	T.eq(v.state, "aged"); T.eq(v.bar.value, 1)
	T.eq(v.bar.text, "18/17.5年"); T.eq(v.bar.age, 17)
	T.eq(model.barReadout(v.bar).label, "18/17.5年"); T.eq(model.barReadout(v.bar).age, 17)
	T.eq(at(18.2).bar.text, "18/17.5年")
	T.eq(at(19.0).bar.text, "19/17.5年")
	-- within it: floored as before
	T.eq(at(17.4).bar.text, "17/17.5年"); T.eq(at(17.4).state, "young")
	-- a tick later the value does not change (no redraw every tick)
	local a1 = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 28 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill).bar.value
	local a2 = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 28 * GY + 2, yMs = GY }, gaugeTr("ja"), gaugeFill).bar.value
	T.eq(a1, a2)
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 22.5 * GY } }, now = 20.7 * GY, yMs = GY }, gaugeTr("en"), gaugeFill).bar.text, "20/22.5 years")
end)

T.test("gauge U4: a mixed consist shows the powered part whose lifespan ends first, the one furthest past", function()
	-- within: a newer locomotive first, the one with 7 years left second; an
	-- old wagon (unpowered) is left out
	local parts = {
		{ purchase = 20 * GY, lifespan = 35 * GY, powered = true, model = 41 },
		{ purchase = 0, lifespan = 35 * GY, powered = true, model = 42 },
		{ purchase = -40 * GY, lifespan = 35 * GY, powered = false, model = 43 },
	}
	local v = model.vehicleView({ parts = parts, now = 28 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "young")
	T.eq(v.bar.text, "28/35年")
	T.eq(v.bar.vehicle.index, 2); T.eq(v.bar.vehicle.model, 42)
	-- past: 5 years past (40 years, lifespan 35) and 15 years past (50, 35):
	-- the latter's
	parts = {
		{ purchase = 10 * GY, lifespan = 35 * GY, powered = true, model = 41 },
		{ purchase = 0, lifespan = 35 * GY, powered = true, model = 42 },
	}
	v = model.vehicleView({ parts = parts, now = 50 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.state, "aged")
	T.eq(v.bar.text, "50/35年")
	T.eq(v.bar.vehicle.index, 2)
	-- the surcharges are the mean y (5 and 15: 10), as billed
	T.eq(v.y, 10); T.eq(v.cost.label, "+30%")
	-- lifespans differ: the part past it counts, not the older one
	parts = {
		{ purchase = 0, lifespan = 40 * GY, powered = true },
		{ purchase = 5 * GY, lifespan = 30 * GY, powered = true },
	}
	v = model.vehicleView({ parts = parts, now = 38 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.bar.text, "33/30年")
	T.eq(v.bar.vehicle.index, 2)
end)

T.test("gauge U5: age 0, no lifespan (nil, 0), no powered part, odd input: no error", function()
	local v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY } }, now = 0, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.bar.text, "0/35年"); T.eq(v.bar.value, 0); T.eq(v.bar.age, 0)
	-- bought after now (a clock read early): age 0, not negative
	v = model.vehicleView({ parts = { { purchase = 2 * GY, lifespan = 35 * GY } }, now = 0, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.bar.text, "0/35年"); T.eq(v.bar.value, 0)
	-- no lifespan: no card, so no bar
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = nil } }, now = 10 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill), nil)
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 0 } }, now = 10 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill), nil)
	T.eq(model.vehicleView({ parts = { { purchase = 0, lifespan = 0, powered = true } }, now = 10 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill), nil)
	-- no powered part (wagons only): all parts, as the surcharges
	v = model.vehicleView({ parts = { { purchase = 0, lifespan = 35 * GY, powered = false }, { purchase = 10 * GY, lifespan = 35 * GY, powered = false } },
		now = 28 * GY, yMs = GY }, gaugeTr("ja"), gaugeFill)
	T.eq(v.bar.text, "28/35年"); T.eq(v.bar.vehicle.index, 1)
	-- odd parts: no error
	T.eq(model.vehicleView({ parts = { 7, "x" }, now = 10, yMs = GY }, gaugeTr("ja"), gaugeFill), nil)
	T.eq(model.vehicleView({ parts = nil, now = 10, yMs = GY }, gaugeTr("ja"), gaugeFill), nil)
	T.eq(model.barReadout(nil), nil)
	T.eq(model.barReadout(5), nil)
end)

-- D-20261216-15: the bar's tooltip tells the surcharges past the
-- lifespan, before it and past it alike, with a second sentence when the
-- consist's years leave unpowered parts out
T.test("bar tooltip: the rules from the rates; the unpowered sentence only where parts were left out", function()
	local TIP, UNP = "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。", "動力のない客車・貨車・付随車の年数は数えません。"
	local function view(parts, now, extra)
		local info = { parts = parts, now = now * GY, yMs = GY }
		for k, v in pairs(extra or {}) do info[k] = v end
		return model.vehicleView(info, gaugeTr(info.lang or "ja"), gaugeFill)
	end
	local L, W = { purchase = 0, lifespan = 30 * GY, powered = true }, { purchase = 0, lifespan = 30 * GY, powered = false }
	-- a locomotive and wagons: before and past the lifespan alike
	T.eq(view({ L, W, W }, 10).bar.tooltip, TIP .. "\n" .. UNP, "ja: on its own line")
	T.eq(view({ L, W, W }, 40).bar.tooltip, TIP .. "\n" .. UNP)
	-- en: on its own line too
	T.eq(model.vehicleView({ parts = { L, W }, now = 40 * GY, yMs = GY }, gaugeTr("en"), gaugeFill).bar.tooltip, "Once past its lifespan, the vehicle's running cost rises by 3% of its base every year, without limit;\nits pollution grows to +100% over 10 years and its noise to +25% over 5 years.\nUnpowered coaches, wagons and trailers do not count towards the age.")
	T.eq(model.vehicleView({ parts = { L }, now = 40 * GY, yMs = GY }, gaugeTr("en"), gaugeFill).bar.tooltip, "Once past its lifespan, the vehicle's running cost rises by 3% of its base every year, without limit;\nits pollution grows to +100% over 10 years and its noise to +25% over 5 years.")
	-- all powered (double heading, a multiple unit): no second sentence
	T.eq(view({ L, { purchase = 0, lifespan = 30 * GY, powered = true } }, 40).bar.tooltip, TIP)
	-- a single bus (powered unknown: the part alone, all parts count)
	T.eq(view({ { purchase = 0, lifespan = 12 * GY } }, 5).bar.tooltip, TIP)
	T.eq(view({ { purchase = 0, lifespan = 12 * GY, powered = true } }, 15).bar.tooltip, TIP)
	-- powered unreadable for one part: all parts count
	T.eq(view({ L, { purchase = 0, lifespan = 30 * GY } }, 40).bar.tooltip, TIP)
	-- no powered part with a lifespan (wagons only, a locomotive model
	-- without one): all parts count
	T.eq(view({ W, W }, 40).bar.tooltip, TIP)
	T.eq(view({ { purchase = 0, powered = true }, W }, 40).bar.tooltip, TIP)
	-- the rates: every number follows them; years not whole read with one decimal
	local r = { costPerYear = 0.05, pollutionMax = 1.5, pollutionYears = 12.5, noiseMax = 1.1, noiseYears = 4 }
	T.eq(view({ L }, 10, { rates = r }).bar.tooltip,
		"耐用年数を過ぎると、ランニングコストが年に元の額の+5%ずつ上がり続け、\n公害は12.5年で+50%、騒音は4年で+10%まで増えます。")
	-- the three marks' tooltips and the renew line stay as they were
	local v = view({ L, W }, 40)
	T.eq(v.cost.tooltip, "ランニングコストの上乗せ")
	T.eq(v.pollution.tooltip, "公害の増加")
	T.eq(v.noise.tooltip, "騒音の増加")
	T.eq(v.note, "買い替えると元に戻ります。")
	-- the readout's bar carries it
	T.eq(model.barReadout(v.bar).tooltip, TIP .. "\n" .. UNP)
	T.eq(model.barReadout({ value = 0 }).tooltip, nil)
	-- both keys in ja and en, without the words D-20261208-05 keeps out
	for _, k in ipairs({ "card_bar_tip", "card_bar_tip_unpowered" }) do
		T.truthy(type(f.strings[k].ja) == "string" and f.strings[k].ja ~= "", k .. " ja")
		T.truthy(type(f.strings[k].en) == "string" and f.strings[k].en ~= "", k .. " en")
		for _, word in ipairs({ "足す", "足し", "置く", "置き" }) do
			T.eq(f.strings[k].ja:find(word, 1, true), nil, k .. ": " .. word)
		end
	end
end)

-- (card_bar_tip came back under D-20261216-15 with the rules' text, so it
-- is not among the removed keys any more)
T.test("gauge: the removed keys are gone from the feature and from strings.json; vehicle_rail stays", function()
	for _, k in ipairs({ "card_age", "card_left" }) do
		T.eq(f.strings[k], nil, k)
	end
	local fh = assert(io.open(T.root .. "/strings.json", "r"))
	local js = fh:read("*a")
	fh:close()
	for _, k in ipairs({ "card_age", "card_left" }) do
		T.eq(js:find("hummer_age_of_mobility_vehicle_aging__s__" .. k .. "\"", 1, true), nil, k .. " in strings.json")
	end
	T.truthy(js:find("hummer_age_of_mobility_vehicle_aging__s__card_bar\"", 1, true), "card_bar kept")
	T.truthy(js:find("hummer_age_of_mobility_vehicle_aging__s__card_bar_tip\"", 1, true), "card_bar_tip in strings.json")
	T.truthy(js:find("hummer_age_of_mobility_vehicle_aging__s__card_bar_tip_unpowered\"", 1, true), "card_bar_tip_unpowered in strings.json")
	T.truthy(js:find("hummer_age_of_mobility_vehicle_lifespans__s__vehicle_rail\"", 1, true), "vehicle_rail kept")
	T.truthy(T.feature("vehicle_lifespans").strings.vehicle_rail)
end)

T.test("the read-only readout for eval: the month's y, entry and bill, the scales now; nothing sent", function()
	local readout = require "hummer_age_of_mobility::/features/vehicle_aging/readout.lua"
	local w = world()
	vehicle(w, 1, { { MODEL, -20 * YEAR } }, { cost = 120000 })
	vehicle(w, 2, { { MODEL, w.gameTime - YEAR } })
	tick(w)
	apply(w)
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		T.eq(name, "hummer_age_of_mobility::/age_of_mobility.gs"); return 700 end }
	w.add(700, "GAME_SCRIPT", { state = w.state:get() })
	local sentBefore = #w.sent
	local r = readout.readout(1)
	T.eq(#w.sent, sentBefore, "nothing sent")
	T.eq(r.state, nil)
	local v = r.vehicle
	T.eq(v.y, 20); T.near(v.yRaw, 20, 1e-9)
	T.eq(v.entry.n, 1.25); T.eq(v.entry.p, 2)
	T.near(v.cost, 1.6, 1e-12); T.near(v.pollution, 2, 1e-12); T.near(v.noise, 1.25, 1e-12)
	T.eq(v.now.pollutionScale, 2); T.eq(v.now.noiseScale, 1.25)
	T.eq(v.runningCost, 120000)
	-- E2's check: the bill booked = round(|getRunningCost| x (scale - 1) / 12)
	T.eq(v.billed, 6000); T.eq(v.charge, 6000)
	T.eq(sent(w, "journal")[1].entry.amount, -6000)
	-- the bar (gauge U6): the window's bar under the readout's names, from
	-- the same read the window makes
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	local shown = guiRead(w, 1).aging.bar
	local b = readout.readout(1).vehicle.bar
	T.eq(b.label, shown.text); T.eq(b.label, "50/30年")
	T.eq(b.ratio, shown.value); T.eq(b.ratio, 1)
	T.eq(b.full, true); T.eq(b.age, 50); T.eq(b.lifespan, 30)
	T.eq(b.vehicle.index, 1); T.eq(b.vehicle.model, MODEL)
	T.eq(b.tooltip, shown.tooltip); T.eq(b.tooltip, "耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、\n公害は10年で+100%、騒音は5年で+25%まで増えます。")
	T.eq(#w.sent, sentBefore, "nothing sent by the bar's read either")
	-- a new vehicle: no record, its bar all the same
	v = readout.readout(2).vehicle
	T.eq(v.y, nil); T.eq(v.entry, nil); T.eq(v.cost, 1)
	shown = guiRead(w, 2).aging.bar
	T.eq(v.bar.label, shown.text); T.eq(v.bar.label, "1/30年")
	T.eq(v.bar.ratio, shown.value); T.eq(v.bar.full, false)
	-- the month and the vehicles with a record
	r = readout.readout()
	T.eq(r.records, 1); T.eq(r.vehicles[1].entity, 1)
	T.eq(r.summary.past_life, 1)
	T.eq(r.rates.costPerYear, 0.03)
	-- no state: the reason, the vehicle's own figures all the same
	api.engine.system.gameScriptSystem = nil
	r = readout.readout(1)
	T.truthy(r.state:find("not read", 1, true))
	T.eq(r.vehicle.now.pollutionScale, 2)
	T.eq(r.vehicle.y, nil)
	-- a gone vehicle, odd ids: no error, no bar
	T.eq(readout.readout(999).vehicle.now, nil)
	T.eq(readout.readout(999).vehicle.bar, nil)
	T.eq(readout.readout("x").vehicle.entity, "x")
	T.eq(readout.readout("x").vehicle.bar, nil)
	-- the window's read failing: no bar, the month's figures all the same
	local feat = require "hummer_age_of_mobility::/features/vehicle_aging.lua"
	local h = feat.gui.handleEvent
	feat.gui.handleEvent = function() error("boom") end
	v = readout.readout(1).vehicle
	feat.gui.handleEvent = h
	T.eq(v.bar, nil); T.eq(v.now.pollutionScale, 2)
	_G.app = nil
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

local AGED = { title = "経年劣化", state = "aged",
	cost = { label = "+70%", tooltip = "rc" }, pollution = { label = "+70%", tooltip = "po" }, noise = { label = "+25%", tooltip = "no" },
	bar = { value = 1, text = "22/15年", full = true, tooltip = "tip" }, note = "買い替えると元に戻ります。" }
local YOUNG = { title = "経年劣化", state = "young", bar = { value = 0.8, text = "28/35年", full = false, tooltip = "tip" } }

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
	T.eq(#rows, 3, "surcharges, bar, note")
	-- 1: no age line (the bar's text has it): an empty text takes the free
	-- width, the three surcharges at the right end in base's negative colour
	T.eq(rows[1].children[1].text, "")
	T.eq(rows[1].children[1].meta.class, "font-scale-body, aom-grow")
	T.eq(#rows[1].children, 2)
	-- the three surcharges together in one holder that takes no free width
	local holder = rows[1].children[2]
	T.eq(holder.meta.class, "aom-effect")
	T.eq(holder.w, "Component")
	T.eq(holder.layout.w, "BoxLayout")
	-- each surcharge in its own cell Component (the fare's shape)
	T.eq(holder.layout.children[1].w, "Component")
	T.eq(#holder.layout.children, 3)
	local cost, em = holder.layout.children[1].layout.children[1], holder.layout.children[2].layout.children[1]
	local noise = holder.layout.children[3].layout.children[1]
	T.eq(cost.w, "IconLabelIndicator")
	T.eq(cost.iconPath, "::/gui/entity_window/icons/symbol_dollar_gear.tga")
	T.eq(cost.label, "+70%")
	T.eq(cost.tooltip, "rc")
	T.eq(cost.labelFontColor, "Negative")
	T.eq(cost.meta.class, "aom-negative-indicator")
	T.eq(em.iconPath, "::/gui/entity_window/icons/symbol_pollution.tga")
	T.eq(em.label, "+70%")
	T.eq(em.tooltip, "po")
	-- noise last, as vanilla's pollution then noise
	T.eq(noise.w, "IconLabelIndicator")
	T.eq(noise.iconPath, "::/gui/entity_window/icons/symbol_noise.tga")
	T.eq(noise.label, "+25%")
	T.eq(noise.tooltip, "no")
	T.eq(noise.labelFontColor, "Negative")
	-- 2: base's ProgressDisplay, full, in the warning class, the read's
	-- tooltip (D-20261216-15)
	T.eq(rows[2].meta.class, "aom-aging-bar")
	local pd = rows[2].layout.children[1]
	T.eq(pd.w, "ProgressDisplay")
	T.eq(pd.value, 1)
	T.eq(pd.text, "22/15年")
	T.eq(pd.tooltip, "tip")
	-- 3: the note, an annotation
	T.eq(rows[3].text, "買い替えると元に戻ります。")
	T.eq(rows[3].meta.class, "font-scale-annotation")
	-- a tick reads again; an unreadable answer keeps the card
	answer = nil
	R.handlers[model.EV_TICK]()
	T.eq(calls, 2)
	T.eq(#R.fn(params).children, 1)
	-- within the lifespan: the bar alone in base's colour, the same tooltip; the
	-- rail line of the same answer is not shown (D-20261216-01 addendum 2)
	answer = { aging = YOUNG, f = 0, rail = "鉄道" }
	R.handlers[model.EV_TICK]()
	rows = R.fn(params).children[1].children[2].extraChildrenPermanent[1].children
	T.eq(#rows, 1, "the bar alone")
	T.eq(rows[1].meta.class, "aom-aging-gauge", "not the warning class")
	pd = rows[1].layout.children[1]
	T.eq(pd.w, "ProgressDisplay")
	T.eq(pd.value, 0.8)
	T.eq(pd.text, "28/35年")
	T.eq(pd.tooltip, "tip")
	T.eq(#find(R.fn(params), "IconLabelIndicator"), 0, "no surcharges")
	for _, t in ipairs(find(R.fn(params), "TextView")) do T.truthy(t.text ~= "鉄道", "no rail line") end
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
	T.truthy(table.concat(labels, "|"):find("+70%|+70%|+25%", 1, true), table.concat(labels, "|"))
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

------------------------------------------------------------------------
-- the age in vanilla's windows (age_display.lua, D-20261216-12): what the
-- readout and the card's read carry
------------------------------------------------------------------------

T.test("age display U9: the card's read sends the react state's counts; the GUI side answers as before without them", function()
	local _, R = pluginWorld(true)
	local seen = {}
	api.gui = { fireGuiScriptEvent = function(_id, _name, p) seen[#seen + 1] = p return { aging = AGED } end }
	package.loaded["hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"] = nil
	local D = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"
	T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging")
	local params = { entityId = 7, ownershipState = "Player" }
	R.fn(params)
	R.mounts[1]()
	T.eq(seen[1].entity, 7)
	T.eq(type(seen[1].display), "table")
	T.eq(seen[1].display.installed, false)
	T.eq(seen[1].display.calls, 0)
	-- the counts as they stand at each read (the module of this Lua state)
	local util = { getMinPurchaseTimeAndLifespan = function() return { 0, 1 } end }
	D.install({ util = util, enabled = true, parts = { partsOf = function() return {} end }, model = model }, function() end)
	util.getMinPurchaseTimeAndLifespan({})
	R.handlers[model.EV_TICK]()
	T.eq(seen[2].display.installed, true); T.eq(seen[2].display.on, true)
	T.eq(seen[2].display.calls, 1); T.eq(seen[2].display.vanilla["not readable"], 1)
	api.gui = nil
	-- the GUI side: the same answer with or without display
	local w = world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	vehicle(w, 1, { { MODEL, -5 * YEAR } })
	local gs = T.worker("vehicle_aging", w)
	local a = gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ, { entity = 1 })
	local b = gs.guiHandleEvent(nil, w.state, w.guiState, "", "hummer_age_of_mobility", model.EV_READ,
		{ entity = 1, display = { installed = true, calls = 3 } })
	T.eq(a.aging.bar.text, b.aging.bar.text); T.eq(a.y, b.y); T.eq(a.charge, b.charge)
	_G.app = nil
end)

T.test("age display U8: the readout's display: vanilla's and AoM's part, the texts, the react state's report", function()
	-- one Lua state's modules: the readout, the feature and age_display read
	-- together (earlier tests read some of them again)
	for _, m in ipairs({ "features/vehicle_aging/readout.lua", "features/vehicle_aging.lua", "features/vehicle_aging/age_display.lua" }) do
		package.loaded["hummer_age_of_mobility::/" .. m] = nil
	end
	local readout = require "hummer_age_of_mobility::/features/vehicle_aging/readout.lua"
	local w = world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	local now = w.gameTime
	api.engine.util.formatAge = function(a, b) return string.format("%d..%d", a, b) end
	-- a new locomotive (1 year) and old wagons (40 years: past the 30)
	vehicle(w, 1, { { LOCO, now - YEAR }, { WAGON, now - 40 * YEAR }, { WAGON, now - 40 * YEAR } })
	-- wagons only
	vehicle(w, 2, { { WAGON, now - 10 * YEAR }, { WAGON, now - 2 * YEAR } })
	-- two locomotives, 5 and 37 years: the latter, past its lifespan
	vehicle(w, 3, { { LOCO, now - 5 * YEAR }, { LOCO, now - 37 * YEAR }, { WAGON, now - 40 * YEAR } })
	local sentBefore = #w.sent
	local stateBefore = w.state.sets
	local d = readout.readout(1).vehicle.display
	T.eq(d.used, "aom"); T.eq(d.why, nil)
	T.eq(d.aom.index, 1); T.eq(d.aom.purchase, now - YEAR); T.eq(d.aom.lifespan, LIFE_YEARS * YEAR); T.eq(d.aom.model, LOCO)
	T.eq(d.vanilla.index, 2); T.eq(d.vanilla.purchase, now - 40 * YEAR); T.eq(d.vanilla.lifespan, LIFE_YEARS * YEAR)
	T.eq(d.text.aom, string.format("%d..%d", now - YEAR, now))
	T.eq(d.text.vanilla, string.format("%d..%d", now - 40 * YEAR, now))
	T.eq(d.remaining, string.format("%d..%d", now, now - YEAR + LIFE_YEARS * YEAR))
	-- the bar's part is the display's
	T.eq(readout.readout(1).vehicle.bar.vehicle.index, d.aom.index)
	d = readout.readout(3).vehicle.display
	T.eq(d.aom.index, 2); T.eq(readout.readout(3).vehicle.bar.vehicle.index, 2)
	T.eq(d.remaining, nil, "past its lifespan")
	-- no powered part: vanilla's
	d = readout.readout(2).vehicle.display
	T.eq(d.aom, nil); T.eq(d.used, "vanilla"); T.eq(d.why, "no powered part with a lifespan")
	T.eq(d.vanilla.index, 1); T.eq(d.text.aom, nil)
	T.eq(d.text.vanilla, string.format("%d..%d", now - 10 * YEAR, now))
	-- a gone vehicle: no error
	d = readout.readout(999).vehicle.display
	T.eq(d.used, "vanilla"); T.eq(d.why, "not readable")
	-- no formatAge: the parts, no texts
	api.engine.util.formatAge = nil
	d = readout.readout(1).vehicle.display
	T.eq(d.aom.index, 1); T.eq(d.text.aom, nil); T.eq(d.remaining, nil)
	-- the react state's report: none before a read brought one
	local feat = require "hummer_age_of_mobility::/features/vehicle_aging.lua"
	T.eq(readout.readout(1).vehicle.display.react, nil)
	T.eq(readout.readout().display.react, nil)
	feat.gui.handleEvent({}, nil, nil, model.EV_READ,
		{ entity = 1, display = { installed = true, on = true, pending = false, deferred = true, source = "params", calls = 12, aom = 9, vanilla = { off = 1 }, errors = 0 } })
	local r = readout.readout(1).vehicle.display.react
	T.eq(r.installed, true); T.eq(r.on, true); T.eq(r.calls, 12); T.eq(r.aom, 9); T.eq(r.vanilla.off, 1)
	T.eq(r.pending, false); T.eq(r.deferred, true); T.eq(r.source, "params")
	T.eq(r.at, now)
	T.eq(readout.readout().display.react.calls, 12)
	-- a read without display keeps the last report
	feat.gui.handleEvent({}, nil, nil, model.EV_READ, { entity = 1 })
	T.eq(readout.readout().display.react.calls, 12)
	-- reads only
	T.eq(#w.sent, sentBefore, "nothing sent")
	T.eq(w.state.sets, stateBefore, "the state not written")
	_G.app = nil
end)

T.test("AoM window: the economy tab has the line, no figures", function()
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
	T.truthy(s:find("1年ごとに、元の運行費の3%ずつ増えます（10年で1.3倍、20年で1.6倍）", 1, true), s)
	T.truthy(s:find("公害は10年で2倍、騒音は5年で1.25倍", 1, true), s)
	T.truthy(s:find("耐用年数を過ぎた車両の運行費 →", 1, true), "its rule row")
	-- its figures of this game went with D-20261225-04
	T.eq(s:find("1,234,567", 1, true), nil, s)
	T.eq(s:find("耐用年数を過ぎた車両:", 1, true), nil, s)
	-- the texts are in aom_window's strings (strings.json)
	T.truthy(tabs.rowsOf("vehicle_aging") and tabs.rowsOf("vehicle_aging").tab == "economy")
end)

T.test("vehicle window: the rail line of vehicle_lifespans alone with ageing off; with ageing on, not in the card (gauge U7)", function()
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
	T.eq(r1.aging.state, "young")
	-- the card's rows: the bar alone, the rail line of the same answer left
	-- out (D-20261216-01 addendum 2)
	local function widget(kind) return function(t) local o = { w = kind } for k, v in pairs(t or {}) do o[k] = v end return o end end
	local B = { type = { Orientation = { Vertical = "V", Horizontal = "H" } } }
	for _, k in ipairs({ "TextView", "BoxLayout", "Component", "ImageView", "ProgressBar" }) do B[k] = widget(k) end
	local cardRows = T.mock.useFn("hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@_testing").rows(B, {}, r1.aging)
	T.eq(#cardRows, 1, "the bar alone")
	T.eq(cardRows[1].meta.class, "aom-aging-gauge")
	T.eq(cardRows[1].layout.children[1].w, "ProgressBar")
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

T.test("bill ring U2: the month's ageing bill per carrier goes into the ring (negative, TRAM under ROAD)", function()
	local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
	local w = world()
	vehicle(w, 1, { { MODEL, -10 * YEAR } }, { cost = 12000 })
	vehicle(w, 2, { { MODEL, -5 * YEAR } }, { cost = 24000, carrier = "ROAD" })
	vehicle(w, 4, { { MODEL, -10 * YEAR } }, { cost = 6000, carrier = "TRAM" })
	tick(w)
	local col = ring.column(w.gameTime, ring.monthMs())
	local sum, byCarrier = 0, {}
	local names = {}
	for name, n in pairs(J.Carrier) do names[n] = name end
	for _, c in ipairs(sent(w, "journal")) do
		local k = ring.carrierKey(names[c.entry.category.carrier])
		byCarrier[k] = (byCarrier[k] or 0) + c.entry.amount
		sum = sum + c.entry.amount
	end
	local r = w.state.data.core.ring
	T.eq(ring.at(r, col, nil, "aging"), sum)
	T.eq(ring.at(r, col), sum, "nothing but the ageing")
	T.eq(ring.at(r, col, "RAIL", "aging"), byCarrier.RAIL)
	T.eq(ring.at(r, col, "ROAD", "aging"), byCarrier.ROAD, "ROAD's and TRAM's")
	T.eq(ring.at(r, col, "ROAD", "aging"), -300 - 150)
	T.eq(slice(w).last.bill, -sum)
	-- once a month
	tick(w)
	T.eq(ring.at(w.state.data.core.ring, col), sum)
	nextMonth(w)
	tick(w)
	local j = sent(w, "journal")
	local later = 0
	for i = 4, #j do later = later + j[i].entry.amount end
	T.eq(#j, 6)
	T.eq(ring.at(w.state.data.core.ring, col + 1), later, "next month in the next column")
	T.eq(ring.at(w.state.data.core.ring, col), sum, "this month's stays")
end)
