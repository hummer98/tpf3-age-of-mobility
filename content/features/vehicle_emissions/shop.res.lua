-- Loads shop.script.lua into the GUI when the game starts: its prepare
-- puts AoM's noise and pollution values into vanilla's vehicle shop
-- (shop.lua, D-20261130-14) without replacing a base file.
function data()
	return {
		type = "react-replacement-config",
		data = {
			filePath = "hummer_age_of_mobility::/features/vehicle_emissions/shop.script",
			doReplaceFn = "prepare",
		},
	}
end
