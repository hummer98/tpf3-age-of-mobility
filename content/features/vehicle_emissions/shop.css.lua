-- The shop's detail table (vehicle_store.css.lua VehicleStatsTable) with
-- room for AoM's values after the ratings (shop.lua, D-20261130-14): the
-- rows' text wider than base's 110, by font size (150 holds the longest
-- rating with its value in the small font in every language, the medium
-- and large ones need more), the bars that much shorter, so a row keeps
-- its width.
-- Every row of the table (speed, loading speed and the rest too), so the
-- bars stay one length; the right column (property-text) as base has it.
-- The selectors name one class more than base's (the font class, the
-- bars' with-border, which every bar there has), so they outrank base's
-- rules if the engine weighs selectors, and come after them if it goes by
-- the order the stylesheets load in (a mod's after base's; neither seen in
-- game yet). With the feature off no rule: the shop as vanilla's.
local ssu = require "::/gui/main/stylesheetutil.lua"

local FEATURE = "vehicle_emissions"

-- base's widths (vehicle_store.css.lua): the text, the bar by font size
local BASE_TEXT = 110
local BASE_BAR = { small = 295, medium = 285, large = 265 }
local TEXT = { small = 150, medium = 166, large = 184 }

-- false only when the settings say the feature is off (unreadable: on)
local function enabled()
	local ok, on = pcall(function()
		local registry = require "hummer_age_of_mobility::/core/registry.lua"
		local f = require(registry.modulePath(FEATURE))
		local all = api.engine.config.getModParams()
		local opts = registry.options({ f }, type(all) == "table" and all[registry.MOD_ID] or {})
		return opts[FEATURE].enabled
	end)
	return not (ok and on == false)
end

function data()
	local result = {}
	if not enabled() then return result end
	local a = ssu.makeAdder(result)
	for _, font in ipairs({ "small", "medium", "large" }) do
		a("!font-" .. font .. " R::VehicleStatsTable TextView!progress-text", {
			size = { TEXT[font], -1 },
		})
		a("!font-" .. font .. " R::VehicleStatsTable ProgressBar!with-border", {
			size = { BASE_BAR[font] - (TEXT[font] - BASE_TEXT), 10 },
		})
	end
	return result
end
