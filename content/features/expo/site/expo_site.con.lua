-- The world's fair's hall (site.lua). Loaded whatever the settings and in a
-- released build too, so that a save with one always loads. No menuCategory:
-- only the build menu's item of our own offers it (expo_tool.res.lua).
--
-- The file's name is saved with the building: never to be renamed.
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local site = require "hummer_age_of_mobility::/features/expo/site/site.lua"

function data()
	return site.definition(kinds.byId.expo, _, {
		name = "hummer_age_of_mobility_expo__s__expo_place_name",
		desc = "hummer_age_of_mobility_expo__s__expo_place_desc",
		supply = "hummer_age_of_mobility_expo__s__any_supply",
	})
end
