-- The town window's line "Attracting: steel mill" (town_banner.res.lua),
-- shaped as base's notification entry (entity_window_util
-- NotificationWidgetEntry: the card's surface and contour, an
-- opportunity's purple) but not a button: nothing to open from it.
-- town_banner.css.lua gives it base's values.
--
-- No game API in a render (tf3_gui_modding_notes): the line comes from
-- one api.gui.fireGuiScriptEvent(EV_READ) on mount and on the GUI
-- script's tick (industry_closure.lua gui.update, a react event), as
-- prosperity_xp's town card reads. No answer (the feature off, the map
-- editor, no attraction for this town): an empty layout, no height.
local react = ug_require "::/gui/main/react.lua"
local town_eow = ug_require "::/gui/entity_window/town/town_eow.script.tl"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local probe = require "hummer_age_of_mobility::/features/industry_closure/banner_probe.lua"
probe.loaded()

local UI_ID = "hummer_age_of_mobility"
local EV_READ = "industry_closure.town_banner"
local EV_TICK = "industry_closure.tick"
local NAME = "AoM_AttractTownBanner"

local function empty()
	return builtin.BoxLayout{ children = {} }
end

-- the line for town, nil for none (the read noted for the in-game check,
-- banner_probe.lua)
local function read(town)
	if town == nil then return nil end
	local ok, res = pcall(api.gui.fireGuiScriptEvent, UI_ID, EV_READ, { town = town })
	local t = ok and type(res) == "table" and type(res.text) == "string" and res.text ~= "" and res.text or nil
	probe.read(town, t, ok and type(res) == "table" and res.dev == true)
	return t
end

local AoM_AttractTownBanner = react.RegisterPluginRecipe(town_eow.TownEowExtensionPoint, NAME, guard.render(NAME, "town", function(params)
	params = type(params) == "table" and params or {}
	local town = params.entityId
	local line = react.useState(nil)
	local refresh = guard.callback(NAME, "town", town, "read", function()
		local t = read(town)
		if t ~= line:old() then line:set(t) end
	end)
	react.onMount(refresh)
	react.onEvent(EV_TICK, refresh)
	local t = line:old()
	if type(t) ~= "string" then return empty() end
	-- the root a layout (a Component as a recipe's root stops react)
	return builtin.BoxLayout{ children = {
		builtin.Component{ meta = { class = "aom-attract-banner" },
			layout = builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = {
				builtin.TextView{ meta = { class = "font-scale-body, aom-attract-banner-text" }, text = t },
			} } },
	} }
end, empty))

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_AttractTownBanner = AoM_AttractTownBanner, _read = read }
end
