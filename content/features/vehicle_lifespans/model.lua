-- The arithmetic of vehicle_lifespans, without engine calls.
--
-- Units: a model's metadata.maintenance.lifespan is game seconds at the
-- default calendar speed (vanilla compares lifespan * 1000 with game ms,
-- gui/line_vehicle_mgmt/vehicle_util.tl). A default year is 365.25 days x
-- 4 s = 1461 s: every vanilla value is a round number of such years
-- (36525 = 25, 29220 = 20, 21915 = 15, 25568 = 17.5; 306 vanilla vehicle
-- models read 2026-11-16), and vehicle_calendar_balance notes a default
-- day of 4000 game ms. vehicle_aging's first months log the lifespans in
-- years from getDefaultYearDuration, which checks this in game.
local M = {}

M.YEAR_SECONDS = 1461

-- years by carrier (provisional, a realistic guide; longer-lived rail
-- was asked for, 2026-11-16). RAIL covers locomotives and powered cars
-- of multiple units; AIR planes and helicopters. RAIL is a setting.
-- TRAM is left out on purpose: powered trams keep vanilla's lifespans
-- (decision 2026-11-16: trams and light rail are strong enough already).
-- Unpowered models (coaches, wagons, trailer cars) of RAIL and TRAM get
-- the RAIL years too (M.UNPOWERED_AS_RAIL).
M.YEARS = { ROAD = 15, RAIL = 35, WATER = 30, AIR = 25 }

-- Carriers whose unpowered models (coaches, wagons, trailer cars of
-- multiple units and trams) get the RAIL years, the rail setting, as the
-- locomotives do (D-20261206-15): rail wagons and coaches had them
-- already as RAIL models; a tram's unpowered cars and wagons go from
-- vanilla's lifespan to the rail years as well. Not longer: a first try
-- gave them 200 years, and an e2e found models of 48 years and more
-- keeping their full price when sold (no depreciation). Other carriers'
-- unpowered models (a mod's road trailer) keep their carrier's rule.
M.UNPOWERED_AS_RAIL = { RAIL = true, TRAM = true }

-- carriers a model is read for: M.YEARS's and TRAM (whose powered models
-- keep vanilla's lifespans; its unpowered ones get the RAIL years)
local CARRIERS = { ROAD = true, RAIL = true, WATER = true, AIR = true, TRAM = true }

-- Per-model minimum years, by vanilla file name: the rail setting still
-- applies when it is longer (max of the two). Only rail models of base.
-- PRR GG1 (D-20261119-13): the class's real service ran 49 years, from the
-- prototype's delivery in 1934 to its retirement in 1983, which the North
-- American 1930s era text ends with; a quiet nod to it, so no description
-- or tooltip mentions it.
M.MODEL_YEARS = {
	["::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl"] = 49,
}

local function field(t, k)
	if type(t) ~= "table" then return nil end
	return t[k]
end

-- vanilla's own models are "::/..."; another mod's are "<mod id>::/..."
function M.isVanilla(fileName)
	return type(fileName) == "string" and fileName:sub(1, 3) == "::/"
end

-- base's placeholder models stand in for missing ones (base leaves them
-- out of its vehicle stats too): never touched. Also vehicle_aging's test
-- (a name from modelRep.getName, whose spelling is not checked in game:
-- without the "::/", or a longer path ending in placeholders/missing_*).
function M.isPlaceholder(fileName)
	if type(fileName) ~= "string" then return false end
	return fileName:find("::/placeholders/", 1, true) ~= nil or fileName:sub(1, 13) == "placeholders/"
		or fileName:find("/placeholders/missing_", 1, true) ~= nil
end

-- the carrier of a vehicle model ("RAIL", "TRAM", ...), nil for anything else
function M.carrierOf(data)
	local tv = field(field(data, "metadata"), "transportVehicle")
	local c = field(tv, "carrier")
	if type(c) ~= "string" or not CARRIERS[c] then return nil end
	return c
end

local function get(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	if ok then return v end
	return nil
end

-- Whether a model's metadata (a table at load, the engine's object from
-- modelRep in game) has power: true for an engine with power in
-- landVehicle.engines (or the older single landVehicle.engine) and for
-- ships and planes (waterVehicle, airVehicle: they drive themselves),
-- false for none (a vanilla wagon or trailer car has engines = { }), nil
-- when not readable (no landVehicle, or a list whose length cannot be
-- taken). The second value is true when false only because there is no
-- engine list at all: vehicle_aging takes that as unpowered, this feature
-- leaves such a model alone. Shared with vehicle_aging (D-20261128-10).
function M.poweredOf(md)
	local ok, p, noList = pcall(function()
		if get(md, "waterVehicle") ~= nil or get(md, "airVehicle") ~= nil then return true end
		local lv = get(md, "landVehicle")
		if lv == nil then return nil end
		local engines = get(lv, "engines")
		if engines == nil then
			local one = get(lv, "engine")
			if one == nil then return false, true end
			engines = { one }
		end
		for i = 1, #engines do
			if (tonumber(get(engines[i], "power")) or 0) > 0 then return true end
		end
		return false
	end)
	if not ok then return nil end
	return p, noList == true
end

-- The new lifespan (s) of a model, nil when it is left as it is: not a
-- transport vehicle of a known carrier, no lifespan of its own (it never
-- ages in vanilla, it is not given one), or one already at least as long
-- (never shortened). years: { [carrier] = years } (M.YEARS with the
-- settings applied). fileName (optional): a model of M.MODEL_YEARS gets at
-- least its own years. A land model of RAIL or TRAM whose engines are
-- read and have no power gets the RAIL years (M.UNPOWERED_AS_RAIL); the
-- others keep the carrier's rule (none for a powered TRAM). Third value:
-- the log's label, the carrier, with " unpowered" for the unpowered rule.
function M.target(data, years, fileName)
	local c = M.carrierOf(data)
	if not c then return nil end
	local maint = field(field(data, "metadata"), "maintenance")
	local old = tonumber(field(maint, "lifespan"))
	if not old or old <= 0 then return nil end
	local label = c
	local y
	local powered, noList = M.poweredOf(field(data, "metadata"))
	if powered == false and not noList and M.UNPOWERED_AS_RAIL[c] then
		y = tonumber(years and years.RAIL)
		label = c .. " unpowered"
	else
		y = tonumber(years and years[c])
	end
	if not y or y <= 0 then return nil end
	local own = type(fileName) == "string" and M.MODEL_YEARS[fileName] or nil
	if own and own > y then y = own end
	local new = math.floor(y * M.YEAR_SECONDS + 0.5)
	if new <= old then return nil end
	return new, old, label
end

-- the years table with the settings (railYears) applied
function M.years(railYears)
	local out = {}
	for k, v in pairs(M.YEARS) do out[k] = v end
	if tonumber(railYears) then out.RAIL = tonumber(railYears) end
	return out
end

return M
