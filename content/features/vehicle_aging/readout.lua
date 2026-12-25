-- The read-only readout of vehicle_aging for the remote probe's eval
-- (D-20261130-15; how to call it: docs/vehicle_aging_ingame.md): nothing is
-- written and no event is sent, so it also works in a player's game.
-- Firing the vehicle window's read event (model.EV_READ) needs api.gui,
-- which the read-only eval does not have; this reads the month's figures
-- from the game script's saved state and the vehicle itself, and the
-- window's bar by calling the read's handler directly (no api.gui).
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local partsReader = require "hummer_age_of_mobility::/features/vehicle_aging/parts.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local ageDisplay = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"

local M = {}

-- AoM's game script as the engine names it (price_index/catalogue_price.lua)
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"
-- vehicles listed by readout() without an entity, at most
M.LIST = 20

local function field(o, k)
	if o == nil then return nil end
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

-- the vehicle_aging slice of AoM's game script state, or nil and why
local function slice()
	local ok, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.AOM_GS)
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		local t = c.state
		if type(t) ~= "table" then
			local n = c.state_native
			t = n ~= nil and n:asTable() or nil
		end
		return t
	end)
	if not ok then return nil, "not read: " .. tostring(st) end
	local s = type(st) == "table" and type(st.f) == "table" and st.f.vehicle_aging or nil
	if type(s) ~= "table" then return nil, "not read: no vehicle_aging slice" end
	return s
end

local function num(v)
	v = tonumber(v)
	if v ~= v then return nil end
	return v
end

-- this state's reader of the parts (the same reads as the feature's)
local reader = nil

-- The react state's report of the wrap (age_display.lua), as the vehicle
-- window's read last brought it to the GUI script (age_display.remember):
-- nil before the window was opened once in this load, and with the
-- feature off (its GUI side does not run then; the log line says "off").
local function reactReport()
	local ok, r = pcall(ageDisplay.lastReport)
	return ok and type(r) == "table" and r or nil
end

-- The age in vanilla's windows for one vehicle (D-20261216-12): vanilla's
-- part (its own rule, model.vanillaPart: what it shows unwrapped) and
-- AoM's (model.displayPart: what the wrap answers; nil when it falls back),
-- used / why, the texts as the windows write them (formatAge(purchase,
-- now); nil without formatAge) and the time remaining of the part used
-- while within its lifespan (the line window's tooltip).
local function display(tv)
	reader = reader or partsReader.new()
	local out = model.displayReadout(reader.partsOf(tv))
	local now = engine.gameTime()
	local fmt = api and api.engine and api.engine.util and api.engine.util.formatAge or nil
	local function age(a, b)
		if not fmt or not a or not b then return nil end
		local ok, s = pcall(fmt, a, b)
		return ok and s or nil
	end
	out.text = { vanilla = out.vanilla and age(out.vanilla.purchase, now) or nil,
		aom = out.aom and age(out.aom.purchase, now) or nil }
	local used = out.aom or out.vanilla
	if used and now and used.lifespan and now < used.purchase + used.lifespan then
		out.remaining = age(now, used.purchase + used.lifespan)
	end
	out.react = reactReport()
	return out
end

-- One vehicle: the month's record (y, yRaw, the entry sent { n, p }, the
-- bill), the three scales at that y from model.rates, the vehicle's
-- scales now (modifiers, which vanilla writes from all entries: other
-- entries such as a landmark's are added in), getRunningCost now and the
-- month's surcharge it gives at that y; bar: the vehicle window's bar
-- (model.barReadout: age, lifespan, ratio, full, vehicle, label, tooltip; nil for
-- a vehicle that never ages or cannot be read).
local function vehicle(s, e)
	local out = { entity = e }
	local rec = type(s) == "table" and type(s.veh) == "table" and s.veh[tostring(e)] or nil
	if type(rec) == "number" then rec = { n = rec, p = rec } end
	if type(rec) == "table" then
		out.y, out.yRaw, out.billed = num(rec.y), num(rec.yr), num(rec.c)
		if num(rec.n) or num(rec.p) then out.entry = { n = num(rec.n), p = num(rec.p) } end
	end
	local r = model.rates()
	local y = out.y or 0
	out.cost, out.pollution, out.noise = model.costScale(y, r), model.pollutionScale(y, r), model.noiseScale(y, r)
	local okC, tv = pcall(function() return api.engine.getComponent(e, api.type.ComponentType.TRANSPORT_VEHICLE) end)
	local m = okC and field(tv, "modifiers") or nil
	if m ~= nil then
		out.now = { pollutionScale = num(field(m, "pollutionScale")), noiseScale = num(field(m, "noiseScale")) }
	end
	local okR, rc = pcall(function() return api.engine.util.vehicle.getRunningCost(e) end)
	rc = okR and num(rc) or nil
	if rc then
		out.runningCost = math.abs(rc)
		out.charge = model.monthlyCharge(rc, out.cost)
	end
	-- the vehicle window's read (F.gui.handleEvent -> model.vehicleView):
	-- the bar read here is built by the same function as the bar shown; it
	-- reads only and sends nothing. Required here, in pcall, so a failure
	-- costs the bar alone, not the figures above
	local okV, res = pcall(function()
		local feature = require "hummer_age_of_mobility::/features/vehicle_aging.lua"
		return feature.gui.handleEvent({}, nil, nil, model.EV_READ, { entity = e })
	end)
	local card = okV and type(res) == "table" and res.aging or nil
	out.bar = type(card) == "table" and model.barReadout(card.bar) or nil
	local okD, d = pcall(display, okC and tv or nil)
	out.display = okD and d or nil
	return out
end

-- readout(entity): that vehicle (vehicle() above). readout(): the month
-- (month, last, month_summary.v) and the first M.LIST vehicles with a
-- record, by id. state: why the saved state could not be read (the
-- vehicle's own figures still come).
function M.readout(entity)
	local s, why = slice()
	local out = { rates = model.rates(), state = why, display = { react = reactReport() } }
	if entity ~= nil then
		out.vehicle = vehicle(s, tonumber(entity) or entity)
		return out
	end
	if s then
		out.month = num(s.month)
		out.last = type(s.last) == "table" and s.last or nil
		out.summary = type(s.month_summary) == "table" and s.month_summary.v or nil
		local keys = {}
		for k in pairs(type(s.veh) == "table" and s.veh or {}) do keys[#keys + 1] = tonumber(k) end
		table.sort(keys)
		out.records = #keys
		out.vehicles = {}
		for i = 1, math.min(#keys, M.LIST) do out.vehicles[i] = vehicle(s, keys[i]) end
	end
	return out
end

return M
