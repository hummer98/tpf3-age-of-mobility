-- strawberries' prototype card: a plugin of the base town window
-- (gui/entity_window/town/town.tl usePlugins(TownEowExtensionPoint)); 95
-- puts it after industry_closure's attraction card (90). A plugin, not a
-- replacement: other mods' town cards stay.
function data()
	return {
		type = "react-plugin ::TownEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/strawberries/town.script@AoM_StrawberriesTown",
			order = 95,
		},
	}
end
