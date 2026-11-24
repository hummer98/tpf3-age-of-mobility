-- Age of Mobility era BGM, the 2010s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_2010"),
		tracks = {
			{ name = "Age of Mobility - 2010s A", fileName = "era_2010_a.ogg" },
			{ name = "Age of Mobility - 2010s B", fileName = "era_2010_b.ogg" },
			{ name = "Age of Mobility - 2010s C", fileName = "era_2010_c.ogg" },
		},
		order = 111,
	}
end
