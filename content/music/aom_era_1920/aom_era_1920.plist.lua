-- Age of Mobility era BGM, the 1920s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1920"),
		tracks = {
			{ name = "Age of Mobility - 1920s A", fileName = "era_1920_a.ogg" },
			{ name = "Age of Mobility - 1920s B", fileName = "era_1920_b.ogg" },
			{ name = "Age of Mobility - 1920s C", fileName = "era_1920_c.ogg" },
		},
		order = 102,
	}
end
