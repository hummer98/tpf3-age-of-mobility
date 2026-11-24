-- Age of Mobility era BGM, the 2020s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_2020"),
		tracks = {
			{ name = "Age of Mobility - 2020s A", fileName = "era_2020_a.ogg" },
			{ name = "Age of Mobility - 2020s B", fileName = "era_2020_b.ogg" },
			{ name = "Age of Mobility - 2020s C", fileName = "era_2020_c.ogg" },
		},
		order = 112,
	}
end
