-- ship_rework: the one table of numbers against the specification's, the
-- running cost formula (its examples, caps and floors, planing ships,
-- ships not in the table), the loadModel modifier's order and its pricing
-- again through base's addCostMetadata (a fake here), and off = untouched.
local T = ...

local f = T.feature("ship_rework")
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
local fishing = require "hummer_age_of_mobility::/features/ship_rework/fishing.lua"

local BASE = apply.BASE_MODULES[1]

-- a fake of base's model_metadata_util: base's water formula (mc =
-- round(topSpeed x 0.65 x capacity / 4 x c); price = round(mc x 6 x
-- priceScale), runningCosts = round(mc x runningCostScale), each only when
-- it is below 0), and what it saw when called
local function fakeBase()
	local B = { calls = {} }
	local c = 3.7 * 365 * 4 / 2 * 0.5 / 2
	function B.addCostMetadata(fileName, data)
		local md = data.metadata
		B.calls[#B.calls + 1] = { fileName = fileName, price = md.cost.price, runningCosts = md.maintenance.runningCosts,
			scale = md.maintenance.runningCostScale }
		if md.cost.price >= 0 and md.maintenance.runningCosts >= 0 then return data end
		local cap = 0
		for _, comp in ipairs(md.transportVehicle.compartments or {}) do
			local best = 0
			for _, lc in ipairs(comp.loadConfigs or {}) do
				if lc.cargoEntry then best = math.max(best, lc.cargoEntry.capacity or 0) end
			end
			cap = cap + best
		end
		local mc = math.floor(md.waterVehicle.topSpeed * 0.65 * cap / 4 * c + 0.5)
		if md.cost.price < 0 then md.cost.price = math.floor(mc * 6 * (md.cost.priceScale or 1) + 0.5) end
		if md.maintenance.runningCosts < 0 then
			md.maintenance.runningCosts = math.floor(mc * (md.maintenance.runningCostScale or 1) + 0.5)
		end
		return data
	end
	return B
end

local function withBase(B, fn)
	local old = package.loaded[BASE]
	package.loaded[BASE] = B
	apply.resetBase()
	local ok, err = pcall(fn)
	package.loaded[BASE] = old
	apply.resetBase()
	if not ok then error(err, 0) end
end

local function cfg(classes, mdlCapacity, types)
	return { cargoEntry = { capacity = mdlCapacity, cargoTypeSet = {
		cargoClassesIncluded = classes, cargoClassesExcluded = {}, cargoTypesIncluded = types or {}, cargoTypesExcluded = {},
	} } }
end

-- a ship model as loadModel gets it (already priced by base: positive
-- price and runningCosts); comps: list of compartments, each a list of
-- load configs
local function ship(kmh, comps, extra)
	local compartments = {}
	for i, lcs in ipairs(comps) do compartments[i] = { loadConfigs = lcs } end
	local d = { metadata = {
		availability = { yearFrom = 1900, yearTo = 1930 },
		cost = { price = 123456 },
		maintenance = { lifespan = 36525, runningCosts = 20000 },
		transportVehicle = { carrier = "WATER", compartments = compartments, loadSpeed = 20, transportModes = { "SMALL_SHIP" } },
		waterVehicle = { topSpeed = kmh / 3.6, weightMaxPayload = 24000 },
	} }
	for k, v in pairs(extra or {}) do d.metadata[k] = v end
	return d
end

local function load(fileName, data, raw)
	local w = T.mock.world()
	w.modParams = raw or {}
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w.applyModifiers("loadModel", fileName, data), w
end

local function file(name, mod) return (mod or "") .. "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

------------------------------------------------------------------------
-- options and registration
------------------------------------------------------------------------

T.test("options: on by default, no further settings", function()
	local o = T.options({ f }, {}).ship_rework
	T.eq(o.enabled, true)
	local n = 0
	for _ in pairs(o) do n = n + 1 end
	T.eq(n, 1)
	T.truthy(f.modifiers.loadModel and f.modifiers.loadConstruction, "both modifiers")
end)

------------------------------------------------------------------------
-- the table against the specification (ship_rework_stage1_spec, section 1)
------------------------------------------------------------------------

-- THE ONE PLACE with the specification's numbers in the tests (its
-- table in section 1, as changed in section 7, and the formula's examples
-- in section 2). Every other test computes what it expects from table.lua
-- (tbl.rowOf ...), so a playtest change edits table.lua and this block.
-- { id, file, capacity now, new, km/h now, new, loadSpeed now, new, other }
-- copied from the specification's table by hand; nil = "unchanged".
-- Ship roles by the speed in port (ship_role_speed_spec_20261124, section
-- 2 with section 8): the general cargo ships' loadSpeed, the fishing
-- boats' capacity and loadSpeed, the Votrans Towboat Cargo bulk only, and
-- three sale ends (zoroaster, sydfart, votrans_tanker); section 9: the
-- Sydfart at 22 km/h
local SPEC = {
	{ "zoroaster", "zoroaster_v03", 45, 90, 22, nil, 20, nil, { yearTo = 1935, wasYearTo = 1910 } },
	{ "wilhelm", "wilhelm_v02", 38, nil, 22, nil, 20, 12, { cargo = "cargo_only" } },
	{ "dunara_castle", nil, 40, 150, 20, nil, 20, 12, { cargo = "cargo_only" } },
	{ "sydfart", nil, 20, 140, 30, 22, 20, 12, { yearTo = 1950, wasYearTo = 1930 } },
	{ "sternwheeler", nil, 30, 56, 40, 20, 10, nil },
	{ "terra_nova", nil, 50, 200, 45, 30, 30, 18, { yearTo = 1990, wasYearTo = 1975 } },
	{ "votrans_universal", nil, 30, 260, 33, nil, 20, 25, { cargo = "bulk_only" } },
	{ "votrans_tanker", nil, 30, 260, 33, nil, 20, 25, { yearTo = 1996, wasYearTo = 1990 } },
	{ "wopper", nil, 40, 120, 30, nil, 25, 15, { yearTo = 0, wasYearTo = 2005 } },
	{ "tora_typ", nil, 80, 320, 40, nil, 25, nil, { cargo = "goods_only", yearFrom = 1966, wasYearFrom = 1970 } },
	{ "herkules_xi_universal", nil, 60, 280, 32, nil, 20, 25 },
	{ "damen_tanker", nil, 80, 180, 28, nil, 30, nil },
	{ "luise_deymann", nil, 120, 400, 30, nil, 35, nil },
	{ "virgo_universal", nil, 80, 400, 40, nil, 15, 30, { cargo = "goods_only" } },
	{ "yara_birkeland", nil, 120, 640, 42, nil, 10, 35, { cargo = "goods_only" } },
	{ "ps_trillium", nil, nil, nil, 35, 20, nil, nil },
	{ "ds_schaffhausen", "ds_schaffhausen_v02", 66, nil, 32, nil, 40, nil, { cargo = "passengers_only" } },
	{ "british_columbia", nil, 10, 40, nil, nil, 10, 40, { cargo = "fish_only" } },
	{ "kakadua", nil, 15, 60, nil, nil, 20, 40, { cargo = "fish_only" } },
	{ "baltica", nil, 20, 80, nil, nil, 20, 40, { cargo = "fish_only" } },
	-- stage 2 (ship_rework_stage2_spec, sections 2 and 3): the small ferry,
	-- AoM's own file (its "was" is the file's: hidden, -1 / -1)
	{ "aom_ferry_small", nil, nil, nil, 38, nil, 15, nil, { yearFrom = 1850, wasYearFrom = -1, yearTo = 1960, wasYearTo = -1 } },
	-- the planing launch (section 3 and 8): AoM's own file, from 1930, no end
	{ "aom_planing_launch", nil, nil, nil, 50, nil, 20, nil, { yearFrom = 1930, wasYearFrom = -1, yearTo = 0, wasYearTo = -1 } },
}

-- stage 2's container yard (ship_rework_stage2_spec, section 1): its
-- goods loading speed and quay length, the drafts a playtest may change
local SPEC_YARD = { loadSpeedModifier = 8, length = 100 }

-- the formula's examples (section 2): { id, speed factor, size factor },
-- +-0.01. A ship in the table takes its km/h and capacity from SPEC (the
-- new value, else the one now); the others give theirs: { km/h, cargo
-- capacity shown, planing, passengers only }
local SPEC_EXAMPLES = {
	{ "sydfart", 1.00, 0.89 },
	{ "votrans_universal", 1.10, 0.73 },
	{ "tora_typ", 1.33, 0.68 },
	{ "yara_birkeland", 1.40, 0.54 },
	{ "hovercraft_ap1_88", 2.00, 1, { 90, 0, true, true } },
	{ "ds_schaffhausen", 1.07, 1, { nil, 0, false, true } },
	{ "sternwheeler", 1.00, 1 },
}

T.test("table: the container yard's loading speed and quay length are the specification's", function()
	for k, v in pairs(SPEC_YARD) do T.eq(tbl.YARD[k], v, "YARD." .. k) end
end)

T.test("table: every row of the specification, and no other", function()
	T.eq(#tbl.SHIPS, #SPEC, "row count")
	for i, s in ipairs(SPEC) do
		local r = tbl.SHIPS[i]
		local id = s[1]
		local other = s[9] or {}
		T.eq(r.id, id, "row " .. i)
		T.eq(r.file, s[2], id .. " file")
		T.eq(r.official == true, s[2] ~= nil, id .. " official")
		local was = r.was or {}
		T.eq(was.capacity, s[3], id .. " was capacity")
		T.eq(r.capacity, s[4], id .. " capacity")
		T.eq(was.topSpeed, s[5], id .. " was topSpeed")
		T.eq(r.topSpeed, s[6], id .. " topSpeed")
		T.eq(was.loadSpeed, s[7], id .. " was loadSpeed")
		T.eq(r.loadSpeed, s[8], id .. " loadSpeed")
		T.eq(r.cargo, other.cargo, id .. " cargo")
		T.eq(r.yearTo, other.yearTo, id .. " yearTo")
		T.eq(was.yearTo, other.wasYearTo, id .. " was yearTo")
		T.eq(r.yearFrom, other.yearFrom, id .. " yearFrom")
		T.eq(was.yearFrom, other.wasYearFrom, id .. " was yearFrom")
		-- nothing else in a row: a typo (topspeed) would be read by no one
		for k in pairs(r) do
			T.truthy(({ id = 1, file = 1, official = 1, was = 1, capacity = 1, topSpeed = 1, loadSpeed = 1, yearFrom = 1, yearTo = 1, cargo = 1 })[k],
				id .. ": unknown field " .. tostring(k))
		end
	end
end)

T.test("table: the planing list, the .mdl unit, the formula's constants", function()
	T.eq(tbl.PLANING.hovercraft_ap1_88, true)
	T.eq(tbl.PLANING.oita_hovercraft, true)
	T.eq(tbl.PLANING.damen_ferry, true)
	T.eq(tbl.PLANING.aom_planing_launch, true, "stage 2: AoM's own planing launch")
	local n = 0
	for _ in pairs(tbl.PLANING) do n = n + 1 end
	T.eq(n, 4)
	T.eq(tbl.CAPACITY_UNIT, 4)
	T.eq(tbl.COST.SPEED_BASE, 30); T.eq(tbl.COST.SPEED_CAP, 3); T.eq(tbl.COST.PLANING_SLOPE, 0.5)
	T.eq(tbl.COST.SIZE_BASE, 100); T.near(tbl.COST.SIZE_EXP, -1 / 3, 1e-12); T.eq(tbl.COST.SIZE_FLOOR, 0.5)
end)

T.test("table: rows by file name, official mods' versioned names, any mod's folder", function()
	T.eq(tbl.rowOf(file("sydfart")).id, "sydfart")
	T.eq(tbl.rowOf(file("ds_schaffhausen_v02", "ug_legacy_ships_1")).id, "ds_schaffhausen")
	T.eq(tbl.rowOf(file("wilhelm_v02", "x")).id, "wilhelm")
	T.eq(tbl.rowOf(file("zoroaster_v03", "x")).id, "zoroaster")
	-- the unversioned name is not the official file
	T.eq(tbl.rowOf(file("ds_schaffhausen")), nil)
	T.eq(tbl.rowOf("::\\vehicle\\ship\\tora_typ\\tora_typ.mdl").id, "tora_typ")
	-- not the folder's own name: some other model in it
	T.eq(tbl.rowOf("::/vehicle/ship/sydfart/sydfart_lod.mdl"), nil)
	T.eq(tbl.rowOf(nil), nil); T.eq(tbl.rowOf(""), nil); T.eq(tbl.rowOf({}), nil)
	T.eq(tbl.isPlaning(file("damen_ferry")), true); T.eq(tbl.isPlaning(file("damen_tanker")), false)
end)

------------------------------------------------------------------------
-- the formula (section 2)
------------------------------------------------------------------------

T.test("formula: the specification's examples (+-0.01), on SPEC's and table.lua's numbers", function()
	local spec = {}
	for _, r in ipairs(SPEC) do spec[r[1]] = r end
	for _, ex in ipairs(SPEC_EXAMPLES) do
		local id, given = ex[1], ex[4] or {}
		local r = spec[id]
		local kmh = given[1] or (r and (r[6] or r[5]))
		local cap = given[2] or (r and (r[4] or r[3]))
		T.truthy(kmh and cap, id .. ": inputs")
		local s, sp, sz = cost.scale(kmh, cap, given[3] == true, given[4] == true)
		T.near(sp, ex[2], 0.01, id .. " speed")
		T.near(sz, ex[3], 0.01, id .. " size")
		T.near(s, sp * sz, 1e-12, id .. " product")
		-- and the same from table.lua's row, where there is one
		local row
		for _, x in ipairs(tbl.SHIPS) do if x.id == id then row = x end end
		if row then
			local _, sp2, sz2 = cost.scale(row.topSpeed or row.was.topSpeed, given[2] or row.capacity or row.was.capacity,
				false, given[4] == true)
			T.near(sp2, sp, 1e-12, id .. " speed from table.lua")
			T.near(sz2, sz, 1e-12, id .. " size from table.lua")
		end
	end
end)

T.test("formula: caps and floors", function()
	-- speed: not below 1, at most 3
	T.eq(cost.speedFactor(10), 1); T.eq(cost.speedFactor(0), 1); T.eq(cost.speedFactor(nil), 1)
	T.eq(cost.speedFactor(90), 3); T.eq(cost.speedFactor(200), 3)
	T.near(cost.speedFactor(45), 1.5, 1e-12)
	-- planing: half the slope, the same bounds
	T.near(cost.speedFactor(75, true), 1.75, 1e-12)
	T.near(cost.speedFactor(100, true), 1 + 0.5 * (100 / 30 - 1), 1e-12)
	T.eq(cost.speedFactor(20, true), 1)
	T.eq(cost.speedFactor(500, true), 3)
	-- size: at most 1 (small ships are not dearer), at least 0.5
	T.eq(cost.sizeFactor(50), 1); T.eq(cost.sizeFactor(100), 1)
	T.near(cost.sizeFactor(800), 0.5, 1e-12)
	T.eq(cost.sizeFactor(5000), 0.5)
	T.eq(cost.sizeFactor(5000, true), 1, "passengers only")
	T.eq(cost.sizeFactor(0), 1); T.eq(cost.sizeFactor(nil), 1); T.eq(cost.sizeFactor(-5), 1)
end)

T.test("design: a bigger ship costs less per unit of capacity at the same speed", function()
	-- base's running costs are mc x scale with mc in proportion to capacity
	-- x speed, so the cost per unit of capacity goes as the scale
	local last = math.huge
	for cap = 100, 800, 50 do
		local s = cost.scale(30, cap)
		T.truthy(s < last, "capacity " .. cap .. ": " .. s)
		last = s
	end
	-- and through the whole path: two ships at 30 km/h, 140 and 640 shown
	withBase(fakeBase(), function()
		local small = load(file("x_small", "m"), ship(30, { { cfg({ "BULK" }, 560) } }))
		local big = load(file("x_big", "m"), ship(30, { { cfg({ "BULK" }, 2560) } }))
		local perSmall = small.metadata.maintenance.runningCosts / 140
		local perBig = big.metadata.maintenance.runningCosts / 640
		T.truthy(perBig < perSmall, perBig .. " < " .. perSmall)
	end)
end)

T.test("design: a faster ship gets a higher scale", function()
	local last = 0
	for kmh = 30, 90, 5 do
		local s = cost.scale(kmh, 200)
		T.truthy(s > last, kmh .. " km/h: " .. s)
		last = s
	end
	T.truthy(cost.scale(60, 200, true) < cost.scale(60, 200, false), "planing is gentler")
	T.truthy(cost.scale(60, 200, true) > cost.scale(30, 200, true), "but still rises")
end)

T.test("reading: shown capacity per compartment rounded up, largest load config, cargo side, passengers only", function()
	-- sternwheeler as vanilla has it: 2 x (passengers 60, universal 60)
	local tv = ship(40, {
		{ cfg({ "PASSENGERS" }, 60), cfg({ "UNIVERSAL" }, 60) },
		{ cfg({ "PASSENGERS" }, 60), cfg({ "UNIVERSAL" }, 60) },
	}).metadata.transportVehicle
	T.eq(cost.shownCapacity(tv), 30)
	T.eq(cost.cargoCapacity(tv), 30)
	T.eq(cost.passengersOnly(tv), false)
	-- the size factor's capacity leaves the seats out (shown 60, cargo 10)
	local mixed = ship(30, { { cfg({ "PASSENGERS" }, 240), cfg({ "UNIVERSAL" }, 40) } }).metadata.transportVehicle
	T.eq(cost.shownCapacity(mixed), 60); T.eq(cost.cargoCapacity(mixed), 10)
	T.eq(cost.cargoCapacity(ship(30, { { cfg({ "PASSENGERS" }, 240) } }).metadata.transportVehicle), 0)
	T.eq(cost.cargoCapacity(ship(30, { { cfg({ "PASSENGERS", "UNIVERSAL" }, 80) } }).metadata.transportVehicle), 20)
	T.eq(cost.cargoCapacity(ship(30, { { cfg({ "PASSENGERS" }, 80, { "FISH" }) } }).metadata.transportVehicle), 20)
	T.eq(cost.cargoCapacity(nil), 0); T.eq(cost.cargoCapacity({ compartments = { {}, { loadConfigs = { {} } } } }), 0)
	-- 130 / 4 = 32.5 shown as 33, per compartment (ds_schaffhausen: 66)
	T.eq(cost.shownCapacity(ship(32, { { cfg({ "PASSENGERS" }, 130) }, { cfg({ "PASSENGERS" }, 130) } }).metadata.transportVehicle), 66)
	-- the largest load config of a compartment, not their sum
	T.eq(cost.shownCapacity(ship(30, { { cfg({ "LIQUID", "GOODS" }, 80), cfg({ "BULK" }, 100) } }).metadata.transportVehicle), 25)
	-- an empty cargo set carries nothing
	T.eq(cost.shownCapacity(ship(30, { { cfg({}, 400) } }).metadata.transportVehicle), 0)
	-- by cargo type counts (the fishing boats after part 3)
	T.eq(cost.shownCapacity(ship(30, { { cfg({}, 40, { "FISH" }) } }).metadata.transportVehicle), 10)
	T.eq(cost.passengersOnly(ship(90, { { cfg({ "PASSENGERS" }, 240) } }).metadata.transportVehicle), true)
	T.eq(cost.passengersOnly(ship(30, { { cfg({ "PASSENGERS", "UNIVERSAL" }, 80) } }).metadata.transportVehicle), false)
	T.eq(cost.passengersOnly(ship(30, { { cfg({ "PASSENGERS" }, 80, { "FISH" }) } }).metadata.transportVehicle), false)
	-- nothing to read
	T.eq(cost.shownCapacity(nil), 0); T.eq(cost.shownCapacity({}), 0); T.eq(cost.passengersOnly({}), false)
	T.eq(cost.shownCapacity({ compartments = { {}, { loadConfigs = { {} } } } }), 0)
end)

------------------------------------------------------------------------
-- the modifier
------------------------------------------------------------------------

T.test("modifier: resets price and runningCosts to -1, sets the scale, then calls base", function()
	local B = fakeBase()
	withBase(B, function()
		-- votrans_universal as vanilla has it; stats.lua gives it the row's capacity
		local row = tbl.rowOf(file("votrans_universal"))
		local d = ship(row.was.topSpeed, { { cfg({ "BULK" }, 120), cfg({ "FLATBED", "GOODS" }, 120) } })
		local out = load(file("votrans_universal"), d)
		T.eq(out, d, "the same table")
		T.eq(#B.calls, 1)
		local call = B.calls[1]
		T.eq(call.fileName, file("votrans_universal"))
		T.eq(call.price, -1); T.eq(call.runningCosts, -1)
		local want = cost.scale(row.was.topSpeed, row.capacity)
		T.near(call.scale, want, 1e-12)
		T.near(d.metadata.maintenance.runningCostScale, want, 1e-12)
		-- the fake's (base's) numbers, not the old ones
		T.truthy(d.metadata.cost.price ~= 123456 and d.metadata.cost.price > 0, "priced again: " .. d.metadata.cost.price)
		local mc = d.metadata.cost.price / 6
		T.near(d.metadata.maintenance.runningCosts, mc * want, 1)
	end)
end)

T.test("modifier: a ship not in the table gets the formula and nothing else", function()
	local B = fakeBase()
	withBase(B, function()
		local d = ship(60, { { cfg({ "BULK" }, 400) } })
		load(file("someone_freighter", "other_mod_1"), d)
		T.near(d.metadata.maintenance.runningCostScale, 2 * 1, 1e-12)
		-- (A) only the running costs are worked out again: the author's price stays
		T.eq(B.calls[1].price, 123456); T.eq(B.calls[1].runningCosts, -1)
		T.eq(d.metadata.cost.price, 123456)
		T.truthy(d.metadata.maintenance.runningCosts ~= 20000 and d.metadata.maintenance.runningCosts > 0,
			"running costs again: " .. d.metadata.maintenance.runningCosts)
		T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 400)
		T.near(d.metadata.waterVehicle.topSpeed, 60 / 3.6, 1e-12)
		T.eq(d.metadata.transportVehicle.loadSpeed, 20)
		T.eq(d.metadata.availability.yearTo, 1930)
		T.eq(d.metadata.waterVehicle.weightMaxPayload, 24000)
		T.eq(d.metadata.cost.priceScale, nil, "priceScale left alone")
	end)
end)

T.test("modifier: the planing list by file name, passengers only = size 1", function()
	withBase(fakeBase(), function()
		local d = ship(90, { { cfg({ "PASSENGERS" }, 240) } })
		load(file("hovercraft_ap1_88"), d)
		T.near(d.metadata.maintenance.runningCostScale, 2, 1e-9)
		-- the same ship under another name: an ordinary ship, x3
		local e = ship(90, { { cfg({ "PASSENGERS" }, 240) } })
		load(file("my_hovercraft", "m"), e)
		T.near(e.metadata.maintenance.runningCostScale, 3, 1e-9)
		-- (B) seats never make a ship "big": 1000 shown seats, still size 1
		local liner = ship(30, { { cfg({ "PASSENGERS" }, 4000) } })
		load(file("big_liner", "m"), liner)
		T.near(liner.metadata.maintenance.runningCostScale, 1, 1e-12)
	end)
end)

T.test("modifier: (B) a mixed ship is sized by its cargo side, never its seats", function()
	withBase(fakeBase(), function()
		-- 500 seats and 100 cargo in one compartment: size from the 100 (1),
		-- not from the 500 shown (0.585)
		local d = ship(30, { { cfg({ "PASSENGERS" }, 2000), cfg({ "BULK" }, 400) } })
		load(file("mixed_one", "m"), d)
		T.near(d.metadata.maintenance.runningCostScale, 1, 1e-12)
		-- 100 seats and 800 cargo: the cargo's 0.5
		local e = ship(30, { { cfg({ "PASSENGERS" }, 400) }, { cfg({ "BULK" }, 3200) } })
		load(file("mixed_two", "m"), e)
		T.near(e.metadata.maintenance.runningCostScale, 0.5, 1e-12)
		-- PASSENGERS with another class is cargo (as stats.lua counts it)
		local f2 = ship(30, { { cfg({ "PASSENGERS", "UNIVERSAL" }, 3200) } })
		load(file("mixed_three", "m"), f2)
		T.near(f2.metadata.maintenance.runningCostScale, 0.5, 1e-12)
	end)
end)

T.test("modifier: (C) an unlisted ship's own scale is kept as a factor, a listed one's replaced", function()
	withBase(fakeBase(), function()
		local d = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
		local _, w = load(file("dear_freighter", "other_mod_1"), d)
		T.near(d.metadata.maintenance.runningCostScale, 1.5 * 2, 1e-12)
		T.eq(w.logsWith("x author's 1.500"), 1)
		T.eq(w.logsWith("runningCostScale 1.500 -> 3"), 1)
		-- a scale on a listed ship (none has one) is the formula's alone
		local tora = tbl.rowOf(file("tora_typ"))
		local t = ship(tora.was.topSpeed, { { cfg({ "BULK" }, 320) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 5 } })
		local _, w2 = load(file("tora_typ"), t)
		T.near(t.metadata.maintenance.runningCostScale, cost.scale(tora.was.topSpeed, tora.capacity), 1e-12)
		T.eq(w2.logsWith("author's"), 0)
		-- not a number: as if none
		local u = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = "x" } })
		load(file("odd_freighter", "other_mod_1"), u)
		T.near(u.metadata.maintenance.runningCostScale, 2, 1e-12)
	end)
end)

T.test("modifier: an unlisted ship whose running costs become 0 or 10x is named once", function()
	withBase(fakeBase(), function()
		local w = T.mock.world()
		T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
		local warn = "check this ship"
		-- an ordinary one: no warning (the fake gives it about 365000 a year,
		-- under 10x the 200000 it had)
		w.applyModifiers("loadModel", file("plain", "m"), ship(30, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 200000 } }))
		T.eq(w.logsWith(warn), 0)
		-- running costs that its author had far lower: 10x or more
		local low = ship(30, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 10 } })
		w.applyModifiers("loadModel", file("cheap", "m"), low)
		w.applyModifiers("loadModel", file("cheap", "m"), ship(30, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 10 } }))
		T.eq(w.logsWith(warn), 1, "once per model")
		T.eq(w.logsWith(file("cheap", "m") .. " (unlisted): runningCosts 10 -> "), 1)
		-- free after: a ship with no speed
		w.applyModifiers("loadModel", file("still", "m"), ship(0, { { cfg({ "BULK" }, 400) } }))
		T.eq(w.logsWith("runningCosts 20000 -> 0, " .. warn), 1)
		-- an author's 0 that now costs something
		w.applyModifiers("loadModel", file("free", "m"), ship(30, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 0 } }))
		T.eq(w.logsWith(file("free", "m") .. " (unlisted): runningCosts 0 -> "), 1)
		-- a listed ship is never named so, however much it changed
		w.applyModifiers("loadModel", file("tora_typ"), ship(40, { { cfg({ "BULK" }, 320) } }, { maintenance = { lifespan = 36525, runningCosts = 10 } }))
		T.eq(w.logsWith(warn), 3, "cheap, still, free; not tora_typ")
	end)
end)

T.test("modifier: the order stats -> cargo -> cost -> recost", function()
	local order = {}
	local oldS, oldC = stats.apply, cargo.apply
	stats.apply = function(fileName, data, row, ctx)
		order[#order + 1] = "stats"
		T.eq(row and row.id, "sydfart"); T.truthy(ctx and ctx.log, "ctx")
		T.eq(data.metadata.maintenance.runningCostScale, nil, "no scale yet")
		-- a capacity change must reach the size factor and the price (this
		-- fake's own numbers, not table.lua's: the test is about the order)
		data.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity = 560
		return { "capacity 20 -> 140" }
	end
	cargo.apply = function(_fileName, data)
		order[#order + 1] = "cargo"
		T.eq(data.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 560)
		return nil
	end
	local B = fakeBase()
	local real = B.addCostMetadata
	B.addCostMetadata = function(fileName, data)
		order[#order + 1] = "recost"
		return real(fileName, data)
	end
	local ok, err = pcall(withBase, B, function()
		local d = ship(30, { { cfg({ "BULK" }, 80) } })
		local _, w = load(file("sydfart"), d)
		T.near(d.metadata.maintenance.runningCostScale, cost.scale(30, 140), 1e-12)
		T.eq(w.logsWith("capacity 20 -> 140, km/h 30"), 1, "the capacity pair")
		T.eq(w.logsWith("; capacity 20 -> 140"), 1, "the part's change")
	end)
	stats.apply, cargo.apply = oldS, oldC
	if not ok then error(err, 0) end
	T.eq(table.concat(order, ","), "stats,cargo,recost")
end)

T.test("modifier: a failing part is logged and the ship is still priced from its data", function()
	local oldS = stats.apply
	stats.apply = function(_f, data)
		data.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity = 560
		error("boom")
	end
	local ok, err = pcall(withBase, fakeBase(), function()
		local d = ship(30, { { cfg({ "BULK" }, 80) } })
		local _, w = load(file("sydfart"), d)
		T.near(d.metadata.maintenance.runningCostScale, cost.scale(30, 140), 1e-12)
		T.eq(w.logsWith("stats failed"), 1)
	end)
	stats.apply = oldS
	if not ok then error(err, 0) end
end)

T.test("modifier: base's addCostMetadata failing or leaving -1: cost values put back, one line", function()
	local B = { addCostMetadata = function() error("no") end }
	withBase(B, function()
		local d = ship(45, { { cfg({ "BULK" }, 200) } })
		local _, w = load(file("terra_nova"), d)
		T.eq(d.metadata.cost.price, 123456); T.eq(d.metadata.maintenance.runningCosts, 20000)
		T.eq(d.metadata.maintenance.runningCostScale, nil)
		T.eq(w.logsWith("NOT priced again"), 1)
	end)
	withBase({ addCostMetadata = function(_, data) return data end }, function()
		local d = ship(45, { { cfg({ "BULK" }, 200) } })
		local _, w = load(file("terra_nova"), d)
		T.eq(d.metadata.cost.price, 123456); T.eq(d.metadata.maintenance.runningCosts, 20000)
		T.eq(w.logsWith("addCostMetadata left price -1"), 1)
	end)
end)

T.test("modifier: without base's module the ship stays as it was, one warning per install", function()
	-- no fake: neither name can be required in the tests
	apply.resetBase()
	local d = ship(45, { { cfg({ "BULK" }, 200) } })
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModel", file("terra_nova"), d)
	w.applyModifiers("loadModel", file("tora_typ"), ship(40, { { cfg({ "BULK" }, 320) } }))
	T.eq(d.metadata.cost.price, 123456); T.eq(d.metadata.maintenance.runningCosts, 20000)
	T.eq(d.metadata.maintenance.runningCostScale, nil)
	T.eq(w.logsWith("model_metadata_util not found"), 1)
	T.eq(w.logsWith("first: " .. file("terra_nova")), 1)
	apply.resetBase()
end)

T.test("modifier: one log line per model with before and after", function()
	withBase(fakeBase(), function()
		local w = T.mock.world()
		T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
		local fn = file("tora_typ")
		local tora = tbl.rowOf(fn)
		-- vanilla's tora_typ: one compartment, the shown capacity x 4
		local function vanillaTora()
			local c = tora.was.capacity * tbl.CAPACITY_UNIT
			return ship(tora.was.topSpeed, { { cfg({ "LIQUID", "FLATBED", "GOODS" }, c), cfg({ "BULK" }, c) } })
		end
		w.applyModifiers("loadModel", fn, vanillaTora())
		w.applyModifiers("loadModel", fn, vanillaTora())
		w.applyModifiers("loadModel", file("wopper"), ship(30, { { cfg({ "BULK" }, 160) } }))
		T.eq(w.logsWith(fn .. " (listed)"), 1, "once per model")
		T.eq(w.logsWith("ship_rework: "), 2)
		T.eq(w.logsWith(string.format("runningCostScale nil -> %.3f", cost.scale(tora.was.topSpeed, tora.capacity))), 1)
		T.eq(w.logsWith("price 123456 -> "), 2)
		T.eq(w.logsWith("runningCosts 20000 -> "), 2)
		T.eq(w.logsWith("capacity " .. tora.was.capacity .. " -> " .. tora.capacity .. ", km/h " .. tora.was.topSpeed), 1)
		w.applyModifiers("loadModel", file("ds_schaffhausen_v02", "ug_legacy_ships_1"), ship(32, { { cfg({ "PASSENGERS" }, 130) } }))
		T.eq(w.logsWith("(official)"), 1)
		T.eq(w.logsWith("passengers only"), 1)
		w.applyModifiers("loadModel", file("other", "m"), ship(30, { { cfg({ "BULK" }, 100) } }))
		T.eq(w.logsWith("(unlisted)"), 1)
	end)
end)

T.test("modifier: not a ship, nothing to read, switched off: data as it came", function()
	local B = fakeBase()
	withBase(B, function()
		-- a train
		local train = { metadata = { transportVehicle = { carrier = "RAIL" }, cost = { price = 5 }, maintenance = { runningCosts = 7 } } }
		T.eq(load("::/vehicle/train/br89/br89.mdl", train), train)
		T.eq(train.metadata.cost.price, 5); T.eq(train.metadata.maintenance.runningCostScale, nil)
		-- nothing, an empty table, no metadata, a userdata, a cycle
		T.eq(load(file("sydfart"), nil), nil)
		local empty = {}
		T.eq(load(file("sydfart"), empty), empty)
		local u = T.mock.userdata({})
		T.eq(load(file("sydfart"), u), u)
		local cyc = { metadata = { waterVehicle = { topSpeed = 5 }, cost = { price = 1 }, maintenance = { runningCosts = 1 } } }
		cyc.metadata.transportVehicle = { compartments = { { loadConfigs = { cyc } } } }
		load(file("x", "m"), cyc)
		T.eq(cyc.metadata.maintenance.runningCostScale, 1, "a stray table in loadConfigs carries nothing")
		-- no cost or maintenance table: no ship for sale, base would price nothing
		local bare = ship(40, { { cfg({ "BULK" }, 320) } })
		bare.metadata.cost = nil
		T.eq(load(file("tora_typ"), bare), bare)
		T.eq(bare.metadata.cost, nil); T.eq(bare.metadata.maintenance.runningCostScale, nil)
		local bare2 = ship(40, { { cfg({ "BULK" }, 320) } })
		bare2.metadata.maintenance = nil
		load(file("tora_typ"), bare2)
		T.eq(bare2.metadata.maintenance, nil); T.eq(bare2.metadata.cost.price, 123456)
		-- off
		local d = ship(40, { { cfg({ "BULK" }, 320) } })
		local _, w = load(file("tora_typ"), d, { ship_rework = 1 })
		T.eq(d.metadata.cost.price, 123456); T.eq(d.metadata.maintenance.runningCosts, 20000)
		T.eq(d.metadata.maintenance.runningCostScale, nil)
		T.eq(w.logsWith("ship_rework"), 0)
		local con = { updateScript = { params = { terminalConfig = { terminals = { { mode = { "SHIP", "SMALL_SHIP" } } } } } } }
		-- the game's own name for it (measured 2026-11-22): off leaves its piers
		T.truthy(fishing.isFishingGroundsCon("::/industries/fishing_grounds/fishing_grounds.con.lua"))
		T.eq(w.applyModifiers("loadConstruction", "::/industries/fishing_grounds/fishing_grounds.con.lua", con), con)
		T.eq(#con.updateScript.params.terminalConfig.terminals[1].mode, 2)
	end)
	T.eq(#B.calls, 1, "base called for the cycle's ship only")
end)

------------------------------------------------------------------------
-- a second pass, passengers as a cargo type, placeholders, what is logged
------------------------------------------------------------------------

local function deepCopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepCopy(x) end
	return out
end

local function sameData(a, b, path)
	path = path or ""
	if type(a) ~= "table" or type(b) ~= "table" then
		if a ~= b then return path .. ": " .. tostring(a) .. " ~= " .. tostring(b) end
		return nil
	end
	for k, x in pairs(a) do
		local d = sameData(x, b[k], path .. "." .. tostring(k))
		if d then return d end
	end
	for k, x in pairs(b) do if a[k] == nil then return path .. "." .. tostring(k) .. ": nil ~= " .. tostring(x) end end
	return nil
end

local function quietCtx()
	local c = { infos = {}, warns = {} }
	c.log = { info = function(s) c.infos[#c.infos + 1] = s end, warn = function(s) c.warns[#c.warns + 1] = s end }
	return c
end

T.test("idempotence: a second pass gives the values of one, listed and unlisted, with and without an author's scale", function()
	withBase(fakeBase(), function()
		local cases = {
			-- unlisted, no author's scale: the planing hovercraft (2), an
			-- ordinary fast one (3)
			{ file("hovercraft_ap1_88"), function() return ship(90, { { cfg({ "PASSENGERS" }, 240) } }) end },
			{ file("fast_freighter", "m"), function() return ship(90, { { cfg({ "BULK" }, 400) } }) end },
			-- unlisted with an author's scale (1.5 x 2)
			{ file("dear_freighter", "m"), function()
				return ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
			end },
			-- an author's scale on a slow small ship: ours is 1, so author x 1
			{ file("slow_dear", "m"), function()
				return ship(20, { { cfg({ "BULK" }, 40) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 2 } })
			end },
			-- listed: capacity and speed, cargo narrowed, passengers only, fish
			{ file("tora_typ"), function() return ship(40, { { cfg({ "LIQUID", "FLATBED", "GOODS" }, 320), cfg({ "BULK" }, 320) } }) end },
			{ file("dunara_castle"), function()
				return ship(20, { { cfg({ "PASSENGERS", "UNIVERSAL" }, 80), cfg({ "UNIVERSAL" }, 80) }, { cfg({ "PASSENGERS" }, 80), cfg({ "UNIVERSAL" }, 80) } })
			end },
			{ file("ds_schaffhausen_v02", "ug"), function()
				return ship(32, { { cfg({ "UNIVERSAL" }, 130), cfg({ "PASSENGERS", "UNIVERSAL" }, 130) } })
			end },
			{ file("british_columbia"), function() return ship(35, { { cfg({ "UNIVERSAL" }, 40) } }) end },
		}
		for _, c in ipairs(cases) do
			local fn, make = c[1], c[2]
			local once = make()
			apply.loadModel(fn, once, quietCtx())
			-- the same table again, in the same install
			local ctx = quietCtx()
			local twice = make()
			apply.loadModel(fn, twice, ctx)
			local warnsOnce = #ctx.warns
			apply.loadModel(fn, twice, ctx)
			T.eq(sameData(once, twice), nil, fn .. ": same table, same ctx")
			-- the same table again, by another install (another ctx)
			local other, otherCtx = make(), quietCtx()
			apply.loadModel(fn, other, quietCtx())
			apply.loadModel(fn, other, otherCtx)
			T.eq(sameData(once, other), nil, fn .. ": same table, another ctx")
			-- that install's pass changed nothing: nothing to warn of
			T.eq(#otherCtx.warns, 0, fn .. ": no warning from the second install's pass")
			-- a copy of what one pass left, again in the same install
			local ctx2 = quietCtx()
			local first = make()
			apply.loadModel(fn, first, ctx2)
			local copy = deepCopy(first)
			apply.loadModel(fn, copy, ctx2)
			T.eq(sameData(once, copy), nil, fn .. ": a copy, same ctx")
			-- and no warning from the second pass in the same install
			T.eq(#ctx.warns, warnsOnce, fn .. ": nothing more to warn of")
		end
		-- base failing on the second pass only: the scale and the record go
		-- back together, so a third pass still finds the author's 1.5
		local B = fakeBase()
		local real = B.addCostMetadata
		local calls = 0
		B.addCostMetadata = function(fn, data)
			calls = calls + 1
			if calls == 2 then error("once") end
			return real(fn, data)
		end
		withBase(B, function()
			local fctx = quietCtx()
			local d3 = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
			for pass = 1, 3 do
				apply.loadModel(file("flaky", "m"), d3, fctx)
				T.near(d3.metadata.maintenance.runningCostScale, 3, 1e-12, "pass " .. pass)
			end
			T.eq(calls, 3)
		end)
		-- the scale read back a hair off (float32 in the engine): still ours
		local near = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
		local nctx = quietCtx()
		apply.loadModel(file("near", "m"), near, nctx)
		local back = deepCopy(near)
		back.metadata.maintenance.runningCostScale = 3 + 3e-7
		apply.loadModel(file("near", "m"), back, nctx)
		T.near(back.metadata.maintenance.runningCostScale, 3, 1e-12)
		-- the numbers themselves: 2 stays 2, 1.5 x 2 stays 3
		local h = ship(90, { { cfg({ "PASSENGERS" }, 240) } })
		local ctx = quietCtx()
		apply.loadModel(file("hovercraft_ap1_88"), h, ctx)
		apply.loadModel(file("hovercraft_ap1_88"), h, ctx)
		T.near(h.metadata.maintenance.runningCostScale, 2, 1e-12)
		local dear = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
		apply.loadModel(file("dear_freighter", "m"), dear, ctx)
		apply.loadModel(file("dear_freighter", "m"), dear, ctx)
		T.near(dear.metadata.maintenance.runningCostScale, 3, 1e-12)
		-- a fresh copy from the file (the author's 1.5 again) is the author's, not ours
		local fresh = ship(60, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 20000, runningCostScale = 1.5 } })
		apply.loadModel(file("dear_freighter", "m"), fresh, ctx)
		T.near(fresh.metadata.maintenance.runningCostScale, 3, 1e-12)
	end)
end)

T.test("passengers as a cargo type: seats, not cargo (size 1, no capacity of the table)", function()
	local PT = cargo.PASSENGERS_TYPE
	-- a 400-seat ferry written so (other mods' .mdl files)
	local ferry = ship(30, { { cfg({}, 1600, { PT }) } })
	local tv = ferry.metadata.transportVehicle
	T.eq(cost.cargoCapacity(tv), 0)
	T.eq(cost.passengersOnly(tv), true)
	T.eq(stats.shownCargoCapacity(tv), 0)
	-- the class and the type together: still passengers alone
	T.eq(cost.passengersOnly(ship(30, { { cfg({ "PASSENGERS" }, 1600, { PT }) } }).metadata.transportVehicle), true)
	-- the type with a cargo: cargo
	T.eq(cost.passengersOnly(ship(30, { { cfg({}, 1600, { PT, cargo.FISH }) } }).metadata.transportVehicle), false)
	T.eq(cargo.passengersAlone(nil), false); T.eq(cargo.passengersAlone({}), false)
	T.eq(cargo.passengersAlone({ cargoClassesIncluded = {}, cargoTypesIncluded = {} }), false)
	withBase(fakeBase(), function()
		-- 30 km/h: speed 1; size 1 although 400 seats would be 0.63 as cargo
		load(file("big_ferry", "m"), ferry)
		T.near(ferry.metadata.maintenance.runningCostScale, 1, 1e-12)
		-- a 90 km/h planing ship's seats so written: 2 x 1
		local h = ship(90, { { cfg({}, 1600, { PT }) } })
		local _, w = load(file("hovercraft_ap1_88"), h)
		T.near(h.metadata.maintenance.runningCostScale, 2, 1e-12)
		T.eq(w.logsWith("(speed 2.00 x size 1.00, planing)"), 1)
		-- a listed ship's seats so written keep their capacity (stats.lua)
		local row = tbl.rowOf(file("sternwheeler"))
		local sw = ship(40, { { cfg({}, 60, { PT }), cfg({ "UNIVERSAL" }, 60) }, { cfg({}, 60, { PT }), cfg({ "UNIVERSAL" }, 60) } })
		load(file("sternwheeler"), sw)
		local c = sw.metadata.transportVehicle.compartments
		T.eq(c[1].loadConfigs[1].cargoEntry.capacity, 60); T.eq(c[2].loadConfigs[1].cargoEntry.capacity, 60)
		T.eq(stats.shownCargoCapacity(sw.metadata.transportVehicle), row.capacity)
	end)
end)

T.test("placeholders: base's stand-ins are left alone, not priced, not logged", function()
	local B = fakeBase()
	withBase(B, function()
		for _, fn in ipairs({ "::/placeholders/missing_water_vehicle.mdl", "placeholders/missing_water_vehicle.mdl",
				"x/placeholders/missing_water_vehicle.mdl" }) do
			local d = ship(3.6, { { cfg({ "UNIVERSAL" }, 4) } }, { maintenance = { lifespan = 36525, runningCosts = 0 } })
			local before = deepCopy(d)
			local _, w = load(fn, d)
			T.eq(sameData(before, d), nil, fn)
			T.eq(w.logsWith("ship_rework"), 0, fn)
		end
	end)
	T.eq(#B.calls, 0)
end)

T.test("log: an unlisted ship that comes out as it was is not logged; one that changed is; the 0 / 10x warning only on a change", function()
	local B = fakeBase()
	withBase(B, function()
		local w = T.mock.world()
		T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
		-- slow, small: scale 1; its running costs already base's (priced
		-- by the fake first, as the game hands it over)
		local plain = ship(30, { { cfg({ "BULK" }, 400) } }, { cost = { price = -1 }, maintenance = { lifespan = 36525, runningCosts = -1 } })
		B.addCostMetadata(file("plain", "m"), plain)
		w.applyModifiers("loadModel", file("plain", "m"), plain)
		T.eq(w.logsWith(file("plain", "m")), 0, "unchanged: no line")
		T.near(plain.metadata.maintenance.runningCostScale, 1, 1e-9)
		-- its scale written as 1 by its author: the same, no line either
		local one = ship(30, { { cfg({ "BULK" }, 400) } }, { cost = { price = -1 }, maintenance = { lifespan = 36525, runningCosts = -1, runningCostScale = 1 } })
		B.addCostMetadata(file("one", "m"), one)
		w.applyModifiers("loadModel", file("one", "m"), one)
		T.eq(w.logsWith(file("one", "m")), 0, "author's 1, unchanged: no line")
		-- a free ship that stays free: no line, no warning (0 -> 0 is no change)
		w.applyModifiers("loadModel", file("still_free", "m"), ship(0, { { cfg({ "BULK" }, 400) } }, { maintenance = { lifespan = 36525, runningCosts = 0 } }))
		T.eq(w.logsWith(file("still_free", "m")), 0)
		-- free before and after while its scale changes (no speed, 400
		-- shown: size 0.63): a line, but no warning, the running costs did
		-- not change
		w.applyModifiers("loadModel", file("free_big", "m"), ship(0, { { cfg({ "BULK" }, 1600) } }, { maintenance = { lifespan = 36525, runningCosts = 0 } }))
		T.eq(w.logsWith(file("free_big", "m") .. " (unlisted): capacity"), 1)
		T.eq(w.logsWith(file("free_big", "m") .. " (unlisted): runningCosts"), 0, "0 -> 0 is no change to warn of")
		-- one whose running costs changed: a line
		w.applyModifiers("loadModel", file("dear", "m"), ship(30, { { cfg({ "BULK" }, 400) } }))
		T.eq(w.logsWith(file("dear", "m") .. " (unlisted): capacity"), 1)
		-- a listed ship always has its line, changed or not
		local wil = tbl.rowOf(file("wilhelm_v02"))
		w.applyModifiers("loadModel", file("wilhelm_v02", "o"), ship(wil.was.topSpeed, { { cfg({ "UNIVERSAL" }, 76) } }))
		T.eq(w.logsWith("(official)"), 1)
		T.eq(w.logsWith("check this ship"), 1, "dear only (20000 -> 10x and more); not still_free nor free_big (0 -> 0)")
	end)
end)

T.test("parts: cargo leaves a ship without a cargo row alone, other constructions pass", function()
	local d = ship(30, { { cfg({ "BULK" }, 80) } })
	local row = tbl.rowOf(file("sydfart"))
	T.eq(cargo.apply(file("sydfart"), d, row, {}), nil)
	T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 80)
	-- the fishing grounds themselves: ship_rework_fishing_test.lua
	local con = { a = 1 }
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	T.eq(w.applyModifiers("loadConstruction", "::/x.con", con), con)
end)

-- the settings description names the yard with the table's year and goods
-- factor (filled from table.lua, so a playtest change keeps it true), and
-- no longer calls the numbers provisional (the release's wording)
T.test("description: the yard's year and factor come from the table", function()
	for _, lang in ipairs({ "ja", "en" }) do
		local d = f.description[lang]
		T.eq(d:find("{", 1, true), nil, lang .. ": a placeholder left")
		T.truthy(d:find(tostring(tbl.YARD.yearFrom), 1, true), lang .. ": year")
		T.truthy(d:find(tostring(tbl.YARD.loadSpeedModifier), 1, true), lang .. ": factor")
		T.eq(d:find("仮", 1, true), nil, lang .. ": 仮")
		T.eq(d:lower():find("provisional", 1, true), nil, lang .. ": provisional")
	end
	T.truthy(f.description.ja:find("1966年からは、港にコンテナヤード（大型船だけ。商品貨物の積み下ろしが8倍速く", 1, true))
	T.truthy(f.description.en:find("From 1966 a container yard can be added to a port (large ships only; goods cargo loads and unloads 8 times as fast", 1, true))
end)
