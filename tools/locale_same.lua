-- Translations that may be the same as the English (tools/locale.lua
-- check): anything else equal to it is an error, a text copied over and
-- forgotten. A text without a word to translate (a number, "{1} km/h",
-- "x{1}") needs no line here. Keys without the "hummer_age_of_mobility_" at
-- their start. Give the reason beside a line you add.
return {
	-- a word that is spelled the same in one language: under its code
	-- (keys that are not names; add a language's own block here)
	de = {
		era_and_region__region_v4 = true, -- Japan
		era_and_region__s__region_japan = true, -- Japan
		aom_window__s__col_level = true, -- Level
		aom_window__s__col_step_level = true, -- Level
		aom_window__s__kind_bus = true, -- Bus
		aom_window__s__kind_tram = true, -- Tram
		aom_window__s__about_b8_r1 = true, -- Version
		aom_window__s__about_version_release = true, -- Version {1}
		industry_upgrades__s__card_title = true, -- Upgrades, the game's own word for them
		core__r__price_level_name_3 = true, -- Normal, the game's word for the setting
		industry_closure__s__notice_fail_what = true, -- "{2} in {1}": in is in
		aom_window__s__stats_line_tram = true, -- Tram
	},
	fr = {
		aom_window__s__col_trip_total = true, -- Total (min)
		era_and_region__region_v2 = true, -- Europe
		era_and_region__s__region_europe = true, -- Europe
		aom_window__s__about_b8_r1 = true, -- Version
		aom_window__s__about_version = true, -- Version {1} (build {2})
		aom_window__s__about_version_release = true, -- Version {1}
		aom_window__s__col_express_kmh = true, -- Express
		aom_window__s__col_step_boost = true, -- Production
		aom_window__s__hint_ok = true, -- OK
		aom_window__s__kind_bus = true, -- Bus
		aom_window__s__kind_train = true, -- Train
		aom_window__s__sources = true, -- Sources
		aom_window__s__stats_mode_air = true, -- Air
		aom_window__s__stats_mode_rail = true, -- Rail
		aom_window__s__stats_total = true, -- Total
		aom_window__s__tab_speed_r7_cond = true, -- Express
		clean_depot__s__param_name = true, -- Type
		clean_maintenance__s__param_name = true, -- Type
		industry_upgrades__s__storage_tip = true, -- Stocks
		industry_upgrades__s__step_boost_robots = true, -- Robotisation
		industry_upgrades__r__step_boost_6 = true, -- Robotisation
		express_fare__s__line_tier_express = true, -- Express
		cargo_freshness__s__card_minutes = true, -- {1} min
	},
	es = {
		aom_window__s__col_trip_total = true, -- Total (min)
		aom_window__s__stats_total = true, -- Total
		core__r__price_level_name_3 = true, -- Normal
		cargo_freshness__s__card_minutes = true, -- {1} min
	},
	it = {
		era_and_region__s__era_north_america_1950_button_tip = true, -- a book without an Italian title found
		aom_window__s__kind_tram = true, -- Tram
		cargo_freshness__s__card_minutes = true, -- {1} min
		aom_window__s__stats_line_tram = true, -- Tram
	},
	pt_BR = {
		aom_window__s__col_trip_total = true, -- Total (min)
		aom_window__s__extra_title = true, -- Extra!, a paper's extra edition in Portuguese too
		aom_window__s__stats_total = true, -- Total
		core__r__price_level_name_3 = true, -- Normal
		cargo_freshness__s__card_minutes = true, -- {1} min
	},
	nl = {
		aom_window__s__about_b14 = true, -- Credits
		aom_window__s__kind_bus = true, -- Bus
		aom_window__s__kind_tram = true, -- Tram
		aom_window__s__stats_col_subsidy = true, -- Subsidies
		aom_window__s__stats_mode_water = true, -- Water
		cargo_freshness__s__card_minutes = true, -- {1} min
		clean_depot__s__param_name = true, -- Type
		clean_maintenance__s__param_name = true, -- Type
		era_and_region__region_v4 = true, -- Japan
		era_and_region__s__region_japan = true, -- Japan
		industry_upgrades__s__card_title = true, -- Upgrades
		late_level_demands__step_name = true, -- Interval
		industry_closure__s__notice_fail_what = true, -- "{2} in {1}": in is in
		aom_window__s__stats_line_tram = true, -- Tram
		aom_window__s__stats_subsidy_extra = true, -- Plus subsidies: {1}
	},
	pl = {
		cargo_freshness__s__card_minutes = true, -- {1} min
	},
	-- keys (Lua patterns) any language may leave as the English
	patterns = {
		-- a vehicle's name: many are the maker's own ("Mercedes-Benz O303")
		"^aom_window__r__vehicle_",
	},
	-- names, the same in every language
	keys = {
		-- the mod's name, English in every language (published titles are)
		mod_name = true,
		aom_window__s__about_head = true,
		-- the window's title is a name too
		aom_window__s__window_title = true,
		-- the event about the container is named after the book, "The Box"
		aom_window__r__event_container_title = true,
		-- the locomotive's name, "Big Boy"
		era_and_region__s__era_north_america_1940_title = true,
		-- "Dieselgate", the scandal's name everywhere
		era_and_region__s__era_europe_2010_title = true,
		-- the mods and people thanked on the About page
		aom_window__s__about_b10_r1 = true,
		aom_window__s__about_b10_r2 = true,
		aom_window__s__about_b10_r3 = true,
		aom_window__s__about_b12_r2 = true,
		aom_window__s__about_b12_r3 = true,
		aom_window__s__about_b12_r4 = true,
	},
	-- one line of a longer text: true for every language, or { it = true }
	lines = {
		-- a mod and its authors, in about_b12_r5
		["Speed Limit Tool (Kamil, camzu98)"] = true,
		-- a new-vehicle line: "tram" and "diesel" are the Italian and Dutch
		-- words too
		["1970: Schöma Tm 2/2 (tram, diesel, 70 km/h)"] = { it = true, nl = true },
	},
}
