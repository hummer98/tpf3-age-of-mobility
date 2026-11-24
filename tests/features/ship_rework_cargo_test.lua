-- ship_rework part (3), cargo.lua: what a ship may carry. The fixtures are
-- the load configs of the real models, copied field by field (vanilla's
-- base/content/vehicle/ship/<n>.zip for dunara_castle, british_columbia,
-- kakadua and baltica; the official mod's ds_schaffhausen_v02.mdl and
-- wilhelm_v02.mdl, mod.io 6435532), with their transport modes.
local T = ...

local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"

local function seq(a, b)
	local r = {}
	for i = a, b do r[#r + 1] = i end
	return r
end

local function lc(classes, capacity, indicator, seats)
	return { cargoEntry = { capacity = capacity,
		cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes, cargoTypesExcluded = {}, cargoTypesIncluded = {} },
		loadIndicator = indicator, seats = seats or {} }, toHide = {} }
end

local function model(comps, modes)
	local compartments = {}
	for i, lcs in ipairs(comps) do compartments[i] = { loadConfigs = lcs } end
	return { metadata = {
		transportVehicle = { carrier = "WATER", compartments = compartments, engineTransportModes = { modes },
			filterTags = { "default" }, transportModes = { modes } },
		waterVehicle = { topSpeed = 10 },
	} }
end

-- the real models' load configs (see the header)
local REAL = {
	ds_schaffhausen_v02 = function()
		local function comp() return { lc({ "UNIVERSAL" }, 130, "bay_0"), lc({ "PASSENGERS", "UNIVERSAL" }, 130, "bay_0", seq(1, 48)) } end
		return model({ comp(), comp() }, "SMALL_SHIP")
	end,
	wilhelm_v02 = function()
		local function comp() return { lc({ "UNIVERSAL" }, 76, "bay_0"), lc({ "PASSENGERS", "UNIVERSAL" }, 76, "bay_0", seq(1, 31)) } end
		return model({ comp(), comp() }, "SMALL_SHIP")
	end,
	dunara_castle = function()
		return model({
			{ lc({ "PASSENGERS", "UNIVERSAL" }, 80, "", seq(1, 20)), lc({ "UNIVERSAL" }, 80, "") },
			{ lc({ "PASSENGERS" }, 80, "", seq(21, 48)), lc({ "UNIVERSAL" }, 80, "") },
		}, "SHIP")
	end,
	british_columbia = function() return model({ { lc({ "UNIVERSAL" }, 40, "bay_0") } }, "SMALL_SHIP") end,
	kakadua = function() return model({ { lc({ "UNIVERSAL" }, 60, "bay_0") } }, "SMALL_SHIP") end,
	baltica = function() return model({ { lc({ "UNIVERSAL" }, 80, "bay_0") } }, "SMALL_SHIP") end,
}

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

local function deepEq(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not deepEq(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function fakeCtx()
	local ctx = { warns = {}, infos = {} }
	ctx.log = {
		warn = function(s) ctx.warns[#ctx.warns + 1] = s end,
		info = function(s) ctx.infos[#ctx.infos + 1] = s end,
	}
	return ctx
end

local function run(name, data, row)
	local ctx = fakeCtx()
	local fileName = file(name)
	return cargo.apply(fileName, data, row or tbl.rowOf(fileName), ctx), ctx
end

local function has(t, v)
	for _, x in ipairs(t or {}) do if x == v then return true end end
	return false
end

-- every load config of a model: { comp = i, lc = ... }
local function configs(data)
	local r = {}
	for i, comp in ipairs(data.metadata.transportVehicle.compartments) do
		for _, l in ipairs(comp.loadConfigs) do r[#r + 1] = { comp = i, lc = l } end
	end
	return r
end

local function modesKept(data, mode)
	local tv = data.metadata.transportVehicle
	T.eq(#tv.transportModes, 1, "transportModes")
	T.eq(tv.transportModes[1], mode, "transportModes")
	T.eq(#tv.engineTransportModes, 1, "engineTransportModes")
	T.eq(tv.engineTransportModes[1], mode, "engineTransportModes")
end

------------------------------------------------------------------------
-- the table's rows
------------------------------------------------------------------------

T.test("rows: the ten ships the specifications name, and their kinds", function()
	local want = { ds_schaffhausen_v02 = "passengers_only", wilhelm_v02 = "cargo_only", dunara_castle = "cargo_only",
		british_columbia = "fish_only", kakadua = "fish_only", baltica = "fish_only",
		-- stage 2: the container ships
		tora_typ = "goods_only", virgo_universal = "goods_only", yara_birkeland = "goods_only",
		-- ship_role_speed_spec_20261124: the small ships' bulk carrier
		votrans_universal = "bulk_only" }
	for name, kind in pairs(want) do T.eq(tbl.rowOf(file(name)).cargo, kind, name) end
	local n = 0
	for _, row in ipairs(tbl.SHIPS) do if row.cargo then n = n + 1 end end
	T.eq(n, 10, "rows with a cargo field")
end)

------------------------------------------------------------------------
-- passengers_only
------------------------------------------------------------------------

T.test("schaffhausen: passengers only, the 66 seats shown kept, size factor 1", function()
	local d = REAL.ds_schaffhausen_v02()
	T.eq(cost.shownCapacity(d.metadata.transportVehicle), 66, "before")
	local changes, ctx = run("ds_schaffhausen_v02", d)
	T.eq(#changes, 1)
	T.eq(changes[1], "cargo passengers_only (load configs 4 -> 2)")
	T.eq(#ctx.warns, 0)
	local tv = d.metadata.transportVehicle
	T.eq(#tv.compartments, 2)
	for i, comp in ipairs(tv.compartments) do
		T.eq(#comp.loadConfigs, 1, "compartment " .. i .. ": the UNIVERSAL config, left empty, is gone")
		local e = comp.loadConfigs[1].cargoEntry
		T.eq(#e.cargoTypeSet.cargoClassesIncluded, 1)
		T.eq(e.cargoTypeSet.cargoClassesIncluded[1], "PASSENGERS")
		T.eq(#e.cargoTypeSet.cargoTypesIncluded, 0)
		T.eq(e.capacity, 130, "the .mdl capacity kept")
		T.eq(#e.seats, 48, "the seats kept")
		T.eq(e.loadIndicator, "bay_0")
	end
	T.eq(cost.shownCapacity(tv), 66, "66 shown")
	T.truthy(cost.passengersOnly(tv), "cost.lua sees a passenger ship")
	T.eq(cost.sizeFactor(cost.shownCapacity(tv), cost.passengersOnly(tv)), 1)
	modesKept(d, "SMALL_SHIP")
end)

------------------------------------------------------------------------
-- cargo_only
------------------------------------------------------------------------

T.test("wilhelm: no PASSENGERS left, one UNIVERSAL config per compartment, 38 shown", function()
	local d = REAL.wilhelm_v02()
	local changes, ctx = run("wilhelm_v02", d)
	T.eq(changes[1], "cargo cargo_only (load configs 4 -> 2)")
	T.eq(#ctx.warns, 0)
	local tv = d.metadata.transportVehicle
	for i, comp in ipairs(tv.compartments) do
		-- the PASSENGERS+UNIVERSAL config turns into the UNIVERSAL one the
		-- compartment already has: one choice, not two equal ones
		T.eq(#comp.loadConfigs, 1, "compartment " .. i)
		local e = comp.loadConfigs[1].cargoEntry
		T.truthy(deepEq(e.cargoTypeSet.cargoClassesIncluded, { "UNIVERSAL" }))
		T.eq(e.capacity, 76)
		T.eq(#e.seats, 0)
	end
	for _, c in ipairs(configs(d)) do
		T.truthy(not has(c.lc.cargoEntry.cargoTypeSet.cargoClassesIncluded, "PASSENGERS"), "no PASSENGERS")
	end
	T.eq(cost.shownCapacity(tv), 38)
	T.truthy(not cost.passengersOnly(tv))
	modesKept(d, "SMALL_SHIP")
end)

T.test("dunara castle: the PASSENGERS-alone config goes, the mixed one becomes UNIVERSAL, 40 shown", function()
	local d = REAL.dunara_castle()
	local changes, ctx = run("dunara_castle", d)
	T.eq(changes[1], "cargo cargo_only (load configs 4 -> 2)")
	T.eq(#ctx.warns, 0)
	local tv = d.metadata.transportVehicle
	for i, comp in ipairs(tv.compartments) do
		T.eq(#comp.loadConfigs, 1, "compartment " .. i)
		local e = comp.loadConfigs[1].cargoEntry
		T.truthy(deepEq(e.cargoTypeSet.cargoClassesIncluded, { "UNIVERSAL" }), "compartment " .. i)
		T.eq(e.capacity, 80)
		T.eq(#e.seats, 0, "no passenger seats on a cargo config")
	end
	T.eq(cost.shownCapacity(tv), 40)
	modesKept(d, "SHIP")
end)

T.test("cargo_only: a mixed config that is not a duplicate stays, without its seats", function()
	-- capacity differs from the UNIVERSAL one: two real choices remain
	local d = model({ { lc({ "UNIVERSAL" }, 80, ""), lc({ "PASSENGERS", "BULK" }, 40, "", seq(1, 10)) } }, "SHIP")
	local changes = run("dunara_castle", d)
	T.eq(changes[1], "cargo cargo_only (load configs 2 -> 2)")
	local lcs = d.metadata.transportVehicle.compartments[1].loadConfigs
	T.eq(#lcs, 2)
	T.truthy(deepEq(lcs[2].cargoEntry.cargoTypeSet.cargoClassesIncluded, { "BULK" }))
	T.eq(#lcs[2].cargoEntry.seats, 0)
	T.eq(lcs[2].cargoEntry.capacity, 40)
end)

T.test("cargo_only: the passenger cargo named as a type goes too", function()
	local l = lc({}, 80, "")
	l.cargoEntry.cargoTypeSet.cargoTypesIncluded = { cargo.PASSENGERS_TYPE }
	local d = model({ { l, lc({ "UNIVERSAL" }, 80, "") } }, "SHIP")
	run("dunara_castle", d)
	local lcs = d.metadata.transportVehicle.compartments[1].loadConfigs
	T.eq(#lcs, 1)
	T.truthy(deepEq(lcs[1].cargoEntry.cargoTypeSet.cargoClassesIncluded, { "UNIVERSAL" }))
end)

------------------------------------------------------------------------
-- fish_only
------------------------------------------------------------------------

T.test("fishing boats: fish by cargo type, no class, capacity kept", function()
	for name, shown in pairs({ british_columbia = 10, kakadua = 15, baltica = 20 }) do
		local d = REAL[name]()
		local mdlCap = d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity
		local changes, ctx = run(name, d)
		T.eq(changes[1], "cargo fish_only (load configs 1 -> 1)", name)
		T.eq(#ctx.warns, 0, name)
		local lcs = d.metadata.transportVehicle.compartments[1].loadConfigs
		T.eq(#lcs, 1, name)
		local e = lcs[1].cargoEntry
		T.truthy(deepEq(e.cargoTypeSet.cargoTypesIncluded, { "::/cargos/fish/fish.cargo" }), name .. " fish")
		T.eq(#e.cargoTypeSet.cargoClassesIncluded, 0, name .. " no class left (UNIVERSAL would take any cargo)")
		T.eq(#e.cargoTypeSet.cargoClassesExcluded, 0, name)
		T.eq(#e.cargoTypeSet.cargoTypesExcluded, 0, name)
		T.eq(e.capacity, mdlCap, name)
		T.eq(e.loadIndicator, "bay_0", name)
		-- cost.lua still counts the config (a cargo type carries)
		T.eq(cost.shownCapacity(d.metadata.transportVehicle), shown, name)
		T.truthy(not cost.passengersOnly(d.metadata.transportVehicle), name)
		modesKept(d, "SMALL_SHIP")
	end
end)

T.test("fishing boats: with FISH_ONLY off they stay as they are", function()
	local old = cargo.FISH_ONLY
	cargo.FISH_ONLY = false
	local ok, err = pcall(function()
		local d = REAL.british_columbia()
		T.eq(run("british_columbia", d), nil)
		T.truthy(deepEq(d, REAL.british_columbia()))
	end)
	cargo.FISH_ONLY = old
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- untouched
------------------------------------------------------------------------

T.test("rows without cargo and ships not in the table: unchanged, nil", function()
	local n = 0
	for _, row in ipairs(tbl.SHIPS) do
		if not row.cargo then
			n = n + 1
			local d = REAL.ds_schaffhausen_v02()
			T.eq(cargo.apply(file(row.file or row.id), d, row, fakeCtx()), nil, row.id)
			T.truthy(deepEq(d, REAL.ds_schaffhausen_v02()), row.id)
		end
	end
	T.truthy(n > 0)
	local d = REAL.dunara_castle()
	T.eq(cargo.apply(file("other_mods_ship"), d, nil, fakeCtx()), nil)
	T.truthy(deepEq(d, REAL.dunara_castle()))
end)

T.test("a ship already as asked: nil, nothing written", function()
	local d = REAL.wilhelm_v02()
	run("wilhelm_v02", d)
	local after = REAL.wilhelm_v02()
	run("wilhelm_v02", after)
	T.eq(run("wilhelm_v02", d), nil, "second time")
	T.truthy(deepEq(d, after))
end)

T.test("the model's own tables are not changed, new ones are written", function()
	local d = REAL.ds_schaffhausen_v02()
	local mixed = d.metadata.transportVehicle.compartments[1].loadConfigs[2]
	local set = mixed.cargoEntry.cargoTypeSet
	run("ds_schaffhausen_v02", d)
	T.truthy(deepEq(set.cargoClassesIncluded, { "PASSENGERS", "UNIVERSAL" }), "old set as it was")
	T.truthy(d.metadata.transportVehicle.compartments[1].loadConfigs[1] ~= mixed)
end)

------------------------------------------------------------------------
-- nothing would be left
------------------------------------------------------------------------

T.test("every load config would go: the ship stays as it was, one warning", function()
	-- passengers only on a ship with no passenger config at all
	local d = REAL.baltica()
	local changes, ctx = run("ds_schaffhausen_v02", d, { cargo = "passengers_only" })
	T.eq(changes, nil)
	T.truthy(deepEq(d, REAL.baltica()))
	T.eq(#ctx.warns, 1)
	T.truthy(ctx.warns[1]:find("compartment 1 with no load config", 1, true), ctx.warns[1])
end)

T.test("one compartment would be left empty: the whole ship stays as it was", function()
	-- compartment 1 would keep UNIVERSAL, compartment 2 nothing
	local d = model({ { lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") }, { lc({ "PASSENGERS" }, 80, "", seq(1, 20)) } }, "SHIP")
	local copy = model({ { lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") }, { lc({ "PASSENGERS" }, 80, "", seq(1, 20)) } }, "SHIP")
	local changes, ctx = run("dunara_castle", d)
	T.eq(changes, nil)
	T.truthy(deepEq(d, copy), "compartment 1 not written either")
	T.eq(#ctx.warns, 1)
	T.truthy(ctx.warns[1]:find("compartment 2", 1, true), ctx.warns[1])
end)

------------------------------------------------------------------------
-- odd data
------------------------------------------------------------------------

T.test("odd data: unknown kind warns, missing tables and configs pass", function()
	local d = REAL.baltica()
	local changes, ctx = run("baltica", d, { cargo = "goods_only" })
	T.eq(changes, nil)
	T.eq(#ctx.warns, 1)
	T.truthy(deepEq(d, REAL.baltica()))
	local row = { cargo = "cargo_only" }
	T.eq(cargo.apply(file("x"), nil, row, fakeCtx()), nil)
	T.eq(cargo.apply(file("x"), {}, row, fakeCtx()), nil)
	T.eq(cargo.apply(file("x"), { metadata = { transportVehicle = {} } }, row, fakeCtx()), nil)
	-- a ctx without a log does not break the warning
	T.eq(cargo.apply(file("x"), REAL.baltica(), { cargo = "passengers_only" }, {}), nil)
	-- a config with no cargo set (or an empty one) is left alone and kept
	local e = model({ { { cargoEntry = { capacity = 4 } }, lc({}, 8, ""), lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") } }, "SHIP")
	T.eq(run("dunara_castle", e)[1], "cargo cargo_only (load configs 3 -> 3)")
	local lcs = e.metadata.transportVehicle.compartments[1].loadConfigs
	T.eq(lcs[1].cargoEntry.capacity, 4)
	T.eq(lcs[2].cargoEntry.capacity, 8)
	T.truthy(deepEq(lcs[3].cargoEntry.cargoTypeSet.cargoClassesIncluded, { "UNIVERSAL" }))
	-- a compartment with no load configs to begin with stays so
	local z = model({ {}, { lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") } }, "SHIP")
	T.eq(run("dunara_castle", z)[1], "cargo cargo_only (load configs 1 -> 1)")
	T.eq(#z.metadata.transportVehicle.compartments[1].loadConfigs, 0)
end)

T.test("odd data: a compartment whose loadConfigs is not a table is neither read nor written", function()
	local ud = newproxy and newproxy(false) or function() end
	local d = model({ { lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") }, {} }, "SHIP")
	d.metadata.transportVehicle.compartments[2].loadConfigs = ud
	T.eq(run("dunara_castle", d)[1], "cargo cargo_only (load configs 1 -> 1)")
	T.eq(d.metadata.transportVehicle.compartments[2].loadConfigs, ud, "left as it was")
	T.truthy(deepEq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.cargoTypeSet.cargoClassesIncluded,
		{ "UNIVERSAL" }))
	-- a compartment that is not a table, and a cycle in the data, pass too
	local c = model({ { lc({ "PASSENGERS", "UNIVERSAL" }, 80, "") } }, "SHIP")
	c.metadata.transportVehicle.compartments[2] = "odd"
	c.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.self = c
	T.eq(run("dunara_castle", c)[1], "cargo cargo_only (load configs 1 -> 1)")
	T.eq(c.metadata.transportVehicle.compartments[2], "odd")
end)

T.test("warnings: once per file and ctx, not each time the model is read", function()
	local ctx = fakeCtx()
	local row = { cargo = "passengers_only" }
	cargo.apply(file("baltica"), REAL.baltica(), row, ctx)
	cargo.apply(file("baltica"), REAL.baltica(), row, ctx)
	T.eq(#ctx.warns, 1)
	cargo.apply(file("kakadua"), REAL.kakadua(), row, ctx)
	T.eq(#ctx.warns, 2, "another file warns")
	T.truthy(ctx.warns[2]:find(file("kakadua"), 1, true), ctx.warns[2])
end)
