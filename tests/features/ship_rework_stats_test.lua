-- ship_rework, part (1) stats.lua: every table row with a number, run on
-- the ship's own data as its .mdl has it, against what the game will show
-- (a quarter of the file's capacity, rounded up per compartment, summed),
-- the top speed, loadSpeed, yearFrom, yearTo, the payload kept; passenger seats
-- untouched; a ship not in the table untouched.
--
-- The ships' data is a fixture below, written from the .mdl files (base's
-- vehicle/ship/<id>.zip, and the official mods' mod.io 6435532 for the
-- three _v0N ships), 2026-11-23: only the fields stats.lua reads or
-- writes. When the game is installed here, a further test loads the .mdl
-- files themselves, checks the fixture still matches them (a game update
-- changes a ship) and runs the same checks on them.
local T = ...

local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"

-- per ship file: its compartments, each a list of load configs { .mdl
-- capacity, classes included, types included (none here) }
local FIXTURE = {
	baltica = { yearFrom = 1994, yearTo = 0, topSpeed = 11.1111, loadSpeed = 20, weightMaxPayload = 24000,
		compartments = { { { 80, { "UNIVERSAL" } } } } },
	british_columbia = { yearFrom = 1884, yearTo = 1948, topSpeed = 9.7222, loadSpeed = 10, weightMaxPayload = 12000,
		compartments = { { { 40, { "UNIVERSAL" } } } } },
	damen_tanker = { yearFrom = 1996, yearTo = 0, topSpeed = 7.7778, loadSpeed = 30, weightMaxPayload = 48000,
		compartments = { { { 160, { "LIQUID" } } }, { { 160, { "LIQUID" } } } } },
	ds_schaffhausen_v02 = { yearFrom = 1913, yearTo = 1985, topSpeed = 8.88889, loadSpeed = 40, weightMaxPayload = 0,
		compartments = { { { 130, { "UNIVERSAL" } }, { 130, { "PASSENGERS", "UNIVERSAL" } } },
			{ { 130, { "UNIVERSAL" } }, { 130, { "PASSENGERS", "UNIVERSAL" } } } } },
	dunara_castle = { yearFrom = 1875, yearTo = 1930, topSpeed = 5.5556, loadSpeed = 20, weightMaxPayload = 24000,
		compartments = { { { 80, { "PASSENGERS", "UNIVERSAL" } }, { 80, { "UNIVERSAL" } } },
			{ { 80, { "PASSENGERS" } }, { 80, { "UNIVERSAL" } } } } },
	herkules_xi_universal = { yearFrom = 1990, yearTo = 0, topSpeed = 8.8889, loadSpeed = 20, weightMaxPayload = 36000,
		compartments = { { { 120, { "FLATBED", "GOODS" } }, { 120, { "BULK" } } }, { { 120, { "FLATBED", "GOODS" } }, { 120, { "BULK" } } } } },
	kakadua = { yearFrom = 1948, yearTo = 1994, topSpeed = 10.5556, loadSpeed = 20, weightMaxPayload = 18000,
		compartments = { { { 60, { "UNIVERSAL" } } } } },
	luise_deymann = { yearFrom = 2013, yearTo = 0, topSpeed = 8.3333, loadSpeed = 35, weightMaxPayload = 72000,
		compartments = { { { 240, { "LIQUID" } } }, { { 240, { "LIQUID" } } } } },
	ps_trillium = { yearFrom = 1910, yearTo = 1955, topSpeed = 9.7222, loadSpeed = 15, weightMaxPayload = 60000,
		compartments = { { { 200, { "PASSENGERS" } } } } },
	sternwheeler = { yearFrom = 1915, yearTo = 1960, topSpeed = 11.1111, loadSpeed = 10, weightMaxPayload = 18000,
		compartments = { { { 60, { "PASSENGERS" } }, { 60, { "UNIVERSAL" } } }, { { 60, { "PASSENGERS" } }, { 60, { "UNIVERSAL" } } } } },
	sydfart = { yearFrom = 1900, yearTo = 1930, topSpeed = 8.3333, loadSpeed = 20, weightMaxPayload = 24000,
		compartments = { { { 80, { "LIQUID", "FLATBED", "GOODS" } }, { 80, { "BULK" } } } } },
	terra_nova = { yearFrom = 1925, yearTo = 1975, topSpeed = 12.5, loadSpeed = 30, weightMaxPayload = 30000,
		compartments = { { { 100, { "BULK" } }, { 100, { "FLATBED", "GOODS" } } }, { { 100, { "BULK" } }, { 100, { "FLATBED", "GOODS" } } } } },
	tora_typ = { yearFrom = 1970, yearTo = 2020, topSpeed = 11.1111, loadSpeed = 25, weightMaxPayload = 96000,
		compartments = { { { 320, { "LIQUID", "FLATBED", "GOODS" } }, { 320, { "BULK" } } } } },
	virgo_universal = { yearFrom = 2015, yearTo = 0, topSpeed = 11.1111, loadSpeed = 15, weightMaxPayload = 48000,
		compartments = { { { 160, { "FLATBED", "GOODS" } }, { 160, { "BULK" } } }, { { 160, { "FLATBED", "GOODS" } }, { 160, { "BULK" } } } } },
	votrans_tanker = { yearFrom = 1935, yearTo = 1990, topSpeed = 9.1667, loadSpeed = 20, weightMaxPayload = 36000,
		compartments = { { { 120, { "LIQUID" } } } } },
	votrans_universal = { yearFrom = 1935, yearTo = 1990, topSpeed = 9.1667, loadSpeed = 20, weightMaxPayload = 36000,
		compartments = { { { 120, { "BULK" } }, { 120, { "FLATBED", "GOODS" } } } } },
	wilhelm_v02 = { yearFrom = 1850, yearTo = 1910, topSpeed = 6.11111, loadSpeed = 20, weightMaxPayload = 0,
		compartments = { { { 76, { "UNIVERSAL" } }, { 76, { "PASSENGERS", "UNIVERSAL" } } },
			{ { 76, { "UNIVERSAL" } }, { 76, { "PASSENGERS", "UNIVERSAL" } } } } },
	wopper = { yearFrom = 1950, yearTo = 2005, topSpeed = 8.3333, loadSpeed = 25, weightMaxPayload = 48000,
		compartments = { { { 160, { "LIQUID", "FLATBED", "GOODS" } }, { 160, { "BULK" } } } } },
	yara_birkeland = { yearFrom = 2030, yearTo = 0, topSpeed = 11.6667, loadSpeed = 10, weightMaxPayload = 144000,
		compartments = { { { 480, { "FLATBED", "GOODS" } }, { 480, { "BULK" } } } } },
	-- AoM's own small ferry (stage 2, content/vehicle/ship/aom_ferry_small):
	-- hidden in the file, passengers alone
	aom_ferry_small = { yearFrom = -1, yearTo = -1, topSpeed = 10.5556, loadSpeed = 15, weightMaxPayload = 12000,
		compartments = { { { 48, { "PASSENGERS" } } } } },
	-- AoM's own planing launch (stage 2, content/vehicle/ship/aom_planing_launch,
	-- aom-model's model): hidden in the file, passengers alone
	aom_planing_launch = { yearFrom = -1, yearTo = -1, topSpeed = 13.889, loadSpeed = 20, weightMaxPayload = 4800,
		compartments = { { { 64, { "PASSENGERS" } } } } },
	zoroaster_v03 = { yearFrom = 1850, yearTo = 1910, topSpeed = 6.11111, loadSpeed = 20, weightMaxPayload = 0,
		compartments = { { { 180, { "LIQUID" } } } } },
}

-- a fixture entry as the model's data table (the .mdl's shape)
local function model(fx)
	local comps = {}
	for i, lcs in ipairs(fx.compartments) do
		local out = {}
		for j, lc in ipairs(lcs) do
			local classes = {}
			for k, c in ipairs(lc[2]) do classes[k] = c end
			out[j] = { cargoEntry = { capacity = lc[1], loadIndicator = "", seats = {}, cargoTypeSet = {
				cargoClassesIncluded = classes, cargoClassesExcluded = {}, cargoTypesIncluded = {}, cargoTypesExcluded = {},
			} }, toHide = {} }
		end
		comps[i] = { loadConfigs = out }
	end
	return { metadata = {
		availability = { yearFrom = fx.yearFrom, yearTo = fx.yearTo },
		cost = { price = -1 },
		maintenance = { lifespan = 36525, runningCosts = -1 },
		transportVehicle = { carrier = "WATER", compartments = comps, loadSpeed = fx.loadSpeed },
		waterVehicle = { topSpeed = fx.topSpeed, weightMaxPayload = fx.weightMaxPayload },
	} }
end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

-- the first path where a and b differ, nil when equal
local function diff(a, b, path)
	path = path or ""
	if type(a) ~= "table" or type(b) ~= "table" then
		if a ~= b then return path .. ": " .. tostring(a) .. " ~= " .. tostring(b) end
		return nil
	end
	for k, x in pairs(a) do
		local d = diff(x, b[k], path .. "." .. tostring(k))
		if d then return d end
	end
	for k, x in pairs(b) do
		if a[k] == nil then return path .. "." .. tostring(k) .. ": nil ~= " .. tostring(x) end
	end
	return nil
end

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

local function isPassengersAlone(lc)
	local s = lc.cargoEntry.cargoTypeSet
	return #s.cargoClassesIncluded == 1 and s.cargoClassesIncluded[1] == "PASSENGERS" and #s.cargoTypesIncluded == 0
end

-- what the game shows of the cargo load configs: per compartment the
-- largest one's quarter rounded up, summed; written here again (not
-- stats.shownCargoCapacity) so the test does not grade stats by itself
local function shownCargo(data)
	local total = 0
	for _, comp in ipairs(data.metadata.transportVehicle.compartments) do
		local best = 0
		for _, lc in ipairs(comp.loadConfigs) do
			if not isPassengersAlone(lc) then best = math.max(best, math.ceil(lc.cargoEntry.capacity / 4)) end
		end
		total = total + best
	end
	return total
end

-- stats on one ship's data; old = its data before. Every check of the
-- specification's section 1 for the row.
local function check(row, old, data)
	local id = row.id
	local changes = stats.apply(file(row.file or row.id), data, row, {})
	T.truthy(changes == nil or type(changes) == "table", id .. ": changes a list or nil")
	local tv, otv = data.metadata.transportVehicle, old.metadata.transportVehicle
	local wv, owv = data.metadata.waterVehicle, old.metadata.waterVehicle
	local oldShown, newShown = shownCargo(old), shownCargo(data)
	if row.was and row.was.capacity then T.eq(oldShown, row.was.capacity, id .. ": vanilla's shown capacity is the table's was") end
	T.eq(newShown, row.capacity or oldShown, id .. ": shown capacity")
	-- the cargo configs of one compartment alike, passengers alone untouched
	for i, comp in ipairs(tv.compartments) do
		local cargoCap
		for j, lc in ipairs(comp.loadConfigs) do
			local was = otv.compartments[i].loadConfigs[j].cargoEntry.capacity
			if isPassengersAlone(lc) then
				T.eq(lc.cargoEntry.capacity, was, id .. ": passenger seats of compartment " .. i)
			elseif row.capacity then
				T.eq(lc.cargoEntry.capacity % tbl.CAPACITY_UNIT, 0, id .. ": a whole shown unit")
				cargoCap = cargoCap or lc.cargoEntry.capacity
				T.eq(lc.cargoEntry.capacity, cargoCap, id .. ": every cargo config of compartment " .. i)
			else
				T.eq(lc.cargoEntry.capacity, was, id .. ": capacity unchanged")
			end
		end
	end
	-- what apply.lua's pricing and cost.lua read: the same total
	if row.capacity then T.eq(cost.shownCapacity(tv), row.capacity, id .. ": cost.shownCapacity") end
	if row.topSpeed then T.near(wv.topSpeed, row.topSpeed / 3.6, 1e-9, id .. ": topSpeed")
	else T.eq(wv.topSpeed, owv.topSpeed, id .. ": topSpeed unchanged") end
	T.eq(tv.loadSpeed, row.loadSpeed or otv.loadSpeed, id .. ": loadSpeed")
	-- the specification's section 7: weightMaxPayload stays vanilla's
	T.eq(wv.weightMaxPayload, owv.weightMaxPayload, id .. ": payload stays vanilla's")
	T.eq(data.metadata.availability.yearTo, row.yearTo or old.metadata.availability.yearTo, id .. ": yearTo")
	T.eq(data.metadata.availability.yearFrom, row.yearFrom or old.metadata.availability.yearFrom, id .. ": yearFrom")
	-- nothing of the price
	T.eq(data.metadata.cost.price, old.metadata.cost.price, id .. ": price")
	T.eq(data.metadata.maintenance.runningCosts, old.metadata.maintenance.runningCosts, id .. ": runningCosts")
	T.eq(data.metadata.maintenance.runningCostScale, old.metadata.maintenance.runningCostScale, id .. ": runningCostScale")
	return changes
end

------------------------------------------------------------------------
-- on the fixture
------------------------------------------------------------------------

T.test("every row on its ship's data: capacity shown, speed, loadSpeed, payload kept, yearTo", function()
	local n = 0
	for _, row in ipairs(tbl.SHIPS) do
		local fx = FIXTURE[row.file or row.id]
		T.truthy(fx, row.id .. ": in the fixture")
		local data = model(fx)
		check(row, copy(data), data)
		n = n + 1
	end
	T.eq(n, #tbl.SHIPS)
end)

-- the .mdl capacities stats.lua must write for a row: per compartment
-- with a cargo config its share of the row's capacity (stats.split), x
-- table.CAPACITY_UNIT; computed from the table, so a playtest change to a
-- row needs no change here
local function wantCompartments(row, fx)
	local n = 0
	for _, lcs in ipairs(fx.compartments) do
		for _, lc in ipairs(lcs) do
			if not (#lc[2] == 1 and lc[2][1] == "PASSENGERS") then n = n + 1; break end
		end
	end
	local shares, out, k = stats.split(row.capacity, n), {}, 0
	for i, lcs in ipairs(fx.compartments) do
		local cargoIn = false
		for _, lc in ipairs(lcs) do if not (#lc[2] == 1 and lc[2][1] == "PASSENGERS") then cargoIn = true end end
		if cargoIn then k = k + 1; out[i] = shares[k] * tbl.CAPACITY_UNIT end
	end
	return out
end

T.test("the rows the specification names, per load config, from the table", function()
	local function run(id)
		local row
		for _, r in ipairs(tbl.SHIPS) do if r.id == id then row = r end end
		local fx = FIXTURE[row.file or row.id]
		local d = model(fx)
		stats.apply(file(row.file or row.id), d, row, {})
		return d.metadata, row, fx
	end
	-- every load config: passengers alone keep the .mdl's, cargo ones get
	-- the compartment's share
	local function configs(md, row, fx, id)
		local want = wantCompartments(row, fx)
		for i, comp in ipairs(md.transportVehicle.compartments) do
			for j, lc in ipairs(comp.loadConfigs) do
				local f = fx.compartments[i][j]
				local alone = #f[2] == 1 and f[2][1] == "PASSENGERS"
				T.eq(lc.cargoEntry.capacity, alone and f[1] or want[i], id .. " " .. i .. "." .. j)
			end
		end
	end
	-- sternwheeler: its seats stay, the cargo split over 2 compartments,
	-- the new speed
	local md, row, fx = run("sternwheeler")
	configs(md, row, fx, "sternwheeler")
	T.near(md.waterVehicle.topSpeed, row.topSpeed / 3.6, 1e-12)
	T.eq(md.waterVehicle.weightMaxPayload, fx.weightMaxPayload)
	-- dunara_castle: the mixed PASSENGERS+UNIVERSAL config is cargo; the
	-- passengers-alone one of compartment 2 stays
	md, row, fx = run("dunara_castle")
	configs(md, row, fx, "dunara_castle")
	T.eq(md.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, md.transportVehicle.compartments[1].loadConfigs[2].cargoEntry.capacity)
	-- sydfart: 1 compartment; its yearTo
	md, row, fx = run("sydfart")
	configs(md, row, fx, "sydfart")
	T.eq(md.availability.yearTo, row.yearTo)
	T.eq(md.waterVehicle.weightMaxPayload, fx.weightMaxPayload)
	-- wopper: yearTo 0 (no end) is written, not taken for "unchanged"
	md, row, fx = run("wopper")
	T.eq(row.yearTo, 0, "wopper's row has no end")
	T.truthy(fx.yearTo ~= 0, "vanilla's wopper has an end")
	T.eq(md.availability.yearTo, 0)
	-- the official zoroaster_v03; its payload 0 stays 0
	md, row, fx = run("zoroaster")
	configs(md, row, fx, "zoroaster")
	T.eq(md.waterVehicle.weightMaxPayload, 0)
	-- yara_birkeland: loadSpeed
	md, row, fx = run("yara_birkeland")
	configs(md, row, fx, "yara_birkeland")
	T.eq(md.transportVehicle.loadSpeed, row.loadSpeed)
end)

T.test("changes: yearTo listed, the payload never; nothing listed when nothing changes", function()
	local row = tbl.rowOf(file("sydfart"))
	local ch = stats.apply(file("sydfart"), model(FIXTURE.sydfart), row, {})
	T.eq(table.concat(ch, ", "), "yearTo " .. FIXTURE.sydfart.yearTo .. " -> " .. row.yearTo)
	-- ps_trillium: only its speed, which apply.lua's own line shows
	T.eq(stats.apply(file("ps_trillium"), model(FIXTURE.ps_trillium), tbl.rowOf(file("ps_trillium")), {}), nil)
	-- a game update that changed a ship: said, and the table's value written all the same
	local vrow = tbl.rowOf(file("votrans_universal"))
	local fx = copy(FIXTURE.votrans_universal)
	fx.compartments[1][1][1], fx.compartments[1][2][1], fx.loadSpeed = 100, 100, 22
	local d = model(fx)
	ch = stats.apply(file("votrans_universal"), d, vrow, {})
	T.eq(ch[1], "capacity was 25, table expected " .. vrow.was.capacity)
	T.eq(ch[2], "loadSpeed was 22, table expected " .. vrow.was.loadSpeed)
	T.eq(shownCargo(d), vrow.capacity)
	T.eq(d.metadata.transportVehicle.loadSpeed, vrow.loadSpeed)
end)

T.test("twice on the same data: the same values, no notes of a changed ship", function()
	for _, row in ipairs(tbl.SHIPS) do
		local name = row.file or row.id
		local d = model(FIXTURE[name])
		stats.apply(file(name), d, row, {})
		local once = copy(d)
		local ch = stats.apply(file(name), d, row, {})
		T.eq(diff(once, d), nil, name)
		for _, c in ipairs(ch or {}) do T.truthy(not c:find(" was ", 1, true), name .. ": " .. c) end
	end
end)

T.test("a ship not in the table: nil row, nothing changes", function()
	for name, fx in pairs(FIXTURE) do
		local d = model(fx)
		local before = copy(d)
		T.eq(stats.apply(file(name), d, nil, {}), nil, name)
		T.eq(diff(before, d), nil, name)
	end
end)

T.test("rows without a capacity keep every load config", function()
	for _, id in ipairs({ "wilhelm", "ds_schaffhausen", "ps_trillium" }) do
		local row = tbl.SHIPS[1]
		for _, r in ipairs(tbl.SHIPS) do if r.id == id then row = r end end
		T.eq(row.capacity, nil, id)
		local d = model(FIXTURE[row.file or row.id])
		local before = copy(d)
		stats.apply(file(row.file or row.id), d, row, {})
		T.eq(diff(before.metadata.transportVehicle.compartments, d.metadata.transportVehicle.compartments), nil, id)
		T.eq(d.metadata.waterVehicle.weightMaxPayload, before.metadata.waterVehicle.weightMaxPayload, id)
	end
end)

------------------------------------------------------------------------
-- edge cases
------------------------------------------------------------------------

T.test("split: whole shown units, the remainder to the first compartments", function()
	T.eq(table.concat(stats.split(45, 2), ","), "23,22")
	T.eq(table.concat(stats.split(150, 2), ","), "75,75")
	T.eq(table.concat(stats.split(10, 3), ","), "4,3,3")
	T.eq(#stats.split(10, 0), 0)
	-- an odd total over two compartments still shows exactly
	local row = { id = "odd", capacity = 45 }
	local d = model(FIXTURE.damen_tanker)
	stats.apply(file("odd"), d, row, {})
	local c = d.metadata.transportVehicle.compartments
	T.eq(c[1].loadConfigs[1].cargoEntry.capacity, 92); T.eq(c[2].loadConfigs[1].cargoEntry.capacity, 88)
	T.eq(shownCargo(d), 45)
	T.eq(cost.shownCapacity(d.metadata.transportVehicle), 45)
end)

T.test("isCargo: mixed and typed configs are cargo, passengers alone (class or type) not", function()
	local function lc(classes, types)
		return { cargoEntry = { capacity = 4, cargoTypeSet = { cargoClassesIncluded = classes, cargoTypesIncluded = types or {} } } }
	end
	T.eq(stats.isCargo(lc({ "PASSENGERS" })), false)
	T.eq(stats.isCargo(lc({ "PASSENGERS", "UNIVERSAL" })), true)
	T.eq(stats.isCargo(lc({}, { "FISH" })), true)
	T.eq(stats.isCargo(lc({ "PASSENGERS" }, { "FISH" })), true)
	-- passengers written as the cargo type (other mods' .mdl files) are seats
	local PT = "::/cargos/passengers/passengers.cargo"
	T.eq(stats.isCargo(lc({}, { PT })), false)
	T.eq(stats.isCargo(lc({ "PASSENGERS" }, { PT })), false)
	T.eq(stats.isCargo(lc({}, { PT, "FISH" })), true)
	T.eq(stats.isCargo(lc({ "UNIVERSAL" }, { PT })), true)
	T.eq(stats.isCargo(lc({})), false)
	T.eq(stats.isCargo({}), false)
	T.eq(stats.isCargo(nil), false)
end)

T.test("odd data: no cargo config, missing tables, nil and empty", function()
	-- a capacity for a ship with passenger configs only: said, nothing written
	local d = model(FIXTURE.ps_trillium)
	local ch = stats.apply(file("x"), d, { id = "x", capacity = 100 }, {})
	T.eq(ch[1], "no cargo load config for capacity 100")
	T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 200)
	T.eq(d.metadata.waterVehicle.weightMaxPayload, 60000)
	-- no waterVehicle / availability: the rest still written
	local syd = tbl.rowOf(file("sydfart"))
	d = model(FIXTURE.sydfart)
	d.metadata.waterVehicle, d.metadata.availability = nil, nil
	stats.apply(file("sydfart"), d, syd, {})
	T.eq(shownCargo(d), syd.capacity)
	-- nothing to work on
	T.eq(stats.apply(file("sydfart"), nil, tbl.rowOf(file("sydfart")), {}), nil)
	T.eq(stats.apply(file("sydfart"), {}, tbl.rowOf(file("sydfart")), {}), nil)
	T.eq(stats.apply(file("sydfart"), { metadata = {} }, tbl.rowOf(file("sydfart")), {}), nil)
	-- an empty row changes nothing
	d = model(FIXTURE.sydfart)
	local before = copy(d)
	T.eq(stats.apply(file("sydfart"), d, {}, {}), nil)
	T.eq(diff(before, d), nil)
	-- compartments that are no tables are passed over
	d = model(FIXTURE.sydfart)
	d.metadata.transportVehicle.compartments[2] = "junk"
	stats.apply(file("sydfart"), d, syd, {})
	T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, syd.capacity * tbl.CAPACITY_UNIT)
end)

T.test("through apply.loadModel: priced on the new capacity and speed", function()
	local BASE = apply.BASE_MODULES[1]
	local seen = {}
	local B = { addCostMetadata = function(_f, data)
		local md = data.metadata
		seen.capacity = cost.shownCapacity(md.transportVehicle)
		seen.topSpeed = md.waterVehicle.topSpeed
		seen.scale = md.maintenance.runningCostScale
		md.cost.price, md.maintenance.runningCosts = 1000, 100
		return data
	end }
	local old = package.loaded[BASE]
	package.loaded[BASE] = B
	apply.resetBase()
	local lines = {}
	local ctx = { log = { info = function(s) lines[#lines + 1] = s end, warn = function(s) lines[#lines + 1] = "W " .. s end } }
	local ok, err = pcall(function()
		local row = tbl.rowOf(file("terra_nova"))
		local d = model(FIXTURE.terra_nova)
		apply.loadModel(file("terra_nova"), d, ctx)
		T.eq(seen.capacity, row.capacity)
		T.near(seen.topSpeed, row.topSpeed / 3.6, 1e-12)
		T.near(seen.scale, cost.scale(row.topSpeed, row.capacity), 1e-12)
		T.eq(#lines, 1)
		T.truthy(lines[1]:find("capacity " .. row.was.capacity .. " -> " .. row.capacity, 1, true), lines[1])
		T.truthy(lines[1]:find("km/h " .. row.was.topSpeed .. " -> " .. row.topSpeed, 1, true), lines[1])
		T.truthy(not lines[1]:find("payload", 1, true), lines[1])
		T.eq(d.metadata.waterVehicle.weightMaxPayload, FIXTURE.terra_nova.weightMaxPayload)
	end)
	package.loaded[BASE] = old
	apply.resetBase()
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- on the .mdl files themselves, when the game is installed here
------------------------------------------------------------------------

local HOME = os.getenv("HOME") or ""
local SHIPS_ZIP = HOME .. "/.local/share/Steam/steamapps/common/Transport Fever 3/base/content/vehicle/ship/"
local OFFICIAL = HOME .. "/mod.io/common/10640/mods/6435532/content/vehicle/ship/"

-- AoM's own ships (aom_*) are read from this repository, always there
local OWN = "content/vehicle/ship/"

local function readMdl(name, official)
	local cmd
	if name:find("^aom_") then
		cmd = "cat '" .. OWN .. name .. "/" .. name .. ".mdl' 2>/dev/null"
	elseif official then
		cmd = "cat '" .. OFFICIAL .. name .. "/" .. name .. ".mdl' 2>/dev/null"
	else
		cmd = "unzip -p '" .. SHIPS_ZIP .. name .. ".zip' '" .. name .. "/" .. name .. ".mdl' 2>/dev/null"
	end
	local p = io.popen(cmd)
	if not p then return nil end
	local src = p:read("*a")
	p:close()
	if not src or src == "" then return nil end
	local env = { _ = function(s) return s end }
	local chunk = load(src, "=" .. name .. ".mdl", "t", env)
	if not chunk then return nil end
	chunk()
	return type(env.data) == "function" and env.data() or nil
end

-- the fixture's fields of a model's data
local function asFixture(d)
	local md = d.metadata
	local comps = {}
	for i, comp in ipairs(md.transportVehicle.compartments) do
		local lcs = {}
		for j, lc in ipairs(comp.loadConfigs) do
			local s = lc.cargoEntry.cargoTypeSet
			T.eq(#(s.cargoTypesIncluded or {}), 0, "no cargo types in vanilla's ships")
			lcs[j] = { lc.cargoEntry.capacity, s.cargoClassesIncluded }
		end
		comps[i] = lcs
	end
	return { yearFrom = md.availability.yearFrom, yearTo = md.availability.yearTo, topSpeed = md.waterVehicle.topSpeed,
		loadSpeed = md.transportVehicle.loadSpeed, weightMaxPayload = md.waterVehicle.weightMaxPayload, compartments = comps }
end

T.test("the .mdl files, when installed: the fixture still theirs, the same checks on them", function()
	-- per vanilla / official: how many rows, how many read
	local rows, found = { [true] = 0, [false] = 0 }, { [true] = 0, [false] = 0 }
	local own = 0
	for _, row in ipairs(tbl.SHIPS) do
		local name, o = row.file or row.id, row.official == true
		local isOwn = name:find("^aom_") ~= nil
		if not isOwn then rows[o] = rows[o] + 1 end
		local d = readMdl(name, o)
		if isOwn then
			T.truthy(d, name .. ": AoM's own .mdl reads")
			own = own + 1
		end
		if d then
			if not isOwn then found[o] = found[o] + 1 end
			T.eq(diff(FIXTURE[name], asFixture(d)), nil, name .. ": fixture against the .mdl")
			for _, c in ipairs(check(row, copy(d), d) or {}) do
				T.truthy(not c:find(" was ", 1, true), name .. ": vanilla's values are the table's was: " .. c)
			end
		end
	end
	print(string.format("     (.mdl read: %d of %d vanilla, %d of %d official, %d AoM's own)", found[false], rows[false], found[true], rows[true], own))
	-- a ship missing from an installed game is a renamed file, not a skip
	for _, o in ipairs({ false, true }) do
		T.truthy(found[o] == 0 or found[o] == rows[o], "all or none: " .. found[o] .. " of " .. rows[o])
	end
end)
