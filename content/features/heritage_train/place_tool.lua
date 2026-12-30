-- The build menu's item that places the heritage train's display. This is
-- its pure part: the item's and the building's definitions, the vehicles put
-- into the building's params, the turning. place_tool.script.lua has the
-- engine and react around it.
--
-- Why an item of its own, and not the .con in the menu: the menu hands a
-- building only numbers, and only those of the .con's own params
-- (construction_react_util.tl 3159); which vehicles are shown are strings.
-- So the action on the map is ours: vanilla's own for a building
-- (getActionParams, which other mods wrap too), its builder's params then
-- written over with the vehicles (M.fill). Measured for a number the .con
-- does not have, up to the proposal (2026-12-04, build 40456); that strings
-- arrive and stay with the building is to be seen in the game
-- (docs/heritage_train_ingame.md).
local choice = require "hummer_age_of_mobility::/features/heritage_train/display/choice.lua"
local variants = require "hummer_age_of_mobility::/features/heritage_train/display/variants.lua"

local M = {}

-- vanilla's tab "Landmarks" of the perks, after the headquarters (1000: the
-- other building with 5% more experience) and before the landmarks (10000 on)
M.CATEGORY, M.ORDER = "landmarks", 2000
M.ICON = "::/vehicle/train/mogul_2_6_0/icons/mogul_2_6_0_store.tga"
local AUDIO = "::/gui/construction/sound/buildoze_construction_small.builder_audio" -- the .con's

-- the keys that turn a building (construction_react_util.tl 3738), and by
-- how much
M.TURN = { constructOpt1 = 1, constructOpt2 = -1 }
local STEP, PRECISE = 10, 1

-- as vanilla's landmarks: towns, their borders (the nearest town is the one
-- it counts for) and the other landmarks
local function hudIcons(types)
	return { componentTypes = { types.TOWN, types.SUBCONSTRUCTION }, showPerksAndTowns = true, showTownBorders = true }
end

-- The menu's item. disabledFn: why it cannot be used now, nil when it can;
-- looked up whenever the menu reads it, as the menu keeps the definition
-- (industry_closure/attract_tool.lua has the same)
function M.definition(resName, words, recipe, types, disabledFn)
	return setmetatable({
		resName = resName,
		icon = { icon = M.ICON },
		previewIcon = { icon = M.ICON },
		name = words.place_name,
		description = words.place_desc,
		action = "ACTION_CUSTOM",
		availability = { yearFrom = 0, yearTo = 0 },
		params = {},
		hudIcons = hudIcons(types),
		customAction = { recipe = recipe },
		menuCategory = { categories = { { category = M.CATEGORY, order = M.ORDER } } },
	}, { __index = function(_, k)
		if k ~= "disabled" then return nil end
		local ok, why = pcall(disabledFn)
		if ok and type(why) == "string" and why ~= "" then return { message = why } end
		return nil
	end })
end

-- the building's, for vanilla's getActionParams
function M.building(types)
	return {
		action = "ACTION_CONSTRUCTION_BUILDER",
		constructions = { variants.CON },
		constructionTemplate = -1,
		builderAudioRes = { AUDIO },
		params = {},
		hudIcons = hudIcons(types),
	}
end

-- degrees after a step; direction 1 or -1
function M.turn(degrees, direction, precise)
	return (math.floor(degrees + 0.5) + direction * (precise and PRECISE or STEP)) % 360
end

-- the builder's angle (radians, the other way round) in degrees
function M.degrees(radians)
	return (-radians * 180 / math.pi) % 360
end

-- The turning of a building in vanilla's action, which has none of the
-- menu's bar here: by the keys and by the mouse, turned(degrees),
-- degrees(): the angle's state; precise(): whether the key for small steps
-- is held. The big events' tool has it from here too (expo/place_tool.lua)
function M.steer(action, words, degrees, turned, precise)
	action.constructionBuilder.onRotationChangeFn = function(z) turned(M.degrees(z)) end
	-- the line of what the place costs in reputation, as every vanilla tool
	action.getProposalStringsScript = "::/gui/construction/proposal_strings.script@getProposalStrings"
	action.inputActions, action.inputActionPrompts = {}, {}
	for key in pairs(M.TURN) do
		action.inputActions[key] = "rotation"
		action.inputActionPrompts[key] = words.rotation
	end
	action.inputActionsHandler = function(key)
		if M.TURN[key] then turned(M.turn(degrees(), M.TURN[key], precise())) end
	end
	return action
end

-- vanilla's action of the building made ours. display: the vehicles
-- ({ lead, car, turned }); the others: M.steer's
function M.fill(action, display, words, degrees, turned, precise)
	action.constructionBuilder.params = choice.params(display)
	return M.steer(action, words, degrees, turned, precise)
end

return M
