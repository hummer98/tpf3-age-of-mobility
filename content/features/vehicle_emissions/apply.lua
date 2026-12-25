-- The vehicle values written into a model's metadata at load time.
-- Pure Lua (no api): the loadModel modifier of vehicle_emissions.lua and the
-- tests call it with the model's data table.
--
-- Where vanilla keeps the values: metadata.emissions.pollution and .noise,
-- each { score, idle, speed, power, unmaintained }. A vehicle model may
-- state only a score (0-100, or -1 for "estimate it from vehicle_stats_data");
-- base's model_metadata_util.addEmissionMetadata maps the score by carrier
-- and splits it into idle / speed / power, and the engine then emits
--   idle + speed * (v / vmax) + power * (share of its power in use)
-- (mechanics probe G1). Our loadModel modifier runs after that conversion
-- (probe C2: score kept, idle/speed/power already there), so writing idle,
-- speed and power is what the engine reads. The score is then written back
-- from the values written (M.scoreOf, D-20261130-14): the shop's bars and
-- ratings read only the score (vanilla vehicle_store_util.tl
-- collectVehicleData), so with vanilla's score a quiet AoM tram kept the
-- rating of its vanilla noise. unmaintained is left as vanilla made it
-- (vanilla's extra for a vehicle out of maintenance; the mod does not
-- change maintenance).
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local tbl = require "hummer_age_of_mobility::/features/vehicle_emissions/table.lua"

local M = {}

M.model = model
M.table = tbl

local CARRIERS = { ROAD = "road", RAIL = "rail", TRAM = "tram", WATER = "water", AIR = "air" }

local function has(list, value)
	if type(list) ~= "table" then return false end
	for _, v in ipairs(list) do
		if v == value then return true end
	end
	return false
end

-- a cargo type id as model.DUST names it: "coal.cargo", "COAL" -> "coal",
-- "::/cargos/passengers/passengers.cargo" -> "passengers"
local function cargoStem(t)
	if type(t) ~= "string" then return nil end
	return (t:lower():gsub("%.cargo$", ""):match("([^/:]+)$"))
end

local function hasStem(list, stem)
	if type(list) ~= "table" then return false end
	for _, v in ipairs(list) do
		if cargoStem(v) == stem then return true end
	end
	return false
end

local function nonEmpty(list) return type(list) == "table" and list[1] ~= nil end

-- the largest passenger and cargo capacity anywhere in transportVehicle
-- (compartments, or the older capacities / loadConfigs forms: base converts
-- them in toCompartmentList, maybe after us). Load configs are
-- alternatives, so the largest entry counts, not the sum. Depth-limited:
-- a model's table is a tree, but a mod could hand anything.
-- An entry that names no cargo (no type, a cargo set with neither classes
-- nor types included) is not a load: vanilla's locomotives carry one of
-- capacity 4 with an empty set, and base's own capacity sum skips it
-- (model_metadata_util.lua); counted as cargo it made 73 other mods'
-- locomotives multiple units (static check 2026-11-16).
-- Passengers by class or by type, the type in either spelling: some mods
-- write "::/cargos/passengers/passengers.cargo" as base's own
-- metadata code reads it (152 models in 14 mods; read as cargo their
-- coaches got the cast-iron freight wagon noise, their buses became trucks).
local function capacities(tv)
	local pax, cargo = 0, 0
	local function isPassengers(e)
		if cargoStem(e.type) == "passengers" then return true end
		local set = type(e.cargoTypeSet) == "table" and e.cargoTypeSet or nil
		return set ~= nil and (hasStem(set.cargoClassesIncluded, "passengers") or hasStem(set.cargoTypesIncluded, "passengers"))
	end
	local function namesCargo(e)
		if type(e.type) == "string" and e.type ~= "" then return true end
		local set = type(e.cargoTypeSet) == "table" and e.cargoTypeSet or nil
		return set ~= nil and (nonEmpty(set.cargoClassesIncluded) or nonEmpty(set.cargoTypesIncluded))
	end
	local function walk(t, depth)
		if depth > 8 then return end
		local c = tonumber(t.capacity)
		if c and c > 0 and namesCargo(t) then
			if isPassengers(t) then
				if c > pax then pax = c end
			elseif c > cargo then
				cargo = c
			end
		end
		for k, v in pairs(t) do
			if type(v) == "table" and k ~= "cargoTypeSet" then walk(v, depth + 1) end
		end
	end
	walk(tv, 0)
	return pax, cargo
end
M.capacities = capacities

-- The model's own noise score (metadata.emissions.noise.score, 0-100), for
-- the model noise ratio (model.MODEL_NOISE); nil when there is none to read.
-- A score of -1 ("estimate it") is read back from the noise values base
-- made for it (model.scoreFromValues, D-20261129-09 spec 8.1): this
-- modifier runs after base's conversion (probe C2: idle / speed / power
-- already there) and reads them before this modifier writes its own. Base's
-- addMissingVehicleStats normally replaces -1 by its estimate before that,
-- so this is for a score it could not estimate (base then maps -1 itself,
-- which reads back as -1: ratio 1). Any other score that is not a number
-- above 0 gives none (ratio 1), as the spec asks only for -1.
function M.noiseScore(md, carrier)
	local em = type(md) == "table" and md.emissions or nil
	local n = type(em) == "table" and em.noise or nil
	if type(n) ~= "table" then return nil end
	local s = tonumber(n.score)
	if s == -1 then return model.scoreFromValues(carrier, n) end
	if s and s == s and s > 0 then return s end
	return nil
end

-- Vanilla's ranges by carrier and metric (base model_metadata_util.lua
-- mapAndSplitTransportVehicleEmission maps a score of 0-100 onto min..max
-- and splits the result into idle / speed / power, which add up to it):
-- noise as model.lua's, pollution beside it. Every carrier of that table is
-- here, so every vehicle the modifier writes gets its score.
M.SCORE_RANGE = {
	noise = model.VANILLA_NOISE_RANGE,
	pollution = { road = { 0, 40 }, tram = { 0, 40 }, rail = { 0, 50 }, water = { 0, 50 }, air = { 50, 500 } },
}

-- The score (0-100) of written values t = { idle, speed, power } of metric
-- for carrier: vanilla's mapping read backwards, (idle + speed + power -
-- min) / (max - min) x 100, so the shop rates a vehicle by what it emits
-- at full power and top speed as vanilla rates its own. Clamped to 0-100,
-- the range base maps (the shop's rating tables end at 1.0 = 100, so a
-- louder one reads the same); nil without a range for carrier or the
-- three numbers.
function M.scoreOf(metric, carrier, t)
	local r = M.SCORE_RANGE[metric] and M.SCORE_RANGE[metric][carrier]
	if not r or type(t) ~= "table" then return nil end
	local sum = 0
	for _, c in ipairs(model.COMPONENTS) do
		local v = tonumber(t[c])
		if not v or v ~= v then return nil end
		sum = sum + v
	end
	local s = (sum - r[1]) / (r[2] - r[1]) * 100
	if s < 0 then return 0 end
	if s > 100 then return 100 end
	return s
end

-- An inventory-shaped row (as vehicle_inventory.csv, the table's source)
-- of a model the table does not know, for model.compute; nil and a reason
-- when it cannot be told: no transport vehicle, an unknown carrier, no
-- year, a land vehicle without its vehicle part, or engines of more than
-- one type (a dual-mode locomotive: which one runs in town is not in the
-- model).
function M.rowFromMetadata(fileName, md)
	if type(md) ~= "table" then return nil, "no metadata" end
	local tv = md.transportVehicle
	if type(tv) ~= "table" then return nil, "not a transport vehicle" end
	local carrier = CARRIERS[tv.carrier]
	if not carrier then return nil, "carrier " .. tostring(tv.carrier) end
	local year = type(md.availability) == "table" and tonumber(md.availability.yearFrom) or nil
	if not year or year <= 0 then return nil, "no yearFrom" end
	local pax, cargo = capacities(tv)
	-- the model's name as the game resolved it (the player's language, or
	-- English for a mod without translations): model.isPcc reads it like the
	-- inventory's names, next to the file name
	local name = type(md.description) == "table" and md.description.name or nil
	local row = { file = tostring(fileName), carrier = carrier, yearFrom = year, capacity_passengers = pax, capacity_cargo = cargo,
		name = type(name) == "string" and name or nil,
		drive = "", power_kW = 0, thrust_kN = 0, topSpeed_kmh = 0, noise_score_final = M.noiseScore(md, carrier) }
	if carrier == "water" then
		local wv = type(md.waterVehicle) == "table" and md.waterVehicle or {}
		row.kind = "ship"
		row.power_kW = (tonumber(wv.availPower) or 0) / 1000
		row.topSpeed_kmh = (tonumber(wv.topSpeed) or 0) * 3.6
		return row
	end
	if carrier == "air" then
		local av = type(md.airVehicle) == "table" and md.airVehicle or {}
		if has(tv.transportModes, "HELICOPTER") then
			row.kind, row.kind_note = "other", "helicopter"
		else
			row.kind = "plane"
		end
		row.thrust_kN = (tonumber(av.maxThrust) or 0) / 1000
		row.topSpeed_kmh = (tonumber(av.topSpeed) or 0) * 3.6
		return row
	end
	local lv = md.landVehicle or md.roadVehicle or md.railVehicle
	if type(lv) ~= "table" then return nil, "no land vehicle part" end
	-- engines: base's landVehicle list; an older model may still carry one
	-- engine (roadVehicle.engine) if base has not converted it yet. An
	-- engine list that is not a Lua table (userdata) cannot be read: left
	-- alone rather than taken as unpowered.
	local engines = lv.engines
	if engines == nil and type(lv.engine) == "table" then engines = { lv.engine } end
	if engines ~= nil and type(engines) ~= "table" then return nil, "engines unreadable" end
	local power, drive = 0, nil
	for _, e in ipairs(engines or {}) do
		local p = type(e) == "table" and tonumber(e.power) or 0
		if p and p > 0 then
			power = power + p
			local ty = tostring(e.type or "")
			if drive and drive ~= ty then return nil, "engines of more than one type" end
			drive = ty
		end
	end
	row.power_kW = power
	row.drive = drive or ""
	row.topSpeed_kmh = (tonumber(lv.topSpeed) or 0) * 3.6
	if carrier == "road" then
		row.kind = pax > 0 and "bus" or "truck"
	elseif power <= 0 then
		row.kind = "passenger car/wagon (unpowered)"
	elseif carrier == "tram" then
		row.kind = "tram"
	else
		row.kind = (pax + cargo == 0) and "locomotive" or "multiple unit/railcar"
	end
	return row
end

-- How dusty a vehicle's load is (model.DUST): 1 for open bulk, DUST.light
-- for grain or cement only, 0 for none; and why (for the log). Read from
-- every cargo set in transportVehicle (compartments' load configs, or the
-- older capacities form with a cargo type per entry); load configs are
-- alternatives, so the dustiest one counts. A set with UNIVERSAL is a
-- universal car (vanilla univ_*: a closed body that takes any cargo,
-- D-20261116-78: not dusty) even if it names BULK too. The weight is the
-- car's, not the load's: a vanilla open wagon (class BULK) is 1 with grain
-- in it too; only a car limited to grain or cement (other mods' hoppers)
-- is light.
-- Depth-limited like capacities; anything not a Lua table (userdata) is
-- skipped.
function M.dustWeight(md)
	if type(md) ~= "table" or type(md.transportVehicle) ~= "table" then return 0, "not a transport vehicle" end
	local D = model.DUST
	local best, why = 0, "no bulk load"
	-- types: a list of cargo type ids; D.light if all are grain or cement,
	-- 1 if all are bulk, 0 if any is not (or there are none)
	local function byTypes(types)
		if type(types) ~= "table" then return 0 end
		local n, light = 0, 0
		for _, t in ipairs(types) do
			local s = cargoStem(t)
			if not s or not D.bulkTypes[s] then return 0 end
			n = n + 1
			if D.lightTypes[s] then light = light + 1 end
		end
		if n == 0 then return 0 end
		return light == n and D.light or 1
	end
	local function consider(w, reason)
		if w > best then best, why = w, reason end
	end
	local function walk(t, depth)
		if depth > 8 then return end
		local set = t.cargoTypeSet
		if type(set) == "table" then
			local classes = set.cargoClassesIncluded
			if has(classes, "UNIVERSAL") then
				-- a closed van: nothing
			elseif has(classes, "BULK") then
				-- BULK narrowed to a few types: grain or cement only is light
				local w = byTypes(set.cargoTypesIncluded)
				if w == D.light then consider(w, "BULK, grain/cement only") else consider(1, "BULK") end
			else
				local w = byTypes(set.cargoTypesIncluded)
				consider(w, w == D.light and "grain/cement types" or "bulk types")
			end
		elseif type(t.type) == "string" and tonumber(t.capacity) then
			local w = byTypes({ t.type })
			consider(w, w == D.light and "grain/cement type" or "bulk type")
		end
		for k, v in pairs(t) do
			if type(v) == "table" and k ~= "cargoTypeSet" then walk(v, depth + 1) end
		end
	end
	walk(md.transportVehicle, 0)
	return best, why
end

-- The bulk dust of a model (raw, before scale and the settings): the idle
-- to add, its kind, the weight's reason and the weight; 0 when it gets
-- none (no bulk load, a powered rail or tram car, a wagon without cargo,
-- or a model rowFromMetadata cannot read).
function M.dustFor(fileName, md)
	local w, why = M.dustWeight(md)
	if w <= 0 then return 0 end
	local row = M.rowFromMetadata(fileName, md)
	if not row then return 0 end
	local kind = model.kindOf(row)
	if kind ~= "truck" and (tonumber(row.capacity_cargo) or 0) <= 0 then return 0 end
	local idle = model.dustIdle(kind, row.yearFrom, w)
	if idle <= 0 then return 0 end
	return idle, kind, why, w
end

-- Other mods' models that the rules would misread, by model.modelKey
-- (mod id and path), with why; left as vanilla made them. Kept small: a
-- model goes here only when its own data says something the rules cannot
-- see.
M.EXCLUDE = {
	-- MaikC Base Set's "Invisible Locomotive": an invisible helper that
	-- moves a train of wagons (a steam engine of 500 kW by its data, so
	-- the rules gave it a 1900 steam locomotive's smoke and noise); not a
	-- vehicle anyone sees run
	["mcs_basisset::vehicle/train/fakelok/mcs_fake.mdl"] = "invisible helper locomotive",
	-- the Deluxe Upgrade Pack DLC's handcar (D-20261125-09): people pump it,
	-- but its engine is typed HORSE (1 kW, the game's only muscle drive), so
	-- the rules gave it a horse's dung idle; its own scores 1 / 1 are right.
	-- A key only: without the DLC no model has it and nothing happens
	["urbangames_deluxe_upgrade_pack::vehicle/train/handcar/handcar.mdl"] = "hand-pumped handcar (engine typed HORSE)",
}

-- the table's entry of a model file name (nil when the table has none)
function M.entryOf(fileName)
	if type(fileName) ~= "string" then return nil end
	return tbl.vehicles[model.modelKey(fileName)]
end

-- The values for a model in region (nil: Europe, the table's own values),
-- before scale and the setting: { pollution = {idle,speed,power}, noise =
-- {...}, class, source } with source "table" or "computed"; nil and a
-- reason when the model is left as vanilla made it. otherMods = false: only
-- the table's vehicles.
function M.valuesFor(fileName, md, otherMods, region)
	if type(md) ~= "table" or type(md.transportVehicle) ~= "table" then return nil, "not a transport vehicle" end
	-- the towns' own cars: vanilla's, not in the decisions
	if md.car ~= nil then return nil, "town car" end
	if type(fileName) == "string" and fileName:find("::/placeholders/", 1, true) then return nil, "placeholder" end
	local ex = type(fileName) == "string" and M.EXCLUDE[model.modelKey(fileName)] or nil
	if ex then return nil, "excluded: " .. ex end
	local e = M.entryOf(fileName)
	if e then
		local r = type(e.byRegion) == "table" and region and e.byRegion[region] or e
		return { pollution = r.pollution, noise = r.noise, class = e.class, source = "table" }
	end
	if otherMods == false then return nil, "not in the table" end
	local row, why = M.rowFromMetadata(fileName, md)
	if not row then return nil, why end
	-- the table's medians (noiseRef): the same ratio as the table's own
	-- models get (D-20261129-09: "other mods' vehicles by the same formula")
	local r = model.compute(row, region, tbl.noiseRef)
	if not r then return nil, "no kind" end
	return { pollution = r.pollution, noise = r.noise, class = r.class, source = "computed", estimated = r.estimated }
end

-- Writes the values of region into data.metadata.emissions (x tbl.scale x
-- mult), with the bulk dust (dustFor; x the pollution scale x mult x
-- dustMult, nil = 1) added to the pollution idle, and last each metric's
-- score from what was written (scoreOf). The model noise ratio has read the
-- model's own score by then (valuesFor -> rowFromMetadata -> noiseScore),
-- so it still follows vanilla's score, not ours.
-- Returns the values written ({ pollution, noise, class, source, dust =
-- { idle, kind, why, weight } when it got some, score = { pollution,
-- noise } of those written }) or nil and the reason it left the model
-- alone.
function M.patch(fileName, data, mult, otherMods, region, dustMult)
	if type(data) ~= "table" then return nil, "no data" end
	local md = data.metadata
	local v, why = M.valuesFor(fileName, md, otherMods, region)
	if not v then return nil, why end
	mult = tonumber(mult) or 1
	if type(md.emissions) ~= "table" then md.emissions = {} end
	local out = { class = v.class, source = v.source }
	for _, m in ipairs(model.METRICS) do
		if type(md.emissions[m]) ~= "table" then md.emissions[m] = {} end
		local s = (tonumber(tbl.scale and tbl.scale[m]) or 1) * mult
		out[m] = {}
		for _, c in ipairs(model.COMPONENTS) do
			local x = (tonumber(v[m][c]) or 0) * s
			md.emissions[m][c] = x
			out[m][c] = x
		end
	end
	dustMult = tonumber(dustMult) or 1
	if dustMult > 0 then
		local d, kind, dwhy, w = M.dustFor(fileName, md)
		if d > 0 then
			local x = d * (tonumber(tbl.scale and tbl.scale.pollution) or 1) * mult * dustMult
			md.emissions.pollution.idle = md.emissions.pollution.idle + x
			out.pollution.idle = md.emissions.pollution.idle
			out.dust = { idle = x, kind = kind, why = dwhy, weight = w }
		end
	end
	local carrier = CARRIERS[md.transportVehicle.carrier]
	out.score = {}
	for _, m in ipairs(model.METRICS) do
		local sc = M.scoreOf(m, carrier, md.emissions[m])
		if sc then
			md.emissions[m].score = sc
			out.score[m] = sc
		end
	end
	return out
end

return M
