-- updateScript of the heritage train's display. What is known of the
-- vehicles comes with the captured params (variants.lua): whether api.res
-- can be read in here is not known.
local choice = require "hummer_age_of_mobility::/features/heritage_train/display/choice.lua"
local layout = require "hummer_age_of_mobility::/features/heritage_train/display/layout.lua"

local XP_INCREASE = 0.05 -- the headquarters' (headquarter.script.tl)

local function rect(x, y)
	return { { -x, -y, 0 }, { x, -y, 0 }, { x, y, 0 }, { -x, y, 0 } }
end

-- column-major 4x4; c = 1, or -1 for half a turn about the vertical
local function transf(c, x, z)
	return { c, 0, 0, 0, 0, c, 0, 0, 0, 0, 1, 0, x, 0, z, 1 }
end

local function fill(key, x, y)
	return { face = rect(x, y), modes = { { type = "FILL", key = key } } }
end

-- once per Lua state: the build menu calls the updateFn at every mouse move
local logged = {}
local function logOnce(text)
	if logged[text] then return end
	logged[text] = true
	pcall(type(log) == "table" and log.message or print, "[AgeOfMobility] heritage_train: " .. text)
end

-- Whether a vehicle may be placed. What the engine does with a model name
-- it does not have is not known, so it never gets one: a vehicle whose mod is
-- gone is left out. Without the list only the base game's are sure.
local function there(model, known)
	if known then return known[model] ~= nil end
	return model:sub(1, 3) == "::/"
end

local function updateFn(captureParams, params)
	local known = type(captureParams) == "table" and type(captureParams.vehicles) == "table" and captureParams.vehicles or nil
	local vehicles = {}
	for _, v in ipairs(choice.vehicles(params)) do
		if there(v.model, known) then vehicles[#vehicles + 1] = v else logOnce("not on display, not loaded: " .. v.model) end
	end
	local train, length = layout.train(vehicles, known)
	local track, trackLength = layout.track(length)
	local w, d = layout.halfWidth(trackLength), layout.HALF_DEPTH

	local models, own = {}, false
	for i, p in ipairs(train) do
		-- a turned one has its +x end, the lights' front, outside at the back
		local pose = (i == 1 or p.turned) and "lead" or "tail"
		local entry = known and known[p.model]
		local model = type(entry) == "table" and entry[pose]
		if not model then
			model, own = p.model, true
			logOnce("no display model, the train's own is shown: " .. p.model)
		end
		models[i] = { id = model, transf = transf(p.turned and -1 or 1, p.x, layout.RAIL_TOP), tag = "heritage_vehicle_" .. i }
	end
	for _, t in ipairs(track) do
		models[#models + 1] = { id = t.model, transf = transf(1, t.x, layout.TRACK_Z) }
	end

	local points = {}
	for _, z in ipairs({ -2, 6 }) do
		for _, c in ipairs(rect(w, d)) do points[#points + 1] = { c[1], c[2], z } end
	end

	local sub = {
		tag = 1,
		-- empty, not absent: the build menu indexes it
		metadata = {},
		models = models,
		groundFaces = {
			fill("::/terrain/materials/gravel_03/gravel_03.gtex", w, d),
			fill("::/infrastructure/track/shared/ballast_fill.gtex", trackLength / 2, 1.7),
		},
		terrainAlignmentLists = { { type = "EQUAL", faces = { rect(w, d) }, optional = false, slopeLow = 0.75, slopeHigh = 2.5 } },
		colliders = { { type = "POINT_CLOUD", params = { points = points } } },
	}
	-- The variants emit nothing, and the building then has no emitter at all
	-- (measured). A train's own model would bring its idle noise and
	-- pollution: written over with 0, in the two places that together did so
	-- for trees (measured 2026-12-26; not tried with a vehicle)
	if own then
		sub.metadata.emissions = { { noise = 0, pollution = 0 } }
		sub.emissionEmitter = { noisePower = 0, pollutionPower = 0 }
	end

	return {
		-- paid for when the player chose to keep the train. All of it 0, or
		-- vanilla sets the upkeep to a sixth of the cost (construction.script.tl)
		cost = 0,
		maintenanceCost = 0,
		bulldozeCost = 0,
		noCostAtAll = true,
		metadata = { town_growth = { xpIncrease = XP_INCREASE } },
		-- beside a road, the site's front (-y) to it, as the vanilla road
		-- maintenance building: its front edge is 1 m past the snap point
		snapPoint = {
			transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -d - 1, 0, 1 },
			snapToBaseEdgeTypes = { "STREET" },
		},
		subconstructions = { sub },
	}
end

function data()
	return { updateFn = updateFn }
end
