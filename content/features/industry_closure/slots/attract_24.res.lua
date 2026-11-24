-- Slot 24 of the industry attraction tab (attract_tool.lua: the
-- slots). Written by tools/attract_slots.lua; do not edit by hand.
function data()
	return {
		type = "construction_tool",
		data = {
			getDefinitionFn = { fileName = "hummer_age_of_mobility::/features/industry_closure/attract_tool.script@getDefinition", params = { slot = 24 } },
			isDisabledFn = { fileName = "hummer_age_of_mobility::/features/industry_closure/attract_tool.script@isDisabled", params = { slot = 24 } },
		},
	}
end
