-- The hall: a vanilla landmark under our own name, built in the vanilla
-- stages by vanilla's own script (landmarks.script.tl), with other
-- materials and with the places for visitors ours to set.
--
-- What it lets in stands in the building's params, and only that: the town
-- and the dates are in AoM's save. Vanilla's stages send { seed, level }
-- alone, so whatever else was in there is gone with the next stage; without
-- OPEN the hall lets in as good as nobody. OPEN is 1 while the event is, 2
-- once it is over.
local M = {}

-- vanilla's key of a landmark's building data (construction_config_metadata.tl)
M.METADATA = "constructionConfig"
-- saved with the building: never to be renamed
M.OPEN, M.CARS = "expo_open", "expo_cars"

M.SCRIPT = "hummer_age_of_mobility::/features/expo/site/site.script@updateFn"

local function field(o, key)
	local ok, v = pcall(function() return o[key] end)
	if ok then return v end
	return nil
end

function M.copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for key, x in pairs(v) do out[key] = M.copy(x) end
	return out
end

-- what it is built of, before the difficulty's factor
function M.requirements(k)
	local out = {}
	for i, m in ipairs(k.tuning.materials) do out[i] = { cargoType = m.cargo, amount = m.amount } end
	return out
end

-- The building's file. tr: the game's _ ; strings: the keys of the name,
-- the description and the stages' request
function M.definition(k, tr, strings)
	local t, looks = k.tuning, k.looks
	local stocks, rules = {}, {}
	for i, m in ipairs(t.materials) do
		stocks[i] = { type = "INPUT_STOCK", cargoType = m.cargo, capacity = t.stock }
		local input = {}
		for j = 1, #t.materials do input[j] = j == i and t.batch or 0 end
		rules[i] = { input = { input }, output = {}, capacity = t.cycles }
	end
	local building = {
		numLevels = looks.levels,
		level = 1,
		underConstructionMessage = tr(strings.supply),
		underConstructionDescription = tr(strings.desc),
		requirements = M.requirements(k),
		stocks = stocks,
		rules = rules,
		effects = {},
	}
	-- (no metadata.company: no rank, no permit)
	local metadata = { emission = { noise = 0.0 }, [M.METADATA] = building }
	return {
		description = {
			name = tr(strings.name),
			description = tr(strings.desc),
			icon = looks.icon,
			previewIcon = looks.preview,
			attributes = { noise = { 0, -1 }, pollution = { 0, -1 }, maintenanceCost = { 0, -1 }, cost = { 0, -1 } },
		},
		availability = { yearFrom = 0 },
		autoRemovable = false,
		order = 9010,
		soundConfig = {
			effects = { select = { looks.sound } },
			builderAudioRes = "::/gui/construction/sound/buildoze_construction_large.builder_audio",
		},
		metadata = metadata,
		params = {},
		updateScript = {
			fileName = M.SCRIPT,
			params = {
				kind = k.id,
				customTerrain = looks.customTerrain,
				metadata = metadata,
				-- (without a capacity vanilla makes no places; M.finish writes
				-- them over)
				miscConfig = { groundTexture = looks.ground, commercialCapacity = t.shutCapacity },
				[M.METADATA] = building,
			},
		},
		-- vanilla's landmarks' own
		hudIconScript = { fileName = "::/landmarks/landmark_hud.script@hudIconFn" },
		configureHudIconsScript = { fileName = "::/gui/construction/construction_desc_hud_icons.script@configureLandmarkConstructionHudIconsFn" },
		entityWindowScript = { fileName = "::/landmarks/landmark_hud.script@entityWindowFn" },
	}
end

-- what a building's params say of who is let in; whether it is complete is
-- not looked at
function M.state(params)
	local v = field(params, M.OPEN)
	local open = v == 1
	return { open = open, after = v == 2, cars = open and field(params, M.CARS) == 1 }
end

-- a state (as above, or logic.lua wants) as one word, to compare
function M.key(s)
	return (s.open and "open" or s.after and "after" or "shut") .. (s.cars and "+cars" or "")
end

-- The params of a hall built anew: its level always with it, vanilla begins
-- the building at 0 without one
function M.params(seed, level, wants)
	return { seed = seed or 1, level = level, [M.OPEN] = wants.open and 1 or wants.after and 2 or nil, [M.CARS] = wants.cars and 1 or nil }
end

-- { capacity, weight, disallowed (ways of travel; nil: none) } of a hall.
-- On foot and by public transport, not by car: with cars people would come
-- from towns nobody has connected
function M.places(k, params, level)
	local t, s = k.tuning, M.state(params)
	if type(level) ~= "number" or level < k.looks.levels or not (s.open or s.after) then
		return { capacity = t.shutCapacity, weight = t.shutWeight, disallowed = { "DRIVE" } }
	end
	if s.after then return { capacity = t.afterCapacity, weight = t.afterWeight, disallowed = { "DRIVE" } } end
	return { capacity = t.openCapacity, weight = t.openWeight, disallowed = not s.cars and { "DRIVE" } or nil }
end

-- The vanilla script names its models and ground textures from its own
-- folder; from our building's they would not be found
local function absolute(folder, path)
	if type(path) ~= "string" or path:find("::", 1, true) then return path end
	if path:match("%.mdl$") or path:match("%.mtl$") or path:match("%.gtex$") then return folder .. path end
	return path
end

-- every string, keys too, in place
local function normalize(folder, v, seen)
	if type(v) ~= "table" then return absolute(folder, v) end
	if seen[v] then return v end
	seen[v] = true
	local entries = {}
	for key, x in pairs(v) do entries[#entries + 1] = { key = key, x = x } end
	for _, e in ipairs(entries) do
		local key = absolute(folder, e.key)
		if key ~= e.key then v[e.key] = nil end
		v[key] = normalize(folder, e.x, seen)
	end
	return v
end

-- vanilla's result made ours
function M.finish(k, result, params)
	normalize(k.looks.folder, result, {})
	local level = result.metadata and result.metadata[M.METADATA] and result.metadata[M.METADATA].level
	local p = M.places(k, params, level)
	for _, sub in ipairs(result.subconstructions or {}) do
		local pc = sub.personCapacity
		if type(pc) == "table" then
			pc.capacity, pc.destinationWeight, pc.disallowedMoveModes = p.capacity, p.weight, p.disallowed
		end
	end
	return result
end

return M
