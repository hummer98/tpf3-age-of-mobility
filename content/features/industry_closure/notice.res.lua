-- The notification type of an attraction's outcome (built, no place, not
-- enough money, the wait, not built). The game finds it by name: <this
-- file without .lua>, with .res -> .script for the GUI side
-- (notification_util.tl), as strawberries' notice.
function data()
	return {
		type = "notification",
		data = {
			guiType = "Info",
			-- F.strings notice_label: registry.stringKey("industry_closure",
			-- "notice_label") (a res file loads no mod modules; the test checks
			-- the two agree)
			label = _("hummer_age_of_mobility_industry_closure__s__notice_label"),
			-- false: a new game must not start with these dismissed (the
			-- player asked for it and waits for the answer)
			initiallyIgnoredType = false,
		},
	}
end
