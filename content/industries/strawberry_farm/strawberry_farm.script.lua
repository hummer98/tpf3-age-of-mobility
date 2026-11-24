-- updateScript of the strawberry farm (strawberry_farm.con): base's farm
-- update function, then its result's relative file names pointed at base's
-- farm. The farm's generated data names files next to itself
-- ("farm_sm.mdl", "f_particles.mdl", ...) and base files from base's root
-- ("/industries/shared/stock_lane_1.mdl"); run for a construction of this
-- mod, both would be looked up in this mod. The same fix as mod.io 6443475
-- Cargo Station Drag (resource_paths.lua): a name starting with "/" gets
-- "::" (base's root), a relative .mdl / .mtl / .gtex / .street_template
-- gets the farm's folder; names with "::" are left alone, and so is
-- anything else (model groups "*.grp" and plain keys are names, not files).
--
-- Self-contained on purpose (as buffer_green's script): it runs in the Lua
-- states that build constructions, where nothing of this mod has been
-- required yet.
local util = require "::/scripts/util.tl"

local FARM_SCRIPT = "::/industries/farm/farm.script@updateFn"
local FARM_DIR = "::/industries/farm/"

local function resource(path)
	if type(path) ~= "string" or path:find("::", 1, true) then return path end
	if path:sub(1, 1) == "/" then return "::" .. path end
	if path:match("%.mdl$") or path:match("%.mtl$") or path:match("%.gtex$") or path:match("%.street_template$") then
		return FARM_DIR .. path
	end
	return path
end

-- every string value and key of the result, in place; a table seen twice
-- (shared by reference) is done once
local function normalize(value, seen)
	if type(value) == "string" then return resource(value) end
	if type(value) ~= "table" then return value end
	seen = seen or {}
	if seen[value] then return value end
	seen[value] = true
	local entries = {}
	for k, v in pairs(value) do entries[#entries + 1] = { k = k, v = v } end
	for _, e in ipairs(entries) do
		local key = resource(e.k)
		local item = normalize(e.v, seen)
		if key ~= e.k then
			value[e.k] = nil
		end
		value[key] = item
	end
	return value
end

-- modules (the farm_field plots) are added after updateFn and run their
-- own base script, but what they add lands in the same result: fixed again
-- at the end, as Cargo Station Drag does
local function afterModules(result)
	local finish = result.terminateConstructionHook
	result.terminateConstructionHook = function()
		if finish then finish() end
		normalize(result)
	end
	return result
end

local function updateFn(captureParams, params)
	local result = util.useFn(FARM_SCRIPT)(captureParams, params)
	normalize(result)
	return afterModules(result)
end

function data()
	return {
		updateFn = updateFn,
		-- for the tests
		_resource = resource,
		_normalize = normalize,
		_afterModules = afterModules,
	}
end
