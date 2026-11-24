-- Strawberries (decision D-20261117-09, features/strawberries.lua): a
-- fresh raw cargo of its own, made only by the strawberry farm
-- (industries/strawberry_farm), one on the map, away from the towns that
-- want it. Not in any processing chain. Vanilla's fish.cargo is the model.
--
-- Provisional values (a prototype to see it work in game):
-- - deadline 450 s: half of meat's 900, the shortest of all (halved once
--   more, as beef was); cargo_freshness rewards it as any perishable
-- - price above fish (4 / 3.2): a rarer, dearer good (the experience
--   comes from its tier, features/strawberries/defs.lua)
-- - icon: from the UI design's draft, strawberries@2x.tga next to
--   this file, 48x48 like vanilla's; colour as the draft proposed
-- The name is the strings.json key of the feature's own text
-- (registry.stringKey("strawberries", "cargo_name")), as vanilla names its
-- cargo through _().
function data()
return
	{
		name = _("hummer_age_of_mobility_strawberries__s__cargo_name"),
		weightFactor = 1.0,
		order = 95,
		icon = "strawberries.tga",
		cargoClasses = { "UNIVERSAL", "GOODS" },
		-- the economy's cargoCategories key (strawberries.lua adds it at
		-- loadEconomy) and cargo_freshness's profile key
		category = "strawberries",
		-- every economy: without its category the cargo would be hidden
		-- where base's mod.script sets visibility by economy
		categoryList = {
			categories = {
				"temperate.eco",
				"dry.eco",
				"tropic.eco",
				"subarctic.eco",
			}
		},
		scriptRef = {
			fileName = "::/economy/cargotype.script@incomeFactors.constantFn",
			params = {
				initialPrice = 6,
				finalPrice = 4.8,
				decayRate = 0.01,
				decayMod = 0.1,
				decayStart = 100,
			}
		},
		-- strawberry red, apart from vegetables' teal, for the cargo views
		color = { 0.86, 0.21, 0.24 },
		loadSpeedFactor = 0.0625,
		timeToDeliverInSeconds = 450,
	}
end
