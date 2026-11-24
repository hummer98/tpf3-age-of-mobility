-- The closure card's body (panel.lua), inside base's ContentCard: only
-- what base does not give it (vanilla_ui_guideline.md ch. 10).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- between the lines of a body, the buttons of a row: base's gaps (a
-- card's rows 6; side by side 8)
local LINE_GAP, BUTTON_GAP = 6, 8

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	a("!aom-closure-lines", { innerSpacing = { 0, LINE_GAP } })
	a("!aom-closure-buttons", { innerSpacing = { BUTTON_GAP, 0 } })
	-- the paying button ("$X で閉鎖") across the card, as base stretches a
	-- button in its parent's width (gravity -1: node_editor.css.lua
	-- TerrainEditor PreviewComp Button!primary; UI design 05, 2026-11-17);
	-- in the confirm row it takes what the cancel button leaves
	a("Button!aom-pay-button", { gravity = { -1, 0 } })
	return result
end
