-- Modest station emissions (decision D-20261115-16): a station's own
-- pollution and noise come from its modules' metadata.emissionConfig. The
-- station scripts add them up (scripts/construction/modulesutil.lua
-- getModulesEmissions) into the station subconstruction's
-- metadata.emissions (base / crowded = x2), and emissions.script.tl lerps
-- between the two by usage. The sum is baked into the station when it is
-- built (retest 2026-11-15), so scaling the module values at load changes
-- every station built or rebuilt (a module added or removed) from then on;
-- stations already in a save keep their numbers until then.
--
-- Which modules: every module with a metadata.emissionConfig except the
-- warehouses'. Station construction scripts read emissionConfig (rail,
-- street / bus / tram terminals, harbours, airfields, airports, heliports;
-- passenger and cargo alike), so the field itself tells a station part,
-- mods' stations included, without a list of paths. Vanilla warehouses
-- (warehouses.zip, wh_*.module, type "warehouse_*") use it too, through
-- warehouse.script, but a warehouse is not a station: left alone (review
-- 2026-11-16). Track modules inside a station (metadata.track, made by
-- base mod.script.tl: the track's emissions x 0.4) are scaled as well:
-- getModulesEmissions adds them into the station's own value, and left
-- out they kept a rail station at about half of vanilla, not a quarter.
-- They are used by stations only; the track laid outside keeps its own.
-- Cargo stations are in: the reason for "modest" is that the vehicles
-- carry the emissions (their drive and era, vehicle_emissions), which is
-- as true of a goods yard as of a halt.
-- Stations whose numbers are written in their script, not in modules (the
-- helipad, the heliport's own base value), are not reached.
local M = {}

-- the vanilla values, kept on the module the first time it is scaled, so a
-- second run over the same table (another load) scales from them again
-- instead of shrinking twice
M.MARKER = "hummer_aom_station_emissions"

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- true for a warehouse module (vanilla: type "warehouse_small" / "_large",
-- files under warehouses/)
function M.isWarehouse(fileName, data)
	if type(data) == "table" and type(data.type) == "string" and data.type:find("^warehouse") then return true end
	return type(fileName) == "string" and fileName:find("warehouses/", 1, true) ~= nil
end

-- true for a station module this feature scales
function M.isTarget(fileName, data)
	if type(data) ~= "table" or type(data.metadata) ~= "table" then return false end
	if M.isWarehouse(fileName, data) then return false end
	return type(data.metadata.emissionConfig) == "table"
end

-- Scales the module's emissionConfig in place: pollution x factors.pollution,
-- noise x factors.noise, from the vanilla values. A field that is not a
-- number is left as it is. The emissionConfig table is replaced by a copy
-- (the module file may share it). Returns the original { noise, pollution }
-- and the new emissionConfig, or nil when the module is not a target.
function M.patch(fileName, data, factors)
	if not M.isTarget(fileName, data) or type(factors) ~= "table" then return nil end
	local md = data.metadata
	local ec = md.emissionConfig
	local original = type(md[M.MARKER]) == "table" and md[M.MARKER] or { noise = ec.noise, pollution = ec.pollution }
	md[M.MARKER] = original
	local out = {}
	for k, v in pairs(ec) do out[k] = v end
	local fp, fn = num(factors.pollution) or 1, num(factors.noise) or 1
	if num(original.pollution) then out.pollution = original.pollution * fp end
	if num(original.noise) then out.noise = original.noise * fn end
	md.emissionConfig = out
	return original, out
end

return M
