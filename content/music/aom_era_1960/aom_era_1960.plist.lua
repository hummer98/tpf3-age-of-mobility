-- Age of Mobility era BGM, the 1960s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1960"),
		tracks = {
			{ name = "Age of Mobility - 1960s A", fileName = "era_1960_a.ogg" },
			{ name = "Age of Mobility - 1960s B", fileName = "era_1960_b.ogg" },
			{ name = "Age of Mobility - 1960s C", fileName = "era_1960_c.ogg" },
		},
		order = 106,
	}
end
