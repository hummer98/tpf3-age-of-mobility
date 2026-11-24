-- Ship rework: the running cost formula (D-20261123-20, its specification
-- section 2). Pure Lua on plain tables: no api.
--
--   runningCostScale = speed factor x size factor, from the values after the
--   rework (stats.lua and cargo.lua run first)
--   speed: max(1, v / 30), at most 3; a planing ship (table.PLANING)
--          1 + 0.5 x (v / 30 - 1), kept within the same 1 .. 3
--   size:  min(1, (capacity / 100) ^ (-1/3)), at least 0.5; capacity is the
--          cargo one (cargoCapacity: per compartment the largest cargo load
--          config, shown, summed; passenger seats never count, so a mixed
--          ship such as the sternwheeler is sized by its cargo side); a ship
--          that carries only passengers, or nothing, 1 (aom-design,
--          2026-11-23: seats are no economy of size for a freight rate)
-- base's addCostMetadata then multiplies its running costs by the scale
-- (apply.lua): a fast ship costs more to run, a big one less per unit of
-- capacity (D-20261123-08). Written in the model, a scale works even with
-- decimals (measured on copies of the ships, 2026-11-21).
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"

local M = {}

local C = tbl.COST

local function clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

-- kmh: top speed in km/h; planing: true for table.PLANING's ships
function M.speedFactor(kmh, planing)
	local r = math.max(0, tonumber(kmh) or 0) / C.SPEED_BASE
	if planing then return clamp(1 + C.PLANING_SLOPE * (r - 1), 1, C.SPEED_CAP) end
	return clamp(r, 1, C.SPEED_CAP)
end

-- capacity: shown capacity; passengersOnly: the ship carries only passengers
function M.sizeFactor(capacity, passengersOnly)
	if passengersOnly then return 1 end
	local c = tonumber(capacity) or 0
	-- no capacity: no economy of size to give
	if c <= 0 then return 1 end
	return math.max(C.SIZE_FLOOR, math.min(1, (c / C.SIZE_BASE) ^ C.SIZE_EXP))
end

-- the scale and its two factors
function M.scale(kmh, capacity, planing, passengersOnly)
	local s, z = M.speedFactor(kmh, planing), M.sizeFactor(capacity, passengersOnly)
	return s * z, s, z
end

------------------------------------------------------------------------
-- reading a model's data (plain tables, as a loadModel modifier gets them)
------------------------------------------------------------------------

local function list(t) return type(t) == "table" and t or {} end

-- a load config's cargo type set when it carries anything (base's own test
-- in addCostMetadata: classes or types included), else nil
local function cargoSet(lc)
	local e = type(lc) == "table" and lc.cargoEntry or nil
	local set = type(e) == "table" and e.cargoTypeSet or nil
	if type(set) ~= "table" then return nil end
	if #list(set.cargoClassesIncluded) > 0 or #list(set.cargoTypesIncluded) > 0 then return set end
	return nil
end

-- the shown capacity: per compartment the largest load config's, a quarter
-- of the file's rounded up, summed over the compartments (as base sums them
-- for the price)
function M.shownCapacity(transportVehicle)
	local tv = type(transportVehicle) == "table" and transportVehicle or {}
	local total = 0
	for _, comp in ipairs(list(tv.compartments)) do
		local best = 0
		for _, lc in ipairs(list(type(comp) == "table" and comp.loadConfigs)) do
			if cargoSet(lc) then
				best = math.max(best, math.ceil((tonumber(lc.cargoEntry.capacity) or 0) / tbl.CAPACITY_UNIT))
			end
		end
		total = total + best
	end
	return total
end

-- the cargo capacity for the size factor: stats.shownCargoCapacity, per
-- compartment the largest load config that carries more than passengers
-- alone (stats.isCargo, the test that decides which configs get the
-- table's capacity), shown, summed; 0 for a ship that carries only
-- passengers. One function for both, so the size factor sees exactly the
-- capacity stats.lua wrote
function M.cargoCapacity(transportVehicle)
	return stats.shownCargoCapacity(transportVehicle)
end

-- true when every load config that carries anything carries passengers
-- alone (cargo.passengersAlone: the class or the passenger cargo type);
-- false for a ship without any (nothing to call it by)
function M.passengersOnly(transportVehicle)
	local tv = type(transportVehicle) == "table" and transportVehicle or {}
	local any = false
	for _, comp in ipairs(list(tv.compartments)) do
		for _, lc in ipairs(list(type(comp) == "table" and comp.loadConfigs)) do
			local set = cargoSet(lc)
			if set then
				if not cargo.passengersAlone(set) then return false end
				any = true
			end
		end
	end
	return any
end

-- km/h of a water vehicle's top speed (m/s in the model), nil without one
function M.topSpeedKmh(metadata)
	local w = type(metadata) == "table" and metadata.waterVehicle or nil
	local v = type(w) == "table" and tonumber(w.topSpeed) or nil
	return v and v * 3.6 or nil
end

-- the scale of a model as its data stands: scale, speed factor, size
-- factor, and what they came from ({ kmh, capacity, planing, passengersOnly };
-- capacity is the cargo one)
function M.ofModel(fileName, data)
	local md = type(data) == "table" and data.metadata or nil
	local tv = type(md) == "table" and md.transportVehicle or nil
	local from = {
		kmh = M.topSpeedKmh(md) or 0,
		capacity = M.cargoCapacity(tv),
		planing = tbl.isPlaning(fileName),
		passengersOnly = M.passengersOnly(tv),
	}
	local s, sp, sz = M.scale(from.kmh, from.capacity, from.planing, from.passengersOnly)
	return s, sp, sz, from
end

return M
