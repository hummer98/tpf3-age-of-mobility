-- The monthly arithmetic of transit_subsidy on two ledger snapshots (no
-- engine calls, so the tests run it as it runs in game).
--
-- A snapshot (made by the GUI, transit_subsidy.lua) is price_index's
-- (price_index/bill.lua has its shape) cut down to the vehicle rows, plus
-- the fleet's weights per carrier:
--   { month = 22811, year = 1900, read = true,
--     ytd = { ["ROAD.vehicle"] = { y1900 = -1200, y1899 = -9000 }, ["ROAD.vmaint"] = ... },
--     years = { y1900 = true }, alias = { TRAM = "ROAD" },
--     weights = { ROAD = { all = 5000, pass = 3000, n = 4, np = 2 } } }
-- What a carrier spent between two snapshots is the change of its vehicle
-- running cost and vehicle maintenance rows (bill.delta: the year-to-date
-- values over the years from the older snapshot's year on). Those rows
-- hold vanilla's amounts (the running costs and the maintenance worked out
-- from them with the price index in them: price_index writes it into the
-- models, D-20261124-05) and every booking of the mod in them:
-- price_index's crew cost and vehicle_aging's ageing bill.
-- That is the cost the decision subsidises (D-20261117-04:
-- vanilla's running and maintenance costs, the AoM fixed cost and the
-- ageing surcharge), read as the player paid it, so nothing is estimated
-- and nothing is counted twice. The subsidy itself is booked as a SUBSIDY
-- entry, a row neither this nor price_index reads (ledger.kindOf reads the
-- maintenance and revenue rows only).
--
-- The finance table has one row per carrier and no passenger / cargo split
-- (price_index.lua incomePart), and the engine has no cost per line (no
-- such call in api/engine/util.d.tl; the line window shows none). So the
-- passengers' part of a carrier's rows is its share of the fleet's weight:
-- per vehicle its yearly cost as the engine states it (getRunningCost, the
-- price index in it, plus price_index's crew cost x the wage index), counted
-- for passengers when the vehicle is on a line, by the passengers' share
-- of its capacity (vanilla's vehicle_util.isCurrentlyAbleToHoldPassengers
-- reads the same capacities). weights.all: every vehicle of the carrier,
-- weights.pass: the passengers' part.
-- An approximation: the weights leave out vehicle_aging's surcharge (old
-- trucks next to new buses make the passengers' share a little small,
-- the other way round a little large) and count a vehicle standing in a
-- depot like a running one. The total paid back stays what the rows
-- spent; only its split inside one carrier is approximate, which the
-- decision's "a small factor, provisional values" allows.
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"

local M = {}

-- the rows read: vanilla's vehicle running costs and vehicle maintenance
-- (price_index's kinds "vehicle" and "vmaint")
M.KINDS = { "vehicle", "vmaint" }
-- the carriers subsidised: buses, trams, trains, ships and planes
-- (D-20261117-04); OTHER is none of them
M.CARRIERS = { "ROAD", "RAIL", "TRAM", "WATER", "AIR" }

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the weights of a snapshot folded into the rows they are read from
-- (alias: TRAM's rows handed out as ROAD's, ledger.readTable): the merged
-- row's cost is split by the vehicles of both carriers
local function folded(weights, alias)
	local out = {}
	for c, w in pairs(type(weights) == "table" and weights or {}) do
		if type(w) == "table" then
			local row = bill.rowCarrier(alias, c)
			local o = out[row] or { all = 0, pass = 0, n = 0, np = 0 }
			o.all = o.all + (num(w.all) or 0)
			o.pass = o.pass + (num(w.pass) or 0)
			o.n = o.n + (num(w.n) or 0)
			o.np = o.np + (num(w.np) or 0)
			out[row] = o
		end
	end
	return out
end

-- The passengers' share of row carrier c: the mean of the two snapshots'
-- weights (a fleet bought or sold within the month counts half), the newer
-- one's alone when the older has none. 0..1.
function M.share(prevW, nowW, c)
	local a, b = prevW[c], nowW[c]
	local all, pass = 0, 0
	for _, w in ipairs({ a, b }) do
		if w then all, pass = all + w.all, pass + w.pass end
	end
	if all <= 0 then return 0 end
	local s = pass / all
	if s < 0 then return 0 end
	if s > 1 then return 1 end
	return s
end

-- The subsidy for the time between prev and now at rate (0..1, the
-- setting's factor in it). Returns nil when there is nothing to work on
-- (no prev, the same month or time going back), else
--   { months, read = both tables read, lostYear (the older year's column
--     missing: its rest is not in spent),
--     carriers = { { carrier, spent, share, cost, amount } ... } (spent:
--     the rows' cost, positive; cost: the passengers' part; amount: the
--     subsidy, positive, rounded),
--     spent, cost, amount (totals), vehicles, passVehicles }
function M.compute(prev, now, rate)
	if type(prev) ~= "table" or type(now) ~= "table" then return nil end
	local pm, nm = num(prev.month), num(now.month)
	if not pm or not nm or nm <= pm then return nil end
	rate = num(rate) or 0
	if rate < 0 then rate = 0 end
	local out = { months = nm - pm, read = (prev.read and now.read) == true, carriers = {}, spent = 0, cost = 0, amount = 0,
		vehicles = 0, passVehicles = 0 }
	local alias = type(now.alias) == "table" and now.alias or {}
	local nowW = folded(now.weights, alias)
	local prevW = folded(prev.weights, alias)
	for _, w in pairs(nowW) do out.vehicles, out.passVehicles = out.vehicles + w.n, out.passVehicles + w.np end
	if not out.read then return out end
	-- a carrier read as another's before and as its own now has no base of
	-- its own (bill.compute: its year to date would show as one month)
	local noBase = {}
	if type(prev.alias) == "table" then
		for c in pairs(prev.alias) do
			if not alias[c] then noBase[c] = true end
		end
	end
	local py = num(prev.year)
	if py and num(now.year) and num(now.year) > py and type(now.years) == "table" and not now.years[bill.yearKey(py)] then
		out.lostYear = py
	end
	local pYtd = type(prev.ytd) == "table" and prev.ytd or {}
	local nYtd = type(now.ytd) == "table" and now.ytd or {}
	for _, c in ipairs(M.CARRIERS) do
		if not alias[c] and not noBase[c] then
			local spent = 0
			for _, kind in ipairs(M.KINDS) do
				local k = bill.key(c, kind)
				local d = bill.delta(pYtd[k], nYtd[k], py)
				-- a refund (a vehicle sold, as price_index takes it) is no cost
				if d < 0 then spent = spent - d end
			end
			if spent > 0 then
				local share = M.share(prevW, nowW, c)
				local cost = spent * share
				local amount = bill.round(cost * rate)
				out.carriers[#out.carriers + 1] = { carrier = c, spent = spent, share = share, cost = cost, amount = amount }
				out.spent, out.cost, out.amount = out.spent + spent, out.cost + cost, out.amount + amount
			end
		end
	end
	return out
end

-- The snapshot cut down to what the subsidy needs: the vehicle rows only
-- (the state stays small; price_index keeps its own copy of the rest)
function M.vehicleRows(ytd)
	local out = {}
	for k, v in pairs(type(ytd) == "table" and ytd or {}) do
		local kind = type(k) == "string" and k:match("%.([^.]+)$") or nil
		if kind == "vehicle" or kind == "vmaint" then out[k] = v end
	end
	return out
end

return M
