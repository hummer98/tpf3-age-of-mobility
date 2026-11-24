-- vehicle_emissions' region check in the game script: the region decided
-- at load (era_and_region's rule on its setting and the config dict)
-- against era_and_region's recorded region (see the header of
-- vehicle_emissions.lua).
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"

local M = {}

-- updates of one worker between two looks (peek copies era's slice)
M.EVERY = 500

-- whether two regions have the same steps for every rule
function M.sameSteps(a, b)
	for _, rule in ipairs(model.STEPS) do
		local sa, sb = model.stepsOf(rule, a), model.stepsOf(rule, b)
		if #sa ~= #sb then return false end
		for i = 1, #sa do
			if sa[i].from ~= sb[i].from or sa[i].f ~= sb[i].f then return false end
		end
	end
	return true
end

-- The load-time region as the game script sees it: the same rule on the
-- same setting and the game's config dict (readConfigDict, nil when it
-- cannot be read: then nothing is compared).
function M.loadRegion(ctx)
	local cd = region.readConfigDict()
	local era = ctx.optionsOf and ctx.optionsOf("era_and_region") or nil
	local setting = type(era) == "table" and era.region or "auto"
	if cd == nil and not region.valid(setting) then return nil end
	return region.atLoad(era, cd)
end

-- A warning the first time the two differ in a save (and again if the
-- pair changes, or after they matched in between). Returns the text when
-- one was logged. The load-time region is worked out again here (the same
-- rule on getConfigDict), not read back from the load: a misread of the
-- dict at load alone is warned by the modifier itself (vehicle_emissions.lua
-- loadRegion), and a record made by an older build's misread shows up here.
function M.run(ctx)
	local slice = ctx.peek and ctx.peek("era_and_region")
	if type(slice) ~= "table" or not region.valid(slice.region) then return nil end
	local loaded, source = M.loadRegion(ctx)
	if not loaded then return nil end
	local recorded = region.current(slice)
	local same = M.sameSteps(recorded, loaded)
	-- (every EVERY updates only, so reading this small slice is cheap)
	local s = ctx.state:get()
	if ctx.state:broken() then return nil end
	if same then
		-- matched again: a later mismatch is warned again
		if s.warned ~= nil then
			s.warned = nil
			ctx.state:set(s)
		end
		return nil
	end
	local key = tostring(loaded) .. ">" .. tostring(recorded)
	if s.warned == key then return nil end
	local msg = "the vehicle values follow " .. tostring(loaded) .. " (decided at load from " .. tostring(source) ..
		") but the save records " .. tostring(recorded) .. " (changed in a running game, or recorded by an older build?): the values stay " ..
		tostring(loaded) .. ", the decade introductions follow " .. tostring(recorded)
	ctx.log.warn(msg)
	s.warned = key
	ctx.state:set(s)
	return msg
end

return M
