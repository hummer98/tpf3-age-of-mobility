-- Age of Mobility era BGM, the 1970s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1970"),
		tracks = {
			{ name = "Age of Mobility - 1970s A", fileName = "era_1970_a.ogg" },
			{ name = "Age of Mobility - 1970s B", fileName = "era_1970_b.ogg" },
			{ name = "Age of Mobility - 1970s C", fileName = "era_1970_c.ogg" },
		},
		order = 107,
	}
end
