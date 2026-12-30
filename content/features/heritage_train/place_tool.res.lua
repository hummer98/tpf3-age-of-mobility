-- The build menu's item for the heritage train's display (place_tool.lua)
function data()
	return {
		type = "construction_tool",
		data = {
			getDefinitionFn = { fileName = "hummer_age_of_mobility::/features/heritage_train/place_tool.script@getDefinition" },
			isDisabledFn = { fileName = "hummer_age_of_mobility::/features/heritage_train/place_tool.script@isDisabled" },
		},
	}
end
