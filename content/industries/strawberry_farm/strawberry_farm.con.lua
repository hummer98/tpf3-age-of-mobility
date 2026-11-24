-- The strawberry farm (decision D-20261117-09, features/strawberries.lua):
-- vanilla's farm (base industries/farm.con) copied, making strawberries
-- alone. Only AoM places it (strawberries.lua, near a town it is asked
-- for), so it has no placementTag: vanilla's world generation and its own
-- spawning place industries by tag from the economy's placementParams,
-- and must never place this one.
--
-- Vanilla's farm resolves its files next to itself (farm.script,
-- farm.gtex, farm.tga, sound/farm.snd, the models its script names), and
-- from here those names would point into this mod. So the sound names
-- base's files in full (the icons are this mod's own, next to this
-- file: from the UI design's draft, the farm's pictures with red fruit), and the update script is a wrapper
-- (strawberry_farm.script.lua) that runs the farm's own and then makes the
-- relative paths of its result point at base's farm (the way mod.io
-- 6443475 Cargo Station Drag relocates industries).
--
-- Kept from the farm: size, fields (farm_field modules), roads, emissions,
-- and the fertilizer booster (an optional input, not a processing chain:
-- strawberries themselves go to towns only). Provisional: 16 items per cycle
-- (the farm's vegetables share), stock 200.
local industryutil = require "::/industries/industryutil.lua"

local CARGO = "hummer_age_of_mobility::/cargos/strawberries/strawberries.cargo"

function data()
	local constr = {
		description = {
			name = _("hummer_age_of_mobility_strawberries__s__farm_name"),
			description = _("hummer_age_of_mobility_strawberries__s__farm_desc"),
			icon = "strawberry_farm.tga",
			previewIcon = "strawberry_farm_preview.tga",
			lockedIcon = "strawberry_farm_locked.tga",
		},
		categoryList = {
			categories = {
				"temperate.eco",
				"dry.eco",
				"subarctic.eco",
				"tropic.eco"
			}
		},
		availability = {},
		soundConfig = {
			soundSet = {
				name = "::/industries/farm/sound/farm.snd"
			},
			effects = {
				select =  {
					"::/industries/farm/sound/selected_farm.wav"
				},
			},
			builderAudioRes = "::/gui/construction/sound/buildoze_construction_large.builder_audio",
		},
		order = 1101,
		-- no menuCategory: the player must not build more (one on the map,
		-- placed by AoM's rules, features/strawberries/defs.lua check)
		-- none on purpose (see the top)
		placementTag = nil,
	}

	local stockListConfig = {
		stocks = { {
			type = "INPUT_STOCK",
			cargoType = "::/cargos/fertilizer/fertilizer.cargo",
			capacity = 100
		}, {
			type = "OUTPUT_STOCK",
			cargoType = CARGO,
			capacity = 200
		} },
		rules = {
			{
				input = { { 0 } },
				output = {
					[CARGO] = 16,
				},
				capacity = 11.40625,  -- duration
			},{
				input = { { 17 }, },
				output = { },
				capacity = 4,  -- duration
				booster = true
			},
		},
		industrialCapacity = 20,
	}

	local terminalConfig = {
		terminals = { },
	}

	local fieldConfig = {
		type = "farm_field",
		fields = {
			{ pos = { 120, 150 }, size = { 120, 120 }, road = { 0, 0, 0, 0} },
			{ pos = { -120, 90 }, size = { 120, 120 }, road = { 0, 0, 0, 0} },
			{ pos = { 180, 30 }, size = { 120, 120 }, road = { 0, 1, 0, 0} },
			{ pos = { 60, -170 }, size = { 120, 120 }, road = { 1, 0, 0, 1} },

			{ pos = { 30, 180}, size = { 60, 60 }, road = { 1, 0, 0, 0} },
			{ pos = { 90, 60}, size = { 60, 60 }, road = { 1, 0, 0, 0} },
			{ pos = { -90, -60}, size = { 60, 60 }, road = { 0, 0, 0, 0} },
			{ pos = { 150, -60}, size = { 60, 60 }, road = { 0, 0, 1, 0} },
			{ pos = { -90, -200}, size = { 60, 60 }, road = { 0, 0, 1, 0} },

			{ pos = { -210, 30 }, size = { 60, 120 }, road = { 1, 0, 0, 0} },
			{ pos = { 90, -30 }, size = { 60, 120 }, road = { 0, 0, 0, 0} },
			{ pos = { -150, -170 }, size = { 60, 120 }, road = { 0, 0, 0, 0} },
			{ pos = { 150, -170 }, size = { 60, 120 }, road = { 0, 1, 0, 0} },
			{ pos = { -30, -230 }, size = { 60, 120 }, road = { 1, 0, 1, 0} },

			{ pos = { -60, 180 }, size = { 120, 60 }, road = { 0, 0, 0, 1} },
			{ pos = { 0, 120 }, size = { 120, 60 }, road = { 1, 0, 0, 0} },
			{ pos = { -120, 0 }, size = { 120, 60 }, road = { 0, 0, 0, 1} },
			{ pos = { -180, -60 }, size = { 120, 60 }, road = { 0, 0, 0, 0} },
			{ pos = { -60, -140 }, size = { 120, 60 }, road = { 0, 1, 0, 0} },
			{ pos = { 60, -260 }, size = { 120, 60 }, road = { 0, 0, 0, 0} },
		},
		alignToTerrain= true,
	}

	local miscConfig = {
		groundTexture = "::/industries/farm/farm.gtex",
	}

	constr.isIndustry = true
	constr.configureHudIconsScript = {
		fileName = "::/gui/construction/construction_desc_hud_icons.script@configureIndustryHudIconsFn",
	}

	--emission data start
	local emissionConfig =  {
		main = {
			{ -- idle
				noise = 5.0,
				pollution = 10.0
			},
			{ -- producing
				noise = 5.0,
				pollution = 10.0
			},
			{ -- boosted x1
				noise = 10.0,
				pollution = 20.0
			},
			{ -- boosted x2
				noise = 15.0,
				pollution = 30.0
			}
		},
		field = {
			{ -- idle
				noise = 1.0,
				pollution = 1.0
			},
			{ -- producing
				noise = 2.0,
				pollution = 15.0
			},
			{ -- boosted x1
				noise = 4.0,
				pollution = 30.0
			},
			{ -- boosted x2
				noise = 8.0,
				pollution = 45.0
			}
		}
	}
	--emission data end

	constr.params = industryutil.makeIndustryParams(stockListConfig, fieldConfig)

	constr.updateScript = {
		fileName = "hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.script@updateFn",
		params = {
			stockListConfig = stockListConfig,
			terminalConfig = terminalConfig,
			fieldConfig = fieldConfig,
			miscConfig = miscConfig,
			emissionConfig = emissionConfig
		}
	}
	-- base's farm script by its full name: these two name no files
	constr.preProcessScript = {
		fileName = "::/industries/farm/farm.script@preProcessFn",
		params = {
		}
	}
	constr.createTemplateScript = {
		fileName = "::/industries/farm/farm.script@createTemplateFn",
		params = {
		}
	}
	return constr
end
