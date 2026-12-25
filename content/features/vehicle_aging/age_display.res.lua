-- Loads age_display.script.lua into the GUI when the game starts: its
-- prepare makes the age vanilla's windows show follow the powered vehicles
-- (age_display.lua, D-20261216-12) without replacing a base file, as
-- vehicle_emissions/shop.res.lua does for the shop.
function data()
	return {
		type = "react-replacement-config",
		data = {
			filePath = "hummer_age_of_mobility::/features/vehicle_aging/age_display.script",
			doReplaceFn = "prepare",
		},
	}
end
