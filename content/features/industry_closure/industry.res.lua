-- The closure card: a plugin of the base industry window
-- (gui/entity_window/industry/industry.tl usePlugins(IndustryEowExtensionPoint)).
-- Base orders: 0 notification, 10 rules, 20 boosters, 30 stocks, 40 chart.
-- 36: under the upgrade cards (34: pollution control, then output boost and
-- storage), after the vanilla stocks and before the chart (user, 2026-11-29:
-- the AoM cards above the stocks pushed them to the window's bottom).
function data()
	return {
		type = "react-plugin ::IndustryEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/industry_closure/panel.script@AoM_IndustryClosure",
			order = 36,
		},
	}
end
