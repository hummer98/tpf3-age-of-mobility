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
-- was asked for, 2026-11-16). RAIL covers locomotives, multiple units,
-- coaches and wagons alike; AIR planes and helicopters. RAIL is a setting.
-- TRAM is left out on purpose: trams keep vanilla's lifespans (decision
-- 2026-11-16: trams and light rail are strong enough already).
M.YEARS = { ROAD = 15, RAIL = 35, WATER = 30, AIR = 25 }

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

-- the carrier of a vehicle model ("RAIL", ...), nil for anything else
function M.carrierOf(data)
	local tv = field(field(data, "metadata"), "transportVehicle")
	local c = field(tv, "carrier")
	if type(c) ~= "string" or M.YEARS[c] == nil then return nil end
	return c
end

-- The new lifespan (s) of a model, nil when it is left as it is: not a
-- transport vehicle of a known carrier, no lifespan of its own (it never
-- ages in vanilla, it is not given one), or one already at least as long
-- (never shortened). years: { [carrier] = years } (M.YEARS with the
-- settings applied). fileName (optional): a model of M.MODEL_YEARS gets at
-- least its own years.
function M.target(data, years, fileName)
	local c = M.carrierOf(data)
	if not c then return nil end
	local maint = field(field(data, "metadata"), "maintenance")
	local old = tonumber(field(maint, "lifespan"))
	if not old or old <= 0 then return nil end
	local y = tonumber(years and years[c])
	if not y or y <= 0 then return nil end
	local own = type(fileName) == "string" and M.MODEL_YEARS[fileName] or nil
	if own and own > y then y = own end
	local new = math.floor(y * M.YEAR_SECONDS + 0.5)
	if new <= old then return nil end
	return new, old, c
end

-- the years table with the settings (railYears) applied
function M.years(railYears)
	local out = {}
	for k, v in pairs(M.YEARS) do out[k] = v end
	if tonumber(railYears) then out.RAIL = tonumber(railYears) end
	return out
end

return M
