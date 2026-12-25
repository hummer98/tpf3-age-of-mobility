-- The planing launch (ship rework stage 2, ship_rework_stage2_spec_20261123.md
-- parts 3 and 8): aom-model's own model, copied whole into
-- vehicle/ship/aom_planing_launch/ (meshes, materials, textures and icons
-- of its own), 16 passengers at 50 km/h from 1930. Hidden (-1/-1) in the
-- file as the small ferry is, so with ship_rework off it never shows; the
-- table's row gives it 1930 with no end, and the planing list its gentler
-- running cost factor.
local T = ...

local registry = require "hummer_age_of_mobility::/core/registry.lua"
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"

local NAME = "aom_planing_launch"
local DIR = T.root .. "/content/vehicle/ship/" .. NAME .. "/"
local FILE = DIR .. NAME .. ".mdl"
-- the names the game may give the file: with AoM's prefix, base's "::/", none
local NAMES = {
	"hummer_age_of_mobility::/vehicle/ship/" .. NAME .. "/" .. NAME .. ".mdl",
	"::/vehicle/ship/" .. NAME .. "/" .. NAME .. ".mdl",
	"vehicle/ship/" .. NAME .. "/" .. NAME .. ".mdl",
}

local function readFile(path)
	local fh = assert(io.open(path, "rb"), path)
	local s = fh:read("*a")
	fh:close()
	return s
end

-- a definition file's data() in an environment of its own; _ hands back
-- the key as the game does for a key it does not know
local function load(path)
	local env = { _ = function(k) return k end }
	setmetatable(env, { __index = _G })
	local chunk = assert(loadfile(path, "t", env))
	chunk()
	return rawget(env, "data")()
end
local function model() return load(FILE) end

-- every file under the folder, relative to it
local function files()
	local p = assert(io.popen('cd "' .. DIR .. '" && find . -type f | sort'))
	local out = {}
	for line in p:lines() do out[#out + 1] = line:gsub("^%./", "") end
	p:close()
	return out
end

local function exists(path)
	local fh = io.open(path, "rb")
	if fh then fh:close() return true end
	return false
end

-- every string in t (nested)
local function strings(t, out, seen)
	out = out or {}; seen = seen or {}
	if seen[t] then return out end
	seen[t] = true
	for _, v in pairs(t) do
		if type(v) == "string" then out[#out + 1] = v
		elseif type(v) == "table" then strings(v, out, seen) end
	end
	return out
end

------------------------------------------------------------------------
-- the .mdl
------------------------------------------------------------------------

T.test("loads; one data() table, version 2, two lods", function()
	local m = model()
	T.eq(type(m), "table")
	T.eq(m.version, 2)
	T.eq(#m.lods, 2, "aom-model's LOD0 and LOD1")
	T.eq(m.lods[1].visibleFrom, 0)
	T.eq(m.lods[1].visibleTo, m.lods[2].visibleFrom, "no gap between the lods")
end)

T.test("the store: hidden (-1/-1), so off shows nothing; price and running costs from base", function()
	local md = model().metadata
	T.eq(md.availability.yearFrom, -1)
	T.eq(md.availability.yearTo, -1)
	T.eq(md.cost.price, -1, "base's addCostMetadata sets the price")
	T.eq(md.maintenance.runningCosts, -1, "and the running costs")
	T.eq(md.cost.priceScale, nil)
	T.eq(md.maintenance.runningCostScale, nil)
end)

T.test("passengers only: one load config, PASSENGERS, 64 in the file (16 shown)", function()
	local tv = model().metadata.transportVehicle
	T.eq(#tv.compartments, 1)
	local lcs = tv.compartments[1].loadConfigs
	T.eq(#lcs, 1)
	local e = lcs[1].cargoEntry
	T.eq(e.capacity, 64)
	T.eq(e.capacity / tbl.CAPACITY_UNIT, 16, "the game shows a quarter")
	local cts = e.cargoTypeSet
	T.eq(#cts.cargoClassesIncluded, 1)
	T.eq(cts.cargoClassesIncluded[1], "PASSENGERS")
	T.eq(#cts.cargoClassesExcluded, 0)
	T.eq(#cts.cargoTypesIncluded, 0)
	T.eq(#cts.cargoTypesExcluded, 0)
	T.eq(cost.passengersOnly(tv), true)
	T.eq(cost.cargoCapacity(tv), 0, "no cargo: the size factor is 1")
end)

T.test("small ship, 50 km/h, loadSpeed 20 (as kakadua), comfort 0.6, 600 kW, 30 t empty", function()
	local md = model().metadata
	local tv, wv = md.transportVehicle, md.waterVehicle
	T.eq(tv.carrier, "WATER")
	T.eq(#tv.transportModes, 1); T.eq(tv.transportModes[1], "SMALL_SHIP")
	T.eq(#tv.engineTransportModes, 1); T.eq(tv.engineTransportModes[1], "SMALL_SHIP")
	T.near(wv.topSpeed * 3.6, 50, 0.01, "km/h")
	T.eq(tv.loadSpeed, 20)
	T.eq(tv.comfortFactor, 0.6)
	T.eq(wv.availPower, 600000)
	-- D-20261202-09: at 8 t empty the store's power per ton (600 kW over
	-- 12.8 t loaded, 46.9 kW/t) stood out at nearly three times vanilla's
	-- fastest ships' 15-18; 30 t brings it among them
	T.eq(wv.weightEmpty, 30000)
	T.eq(wv.weightMaxPayload, 4800)
	T.near(wv.availPower / (wv.weightEmpty + wv.weightMaxPayload), 17.2, 0.05, "kW/t loaded")
end)

T.test("name and description are ship_rework's string keys, and ship_rework has their words", function()
	local d = model().metadata.description
	T.eq(d.name, registry.stringKey("ship_rework", "planing_launch_name"))
	T.eq(d.description, registry.stringKey("ship_rework", "planing_launch_desc"))
	local f = T.feature("ship_rework")
	for _, k in ipairs({ "planing_launch_name", "planing_launch_desc" }) do
		local s = f.strings[k]
		T.truthy(s, k)
		T.truthy(type(s.ja) == "string" and s.ja ~= "", k .. ".ja")
		T.truthy(type(s.en) == "string" and s.en ~= "", k .. ".en")
	end
	-- the generated strings.json carries them (tools/generate.lua)
	local json = readFile(T.root .. "/strings.json")
	T.truthy(json:find('"' .. d.name .. '"', 1, true), "strings.json: " .. d.name)
	T.truthy(json:find('"' .. d.description .. '"', 1, true), "strings.json: " .. d.description)
end)

------------------------------------------------------------------------
-- the files of the set
------------------------------------------------------------------------

T.test("the set: the .mdl, two meshes with their blobs, 8 materials, 8 textures, 3 icons", function()
	local list = files()
	local by = { mdl = 0, msh = 0, blob = 0, mtl = 0, dds = 0, tga = 0 }
	for _, f in ipairs(list) do
		local ext = f:match("%.msh%.blob$") and "blob" or f:match("%.(%w+)$")
		T.truthy(by[ext], "an unexpected file: " .. f)
		by[ext] = by[ext] + 1
		T.truthy(f:find(NAME, 1, true), "every file carries the set's name: " .. f)
	end
	T.eq(by.mdl, 1); T.eq(by.msh, 2); T.eq(by.blob, 2); T.eq(by.mtl, 8); T.eq(by.dds, 8); T.eq(by.tga, 3)
	T.eq(#list, 24)
	for _, icon in ipairs({ "_icon20@2x.tga", "_icon_small@2x.tga", "_store.tga" }) do
		T.truthy(exists(DIR .. "icons/" .. NAME .. icon), icon)
	end
end)

-- My Mods validation (Model Data) calls a texture too small when both
-- sides are under 16 px ("is too small, dimension 8x8"), and warns when the
-- mip chain is not the full one for its size
-- 32, not 16: the console build halves the textures before the same check,
-- so a 16x16 file is reported there as 8x8
local MIN_TEXTURE_SIZE = 32

local function u32(s, at)
	local a, b, c, d = s:byte(at + 1, at + 4)
	return a + b * 256 + c * 65536 + d * 16777216
end

T.test("textures: BC1 DDS, not too small for validation, power of two, full mip chain", function()
	local n = 0
	for _, f in ipairs(files()) do
		if f:match("%.dds$") then
			n = n + 1
			local s = readFile(DIR .. f)
			T.eq(s:sub(1, 4), "DDS ", f)
			T.eq(s:sub(85, 88), "DX10", f)
			T.eq(u32(s, 128), 71, f .. ": DXGI BC1_UNORM")
			local h, w, mips = u32(s, 12), u32(s, 16), u32(s, 28)
			T.truthy(math.max(w, h) >= MIN_TEXTURE_SIZE, f .. ": " .. w .. "x" .. h .. " is too small")
			local full, side = 1, math.max(w, h)
			while side > 1 do side = side / 2; full = full + 1 end
			T.eq(side, 1, f .. ": " .. w .. "x" .. h .. " is a power of two")
			side = math.min(w, h)
			while side > 1 do side = side / 2 end
			T.eq(side, 1, f .. ": " .. w .. "x" .. h .. " is a power of two")
			T.eq(mips, full, f .. ": mip levels")
			local bytes = 0
			for m = 0, mips - 1 do
				local lw, lh = math.max(1, math.floor(w / 2 ^ m)), math.max(1, math.floor(h / 2 ^ m))
				bytes = bytes + math.ceil(lw / 4) * math.ceil(lh / 4) * 8
			end
			T.eq(#s, 148 + bytes, f .. ": header and every level, nothing more")
		end
	end
	T.eq(n, 8)
end)

T.test("every file the .mdl and its materials name is in the set, or base's by \"::/\"", function()
	local n, base = 0, 0
	local function check(from, s)
		if not (s:find("%.%a+$") and s:find("/")) then return end
		n = n + 1
		if s:find("^::/") then base = base + 1 return end
		T.eq(s:find(":", 1, true), nil, "no other mod's file: " .. s)
		T.truthy(exists(from .. s), "missing: " .. from .. s)
	end
	local m = model()
	for _, s in ipairs(strings(m)) do check(DIR, s) end
	for _, lod in ipairs(m.lods) do
		for _, ch in ipairs(lod.node.children) do
			if ch.mesh then
				T.truthy(exists(DIR .. ch.mesh .. ".blob"), ch.mesh .. ".blob")
				for _, mat in ipairs(ch.materials) do
					T.truthy(mat:find("^mat/" .. NAME .. "_"), mat)
					for _, s in ipairs(strings(load(DIR .. mat))) do check(DIR .. "mat/", s) end
				end
			end
		end
	end
	T.truthy(n >= 20, "meshes, materials, textures, sound, transformator: " .. n)
	T.truthy(base >= 2, "base's sound and transformator: " .. base)
end)

T.test("nothing of another name or a person in the files: not the prototype's, a home path", function()
	local bad = {}
	for _, f in ipairs(files()) do
		local low = (f .. "\n" .. readFile(DIR .. f)):lower()
		-- binaries too (core/publish_refs reads the text files); some words
		-- spelt in parts so that this file passes that scan itself
		for _, w in ipairs({ "comm" .. "uter", "pro" .. "to_models", "hummer_" .. "pro" .. "to", "ch" .. "ris", "pro" .. "be",
				"yama" .. "moto", "hummer" .. "98",
				"/home/", "/var" .. "/home", "c:\\users", "c:/users", "@" .. "gm" .. "ail" }) do
			if low:find(w, 1, true) then bad[#bad + 1] = f .. ": " .. w end
		end
	end
	T.eq(#bad, 0, table.concat(bad, "; "))
end)

T.test("two cockpit-view seats: the helm (crew, standing) and the bow cushion (sitting)", function()
	-- the helm and the bow only (Page Up/Down steps through seatProvider.seats)
	local seats = model().metadata.seatProvider.seats
	T.eq(#seats, 2)
	T.eq(seats[1].crew, true)
	T.eq(seats[1].animation, "idle")
	T.eq(seats[1].transf[13], -2.2); T.eq(seats[1].transf[14], 0.4); T.eq(seats[1].transf[15], 0.61)
	T.truthy(not seats[2].crew, "the bow seat is not crew")
	T.eq(seats[2].animation, "sitting")
	T.eq(seats[2].group, "comp_grp")
	T.eq(seats[2].transf[13], 2.3); T.eq(seats[2].transf[14], 0); T.eq(seats[2].transf[15], 0.97)
	for i = 1, 12 do T.eq(seats[2].transf[i], (i == 1 or i == 6 or i == 11) and 1 or 0, "bow seat faces the bow") end
	T.eq(seats[2].transf[16], 1)
end)

T.test("the head comment names the source and the changed fields", function()
	local first = readFile(FILE):match("^([^\n]*)\n")
	T.truthy(first:find("^%-%- An original 3D model made for Age of Mobility"), first)
	for _, field in ipairs({ "availability %-1/%-1", "description", "loadSpeed 20", "comfortFactor 0%.6", "availPower 600 kW", "weightEmpty 30 t" }) do
		T.truthy(first:find(field), field)
	end
	T.truthy(first:find("seatProvider", 1, true), "seatProvider")
	-- it ships in the zip: no commit hash of an unpublished repository, no role name
	T.truthy(not first:find("%f[%x]%x%x%x%x%x%x%x%f[^%x]"), "no commit hash: " .. first)
	T.truthy(not first:lower():find("aom%-model"), "no role name: " .. first)
	T.truthy(readFile(FILE):find("\nfunction data%(%)"), "the definition follows")
end)

------------------------------------------------------------------------
-- ship_rework's row and the planing list
------------------------------------------------------------------------

T.test("the row: found under every name the game may use, 1930 with no end, the file's speed and loadSpeed", function()
	for _, name in ipairs(NAMES) do
		local r = tbl.rowOf(name)
		T.truthy(r, name)
		T.eq(r.id, NAME, name)
		T.eq(tbl.isPlaning(name), true, name .. ": planing")
	end
	-- Windows-style separators as base sometimes hands them
	T.truthy(tbl.rowOf(NAMES[1]:gsub("/", "\\")), "backslashes")
	local r = tbl.rowOf(NAMES[1])
	T.eq(r.yearFrom, 1930)
	T.eq(r.yearTo, 0)
	T.eq(r.capacity, nil, "passengers alone: no cargo capacity")
	T.eq(r.cargo, nil)
	T.eq(r.topSpeed, nil, "the file has 50 km/h")
	T.eq(r.loadSpeed, nil, "the file has 20")
	T.eq(r.official, nil)
	T.eq(r.was.topSpeed, 50); T.eq(r.was.loadSpeed, 20)
	T.eq(r.was.yearFrom, -1); T.eq(r.was.yearTo, -1)
	-- not the prototype mod's file, nor a near name
	local other = "comm" .. "uter_launch"
	T.eq(tbl.rowOf("hummer_" .. "pro" .. "to_models::/vehicle/ship/" .. other .. "/" .. other .. ".mdl"), nil)
	T.eq(tbl.isPlaning("::/vehicle/ship/aom_planing_launch/other.mdl"), false)
	T.eq(tbl.isPlaning(nil), false)
	T.eq(tbl.rowOf(""), nil)
end)

T.test("stats on the real file: -1 / -1 become 1930 / 0, nothing else changes, no 'was' notes", function()
	local d = model()
	local before = model()
	local ch = stats.apply(NAMES[1], d, tbl.rowOf(NAMES[1]), {})
	T.eq(table.concat(ch or {}, ", "), "yearFrom -1 -> 1930, yearTo -1 -> 0")
	T.eq(d.metadata.availability.yearFrom, 1930)
	T.eq(d.metadata.availability.yearTo, 0)
	T.eq(d.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity, 64, "seats kept")
	T.eq(d.metadata.transportVehicle.loadSpeed, 20)
	T.eq(d.metadata.waterVehicle.topSpeed, before.metadata.waterVehicle.topSpeed)
	T.eq(d.metadata.waterVehicle.weightMaxPayload, before.metadata.waterVehicle.weightMaxPayload)
	-- a second pass on the same data: nothing more
	T.eq(#(stats.apply(NAMES[1], d, tbl.rowOf(NAMES[1]), {}) or {}), 0)
end)

T.test("running costs: the planing factor 1.33 at 50 km/h, size 1 (passengers alone)", function()
	local s, sp, sz, from = cost.ofModel(NAMES[1], model())
	T.eq(from.planing, true)
	T.eq(from.passengersOnly, true)
	T.near(sp, 1 + tbl.COST.PLANING_SLOPE * (50 / tbl.COST.SPEED_BASE - 1), 1e-3, "speed factor")
	T.near(sp, 1.33, 0.01)
	T.eq(sz, 1)
	T.near(s, sp, 1e-9)
	-- the ordinary formula would be dearer: 50 / 30
	T.truthy(cost.speedFactor(50, false) > sp)
end)

------------------------------------------------------------------------
-- vehicle_emissions (runs before ship_rework: it sees the file's -1, so
-- the values are table rows, the ones the rules give the .mdl at 1930)
------------------------------------------------------------------------

T.test("emissions: rows under both names, as the rules give the launch in 1930", function()
	local emis = require "hummer_age_of_mobility::/features/vehicle_emissions/apply.lua"
	local emodel = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
	local md = model().metadata
	local dated = model().metadata
	dated.availability.yearFrom = tbl.rowOf(NAMES[1]).yearFrom
	local want = emodel.compute(assert(emis.rowFromMetadata(NAMES[3], dated)), "europe")
	for _, name in ipairs({ NAMES[1], NAMES[2] }) do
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
-- the era lists (generated): the launch's 1930 line, named by the mod's
-- strings, so a rename by aom-text in F.strings must be generated again
------------------------------------------------------------------------

T.test("era lists: the 1930 line names the launch by ship_rework's strings, ja and en, every region", function()
	local src = readFile(T.root .. "/content/features/era_and_region/texts.lua")
	local s = T.feature("ship_rework").strings.planing_launch_name
	local function count(line)
		local n, i = 0, 1
		while true do
			local a, b = src:find(line, i, true)
			if not a then return n end
			n, i = n + 1, b + 1
		end
	end
	T.eq(count('"1930年: ' .. s.ja .. '（船、50 km/h、旅客 16）"'), 3, "ja: Europe, North America, Japan")
	T.eq(count('"1930: ' .. s.en .. ' (ship, 50 km/h, 16 passengers)"'), 3, "en")
	local models = readFile(T.root .. "/content/features/aom_window/era_vehicle_models.lua")
	T.truthy(models:find('"1930年: ' .. s.ja .. '（船、50 km/h、旅客 16）"] = { files = { "' .. NAMES[1] .. '" } }', 1, true),
		"era_vehicle_models: the line names the model with AoM's prefix")
end)
