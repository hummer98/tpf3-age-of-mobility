-- The freshness card's few rules beyond base's (vehicle_eow.script.lua):
-- the clock line's watch at 16 and its gap, and the grey of a state no
-- action changes (TextView!aom-note, base's NeutralLight by name; the
-- value written out only without the gres, in the tests). Other AoM cards
-- may define the same rule with the same colour; either one serves.
local ssu = require "::/gui/main/stylesheetutil.lua"

local NEUTRAL_LIGHT = { 0xb3 / 255, 0xb3 / 255, 0xb3 / 255, 1.0 }

local function neutralLight()
	local ok, c = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/default_colors.gres")).data.NeutralLight end)
	return ok and type(c) == "table" and c or NEUTRAL_LIGHT
end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	-- the watch as a small icon beside the annotation (16), base's gap of
	-- an icon and its text (8, vanilla_ui_guideline 10); base's booster
	-- ImageView padding (8) is taken off inside the clock line
	a("!aom-fresh-clock ImageView!aom-fresh-watch", { size = { 16, 16 }, minSize = { 16, 16 }, maxSize = { 16, 16 }, padding = { 0, 0, 0, 0 }, margin = { 0, 8, 0, 0 }, gravity = { 0, 0.5 } })
	a("!aom-fresh-clock TextView", { gravity = { 0, 0.5 } })
	a("TextView!aom-note", { color = neutralLight() })
	-- the bar with its text laid over (vehicle_eow.script.lua,
	-- card_ui.progressDisplay): base sizes its booster bar on
	-- R::ProgressDisplay ({ -1, -1 }, right padding 8: entity_window.css.lua
	-- 541-544), which now sits inside this Component, so the Component
	-- takes the same size to fill the cell (a Component's own class is
	-- matched as R::Component!cls: workers_gauge.css.lua), and the text the
	-- same right padding to stay centred over the bars as base centres it
	a("!booster-widget R::Component!aom-fresh-bar", { size = { -1, -1 } })
	a("!booster-widget !aom-fresh-bar TextView", { padding = { 0, 8, 0, 0 } })
	-- the watch of a clock line past the deadline, grey with its text
	a("!aom-fresh-clock ImageView!aom-note", { color = neutralLight() })
	return result
end
