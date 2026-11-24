local T = ...

local f = T.feature("station_emissions")
local logic = require "hummer_age_of_mobility::/features/station_emissions/logic.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

local function apply(raw, kind, fileName, data)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, raw), addModifier)
	return w.applyModifiers(kind or "loadModule", fileName, data), w
end

-- vanilla-shaped modules (base build 40444, stations/*.zip)
local function module(noise, pollution, extra)
	local d = {
		description = { attributes = { cost = { 12000, -1 }, maintenanceCost = { 2000, -1 } } },
		metadata = { emissionConfig = { noise = noise, pollution = pollution }, price = 12000, maintenanceCost = 2000 },
		updateScript = { fileName = "::/stations/rail/modular_station/modules.script@stairs.updateFn", params = {} },
	}
	for k, v in pairs(extra or {}) do d.metadata[k] = v end
	return d
end

local MODULES = {
	["::/stations/rail/modular_station/stairs.module.lua"] = { 1, 5 },
	["::/stations/rail/modular_station/platform_cargo_era_c_goods.module.lua"] = { 1, 10 },
	["::/stations/street/modular_street_station/passenger_platform.module.lua"] = { 1, 5 },
	["::/stations/water/passenger_dock_100_50.module.lua"] = { 4, 20 },
	["::/stations/air/airport/ap_terminal.module.lua"] = { 20, 80 },
	["other_mod::/stations/my_station/hall.module"] = { 2, 30 },
}

T.test("options: pollution x0.25 and noise x0.5 by default", function()
	local o = T.options({ f }, {})
	T.eq(o.station_emissions.enabled, true)
	T.eq(o.station_emissions.pollution, 0.25)
	T.eq(o.station_emissions.noise, 0.5)
	T.eq(T.options({ f }, { station_emissions__pollution = 4, station_emissions__noise = 1 }).station_emissions.pollution, 0)
	T.eq(T.options({ f }, { station_emissions__noise = 1 }).station_emissions.noise, 1)
end)

T.test("modifier: every station module (passenger, cargo, bus, harbour, airport, a mod's) is scaled", function()
	for fileName, v in pairs(MODULES) do
		local d = apply({}, nil, fileName, module(v[1], v[2]))
		T.near(d.metadata.emissionConfig.pollution, v[2] * 0.25, 1e-9, fileName)
		T.near(d.metadata.emissionConfig.noise, v[1] * 0.5, 1e-9, fileName)
		T.eq(d.metadata.price, 12000, "the rest of the module untouched")
		T.eq(d.metadata.maintenanceCost, 2000)
		T.eq(d.updateScript.fileName, "::/stations/rail/modular_station/modules.script@stairs.updateFn")
	end
end)

T.test("modifier: a station's track modules are scaled too, so a rail station is about 1/4 as a whole", function()
	-- platform 5 + small building 2 + two standard tracks (4 x 0.4 each,
	-- base mod.script.tl): vanilla 10.2
	local parts = { module(1, 5), module(1, 2), module(0, 1.6, { track = true }), module(0, 1.6, { track = true }) }
	local before, after = 0, 0
	for _, m in ipairs(parts) do
		before = before + m.metadata.emissionConfig.pollution
		after = after + apply({}, nil, "x.module", m).metadata.emissionConfig.pollution
	end
	T.near(before, 10.2, 1e-9)
	T.near(after, 10.2 * 0.25, 1e-9)
end)

T.test("modifier: the chosen factors, x0 included", function()
	local d = apply({ station_emissions__pollution = 1, station_emissions__noise = 3 }, nil, "x.module", module(2, 10))
	T.near(d.metadata.emissionConfig.pollution, 5, 1e-9)
	T.near(d.metadata.emissionConfig.noise, 0.5, 1e-9)
	local z = apply({ station_emissions__pollution = 4, station_emissions__noise = 1 }, nil, "x.module", module(2, 10))
	T.eq(z.metadata.emissionConfig.pollution, 0)
	T.eq(z.metadata.emissionConfig.noise, 2, "noise x1 = vanilla")
end)

T.test("modifier: a second pass scales from vanilla again, not twice", function()
	local d = apply({}, nil, "x.module", module(1, 10))
	d = apply({}, nil, "x.module", d)
	T.near(d.metadata.emissionConfig.pollution, 2.5, 1e-9)
	T.near(d.metadata.emissionConfig.noise, 0.5, 1e-9)
	d = apply({ station_emissions__pollution = 1 }, nil, "x.module", d)
	T.near(d.metadata.emissionConfig.pollution, 5, 1e-9, "a new factor, from vanilla")
	T.eq(d.metadata[logic.MARKER].pollution, 10)
end)

T.test("modifier: a shared emissionConfig table is not changed in place", function()
	local shared = { noise = 1, pollution = 10, extra = "x" }
	local a = { metadata = { emissionConfig = shared } }
	apply({}, nil, "a.module", a)
	T.eq(shared.pollution, 10)
	T.eq(shared.noise, 1)
	T.eq(a.metadata.emissionConfig.extra, "x", "other fields copied")
	T.near(a.metadata.emissionConfig.pollution, 2.5, 1e-9)
end)

T.test("modifier: warehouse modules, modules without emissions, odd data are left alone", function()
	local wh = module(20, 50); wh.type = "warehouse_large"
	T.eq(apply({}, nil, "::/warehouses/wh_bulk.module.lua", wh).metadata.emissionConfig.pollution, 50, "warehouse by type")
	T.eq(apply({}, nil, "::/warehouses/wh_goods.module.lua", module(20, 50)).metadata.emissionConfig.pollution, 50, "warehouse by path")
	local wsmall = module(20, 50); wsmall.type = "warehouse_small"
	T.eq(apply({}, nil, "mod::/x/y.module", wsmall).metadata.emissionConfig.noise, 20, "a mod's warehouse module")
	local plain = { metadata = { price = 1 } }
	T.eq(apply({}, nil, "x.module", plain).metadata.emissionConfig, nil, "no emissionConfig")
	T.eq(apply({}, nil, "x.module", nil), nil, "nil data")
	T.eq(apply({}, nil, "x.module", {}).metadata, nil, "no metadata")
	local ud = T.mock.userdata({ 1 })
	T.eq(apply({}, nil, "x.module", { metadata = ud }).metadata, ud, "userdata metadata")
	local str = apply({}, nil, "x.module", { metadata = { emissionConfig = { noise = "a", pollution = nil } } })
	T.eq(str.metadata.emissionConfig.noise, "a", "non-numbers kept")
	T.eq(str.metadata.emissionConfig.pollution, nil)
	-- a cycle in the module table must not hang anything
	local cyc = module(1, 4); cyc.metadata.self = cyc.metadata
	T.near(apply({}, nil, "x.module", cyc).metadata.emissionConfig.pollution, 1, 1e-9)
end)

T.test("modifier: only modules; constructions and models with emissionConfig-like data are not touched", function()
	local con = module(1, 10)
	T.eq(apply({}, "loadConstruction", "::/stations/rail/x.con", con).metadata.emissionConfig.pollution, 10)
	T.eq(apply({}, "loadModel", "::/stations/rail/x.mdl", module(1, 10)).metadata.emissionConfig.pollution, 10)
end)

T.test("switched off: modules stay vanilla", function()
	local d, w = apply({ station_emissions = 1 }, nil, "::/stations/rail/modular_station/stairs.module.lua", module(1, 5))
	T.eq(d.metadata.emissionConfig.pollution, 5)
	T.eq(d.metadata.emissionConfig.noise, 1)
	T.eq(d.metadata[logic.MARKER], nil)
	T.eq(w.logsWith("station module"), 0)
end)

T.test("log: one line per install, with the first module", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModule", "a.module", module(1, 8))
	w.applyModifiers("loadModule", "b.module", module(1, 8))
	T.eq(w.logsWith("station module emissions"), 1)
	T.eq(w.logsWith("first: a.module 8/1 -> 2/0.5"), 1)
end)

T.test("AoM window: a line in the pollution tab naming the chosen factor", function()
	local line = tabs.rowsOf("station_emissions")
	T.truthy(line, "listed")
	T.eq(line.tab, "pollution")
	local item
	for _, r in ipairs(line.rows) do if r.option then item = r end end
	T.eq(item.option[2], "pollution")
	T.truthy(item.res.ja:find("{1}", 1, true) and item.res.en:find("{1}", 1, true))
	T.truthy(item.res.ja:find("バニラ", 1, true) and not item.res.ja:find("本体", 1, true))
end)
