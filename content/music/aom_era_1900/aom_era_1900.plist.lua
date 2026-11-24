-- Age of Mobility era BGM, the 1900s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1900"),
		tracks = {
			{ name = "Age of Mobility - 1900s A", fileName = "era_1900_a.ogg" },
			{ name = "Age of Mobility - 1900s B", fileName = "era_1900_b.ogg" },
			{ name = "Age of Mobility - 1900s C", fileName = "era_1900_c.ogg" },
		},
		order = 100,
	}
end
