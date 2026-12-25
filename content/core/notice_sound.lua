-- The sound an AoM notice plays as it shows up. Up to build 40456 vanilla's
-- notification popup played NotificationSFX.Initialize (initialize.wav) for
-- any notice without its own soundOnMount; from 40459 it plays only
-- soundOnMount (notification_popups.tl 101-103), so a notice without one is
-- silent. The notices that rang before name the same sound here, read from
-- the same resource (its d.tl marks Initialize deprecated, the gres still
-- has it). The popup plays soundOnMount at VolumeType.Notification, as for
-- vanilla's own notices; nothing to set for that here.
local M = {}

M.SFX = "::/game_mechanics/notifications/gui/sound/notification_sfx.gres"

-- the list of files for soundOnMount; nil when the resource or the entry
-- cannot be read (the notice then shows without a sound, as before)
function M.initialize()
	local ok, s = pcall(function()
		local r = api.gui.genericRep
		-- find answers -1 when the resource is missing: not handed to get
		local id = r.find(M.SFX)
		if type(id) ~= "number" or id < 0 then return nil end
		return r.get(id).data.Initialize
	end)
	if ok and type(s) == "table" and #s > 0 then return s end
	return nil
end

return M
