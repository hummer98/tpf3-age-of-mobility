-- Modest station emissions (decision D-20261115-16): stations and stops
-- themselves pollute about a quarter of vanilla and make less noise; the
-- vehicles, by drive and era, carry the emissions (vehicle_emissions).
-- Noise is kept higher than pollution (x0.5 = -3 dB against x0.25 = -6 dB)
-- because the design counts station noise as a real problem and vanilla's
-- station pollution as the overdone part.
-- The values are module metadata baked into a station when it is built, so
-- existing stations change only when rebuilt. How and why:
-- station_emissions/logic.lua.
local logic = require "hummer_age_of_mobility::/features/station_emissions/logic.lua"

local F = {}

F.id = "station_emissions"
F.name = { ja = "駅の公害・騒音を控えめに", en = "Modest station emissions" }
F.description = {
	ja = "駅・停留所・ターミナル（鉄道・バス・トラム・港・空港。旅客も貨物も）の建物やホームのモジュールが出す公害を約1/4、騒音を約1/2にする。公害の主役は車両（駆動方式と年式）にする。値は駅を建てた時点で決まる。駅の中の線路の分も同じ倍率。倉庫は変えない。",
	en = "Station, stop and terminal modules (rail, bus, tram, harbour, airport; passenger and cargo) make about 1/4 of their vanilla pollution and about 1/2 of their noise, so the vehicles (drive and era) carry the emissions. The values are fixed when a station is built. The tracks inside a station count the same. Warehouses are left alone.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "pollution",
		name = { ja = "駅の公害の倍率", en = "Station pollution multiplier" },
		tooltip = {
			ja = "駅のモジュールの公害に掛ける倍率（バニラに対して）。",
			en = "Multiplier on station modules' pollution (against vanilla).",
		},
		values = {
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 0.25, ja = "×0.25", en = "x0.25" },
			{ value = 0.1, ja = "×0.1", en = "x0.1" },
			{ value = 0, ja = "×0", en = "x0" },
		},
		default = 2,
	},
	{
		key = "noise",
		name = { ja = "駅の騒音の倍率", en = "Station noise multiplier" },
		tooltip = {
			ja = "駅のモジュールの騒音に掛ける倍率（バニラに対して。音の強さの値なので ×0.5 で −3 dB）。",
			en = "Multiplier on station modules' noise (against vanilla; the values are sound intensity, so x0.5 is -3 dB).",
		},
		values = {
			{ value = 1, ja = "×1（バニラ）", en = "x1 (vanilla)" },
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 0.25, ja = "×0.25", en = "x0.25" },
		},
		default = 2,
	},
}

-- one line for the first scaled module per install (modules load on a few
-- Lua states), keyed by ctx and weak like the other features' logs
local logged = setmetatable({}, { __mode = "k" })

F.modifiers = {
	loadModule = function(fileName, data, ctx)
		local original, out = logic.patch(fileName, data, { pollution = ctx.options.pollution, noise = ctx.options.noise })
		if original and not logged[ctx] then
			logged[ctx] = true
			ctx.log.info("station module emissions x" .. tostring(ctx.options.pollution) .. " pollution, x" ..
				tostring(ctx.options.noise) .. " noise; first: " .. tostring(fileName) .. " " ..
				tostring(original.pollution) .. "/" .. tostring(original.noise) .. " -> " ..
				tostring(out.pollution) .. "/" .. tostring(out.noise))
		end
		return data
	end,
}

return F
