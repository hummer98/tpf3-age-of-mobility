-- Which vehicles of the heritage train are put on display, and the building
-- params that say so.
--
-- The leading vehicle alone when passengers ride in it, else with the first
-- coach of the train behind it (D-20261227-14). What decides is seats, not
-- how the train is driven: seats can be read of any mod's vehicle too.
local M = {}

-- Saved with the building: never to be renamed.
M.LEAD, M.CAR, M.CAR_TURNED = "hummer_aom_heritage_lead", "hummer_aom_heritage_car", "hummer_aom_heritage_car_turned"

local function indexOf(parts, lead, bought)
	for i, p in ipairs(parts) do
		if p.model == lead and p.bought == bought then return i end
	end
	for i, p in ipairs(parts) do
		if p.model == lead then return i end
	end
	return nil
end

-- parts: the train front to back, { model, bought, reversed }; lead, bought:
-- the vehicle that led it for ten years, wherever it is in the train now;
-- seats(model): true when passengers ride in it (M.seats).
-- Returns { lead, car (nil: the lead alone), turned }, nil without a lead.
-- The lead always faces outwards; turned: the car faces the other way.
function M.pick(parts, lead, bought, seats)
	if type(lead) ~= "string" or lead == "" then return nil end
	parts = type(parts) == "table" and parts or {}
	if seats(lead) == true then return { lead = lead, turned = false } end
	local at = indexOf(parts, lead, bought)
	local car
	for i, p in ipairs(parts) do
		if i ~= at and seats(p.model) == true then car = p break end
	end
	-- no coach: the vehicle next to it, the one behind before the one in front
	if not car and at then car = parts[at + 1] or parts[at - 1] end
	if not car then return { lead = lead, turned = false } end
	local ahead = at and parts[at].reversed == true or false
	return { lead = lead, car = car.model, turned = (car.reversed == true) ~= ahead }
end

function M.params(pick)
	return { [M.LEAD] = pick.lead, [M.CAR] = pick.car, [M.CAR_TURNED] = pick.car and pick.turned and 1 or nil }
end

-- the vehicles of a building's params, front first, as layout.train takes them
function M.vehicles(params)
	local out = {}
	local function add(model, turned)
		if type(model) == "string" and model ~= "" then out[#out + 1] = { model = model, turned = turned } end
	end
	pcall(function()
		add(params[M.LEAD], false)
		add(params[M.CAR], tonumber(params[M.CAR_TURNED]) == 1)
	end)
	return out
end

-- Whether passengers ride in a vehicle of this model; nil when it cannot be
-- read (its mod is gone). By the cargo type of each compartment, never by
-- the capacity alone: power cars without seats have one too, for no cargo at
-- all (hst_125_front 28, ice1_front 4).
function M.seats(model)
	local ok, found = pcall(function()
		local engine = require "hummer_age_of_mobility::/core/engine.lua"
		local models, cargos = api.res.modelRep, api.res.cargoTypeRep
		local id = models.find(model)
		if type(id) ~= "number" or id < 0 then return nil end
		local passengers = cargos.getPassengerCargoTypeId()
		for _, compartment in ipairs(engine.vec(models.get(id).metadata.transportVehicle.compartments)) do
			for _, config in ipairs(engine.vec(compartment.loadConfigs)) do
				local entry = config.cargoEntry
				local set = entry.cargoTypeSet
				-- (what the game makes of a set that names nothing is not asked)
				if entry.capacity > 0 and #set.cargoClassesIncluded + #set.cargoTypesIncluded > 0 then
					local rides = false
					cargos.forEachCargoType(set, function(cargo) if cargo == passengers then rides = true end end)
					if rides then return true end
				end
			end
		end
		return false
	end)
	if ok then return found end
	return nil
end

return M
