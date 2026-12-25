-- The bar of the workers' gauge (workers_gauge.lua). Vanilla's workers
-- bar gets its look through R::ProgressDisplay (entity_window.css.lua:
-- 25 high, margin 2, grey / green, the ground), which our bar is not in
-- (ProgressDisplay takes no thresholds), so those values are written here
-- again under our classes: the ground BaseLight whether boosted or not
-- (vanilla's workers bar has none while not boosted; ours keeps the
-- capacity's end in sight, the mock of 2026-12-14), NeutralVeryLight while fewer
-- than 10 arrived, IndustryBoost from 10. The marks are base's own
-- (builtin.css.lua ProgressBar > Threshold). The count, the % and the tick
-- are base's parts and keep base's rules (booster-widget, boosted).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- base's colours by name, the guideline's values where the resources
-- cannot be read (vanilla_ui_guideline.md 1, 4.2)
local FALLBACK = {
	NeutralVeryLight = { 0xcc / 255, 0xcc / 255, 0xcc / 255, 1 },
	BaseLight = { 0x34 / 255, 0x3c / 255, 0x45 / 255, 1 },
	IndustryBoost = { 0x66 / 255, 0xdd / 255, 0x66 / 255, 1 },
}
local function resource(path)
	local ok, c = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find(path)).data end)
	return ok and type(c) == "table" and c or {}
end
local function colors()
	local default = resource("::/gui/main/default_colors.gres")
	local gameplay = resource("::/gui/entity_window/gameplay_colors.gres")
	return setmetatable({}, { __index = function(_, k)
		local v = default[k]
		if v == nil then v = gameplay[k] end
		return v ~= nil and v or FALLBACK[k]
	end })
end

-- the bar's box: vanilla's "!booster-widget R::ProgressDisplay" (size,
-- 8 right of the bar), here a classed Component (workers_gauge.lua cell):
-- a Component's class is matched as R::Component!cls only, and a class on
-- a bare BoxLayout takes no padding (tf3_gui_modding_notes.md)
local GAUGE = "!booster-widget R::Component!aom-raw-workers-gauge"
local BAR = "ProgressBar!aom-raw-workers-bar"

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	local c = colors()
	a(GAUGE, { size = { -1, -1 }, padding = { 0, 8, 0, 0 } })
	-- scoped as base's window rules too, so ours is not the weaker one
	a("R::EntityWindowContent !booster-widget " .. BAR .. ", !booster-widget " .. BAR, {
		gravity = { -1, 0.5 },
		size = { -1, 25 },
		margin = { 2, 2, 2, 2 },
		color = c.NeutralVeryLight,
		backgroundColor1 = c.BaseLight,
	})
	a("R::EntityWindowContent !booster-widget !boosted " .. BAR .. ", !booster-widget !boosted " .. BAR, {
		color = c.IndustryBoost,
		backgroundColor1 = c.BaseLight,
	})
	return result
end
