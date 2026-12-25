-- The fleet's weights per carrier for transit_subsidy (model.lua has the
-- shape and why), read in the GUI with the ledger snapshot, as price_index
-- counts its vehicles there (ledger.vehicles). Main thread only.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"

local M = {}

local function field(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

local function carrierName(v)
	local E = field(field(api.type, "enum"), "Carrier")
	if E == nil or v == nil then return nil end
	for _, name in ipairs(bill.CARRIERS) do
		if field(E, name) == v then return name end
	end
	return nil
end

local function runningCost(v)
	local ok, rc = pcall(function() return api.engine.util.vehicle.getRunningCost(v) end)
	rc = ok and tonumber(rc) or nil
	if not rc or rc ~= rc or rc == math.huge or rc == -math.huge then return nil end
	return math.abs(rc)
end

-- The passengers' share of a vehicle's capacity (0..1), nil when it cannot
-- be read. config.capacities[passenger cargo type + 1] is what vanilla's
-- vehicle_util.isCurrentlyAbleToHoldPassengers reads (express_fare too); a
-- consist of coaches and wagons is shared by its capacities.
function M.passengerShare(tv, passengerId)
	if passengerId == nil then return nil end
	local caps = engine.vec(field(field(tv, "config"), "capacities"))
	local total, pass = 0, 0
	for i = 1, engine.maxn(caps) do
		local c = tonumber(caps[i]) or 0
		if c > 0 then
			total = total + c
			if i == passengerId + 1 then pass = c end
		end
	end
	if total <= 0 then return 0 end
	return pass / total
end

-- on a line: the TRANSPORT_VEHICLE's line is an entity (-1 or nil: none)
local function onLine(tv)
	local l = tonumber(field(tv, "line"))
	return l ~= nil and l >= 0
end

-- { [carrier] = { all, pass, n, np } } and the count of vehicles whose
-- running cost could not be read. crewYear: { [carrier] = one vehicle's
-- crew cost a year in today's money } as price_index bills it (its fixed
-- cost x the wage index x the carrier's crew factor: buses and trucks
-- half, D-20261216-09; empty while price_index is off), each vehicle
-- weighed with its own carrier's; a number: the same for every carrier.
-- The running cost is getRunningCost as it is: it
-- holds the price index already, price_index writing it into the models'
-- runningCosts (D-20261124-05); x the index again would weigh it twice
-- against the crew.
function M.weights(crewYear)
	local crewOf
	if type(crewYear) == "table" then
		crewOf = function(c) return tonumber(crewYear[c]) or 0 end
	else
		local same = tonumber(crewYear) or 0
		crewOf = function() return same end
	end
	local out, rcFail = {}, 0
	local okP, pid = pcall(function() return api.res.cargoTypeRep.getPassengerCargoTypeId() end)
	pid = okP and tonumber(pid) or nil
	local ok, list = pcall(engine.entitiesWith, api.type.ComponentType.TRANSPORT_VEHICLE)
	if not ok then return out, 0 end
	for _, v in ipairs(list) do
		local tv = engine.getComp(v, api.type.ComponentType.TRANSPORT_VEHICLE)
		local c = tv and carrierName(field(tv, "carrier")) or nil
		if c then
			local rc = runningCost(v)
			if not rc then rcFail = rcFail + 1 end
			local w = (rc or 0) + crewOf(c)
			local share = onLine(tv) and M.passengerShare(tv, pid) or 0
			local o = out[c] or { all = 0, pass = 0, n = 0, np = 0 }
			o.all, o.n = o.all + w, o.n + 1
			if share and share > 0 then o.pass, o.np = o.pass + w * share, o.np + 1 end
			out[c] = o
		end
	end
	return out, rcFail
end

return M
