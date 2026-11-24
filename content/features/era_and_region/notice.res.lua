-- The notification type of era_and_region (era intros, region intro, region
-- switch). The game finds it by name: <this file without .lua>, with
-- .res -> .script for the GUI side (notification_util.tl).
function data()
	return {
		type = "notification",
		data = {
			guiType = "Info",
			-- the type's name in the notification settings: F.strings
			-- notice_label, i.e. registry.stringKey("era_and_region",
			-- "notice_label") (a res file loads no mod modules; the test
			-- checks the two agree)
			label = _("hummer_age_of_mobility_era_and_region__s__notice_label"),
			-- false: a new game must not start with these dismissed (the
			-- base game's stuck-vehicle type is, and never shows up)
			initiallyIgnoredType = false,
		},
	}
end
