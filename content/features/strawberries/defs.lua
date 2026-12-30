-- Strawberries (D-20261117-09): the names and the pure rules, no api. The
-- feature file (features/strawberries.lua) reads the engine and calls
-- these; the cargo file, the farm and cargo_freshness's profile use the
-- same names (the tests check they agree).
local M = {}

-- resource names: the files are content/cargos/strawberries/ and
-- content/industries/strawberry_farm/
M.CARGO_FILE = "hummer_age_of_mobility::/cargos/strawberries/strawberries.cargo"
M.FARM_FILE = "hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.con"
-- the cargo's category: its key in the economy's cargoCategories, and
-- cargo_freshness's profile key
M.CATEGORY = "strawberries"
-- needle for the farm's construction file name (a CONSTRUCTION
-- component's fileName, whatever prefix the engine gives it)
M.FARM_NEEDLE = "strawberry_farm/strawberry_farm.con"

-- Provisional (a prototype): tier 3 is above every vanilla demand stage
-- (townLevels2CargoInfos maxTier is at most 2), so base's own pick for a
-- town gives it weight 0.01 (town_growth.script.tl addCargo) and in
-- practice never takes it while another commercial cargo is left; AoM
-- adds the demand to the towns it chooses. The experience per item is
-- base's expPerCargoItemToTown x 2^tier (x8; vegetables, tier 0: x1).
M.TIER = 3
M.LAND_USE = "COMMERCIAL"
-- index of the commercial district in a town's cargoNeeds (residential,
-- commercial, industrial: cmd.d.tl TownUpdateCargoNeedsCommandData)
M.COMMERCIAL_SLOT = 2

-- the placement rules (D-20261117-09): one farm on the map; not
-- in the area of a town that demands strawberries; outside it too, not
-- within n km of such a town's centre (a setting)
M.MAX_FARMS = 1

-- The year the strawberries arrive (D-20261117-09: "match it fully to
-- vanilla's 80 km/h freight vehicles"): the first year a vanilla (base)
-- freight vehicle with a top speed of 80 km/h or more can be bought, rail
-- or road. Read from base's vehicle models (metadata.availability.yearFrom,
-- landVehicle.topSpeed, a non-passenger load), build 40444:
--   rail: boxcar_2_verb 1910 (80 km/h, goods); the first 80 km/h
--         locomotive is earlier (atlantic_4_4_2 1906, 100 km/h)
--   road: man_19_304 1965 (80 km/h); before it gmc_660_dfm 1956, 70 km/h
--   ships: never (vanilla's fastest cargo ship, terra_nova, 45 km/h; with
--         ship_rework on, yara_birkeland at 42 km/h)
--   planes: from 1922 (vickers_victoria, 150 km/h): later than rail, and
--         left out by the decision (rail and trucks)
-- So 1910. A constant rather than a scan of the model repository at run
-- time: "vanilla" means base's vehicles only, which the repository does
-- not tell apart from mods' reliably, and the scan would cost every load.
M.START_YEAR = 1910

-- the economy's entry: no requiredIndustryTags, so nothing in vanilla
-- links the cargo to an industry type it could spawn by itself
function M.category()
	return {
		tier = M.TIER,
		landUses = { M.LAND_USE },
		requiredIndustryTags = {},
		-- D-20261210-11 (the player's choice): at 1 a town asked as many
		-- strawberries as it does fish, the most a commercial cargo gets;
		-- 0.5 halves the demand, and with it what the town's prosperity
		-- check needs and the experience a full delivery brings (x8 of one
		-- other cargo to x4). The farm's output is unchanged.
		townConsumptionFactor = 0.5,
	}
end

-- an economy's data (loadEconomy) with the category added; one already
-- there is left as it is (another mod or a later version decided it).
-- Returns data and true when added.
function M.addCategory(data)
	if type(data) ~= "table" then return data, false end
	if type(data.cargoCategories) ~= "table" then data.cargoCategories = {} end
	if data.cargoCategories[M.CATEGORY] ~= nil then return data, false end
	data.cargoCategories[M.CATEGORY] = M.category()
	return data, true
end

-- A town's cargo needs as the command takes them ({{ids}} per district)
-- with cargoId added to the commercial district. needs: { {id...}, ... }
-- as read (missing districts become empty). Returns the new needs and
-- true, or the same needs and false when the town already wants it.
function M.needsWith(needs, cargoId)
	local out = {}
	for k = 1, 3 do
		out[k] = {}
		local d = type(needs) == "table" and needs[k] or nil
		if type(d) == "table" then
			for _, id in ipairs(d) do out[k][#out[k] + 1] = id end
		end
	end
	for k = 1, 3 do
		for _, id in ipairs(out[k]) do
			if id == cargoId then return out, false end
		end
	end
	local slot = out[M.COMMERCIAL_SLOT]
	slot[#slot + 1] = cargoId
	return out, true
end

-- whether a construction file name is the farm's
function M.isFarm(fileName)
	return type(fileName) == "string" and fileName:find(M.FARM_NEEDLE, 1, true) ~= nil
end

local function dist(a, b)
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

local function placed(t)
	return type(t) == "table" and tonumber(t.x) ~= nil and tonumber(t.y) ~= nil
end

-- The town whose area a point is in: the nearest town centre. Vanilla's
-- town areas are the Voronoi cells of the town centres (its industry spawn
-- takes a town's cell, util.d.tl makeIndustrySpawnProposal), and a point's
-- cell is its nearest centre. towns: { { id, x, y }, ... }. Returns the
-- town and its distance, nil for no towns.
function M.cellOf(spot, towns)
	local best, bestD = nil, nil
	for _, t in ipairs(towns or {}) do
		if placed(t) then
			local d = dist(spot, t)
			if bestD == nil or d < bestD then best, bestD = t, d end
		end
	end
	return best, bestD
end

-- Whether the farm may stand at spot ({ x, y }, metres): true, or false and
-- why ("one_only" / "no_spot" / "unknown_town" / "demand_area" /
-- "too_close") and the town concerned. towns: every town { id, x, y };
-- demand: { [town id] = true } for the towns that demand strawberries;
-- farms: farms on the map now; minMetres: the distance to keep from a
-- demanding town's centre; cell: the town whose area the spot is in when
-- the engine told it (getClosestTown), else the nearest centre is taken.
-- A demanding town whose centre cannot be read refuses: unknown is not far.
function M.check(spot, towns, demand, farms, minMetres, cell)
	if (tonumber(farms) or 0) >= M.MAX_FARMS then return false, "one_only" end
	if not placed(spot) then return false, "no_spot" end
	demand = demand or {}
	if cell == nil then
		local c = M.cellOf(spot, towns)
		cell = c and c.id
	end
	if cell ~= nil and demand[cell] then return false, "demand_area", cell end
	for _, t in ipairs(towns or {}) do
		if demand[t.id] then
			if not placed(t) then return false, "unknown_town", t.id end
			if dist(spot, t) < (tonumber(minMetres) or 0) then return false, "too_close", t.id end
		end
	end
	return true
end

-- Whether town may demand strawberries with the farms where they stand
-- (the same rules seen from the town): true, or false and why
-- ("demand_area": a farm is in the town's area; "too_close": within
-- minMetres of its centre; "unknown_town": the town's centre cannot be
-- read) and the farm concerned. town: { id, x, y }; farms: { { id, x, y,
-- cell, keep } } (cell: the farm's town when known, else the nearest
-- centre of towns; keep: the distance the farm was placed with, see
-- M.keepFor); a farm without a position is skipped (nothing to measure).
function M.demandAllowed(town, towns, farms, minMetres)
	for _, f in ipairs(farms or {}) do
		if placed(f) then
			local cell = f.cell
			if cell == nil then
				local c = M.cellOf(f, towns)
				cell = c and c.id
			end
			if cell == town.id then return false, "demand_area", f.id end
			if not placed(town) then return false, "unknown_town", f.id end
			if dist(f, town) < M.farmMetres(f, minMetres) then return false, "too_close", f.id end
		end
	end
	return true
end

-- The distance a standing farm keeps from demanding towns: the setting,
-- or less when the farm was placed with less (f.keep). Why: a farm stays
-- where it stands (D-20261118-19), so a farm from an older save (placed
-- with 2 km) or from a small map (placed short of the setting) must not
-- turn rule-breaking when the setting is above it; else its demand would
-- be taken off every month and the pair broken up.
function M.farmMetres(f, minMetres)
	local m = tonumber(minMetres) or 0
	local keep = type(f) == "table" and tonumber(f.keep) or nil
	if keep ~= nil and keep < m then return keep end
	return m
end

-- The distance from spot to the nearest centre of a town in wants ({ [id]
-- = true }), leaving out a town whose area the spot is in (cell, or the
-- nearest centre): that one breaks the area rule whatever the distance.
-- nil when no such town has a position.
function M.nearestDemand(spot, towns, wants, cell)
	if not placed(spot) then return nil end
	wants = wants or {}
	if cell == nil then
		local c = M.cellOf(spot, towns)
		cell = c and c.id
	end
	local near = nil
	for _, t in ipairs(towns or {}) do
		if wants[t.id] and t.id ~= cell and placed(t) then
			local d = dist(spot, t)
			if near == nil or d < near then near = d end
		end
	end
	return near
end

-- metres taken off a farm's measured distance before it is recorded: a
-- town's centre (its bounding box's) shifts as it builds, and a pair kept
-- at exactly the measured distance would break at the first few metres
M.KEEP_SLACK = 500

-- The distance to record for a farm placed at spot (its .keep): the
-- setting, or, when the farm stands nearer the towns in wants (a small
-- map's farthest spot, or a farm from an older save first seen now), its
-- real distance less KEEP_SLACK (not below 0). Without a measurable town:
-- the setting.
function M.keepFor(spot, towns, wants, minMetres, cell)
	local m = tonumber(minMetres) or 0
	local near = M.nearestDemand(spot, towns, wants, cell)
	if near ~= nil and near - M.KEEP_SLACK < m then return math.max(0, near - M.KEEP_SLACK) end
	return m
end

-- needs ({{id...}, ...} per district, as needsWith takes them) without
-- cargoId; returns the new needs and true when it was there
function M.needsWithout(needs, cargoId)
	local out, removed = {}, false
	for k = 1, 3 do
		out[k] = {}
		local d = type(needs) == "table" and needs[k] or nil
		if type(d) == "table" then
			for _, id in ipairs(d) do
				if id == cargoId then removed = true else out[k][#out[k] + 1] = id end
			end
		end
	end
	return out, removed
end

-- The town to give the demand (the coordinator's call, D-20261117-09: the
-- biggest town then, one town): the largest by size (towns' .size, its
-- people capacity) that the farms allow (demandAllowed), ties by id.
-- nil when none fits (tried again next month).
function M.pickDemandTown(towns, farms, minMetres)
	local best = nil
	for _, t in ipairs(towns or {}) do
		if M.demandAllowed(t, towns, farms, minMetres) then
			local size = tonumber(t.size) or 0
			if best == nil or size > (tonumber(best.size) or 0) or (size == (tonumber(best.size) or 0) and t.id < best.id) then best = t end
		end
	end
	return best
end

-- Towns to put the farm near, in the order to try: not demanding, centre
-- at least minMetres from every demanding town, nearest to a demanding
-- town first. Why nearest: the farm has to be away from the town that
-- wants it (another town's area, past min_km) and still within reach of a
-- 450 s deadline, so the nearest other town (its spot at least minMetres
-- from the demanding town's centre) is the "fairly far" spot: a real
-- route between two towns, not the far end of the map. Each entry carries
-- .away, the distance to the nearest demanding town.
function M.farmTowns(towns, demand, minMetres)
	demand = demand or {}
	local out = {}
	for _, t in ipairs(M.spotTowns(towns, demand)) do
		if placed(t) and t.away ~= math.huge and t.away >= (tonumber(minMetres) or 0) then out[#out + 1] = t end
	end
	table.sort(out, function(a, b)
		if a.away ~= b.away then return a.away < b.away end
		return a.id < b.id
	end)
	return out
end

-- The town to look near this month, one a month (D-20261230-01: a spawn
-- proposal costs 0.2 to 0.4 s, three in one update stopped the game).
-- list: the towns in the order to try (farmTowns); tried: the ids looked
-- near so far in this round, one entry a look. The town looked near least
-- often, the first of those, so a map of one or two towns gives them
-- another turn (vanilla picks its spot anew each time). nil when every
-- town had its turn and the round has minLooks looks: the farthest spot
-- is next (and at once with no town in list). Read from the ids, so a
-- town new, gone or passed over by another does not start the round again.
function M.nextFarmTown(list, tried, minLooks)
	tried = tried or {}
	local count = {}
	for _, id in ipairs(tried) do count[id] = (count[id] or 0) + 1 end
	local best, least = nil, nil
	for _, t in ipairs(list or {}) do
		local n = count[t.id] or 0
		if least == nil or n < least then best, least = t, n end
	end
	if least ~= nil and least > 0 and #tried >= minLooks then return nil end
	return best
end

-- Towns to try when no spot is min_km away (a small map, D-20261118-19:
-- the farthest spot there is, outside the demanding towns' areas): every
-- town not in wants with a position and a measurable distance, farthest
-- from the demanding towns first.
function M.fallbackTowns(towns, wants)
	local out = {}
	for _, t in ipairs(M.spotTowns(towns, wants)) do
		if placed(t) and t.away ~= math.huge then out[#out + 1] = t end
	end
	return out
end

-- Of candidate spots ({ away, ... }), the one to build: the nearest of
-- those at least minMetres away when there is one (the normal look: a far
-- town's spot must not put the farm at the map's end), else the one
-- farthest away (a small map); ties keep the first. nil for none.
function M.farthest(spots, minMetres)
	local m = tonumber(minMetres)
	local best, fit = nil, nil
	for _, sp in ipairs(spots or {}) do
		if tonumber(sp.away) then
			if best == nil or sp.away > best.away then best = sp end
			if m and sp.away >= m and (fit == nil or sp.away < fit.away) then fit = sp end
		end
	end
	return fit or best
end

-- The towns a farm is measured against for its keep (keepFor): the town
-- it is paired with (the demand AoM gave, a.town, while it still demands;
-- else the one chosen and waiting, a.pending), so a demand vanilla adds
-- near the farm meanwhile is not taken into the keep; else every
-- demanding town. Returns { [id] = true }.
function M.pairOf(a, demand)
	demand = demand or {}
	a = type(a) == "table" and a or {}
	if a.town ~= nil and demand[a.town] then return { [a.town] = true } end
	if a.pending ~= nil then return { [a.pending] = true } end
	local out = {}
	for t in pairs(demand) do out[t] = true end
	return out
end

-- Towns that do not demand strawberries with their distance to the
-- nearest demanding town (.away), farthest first; with no demanding town
-- every town comes, in id order. farmTowns builds on it (and orders by
-- nearness).
function M.spotTowns(towns, demand)
	demand = demand or {}
	local out = {}
	for _, t in ipairs(towns or {}) do
		if not demand[t.id] then
			local near = nil
			for _, d in ipairs(towns) do
				if demand[d.id] and placed(t) and placed(d) then
					local dd = dist(t, d)
					if near == nil or dd < near then near = dd end
				end
			end
			out[#out + 1] = { id = t.id, x = t.x, y = t.y, away = near or math.huge }
		end
	end
	table.sort(out, function(a, b)
		if a.away ~= b.away then return a.away > b.away end
		return a.id < b.id
	end)
	return out
end

return M
