-- The two woodland maintenance buildings' .con (road_maint_woodland.con.lua,
-- rail_maint_woodland.con.lua): the vanilla maintenance building's own
-- (base build 40464) with woodland.script as its updateScript. As written
-- it has no templates and no menuCategory, so the build menu does not
-- offer it (construction_react_util.tl) and a building in a save still
-- loads while the feature is off; the feature's loadConstruction modifier
-- adds the templates (logic.patchWoodland, from M.templates).
local M = {}

local SCRIPT = "hummer_age_of_mobility::/features/clean_maintenance/woodland.script"

M.KINDS = {
	road = {
		depotType = "ROAD", noise = 20, pollution = 40, maintenanceCost = 10000, cost = 60000,
		category = "road_buildings", order = 8000, conOrder = 3000,
		sound = "sound/truckdepot.snd", select = "sound/selected_road_maint_station.wav",
	},
	rail = {
		depotType = "RAIL", noise = 20, pollution = 50, maintenanceCost = 40000, cost = 240000,
		category = "rail_buildings", order = 6000, conOrder = 1000,
		sound = "sound/raildepot.snd", select = "sound/selected_traindepot3.wav",
	},
}

local function dir(kind) return "::/depots/" .. kind .. "/" end

local function layers()
	return {
		fileName = "::/gui/construction/construction_desc_layers.script@configureDefaultLayerFn",
		params = { heightmapContours = true },
	}
end

local function attributes(k, coefficient)
	return {
		noise = { k.noise, -1 },
		pollution = { k.pollution, -1 },
		maintenanceCost = { k.maintenanceCost * coefficient, -1 },
		cost = { k.cost * coefficient, -1 },
	}
end

-- name, description: vanilla's, translated (the .con file has the game's _)
function M.construction(kind, name, description)
	local k = M.KINDS[kind]
	return {
		configureLayerScript = layers(),
		description = {
			name = name,
			description = description,
			icon = dir(kind) .. kind .. "_maint_station.tga",
			previewIcon = dir(kind) .. kind .. "_maint_station_preview.tga",
			attributes = attributes(k, 2),
		},
		subConstructionNamePrefix = "{constructionName}",
		availability = {},
		order = k.conOrder,
		updateScript = { fileName = SCRIPT .. "@updateFn", params = { kind = kind } },
		createTemplateScript = { fileName = SCRIPT .. "@createTemplateFn", params = {} },
		soundConfig = {
			soundSet = { name = dir(kind) .. k.sound },
			effects = { select = { dir(kind) .. k.select } },
			builderAudioRes = "::/gui/construction/sound/buildoze_construction_small.builder_audio",
		},
	}
end

-- vanilla's eras from 1940 on (the first year of the clean type is 1970)
-- and their cost coefficients
local ERAS = { { 1940, 1980, 3 }, { 1980, 0, 9 } }

-- the standard templates, at vanilla's numbers and place in the menu: what
-- logic.cleanTemplate makes the woodland items from. desc: the .con's own
-- description
function M.templates(kind, desc)
	local k, out = M.KINDS[kind], {}
	for i, era in ipairs(ERAS) do
		out[i] = {
			type = "DYNAMIC",
			configureLayerScript = layers(),
			configureHudIconsScript = {
				fileName = "::/gui/construction/construction_desc_hud_icons.script@configureDepotHudIconsFn",
				params = { depotType = k.depotType },
			},
			availability = { yearFrom = era[1], yearTo = era[2] },
			description = {
				name = desc.name,
				description = desc.description,
				icon = desc.icon,
				previewIcon = desc.previewIcon,
				attributes = attributes(k, era[3]),
			},
			data = { params = {} },
			menuCategory = { categories = { { category = k.category, order = k.order } } },
		}
	end
	return out
end

return M
