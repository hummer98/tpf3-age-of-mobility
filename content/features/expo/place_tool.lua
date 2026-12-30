-- The build menu's item that places a big event's hall: its pure part, the
-- item's and the building's definitions. place_tool.script.lua has the
-- engine and react around it.
--
-- An item of our own, not the .con in the menu: that one cannot be greyed
-- with a reason of ours. It is made as the heritage display's
-- (heritage_train/place_tool.lua).
local display = require "hummer_age_of_mobility::/features/heritage_train/place_tool.lua"
local site = require "hummer_age_of_mobility::/features/expo/site/site.lua"

local M = {}

-- (kinds.lua order: in vanilla's tab "Landmarks", after the heritage display,
-- 2000, and before the landmarks, 10000 on)
local AUDIO = "::/gui/construction/sound/buildoze_construction_large.builder_audio" -- the .con's

M.steer = display.steer

-- the menu's item; disabledFn: why it cannot be used now, nil when it can
function M.definition(k, resName, words, recipe, types, disabledFn)
	local d = display.definition(resName, words, recipe, types, disabledFn)
	d.icon, d.previewIcon = { icon = k.looks.icon }, { icon = k.looks.preview }
	d.menuCategory = { categories = { { category = display.CATEGORY, order = k.order } } }
	-- the menu shows the materials from here, as for vanilla's landmarks
	-- (construction_desc_react_util.tl collectNumbers)
	d.metadata = { [site.METADATA] = { requirements = site.requirements(k), effects = {} } }
	return d
end

-- the building's, for vanilla's getActionParams; with the towns' borders:
-- the hall is to be nearest to one of them
function M.building(k, types)
	local d = display.building(types)
	d.constructions, d.builderAudioRes = { k.con }, { AUDIO }
	return d
end

return M
