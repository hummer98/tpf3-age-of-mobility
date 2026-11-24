-- Ship rework, part (3): what a ship may carry, from table.lua's cargo
-- field (D-20261123-20, its specification section 1: Schaffhausen
-- passengers only, Wilhelm and Dunara Castle cargo only, the three fishing
-- boats fish only; ship_role_speed_spec_20261124: the Votrans Towboat
-- Cargo bulk only).
--
-- Interface (apply.lua calls it for every water vehicle, after stats.lua and
-- before the running cost, so the size factor sees the load configs left):
--   M.apply(fileName, data, row, ctx) -> changes
--     fileName, data, ctx  as stats.lua's
--     row       table.lua's row, nil for a ship not in the table; act only
--               when row.cargo is set ("passengers_only", "cargo_only",
--               "fish_only", "goods_only", "bulk_only")
--     changes   a list of short texts for apply.lua's log line; nil or {}
--               when nothing changed
-- Load configs only (transportVehicle.compartments[i].loadConfigs): the
-- cargo type set of each load config that carries anything is narrowed, a
-- config left carrying nothing is dropped, and so is one that became the
-- same as another of its compartment (Wilhelm's PASSENGERS+UNIVERSAL turns
-- into the UNIVERSAL it already has: two equal choices in the vehicle
-- window would look like a fault). Never the capacities, the price, the
-- running costs or the transport modes.
-- All or nothing: the new load configs are worked out first and written
-- only when every compartment keeps at least one; otherwise the ship stays
-- as it was and a warning says why (a compartment with no load config at
-- all is not a state the game is known to accept).
local M = {}

M.PASSENGERS = "PASSENGERS"
-- the passenger cargo as a type (base's addTransportVehicleTransportModes
-- names it so)
M.PASSENGERS_TYPE = "::/cargos/passengers/passengers.cargo"
-- fish as a cargo type: base's cargos/fish/fish.cargo.lua, named the way
-- the game's other .mdl files name cargo types ("::/cargos/<n>/<n>.cargo")
M.FISH = "::/cargos/fish/fish.cargo"
-- goods as a class (stage 2's goods_only; the container yard's
-- cargoTransferSpeeds names the same class)
M.GOODS = "GOODS"
-- bulk as a class (bulk_only)
M.BULK = "BULK"
-- fish_only names a cargo type, not classes (fish is UNIVERSAL and GOODS,
-- like other cargo). Measured 2026-11-22 only on a copy of
-- british_columbia written in the .mdl (r12 B6: it loaded and unloaded
-- fish), not through this modifier, and not that it refuses other cargo.
-- If it does not work in game, set this to false: the three fishing boats
-- then stay vanilla's (the specification: drop this item alone).
M.FISH_ONLY = true

local function list(t) return type(t) == "table" and t or {} end

local function copy(t)
	local r = {}
	for i, v in ipairs(list(t)) do r[i] = v end
	return r
end

local function without(t, value)
	local r = {}
	for _, v in ipairs(list(t)) do if v ~= value then r[#r + 1] = v end end
	return r
end

local function only(t, value)
	local r = {}
	for _, v in ipairs(list(t)) do if v == value then r[#r + 1] = v end end
	return r
end

local function has(t, value)
	for _, v in ipairs(list(t)) do if v == value then return true end end
	return false
end

-- a load config's cargo type set when it carries anything (base's own test:
-- classes or types included), else nil
local function cargoSet(lc)
	local e = type(lc) == "table" and lc.cargoEntry or nil
	local set = type(e) == "table" and e.cargoTypeSet or nil
	if type(set) ~= "table" then return nil end
	if #list(set.cargoClassesIncluded) > 0 or #list(set.cargoTypesIncluded) > 0 then return set end
	return nil
end

local function carriesPassengers(set)
	return has(set.cargoClassesIncluded, M.PASSENGERS) or has(set.cargoTypesIncluded, M.PASSENGERS_TYPE)
end

-- true for a cargo type set that carries passengers and nothing else:
-- every included class PASSENGERS and every included type the passenger
-- cargo. Passengers come either way: as the class (vanilla's ships) or as
-- the type (many other mods' .mdl files, vehicle_emissions counts 152 such
-- models), and both are seats, not cargo (stats.lua's capacity, cost.lua's
-- size factor). False for a set that carries nothing.
function M.passengersAlone(set)
	if type(set) ~= "table" then return false end
	local classes, types = list(set.cargoClassesIncluded), list(set.cargoTypesIncluded)
	if #classes == 0 and #types == 0 then return false end
	for _, c in ipairs(classes) do if c ~= M.PASSENGERS then return false end end
	for _, t in ipairs(types) do if t ~= M.PASSENGERS_TYPE then return false end end
	return true
end

-- per kind: the new included classes and types of a set
local NARROW = {
	passengers_only = function(set)
		return only(set.cargoClassesIncluded, M.PASSENGERS), only(set.cargoTypesIncluded, M.PASSENGERS_TYPE)
	end,
	cargo_only = function(set)
		return without(set.cargoClassesIncluded, M.PASSENGERS), without(set.cargoTypesIncluded, M.PASSENGERS_TYPE)
	end,
	fish_only = function(_set)
		return {}, { M.FISH }
	end,
	-- the GOODS class alone, no cargo types: the Tora's LIQUID+FLATBED+GOODS
	-- config keeps GOODS, its BULK one carries nothing and is removed
	goods_only = function(set)
		return only(set.cargoClassesIncluded, M.GOODS), {}
	end,
	-- the BULK class alone, as goods_only: the Votrans' BULK config stays,
	-- its FLATBED+GOODS one carries nothing and is removed
	bulk_only = function(set)
		return only(set.cargoClassesIncluded, M.BULK), {}
	end,
}

local function sameList(a, b)
	a, b = list(a), list(b)
	if #a ~= #b then return false end
	local sa, sb = copy(a), copy(b)
	table.sort(sa, function(x, y) return tostring(x) < tostring(y) end)
	table.sort(sb, function(x, y) return tostring(x) < tostring(y) end)
	for i = 1, #sa do if sa[i] ~= sb[i] then return false end end
	return true
end

-- two load configs a player could not tell apart: same cargo, capacity,
-- load indicator, seats and hidden meshes
local function sameConfig(a, b)
	local ea, eb = a.cargoEntry, b.cargoEntry
	local sa, sb = ea.cargoTypeSet, eb.cargoTypeSet
	return ea.capacity == eb.capacity and ea.loadIndicator == eb.loadIndicator
		and sameList(ea.seats, eb.seats) and sameList(a.toHide, b.toHide)
		and sameList(sa.cargoClassesIncluded, sb.cargoClassesIncluded)
		and sameList(sa.cargoClassesExcluded, sb.cargoClassesExcluded)
		and sameList(sa.cargoTypesIncluded, sb.cargoTypesIncluded)
		and sameList(sa.cargoTypesExcluded, sb.cargoTypesExcluded)
end

-- the narrowed copy of a load config, or false when it carries nothing
-- after; a config that carries nothing to begin with, or keeps its set,
-- is returned as it is (and not counted as changed)
local function narrow(lc, fn)
	local set = cargoSet(lc)
	if not set then return lc, false end
	local classes, types = fn(set)
	if #classes == 0 and #types == 0 then return false, true end
	if sameList(classes, set.cargoClassesIncluded) and sameList(types, set.cargoTypesIncluded) then return lc, false end
	local newSet = {}
	for k, v in pairs(set) do newSet[k] = v end
	newSet.cargoClassesIncluded, newSet.cargoTypesIncluded = classes, types
	local entry = {}
	for k, v in pairs(lc.cargoEntry) do entry[k] = v end
	entry.cargoTypeSet = newSet
	-- seats are where passengers sit: a config that no longer takes them
	-- has none (and so matches the plain cargo config it duplicates)
	if carriesPassengers(set) and not carriesPassengers(newSet) then entry.seats = {} end
	local out = {}
	for k, v in pairs(lc) do out[k] = v end
	out.cargoEntry = entry
	return out, true
end

-- a compartment's load configs narrowed: the list to keep, and whether any
-- config was changed or dropped
local function narrowCompartment(lcs, fn)
	local items, changed = {}, false
	for _, lc in ipairs(lcs) do
		local out, touched = narrow(lc, fn)
		changed = changed or touched
		if out then items[#items + 1] = { lc = out, touched = touched } end
	end
	-- a narrowed config equal to one left as it was, or to an earlier
	-- narrowed one still kept, goes; the file's own configs all stay
	-- (Dunara Castle's narrowed config comes before the UNIVERSAL one)
	local kept = {}
	for i, it in ipairs(items) do
		local dup = false
		if it.touched and cargoSet(it.lc) then
			for j, other in ipairs(items) do
				if j ~= i and (not other.touched or (j < i and other.keep)) and cargoSet(other.lc)
						and sameConfig(other.lc, it.lc) then
					dup = true
					break
				end
			end
		end
		it.keep = not dup
		if it.keep then kept[#kept + 1] = it.lc end
	end
	return kept, changed
end

local function countConfigs(compartments)
	local n = 0
	for _, comp in ipairs(compartments) do n = n + #list(type(comp) == "table" and comp.loadConfigs) end
	return n
end

-- per ctx (one per install and Lua state): files already warned about, so
-- a model read again does not repeat the line (apply.lua does the same for
-- its own); weak
local warned = setmetatable({}, { __mode = "k" })

local function warn(ctx, fileName, text)
	if type(ctx) ~= "table" then return end
	local log = ctx.log
	if type(log) ~= "table" or type(log.warn) ~= "function" then return end
	local w = warned[ctx]
	if not w then
		w = {}
		warned[ctx] = w
	end
	local key = tostring(fileName)
	if w[key] then return end
	w[key] = true
	log.warn(key .. ": " .. text)
end

function M.apply(fileName, data, row, ctx)
	local kind = type(row) == "table" and row.cargo or nil
	if kind == nil then return nil end
	local fn = NARROW[kind]
	if not fn then
		warn(ctx, fileName, "unknown cargo " .. tostring(kind) .. " in table.lua, load configs left as they are")
		return nil
	end
	if kind == "fish_only" and not M.FISH_ONLY then return nil end
	local md = type(data) == "table" and data.metadata or nil
	local tv = type(md) == "table" and md.transportVehicle or nil
	local compartments = type(tv) == "table" and tv.compartments or nil
	if type(compartments) ~= "table" then return nil end
	-- 1: the new load configs of every compartment, nothing written yet
	local new, changed = {}, false
	for i, comp in ipairs(compartments) do
		-- a compartment whose loadConfigs is not a plain table is neither
		-- read nor written (new[i] stays nil)
		local lcs = type(comp) == "table" and type(comp.loadConfigs) == "table" and comp.loadConfigs or nil
		if lcs then
			local kept, touched = narrowCompartment(lcs, fn)
			changed = changed or touched
			if #lcs > 0 and #kept == 0 then
				warn(ctx, fileName, string.format("cargo %s would leave compartment %d with no load config, load configs left as they are",
					kind, i))
				return nil
			end
			new[i] = kept
		end
	end
	if not changed then return nil end
	-- 2: written
	local before = countConfigs(compartments)
	for i, comp in ipairs(compartments) do
		if new[i] then comp.loadConfigs = new[i] end
	end
	return { string.format("cargo %s (load configs %d -> %d)", kind, before, countConfigs(compartments)) }
end

return M
