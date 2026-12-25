-- ship_rework stage 2 (D-20261123-21) as one: its registration in
-- ship_rework.lua (the yard's loadModule modifier, the event's game
-- script, the strings the yard's module and the small ferry's .mdl ask
-- for), the 1966 window's row in aom_window/events.lua, the one year in
-- table.lua's M.YARD, cargo.lua's goods_only, stats.lua's yearFrom, and the
-- rows of the three container ships and the small ferry.
local T = ...

local f = T.feature("ship_rework")
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
local yard = require "hummer_age_of_mobility::/features/ship_rework/yard.lua"
local ev = require "hummer_age_of_mobility::/features/ship_rework/event.lua"
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"

local YARD_FILE = "hummer_age_of_mobility::/stations/water/aom_container_yard.module.lua"

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

local function lc(classes, capacity, types)
	return { cargoEntry = { capacity = capacity, loadIndicator = "", seats = {},
		cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes, cargoTypesExcluded = {}, cargoTypesIncluded = types or {} } },
		toHide = {} }
end

local function model(comps, years)
	local compartments = {}
	for i, lcs in ipairs(comps) do compartments[i] = { loadConfigs = lcs } end
	return { metadata = {
		availability = years or { yearFrom = 1970, yearTo = 2020 },
		transportVehicle = { carrier = "WATER", compartments = compartments, loadSpeed = 25 },
		waterVehicle = { topSpeed = 40 / 3.6 },
	} }
end

local function fakeCtx()
	local ctx = { warns = {}, infos = {} }
	ctx.log = {
		warn = function(s) ctx.warns[#ctx.warns + 1] = s end,
		info = function(s) ctx.infos[#ctx.infos + 1] = s end,
	}
	return ctx
end

local function classesOf(l) return table.concat(l.cargoEntry.cargoTypeSet.cargoClassesIncluded, ",") end

local function row(id)
	for _, r in ipairs(tbl.SHIPS) do if r.id == id then return r end end
	return nil
end

------------------------------------------------------------------------
-- registration (ship_rework.lua)
------------------------------------------------------------------------

-- the modifiers the dispatcher hands the game, on or off
local function installed(enabled)
	local registered = {}
	T.dispatch.installModifiers({ f }, { ship_rework = { enabled = enabled } }, function(kind, fn) registered[kind] = fn end)
	return registered
end

T.test("registration: loadModule gives the yard its year, on; off no modifier at all", function()
	T.eq(type(f.modifiers.loadModule), "function")
	local on = installed(true)
	T.truthy(on.loadModule and on.loadModel and on.loadConstruction, "the three kinds")
	local d = { availability = { yearFrom = -1, yearTo = -1 } }
	d = on.loadModule(YARD_FILE, d)
	T.eq(d.availability.yearFrom, 1966)
	T.eq(d.availability.yearTo, 0)
	-- another module is not the yard's
	local other = { availability = { yearFrom = 1850, yearTo = 0 } }
	T.eq(on.loadModule("::/stations/water/medium_pier.module.lua", other).availability.yearFrom, 1850)
	local off = installed(false)
	T.eq(off.loadModule, nil, "off: the yard stays hidden")
	T.eq(off.loadModel, nil, "off: the ferry stays hidden")
end)

T.test("registration: the game script is the event's", function()
	T.eq(f.gameScript, ev.gameScript)
	T.eq(type(f.gameScript.update), "function")
	T.eq(type(f.gameScript.onDisable), "function")
end)

T.test("registration: the strings the yard's module and the ferry's .mdl ask for", function()
	for _, k in ipairs({ "yard_name", "yard_desc", "ferry_small_name", "ferry_small_desc" }) do
		local s = f.strings[k]
		T.truthy(s, k)
		T.truthy(type(s.ja) == "string" and s.ja ~= "", k .. ".ja")
		T.truthy(type(s.en) == "string" and s.en ~= "", k .. ".en")
	end
	T.eq(f.strings.yard_name, yard.STRINGS.yard_name)
	-- the description's factor is the table's
	T.truthy(f.strings.yard_desc.en:find(tostring(tbl.YARD.loadSpeedModifier) .. " times", 1, true), f.strings.yard_desc.en)
	T.truthy(f.strings.yard_desc.ja:find(tostring(tbl.YARD.loadSpeedModifier) .. "倍", 1, true), f.strings.yard_desc.ja)
	-- the keys the files name are these
	local function names(path, key)
		local fh = assert(io.open(path, "r"))
		local src = fh:read("*a")
		fh:close()
		return src:find("hummer_age_of_mobility_ship_rework__s__" .. key, 1, true) ~= nil
	end
	T.truthy(names("content/stations/water/aom_container_yard.module.lua", "yard_name"))
	T.truthy(names("content/stations/water/aom_container_yard.module.lua", "yard_desc"))
	T.truthy(names("content/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl", "ferry_small_name"))
	T.truthy(names("content/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl", "ferry_small_desc"))
end)

T.test("one year: the yard, the event and the Tora read table.lua's M.YARD", function()
	T.eq(tbl.YARD.yearFrom, 1966)
	T.eq(yard.YARD, tbl.YARD)
	T.eq(ev.YEAR, tbl.YARD.yearFrom)
	T.eq(row("tora_typ").yearFrom, tbl.YARD.yearFrom)
end)

------------------------------------------------------------------------
-- the window's row (aom_window/events.lua)
------------------------------------------------------------------------

T.test("events: strawberries, then the super express, then the container (then the PCC cars)", function()
	T.eq(table.concat(events.ORDER, ","), "strawberries,super_express,container,pcc")
	local c = events.LIST.container
	T.eq(c.feature, "ship_rework")
	T.eq(c.textPath, "hummer_age_of_mobility::/features/ship_rework/event_text.lua")
	T.eq(c.art, "hummer_age_of_mobility::/features/ship_rework/event_art.tga")
	T.eq(c.introduced({ year = 1965 }), false)
	T.eq(c.introduced({ year = 1966 }), true)
	T.eq(c.introduced(nil), false)
	T.truthy(events.text("container"), "its text loads")
	-- all three due at once: one at a time, in that order
	local on = function() return true end
	local slices = { strawberries = { auto = { announced = true } }, express_fare = {}, ship_rework = { year = 1990 } }
	T.eq(events.due(on, function(id) return slices[id] end), "strawberries")
	T.eq(events.due(on, function(id) return slices[id] end, { strawberries = true }), "container")
end)

------------------------------------------------------------------------
-- goods_only (cargo.lua)
------------------------------------------------------------------------

T.test("goods_only: the Tora's bulk config goes, GOODS alone is kept", function()
	local d = model({ { lc({ "LIQUID", "FLATBED", "GOODS" }, 1280), lc({ "BULK" }, 1280) } })
	local ctx = fakeCtx()
	local ch = cargo.apply(file("tora_typ"), d, { cargo = "goods_only" }, ctx)
	T.eq(ch[1], "cargo goods_only (load configs 2 -> 1)")
	local lcs = d.metadata.transportVehicle.compartments[1].loadConfigs
	T.eq(#lcs, 1)
	T.eq(classesOf(lcs[1]), "GOODS")
	T.eq(lcs[1].cargoEntry.capacity, 1280, "capacity kept")
	T.eq(#ctx.warns, 0)
	-- again: nothing more to do
	T.eq(cargo.apply(file("tora_typ"), d, { cargo = "goods_only" }, ctx), nil)
end)

T.test("goods_only: every compartment (Virgo's two), cargo types dropped", function()
	local function comp() return { lc({ "FLATBED", "GOODS" }, 640), lc({ "BULK" }, 640) } end
	local d = model({ comp(), comp() })
	local ch = cargo.apply(file("virgo_universal"), d, { cargo = "goods_only" }, fakeCtx())
	T.eq(ch[1], "cargo goods_only (load configs 4 -> 2)")
	for i, c in ipairs(d.metadata.transportVehicle.compartments) do
		T.eq(#c.loadConfigs, 1, "compartment " .. i)
		T.eq(classesOf(c.loadConfigs[1]), "GOODS", "compartment " .. i)
	end
	-- a config with GOODS and a cargo type keeps GOODS alone
	d = model({ { lc({ "GOODS" }, 40, { "::/cargos/fish/fish.cargo" }) } })
	cargo.apply(file("x"), d, { cargo = "goods_only" }, fakeCtx())
	local l = d.metadata.transportVehicle.compartments[1].loadConfigs[1]
	T.eq(classesOf(l), "GOODS")
	T.eq(#l.cargoEntry.cargoTypeSet.cargoTypesIncluded, 0)
end)

T.test("goods_only: a ship with no GOODS config stays as it was, one warning", function()
	local d = model({ { lc({ "BULK" }, 320) } })
	local ctx = fakeCtx()
	T.eq(cargo.apply(file("odd"), d, { cargo = "goods_only" }, ctx), nil)
	T.eq(#d.metadata.transportVehicle.compartments[1].loadConfigs, 1)
	T.eq(classesOf(d.metadata.transportVehicle.compartments[1].loadConfigs[1]), "BULK")
	T.eq(#ctx.warns, 1)
	-- nil and empty data pass
	T.eq(cargo.apply(file("odd"), nil, { cargo = "goods_only" }, ctx), nil)
	T.eq(cargo.apply(file("odd"), {}, { cargo = "goods_only" }, ctx), nil)
	T.eq(cargo.apply(file("odd"), model({}), { cargo = "goods_only" }, ctx), nil)
end)

------------------------------------------------------------------------
-- yearFrom (stats.lua)
------------------------------------------------------------------------

T.test("yearFrom: nil leaves it, a number is written and listed", function()
	local d = model({ { lc({ "GOODS" }, 320) } }, { yearFrom = 1970, yearTo = 2020 })
	T.eq(stats.apply(file("x"), d, { id = "x" }, {}), nil)
	T.eq(d.metadata.availability.yearFrom, 1970)
	local ch = stats.apply(file("x"), d, { id = "x", yearFrom = 1966 }, {})
	T.eq(table.concat(ch, ", "), "yearFrom 1970 -> 1966")
	T.eq(d.metadata.availability.yearFrom, 1966)
	T.eq(d.metadata.availability.yearTo, 2020, "yearTo untouched")
	-- the same again: nothing listed
	T.eq(stats.apply(file("x"), d, { id = "x", yearFrom = 1966 }, {}), nil)
	-- a game update that moved it: said
	d = model({ { lc({ "GOODS" }, 320) } }, { yearFrom = 1975, yearTo = 2020 })
	ch = stats.apply(file("x"), d, { id = "x", was = { yearFrom = 1970 }, yearFrom = 1966 }, {})
	T.eq(ch[1], "yearFrom was 1975, table expected 1970")
	T.eq(d.metadata.availability.yearFrom, 1966)
	-- no availability table: nothing written, no error
	d = model({ { lc({ "GOODS" }, 320) } })
	d.metadata.availability = nil
	T.eq(stats.apply(file("x"), d, { id = "x", yearFrom = 1966 }, {}), nil)
end)

T.test("yearFrom and yearTo: the small ferry's -1 / -1 become its store years", function()
	local r = tbl.rowOf(file("aom_ferry_small"))
	local d = model({ { lc({ "PASSENGERS" }, 48) } }, { yearFrom = -1, yearTo = -1 })
	-- the file's (content/vehicle/ship/aom_ferry_small)
	d.metadata.transportVehicle.loadSpeed, d.metadata.waterVehicle.topSpeed = 15, 10.5556
	local ch = stats.apply(file("aom_ferry_small"), d, r, {})
	T.eq(d.metadata.availability.yearFrom, 1850)
	T.eq(d.metadata.availability.yearTo, 1960)
	T.eq(table.concat(ch, ", "), "yearFrom -1 -> 1850, yearTo -1 -> 1960")
	T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 48, "seats kept")
end)

------------------------------------------------------------------------
-- the rows (table.lua)
------------------------------------------------------------------------

T.test("rows: the three container ships goods only, stage 1's numbers kept; the Tora from 1966", function()
	local want = {
		tora_typ = { capacity = 320, loadSpeed = nil, yearFrom = 1966 },
		virgo_universal = { capacity = 400, loadSpeed = 30 },
		yara_birkeland = { capacity = 640, loadSpeed = 35 },
	}
	for id, w in pairs(want) do
		local r = row(id)
		T.eq(r.cargo, "goods_only", id)
		T.eq(r.capacity, w.capacity, id .. " capacity")
		T.eq(r.loadSpeed, w.loadSpeed, id .. " loadSpeed")
		T.eq(r.topSpeed, nil, id .. " topSpeed unchanged")
		T.eq(r.yearFrom, w.yearFrom, id .. " yearFrom")
		T.eq(r.yearTo, nil, id .. " yearTo")
	end
	T.eq(row("tora_typ").was.yearFrom, 1970)
end)

T.test("rows: the small ferry, 1850 to 1960, the file's speed and loadSpeed", function()
	local r = tbl.rowOf(file("aom_ferry_small"))
	T.truthy(r, "found by its file name")
	T.eq(r.id, "aom_ferry_small")
	T.eq(r.yearFrom, 1850, "from 1850: no passenger ship sold before 1884 otherwise")
	T.eq(r.yearTo, 1960)
	T.eq(r.capacity, nil, "passengers alone: no cargo capacity")
	T.eq(r.cargo, nil)
	T.eq(r.topSpeed, nil)
	T.eq(r.loadSpeed, nil)
	T.eq(r.was.topSpeed, 38)
	T.eq(r.was.loadSpeed, 15)
	T.eq(r.was.yearFrom, -1)
	T.eq(r.was.yearTo, -1)
	T.eq(r.official, nil)
	-- the ordinary formula: not a planing ship
	T.eq(tbl.isPlaning(file("aom_ferry_small")), false)
end)

------------------------------------------------------------------------
-- the small ferry and vehicle_emissions (runs before ship_rework, so it
-- sees the file's hidden -1 and the rules cannot place the ferry: its
-- values are table rows, the ones the rules give its .mdl at 1850)
------------------------------------------------------------------------

T.test("emissions: the small ferry has its rows, under both names, as the rules give it in 1850", function()
	local emis = require "hummer_age_of_mobility::/features/vehicle_emissions/apply.lua"
	local emodel = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
	local env = { _ = function(s) return s end }
	local chunk = assert(loadfile("content/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl", "t", env))
	chunk()
	local md = env.data().metadata
	T.eq(md.availability.yearFrom, -1, "hidden in the file")
	local dated = env.data().metadata
	dated.availability.yearFrom = tbl.rowOf(file("aom_ferry_small")).yearFrom
	local want = emodel.compute(assert(emis.rowFromMetadata("vehicle/ship/aom_ferry_small/aom_ferry_small.mdl", dated)), "europe")
	for _, name in ipairs({ "::/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl",
			"hummer_age_of_mobility::/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl" }) do
		local v, why = emis.valuesFor(name, md, true, "europe")
		T.truthy(v, name .. ": " .. tostring(why))
		T.eq(v.source, "table", name)
		T.eq(v.class, want.class, name)
		for _, m in ipairs({ "idle", "power", "speed" }) do
			T.near(v.pollution[m], want.pollution[m], 1e-3, name .. " pollution " .. m)
			T.near(v.noise[m], want.noise[m], 1e-3, name .. " noise " .. m)
		end
	end
end)

------------------------------------------------------------------------
-- the store years filling the gaps the cargo-only ships leave
-- (aom-design, 2026-11-23): the small ferry from 1850 (with the Wilhelm
-- and the Dunara Castle cargo only, no passenger ship before 1884
-- otherwise), the Terra Nova to 1990 (with the Tora goods only, no larger
-- bulk and plain cargo ship from 1975 to 1990 otherwise)
------------------------------------------------------------------------

T.test("rows: the Terra Nova sold to 1990, base's 1975 its was", function()
	local r = row("terra_nova")
	T.eq(r.yearTo, 1990)
	T.eq(r.was.yearTo, 1975)
	T.eq(r.yearFrom, nil, "start unchanged")
	T.eq(r.cargo, nil, "still takes bulk and plain cargo")
	-- the store: 1975 -> 1990 written, listed in the changes
	local d = model({ { lc({ "COAL" }, 200) } }, { yearFrom = 1925, yearTo = 1975 })
	local ch = stats.apply(file("terra_nova"), d, r, {})
	T.eq(d.metadata.availability.yearTo, 1990)
	local listed = false
	for _, c in ipairs(ch or {}) do if c == "yearTo 1975 -> 1990" then listed = true end end
	T.truthy(listed, "changes: " .. table.concat(ch or {}, ", "))
end)

T.test("era lists: the Terra Nova goes off sale in the 1990 line, no longer in 1975's; the small ferry's 1850 adds no line", function()
	local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
	for _, region in ipairs({ "europe", "north_america", "japan" }) do
		local function lines(decade, lang)
			local d = texts.decades[region][decade]
			return d and d.impacts and d.impacts.vehicles and d.impacts.vehicles[lang] or {}
		end
		local function find(decade, lang, prefix, name)
			for _, l in ipairs(lines(decade, lang)) do
				if l:sub(1, #prefix) == prefix and l:find(name, 1, true) then return true end
			end
			return false
		end
		T.truthy(find(1990, "en", "1990: off sale", "Terra Nova"), region .. ": 1990 off sale names the Terra Nova")
		T.truthy(find(1990, "ja", "1990年: 販売終了", "テラノヴァ"), region .. ": 1990年 販売終了 にテラノヴァ")
		T.eq(find(1970, "en", "1975: off sale", "Terra Nova"), false, region .. ": not in 1975's line")
		T.eq(find(1970, "ja", "1975年: 販売終了", "テラノヴァ"), false, region .. ": 1975年の行に無い")
		-- the small ferry: on sale before the first game start (1900), so
		-- no "new" line in any decade; only its sale end in 1960
		for d in pairs(texts.decades[region]) do
			for _, l in ipairs(lines(d, "en")) do
				if l:find("Small Ferry", 1, true) then
					T.truthy(l:sub(1, #"1960: off sale") == "1960: off sale", region .. " " .. d .. ": " .. l)
				end
			end
		end
	end
end)

T.test("events: the container's picture in the mod and in the window, its credit under it", function()
	local fh = assert(io.open(T.root .. "/content/features/ship_rework/event_art.tga", "rb"))
	local h = fh:read(18)
	fh:close()
	-- a TGA of 720 x 405, uncompressed true colour, as the other events'
	T.eq(h:byte(3), 2, "uncompressed true colour")
	T.eq(h:byte(13) + h:byte(14) * 256, 720); T.eq(h:byte(15) + h:byte(16) * 256, 405)
	T.eq(h:byte(17), 24)
	local t = events.text("container")
	local ui = function(k) return k end
	for _, lang in ipairs({ "ja", "en" }) do
		local p = events.popup({ lang = lang, ui = ui, event = "container" })
		T.truthy(p, lang .. ": the window's data")
		T.eq(p.image, events.LIST.container.art, lang)
		T.eq(p.imageCredit, t.artCredit[lang], lang .. ": the credit under the picture")
	end
end)
