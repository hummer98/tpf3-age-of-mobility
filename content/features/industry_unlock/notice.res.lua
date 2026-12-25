-- The notification type of industry_unlock (a cargo unlocked by the town
-- pyramid). The game finds it by name: <this file without .lua>, with
-- .res -> .script for the GUI side (notification_util.tl), as strawberries'.
function data()
	return {
		type = "notification",
		data = {
			guiType = "Info",
			-- F.strings notice_label: registry.stringKey("industry_unlock",
			-- "notice_label") (a res file loads no mod modules; the test checks
			-- the two agree)
			label = _("hummer_age_of_mobility_industry_unlock__s__notice_label"),
			-- false: a new game must not start with these dismissed
			initiallyIgnoredType = false,
		},
	}
end
