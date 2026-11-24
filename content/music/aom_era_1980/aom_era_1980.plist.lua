-- Age of Mobility era BGM, the 1980s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1980"),
		tracks = {
			{ name = "Age of Mobility - 1980s A", fileName = "era_1980_a.ogg" },
			{ name = "Age of Mobility - 1980s B", fileName = "era_1980_b.ogg" },
			{ name = "Age of Mobility - 1980s C", fileName = "era_1980_c.ogg" },
		},
		order = 108,
	}
end
