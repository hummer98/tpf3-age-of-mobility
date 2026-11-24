-- The closure card: a plugin of the base industry window
-- (gui/entity_window/industry/industry.tl usePlugins(IndustryEowExtensionPoint)).
-- Base orders: 0 notification, 10 rules, 20 boosters, 30 stocks, 40 chart.
-- 29: where the UI design puts it (tone A, D-20261117-12): under the
-- upgrade cards (27: pollution control, then output boost and storage),
-- above the stocks.
function data()
	return {
		type = "react-plugin ::IndustryEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/industry_closure/panel.script@AoM_IndustryClosure",
			order = 29,
		},
	}
end
