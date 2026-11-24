-- Ship rework, part (1): capacities, top speed, loadSpeed and
-- availability (yearFrom, yearTo) from table.lua (D-20261123-20, its specification section 1).
-- Pure Lua on plain tables: no api.
--
-- Interface (apply.lua calls it for every water vehicle, before cargo.lua):
--   M.apply(fileName, data, row, ctx) -> changes
--     fileName  the model's file name as loadModel gets it
--     data      the model's data table (data.metadata.transportVehicle,
--               .waterVehicle, .availability ...); patched in place
--     row       table.lua's row of the ship (table.rowOf(fileName)), nil for
--               a ship not in the table: then nothing changes
--     ctx       the feature's ctx (unused: apply.lua logs the changes)
--     changes   a list of short texts of what changed, for apply.lua's log
--               line; nil when nothing changed. Capacity, km/h and
--               loadSpeed are in that line already (before -> after), so
--               only the rest is listed here, and where vanilla's values
--               differ from the table's "was" (a game update would show so)
-- What it writes:
--   capacity   every cargo load config (one that carries more than
--              passengers, mixed ones included) gets the table's shown
--              capacity: the total is split over the compartments that have
--              a cargo load config, in whole shown units (the first ones get
--              the remainder), and each compartment's share is written x
--              table.CAPACITY_UNIT, so the game's quarter rounded up per
--              compartment, summed, is the table's value exactly. Load
--              configs of passengers alone (class or type) keep theirs (seats stay)
--   topSpeed   waterVehicle.topSpeed = km/h / 3.6 (the .mdl has m/s)
--   loadSpeed  transportVehicle.loadSpeed
--   (never weightMaxPayload: it stays vanilla's, see M.apply)
--   yearFrom   availability.yearFrom (stage 2)
--   yearTo     availability.yearTo
-- Never the price or the running costs: apply.lua prices the ship again
-- after. What the ship may carry is cargo.lua's, which runs after this.
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"

local M = {}

local function list(t) return type(t) == "table" and t or {} end

-- true for a load config that carries something other than passengers
-- alone (a class besides PASSENGERS, or a cargo type besides the passenger
-- one; cargo.passengersAlone says which are passengers)
function M.isCargo(lc)
	local e = type(lc) == "table" and lc.cargoEntry or nil
	local set = type(e) == "table" and e.cargoTypeSet or nil
	if type(set) ~= "table" then return false end
	if #list(set.cargoClassesIncluded) == 0 and #list(set.cargoTypesIncluded) == 0 then return false end
	return not cargo.passengersAlone(set)
end

-- per compartment, its cargo load configs (compartments without one left
-- out), in the compartments' order
local function cargoCompartments(tv)
	local out = {}
	for _, comp in ipairs(list(tv.compartments)) do
		local lcs = {}
		for _, lc in ipairs(list(type(comp) == "table" and comp.loadConfigs)) do
			if M.isCargo(lc) then lcs[#lcs + 1] = lc end
		end
		if #lcs > 0 then out[#out + 1] = lcs end
	end
	return out
end

-- the shown capacity of the cargo load configs: per compartment the
-- largest one's quarter rounded up, summed (passenger configs left out,
-- unlike cost.shownCapacity: the table's capacity is a cargo one; cost.lua's
-- size factor reads it too)
function M.shownCargoCapacity(transportVehicle)
	local tv = type(transportVehicle) == "table" and transportVehicle or {}
	local total = 0
	for _, lcs in ipairs(cargoCompartments(tv)) do
		local best = 0
		for _, lc in ipairs(lcs) do
			best = math.max(best, math.ceil((tonumber(lc.cargoEntry.capacity) or 0) / tbl.CAPACITY_UNIT))
		end
		total = total + best
	end
	return total
end

-- shown capacity per compartment: total split in whole units, the first
-- (total mod n) compartments one more
function M.split(total, n)
	local out = {}
	if n <= 0 then return out end
	local each, rest = math.floor(total / n), total % n
	for i = 1, n do out[i] = each + (i <= rest and 1 or 0) end
	return out
end

local function round(x) return math.floor(x + 0.5) end

local function kmh(ms) return ms and round(ms * 3.6) or nil end

function M.apply(_fileName, data, row, _ctx)
	if type(row) ~= "table" then return nil end
	local md = type(data) == "table" and data.metadata or nil
	if type(md) ~= "table" then return nil end
	local tv = type(md.transportVehicle) == "table" and md.transportVehicle or nil
	local wv = type(md.waterVehicle) == "table" and md.waterVehicle or nil
	local av = type(md.availability) == "table" and md.availability or nil
	local was = type(row.was) == "table" and row.was or {}
	local changes = {}
	local function note(s) changes[#changes + 1] = s end
	-- have already the new value: a second pass on the same data, not a
	-- game update; said only otherwise
	local function differs(name, have, want, new)
		if want ~= nil and have ~= want and have ~= new then note(name .. " was " .. tostring(have) .. ", table expected " .. tostring(want)) end
	end

	if tv then
		local oldShown = M.shownCargoCapacity(tv)
		differs("capacity", oldShown, was.capacity, row.capacity)
		differs("loadSpeed", tv.loadSpeed, was.loadSpeed, row.loadSpeed)
		if row.capacity then
			local comps = cargoCompartments(tv)
			if #comps == 0 then
				note("no cargo load config for capacity " .. row.capacity)
			else
				for i, share in ipairs(M.split(row.capacity, #comps)) do
					for _, lc in ipairs(comps[i]) do lc.cargoEntry.capacity = share * tbl.CAPACITY_UNIT end
				end
				-- weightMaxPayload stays vanilla's (aom-design, 2026-11-23, the
				-- specification's section 7): weight has no part in the design,
				-- aom-probe's measured ships (B16, B17) kept vanilla's, and a
				-- heavier payload could only slow a small ship down
			end
		end
		if row.loadSpeed then tv.loadSpeed = row.loadSpeed end
	end

	if wv then
		differs("km/h", kmh(tonumber(wv.topSpeed)), was.topSpeed, row.topSpeed)
		if row.topSpeed then wv.topSpeed = row.topSpeed / 3.6 end
	end

	if av then
		differs("yearFrom", av.yearFrom, was.yearFrom, row.yearFrom)
		if row.yearFrom and av.yearFrom ~= row.yearFrom then
			note("yearFrom " .. tostring(av.yearFrom) .. " -> " .. row.yearFrom)
			av.yearFrom = row.yearFrom
		end
		differs("yearTo", av.yearTo, was.yearTo, row.yearTo)
		if row.yearTo and av.yearTo ~= row.yearTo then
			note("yearTo " .. tostring(av.yearTo) .. " -> " .. row.yearTo)
			av.yearTo = row.yearTo
		end
	end

	return #changes > 0 and changes or nil
end

return M
