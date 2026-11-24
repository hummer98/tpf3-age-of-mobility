-- Age of Mobility era BGM, the 1990s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1990"),
		tracks = {
			{ name = "Age of Mobility - 1990s A", fileName = "era_1990_a.ogg" },
			{ name = "Age of Mobility - 1990s B", fileName = "era_1990_b.ogg" },
			{ name = "Age of Mobility - 1990s C", fileName = "era_1990_c.ogg" },
		},
		order = 109,
	}
end
