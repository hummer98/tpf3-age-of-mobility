-- generated from base 40444 economy.zip (*.eco.lua run through placementparamsutil): per climate, each type's tags and distanceWeights
return {
	all = {
		brewery = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_GRAIN", "INPUT_GLASS" },
		},
		bricks_works = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_CLAY" },
		},
		cement_plant = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_STONE" },
		},
		chemical_plant = {
			distanceWeights = {
				INPUT_DYES = 1,
				INPUT_FERTILIZER = -1,
				INPUT_PLASTIC = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CHEMICALS" },
		},
		clay_pit = {
			distanceWeights = {
				INPUT_CLAY = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_CLAY" },
		},
		coal_mine = {
			distanceWeights = {
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_COAL" },
		},
		cotton_farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_WOOL" },
		},
		farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_GRAIN", "OUTPUT_VEGETABLES" },
		},
		fishing_grounds = {
			distanceWeights = {
				INPUT_FISH = -1,
				TOWN = 1,
			},
			tags = { "OUTPUT_FISH" },
		},
		food_factory = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_FISH", "INPUT_MEAT", "INPUT_SHEET_METAL" },
		},
		forest = {
			distanceWeights = {
				INPUT_LOGS = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_LOGS" },
		},
		furniture_factory = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PLANKS", "INPUT_GLASS" },
		},
		glass_works = {
			distanceWeights = {
				INPUT_GLASS = 1,
				TOWN = -1,
			},
			tags = { "INPUT_SAND" },
		},
		iron_ore_mine = {
			distanceWeights = {
				INPUT_IRON_ORE = 0.5,
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_IRON_ORE" },
		},
		livestock_farm = {
			distanceWeights = {
				INPUT_MEAT = 1,
				INPUT_WOOL = 1,
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_GRAIN", "TYPE_RAW" },
		},
		machine_factory = {
			distanceWeights = {
				INPUT_MACHINES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_STEEL", "INPUT_PLASTIC" },
		},
		oil_platform = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
			},
			tags = { "INPUT_TOOLS", "OUTPUT_CRUDE_OIL" },
		},
		oil_refinery = {
			distanceWeights = {
				INPUT_CHEMICALS = 1,
				INPUT_FUEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CRUDE_OIL" },
		},
		oil_well = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_CRUDE_OIL" },
		},
		paper_mill = {
			distanceWeights = {
				INPUT_PAPER = 1,
				TOWN = 0,
			},
			tags = { "INPUT_SAWDUST" },
		},
		printing_press = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PAPER", "INPUT_DYES" },
		},
		quarry = {
			distanceWeights = {
				INPUT_STONE = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_STONE" },
		},
		rubber_farm = {
			distanceWeights = {
				INPUT_RUBBER = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_RUBBER" },
		},
		sand_excavator = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = 0,
			},
			tags = { "INPUT_MACHINES", "OUTPUT_SAND" },
		},
		sand_pit = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_SAND" },
		},
		saw_mill = {
			distanceWeights = {
				INPUT_PLANKS = 1,
				INPUT_SAWDUST = 1,
				TOWN = 0,
			},
			tags = { "INPUT_LOGS" },
		},
		steel_mill = {
			distanceWeights = {
				INPUT_SHEET_METAL = 1,
				INPUT_STEEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_IRON_ORE", "INPUT_COAL" },
		},
		textile_factory = {
			distanceWeights = {
				TOWN = 0,
			},
			tags = { "INPUT_FABRIC", "INPUT_DYES" },
		},
		tire_factory = {
			distanceWeights = {
				INPUT_TIRES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_RUBBER" },
		},
		tool_factory = {
			distanceWeights = {
				INPUT_TOOLS = -1,
				TOWN = 0,
			},
			tags = { "INPUT_PLANKS", "INPUT_PLASTIC" },
		},
		vehicle_factory = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_TIRES", "INPUT_SHEET_METAL", "INPUT_MACHINES" },
		},
		weaving_mill = {
			distanceWeights = {
				INPUT_FABRIC = 1,
				TOWN = 0,
			},
			tags = { "INPUT_WOOL" },
		},
	},
	dry = {
		brewery = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_GRAIN", "INPUT_GLASS" },
		},
		bricks_works = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_CLAY" },
		},
		chemical_plant = {
			distanceWeights = {
				INPUT_DYES = 1,
				INPUT_FERTILIZER = -1,
				INPUT_PLASTIC = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CHEMICALS" },
		},
		clay_pit = {
			distanceWeights = {
				INPUT_CLAY = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_CLAY" },
		},
		coal_mine = {
			distanceWeights = {
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_COAL" },
		},
		farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_GRAIN", "OUTPUT_VEGETABLES" },
		},
		food_factory = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_FISH", "INPUT_MEAT", "INPUT_SHEET_METAL" },
		},
		forest = {
			distanceWeights = {
				INPUT_LOGS = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_LOGS" },
		},
		furniture_factory = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PLANKS", "INPUT_GLASS" },
		},
		glass_works = {
			distanceWeights = {
				INPUT_GLASS = 1,
				TOWN = -1,
			},
			tags = { "INPUT_SAND" },
		},
		iron_ore_mine = {
			distanceWeights = {
				INPUT_IRON_ORE = 0.5,
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_IRON_ORE" },
		},
		livestock_farm = {
			distanceWeights = {
				INPUT_MEAT = 1,
				INPUT_WOOL = 1,
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_GRAIN", "TYPE_RAW" },
		},
		machine_factory = {
			distanceWeights = {
				INPUT_MACHINES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_STEEL", "INPUT_PLASTIC" },
		},
		oil_platform = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
			},
			tags = { "INPUT_TOOLS", "OUTPUT_CRUDE_OIL" },
		},
		oil_refinery = {
			distanceWeights = {
				INPUT_CHEMICALS = 1,
				INPUT_FUEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CRUDE_OIL" },
		},
		oil_well = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_CRUDE_OIL" },
		},
		quarry = {
			distanceWeights = {
				INPUT_STONE = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_STONE" },
		},
		sand_pit = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_SAND" },
		},
		saw_mill = {
			distanceWeights = {
				INPUT_PLANKS = 1,
				INPUT_SAWDUST = 1,
				TOWN = 0,
			},
			tags = { "INPUT_LOGS" },
		},
		steel_mill = {
			distanceWeights = {
				INPUT_SHEET_METAL = 1,
				INPUT_STEEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_IRON_ORE", "INPUT_COAL" },
		},
		textile_factory = {
			distanceWeights = {
				TOWN = 0,
			},
			tags = { "INPUT_FABRIC", "INPUT_DYES" },
		},
		tool_factory = {
			distanceWeights = {
				INPUT_TOOLS = -1,
				TOWN = 0,
			},
			tags = { "INPUT_PLANKS", "INPUT_PLASTIC" },
		},
		vehicle_factory = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_TIRES", "INPUT_SHEET_METAL", "INPUT_MACHINES" },
		},
		weaving_mill = {
			distanceWeights = {
				INPUT_FABRIC = 1,
				TOWN = 0,
			},
			tags = { "INPUT_WOOL" },
		},
	},
	subarctic = {
		brewery = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_GRAIN", "INPUT_GLASS" },
		},
		cement_plant = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_STONE" },
		},
		chemical_plant = {
			distanceWeights = {
				INPUT_DYES = 1,
				INPUT_FERTILIZER = -1,
				INPUT_PLASTIC = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CHEMICALS" },
		},
		coal_mine = {
			distanceWeights = {
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_COAL" },
		},
		farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_GRAIN" },
		},
		fishing_grounds = {
			distanceWeights = {
				INPUT_FISH = -1,
				TOWN = 1,
			},
			tags = { "OUTPUT_FISH" },
		},
		food_factory = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_FISH", "INPUT_MEAT", "INPUT_SHEET_METAL" },
		},
		forest = {
			distanceWeights = {
				INPUT_LOGS = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_LOGS" },
		},
		furniture_factory = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PLANKS", "INPUT_GLASS" },
		},
		glass_works = {
			distanceWeights = {
				INPUT_GLASS = 1,
				TOWN = -1,
			},
			tags = { "INPUT_SAND" },
		},
		iron_ore_mine = {
			distanceWeights = {
				INPUT_IRON_ORE = 0.5,
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_IRON_ORE" },
		},
		livestock_farm = {
			distanceWeights = {
				INPUT_MEAT = 1,
				INPUT_WOOL = 1,
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_GRAIN", "TYPE_RAW" },
		},
		machine_factory = {
			distanceWeights = {
				INPUT_MACHINES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_STEEL", "INPUT_PLASTIC" },
		},
		oil_platform = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
			},
			tags = { "INPUT_TOOLS", "OUTPUT_CRUDE_OIL" },
		},
		oil_refinery = {
			distanceWeights = {
				INPUT_CHEMICALS = 1,
				INPUT_FUEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CRUDE_OIL" },
		},
		oil_well = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_CRUDE_OIL" },
		},
		paper_mill = {
			distanceWeights = {
				INPUT_PAPER = 1,
				TOWN = 0,
			},
			tags = { "INPUT_SAWDUST" },
		},
		printing_press = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PAPER", "INPUT_DYES" },
		},
		quarry = {
			distanceWeights = {
				INPUT_STONE = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_STONE" },
		},
		sand_excavator = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = 0,
			},
			tags = { "INPUT_MACHINES", "OUTPUT_SAND" },
		},
		sand_pit = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_SAND" },
		},
		saw_mill = {
			distanceWeights = {
				INPUT_PLANKS = 1,
				INPUT_SAWDUST = 1,
				TOWN = 0,
			},
			tags = { "INPUT_LOGS" },
		},
		steel_mill = {
			distanceWeights = {
				INPUT_SHEET_METAL = 1,
				INPUT_STEEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_IRON_ORE", "INPUT_COAL" },
		},
		textile_factory = {
			distanceWeights = {
				TOWN = 0,
			},
			tags = { "INPUT_FABRIC", "INPUT_DYES" },
		},
		tool_factory = {
			distanceWeights = {
				INPUT_TOOLS = -1,
				TOWN = 0,
			},
			tags = { "INPUT_PLANKS", "INPUT_PLASTIC" },
		},
		vehicle_factory = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_TIRES", "INPUT_SHEET_METAL", "INPUT_MACHINES" },
		},
		weaving_mill = {
			distanceWeights = {
				INPUT_FABRIC = 1,
				TOWN = 0,
			},
			tags = { "INPUT_WOOL" },
		},
	},
	temperate = {
		brewery = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_GRAIN", "INPUT_GLASS" },
		},
		bricks_works = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_CLAY" },
		},
		chemical_plant = {
			distanceWeights = {
				INPUT_DYES = 1,
				INPUT_FERTILIZER = -1,
				INPUT_PLASTIC = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CHEMICALS" },
		},
		clay_pit = {
			distanceWeights = {
				INPUT_CLAY = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_CLAY" },
		},
		coal_mine = {
			distanceWeights = {
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_COAL" },
		},
		cotton_farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_WOOL" },
		},
		farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_GRAIN", "OUTPUT_VEGETABLES" },
		},
		fishing_grounds = {
			distanceWeights = {
				INPUT_FISH = -1,
				TOWN = 1,
			},
			tags = { "OUTPUT_FISH" },
		},
		food_factory = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_FISH", "INPUT_MEAT", "INPUT_SHEET_METAL" },
		},
		forest = {
			distanceWeights = {
				INPUT_LOGS = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_LOGS" },
		},
		furniture_factory = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PLANKS", "INPUT_GLASS" },
		},
		glass_works = {
			distanceWeights = {
				INPUT_GLASS = 1,
				TOWN = -1,
			},
			tags = { "INPUT_SAND" },
		},
		iron_ore_mine = {
			distanceWeights = {
				INPUT_IRON_ORE = 0.5,
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_IRON_ORE" },
		},
		livestock_farm = {
			distanceWeights = {
				INPUT_MEAT = 1,
				INPUT_WOOL = 1,
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_GRAIN", "TYPE_RAW" },
		},
		machine_factory = {
			distanceWeights = {
				INPUT_MACHINES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_STEEL", "INPUT_PLASTIC" },
		},
		oil_platform = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
			},
			tags = { "INPUT_TOOLS", "OUTPUT_CRUDE_OIL" },
		},
		oil_refinery = {
			distanceWeights = {
				INPUT_CHEMICALS = 1,
				INPUT_FUEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CRUDE_OIL" },
		},
		oil_well = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_CRUDE_OIL" },
		},
		quarry = {
			distanceWeights = {
				INPUT_STONE = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_STONE" },
		},
		sand_excavator = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = 0,
			},
			tags = { "INPUT_MACHINES", "OUTPUT_SAND" },
		},
		sand_pit = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_SAND" },
		},
		saw_mill = {
			distanceWeights = {
				INPUT_PLANKS = 1,
				INPUT_SAWDUST = 1,
				TOWN = 0,
			},
			tags = { "INPUT_LOGS" },
		},
		steel_mill = {
			distanceWeights = {
				INPUT_SHEET_METAL = 1,
				INPUT_STEEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_IRON_ORE", "INPUT_COAL" },
		},
		textile_factory = {
			distanceWeights = {
				TOWN = 0,
			},
			tags = { "INPUT_FABRIC", "INPUT_DYES" },
		},
		tool_factory = {
			distanceWeights = {
				INPUT_TOOLS = -1,
				TOWN = 0,
			},
			tags = { "INPUT_PLANKS", "INPUT_PLASTIC" },
		},
		vehicle_factory = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_TIRES", "INPUT_SHEET_METAL", "INPUT_MACHINES" },
		},
		weaving_mill = {
			distanceWeights = {
				INPUT_FABRIC = 1,
				TOWN = 0,
			},
			tags = { "INPUT_WOOL" },
		},
	},
	tropic = {
		chemical_plant = {
			distanceWeights = {
				INPUT_DYES = 1,
				INPUT_FERTILIZER = -1,
				INPUT_PLASTIC = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CHEMICALS" },
		},
		coal_mine = {
			distanceWeights = {
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_COAL" },
		},
		cotton_farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_WOOL" },
		},
		farm = {
			distanceWeights = {
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_GRAIN", "OUTPUT_VEGETABLES" },
		},
		fishing_grounds = {
			distanceWeights = {
				INPUT_FISH = -1,
				TOWN = 1,
			},
			tags = { "OUTPUT_FISH" },
		},
		food_factory = {
			distanceWeights = {
				TOWN = 1,
			},
			tags = { "INPUT_FISH", "INPUT_MEAT", "INPUT_SHEET_METAL" },
		},
		forest = {
			distanceWeights = {
				INPUT_LOGS = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_LOGS" },
		},
		furniture_factory = {
			distanceWeights = {
				TOWN = 2,
			},
			tags = { "INPUT_PLANKS", "INPUT_GLASS" },
		},
		glass_works = {
			distanceWeights = {
				INPUT_GLASS = 1,
				TOWN = -1,
			},
			tags = { "INPUT_SAND" },
		},
		iron_ore_mine = {
			distanceWeights = {
				INPUT_IRON_ORE = 0.5,
				TOWN = -0.5,
				TYPE_RAW = -0.5,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_IRON_ORE" },
		},
		livestock_farm = {
			distanceWeights = {
				INPUT_MEAT = 1,
				INPUT_WOOL = 1,
				TOWN = -1,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_GRAIN", "TYPE_RAW" },
		},
		machine_factory = {
			distanceWeights = {
				INPUT_MACHINES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_STEEL", "INPUT_PLASTIC" },
		},
		oil_platform = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
			},
			tags = { "INPUT_TOOLS", "OUTPUT_CRUDE_OIL" },
		},
		oil_refinery = {
			distanceWeights = {
				INPUT_CHEMICALS = 1,
				INPUT_FUEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_CRUDE_OIL" },
		},
		oil_well = {
			distanceWeights = {
				INPUT_CRUDE_OIL = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_MACHINES", "TYPE_RAW", "OUTPUT_CRUDE_OIL" },
		},
		quarry = {
			distanceWeights = {
				INPUT_STONE = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_STONE" },
		},
		rubber_farm = {
			distanceWeights = {
				INPUT_RUBBER = -1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_FERTILIZER", "TYPE_RAW", "OUTPUT_RUBBER" },
		},
		sand_excavator = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = 0,
			},
			tags = { "INPUT_MACHINES", "OUTPUT_SAND" },
		},
		sand_pit = {
			distanceWeights = {
				INPUT_SAND = 1,
				TOWN = -2,
				TYPE_RAW = -2,
			},
			tags = { "INPUT_TOOLS", "TYPE_RAW", "OUTPUT_SAND" },
		},
		saw_mill = {
			distanceWeights = {
				INPUT_PLANKS = 1,
				INPUT_SAWDUST = 1,
				TOWN = 0,
			},
			tags = { "INPUT_LOGS" },
		},
		steel_mill = {
			distanceWeights = {
				INPUT_SHEET_METAL = 1,
				INPUT_STEEL = 1,
				TOWN = -1,
			},
			tags = { "INPUT_IRON_ORE", "INPUT_COAL" },
		},
		textile_factory = {
			distanceWeights = {
				TOWN = 0,
			},
			tags = { "INPUT_FABRIC", "INPUT_DYES" },
		},
		tire_factory = {
			distanceWeights = {
				INPUT_TIRES = 1,
				TOWN = 0,
			},
			tags = { "INPUT_RUBBER" },
		},
		tool_factory = {
			distanceWeights = {
				INPUT_TOOLS = -1,
				TOWN = 0,
			},
			tags = { "INPUT_PLANKS", "INPUT_PLASTIC" },
		},
		vehicle_factory = {
			distanceWeights = {
				TOWN = -1,
			},
			tags = { "INPUT_TIRES", "INPUT_SHEET_METAL", "INPUT_MACHINES" },
		},
		weaving_mill = {
			distanceWeights = {
				INPUT_FABRIC = 1,
				TOWN = 0,
			},
			tags = { "INPUT_WOOL" },
		},
	},
}
