-- The ageing line in the vehicle window: a plugin of vanilla's
-- VehicleEowExtensionPoint (gui/entity_window/vehicle/vehicle.tl), not a
-- replacement. Vanilla's cards are at 0 (notifications), 10 (basics), 50
-- (condition) and 70 (balance): 54 puts the line under the condition card,
-- whose age and maintenance it is about, and before UI Overhaul's
-- performance card (55), whose order it shared before, which left the two
-- in no fixed order.
function data()
	return {
		type = "react-plugin ::VehicleEowExtensionPoint",
		data = {
			filePath = "hummer_age_of_mobility::/features/vehicle_aging/vehicle_eow.script@AoM_VehicleAging",
			order = 54,
		},
	}
end
