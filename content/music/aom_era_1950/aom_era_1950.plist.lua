-- Age of Mobility era BGM, the 1950s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1950"),
		tracks = {
			{ name = "Age of Mobility - 1950s A", fileName = "era_1950_a.ogg" },
			{ name = "Age of Mobility - 1950s B", fileName = "era_1950_b.ogg" },
			{ name = "Age of Mobility - 1950s C", fileName = "era_1950_c.ogg" },
		},
		order = 105,
	}
end
