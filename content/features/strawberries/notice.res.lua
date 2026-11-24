-- The notification type of strawberries (the demand and the farm born, the
-- farm placed again). The game finds it by name: <this file without .lua>,
-- with .res -> .script for the GUI side (notification_util.tl), as
-- era_and_region's notice.
function data()
	return {
		type = "notification",
		data = {
			guiType = "Info",
			-- F.strings notice_label: registry.stringKey("strawberries",
			-- "notice_label") (a res file loads no mod modules; the test checks
			-- the two agree)
			label = _("hummer_age_of_mobility_strawberries__s__notice_label"),
			-- false: a new game must not start with these dismissed
			initiallyIgnoredType = false,
		},
	}
end
