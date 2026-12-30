-- The build menu's item for the international games' stadium (place_tool.lua)
function data()
	return {
		type = "construction_tool",
		data = {
			getDefinitionFn = { fileName = "hummer_age_of_mobility::/features/expo/place_tool.script@getDefinition", params = { kind = "games" } },
			isDisabledFn = { fileName = "hummer_age_of_mobility::/features/expo/place_tool.script@isDisabled", params = { kind = "games" } },
		},
	}
end
