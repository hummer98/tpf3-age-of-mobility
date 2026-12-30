-- The display variants' transformator: the states of a standing train,
-- always the same ones (variant.lua says why). A name the model has no
-- animation for does nothing: vanilla's train transformator, too, sends the
-- whole list to every vehicle.
local variant = (ug_require or require) "hummer_age_of_mobility::/features/heritage_train/display/variant.lua"

local function updateFn(_, params, output)
	local config = params.transformatorConfigParams
	for _, state in ipairs(variant.states(config and config[variant.PARAM])) do
		output:addAnimationState(state, -1, 0, false, false)
	end
end

function data()
	return { updateFn = updateFn }
end
