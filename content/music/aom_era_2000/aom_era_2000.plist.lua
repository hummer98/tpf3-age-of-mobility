-- Age of Mobility era BGM, the 2000s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_2000"),
		tracks = {
			{ name = "Age of Mobility - 2000s A", fileName = "era_2000_a.ogg" },
			{ name = "Age of Mobility - 2000s B", fileName = "era_2000_b.ogg" },
			{ name = "Age of Mobility - 2000s C", fileName = "era_2000_c.ogg" },
		},
		order = 110,
	}
end
