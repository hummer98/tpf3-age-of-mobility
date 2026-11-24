-- Loads rows.script.lua into the GUI when the game starts: its prepare
-- keeps the upgrades' booster rules out of vanilla's "Boosters" card and
-- production boost (booster_rows.lua, D-20261119-01) without replacing a
-- base file.
function data()
	return {
		type = "react-replacement-config",
		data = {
			filePath = "hummer_age_of_mobility::/features/industry_upgrades/rows.script",
			doReplaceFn = "prepare",
		},
	}
end
