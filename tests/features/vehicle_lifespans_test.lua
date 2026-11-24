-- vehicle_lifespans: lifespans by carrier (road 15, rail 35, water 30,
-- air 25 years; trams as in vanilla), never shortened, other mods' vehicles by a
-- setting, vanilla as it is while off.
local T = ...

local f = T.feature("vehicle_lifespans")
local model = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"

local Y = model.YEAR_SECONDS

local function mdl(carrier, years)
	return { metadata = {
		transportVehicle = { carrier = carrier },
		maintenance = { lifespan = years and math.floor(years * Y + 0.5) or nil, runningCosts = -1 },
	} }
end

local function load(fileName, data, raw)
	local w = T.mock.world()
	w.modParams = raw or {}
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w.applyModifiers("loadModel", fileName, data), w
end

local function years(d)
	return d.metadata.maintenance.lifespan / Y
end

T.test("options: rail 35 years, other mods' vehicles too", function()
	local o = T.options({ f }, {}).vehicle_lifespans
	T.eq(o.enabled, true)
	T.eq(o.rail_years, 35)
	T.eq(o.other_mods, "all")
end)

T.test("units: vanilla's round values are years of 1461 s", function()
	T.eq(36525 / Y, 25); T.eq(29220 / Y, 20); T.eq(21915 / Y, 15)
end)

T.test("each kind gets its years (vanilla's values from base build 40444)", function()
	local cases = {
		{ "::/vehicle/bus/d40/d40.mdl", "ROAD", 15, 15 },
		{ "::/vehicle/truck/x/x.mdl", "ROAD", 10, 15 },
		-- trams keep vanilla's (a decision)
		{ "::/vehicle/tram/tatra_t4/tatra_t4.mdl", "TRAM", 25, 25 },
		{ "::/vehicle/tram/moscow_nuremberg/moscow_nuremberg.mdl", "TRAM", 12.5, 12.5 },
		{ "::/vehicle/train/br89/br89.mdl", "RAIL", 15, 35 },
		{ "::/vehicle/train/ice1_front/ice1_front.mdl", "RAIL", 25, 35 },
		{ "::/vehicle/waggon/bay_05/bay_05.mdl", "RAIL", 20, 35 },
		{ "::/vehicle/ship/x/x.mdl", "WATER", 25, 30 },
		{ "::/vehicle/plane/x/x.mdl", "AIR", 20, 25 },
	}
	for _, c in ipairs(cases) do
		local d = load(c[1], mdl(c[2], c[3]))
		T.near(years(d), c[4], 1e-3, c[1])
	end
end)

T.test("never shortened: a longer vanilla lifespan stays", function()
	-- trucks of 20 years, planes of 29, a 40-year locomotive
	T.near(years(load("::/vehicle/truck/a/a.mdl", mdl("ROAD", 20))), 20, 1e-3)
	T.near(years(load("::/vehicle/plane/a/a.mdl", mdl("AIR", 29))), 29, 1e-3)
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 40))), 40, 1e-3)
	-- rail at 30 (setting 1): a 35-year vanilla model is not cut to 30
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 25), { vehicle_lifespans__rail_years = 1 })), 30, 1e-3)
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 35), { vehicle_lifespans__rail_years = 1 })), 35, 1e-3)
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 25), { vehicle_lifespans__rail_years = 3 })), 40, 1e-3)
end)

T.test("other mods' vehicles: by the setting", function()
	T.near(years(load("some_mod_1::/vehicle/train/a/a.mdl", mdl("RAIL", 20))), 35, 1e-3)
	T.near(years(load("some_mod_1::/vehicle/train/a/a.mdl", mdl("RAIL", 20), { vehicle_lifespans__other_mods = 2 })), 20, 1e-3)
	-- vanilla still with "vanilla only"
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 20), { vehicle_lifespans__other_mods = 2 })), 35, 1e-3)
	T.eq(model.isVanilla("::/x.mdl"), true); T.eq(model.isVanilla("m::/x.mdl"), false); T.eq(model.isVanilla(nil), false)
end)

T.test("off: vanilla as it is", function()
	T.near(years(load("::/vehicle/train/a/a.mdl", mdl("RAIL", 20), { vehicle_lifespans = 1 })), 20, 1e-3)
end)

T.test("edge cases: not a vehicle, no lifespan, unknown carrier, odd data", function()
	local d = load("::/buildings/a.mdl", { metadata = { maintenance = { lifespan = 100 } } })
	T.eq(d.metadata.maintenance.lifespan, 100)
	d = load("::/vehicle/train/a/a.mdl", mdl("RAIL", nil))
	T.eq(d.metadata.maintenance.lifespan, nil)
	d = load("::/vehicle/train/a/a.mdl", { metadata = { transportVehicle = { carrier = "RAIL" } } })
	T.eq(d.metadata.maintenance, nil)
	d = load("::/vehicle/x/a.mdl", mdl("SPACE", 10))
	T.near(years(d), 10, 1e-3)
	T.eq(load("::/x.mdl", {}).metadata, nil)
	local zero = mdl("RAIL", 1); zero.metadata.maintenance.lifespan = 0
	T.eq(load("::/x.mdl", zero).metadata.maintenance.lifespan, 0)
end)

T.test("log: one line per carrier for its first lengthened model", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModel", "::/vehicle/train/a/a.mdl", mdl("RAIL", 20))
	w.applyModifiers("loadModel", "::/vehicle/train/b/b.mdl", mdl("RAIL", 25))
	w.applyModifiers("loadModel", "::/vehicle/tram/c/c.mdl", mdl("TRAM", 25))
	T.eq(w.logsWith("RAIL lifespan 20.0 -> 35.0 years"), 1)
	T.eq(w.logsWith("RAIL lifespan"), 1)
	T.eq(w.logsWith("TRAM lifespan"), 0)
end)

T.test("placeholders and nameless models", function()
	T.near(years(load("::/placeholders/x.mdl", mdl("RAIL", 20))), 20, 1e-3)
	T.near(years(load(nil, mdl("RAIL", 20))), 35, 1e-3)
	T.near(years(load(nil, mdl("RAIL", 20), { vehicle_lifespans__other_mods = 2 })), 20, 1e-3)
end)

T.test("GUI: ticks only while vehicle_aging is off", function()
	local w = T.mock.world()
	local fired = 0
	local t = 5000
	api.util.getApplicationTime = function() return t end
	api.gui = { fireReactEvent = function() fired = fired + 1 end }
	local gs = T.gameScript({ f }, w)
	gs.guiUpdate(nil, w.state, w.guiState)
	t = t + 3
	gs.guiUpdate(nil, w.state, w.guiState)
	T.eq(fired, 2)
	local aging = T.feature("vehicle_aging")
	gs = T.gameScript({ aging, f }, w)
	t = t + 3
	gs.guiUpdate(nil, w.state, w.guiState)
	-- one tick: vehicle_aging's
	T.eq(fired, 3)
	api.gui = nil
end)

T.test("per-model years: GG1 49, a longer setting wins, others unchanged", function()
	local gg1 = "::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl"
	-- vanilla's GG1 lifespan is 32873 s (22.5 years)
	T.near(years(load(gg1, mdl("RAIL", 22.5))), 49, 1e-3)
	T.near(years(load(gg1, mdl("RAIL", 22.5), { vehicle_lifespans__rail_years = 3 })), 49, 1e-3)
	local d = mdl("RAIL", 22.5)
	T.near(model.target(d, model.years(50), gg1) / Y, 50, 1e-3)
	T.near(model.target(d, model.years(35), gg1) / Y, 49, 1e-3)
	T.near(years(load("::/vehicle/train/br89/br89.mdl", mdl("RAIL", 15))), 35, 1e-3)
	-- another mod's copy of the same path is not vanilla's GG1
	T.near(years(load("x::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl", mdl("RAIL", 22.5))), 35, 1e-3)
	-- no file name: nothing special
	T.near(model.target(d, model.years(35)) / Y, 35, 1e-3)
end)

T.test("per-model years: off keeps vanilla's GG1", function()
	local d = load("::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl", mdl("RAIL", 22.5), { vehicle_lifespans = 1 })
	T.near(years(d), 22.5, 1e-3)
end)

T.test("per-model years: a GG1 file that is not a lifespan-bearing rail model is left alone", function()
	local gg1 = "::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl"
	T.eq(model.target(mdl("RAIL", nil), model.years(35), gg1), nil)
	T.eq(model.target({}, model.years(35), gg1), nil)
	local d = load(gg1, { metadata = {} })
	T.eq(d.metadata.maintenance, nil)
end)
