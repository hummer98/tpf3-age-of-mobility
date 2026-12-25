-- The attraction under way, as one line at the top of the town window it
-- is for (D-20261128-07, the UI design's 1, plan B): a plugin of base's
-- TownEowExtensionPoint at order 1, right under base's own notification
-- area (NotificationPlugin, order 0, where a subvention shows in purple),
-- above base's cards (the level, order 10). Empty in every other town.
function data()
	return {
		type = "react-plugin ::TownEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/industry_closure/town_banner.script@AoM_AttractTownBanner",
			order = 1,
		},
	}
end
