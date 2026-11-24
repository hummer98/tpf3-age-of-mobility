-- The AoM window's sound effects, in the shape of base's
-- game_mechanics/finance/sound/finance_sfx.gres.lua: a list of files per
-- effect, one picked at random by api.gui.sound.playRandomSoundEffect.
-- EraPopup: the fanfare as the era popup (a decade's introduction or a
-- one-off event) opens or turns to another one (window.script.lua).
local sfx = {}

sfx.EraPopup = { resolve("aom_era_fanfare.wav") }

function data()
	return {
		type = "gui_res",
		data = sfx,
	}
end
