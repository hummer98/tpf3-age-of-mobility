-- The "Industry attraction" tab of the build menu's perks (the trophy
-- menu; decision D-20261118-11, UI design: a tab of its own), for the
-- processing works; raw industries go in vanilla's Prospecting tab
-- (D-20261119-07, attract_tool.lua). Its order puts it between vanilla's
-- prospecting (1000) and mechanics (10000).
-- The name is the feature's string attract_title:
-- registry.stringKey("industry_closure", "attract_title") (a res file
-- loads no mod modules; the test checks the two agree), the category and
-- order attract_tool.lua's. The icon: vanilla's prospecting icon with a
-- plus in place of the eye inside its magnifying glass (48x48, 8 bit grey,
-- as vanilla's category icons).
function data()
	return {
		type = "menu_category",
		data = {
			category = "hummer_aom_attraction",
			order = 2000,
			name = _("hummer_age_of_mobility_industry_closure__s__attract_title"),
			icon = resolve("attract_category.tga"),
			menu = "PERKS",
		},
	}
end
