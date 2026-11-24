-- Where the load-time side (mod.script postRunFn, Load Game Pool) leaves
-- its result for the game script and the GUI, which run in other Lua states
-- and cannot see its globals. postRunFn overwrites data with setData on
-- every load (core/load_marker.lua has the fields); this file's own data is
-- what is left when postRunFn never wrote, i.e. the load-time result is
-- unknown. A generic resource, not the save: it is read again from this
-- file at each load, so an old result cannot outlive the load it describes.
function data()
	return {
		type = "game_script_config",
		data = {
			status = "none",
		},
	}
end
