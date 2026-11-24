-- Age of Mobility era BGM, the 1910s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1910"),
		tracks = {
			{ name = "Age of Mobility - 1910s A", fileName = "era_1910_a.ogg" },
			{ name = "Age of Mobility - 1910s B", fileName = "era_1910_b.ogg" },
			{ name = "Age of Mobility - 1910s C", fileName = "era_1910_c.ogg" },
		},
		order = 101,
	}
end
