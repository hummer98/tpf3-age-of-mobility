-- The parts of a consist as vehicle_aging reads them, apart from the
-- feature file: the GUI's react state reads them too (age_display.lua,
-- wrapping vanilla's vehicle_util), and must not load the feature's bill,
-- journal and text cores for it. Only core/engine.lua and
-- vehicle_lifespans/model.lua, which require nothing.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local lifespansModel = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"

local M = {}

local function field(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

-- base's stand-ins for models missing from the game (a vehicle of a mod
-- no longer installed): ::/placeholders/missing_*.mdl, lifespan 1 s (rail,
-- tram, water) or 1e6 / 1e7 s (road, air). The same test as
-- vehicle_lifespans, which leaves them alone at load.
local isPlaceholder = lifespansModel.isPlaceholder

local UNKNOWN = "?"

-- A reader with its own caches (model id -> value; false: none). Models do
-- not change while the game runs; each Lua state (worker, GUI, react) and
-- each reader of it builds its own, as the feature file's locals were per
-- worker before.
function M.new()
	local R = {}
	local raws, names, powereds = {}, {}, {}

	-- the model's lifespan in game ms as vanilla reads it
	-- (vehicle_util.getLifespan: lifespan * 1000 against game ms), 0
	-- included; nil when it cannot be read
	function R.rawLifespanMs(modelId)
		if modelId == nil then return nil end
		local c = raws[modelId]
		if c ~= nil then return c or nil end
		local ok, v = pcall(function() return api.res.modelRep.get(modelId).metadata.maintenance.lifespan end)
		v = ok and tonumber(v) or nil
		local ms = v and v * 1000 or false
		raws[modelId] = ms
		return ms or nil
	end

	-- the lifespan in game ms, nil for none (0) or unreadable
	function R.lifespanMs(modelId)
		local ms = R.rawLifespanMs(modelId)
		return ms and ms > 0 and ms or nil
	end

	-- model id -> file name (nil: unreadable): placeholders and the
	-- measuring lines
	function R.modelName(modelId)
		if modelId == nil then return nil end
		local c = names[modelId]
		if c ~= nil then return c or nil end
		local ok, n = pcall(function() return api.res.modelRep.getName(modelId) end)
		n = ok and type(n) == "string" and n or false
		names[modelId] = n
		return n or nil
	end

	-- The lifespan a part ages by: none for a placeholder (the
	-- coordinator's decision 2026-11-16: a removed mod's vehicle got the
	-- full ageing from its stand-in's 1 s, which is not the player's
	-- doing), so it is left out of the consist's factor like a model
	-- without a lifespan: no surcharge and no scale from it, and a vehicle
	-- of placeholders only has factor 0 (an entry sent before is taken
	-- out). A model whose name cannot be read is taken as a real one: it
	-- ages by its lifespan.
	function R.ageLifespanMs(modelId)
		if isPlaceholder(R.modelName(modelId)) then return nil end
		return R.lifespanMs(modelId)
	end

	-- Powered (true, false; nil when not readable): lifespansModel.poweredOf
	-- (the reading of vehicle_emissions/apply.lua rowFromMetadata and of
	-- vanilla's vehicle store, gui line_vehicle_mgmt/vehicle_store_util.tl,
	-- which sums landVehicle.engines[1].power), shared with
	-- vehicle_lifespans. A land model without any engine list counts as
	-- unpowered here. nil: the model gone, no vehicle part, or a list whose
	-- length cannot be taken. Unknown, a part makes the consist fall back to
	-- all its parts (model.agingParts): the consist still ages, its wagons
	-- by the rail years too (vehicle_lifespans).
	function R.poweredOf(modelId)
		if modelId == nil then return nil end
		local c = powereds[modelId]
		if c ~= nil then
			if c == UNKNOWN then return nil end
			return c
		end
		local ok, md = pcall(function() return api.res.modelRep.get(modelId).metadata end)
		local p = nil
		if ok and md ~= nil then p = lifespansModel.poweredOf(md) end
		if p == nil then powereds[modelId] = UNKNOWN else powereds[modelId] = p end
		return p
	end

	-- { { purchase, lifespan, rawLifespan, powered, state, model } ... } of
	-- a TRANSPORT_VEHICLE (lifespan: the one it ages by, rawLifespan: the
	-- model's, for vanilla's rule in model.vanillaPart)
	function R.partsOf(tv)
		local list = engine.vec(field(field(tv, "transportVehicleConfig"), "vehicles"))
		local out = {}
		for i = 1, engine.maxn(list) do
			local v = list[i]
			if v ~= nil then
				local id = field(field(v, "part"), "modelId")
				out[#out + 1] = {
					purchase = tonumber(field(v, "purchaseTime")),
					lifespan = R.ageLifespanMs(id),
					rawLifespan = R.rawLifespanMs(id),
					powered = R.poweredOf(id),
					state = tonumber(field(v, "maintenanceState")),
					model = id,
				}
			end
		end
		return out
	end

	return R
end

return M
