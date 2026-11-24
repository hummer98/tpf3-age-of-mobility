-- The notification type for "restart the game": the load-time side of Age
-- of Mobility Rework did not apply (core/load_marker.lua). Found by name:
-- <this file without .lua>, with .res -> .script for the GUI side.
function data()
	return {
		type = "notification",
		data = {
			guiType = "Info",
			label = "Age of Mobility Rework",
			-- a new game must not start with this dismissed
			initiallyIgnoredType = false,
		},
	}
end
