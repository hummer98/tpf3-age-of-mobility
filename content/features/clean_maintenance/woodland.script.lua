-- updateScript of the woodland maintenance buildings (woodland_con.lua):
-- runs the vanilla road / rail maintenance building's own updateFn, scales
-- its emissions and upkeep, moves the snapPoint out to the front edge of
-- the site, and adds the wood (woodland_layout.lua) as a second
-- subconstruction. The depot subconstruction (radius, vehicle types, pool,
-- models, collider) stays as vanilla made it, at the vanilla coordinates,
-- so it maintains vehicles as the standard building does. Neither building
-- has any road or track of its own (no edgeLists): it only snaps beside
-- one, so it can stand back behind the trees.
--
-- The factors travel in the updateScript params (MARKER, put there by
-- logic.patchWoodland at load). Without them - the feature is off - a
-- building in a save still builds, at the standard type's values. The
-- climate, which picks the trees, travels with them.
--
-- Emissions: for a depot, emissions.script.tl keeps writing the emitter of
-- the depot subconstruction, from that one's metadata.emissions. The wood
-- says nothing about emissions, neither in metadata nor as emissionEmitter,
-- so its emitter is the one the engine makes from the models: -0.1
-- pollution for each vanilla tree and shrub, measured -13.1 (road) and
-- -14.5 (rail), noise 0. With a 0 written in both places it was 0.
--
-- Ground: an updateFn cannot read terrain heights. The engine moves the
-- points of a subconstruction flagged alignToTerrain onto the terrain, but
-- only part of the way: weight 3t^2 - 2t^3, t = (distance from the origin -
-- R0) / 50 m, where R0 is the farthest EQUAL vertex of the parts without
-- the flag (read from the 40464 executable, not measured). With the
-- building in the middle no tree is more than 53 m out, and vanilla's own
-- levelled pad makes R0 17-20 m: the outer trees would keep most of their
-- error on a slope. So the pad is levelled with a GREATER and a LESS at the
-- same height instead, which R0 does not count, and one small EQUAL at the
-- origin keeps R0 near 0.
--
-- The loader below is maint.script.lua's (that file stays free of requires,
-- see there); this one may use the mod's own module: only the woodland
-- buildings go through it.
local layout = require "hummer_age_of_mobility::/features/clean_maintenance/woodland_layout.lua"

local MARKER = "hummer_aom_clean_maint"

local VANILLA = {
	road = { dir = "::/depots/road/", script = "::/depots/road/road_maint_station.script.lua" },
	rail = { dir = "::/depots/rail/", script = "::/depots/rail/rail_maint_station.script.lua" },
}

local GTEX = {
	wood = "::/industries/shared/gtex/forest_ground.gtex",
	path = "::/terrain/materials/gravel_03/gravel_03.gtex",
}

-- A script file defines the global data(); see maint.script.lua
local loaded = {}

local function requireOnce(path)
	local saved = data
	if saved ~= nil then data = false end
	local ok, mod = pcall(require, path)
	local dataFn = data
	if saved ~= nil then data = saved end
	if not ok then
		error("[AgeOfMobility] clean_maintenance: the original " .. path .. " could not be loaded: " .. tostring(mod), 0)
	end
	if type(mod) ~= "table" and type(dataFn) == "function" then mod = dataFn() end
	return mod
end

local function vanillaUpdateFn(kind)
	if loaded[kind] then return loaded[kind] end
	local path = VANILLA[kind].script
	local mod = requireOnce(path)
	if type(mod) ~= "table" and type(package) == "table" and type(package.loaded) == "table" then
		package.loaded[path] = nil
		mod = requireOnce(path)
	end
	local fn = type(mod) == "table" and mod.updateFn or nil
	if type(fn) ~= "function" then error("[AgeOfMobility] clean_maintenance: no updateFn in " .. path, 0) end
	loaded[kind] = fn
	return fn
end

-- the vanilla script names its own files relative to its folder; seen from
-- this mod's .con they need the full path
local function absolute(dir, ref)
	if type(ref) ~= "string" or ref == "" or ref:find("::", 1, true) then return ref end
	if ref:sub(1, 1) == "/" then return "::" .. ref end
	return dir .. ref
end

local function absolutePaths(sub, dir)
	for _, m in ipairs(sub.models or {}) do m.id = absolute(dir, m.id) end
	for _, g in ipairs(sub.groundFaces or {}) do
		for _, mode in ipairs(g.modes or {}) do mode.key = absolute(dir, mode.key) end
	end
end

local function scaleEmissions(sub, f)
	local levels = type(sub.metadata) == "table" and sub.metadata.emissions
	if type(levels) ~= "table" then return end
	local scaled = {}
	for i, lv in ipairs(levels) do
		local copy = {}
		for k, v in pairs(lv) do copy[k] = v end
		copy.noise, copy.pollution = lv.noise * f, lv.pollution * f
		scaled[i] = copy
	end
	sub.metadata.emissions = scaled
end

-- the depot's own EQUAL triangles as a GREATER and a LESS, and a 1 m EQUAL
-- triangle at the origin, inside the pad (see the top of the file)
local function padWithoutRadius(sub)
	local lists = {}
	for _, l in ipairs(sub.terrainAlignmentLists or {}) do
		if l.type == "EQUAL" then
			for _, t in ipairs({ "GREATER", "LESS" }) do
				local copy = {}
				for k, v in pairs(l) do copy[k] = v end
				copy.type = t
				lists[#lists + 1] = copy
			end
		else
			lists[#lists + 1] = l
		end
	end
	lists[#lists + 1] = { type = "EQUAL", triangles = { { { 0, 1, 0 }, { -1, -1, 0 }, { 1, -1, 0 } } }, optional = false }
	sub.terrainAlignmentLists = lists
end

local function face(r)
	return { { r[1], r[2], 0 }, { r[3], r[2], 0 }, { r[3], r[4], 0 }, { r[1], r[4], 0 } }
end

-- column-major 4x4
local function transf(p)
	local c, s = math.cos(p.turn) * p.scale, math.sin(p.turn) * p.scale
	return { c, s, 0, 0, -s, c, 0, 0, 0, 0, p.scale, 0, p.x, p.y, 0, 1 }
end

-- as the modifier read it at load; while the feature is off, from the game
-- if this Lua state has api.res (not seen in a running game), else temperate
local function climateOf(cfg)
	if type(cfg.climate) == "string" then return cfg.climate end
	local ok, ref = pcall(function() return api.res.getBaseConfig().climate end)
	return (layout.climateOf(ok and ref or nil))
end

local function green(kind, climate)
	local sub = {
		models = {}, groundFaces = {}, colliders = {},
		tag = 1,
		-- empty, not absent: the build menu indexes every subconstruction's
		metadata = {},
		-- no laneLists here: the engine's aligning step asserts there are none
		alignToTerrain = true,
		maxSlope = 0.7, -- every vanilla field's value
		-- "leave the ground alone": an EQUAL without faces. An empty list
		-- would let the engine level the ground by itself.
		terrainAlignmentLists = { { type = "EQUAL", faces = {} } },
	}
	for i, p in ipairs(layout.plants(kind, climate)) do
		sub.models[i] = { id = layout.modelRef(p.id), transf = transf(p) }
	end
	for i, a in ipairs(layout.areas(kind)) do
		sub.groundFaces[i] = { face = face(a), modes = { { type = "FILL", key = GTEX[a.ground] } } }
	end
	-- as high and as deep as the vanilla building's own collider
	for i, b in ipairs(layout.blocks(kind)) do
		local points = {}
		for _, z in ipairs({ -2, 20 }) do
			for _, c in ipairs(face(b)) do points[#points + 1] = { c[1], c[2], z } end
		end
		sub.colliders[i] = { type = "POINT_CLOUD", params = { points = points } }
	end
	return sub
end

local function updateFn(captureParams, params)
	local kind = type(captureParams) == "table" and captureParams.kind or nil
	if not VANILLA[kind] then
		error("[AgeOfMobility] clean_maintenance: woodland updateScript params without a kind", 0)
	end
	local cfg = type(captureParams[MARKER]) == "table" and captureParams[MARKER] or {}
	local result = vanillaUpdateFn(kind)({}, params)
	for _, sub in ipairs(result.subconstructions) do
		absolutePaths(sub, VANILLA[kind].dir)
		scaleEmissions(sub, tonumber(cfg.emissions) or 1)
	end
	result.maintenanceCost = result.maintenanceCost * (tonumber(cfg.maintenance) or 1)
	result.snapPoint.transf[14] = result.snapPoint.transf[14] + layout.snapShift(kind)
	padWithoutRadius(result.subconstructions[1])
	result.subconstructions[#result.subconstructions + 1] = green(kind, climateOf(cfg))
	return result
end

function data()
	return {
		updateFn = updateFn,
		createTemplateFn = function() return {} end,
		-- for the tests
		lib = { MARKER = MARKER, reset = function() loaded = {} end },
	}
end
