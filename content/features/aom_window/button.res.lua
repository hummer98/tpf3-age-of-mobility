-- The AoM button: a plugin of the game's mod button area at the top left
-- (gui/main/main_mod_button_area.tl MainModButtonAreaExtension, placed
-- next to the layer buttons in gui/main/game.tl), where other mods put
-- theirs (UI Overhaul's catchment buttons, Dashboard Export, ...). It is a
-- plugin, not a replacement, so it lives alongside them; UI Overhaul's
-- window feature replaces the tool stack, not this area or the window
-- container the AoM window opens in. The area has no vanilla buttons; the
-- order sorts the mods' buttons, and two at the same order land in no fixed
-- order. 55 puts AoM's after UI Overhaul's two catchment buttons (50 and 51)
-- and before Dashboard Export's (60), at a value no known mod uses.
function data()
	return {
		type = "react-plugin ::MainModButtonAreaExtension",
		data = {
			filePath = "hummer_age_of_mobility::/features/aom_window/window.script@AoM_Button",
			order = 55,
		},
	}
end
