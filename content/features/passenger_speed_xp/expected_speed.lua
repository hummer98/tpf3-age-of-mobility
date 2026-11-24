-- The era's expected public transport speed (km/h), per region, decade and
-- class: town = a trip inside one town (arrival tier 0), intercity = a trip
-- from another town (tier 1/2). A designed table, not a formula: road
-- limits and car speeds were a reference when it was drawn up, not its
-- source (decision D-20261116-30). Its shape follows the decisions behind it:
--   - one value per decade, shown with the era introduction (D-20261115-36)
--   - regions reach the same ceiling at different times (D-20261116-28,
--     D-20261116-36): North America first, then Europe, then Japan
--   - intercity stops rising once motorways are commonplace: North America
--     1970, Europe 1980, Japan 1990 (D-20261116-33), in decade steps before
--     that (D-20261116-37)
--   - in town it stops at the town-road ceiling: fast travel inside a
--     built-up area is neither possible nor wanted (D-20261116-38); North
--     America 1950, Europe 1960, Japan 1970
-- Copied from the expected speed table's draft, made and explained outside
-- the mod (2026-11-16): the game cannot read files outside the mod. The
-- test compares the two when AOM_SPEED_TABLE_DRAFT names that file.
return {
	northAmerica = {
		[1900] = { town = 1.4, intercity = 2.4 },
		[1910] = { town = 1.8, intercity = 3.1 },
		[1920] = { town = 2.5, intercity = 4.3 },
		[1930] = { town = 3.3, intercity = 5.7 },
		[1940] = { town = 3.8, intercity = 7.1 },
		[1950] = { town = 4.2, intercity = 9.9 },
		[1960] = { town = 4.2, intercity = 12.5 },
		[1970] = { town = 4.2, intercity = 15.0 },
		[1980] = { town = 4.2, intercity = 15.0 },
		[1990] = { town = 4.2, intercity = 15.0 },
		[2000] = { town = 4.2, intercity = 15.0 },
		[2010] = { town = 4.2, intercity = 15.0 },
		[2020] = { town = 4.2, intercity = 15.0 },
		[2030] = { town = 4.2, intercity = 15.0 },
		[2040] = { town = 4.2, intercity = 15.0 },
		[2050] = { town = 4.2, intercity = 15.0 },
	},
	europe = {
		[1900] = { town = 1.4, intercity = 2.4 },
		[1910] = { town = 1.7, intercity = 2.9 },
		[1920] = { town = 2.1, intercity = 3.6 },
		[1930] = { town = 2.5, intercity = 4.3 },
		[1940] = { town = 3.3, intercity = 7.1 },
		[1950] = { town = 3.8, intercity = 7.9 },
		[1960] = { town = 4.2, intercity = 10.4 },
		[1970] = { town = 4.2, intercity = 12.8 },
		[1980] = { town = 4.2, intercity = 15.0 },
		[1990] = { town = 4.2, intercity = 15.0 },
		[2000] = { town = 4.2, intercity = 15.0 },
		[2010] = { town = 4.2, intercity = 15.0 },
		[2020] = { town = 4.2, intercity = 15.0 },
		[2030] = { town = 4.2, intercity = 15.0 },
		[2040] = { town = 4.2, intercity = 15.0 },
		[2050] = { town = 4.2, intercity = 15.0 },
	},
	japan = {
		[1900] = { town = 1.4, intercity = 2.4 },
		[1910] = { town = 1.5, intercity = 2.6 },
		[1920] = { town = 1.7, intercity = 2.9 },
		[1930] = { town = 2.1, intercity = 3.6 },
		[1940] = { town = 2.5, intercity = 4.3 },
		[1950] = { town = 3.3, intercity = 6.4 },
		[1960] = { town = 3.8, intercity = 7.9 },
		[1970] = { town = 4.2, intercity = 10.4 },
		[1980] = { town = 4.2, intercity = 12.8 },
		[1990] = { town = 4.2, intercity = 15.0 },
		[2000] = { town = 4.2, intercity = 15.0 },
		[2010] = { town = 4.2, intercity = 15.0 },
		[2020] = { town = 4.2, intercity = 15.0 },
		[2030] = { town = 4.2, intercity = 15.0 },
		[2040] = { town = 4.2, intercity = 15.0 },
		[2050] = { town = 4.2, intercity = 15.0 },
	},
}
