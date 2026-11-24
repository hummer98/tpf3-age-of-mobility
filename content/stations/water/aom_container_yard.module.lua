-- Copied from base's stations/water/medium_pier.module.lua (build 40444; D-20261123-24); changed: modelToTerminal[*].transportModes (SHIP only), availability (-1 / -1), cost and maintenance (x3), name and description, icon (AoM's edit of base's: the anchor of medium_pier@2x.tga, smaller, beside a container stack), menu order (71), updateScript.fileName (the yard's wrapper).
--
-- The container yard (ship_rework/yard.lua): a module on the large pier's
-- slot (type water_pier_100_12) of the harbour. The definition and the
-- numbers below are base's (only definitions and references: base's
-- models, preview icon and sound are named with "::/", nothing of them is
-- in this mod; the menu icon is an edit of base's medium pier icon, its
-- anchor made smaller beside a container stack, so it is base's asset
-- too, LICENSE says so); the file has its own name,
-- so base's large pier stays as it is.
-- The berth keeps base's models: the harbour finds the berth's lanes by
-- the model's name, so the yard's wrapper changes the ship lane after the
-- harbour made it.
-- Hidden by its years until the feature (ship_rework) is on: then its
-- loadModule modifier sets them (yard.lua M.loadModule).
local modelToTerminal = {
	["/stations/water/models/tn_medium_pier_dual_l.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9,     10, 11, 12, 13, 14, 15, 16,     17, 18, 19, 20, 21, 22, 23,    24, 25, 26, 27, 28, 29, 30 },
		personNodes = { 6, 8, 10, 12, 14, 16, 18,    20, 22, 24, 26, 28, 30, 32,    24, 36, 38, 40, 42, 44, 46,    48, 50, 52, 54, 56, 58, 60 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_dual_r.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9,     10, 11, 12, 13, 14, 15, 16,     17, 18, 19, 20, 21, 22, 23,    24, 25, 26, 27, 28, 29, 30 },
		personNodes = { 6, 8, 10, 12, 14, 16, 18,    20, 22, 24, 26, 28, 30, 32,    24, 36, 38, 40, 42, 44, 46,    48, 50, 52, 54, 56, 58, 60 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_dual.mdl"] = {
		personEdges = { 2, 3, 4, 5, 6, 7, 8,     9, 10, 11, 12, 13, 14, 15,     16, 17, 18, 19, 20, 21, 22,   23, 24, 25, 26, 27, 28, 29 },
		personNodes = { 4, 6, 8, 10, 12, 14, 16,    18, 20, 22, 24, 26, 28, 30,    32, 24, 36, 38, 40, 42, 44,    46, 48, 50, 52, 54, 56, 58 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_l.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9,     10, 11, 12, 13, 14, 15, 16, },
		personNodes = { 6, 8, 10, 12, 14, 16, 18,    20, 22, 24, 26, 28, 30, 32, },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger_dual_l.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34 },
		personNodes = { 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60, 62, 64, 66, 68 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger_dual_r.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34 },
		personNodes = { 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60, 62, 64, 66, 68 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger_dual.mdl"] = {
		personEdges = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33 },
		personNodes = { 4, 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50, 52, 54, 56, 58, 60, 62, 64, 66 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger_l.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 },
		personNodes = { 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34, 36 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger_r.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 },
		personNodes = { 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34, 36 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_passenger.mdl"] = {
		personEdges = { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 },
		personNodes = { 4, 6, 8, 10,12,14,16,18,20, 22, 24, 26, 28, 30, 32, 34 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier_r.mdl"] = {
		personEdges = { 3, 4, 5, 6, 7, 8, 9,     10, 11, 12, 13, 14, 15, 16, },
		personNodes = { 6, 8, 10, 12, 14, 16, 18,    20, 22, 24, 26, 28, 30, 32, },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
	["/stations/water/models/tn_medium_pier.mdl"] = {
		personEdges = { 2, 3, 4, 5, 6, 7, 8,     9, 10, 11, 12, 13, 14, 15 },
		personNodes = { 4, 6, 8, 10, 12, 14, 16,    18, 20, 22, 24, 26, 28, 30 },
		vehicleNode = 2,
		transportModes = { "SHIP" },
	},
}

local modelToRunways = {
	["/stations/water/models/tn_medium_pier_dual_l.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_dual_r.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_dual.mdl"] = {
		{
			edges = { 1, },
			node = 3,
			type = "TAKEOFF",
		},
		{
			edges = { 0, },
			node = 0,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_l.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger_dual_l.mdl"] = {
		{
			edges = { 1, },
			node = 3,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger_dual_r.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger_dual.mdl"] = {
		{
			edges = { 1, },
			node = 3,
			type = "TAKEOFF",
		},
		{
			edges = { 0, },
			node = 0,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger_l.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger_r.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_passenger.mdl"] = {
		{
			edges = { 1, },
			node = 3,
			type = "TAKEOFF",
		},
		{
			edges = { 0, },
			node = 0,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier_r.mdl"] = {
		{
			edges = { 1, },
			node = 4,
			type = "TAKEOFF",
		},
		{
			edges = { 2, },
			node = 5,
			type = "LANDING",
		},
	},
	["/stations/water/models/tn_medium_pier.mdl"] = {
		{
			edges = { 1, },
			node = 3,
			type = "TAKEOFF",
		},
		{
			edges = { 0, },
			node = 0,
			type = "LANDING",
		},
	},
}

function data()

return {
	menuCategory = {
		categories = {
			{
				category = "modules_building",
				-- next to base's large pier (70), after it
				order = 71,
			},
		},
	},
	description = {
		name = _("hummer_age_of_mobility_ship_rework__s__yard_name"),
		description = _("hummer_age_of_mobility_ship_rework__s__yard_desc"),
		-- AoM's icon, an edit of base's medium_pier@2x.tga (its anchor,
		-- smaller, beside a container stack; LICENSE lists it as base's):
		-- aom_container_yard@2x.tga next to this file, named without "@2x"
		-- as base names its icons. The preview stays base's
		icon = "aom_container_yard.tga",
		previewIcon = "::/stations/water/medium_pier_preview@2x.tga",
		attributes = {
			maintenanceCost = { 45000, -1 },
			cost = { 270000, -1 },
		}
	},
	-- base's way of keeping a module out of the menu; the feature sets the
	-- years when it is on
	availability = {
		yearFrom = -1,
		yearTo = -1,
	},
	type = "water_pier_100_12",
	metadata = {
		pier = true,
		skipWaterCollision = true,
		maintenanceCost = 45000,
		price = 270000,
		emissionConfig = {
			noise = 2,
			pollution = 20,
		},
	},
	updateScript = {
		fileName = "hummer_age_of_mobility::/features/ship_rework/yard.script@updateFn",
		params = {
			modelToTerminal = modelToTerminal,
			modelToRunways = modelToRunways,
		},
	},
	builderAudioRes = "::/gui/construction/sound/buildoze_module.builder_audio",
	getModelsScript = {
		fileName = "::/stations/water/modules.script@mediumPier.getModelsFn",
		params = {},
	},
}

end
