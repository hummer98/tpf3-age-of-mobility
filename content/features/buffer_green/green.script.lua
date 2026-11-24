-- updateScript of the buffer green, a park with negative pollution and an
-- upkeep that AoM offered until decision D-20261119-02 took it out: like
-- the cleaning plant, a range tool cannot tell the town's pollution from
-- the industry's, so it was a way round industry pollution control. The
-- feature file is gone; this script, buffer_green.con and emitter.mdl stay
-- so that a save holding a green still loads (a construction whose file
-- is missing would not).
-- A green built before is expected to keep what it was built with (built
-- values are fixed at build, as with town buildings) until the engine
-- builds it again; when and whether it does is not measured yet
-- (docs/cleaning_plant_off_ingame.md step 3). Built again, it gets no
-- captured sizes (the menu and the modifier that filled them are gone):
-- it keeps its look but lowers no pollution and costs no upkeep, so an
-- old green never charges for nothing.
--
-- Self-contained on purpose, as clean_maintenance/maint.script.lua: it runs
-- in the Lua states that build constructions, where nothing of this mod has
-- been required yet.
local PARAM_KEY = "hummer_aom_green_size"
local MARKER = "hummer_aom_buffer_green"
local MODEL_REF = "hummer_age_of_mobility::/features/buffer_green/emitter.mdl"
local UNIT = -10

-- the sizes as the feature made them at x1 (an old save's greens carry
-- their own in the captured params; these give the look of the others)
local DEFAULT_SIZES = {
	{ key = "small", side = 40, carriers = 10, pollution = -100, pollutionRadius = 200, cost = 40000, upkeep = 40000 },
	{ key = "medium", side = 80, carriers = 30, pollution = -300, pollutionRadius = 300, cost = 120000, upkeep = 120000 },
	{ key = "large", side = 120, carriers = 60, pollution = -600, pollutionRadius = 400, cost = 240000, upkeep = 240000 },
}

local GROUND = "::/terrain/materials/grass_cutted_01/grass_cutted_01.gtex"
local BORDER = "::/infrastructure/street/shared/pedestrian_connection_border.gtex"
local TREES = {
	"::/assets/vegetation/trees/brleaf_01/brleaf_01.mdl",
	"::/assets/vegetation/trees/brleaf_02/brleaf_02.mdl",
	"::/assets/vegetation/trees/brleaf_03/brleaf_03.mdl",
	"::/assets/vegetation/trees/brleaf_04/brleaf_04.mdl",
	"::/assets/vegetation/trees/brleaf_05/brleaf_05.mdl",
	"::/assets/vegetation/trees/brleaf_06/brleaf_06.mdl",
	"::/assets/vegetation/trees/brleaf_07/brleaf_07.mdl",
	"::/assets/vegetation/trees/brleaf_08/brleaf_08.mdl",
}
local BUSHES = {
	"::/assets/vegetation/trees/bsh_01/bsh_01.mdl",
	"::/assets/vegetation/trees/bsh_02/bsh_02.mdl",
	"::/assets/vegetation/trees/bsh_03/bsh_03.mdl",
	"::/assets/vegetation/trees/bsh_04/bsh_04.mdl",
}
local BENCH = "::/assets/buildings/res/grd_frn/bench_a_wood_02.mdl"

-- tree spacing (m) and the strip kept free along the edge
local SPACING = 12
local INSET = 6

-- column-major 4x4: rotation a about z, then translation (x, y, z)
local function transf(a, x, y, z)
	local c, s = math.cos(a), math.sin(a)
	return { c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, x, y, z or 0, 1 }
end

-- a fixed pseudo-random number in [0, 1) per (i, j, k): the same park
-- every time it is built or rebuilt (math.random would move the trees)
local function hash(i, j, k)
	local h = math.sin(i * 12.9898 + j * 78.233 + k * 37.719) * 43758.5453
	return h - math.floor(h)
end

-- Without captured sizes (every green built since the feature went) the
-- park lowers nothing and costs nothing to keep: the retired green is no
-- measure any more, and an upkeep for nothing would be a hidden penalty.
local OFF = { pollution = 0, carriers = 0, upkeep = 0 }

local function sizeOf(captureParams, params)
	local cfg = type(captureParams) == "table" and captureParams[MARKER] or nil
	local on = type(cfg) == "table" and type(cfg.sizes) == "table" and #cfg.sizes > 0
	local sizes = on and cfg.sizes or DEFAULT_SIZES
	local i = type(params) == "table" and tonumber(params[PARAM_KEY]) or nil
	local size = sizes[i] or sizes[1]
	if on then return size end
	local out = {}
	for k, v in pairs(size) do out[k] = v end
	for k, v in pairs(OFF) do out[k] = v end
	return out
end

-- the models of one size: trees on a jittered grid, a bush in every third
-- cell, four benches round the middle, the carriers in the middle
local function models(size)
	local out = {}
	local half = size.side / 2
	local n = math.max(1, math.floor((size.side - 2 * INSET) / SPACING) + 1)
	local first = -(n - 1) * SPACING / 2
	for i = 1, n do
		for j = 1, n do
			local x = first + (i - 1) * SPACING + (hash(i, j, 1) - 0.5) * SPACING * 0.5
			local y = first + (j - 1) * SPACING + (hash(i, j, 2) - 0.5) * SPACING * 0.5
			-- the middle is the clearing with the benches
			if math.abs(x) > 7 or math.abs(y) > 7 then
				local a = hash(i, j, 3) * 2 * math.pi
				out[#out + 1] = { id = TREES[1 + math.floor(hash(i, j, 4) * #TREES)], transf = transf(a, x, y) }
				if (i + 2 * j) % 3 == 0 then
					local bx = math.max(-half + 2, math.min(half - 2, x + SPACING / 2))
					out[#out + 1] = { id = BUSHES[1 + math.floor(hash(i, j, 5) * #BUSHES)], transf = transf(a, bx, y) }
				end
			end
		end
	end
	for k = 0, 3 do
		local a = k * math.pi / 2
		out[#out + 1] = { id = BENCH, transf = transf(a + math.pi, 4 * math.cos(a), 4 * math.sin(a)) }
	end
	for _ = 1, size.carriers or 0 do
		out[#out + 1] = { id = MODEL_REF, transf = transf(0, 0, 0) }
	end
	return out
end

local function updateFn(captureParams, params)
	local size = sizeOf(captureParams, params)
	local h = size.side / 2
	local face = { { -h, -h, 0 }, { h, -h, 0 }, { h, h, 0 }, { -h, h, 0 } }
	-- one level: the park emits the same whatever happens around it
	local level = { noise = 0, pollution = size.pollution, radius = 0, pollutionRadius = size.pollutionRadius }
	local green = {
		models = models(size),
		groundFaces = { {
			face = face,
			modes = { { type = "FILL", key = GROUND }, { type = "STROKE_OUTER", key = BORDER } },
		} },
		terrainAlignmentLists = { { type = "EQUAL", faces = { face } } },
		colliders = { {
			type = "BOX",
			transf = transf(0, 0, 0, 1),
			params = { halfExtents = { h, h, 1 } },
		} },
		laneLists = {},
		tag = 0,
		metadata = { emissions = { level } },
		emissionEmitter = {
			noisePower = 0, pollutionPower = size.pollution,
			radius = 0, pollutionRadius = size.pollutionRadius,
		},
	}
	return {
		subconstructions = { green },
		cost = size.cost,
		bulldozeCost = math.floor(size.cost * 0.1),
		maintenanceCost = size.upkeep,
		maintenanceCarrier = "OTHER",
	}
end

function data()
	return {
		updateFn = updateFn,
		-- for the tests
		lib = {
			PARAM_KEY = PARAM_KEY, MARKER = MARKER, MODEL_REF = MODEL_REF, UNIT = UNIT,
			DEFAULT_SIZES = DEFAULT_SIZES, sizeOf = sizeOf, models = models,
		},
	}
end
