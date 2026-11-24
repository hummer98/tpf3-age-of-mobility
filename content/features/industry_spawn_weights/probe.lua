-- The probe of industry_spawn_weights (a development test): for each town
-- x type asked, vanilla's placement (makeIndustrySpawnProposal) is asked
-- about 20 times and nothing is built; one log line per pair gives how far
-- the spots are from the town and from the nearest industry of the same
-- type. Run once with the rewrite and once without (the developer
-- setting "none"; the probe belongs to this feature, so it runs only while
-- the feature is on) to see whether and how far the weights move the
-- spots. Pure: the engine calls are the feature's.
local M = {}

M.EV = "industry_spawn_weights.probe"
M.N = 20
M.N_MAX = 50
M.TOWNS_MAX = 8
M.TYPES_MAX = 12
-- spots this close count as one (the proposal may hand the same spot back)
M.GRID = 50
-- the types asked when the event names none: farms, forest, mines and a
-- few processing industries of each pull (the ones the climate lacks are
-- dropped)
M.DEFAULT_TYPES = {
	"farm", "livestock_farm", "forest", "coal_mine", "iron_ore_mine", "quarry",
	"steel_mill", "machine_factory", "tool_factory", "furniture_factory",
}

local function asList(v)
	if type(v) == "table" then return v end
	if v == nil then return nil end
	return { v }
end

-- The pairs to ask: towns (sorted ids of the map's towns), types (the
-- climate's types); param = { towns = {id...} | id, types = {tag...} |
-- tag, n = count }, every field optional. Returns jobs { { town, tag } },
-- n, notes (what was dropped), or nil, why.
function M.jobs(param, towns, types)
	param = type(param) == "table" and param or {}
	local notes = {}
	local isTown, isType = {}, {}
	for _, t in ipairs(towns or {}) do isTown[t] = true end
	for _, t in ipairs(types or {}) do isType[t] = true end
	local useTowns = {}
	local asked = asList(param.towns)
	if asked then
		for _, t in ipairs(asked) do
			t = tonumber(t)
			if t and isTown[t] then useTowns[#useTowns + 1] = t else notes[#notes + 1] = "not a town " .. tostring(t) end
		end
	else
		for _, t in ipairs(towns or {}) do useTowns[#useTowns + 1] = t end
	end
	if #useTowns > M.TOWNS_MAX then
		notes[#notes + 1] = "towns cut to " .. M.TOWNS_MAX .. " of " .. #useTowns
		for i = #useTowns, M.TOWNS_MAX + 1, -1 do useTowns[i] = nil end
	end
	local useTypes = {}
	local seen = {}
	for _, t in ipairs(asList(param.types) or M.DEFAULT_TYPES) do
		if type(t) == "string" and isType[t] and not seen[t] then
			seen[t] = true
			useTypes[#useTypes + 1] = t
		elseif not seen[t] then
			seen[t] = true
			notes[#notes + 1] = "not a type of this climate " .. tostring(t)
		end
	end
	if #useTypes > M.TYPES_MAX then
		notes[#notes + 1] = "types cut to " .. M.TYPES_MAX .. " of " .. #useTypes
		for i = #useTypes, M.TYPES_MAX + 1, -1 do useTypes[i] = nil end
	end
	if #useTowns == 0 then return nil, "no town to ask" end
	if #useTypes == 0 then return nil, "no type to ask" end
	local n = math.floor(tonumber(param.n) or M.N)
	if n < 1 then n = 1 end
	if n > M.N_MAX then n = M.N_MAX end
	local jobs = {}
	for _, tag in ipairs(useTypes) do
		for _, town in ipairs(useTowns) do jobs[#jobs + 1] = { town = town, tag = tag } end
	end
	return jobs, n, notes
end

function M.dist(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

-- the distance from x, y to the nearest of points ({ {x, y}, ... }), nil
-- without points
function M.nearest(x, y, points)
	local best = nil
	for _, p in ipairs(points or {}) do
		local d = M.dist(x, y, p[1], p[2])
		if best == nil or d < best then best = d end
	end
	return best
end

-- { n, min, med, max } of a list of numbers, nil when empty
function M.stats(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	local s = {}
	for i, v in ipairs(list) do s[i] = v end
	table.sort(s)
	local n = #s
	local med = n % 2 == 1 and s[(n + 1) / 2] or (s[n / 2] + s[n / 2 + 1]) / 2
	return { n = n, min = s[1], med = med, max = s[n] }
end

-- the number of different spots (M.GRID apart) among points
function M.distinct(points)
	local seen, n = {}, 0
	for _, p in ipairs(points or {}) do
		local k = math.floor(p[1] / M.GRID + 0.5) .. ":" .. math.floor(p[2] / M.GRID + 0.5)
		if not seen[k] then
			seen[k] = true
			n = n + 1
		end
	end
	return n
end

local function statText(st)
	if not st then return "none" end
	return string.format("min %.0f med %.0f max %.0f", st.min, st.med, st.max)
end

-- The line of one pair. job = { town, tag }; townName; town = { x, y } or
-- nil; spots = { {x, y}, ... } (the proposals' places); asked = calls
-- made; same = { {x, y}, ... } (the industries of the type now); weights
-- = text of the economy's distanceWeights of the type; secs = seconds the
-- calls took (os.time).
function M.line(job, townName, town, spots, asked, same, weights, secs)
	local toTown, toSame = {}, {}
	for _, p in ipairs(spots) do
		if town then toTown[#toTown + 1] = M.dist(p[1], p[2], town[1], town[2]) end
		local d = M.nearest(p[1], p[2], same)
		if d then toSame[#toSame + 1] = d end
	end
	return string.format("probe %s near town %s (%s): %d asked, %d spots (%d distinct); town m %s; same type (%d now) m %s; weights %s; %d s",
		tostring(job.tag), tostring(job.town), tostring(townName), asked, #spots, M.distinct(spots),
		town and statText(M.stats(toTown)) or "town position unknown", #(same or {}), statText(M.stats(toSame)),
		tostring(weights), secs or 0)
end

-- text of a distanceWeights table, keys sorted
function M.weightsText(dw)
	if type(dw) ~= "table" then return "unknown" end
	local keys = {}
	for k in pairs(dw) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	if #keys == 0 then return "none" end
	local parts = {}
	for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. string.format("%g", tonumber(dw[k]) or 0) end
	return table.concat(parts, " ")
end

return M
