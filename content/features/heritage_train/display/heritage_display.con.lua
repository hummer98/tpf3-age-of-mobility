-- The heritage train's display: the train the player kept, on a piece of
-- track (heritage_display.script.lua). Loaded whatever the settings, so that
-- a save with one always loads. No template and no menuCategory: the build
-- menu does not offer it (construction_react_util.tl).
--
-- Its name and description are the feature's (F.strings), as the strawberry
-- farm's: in the player's language when the game reads this file.
--
-- The file's name is saved with the building: never to be renamed.
function data()
	return {
		description = {
			name = _("hummer_age_of_mobility_heritage_train__s__place_name"),
			description = _("hummer_age_of_mobility_heritage_train__s__place_desc"),
			icon = "::/vehicle/train/mogul_2_6_0/icons/mogul_2_6_0_store.tga",
			previewIcon = "::/vehicle/train/mogul_2_6_0/icons/mogul_2_6_0_store.tga",
		},
		availability = {},
		autoRemovable = false,
		order = 9000,
		-- as the headquarters: here for its description, in the updateFn's
		-- result for the town's experience
		metadata = { town_growth = { xpIncrease = 0.05 } },
		updateScript = {
			fileName = "hummer_age_of_mobility::/features/heritage_train/display/heritage_display.script@updateFn",
			params = {}, -- variants.lua puts vehicles in at load
		},
		soundConfig = {
			builderAudioRes = "::/gui/construction/sound/buildoze_construction_small.builder_audio",
		},
	}
end
