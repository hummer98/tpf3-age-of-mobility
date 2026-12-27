-- The road maintenance building in a wood of its own (woodland_con.lua).
local con = require "hummer_age_of_mobility::/features/clean_maintenance/woodland_con.lua"

function data()
	local d = con.construction("road", _("DEPOTS_ROAD_MAINT_STATION_NAME"), _("DEPOTS_ROAD_MAINT_STATION_DESCRIPTION"))
	d.namePrefix = _("{townName} Maintenance Building")
	return d
end
