-- The attraction dialog's reason bands (dialog.lua reasonLines): base's
-- error-tape is a red ground with no size, padding or gap of its own, so
-- two lines met as one red block, ran past the text's edges and touched
-- the tape's rounded ends. These rules give AoM's lines only (their own
-- class, inside base's dialog; error-tape itself, the map tooltip and
-- other windows unchanged) the text's width, centring and wrap (base's
-- `R::DialogWindowContent !about TextView`, popover_react_util.css.lua
-- 46-50), a window button's padding (vanilla_ui_guideline.md 4.3) and the
-- gap between a window's plugins (3.1). Values: industry_attraction_ui
-- 2.2.1 (aom-ui, 2026-12-18).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- the dialog's text: 400 wide (base's rule above)
local TEXT_WIDTH = 400
-- between two bands
local GAP = 4

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	local band = "Window!popover!dialog R::DialogWindowContent TextView!aom-attract-reason"
	a(band, {
		size = { TEXT_WIDTH, -1 },
		gravity = { 0.5, 0.5 },
		textAutoWrap = true,
		padding = { 3, 4, 3, 4 },
		margin = { 0, 0, GAP, 0 },
	})
	-- the last band: no gap below it, the text keeps its own 16 above
	-- (base's ScrollArea!about margin)
	a(band .. "!aom-attract-reason-last", { margin = { 0, 0, 0, 0 } })
	return result
end
