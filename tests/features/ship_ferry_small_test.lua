-- The small ferry (ship rework stage 2, ship_rework_stage2_spec_20261123.md
-- part 3): a new model file, a copy of vanilla's british_columbia.mdl with
-- the definition only (D-20261123-24: meshes, materials, icons and sounds
-- stay base's, referenced by "::/"), carrying 12 passengers at 38 km/h.
-- Hidden (-1/-1) until ship_rework's table gives it its store years, so
-- with the feature off it never shows.
local T = ...

local registry = require "hummer_age_of_mobility::/core/registry.lua"

local DIR = "vehicle/ship/aom_ferry_small/"
local FILE = T.root .. "/content/" .. DIR .. "aom_ferry_small.mdl"
local BASE = "::/vehicle/ship/british_columbia/"

local function readFile(path)
	local fh = assert(io.open(path, "rb"), path)
	local s = fh:read("*a")
	fh:close()
	return s
end

-- the file's data() in an environment of its own; _ hands back the key as
-- the game does for a key it does not know
local function model()
	local env = { _ = function(k) return k end }
	setmetatable(env, { __index = _G })
	local chunk = assert(loadfile(FILE, "t", env))
	chunk()
	return rawget(env, "data")()
end

-- every string in t (nested), with the path to it
local function strings(t, path, out, seen)
	out = out or {}; seen = seen or {}; path = path or ""
	if seen[t] then return out end
	seen[t] = true
	for k, v in pairs(t) do
		local p = path .. "." .. tostring(k)
		if type(v) == "string" then out[#out + 1] = { p, v }
		elseif type(v) == "table" then strings(v, p, out, seen) end
	end
	return out
end

T.test("loads; one data() table, version 2", function()
	local m = model()
	T.eq(type(m), "table")
	T.eq(m.version, 2)
	T.eq(#m.lods, 3, "vanilla's three lods")
end)

T.test("the store: hidden (-1/-1), so off shows nothing; cost and running costs from base", function()
	local md = model().metadata
	T.eq(md.availability.yearFrom, -1)
	T.eq(md.availability.yearTo, -1)
	T.eq(md.cost.price, -1, "base's addCostMetadata sets the price")
	T.eq(md.maintenance.runningCosts, -1, "and the running costs")
	T.eq(md.cost.priceScale, nil)
	T.eq(md.maintenance.runningCostScale, nil)
end)

T.test("passengers only: one load config, PASSENGERS, 48 in the file (12 shown)", function()
	local tv = model().metadata.transportVehicle
	T.eq(#tv.compartments, 1)
	local lcs = tv.compartments[1].loadConfigs
	T.eq(#lcs, 1)
	local e = lcs[1].cargoEntry
	T.eq(e.capacity, 48)
	T.eq(e.capacity / 4, 12, "base shows a quarter")
	local cts = e.cargoTypeSet
	T.eq(#cts.cargoClassesIncluded, 1)
	T.eq(cts.cargoClassesIncluded[1], "PASSENGERS")
	T.eq(#cts.cargoClassesExcluded, 0)
	T.eq(#cts.cargoTypesIncluded, 0)
	T.eq(#cts.cargoTypesExcluded, 0)
	T.eq(e.loadIndicator, "", "as waimarie: no cargo bay for passengers")
	T.eq(#e.seats, 0, "as waimarie: passengers need no seat positions")
end)

T.test("small ship, 38 km/h, loadSpeed 15, comfort 0.6, more power than vanilla's 150 kW", function()
	local md = model().metadata
	local tv, wv = md.transportVehicle, md.waterVehicle
	T.eq(tv.carrier, "WATER")
	T.eq(#tv.transportModes, 1); T.eq(tv.transportModes[1], "SMALL_SHIP")
	T.eq(#tv.engineTransportModes, 1); T.eq(tv.engineTransportModes[1], "SMALL_SHIP")
	T.near(wv.topSpeed * 3.6, 38, 0.001, "km/h")
	T.eq(tv.loadSpeed, 15)
	T.eq(tv.comfortFactor, 0.6)
	T.eq(wv.availPower, 200000)
	T.truthy(wv.availPower > 150000)
end)

T.test("name and description are ship_rework's string keys", function()
	local d = model().metadata.description
	T.eq(d.name, registry.stringKey("ship_rework", "ferry_small_name"))
	T.eq(d.description, registry.stringKey("ship_rework", "ferry_small_desc"))
end)

T.test("icons: british_columbia's, by full path (base would look next to this file)", function()
	local d = model().metadata.description
	for key, suffix in pairs({ iconSmall = "_icon_small", icon3d = "_store", iconSmallCblend = "_icon_small_cblend",
			icon20 = "_icon20", icon20cblend = "_icon20_cblend" }) do
		T.eq(d[key], BASE .. "icons/british_columbia" .. suffix .. ".tga", key)
	end
end)

T.test("every file it names is base's, by \"::/\": no relative path, nothing of ours", function()
	local n, own = 0, 0
	for _, ps in ipairs(strings(model())) do
		local p, s = ps[1], ps[2]
		if s:find("%.%a+$") and (s:find("/") or s:find("%.msh$") or s:find("%.mtl$")) then
			n = n + 1
			T.truthy(s:find("^::/vehicle/"), p .. " = " .. s)
			if s:find("^" .. BASE:gsub("%p", "%%%0")) then own = own + 1 end
		end
	end
	T.truthy(n > 40, "meshes, materials, animations, sound, transformator, icons: " .. n)
	T.truthy(own > 30, "most from british_columbia's folder: " .. own)
	local m = model()
	for _, lod in ipairs(m.lods) do
		for _, ch in ipairs(lod.node.children) do
			if ch.mesh then T.truthy(ch.mesh:find("^" .. BASE:gsub("%p", "%%%0") .. "msh/"), ch.mesh) end
		end
	end
end)

T.test("the folder holds the .mdl alone: no mesh, material, texture or sound copied", function()
	local p = assert(io.popen('ls -1A "' .. T.root .. "/content/" .. DIR .. '"'))
	local files = {}
	for line in p:lines() do files[#files + 1] = line end
	p:close()
	T.eq(#files, 1, table.concat(files, ", "))
	T.eq(files[1], "aom_ferry_small.mdl")
end)

T.test("the head comment names the original and the changed fields", function()
	local first = readFile(FILE):match("^([^\n]*)\n")
	T.truthy(first:find("^%-%- Copy of vanilla's vehicle/ship/british_columbia/british_columbia%.mdl"), first)
	for _, field in ipairs({ "availability", "description", "PASSENGERS 48", "loadSpeed 10 %-> 15",
			"availPower 150000 %-> 200000", "topSpeed 9%.7222 %-> 10%.5556" }) do
		T.truthy(first:find(field), field)
	end
	T.truthy(readFile(FILE):find("\nfunction data%(%)"), "the definition follows")
end)
