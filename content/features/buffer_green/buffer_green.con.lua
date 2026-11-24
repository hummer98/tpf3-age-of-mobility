-- The buffer green, retired (decision D-20261119-02; green.script.lua has
-- why). Kept only so that a save holding one still loads: it has no menu
-- entry and no year, so it cannot be built (a construction without a
-- menuCategory is not offered, construction_react_util.tl:1001-1003).
function data()
	return {
		description = {
			name = "Buffer green",
			description = "A small park that takes pollution out of the air around it.",
			icon = "::/assets/vegetation/trees/brleaf_01/brleaf_01.tga",
			lockedIcon = "::/assets/vegetation/trees/brleaf_01/brleaf_01.tga",
			previewIcon = "::/assets/vegetation/trees/brleaf_01/brleaf_01.tga",
		},
		categoryList = {
			categories = {
				"temperate.eco",
				"dry.eco",
				"tropic.eco",
				"subarctic.eco",
			},
		},
		availability = {},
		soundConfig = {
			builderAudioRes = "::/gui/construction/sound/buildoze_construction_small.builder_audio",
		},
		costsYearProgression = true,
		order = 1310,
		-- the key the built greens carry, so one rebuilt keeps its size
		params = {
			{
				key = "hummer_aom_green_size",
				name = "Size",
				values = { "Small", "Medium", "Large" },
				uiType = "Button",
				defaultIndex = 1,
			},
		},
		updateScript = {
			fileName = "hummer_age_of_mobility::/features/buffer_green/green.script@updateFn",
			params = {},
		},
	}
end
