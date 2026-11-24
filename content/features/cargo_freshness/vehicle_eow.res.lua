-- The freshness card in the vehicle window: a plugin of base's
-- VehicleEowExtensionPoint (gui/entity_window/vehicle/vehicle.tl). Base's
-- cards are at 0 (notifications), 10 (basics, with what the vehicle
-- carries), 50 (condition) and 70 (balance); 11 puts it right after what
-- the vehicle carries, which it is about (no other card at 11 in base or
-- the mods checked: -100, 1, 13, 54, 55, 75, 99, 100, 101).
function data()
	return {
		type = "react-plugin ::VehicleEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/cargo_freshness/vehicle_eow.script@AoM_CargoFreshness",
			order = 11,
		},
	}
end
