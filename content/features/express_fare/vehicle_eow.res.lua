-- The express fare card in the vehicle window: a plugin of base's
-- VehicleEowExtensionPoint (gui/entity_window/vehicle/vehicle.tl). 12: after
-- the freshness card (11, what the vehicle carries), before the ageing
-- line (54) and UI Overhaul's performance card (55) (the design's "3c",
-- D-20261118-03); no other card at 12 in base or the mods checked (-100,
-- 1, 13, 54, 55, 75, 99, 100, 101).
function data()
	return {
		type = "react-plugin ::VehicleEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/express_fare/vehicle_eow.script@AoM_ExpressFareVehicle",
			order = 12,
		},
	}
end
