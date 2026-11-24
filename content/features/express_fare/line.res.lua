-- The express fare card in the line window: a plugin of base's
-- LineEowExtensionPoint (gui/entity_window/line/line_eow.script.tl), like
-- Auto Assign Terminals and UI Overhaul's line card, so it sits alongside
-- theirs. Order 25: below vanilla's basics (20), above the transported
-- graph (30); UI Overhaul's card is 55. Player lines only (vanilla's own
-- condition).
function data()
	return {
		type = "react-plugin ::LineEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/express_fare/line.script@AoM_ExpressFareLine",
			condition = "::/gui/entity_window/line/line_eow.script@conditionPlayerOwned",
			order = 25,
		},
	}
end
