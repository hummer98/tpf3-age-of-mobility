-- prosperity_xp's card in base's town window: a plugin of base's
-- TownEowExtensionPoint (gui/entity_window/town/town_eow.script.tl), where
-- base puts its own cards with orders 10 (level), 40 (district sizes), 70
-- (debug graph). 20 puts it right under the level, whose growth it is
-- about. A plugin, not a replacement: other mods' town cards stay.
function data()
	return {
		type = "react-plugin ::TownEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard",
			order = 20,
		},
	}
end
