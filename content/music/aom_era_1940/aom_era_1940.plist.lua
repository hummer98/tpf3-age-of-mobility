-- Age of Mobility era BGM, the 1940s: era_bgm switches to this playlist when
-- the game enters the decade. The track label in game comes from the ogg's
-- ARTIST / TITLE tags, not from the names here.
function data()
	return {
		name = _("hummer_age_of_mobility_era_bgm__s__playlist_1940"),
		tracks = {
			{ name = "Age of Mobility - 1940s A", fileName = "era_1940_a.ogg" },
			{ name = "Age of Mobility - 1940s B", fileName = "era_1940_b.ogg" },
			{ name = "Age of Mobility - 1940s C", fileName = "era_1940_c.ogg" },
		},
		order = 104,
	}
end
