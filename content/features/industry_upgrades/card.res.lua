-- The upgrades' cards (pollution control, the boost, storage) in the
-- vanilla industry window: a plugin of its
-- extension point (gui/entity_window/industry/industry.tl), like Industry
-- Pollution Display (order 15) and Industry Upgrades' card (25). The
-- vanilla cards are 0 (notices), 10 (production rules), 20 (boosters), 30
-- (stocks), 40 (balance chart): 34 puts it after the stocks and before the
-- chart. It used to be 27 (above the stocks), but the AoM cards are tall and
-- pushed the vanilla stocks to the window's bottom (user, 2026-11-29).
function data()
	return {
		type = "react-plugin ::IndustryEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/industry_upgrades/card.script@UpgradesCard",
			order = 34,
		},
	}
end
