-- vehicle_lifespans: lifespans by carrier (road 15, rail 35, water 30,
-- air 25 years; powered trams as in vanilla, unpowered rail and tram models
-- the rail years), never shortened, other mods' vehicles by a setting,
-- vanilla as it is while off.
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

------------------------------------------------------------------------
-- Unpowered models: rail and tram ones get the rail years, as the
-- locomotives (D-20261206-15, which replaced the 200 years of
-- D-20261206-10); the first spec's 8 cases, with the rail years in place
-- of 200
------------------------------------------------------------------------

local function land(carrier, years, engines)
	local d = mdl(carrier, years)
	d.metadata.landVehicle = { engines = engines }
	return d
end

local LOCO = { { power = 4200, tractiveEffort = 300, type = "ELECTRIC" } }

T.test("unpowered: no fixed long value; RAIL and TRAM follow the rail years", function()
	T.eq(model.UNPOWERED_YEARS, nil)
	T.eq(model.UNPOWERED_AS_RAIL.RAIL, true); T.eq(model.UNPOWERED_AS_RAIL.TRAM, true)
	T.eq(model.UNPOWERED_AS_RAIL.ROAD, nil)
	T.eq(model.target(land("RAIL", 25, {}), model.years(35)), 35 * Y)
	T.eq(model.target(land("TRAM", 25, {}), model.years(40)), 40 * Y)
end)

T.test("unpowered 1: engines empty -> the rail years on rail and tram; road keeps its rule", function()
	T.near(years(load("::/vehicle/waggon/a/a.mdl", land("RAIL", 25, {}))), 35, 1e-3)
	T.near(years(load("::/vehicle/tram/b/b.mdl", land("TRAM", 25, {}))), 35, 1e-3)
	-- road: its own 15 years, not the rail years
	T.near(years(load("::/vehicle/truck/t/t.mdl", land("ROAD", 10, {}))), 15, 1e-3)
	T.near(years(load("::/vehicle/truck/t/t.mdl", land("ROAD", 10, {}), { vehicle_lifespans__rail_years = 3 })), 15, 1e-3)
	T.near(years(load("::/vehicle/truck/t/t.mdl", land("ROAD", 20, {}))), 20, 1e-3, "never shortened")
end)

T.test("unpowered: the rail setting (30 / 40) moves rail and tram wagons with the locomotives", function()
	for _, c in ipairs({ { 1, 30 }, { 3, 40 } }) do
		local raw = { vehicle_lifespans__rail_years = c[1] }
		T.near(years(load("::/vehicle/waggon/a/a.mdl", land("RAIL", 25, {}), raw)), c[2], 1e-3)
		T.near(years(load("::/vehicle/tram/b/b.mdl", land("TRAM", 25, {}), raw)), c[2], 1e-3)
		T.near(years(load("::/vehicle/train/br89/br89.mdl", land("RAIL", 15, LOCO), raw)), c[2], 1e-3)
		-- a powered tram stays vanilla's whatever the setting
		T.near(years(load("::/vehicle/tram/t4/t4.mdl", land("TRAM", 25, LOCO), raw)), 25, 1e-3)
	end
end)

T.test("unpowered 2: engines all of power 0 (or none) -> the rail years", function()
	local e = { { power = 0, type = "ELECTRIC" }, { tractiveEffort = 10 } }
	T.near(years(load("::/vehicle/train/x/x.mdl", land("RAIL", 20, e))), 35, 1e-3)
	T.near(years(load("::/vehicle/tram/x/x.mdl", land("TRAM", 20, { { power = 0 } }))), 35, 1e-3)
	-- the older single engine without power counts as a read list
	local d = mdl("TRAM", 20); d.metadata.landVehicle = { engine = { power = 0 } }
	T.near(years(load("::/vehicle/tram/o/o.mdl", d)), 35, 1e-3)
end)

T.test("unpowered 3: a powered model keeps its carrier's rule (trams vanilla's)", function()
	T.near(years(load("::/vehicle/train/br89/br89.mdl", land("RAIL", 15, LOCO))), 35, 1e-3)
	T.near(years(load("::/vehicle/train/br89/br89.mdl", land("RAIL", 15, LOCO), { vehicle_lifespans__rail_years = 1 })), 30, 1e-3)
	T.near(years(load("::/vehicle/tram/t4/t4.mdl", land("TRAM", 25, LOCO))), 25, 1e-3)
	T.near(years(load("::/vehicle/tram/t4/t4.mdl", land("TRAM", 12.5, LOCO))), 12.5, 1e-3)
	T.near(years(load("::/vehicle/bus/b/b.mdl", land("ROAD", 10, LOCO))), 15, 1e-3)
	-- one powered engine among unpowered ones is powered
	T.near(years(load("::/vehicle/tram/m/m.mdl", land("TRAM", 20, { { power = 0 }, { power = 500 } }))), 20, 1e-3)
	-- the older single engine
	local d = mdl("TRAM", 20); d.metadata.landVehicle = { engine = { power = 800 } }
	T.near(years(load("::/vehicle/tram/o/o.mdl", d)), 20, 1e-3)
	-- GG1's own years stay
	T.near(years(load("::/vehicle/train/class_prr_gg1/class_prr_gg1.mdl", land("RAIL", 22.5, LOCO))), 49, 1e-3)
end)

T.test("unpowered 4: engines nil -> not the unpowered rule, the carrier's rule only", function()
	T.near(years(load("::/vehicle/waggon/a/a.mdl", land("RAIL", 25, nil))), 35, 1e-3)
	T.near(years(load("::/vehicle/tram/a/a.mdl", land("TRAM", 25, nil))), 25, 1e-3)
end)

T.test("unpowered 5: no landVehicle -> the carrier's rule (ships, planes, odd data)", function()
	T.near(years(load("::/vehicle/waggon/a/a.mdl", mdl("RAIL", 25))), 35, 1e-3)
	T.near(years(load("::/vehicle/tram/a/a.mdl", mdl("TRAM", 25))), 25, 1e-3)
	local ship = mdl("WATER", 25); ship.metadata.waterVehicle = {}
	T.near(years(load("::/vehicle/ship/a/a.mdl", ship)), 30, 1e-3)
	local plane = mdl("AIR", 20); plane.metadata.airVehicle = {}
	T.near(years(load("::/vehicle/plane/a/a.mdl", plane)), 25, 1e-3)
end)

T.test("unpowered 6: no lifespan or one of 0 or less -> left as it is", function()
	T.eq(load("::/vehicle/waggon/a/a.mdl", land("RAIL", nil, {})).metadata.maintenance.lifespan, nil)
	for _, v in ipairs({ 0, -1 }) do
		local d = land("TRAM", 1, {}); d.metadata.maintenance.lifespan = v
		T.eq(load("::/vehicle/tram/a/a.mdl", d).metadata.maintenance.lifespan, v)
		T.eq(model.target(d, model.years(35)), nil)
	end
	local d = land("RAIL", 1, {}); d.metadata.maintenance = nil
	T.eq(load("::/vehicle/waggon/a/a.mdl", d).metadata.maintenance, nil)
end)

T.test("unpowered 7: longer than the rail years -> not shortened; exactly as long untouched", function()
	T.near(years(load("::/vehicle/waggon/a/a.mdl", land("RAIL", 40, {}))), 40, 1e-3)
	T.near(years(load("::/vehicle/tram/a/a.mdl", land("TRAM", 40, {}))), 40, 1e-3)
	T.eq(model.target(land("RAIL", 40, {}), model.years(35)), nil)
	T.eq(model.target(land("TRAM", 35, {}), model.years(35)), nil)
end)

T.test("unpowered 8: other mods' models with other_mods = vanilla -> left as they are", function()
	T.near(years(load("some_mod_1::/vehicle/waggon/a/a.mdl", land("RAIL", 25, {}), { vehicle_lifespans__other_mods = 2 })), 25, 1e-3)
	T.near(years(load("some_mod_1::/vehicle/tram/a/a.mdl", land("TRAM", 25, {}), { vehicle_lifespans__other_mods = 2 })), 25, 1e-3)
	-- "all" (the initial setting): theirs too
	T.near(years(load("some_mod_1::/vehicle/waggon/a/a.mdl", land("RAIL", 25, {}))), 35, 1e-3)
	T.near(years(load("some_mod_1::/vehicle/tram/a/a.mdl", land("TRAM", 25, {}))), 35, 1e-3)
end)

T.test("unpowered: placeholders and off are left alone; the log names the rule", function()
	T.near(years(load("::/placeholders/missing_x.mdl", land("RAIL", 20, {}))), 20, 1e-3)
	T.near(years(load("::/vehicle/waggon/a/a.mdl", land("RAIL", 20, {}), { vehicle_lifespans = 1 })), 20, 1e-3)
	T.near(years(load("::/vehicle/tram/a/a.mdl", land("TRAM", 20, {}), { vehicle_lifespans = 1 })), 20, 1e-3)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModel", "::/vehicle/waggon/a/a.mdl", land("RAIL", 20, {}))
	w.applyModifiers("loadModel", "::/vehicle/waggon/b/b.mdl", land("RAIL", 20, {}))
	w.applyModifiers("loadModel", "::/vehicle/tram/c/c.mdl", land("TRAM", 25, {}))
	w.applyModifiers("loadModel", "::/vehicle/tram/d/d.mdl", land("TRAM", 25, LOCO))
	w.applyModifiers("loadModel", "::/vehicle/truck/e/e.mdl", land("ROAD", 10, {}))
	T.eq(w.logsWith("RAIL unpowered lifespan 20.0 -> 35.0 years"), 1)
	T.eq(w.logsWith("TRAM unpowered lifespan 25.0 -> 35.0 years"), 1)
	T.eq(w.logsWith("TRAM lifespan"), 0)
	T.eq(w.logsWith("ROAD unpowered"), 0)
	T.eq(w.logsWith("ROAD lifespan 10.0 -> 15.0 years"), 1)
end)

T.test("poweredOf (shared with vehicle_aging): true, false, nil and the missing list", function()
	T.eq(model.poweredOf({ landVehicle = { engines = LOCO } }), true)
	T.eq(model.poweredOf({ landVehicle = { engines = {} } }), false)
	local p, noList = model.poweredOf({ landVehicle = {} })
	T.eq(p, false); T.eq(noList, true)
	p, noList = model.poweredOf({ landVehicle = { engines = {} } })
	T.eq(noList, false)
	T.eq(model.poweredOf({ waterVehicle = {} }), true)
	T.eq(model.poweredOf({ airVehicle = {} }), true)
	T.eq(model.poweredOf({}), nil)
	T.eq(model.poweredOf(nil), nil)
	T.eq(model.poweredOf({ landVehicle = { engines = { "x", 3 } } }), false)
	-- an engine object that cannot be indexed (userdata in game) and a list
	-- whose length cannot be taken
	local bad = setmetatable({}, { __index = function() error("no field") end })
	T.eq(model.poweredOf(bad), nil)
	local noLen = setmetatable({}, { __len = function() error("no length") end })
	T.eq(model.poweredOf({ landVehicle = { engines = noLen } }), nil)
	-- a cycle does no harm
	local cyc = { landVehicle = {} }; cyc.landVehicle.engines = { cyc }
	T.eq(model.poweredOf(cyc), false)
end)

T.test("texts: the AoM window says unpowered tram cars take the rail lifespan; no 200 in the settings", function()
	local rows = require("hummer_age_of_mobility::/features/aom_window/tabs.lua").rowsOf("vehicle_lifespans").rows
	T.eq(rows[1].cond.ja, "鉄道の車両と、トラムの動力のない車両の耐用年数")
	T.eq(rows[1].cond.en, "Lifespan of rail vehicles and unpowered tram cars")
	for _, t in ipairs({ f.description.ja, f.description.en, f.params[1].name.ja, f.params[1].name.en,
		f.params[1].tooltip.ja, f.params[1].tooltip.en }) do
		T.eq(t:find("200", 1, true), nil, t)
	end
	T.eq(f.params[1].name.en, "Rail vehicle lifespan")
end)

T.test("texts: the years the description names are the model's; the 35 is both the rail setting's initial value and M.YEARS.RAIL", function()
	local p = f.params[1]
	T.eq(p.key, "rail_years")
	local initial = p.values[p.default].value
	T.eq(initial, model.YEARS.RAIL)
	T.eq(T.options({ f }, {}).vehicle_lifespans.rail_years, model.YEARS.RAIL)
	local y = model.YEARS
	T.truthy(f.description.ja:find("バス・トラックは" .. y.ROAD .. "年、船は" .. y.WATER .. "年、飛行機は" .. y.AIR .. "年です。", 1, true))
	T.truthy(f.description.en:find("Buses and trucks last " .. y.ROAD .. " years, ships " .. y.WATER .. " and planes " .. y.AIR .. ".", 1, true))
end)
