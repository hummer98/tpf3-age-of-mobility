-- isDisabledFn target of the industry greenify tool (greenify_off.lua).
-- construction_react_util asks this before calling the tool's
-- getDefinitionFn; true keeps the tool out of the company rewards list and
-- the build menu, which are both built from that definition.
function data()
	return {
		isDisabled = function(_resName, _repository, _params)
			return true
		end,
	}
end
