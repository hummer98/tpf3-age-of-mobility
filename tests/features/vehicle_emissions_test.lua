local T = ...

local f = T.feature("vehicle_emissions")
local apply = require "hummer_age_of_mobility::/features/vehicle_emissions/apply.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local tbl = require "hummer_age_of_mobility::/features/vehicle_emissions/table.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

local era = T.feature("era_and_region")

-- the loadModel modifier as the game runs it, with raw params (this
-- feature's and era_and_region's) and runFn's config dict (load)
local function run(raw, fileName, data, load)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f, era }, raw), addModifier, load)
	return w.applyModifiers("loadModel", fileName, data), w
end

-- a model's data after base's conversion (probe C2: score kept, idle /
-- speed / power already filled in)
local function vanillaData(extra)
	local md = {
		availability = { yearFrom = 1990, yearTo = 0 },
		emissions = {
			noise = { score = 48.52, idle = 40.76, speed = 8.73, power = 8.73, unmaintained = 61.8 },
			pollution = { score = 70, idle = 19.6, speed = 4.2, power = 4.2, unmaintained = 12 },
		},
		landVehicle = { engines = { { power = 190, tractiveEffort = 28, type = "DIESEL" } }, topSpeed = 25 },
		transportVehicle = {
			carrier = "ROAD",
			compartments = { { loadConfigs = { { cargoEntries = { { capacity = 68, cargoTypeSet = { cargoClassesIncluded = { "PASSENGERS" } } } } } } } },
			transportModes = { "BUS" },
		},
	}
	for k, v in pairs(extra or {}) do md[k] = v end
	return { metadata = md }
end

local D40 = "::/vehicle/bus/d40/d40.mdl"

------------------------------------------------------------------------
-- settings
------------------------------------------------------------------------

T.test("options: on by default, x1.0, other mods computed, no region setting of its own", function()
	local o = T.options({ f }, {}).vehicle_emissions
	T.eq(o.enabled, true)
	T.eq(o.scale, 1)
	T.eq(o.region, nil, "the region is era_and_region's")
	T.eq(o.other_mods, true)
	T.eq(o.dust, 1)
	T.eq(#f.params, 3)
	T.eq(#f.params[1].values, 4)
	local vals = {}
	for _, v in ipairs(f.params[1].values) do vals[#vals + 1] = tostring(v.value) end
	T.eq(table.concat(vals, ","), "0.5,0.75,1,1.5")
	T.eq(T.options({ f }, { vehicle_emissions__scale = 1 }).vehicle_emissions.scale, 0.5)
	T.eq(T.options({ f }, { vehicle_emissions__other_mods = 2 }).vehicle_emissions.other_mods, false)
	vals = {}
	for _, v in ipairs(f.params[3].values) do vals[#vals + 1] = tostring(v.value) end
	T.eq(f.params[3].key, "dust")
	T.eq(table.concat(vals, ","), "0,0.5,1,2")
	T.eq(T.options({ f }, { vehicle_emissions__dust = 1 }).vehicle_emissions.dust, 0)
end)

------------------------------------------------------------------------
-- the table and the model shipped with the mod
------------------------------------------------------------------------

T.test("table: 400 vehicles, known classes, non-negative numbers, scale", function()
	local n, bad = 0, {}
	for key, e in pairs(tbl.vehicles) do
		n = n + 1
		-- base by path; an official mod's model with its mod id in front
		-- (and AoM's own small ferry and planing launch, ship_rework stage 2,
		-- with its prefix too)
		if not (key:find("^vehicle/.+%.mdl$") or key:find("^ug_[%w_]+::vehicle/.+%.mdl$")
				or key == "hummer_age_of_mobility::vehicle/ship/aom_ferry_small/aom_ferry_small.mdl"
				or key == "hummer_age_of_mobility::vehicle/ship/aom_planing_launch/aom_planing_launch.mdl") then bad[#bad + 1] = "key " .. key end
		if not model.CLASS[e.class] then bad[#bad + 1] = "class " .. tostring(e.class) end
		for _, m in ipairs(model.METRICS) do
			for _, c in ipairs(model.COMPONENTS) do
				local v = e[m] and e[m][c]
				if type(v) ~= "number" or v < 0 then bad[#bad + 1] = key .. " " .. m .. "." .. c end
			end
		end
	end
	T.eq(n, 400)
	T.eq(#bad, 0, table.concat(bad, "; "))
	T.truthy(type(tbl.scale) == "table" and tbl.scale.pollution > 0 and tbl.scale.noise > 0)
	T.eq(tbl.version, 4)
end)

T.test("table: petrol and diesel are one class, the VTOL electric, the Eurodual electric", function()
	local seen = {}
	for _, e in pairs(tbl.vehicles) do seen[e.class] = true end
	T.eq(seen.gasoline, nil); T.eq(seen.diesel_early, nil); T.eq(seen.diesel_late, nil)
	T.truthy(seen.combustion)
	T.eq(tbl.vehicles["vehicle/helicopter/leonardo_aw609/leonardo_aw609.mdl"].class, "air_electric")
	T.eq(tbl.vehicles["vehicle/train/eurodual/eurodual.mdl"].class, "electric")
	T.eq(tbl.vehicles["vehicle/bus/citroen_cityrama/citroen_cityrama.mdl"].class, "combustion")
end)

-- the decisions, on the model the mod uses for other mods' vehicles
-- (the table's own checks run with its builder, outside the mod)
local function row(t)
	local r = { carrier = "road", kind = "bus", file = "x.mdl", yearFrom = 1950, drive = "DIESEL", power_kW = 200,
		topSpeed_kmh = 100, capacity_passengers = 80, capacity_cargo = 0 }
	for k, v in pairs(t or {}) do r[k] = v end
	return r
end
local function city(t, vmax) return model.emissionAt(t, vmax, math.min(vmax, model.CITY.speed), model.CITY.power) end

T.test("decisions: electric << combustion < steam in the same year", function()
	for _, y in ipairs({ 1910, 1950 }) do
		local e = model.compute(row({ carrier = "rail", kind = "locomotive", drive = "ELECTRIC", yearFrom = y, capacity_passengers = 0 }))
		local c = model.compute(row({ carrier = "rail", kind = "locomotive", drive = "DIESEL", yearFrom = y, capacity_passengers = 0 }))
		local s = model.compute(row({ carrier = "rail", kind = "locomotive", drive = "STEAM", yearFrom = y, capacity_passengers = 0 }))
		T.truthy(city(e.pollution, 100) * 20 < city(c.pollution, 100), "electric << combustion " .. y)
		T.truthy(city(c.pollution, 100) < city(s.pollution, 100), "combustion < steam " .. y)
		T.truthy(city(e.noise, 100) < city(c.noise, 100), "electric quieter " .. y)
	end
end)

T.test("decisions: within a drive, newer is not worse per passenger", function()
	local cases = {
		{ carrier = "road", kind = "bus", drive = "DIESEL" },
		{ carrier = "road", kind = "truck", drive = "DIESEL", capacity_passengers = 0, capacity_cargo = 20 },
		{ carrier = "rail", kind = "multiple unit/railcar", drive = "DIESEL" },
		{ carrier = "rail", kind = "locomotive", drive = "ELECTRIC", capacity_passengers = 0 },
		{ carrier = "tram", kind = "tram", drive = "ELECTRIC" },
		{ carrier = "rail", kind = "locomotive", drive = "STEAM", capacity_passengers = 0 },
	}
	for _, c in ipairs(cases) do
		local prev
		for y = 1900, 2030, 5 do
			c.yearFrom = y
			local r = model.compute(row(c))
			if prev then
				for _, m in ipairs(model.METRICS) do
					T.truthy(city(r[m], 100) <= city(prev[m], 100) + 1e-9, c.kind .. " " .. c.drive .. " " .. m .. " " .. y)
				end
			end
			prev = r
		end
	end
end)

T.test("decisions: electric noise steps 1.0 / 0.85 / 0.6 / 0.5", function()
	local want = { [1900] = 1, [1965] = 1, [1969] = 1, [1970] = 0.85, [1989] = 0.85, [1990] = 0.6, [2009] = 0.6, [2010] = 0.5, [2030] = 0.5 }
	for y, v in pairs(want) do
		T.eq(model.yearFactor("electric", y, "noise", "tram"), v, "tram " .. y)
		T.eq(model.yearFactor("electric", y, "noise", "locomotive"), v, "loco " .. y)
	end
	T.eq(model.yearFactor("battery", 2019, "noise", "bus"), 0.5)
end)

------------------------------------------------------------------------
-- the model's own noise (D-20261129-09 addendum)
------------------------------------------------------------------------

-- a noiseRef like the table's, small enough to reason about
local REF = { tram = { [1900] = 10, [1920] = 30 }, bus = { [1950] = 20 }, truck = { [1950] = 40 } }

T.test("model noise: the table's medians by kind and decade (spec 3.3)", function()
	local r = tbl.noiseRef
	T.truthy(type(r) == "table" and type(r.tram) == "table" and type(r.bus) == "table")
	T.eq(r.tram[1900], 11.5); T.eq(r.tram[1920], 22.5); T.eq(r.tram[2030], 85)
	T.eq(r.bus[1950], 26.845); T.eq(r.bus[1990], 51.76); T.eq(r.bus[2020], nil, "fewer than three buses around 2020")
	T.eq(r.truck, nil, "trucks left out (spec 8.2)")
	for k in pairs(r) do T.truthy(model.MODEL_NOISE.kinds[k] ~= nil, "only the kinds that get it: " .. k) end
end)

T.test("model noise: the ratio above and below the median, clamped at 0.67 and 1.5", function()
	T.near(model.noiseRatio("tram", "electric", 36, 1920, REF), 1.2, 1e-12, "above")
	T.near(model.noiseRatio("tram", "electric", 24, 1920, REF), 0.8, 1e-12, "below")
	T.eq(model.noiseRatio("tram", "electric", 30, 1920, REF), 1, "at the median")
	T.eq(model.noiseRatio("tram", "electric", 5, 1920, REF), 0.67, "low clamp")
	T.eq(model.noiseRatio("tram", "electric", 100, 1920, REF), 1.5, "high clamp")
	-- just inside the clamps
	T.near(model.noiseRatio("tram", "electric", 30 * 0.68, 1920, REF), 0.68, 1e-12)
	T.near(model.noiseRatio("tram", "electric", 30 * 1.49, 1920, REF), 1.49, 1e-12)
	T.near(model.noiseRatio("bus", "combustion", 30, 1950, REF), 1.5, 1e-12)
	T.eq(model.noiseRatio("truck", "combustion", 30, 1950, REF), 1, "trucks always 1, even with medians (spec 8.2)")
	T.eq(model.noiseRatio("truck", "combustion", 5, 1950, REF), 1)
	T.eq(model.MODEL_NOISE.kinds.truck, nil)
end)

T.test("model noise: after the table's last decade the ratio is at most 1 (spec 8.3)", function()
	-- REF's tram table ends in 1920, its bus table in 1950
	T.eq(model.noiseRatio("tram", "electric", 90, 1925, REF), 1, "loud: held at 1")
	T.eq(model.noiseRatio("tram", "electric", 5, 1925, REF), 0.67, "quiet: the low clamp stays")
	T.near(model.noiseRatio("tram", "electric", 24, 1925, REF), 0.8, 1e-12, "below 1: as it is")
	T.eq(model.noiseRatio("tram", "electric", 90, 1920, REF), 1.5, "in the last decade itself: not held")
	T.eq(model.noiseRatio("bus", "combustion", 100, 1951, REF), 1)
	T.eq(select(2, model.noiseRefAt(REF, "tram", 1925)), true)
	T.truthy(not select(2, model.noiseRefAt(REF, "tram", 1920)))
	T.truthy(not select(2, model.noiseRefAt(REF, "tram", 1850)))
	-- the table's buses end in 2010: a loud diesel bus of 2015 is not louder than the median
	local function busAt(score, y) return model.compute(row({ yearFrom = y, noise_score_final = score }), nil, tbl.noiseRef) end
	T.eq(busAt(100, 2015).factors.modelNoise, 1)
	T.eq(busAt(10, 2015).factors.modelNoise, 0.67)
end)

T.test("model noise: the score back from vanilla's values for -1 (spec 8.1)", function()
	-- base: score 0-100 mapped onto the carrier's range, split into the three
	T.near(model.scoreFromValues("road", { idle = 0.7 * 60, speed = 0.15 * 60, power = 0.15 * 60 }), 50, 1e-9)
	T.near(model.scoreFromValues("tram", { idle = 30, speed = 10, power = 20 }), 50, 1e-9)
	T.near(model.scoreFromValues("rail", { idle = 120, speed = 0, power = 0 }), 50, 1e-9)
	T.near(model.scoreFromValues("air", { idle = 1250, speed = 0, power = 0 }), 50, 1e-9)
	T.near(model.scoreFromValues("road", { idle = "12", speed = 0, power = 0 }), 10, 1e-9)
	-- without the three numbers or a known carrier: none
	T.eq(model.scoreFromValues("road", { idle = 1, speed = 1 }), nil)
	T.eq(model.scoreFromValues("road", { idle = 1, speed = 1, power = "x" }), nil)
	T.eq(model.scoreFromValues("road", { idle = 0 / 0, speed = 1, power = 1 }), nil)
	T.eq(model.scoreFromValues("road", nil), nil)
	T.eq(model.scoreFromValues("space", { idle = 1, speed = 1, power = 1 }), nil)
	T.eq(model.scoreFromValues(nil, { idle = 1, speed = 1, power = 1 }), nil)
	-- the metadata: a score above 0 wins, else the values
	T.eq(apply.noiseScore({ emissions = { noise = { score = 30, idle = 120, speed = 0, power = 0 } } }, "road"), 30)
	T.near(apply.noiseScore({ emissions = { noise = { score = -1, idle = 60, speed = 0, power = 0 } } }, "road"), 50, 1e-9)
	T.near(apply.noiseScore({ emissions = { noise = { score = -1, idle = 60, speed = 0, power = 0 } } }, "tram"), 50, 1e-9)
	-- only -1 is read back (spec 8.1): none, 0 or odd scores give none
	for _, sc in ipairs({ false, 0, -2, "x" }) do
		T.eq(apply.noiseScore({ emissions = { noise = { score = sc or nil, idle = 60, speed = 0, power = 0 } } }, "road"), nil, tostring(sc))
	end
	T.eq(apply.noiseScore({ emissions = { noise = { score = -1 } } }, "road"), nil, "no values: none")
	T.eq(apply.noiseScore({ emissions = { noise = { score = -1, idle = 1, speed = 1, power = 1 } } }, nil), nil, "no carrier")
	-- vanillaData's values are base's split of its score 48.52 (road): the same back
	local md = vanillaData().metadata
	T.near(apply.noiseScore({ emissions = { noise = { score = -1, idle = md.emissions.noise.idle, speed = md.emissions.noise.speed,
		power = md.emissions.noise.power } } }, "road"), 48.52, 0.01, "its values are rounded")
end)

T.test("model noise: the median between decades, before the first and after the last", function()
	T.eq(model.noiseRefAt(REF, "tram", 1910), 20)
	T.eq(model.noiseRefAt(REF, "tram", 1905), 15)
	T.eq(model.noiseRefAt(REF, "tram", 1850), 10)
	T.eq(model.noiseRefAt(REF, "tram", 2040), 30)
	T.eq(model.noiseRefAt(REF, "bus", 1900), 20, "one decade only")
	T.eq(model.noiseRefAt(REF, "tram", nil), 10, "no year: the first")
	T.eq(model.noiseRefAt(REF, "locomotive", 1950), nil)
	T.eq(model.noiseRefAt(nil, "tram", 1950), nil)
	T.eq(model.noiseRefAt({}, "tram", 1950), nil)
	T.eq(model.noiseRefAt({ tram = {} }, "tram", 1950), nil)
	T.eq(model.noiseRefAt({ tram = "x" }, "tram", 1950), nil)
	-- the table's own: Gotha T1's year between 1920 and 1930 (spec 4: 24.5)
	T.near(model.noiseRefAt(tbl.noiseRef, "tram", 1928), 24.5, 1e-9)
end)

T.test("model noise: 1 without a score, without medians, and for the kinds and drives that do not get it", function()
	for _, s in ipairs({ false, 0, -1, -5, "", "x", 0 / 0 }) do
		T.eq(model.noiseRatio("tram", "electric", s or nil, 1920, REF), 1, "score " .. tostring(s))
	end
	T.eq(model.noiseRatio("tram", "electric", nil, 1920, REF), 1)
	T.eq(model.noiseRatio("tram", "electric", 50, 1920, nil), 1, "no noiseRef")
	T.eq(model.noiseRatio("tram", "electric", 50, 1920, {}), 1, "empty noiseRef")
	T.eq(model.noiseRatio("tram", "electric", 50, 1920, { tram = {} }), 1, "no decade")
	T.eq(model.noiseRatio("tram", "electric", 50, 1920, { tram = { [1920] = 0 } }), 1, "a median of 0")
	-- other drives of the kinds: steam, horse and combustion trams, battery
	-- and horse buses
	for _, c in ipairs({ { "tram", "steam" }, { "tram", "horse" }, { "tram", "combustion" }, { "bus", "battery" }, { "bus", "horse" },
			{ "truck", "battery" }, { "bus", "electric" } }) do
		T.eq(model.noiseRatio(c[1], c[2], 100, 1920, REF), 1, c[1] .. " " .. c[2])
	end
	-- other kinds, even with medians for them
	local all = { locomotive = { [1920] = 10 }, railcar = { [1920] = 10 }, ship = { [1920] = 10 }, tram_unpowered = { [1920] = 10 } }
	for _, c in ipairs({ { "locomotive", "electric" }, { "locomotive", "combustion" }, { "railcar", "electric" }, { "railcar", "combustion" },
			{ "rail_unpowered", "unpowered" }, { "tram_unpowered", "unpowered" }, { "ship", "ship_diesel" }, { "plane", "jet_late" },
			{ "helicopter", "gas_turbine" } }) do
		T.eq(model.noiseRatio(c[1], c[2], 100, 1920, all), 1, c[1] .. " " .. c[2])
	end
	-- compute: no noiseRef, or a row without a score, as before
	local plain = model.compute(row({ carrier = "tram", kind = "tram", drive = "ELECTRIC", yearFrom = 1920 }))
	local noScore = model.compute(row({ carrier = "tram", kind = "tram", drive = "ELECTRIC", yearFrom = 1920 }), nil, REF)
	local noRef = model.compute(row({ carrier = "tram", kind = "tram", drive = "ELECTRIC", yearFrom = 1920, noise_score_final = 60 }))
	for _, c in ipairs(model.COMPONENTS) do
		T.eq(noScore.noise[c], plain.noise[c]); T.eq(noRef.noise[c], plain.noise[c])
	end
	T.eq(plain.factors.modelNoise, 1)
end)

T.test("model noise: medians from samples (noiseRefOf), nil and empty input", function()
	local function s(kind, class, year, score) return { kind = kind, class = class, year = year, score = score } end
	local r = model.noiseRefOf({
		s("tram", "electric", 1900, 10), s("tram", "electric", 1910, 20), s("tram", "electric", 1915, 40),
		s("tram", "electric", 1916, 1000), -- 16 years from 1900: not in its window
		s("tram", "steam", 1900, 90), s("tram", "electric", 1900, 0), s("tram", "electric", 1900, -1), -- other drive, no score
		s("bus", "combustion", 1950, 10), s("bus", "combustion", 1950, 20), -- two only
	})
	T.eq(r.tram[1900], 20, "median of 10, 20, 40")
	T.eq(r.tram[1910], 30, "median of 10, 20, 40, 1000")
	T.eq(r.bus, nil, "fewer than three")
	T.eq(r.truck, nil)
	for _, input in ipairs({ {}, false, "x" }) do
		local e = model.noiseRefOf(input or nil)
		T.eq(next(e), nil, "nothing from " .. tostring(input))
	end
	T.eq(next(model.noiseRefOf(nil)), nil)
	T.eq(model.median({}), nil); T.eq(model.median({ 3, 1, 2 }), 2); T.eq(model.median({ 4, 1, 3, 2 }), 2.5)
end)

T.test("model noise: combustion engines' noise steps 0.9 / 0.8 / 0.7 on the linear factor, every region", function()
	local want = { [1900] = 1, [1969] = 1, [1970] = 0.9, [1989] = 0.9, [1990] = 0.8, [2009] = 0.8, [2010] = 0.7, [2030] = 0.7 }
	for _, k in ipairs({ "bus", "truck", "tram", "locomotive", "railcar" }) do
		for _, reg in ipairs(model.REGIONS) do
			for y, v in pairs(want) do
				T.near(model.yearFactor("combustion", y, "noise", k, reg) / model.linearYearFactor(y, "noise"), v, 1e-12, k .. " " .. reg .. " " .. y)
			end
		end
	end
	-- not for ships, aircraft, electric or steam, not for pollution
	T.eq(model.yearFactor("ship_diesel", 2015, "noise", "ship"), model.linearYearFactor(2015, "noise"))
	T.eq(model.yearFactor("jet_late", 2015, "noise", "plane"), model.linearYearFactor(2015, "noise"))
	T.eq(model.yearFactor("steam", 1975, "noise", "locomotive"), model.linearYearFactor(1975, "noise"))
	T.eq(model.yearFactor("electric", 2015, "noise", "tram"), 0.5)
	T.eq(model.yearFactor("combustion", 1975, "pollution", "bus"), model.linearYearFactor(1975, "pollution"))
end)

T.test("model noise: in the same era a tram vanilla calls louder is louder; drives and eras keep their order", function()
	local function tram(score, y)
		return model.compute(row({ carrier = "tram", kind = "tram", drive = "ELECTRIC", yearFrom = y or 1930, noise_score_final = score }), nil, tbl.noiseRef)
	end
	local quiet, loud = tram(15), tram(40)
	for _, c in ipairs(model.COMPONENTS) do T.truthy(loud.noise[c] > quiet.noise[c], c) end
	T.near(loud.noise.idle / quiet.noise.idle, 1.5 / 0.67, 1e-2, "both at the clamps around 1930 (median 25)")
	-- the table: the AEG motor car (1910, score 25) louder than the
	-- Nuremberg F (1920, score 12), as the purchase window says; standing,
	-- only the ratios differ (the e2e's 0.67 / 1.5)
	local aeg, nf = tbl.vehicles["vehicle/tram/halle/halle.mdl"], tbl.vehicles["vehicle/tram/moscow_f/moscow_f.mdl"]
	T.truthy(aeg.noise.idle > nf.noise.idle and aeg.noise.speed > nf.noise.speed)
	T.near(nf.noise.idle / aeg.noise.idle, 0.67 / 1.5, 0.005)
	-- a bus of the same score: quieter in 1990 than in 1960, also at the median
	local function bus(score, y)
		return model.compute(row({ yearFrom = y, noise_score_final = score }), nil, tbl.noiseRef)
	end
	T.truthy(city(bus(40, 1990).noise, 100) < city(bus(40, 1960).noise, 100), "same score")
	T.truthy(city(bus(model.noiseRefAt(tbl.noiseRef, "bus", 1990), 1990).noise, 100) < city(bus(model.noiseRefAt(tbl.noiseRef, "bus", 1960), 1960).noise, 100), "at the median")
	-- the loudest electric tram stays quieter than a median diesel bus of its year
	for _, y in ipairs({ 1910, 1950, 1990 }) do
		T.truthy(city(tram(100, y).noise, 100) < city(bus(model.noiseRefAt(tbl.noiseRef, "bus", y), y).noise, 100), "electric quieter " .. y)
	end
	-- the drive order holds at the clamps' ends: an electric tram at x1.5
	-- quieter than a diesel bus of the same year at x0.67
	for y = 1900, 2030, 5 do
		local t, b = tram(1000, y), bus(0.1, y)
		T.eq(t.factors.modelNoise, 1.5, "tram at the top " .. y)
		T.eq(b.factors.modelNoise, 0.67, "bus at the bottom " .. y)
		T.truthy(city(t.noise, 100) < city(b.noise, 100), "electric x1.5 quieter than diesel x0.67 " .. y .. ": " .. city(t.noise, 100) .. " vs " .. city(b.noise, 100))
	end
end)

T.test("model noise: combustion noise falls with the year (1960, 1975, 1995, 2015)", function()
	for _, base in ipairs({ { kind = "bus" }, { kind = "truck", capacity_passengers = 0, capacity_cargo = 20 },
			{ carrier = "rail", kind = "locomotive", capacity_passengers = 0 }, { carrier = "rail", kind = "multiple unit/railcar" } }) do
		local prev
		for _, y in ipairs({ 1960, 1975, 1995, 2015 }) do
			local r = row(base); r.yearFrom = y
			local n = city(model.compute(r).noise, 100)
			if prev then T.truthy(n < prev, base.kind .. " " .. y .. ": " .. n .. " vs " .. prev) end
			prev = n
		end
	end
end)

T.test("model noise: pollution does not change", function()
	for _, base in ipairs({ { carrier = "tram", kind = "tram", drive = "ELECTRIC" }, { kind = "bus" },
			{ kind = "truck", capacity_passengers = 0, capacity_cargo = 20 } }) do
		for _, y in ipairs({ 1910, 1975, 2015 }) do
			local a = row(base); a.yearFrom = y
			local b = row(base); b.yearFrom = y; b.noise_score_final = 99
			local ra, rb = model.compute(a, "japan"), model.compute(b, "japan", tbl.noiseRef)
			for _, c in ipairs(model.COMPONENTS) do T.eq(rb.pollution[c], ra.pollution[c], base.kind .. " " .. y .. " " .. c) end
		end
	end
end)

T.test("model noise: other mods' models by their own score and the table's medians", function()
	local name = "somemod::/vehicle/bus/loud/loud.mdl"
	local function bus(score, emissions)
		local d = vanillaData()
		d.metadata.emissions.noise.score = score
		if emissions ~= nil then d.metadata.emissions = emissions end
		return d
	end
	local base = model.compute(apply.rowFromMetadata(name, bus(nil).metadata))
	local ref = model.noiseRefAt(tbl.noiseRef, "bus", 1990)
	local function noiseOf(d) return run({}, name, d).metadata.emissions.noise end
	local loud, quiet, same = noiseOf(bus(ref * 1.3)), noiseOf(bus(ref * 0.8)), noiseOf(bus(ref))
	for _, c in ipairs(model.COMPONENTS) do
		T.near(loud[c], base.noise[c] * 1.3 * tbl.scale.noise, 5e-3, "loud " .. c)
		T.near(quiet[c], base.noise[c] * 0.8 * tbl.scale.noise, 5e-3, "quiet " .. c)
		T.near(same[c], base.noise[c] * tbl.scale.noise, 5e-3, "median " .. c)
	end
	-- the ratio came from the model's own score (above); the score written
	-- after it is the one of the values written (D-20261130-14)
	local loudNoise = run({}, name, bus(ref * 1.3)).metadata.emissions.noise
	T.near(loudNoise.score, (loudNoise.idle + loudNoise.speed + loudNoise.power) / 120 * 100, 1e-9)
	-- -1 ("estimate it"): the score back from the values base made
	-- (vanillaData's are its score 48.52's), spec 8.1; no score or an odd
	-- one: ratio 1
	local backRatio = model.noiseRatio("bus", "combustion", 48.52, 1990, tbl.noiseRef)
	T.truthy(backRatio < 1, "48.52 below the 1990 median")
	local nm = noiseOf(bus(-1))
	for _, c in ipairs(model.COMPONENTS) do T.near(nm[c], base.noise[c] * backRatio * tbl.scale.noise, 5e-3, "-1 " .. c) end
	for _, d in ipairs({ bus(nil), bus("loud"), bus({}) }) do
		local n = noiseOf(d)
		for _, c in ipairs(model.COMPONENTS) do T.near(n[c], base.noise[c] * tbl.scale.noise, 1e-9, c) end
	end
	-- -1 and no values to read back: ratio 1
	local none = bus(-1); none.metadata.emissions.noise = { score = -1 }
	local nn = noiseOf(none)
	for _, c in ipairs(model.COMPONENTS) do T.near(nn[c], base.noise[c] * tbl.scale.noise, 1e-9, "no values " .. c) end
	T.eq(apply.noiseScore(nil), nil); T.eq(apply.noiseScore({}), nil); T.eq(apply.noiseScore({ emissions = "x" }), nil)
	T.eq(apply.noiseScore({ emissions = { noise = 5 } }), nil); T.eq(apply.noiseScore({ emissions = { noise = { score = "12" } } }), 12)
	-- without an emissions table at all: computed, ratio 1
	local bare = vanillaData(); bare.metadata.emissions = nil
	local nb = run({}, name, bare).metadata.emissions.noise
	for _, c in ipairs(model.COMPONENTS) do T.near(nb[c], base.noise[c] * tbl.scale.noise, 1e-9, "bare " .. c) end
	-- the DLC's models take the same path (not in the table)
	local dlc = "urbangames_deluxe_upgrade_pack::/vehicle/bus/x/x.mdl"
	T.eq(apply.entryOf(dlc), nil)
	local nd = run({}, dlc, bus(ref * 1.3)).metadata.emissions.noise
	T.near(nd.idle, base.noise.idle * 1.3 * tbl.scale.noise, 5e-3)
	-- another mod's electric tram: louder than vanilla's median, louder here
	local function tramMd(score)
		return { metadata = { availability = { yearFrom = 1925 }, emissions = { noise = { score = score } },
			railVehicle = { engines = { { type = "ELECTRIC", power = 100 } }, topSpeed = 14 },
			transportVehicle = { carrier = "TRAM", compartments = { { loadConfigs = { { cargoEntries = { { type = "PASSENGERS", capacity = 40 } } } } } } } } }
	end
	local tname = "somemod::/vehicle/tram/t/t.mdl"
	local tref = model.noiseRefAt(tbl.noiseRef, "tram", 1925)
	local tl, tq = run({}, tname, tramMd(tref * 1.4)).metadata.emissions.noise, run({}, tname, tramMd(-1)).metadata.emissions.noise
	T.near(tl.idle / tq.idle, 1.4, 5e-3, "tram x1.4")
	-- a truck of another mod: no ratio, whatever its score
	local truckName = "somemod::/vehicle/truck/t/t.mdl"
	local function truckMd(score)
		local d = vanillaData({ transportVehicle = { carrier = "ROAD", capacities = { { type = "COAL", capacity = 20 } } } })
		d.metadata.emissions.noise.score = score
		return d
	end
	T.eq(run({}, truckName, truckMd(99)).metadata.emissions.noise.idle, run({}, truckName, truckMd(1)).metadata.emissions.noise.idle)
	-- "As they are": the model's own values, score or not
	T.eq(run({ vehicle_emissions__other_mods = 2 }, name, bus(ref * 1.3)).metadata.emissions.noise.speed, 8.73)
end)

T.test("decisions: road combustion steps by region, diesel trains later and smaller", function()
	local lin = model.linearYearFactor
	local function step(y, kind, reg) return model.yearFactor("combustion", y, "pollution", kind, reg) / lin(y, "pollution") end
	for _, k in ipairs({ "bus", "truck" }) do
		-- Europe (and the default): 1990 / 2000 / 2010
		for _, reg in ipairs({ "europe", false }) do
			local r = reg or nil
			T.near(step(1989, k, r), 1, 1e-9); T.near(step(1990, k, r), 0.6, 1e-9); T.near(step(2000, k, r), 0.2, 1e-9); T.near(step(2010, k, r), 0.1, 1e-9)
		end
		T.truthy(model.yearFactor("combustion", 2010, "pollution", k) <= 0.1 * model.yearFactor("combustion", 1989, "pollution", k))
		-- North America and Japan: ten years earlier, from the 1980 vehicles
		for _, reg in ipairs({ "north_america", "japan" }) do
			T.near(step(1979, k, reg), 1, 1e-9, reg); T.near(step(1980, k, reg), 0.6, 1e-9, reg)
			T.near(step(1990, k, reg), 0.2, 1e-9, reg); T.near(step(2000, k, reg), 0.1, 1e-9, reg)
			T.truthy(step(1985, k, reg) < step(1985, k, "europe"), reg .. " 1985 cleaner than Europe")
		end
	end
	-- diesel trains: 2000 0.8, 2010 0.6 in every region, never below the road's
	for _, k in ipairs({ "locomotive", "railcar" }) do
		for _, reg in ipairs({ "europe", "north_america", "japan" }) do
			T.near(step(1999, k, reg), 1, 1e-9); T.near(step(2000, k, reg), 0.8, 1e-9); T.near(step(2010, k, reg), 0.6, 1e-9)
			for y = 1970, 2030 do T.truthy(step(y, k, reg) >= step(y, "bus", reg), k .. " " .. reg .. " " .. y) end
		end
	end
end)

-- per passenger at the city point: a locomotive with six coaches / a bus
-- (the table's median seats: coach 72, bus 84)
local function trainPerBus(y, reg)
	local bus = model.compute(row({ yearFrom = y, capacity_passengers = 84 }), reg)
	local loco = model.compute(row({ carrier = "rail", kind = "locomotive", yearFrom = y, capacity_passengers = 0, topSpeed_kmh = 160, power_kW = 2200 }), reg)
	local coach = model.compute(row({ carrier = "rail", kind = "passenger car/wagon (unpowered)", drive = "", power_kW = 0, yearFrom = y, capacity_passengers = 72, topSpeed_kmh = 160 }), reg)
	local train = {}
	for _, c in ipairs(model.COMPONENTS) do train[c] = loco.pollution[c] + 6 * coach.pollution[c] end
	return (city(train, 160) / (6 * 72)) / (city(bus.pollution, 100) / 84)
end

T.test("decisions: a new bus beats a diesel train per passenger from the road's second step (Europe 2000, North America / Japan 1990)", function()
	for _, reg in ipairs({ "europe", "north_america", "japan" }) do
		local from = reg == "europe" and 2000 or 1990
		for y = from, 2030, 5 do T.truthy(trainPerBus(y, reg) > 1, reg .. " " .. y .. ": " .. trainPerBus(y, reg)) end
		-- railcars from 2000 everywhere
		local bus = model.compute(row({ yearFrom = 2000, capacity_passengers = 84 }), reg)
		local dmu = model.compute(row({ carrier = "rail", kind = "multiple unit/railcar", yearFrom = 2000, capacity_passengers = 100, topSpeed_kmh = 140, power_kW = 600 }), reg)
		T.truthy(city(bus.pollution, 100) / 84 < city(dmu.pollution, 140) / 100, reg .. " railcar")
	end
	-- before the second step the train is still the cleaner one
	T.truthy(trainPerBus(1995, "europe") < 1, "Europe 1990s")
	T.truthy(trainPerBus(1985, "japan") < 1, "Japan 1980s")
end)

T.test("decisions: old freight wagons as loud as a locomotive or a little louder", function()
	for y = 1900, 1995, 5 do
		local w = model.compute(row({ carrier = "rail", kind = "passenger car/wagon (unpowered)", drive = "", power_kW = 0, yearFrom = y,
			capacity_passengers = 0, capacity_cargo = 40, topSpeed_kmh = 100 }))
		local l = model.compute(row({ carrier = "rail", kind = "locomotive", drive = "ELECTRIC", yearFrom = y, capacity_passengers = 0,
			power_kW = model.LOCO_POWER.ref, topSpeed_kmh = 140 }))
		local wn, ln = model.emissionAt(w.noise, 100, 80, 0), model.emissionAt(l.noise, 140, 80, 0.3)
		-- the same before 1970, up to about +2 dB once electric noise steps down
		T.truthy(wn >= ln and wn <= ln * 1.7, y .. ": " .. wn .. " vs " .. ln)
	end
	local new = model.compute(row({ carrier = "rail", kind = "passenger car/wagon (unpowered)", drive = "", power_kW = 0, yearFrom = 2005,
		capacity_passengers = 0, capacity_cargo = 40, topSpeed_kmh = 100 }))
	T.eq(#new.exceptions, 0, "from 2000 no cast-iron brakes")
end)

-- PCC cars (D-20261130-10): electric trams with "pcc" as a word in a name
-- or the file, and the Tatra T4 bodies by name, x0.75 noise
local function tramRow(t)
	local r = row({ carrier = "tram", kind = "tram", drive = "ELECTRIC", file = "vehicle/tram/x/x.mdl", yearFrom = 1950,
		power_kW = 120, topSpeed_kmh = 50, capacity_passengers = 80 })
	for k, v in pairs(t or {}) do r[k] = v end
	return r
end
local function hasEx(r, id)
	for _, e in ipairs(r.exceptions) do if e == id then return true end end
	return false
end

T.test("decisions: PCC trams by a word in the name or file, the Tatra T4 by name", function()
	local yes = {
		{ name_en = "Pittsburgh PCC 1643", file = "vehicle/tram/pcc_1643_pittsburgh.zip:pcc_1643_pittsburgh/pcc_1643_pittsburgh.mdl" },
		{ name_en = "Pittsburgh PCC 1643" }, { name_en = "pcc" }, { name_en = "PCC-Wagen (Bruxelles)" }, { name = "Toronto PCC A-7" },
		{ file = "6435457/content/vehicle/tram/pcc_a_7_v2/pcc_a_7_v2.mdl" }, { file = "somemod::/vehicle/tram/pcc/pcc.mdl" },
		{ file = "somemod::/vehicle/tram/x/Boston_PCC.mdl" },
	}
	for _, n in ipairs({ "tatra_t4", "tatra_t4_bulk", "tatra_t4_stake", "tatra_t4_tank", "tatra_t4_box" }) do
		yes[#yes + 1] = { name_en = "Tatra", file = "vehicle/tram/tatra_t4.zip:tatra_t4/" .. n .. ".mdl", yearFrom = 1968 }
		yes[#yes + 1] = { file = "othermod::/vehicle/tram/t4/" .. n .. ".mdl", yearFrom = 1968 }
	end
	for _, t in ipairs(yes) do
		T.truthy(hasEx(model.compute(tramRow(t)), "pcc"), tostring(t.name_en or t.name) .. " " .. tostring(t.file))
	end
	local no = {
		{ name_en = "KTM 1", file = "6435457/content/vehicle/tram/ktm_1_v2/ktm_1_v2.mdl" },
		{ name_en = "DUEWAG Motor Car", file = "vehicle/tram/duewag_grossraum.zip:duewag_grossraum/duewag_tw.mdl" },
		{ name_en = "LM 68", file = "6435457/content/vehicle/tram/lm_68_v2/lm_68_v2.mdl" },
		{ name_en = "Zurich Be 4/6 Mirage", file = "vehicle/tram/be4_6mirage.zip:be4_6mirage/be4_6mirage.mdl" },
		-- only part of a word
		{ name_en = "Pccx 2" }, { name_en = "XPCC" }, { name_en = "PCC2" }, { name_en = "2pcc" }, { file = "vehicle/tram/x/pccar.mdl" },
		{ file = "vehicle/tram/pcc/x.mdl" }, -- the folder is not the file's name
		{ file = "vehicle/tram/tatra_t3/tatra_t3.mdl" }, { file = "vehicle/tram/x/tatra_t4x.mdl" }, { name_en = "tatra_t4" },
		-- names that are not strings
		{ name_en = 5, name = {} },
	}
	for _, t in ipairs(no) do
		T.truthy(not hasEx(model.compute(tramRow(t)), "pcc"), tostring(t.name_en) .. " " .. tostring(t.file))
	end
	-- not an electric tram
	local others = {
		tramRow({ name_en = "PCC steam", drive = "STEAM", yearFrom = 1900 }),
		tramRow({ name_en = "PCC trailer", file = "vehicle/tram/tatra_t4/tatra_t4.mdl", kind = "passenger car/wagon (unpowered)", drive = "", power_kW = 0 }),
		row({ name_en = "PCC Bus", file = "vehicle/bus/pcc/pcc.mdl" }),
		row({ name_en = "PCC electric bus", drive = "ELECTRIC", yearFrom = 2015 }),
		row({ carrier = "rail", kind = "multiple unit/railcar", drive = "ELECTRIC", name_en = "PCC railcar", file = "vehicle/train/tatra_t4/tatra_t4.mdl" }),
	}
	for i, r in ipairs(others) do T.truthy(not hasEx(model.compute(r), "pcc"), "other " .. i) end
	T.eq(model.isPcc({}), false)
end)

T.test("decisions: a PCC tram's noise is x0.75 on top of year, speed and model noise; pollution as is", function()
	for _, y in ipairs({ 1925, 1945, 1954, 1968, 1975, 1995 }) do
		for _, reg in ipairs({ "europe", "north_america", "japan" }) do
			for _, score in ipairs({ false, 10, 30, 90 }) do
				local base = { yearFrom = y, topSpeed_kmh = 45 + y % 20, noise_score_final = score or nil }
				local plain = model.compute(tramRow(base), reg, tbl.noiseRef)
				local p = tramRow(base); p.name_en = "Pittsburgh PCC 1643"
				local pcc = model.compute(p, reg, tbl.noiseRef)
				local tag = y .. " " .. reg .. " " .. tostring(score)
				T.eq(#plain.exceptions, 0, tag)
				for _, c in ipairs(model.COMPONENTS) do
					T.near(pcc.noise[c], plain.noise[c] * 0.75, 1e-3, tag .. " noise " .. c)
					T.eq(pcc.pollution[c], plain.pollution[c], tag .. " pollution " .. c)
				end
				T.eq(pcc.factors.modelNoise, plain.factors.modelNoise, tag)
			end
		end
	end
end)

T.test("decisions: the table's PCC trams, x0.75 of what the formula gives without the exception", function()
	-- 35 km/h, 30 % power: D-20261130-10's estimates
	local function at35(key)
		local e = tbl.vehicles[key]
		local vmax = ({ ["vehicle/tram/pcc_1643_pittsburgh/pcc_1643_pittsburgh.mdl"] = 45,
			["ug_legacy_trams::vehicle/tram/pcc_a_7_v2/pcc_a_7_v2.mdl"] = 50 })[key] or 55
		return model.emissionAt(e.noise, vmax, 35, 0.3) * tbl.scale.noise
	end
	T.near(at35("vehicle/tram/pcc_1643_pittsburgh/pcc_1643_pittsburgh.mdl"), 11.0, 0.05, "Pittsburgh")
	T.near(at35("ug_legacy_trams::vehicle/tram/pcc_a_7_v2/pcc_a_7_v2.mdl"), 10.7, 0.05, "Toronto")
	for _, n in ipairs({ "tatra_t4", "tatra_t4_bulk", "tatra_t4_stake", "tatra_t4_tank", "tatra_t4_box" }) do
		T.near(at35("vehicle/tram/tatra_t4/" .. n .. ".mdl"), 12.15, 0.05, n)
	end
end)

T.test("other mods: a PCC tram or a Tatra T4 by its file or the model's name, through the loadModel modifier", function()
	local function tramMd(name)
		return { metadata = { availability = { yearFrom = 1950 }, description = name ~= nil and { name = name } or nil,
			emissions = { noise = { score = 30 } },
			railVehicle = { engines = { { type = "ELECTRIC", power = 120 } }, topSpeed = 14 },
			transportVehicle = { carrier = "TRAM", compartments = { { loadConfigs = { { cargoEntries = { { type = "PASSENGERS", capacity = 60 } } } } } } } } }
	end
	local function noiseOf(file, name) return run({}, file, tramMd(name)).metadata.emissions.noise end
	local plain = noiseOf("somemod::/vehicle/tram/t/t.mdl", "Some Tram")
	for _, case in ipairs({
		{ "somemod::/vehicle/tram/pcc_boston/pcc_boston.mdl", "Boston" },
		{ "somemod::/vehicle/tram/t/t.mdl", "Boston PCC" },
		{ "somemod::/vehicle/tram/t/t.mdl", "ボストン PCC カー" },
		{ "somemod::/vehicle/tram/tatra/tatra_t4_box.mdl", nil },
	}) do
		local n = noiseOf(case[1], case[2])
		for _, c in ipairs(model.COMPONENTS) do T.near(n[c], plain[c] * 0.75, 5e-3, case[1] .. " " .. tostring(case[2]) .. " " .. c) end
	end
	-- the name read from the model, and odd descriptions do not raise
	T.eq(apply.rowFromMetadata("t.mdl", tramMd("Boston PCC").metadata).name, "Boston PCC")
	for _, d in ipairs({ "x", 5, { name = 5 }, { name = { "PCC" } } }) do
		local md = tramMd(nil).metadata; md.description = d
		T.eq(apply.rowFromMetadata("t.mdl", md).name, nil)
		local n = run({}, "somemod::/vehicle/tram/t/t.mdl", { metadata = md }).metadata.emissions.noise
		T.near(n.idle, plain.idle, 1e-9)
	end
	-- the table's own models keep the table's values (no double x0.75)
	local key = "vehicle/tram/pcc_1643_pittsburgh/pcc_1643_pittsburgh.mdl"
	local t = run({}, "::/" .. key, tramMd("Pittsburgh PCC 1643")).metadata.emissions.noise
	T.near(t.idle, tbl.vehicles[key].noise.idle * tbl.scale.noise, 1e-6)
end)

T.test("decisions: locomotive power term follows the rated power, idle does not", function()
	local function loco(p) return model.compute(row({ carrier = "rail", kind = "locomotive", drive = "ELECTRIC", yearFrom = 1980, capacity_passengers = 0, power_kW = p })) end
	local a, b = loco(1000), loco(2000)
	T.near(b.noise.power / a.noise.power, 2, 0.01)
	T.eq(b.noise.idle, a.noise.idle)
	local bus1, bus2 = model.compute(row({ power_kW = 100 })), model.compute(row({ power_kW = 400 }))
	T.eq(bus1.noise.power, bus2.noise.power, "buses get none")
end)

------------------------------------------------------------------------
-- reading other mods' models
------------------------------------------------------------------------

T.test("metadata: a bus, a truck, a locomotive, a railcar, a wagon, a tram, a ship, planes", function()
	local r = apply.rowFromMetadata("x/vehicle/bus/m/m.mdl", vanillaData().metadata)
	T.eq(r.carrier, "road"); T.eq(r.kind, "bus"); T.eq(r.drive, "DIESEL"); T.eq(r.power_kW, 190); T.near(r.topSpeed_kmh, 90, 1e-9)
	T.eq(r.capacity_passengers, 68); T.eq(r.yearFrom, 1990)
	local truck = vanillaData({ transportVehicle = { carrier = "ROAD", capacities = { { type = "COAL", capacity = 20 } } } })
	r = apply.rowFromMetadata("t.mdl", truck.metadata)
	T.eq(r.kind, "truck"); T.eq(r.capacity_cargo, 20)
	local function rail(engines, cap, carrier)
		return { availability = { yearFrom = 1960 }, railVehicle = { engines = engines, topSpeed = 30 },
			transportVehicle = { carrier = carrier or "RAIL", compartments = cap and { { loadConfigs = { { cargoEntries = { cap } } } } } or {} } }
	end
	T.eq(apply.rowFromMetadata("l.mdl", rail({ { type = "ELECTRIC", power = 3000 } })).kind, "locomotive")
	T.eq(apply.rowFromMetadata("m.mdl", rail({ { type = "DIESEL", power = 400 } }, { type = "PASSENGERS", capacity = 90 })).kind, "multiple unit/railcar")
	local wagon = apply.rowFromMetadata("w.mdl", rail({}, { capacity = 40, cargoTypeSet = { cargoClassesIncluded = { "UNIVERSAL" } } }))
	T.eq(wagon.kind, "passenger car/wagon (unpowered)"); T.eq(wagon.capacity_cargo, 40); T.eq(wagon.drive, "")
	T.eq(apply.rowFromMetadata("tr.mdl", rail({ { type = "ELECTRIC", power = 100 } }, { type = "PASSENGERS", capacity = 40 }, "TRAM")).kind, "tram")
	local ship = apply.rowFromMetadata("s.mdl", { availability = { yearFrom = 1994 }, waterVehicle = { availPower = 800000, topSpeed = 11.1111 },
		transportVehicle = { carrier = "WATER", compartments = {} } })
	T.eq(ship.kind, "ship"); T.eq(ship.power_kW, 800)
	local plane = apply.rowFromMetadata("p.mdl", { availability = { yearFrom = 1982 }, airVehicle = { maxThrust = 200000, topSpeed = 236.111 },
		transportVehicle = { carrier = "AIR", transportModes = { "AIRCRAFT" } } })
	T.eq(plane.kind, "plane"); T.eq(plane.thrust_kN, 200)
	local heli = apply.rowFromMetadata("h.mdl", { availability = { yearFrom = 1982 }, airVehicle = { maxThrust = 30000, topSpeed = 60 },
		transportVehicle = { carrier = "AIR", transportModes = { "HELICOPTER" } } })
	T.eq(heli.kind_note, "helicopter")
	T.eq(model.kindOf(heli), "helicopter")
	-- other mods' aircraft get a drive by year, as ships
	local old = apply.rowFromMetadata("p.mdl", { availability = { yearFrom = 1935 }, airVehicle = { maxThrust = 30000, topSpeed = 80 },
		transportVehicle = { carrier = "AIR", transportModes = { "AIRCRAFT" } } })
	T.eq(model.compute(old).class, "prop_piston")
	T.eq(model.compute(plane).class, "jet_late")
end)

T.test("metadata: what is left alone, and odd data does not raise", function()
	local function why(md) return select(2, apply.rowFromMetadata("x.mdl", md)) end
	T.eq(why(nil), "no metadata")
	T.eq(why({}), "not a transport vehicle")
	T.eq(why({ transportVehicle = { carrier = "SPACE" } }), "carrier SPACE")
	T.eq(why({ transportVehicle = { carrier = "ROAD" } }), "no yearFrom")
	T.eq(why({ availability = { yearFrom = 0 }, transportVehicle = { carrier = "ROAD" } }), "no yearFrom")
	T.eq(why({ availability = { yearFrom = 1990 }, transportVehicle = { carrier = "ROAD" } }), "no land vehicle part")
	T.eq(why({ availability = { yearFrom = 2018 }, landVehicle = { engines = { { type = "DIESEL", power = 2800 }, { type = "ELECTRIC", power = 7000 } } },
		transportVehicle = { carrier = "RAIL" } }), "engines of more than one type")
	-- a cycle inside the compartments (a mod could build one)
	local loop = { capacity = 10, type = "PASSENGERS" }
	loop.self = loop
	local md = { availability = { yearFrom = 1990 }, landVehicle = { engines = {}, topSpeed = 10 }, transportVehicle = { carrier = "ROAD", compartments = { loop } } }
	local r = apply.rowFromMetadata("c.mdl", md)
	T.eq(r.capacity_passengers, 10)
	-- an engine list handed as userdata cannot be read: left alone, not
	-- taken for an unpowered wagon
	md = { availability = { yearFrom = 1990 }, landVehicle = { engines = T.mock.userdata({ { type = "DIESEL", power = 100 } }) }, transportVehicle = { carrier = "RAIL" } }
	T.eq(why(md), "engines unreadable")
	-- the older single engine form (before base's conversion)
	md = { availability = { yearFrom = 1960 }, railVehicle = { engine = { type = "DIESEL", power = 1200 }, topSpeed = 30 }, transportVehicle = { carrier = "RAIL" } }
	local single = apply.rowFromMetadata("s.mdl", md)
	T.eq(single.kind, "locomotive"); T.eq(single.power_kW, 1200)
	-- strings and junk in numeric fields
	md = { availability = { yearFrom = "1990" }, landVehicle = { engines = { { type = "DIESEL", power = "abc" }, "x" }, topSpeed = "fast" },
		transportVehicle = { carrier = "ROAD", capacities = { { capacity = "n" } } } }
	T.truthy(pcall(apply.rowFromMetadata, "j.mdl", md))
end)

-- a rail model after base's conversion: engines, and the load entries of
-- one compartment (each a load config's cargo entry)
local function railMd(year, engines, entries, carrier)
	local lcs = {}
	for i, e in ipairs(entries or {}) do lcs[i] = { cargoEntry = e } end
	return { availability = { yearFrom = year }, railVehicle = { engines = engines or {}, topSpeed = 33.3 },
		transportVehicle = { carrier = carrier or "RAIL", compartments = { { loadConfigs = lcs } } } }
end

T.test("metadata: an entry naming no cargo (vanilla's locomotive capacity 4) is not a load", function()
	-- vanilla's shape (base model_metadata_util: empty included lists), a set
	-- without lists, and an entry without a set or type
	local empties = {
		{ capacity = 4, cargoTypeSet = { cargoClassesIncluded = {}, cargoClassesExcluded = {}, cargoTypesIncluded = {}, cargoTypesExcluded = {} } },
		{ capacity = 4, cargoTypeSet = {} },
		{ capacity = 4 },
		{ capacity = 4, cargoTypeSet = { cargoClassesExcluded = { "PASSENGERS" } } },
	}
	for i, e in ipairs(empties) do
		local r = apply.rowFromMetadata("l.mdl", railMd(2000, { { type = "ELECTRIC", power = 8000 } }, { e }))
		T.eq(r.kind, "locomotive", "entry " .. i)
		T.eq(r.capacity_cargo, 0, "entry " .. i)
		T.eq(r.capacity_passengers, 0, "entry " .. i)
		T.eq(model.kindOf(r), "locomotive", "entry " .. i)
	end
	-- the locomotive power factor and the locomotive kind scale apply again
	-- (as a railcar it got neither: lower than the rule)
	local loco = model.compute(apply.rowFromMetadata("l.mdl", railMd(2000, { { type = "ELECTRIC", power = 8000 } }, empties)))
	T.eq(loco.kind, "locomotive")
	T.near(loco.factors.locoPower, 4, 1e-9)
	-- a real load next to the empty one still counts (a freight railcar)
	local mu = apply.rowFromMetadata("m.mdl", railMd(2000, { { type = "DIESEL", power = 400 } },
		{ empties[1], { capacity = 30, cargoTypeSet = { cargoClassesIncluded = { "GOODS" } } } }))
	T.eq(mu.kind, "multiple unit/railcar"); T.eq(mu.capacity_cargo, 30)
	-- the older capacities form with a type still counts
	local omd = railMd(1960, { { type = "DIESEL", power = 400 } })
	omd.transportVehicle.capacities = { { type = "COAL", capacity = 12 } }
	T.eq(apply.rowFromMetadata("o.mdl", omd).capacity_cargo, 12)
	-- an unpowered wagon whose only entry names nothing: no cargo, so no
	-- freight wagon noise and no dust
	local w = apply.rowFromMetadata("w.mdl", railMd(1960, {}, { empties[1] }))
	T.eq(w.capacity_cargo, 0)
	T.eq(#model.compute(w).exceptions, 0)
end)

T.test("metadata: passengers written as the cargo type path are passengers", function()
	local PATH = "::/cargos/passengers/passengers.cargo"
	-- a commuter trailer car of 1985 (unpowered): no cast-iron freight wagon noise
	local coach = apply.rowFromMetadata("c.mdl", railMd(1985, {}, { { capacity = 80, cargoTypeSet = { cargoTypesIncluded = { PATH } } } }))
	T.eq(coach.capacity_passengers, 80); T.eq(coach.capacity_cargo, 0)
	local cr = model.compute(coach)
	T.eq(#cr.exceptions, 0, table.concat(cr.exceptions, ","))
	-- the same car with a real freight load keeps the exception (the rule is untouched)
	local wagon = apply.rowFromMetadata("w.mdl", railMd(1985, {}, { { capacity = 40, cargoTypeSet = { cargoTypesIncluded = { "::/cargos/coal/coal.cargo" } } } }))
	T.eq(model.compute(wagon).exceptions[1], "freight_wagon_cast_iron")
	T.truthy(model.compute(wagon).noise.speed > cr.noise.speed * 4, "the exception is what the coach lost")
	-- a powered car: a multiple unit, not a locomotive, with passengers
	local mu = apply.rowFromMetadata("m.mdl", railMd(1985, { { type = "ELECTRIC", power = 600 } }, { { capacity = 90, cargoTypeSet = { cargoTypesIncluded = { PATH } } } }))
	T.eq(mu.kind, "multiple unit/railcar"); T.eq(mu.capacity_passengers, 90)
	-- a bus (Fiat 306 Cameri: read as cargo it was a truck)
	local bus = vanillaData()
	bus.metadata.transportVehicle.compartments = { { loadConfigs = { { cargoEntry = { capacity = 52, cargoTypeSet = { cargoTypesIncluded = { PATH } } } } } } }
	local br = apply.rowFromMetadata("ra_fiat_306_cameri::/vehicle/bus/fiat306/fiat_306_cameri3.mdl", bus.metadata)
	T.eq(br.kind, "bus"); T.eq(br.capacity_passengers, 52)
	-- the type spelled other ways, and the older entry form
	for _, t in ipairs({ "PASSENGERS", "passengers.cargo", "/cargos/passengers/passengers.cargo" }) do
		local r = apply.rowFromMetadata("c.mdl", railMd(1985, {}, { { capacity = 50, cargoTypeSet = { cargoTypesIncluded = { t } } } }))
		T.eq(r.capacity_passengers, 50, t)
	end
	local omd = railMd(1985, {})
	omd.transportVehicle.capacities = { { type = PATH, capacity = 60 } }
	T.eq(apply.rowFromMetadata("o.mdl", omd).capacity_passengers, 60)
	-- not passengers: a cargo whose name only contains the word
	local mail = apply.rowFromMetadata("x.mdl", railMd(1985, {}, { { capacity = 20, cargoTypeSet = { cargoTypesIncluded = { "::/cargos/mail/passengers_mail.cargo" } } } }))
	T.eq(mail.capacity_passengers, 0); T.eq(mail.capacity_cargo, 20)
end)

------------------------------------------------------------------------
-- the modifier
------------------------------------------------------------------------

T.test("modifier: a table vehicle gets raw x scale x setting, the score of those, unmaintained kept", function()
	local d = run({}, D40, vanillaData())
	local e = tbl.vehicles["vehicle/bus/d40/d40.mdl"]
	local em = d.metadata.emissions
	for _, m in ipairs(model.METRICS) do
		for _, c in ipairs(model.COMPONENTS) do T.near(em[m][c], e[m][c] * tbl.scale[m], 1e-9, m .. "." .. c) end
	end
	T.near(em.pollution.score, (em.pollution.idle + em.pollution.speed + em.pollution.power) / 40 * 100, 1e-9)
	T.eq(em.noise.unmaintained, 61.8)
	local half = run({ vehicle_emissions__scale = 1 }, D40, vanillaData())
	T.near(half.metadata.emissions.noise.speed, e.noise.speed * tbl.scale.noise * 0.5, 1e-9)
	local more = run({ vehicle_emissions__scale = 4 }, D40, vanillaData())
	T.near(more.metadata.emissions.pollution.idle, e.pollution.idle * tbl.scale.pollution * 1.5, 1e-9)
end)

T.test("modifier: the game's names of a model match the table", function()
	-- base ships models in zips (vehicle/bus/d40.zip:d40/d40.mdl on disk)
	for _, name in ipairs({ "::/vehicle/bus/d40/d40.mdl", "vehicle/bus/d40.zip:d40/d40.mdl", "6413687/content/vehicle/bus/d40/d40.mdl" }) do
		T.truthy(apply.entryOf(name), name)
	end
	T.eq(apply.entryOf("::/vehicle/bus/d40/d40.mdl.bak"), nil)
	T.eq(apply.entryOf(nil), nil)
	T.eq(apply.entryOf(42), nil)
end)

T.test("modifier: an official mod's model by its mod id and path, not by the path alone", function()
	local official = "ug_tgv_pse::/vehicle/train/tgv/tgv_front.mdl"
	local e = apply.entryOf(official)
	T.truthy(e, official)
	T.eq(tbl.vehicles["vehicle/train/tgv/tgv_front.mdl"], nil, "no path-only key for an official row")
	-- another mod on the same path, or base's prefix: not the official values
	T.eq(apply.entryOf("somebody::/vehicle/train/tgv/tgv_front.mdl"), nil)
	T.eq(apply.entryOf("::/vehicle/train/tgv/tgv_front.mdl"), nil)
	local md = railMd(1981, { { type = "ELECTRIC", power = 6400 } })
	T.eq(apply.valuesFor(official, md, true).source, "table")
	T.eq(apply.valuesFor("somebody::/vehicle/train/tgv/tgv_front.mdl", md, true).source, "computed")
	T.eq(apply.valuesFor("somebody::/vehicle/train/tgv/tgv_front.mdl", md, false), nil, "and left alone under \"as they are\"")
	-- base's models by path, as before
	T.truthy(apply.entryOf("::/vehicle/bus/d40/d40.mdl"))
	-- every official row is reachable by the game's name of it
	local n = 0
	for key in pairs(tbl.vehicles) do
		local id, path = key:match("^([^:]+)::(.*)$")
		if id then
			n = n + 1
			T.eq(apply.entryOf(id .. "::/" .. path), tbl.vehicles[key], key)
		end
	end
	-- the official mods' 90, and AoM's own small ferry and planing launch
	-- under their prefix
	T.eq(n, 92)
end)

T.test("modifier: the excluded models are left as vanilla made them, only under their own mod id", function()
	local fake = "mcs_basisset::/vehicle/train/fakelok/mcs_fake.mdl"
	local function data() return { metadata = railMd(1900, { { type = "STEAM", power = 500 } }) } end
	local d = data()
	d.metadata.emissions = { pollution = { idle = 5.2, speed = 1.2, power = 1.6 }, noise = { idle = 26.52, speed = 6.12, power = 8.16 } }
	local v, why = apply.patch(fake, d, 1, true, nil, 1)
	T.eq(v, nil)
	T.eq(why, "excluded: invisible helper locomotive")
	T.eq(d.metadata.emissions.pollution.idle, 5.2)
	local out = run({}, fake, data())
	T.eq(out.metadata.emissions, nil, "the modifier writes nothing")
	-- the same path in another mod is computed
	T.eq(apply.valuesFor("other::/vehicle/train/fakelok/mcs_fake.mdl", data().metadata, true).source, "computed")
	-- every exclusion key has a reason and the shape of a mod's key
	for key, r in pairs(apply.EXCLUDE) do
		T.truthy(key:find("^[^:]+::vehicle/.+%.mdl$"), key)
		T.truthy(type(r) == "string" and r ~= "", key)
	end
end)

-- The Deluxe Upgrade Pack DLC (D-20261125-09): AoM runs the same with it or
-- without it. Its models as the game names them (dlc_check_README.md, run 2)
-- and as their .mdl files state them (vehicle.zip).
local DLC = "urbangames_deluxe_upgrade_pack"
local HANDCAR = DLC .. "::/vehicle/train/handcar/handcar.mdl"
local CONCORDE = DLC .. "::/vehicle/plane/concorde/concorde.mdl"
local function handcarData()
	local md = railMd(1860, { { type = "HORSE", power = 1, tractiveEffort = 1 } },
		{ { capacity = 10, cargoTypeSet = { cargoClassesIncluded = { "PASSENGERS" } } } })
	md.availability.yearTo = 1940
	md.railVehicle.topSpeed = 11.111
	md.transportVehicle.transportModes = { "TRAIN", "ELECTRIC_TRAIN" }
	-- base's conversion of its scores 1 / 1
	md.emissions = { pollution = { score = 1, idle = 0.325, speed = 0.07, power = 0.07 }, noise = { score = 1, idle = 0.84, speed = 0.18, power = 0.18 } }
	return { metadata = md }
end
-- the config dict of a game's load (a map's name list and climate): without
-- one the modifier warns that it cannot tell the region
local GAME_LOAD = { configDict = { nameList = "::/names/europe/europe.names", climate = "temperate" } }
local function concordeMd()
	return { availability = { yearFrom = 1980, yearTo = 2003 }, airVehicle = { maxThrust = 236000, topSpeed = 605.278 },
		transportVehicle = { carrier = "AIR", transportModes = { "AIRCRAFT" } } }
end

T.test("DLC: the handcar keeps vanilla's values, no horse dung for a hand-pumped car", function()
	local d = handcarData()
	local v, why = apply.patch(HANDCAR, d, 1, true, nil, 1)
	T.eq(v, nil)
	T.truthy(why:find("^excluded: "), why)
	T.eq(d.metadata.emissions.pollution.idle, 0.325, "vanilla's idle kept")
	-- through the modifier, as the game runs it: untouched, said once as a skip
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier, GAME_LOAD)
	local out = w.applyModifiers("loadModel", HANDCAR, handcarData())
	T.eq(out.metadata.emissions.pollution.idle, 0.325)
	T.eq(out.metadata.emissions.noise.idle, 0.84)
	T.eq(w.logsWith("excluded: "), 1)
	T.eq(w.logsWith("WARNING"), 0)
	-- a horse-drawn car of another mod (a real horse) still gets the horse class
	local horse = apply.valuesFor("other::/vehicle/train/handcar/handcar.mdl", handcarData().metadata, true)
	T.eq(horse.class, "horse")
	T.truthy(horse.pollution.idle > 0)
end)

T.test("DLC: the Concorde is an early jet, louder than as a high-bypass jet", function()
	local row = apply.rowFromMetadata(CONCORDE, concordeMd())
	local r = model.compute(row)
	T.eq(r.class, "jet_early")
	-- the same aircraft as the year rule made it before (jet_late) is quieter
	local late = model.compute(apply.rowFromMetadata(DLC .. "::/vehicle/plane/somejet/somejet.mdl", concordeMd()))
	T.eq(late.class, "jet_late")
	for _, c in ipairs(model.COMPONENTS) do
		T.truthy(r.noise[c] > late.noise[c], c .. ": " .. r.noise[c] .. " vs " .. late.noise[c])
	end
	-- louder than the vanilla early jets of the 1960s it followed
	for _, p in ipairs({ "de_havilland_comet_4b", "convair_cv_990" }) do
		local e = tbl.vehicles["vehicle/plane/" .. p .. "/" .. p .. ".mdl"]
		T.truthy(r.noise.power > e.noise.power, p)
	end
	local v = apply.valuesFor(CONCORDE, concordeMd(), true)
	T.eq(v.class, "jet_early"); T.eq(v.source, "computed")
end)

T.test("DLC: without it nothing changes, and nothing warns", function()
	-- no vehicle of the table (vanilla and the official mods) bears the
	-- name added for the DLC, so none of them changes class
	for key in pairs(tbl.vehicles) do
		T.truthy(model.baseName(key) ~= "concorde", key)
	end
	-- other aircraft and horse cars keep their classes
	T.eq(model.compute(row({ carrier = "air", kind = "plane", file = "x/vehicle/plane/a/a.mdl", yearFrom = 1980, thrust_kN = 236 })).class, "jet_late")
	T.eq(model.compute(row({ carrier = "air", kind = "plane", file = "::/vehicle/plane/de_havilland_comet_4b/de_havilland_comet_4b.mdl", yearFrom = 1960 })).class, "jet_early")
	T.eq(model.compute(row({ carrier = "air", kind = "plane", file = "x/vehicle/plane/a/a.mdl", yearFrom = 1955 })).class, "jet_early")
	T.eq(model.compute(row({ carrier = "air", kind = "plane", file = "x/vehicle/plane/a/a.mdl", yearFrom = 1935 })).class, "prop_piston")
	T.eq(model.compute(row({ drive = "HORSE", yearFrom = 1900, power_kW = 1 })).class, "horse")
	-- a load of vanilla models only (the DLC not loaded): no warning, no
	-- exclusion said
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier, GAME_LOAD)
	w.applyModifiers("loadModel", D40, vanillaData())
	w.applyModifiers("loadModel", "::/vehicle/plane/airbus_a320/airbus_a320.mdl", { metadata = concordeMd() })
	w.applyModifiers("loadModel", "::/vehicle/bus/somebody_bus/somebody_bus.mdl", vanillaData())
	T.eq(w.logsWith("WARNING"), 0)
	T.eq(w.logsWith("ERROR"), 0)
	T.eq(w.logsWith("excluded"), 0)
end)

T.test("modifier: an electric 2010s tram is near zero pollution, a 2010s diesel bus far below a 1980s one", function()
	local tram = tbl.vehicles["vehicle/tram/changchun3000/changchun3000.mdl"]
	T.eq(tram.pollution.idle, 0)
	T.eq(tram.pollution.power, 0)
	-- buses of the table: 1985 O405 G, 2007 Crossway LE (raw, same scale)
	local old, new = tbl.vehicles["vehicle/bus/mb_o405g/mb_o405g.mdl"], tbl.vehicles["vehicle/bus/irisbus_crossway_le/irisbus_crossway_le.mdl"]
	T.truthy(new.pollution.idle < old.pollution.idle * 0.35, new.pollution.idle .. " vs " .. old.pollution.idle)
end)

T.test("modifier: other mods' vehicles computed by default, left alone when set", function()
	local d = run({}, "::/vehicle/bus/somebody_bus/somebody_bus.mdl", vanillaData())
	local r = model.compute(apply.rowFromMetadata("::/vehicle/bus/somebody_bus/somebody_bus.mdl", vanillaData().metadata))
	T.near(d.metadata.emissions.pollution.idle, r.pollution.idle * tbl.scale.pollution, 1e-9)
	local dp = d.metadata.emissions.pollution
	T.near(dp.score, (dp.idle + dp.speed + dp.power) / 40 * 100, 1e-9, "the score of the values written")
	local kept = run({ vehicle_emissions__other_mods = 2 }, "::/vehicle/bus/somebody_bus/somebody_bus.mdl", vanillaData())
	T.eq(kept.metadata.emissions.pollution.idle, 19.6)
	T.eq(kept.metadata.emissions.noise.speed, 8.73)
	-- the table's vehicles are written also then
	local t = run({ vehicle_emissions__other_mods = 2 }, D40, vanillaData())
	T.truthy(t.metadata.emissions.pollution.idle ~= 19.6)
end)

T.test("modifier: switched off, placeholders, town cars, non-vehicles and odd data are left as they are", function()
	local off = run({ vehicle_emissions = 1 }, D40, vanillaData())
	T.eq(off.metadata.emissions.pollution.idle, 19.6, "off")
	local ph = run({}, "::/placeholders/missing_bus.mdl", vanillaData())
	T.eq(ph.metadata.emissions.pollution.idle, 19.6, "placeholder")
	local car = vanillaData({ car = {} })
	T.eq(run({}, "::/vehicle/car/x/x.mdl", car).metadata.emissions.pollution.idle, 19.6, "town car")
	local tree = { metadata = { tree = {}, emissions = { pollution = { idle = -0.1 } } } }
	T.eq(run({}, "::/vegetation/tree.mdl", tree).metadata.emissions.pollution.idle, -0.1, "not a vehicle")
	for _, d in ipairs({ {}, { metadata = 5 }, { metadata = {} }, { metadata = { transportVehicle = 3 } } }) do
		local ok = pcall(run, {}, D40, d)
		T.truthy(ok)
	end
	T.eq(run({}, D40, nil), nil, "nil data passes through")
	-- no emissions table yet: one is made
	local bare = vanillaData()
	bare.metadata.emissions = nil
	local b = run({}, D40, bare)
	T.truthy(b.metadata.emissions.pollution.idle and b.metadata.emissions.noise.power)
end)

T.test("modifier: one log line per kind of result and Lua state", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModel", D40, vanillaData())
	w.applyModifiers("loadModel", "::/vehicle/bus/bk_670/bk_670.mdl", vanillaData())
	w.applyModifiers("loadModel", "::/vehicle/bus/x/x.mdl", vanillaData())
	w.applyModifiers("loadModel", "::/vehicle/bus/y/y.mdl", vanillaData())
	w.applyModifiers("loadModel", "::/placeholders/a.mdl", vanillaData())
	w.applyModifiers("loadModel", "::/placeholders/b.mdl", vanillaData())
	w.applyModifiers("loadModel", "::/buildings/a.mdl", { metadata = {} })
	T.eq(w.logsWith("vehicle_emissions: table values"), 1)
	T.eq(w.logsWith("first: " .. D40), 1)
	T.eq(w.logsWith("vehicle_emissions: computed values"), 1)
	T.eq(w.logsWith("left as it is (placeholder)"), 1)
	T.eq(w.logsWith("buildings"), 0, "non-vehicles say nothing")
end)

------------------------------------------------------------------------
-- the era introductions
------------------------------------------------------------------------

T.test("era lines: only in the step decades of the region, both languages", function()
	local WANT = {
		europe = { [1970] = { "electric", "combustion_noise" }, [1990] = { "road", "electric", "combustion_noise", "dust" }, [2000] = { "road", "rail", "dust" }, [2010] = { "road", "rail", "electric", "combustion_noise", "dust" } },
		-- the bulk dust (D-20261116-78) and the combustion noise
		-- (D-20261129-17) fall in the same decades everywhere
		north_america = { [1970] = { "electric", "combustion_noise" }, [1980] = { "road" }, [1990] = { "road", "electric", "combustion_noise", "dust" }, [2000] = { "road", "rail", "dust" }, [2010] = { "rail", "electric", "combustion_noise", "dust" } },
	}
	WANT.japan = WANT.north_america
	for reg, want in pairs(WANT) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local l = texts.emissionLines(reg, d)
			local w = want[d] or {}
			T.eq(table.concat(texts.emissionGroups(reg, d), ","), table.concat(w, ","), reg .. " groups " .. d)
			T.eq(#l.ja, #w, reg .. " ja " .. d)
			T.eq(#l.en, #w, reg .. " en " .. d)
		end
	end
	-- an unknown region or none: Europe's steps
	T.eq(table.concat(texts.emissionGroups(nil, 1980), ","), "")
	T.eq(table.concat(texts.emissionGroups("mars", 1990), ","), "road,electric,combustion_noise,dust")
	T.eq(#texts.emissionLines("europe", nil).ja, 0)
	-- the same text for the same step wherever it falls
	T.eq(texts.emissionLines("japan", 1980).ja[1], texts.emissionLines("europe", 1990).ja[1])
	T.truthy(texts.emissionLines("japan", 1980).ja[1]:find("始まります", 1, true))
	T.truthy(texts.emissionLines("europe", 2010).ja[1]:find("最も厳しく", 1, true))
	T.truthy(texts.emissionLines("japan", 2000).ja[1]:find("最も厳しく", 1, true))
	-- every step of every region has its text (a new step needs one)
	for _, rule in ipairs(model.STEPS) do
		T.eq(rule.announce, nil, rule.id .. ": every rule is announced")
		for _, reg in ipairs(model.REGIONS) do
			for i in ipairs(model.stepsOf(rule, reg)) do
				local t = texts.emission[rule.group] and texts.emission[rule.group][i]
				T.truthy(t and t.ja ~= "" and t.en ~= "", rule.id .. " " .. reg .. " " .. i)
			end
		end
	end
end)

T.test("era lines: combustion noise in 1970, 1990, 2010, every region, ja and en (D-20261129-17)", function()
	local WANT = {
		[1970] = { ja = "騒音の規制が厳しくなり、新しい内燃機関の車両は前より静かになります。", en = "Stricter noise rules make new combustion vehicles quieter than before." },
		[1990] = { ja = "電子制御のエンジンで、内燃機関の車両はさらに静かになります。", en = "Electronically controlled engines make combustion vehicles quieter still." },
		[2010] = { ja = "低騒音の新しいエンジンで、内燃機関の車両はいっそう静かになります。", en = "New low-noise engines make combustion vehicles quieter again." },
	}
	local function has(list, line)
		for _, l in ipairs(list) do if l == line then return true end end
		return false
	end
	for _, r in ipairs(model.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local l = texts.emissionLines(r, d)
			local w = WANT[d]
			if w then
				T.truthy(has(l.ja, w.ja), r .. " ja " .. d)
				T.truthy(has(l.en, w.en), r .. " en " .. d)
			else
				-- none of the three lines in a decade without a step
				for sd, t in pairs(WANT) do
					T.eq(has(l.ja, t.ja), false, r .. " ja " .. d .. " has " .. sd)
					T.eq(has(l.en, t.en), false, r .. " en " .. d .. " has " .. sd)
				end
			end
			local inGroups = table.concat(texts.emissionGroups(r, d), ","):find("combustion_noise", 1, true) ~= nil
			T.eq(inGroups, w ~= nil, r .. " groups " .. d)
		end
		-- in the window's systems list too, after the electric line
		local sys = table.concat(texts.decadeText(r, 1970, {}).impacts.systems.ja, "\n")
		local e, c = sys:find("新しい電気の車両", 1, true), sys:find(WANT[1970].ja, 1, true)
		T.truthy(e and c and e < c, r .. ": " .. sys)
	end
	-- one text per step, both languages
	T.eq(#texts.emission.combustion_noise, 3)
	for i, t in ipairs(texts.emission.combustion_noise) do T.truthy(#t.ja > 0 and #t.en > 0, "combustion noise text " .. i) end
	-- in the translation files' run-time strings
	local rs = texts.runtimeStrings()
	for i = 1, 3 do T.truthy(rs["emission_combustion_noise_" .. i], "runtime string " .. i) end
end)

T.test("era lines: no numbers, the mood (cleaner new vehicles, stricter rules)", function()
	for g, list in pairs(texts.emission) do
		for d, t in pairs(list) do
			T.eq(t.ja:find("%d"), nil, g .. " " .. d .. " ja")
			T.eq(t.en:find("%d"), nil, g .. " " .. d .. " en")
		end
	end
	T.truthy(texts.emission.road[1].ja:find("厳しく", 1, true))
	T.truthy(texts.emission.rail[1].ja:find("電化", 1, true))
	T.truthy(texts.emission.electric[1].en:find("quieter", 1, true))
end)

local function systems(d, r, speeds, emissions)
	return table.concat(texts.decadeText(r or "europe", d, { speeds = speeds, emissions = emissions }).impacts.systems.ja, "\n")
end

T.test("era lines: in the window's systems list, every region; off: not there", function()
	for _, r in ipairs({ "europe", "north_america", "japan" }) do
		local first = r == "europe" and 1990 or 1980
		T.truthy(systems(first, r):find("排ガス規制が始まります", 1, true), r)
		T.eq(systems(first - 10, r):find("排ガス規制", 1, true), nil, r .. " before")
		T.truthy(systems(2000, r):find("ディーゼル列車", 1, true), r)
		T.truthy(systems(2010, r):find("いっそう静かに", 1, true), r)
		T.eq(systems(first, r, nil, false):find("排ガス", 1, true), nil, r .. " off")
	end
	-- emission lines before the expected speed lines
	local j = systems(1990, "japan")
	T.truthy(j:find("排ガス", 1, true) < j:find("市外の期待速度", 1, true), j)
end)

T.test("era lines: the popup and the notification follow the feature's switch", function()
	local function tr(_, _, fb) return type(fb) == "table" and (fb.ja or fb.en) or tostring(fb) end
	local function input(on)
		return {
			lang = "ja", tr = tr, texts = texts, region = region, decade = 2010, era = { region = "europe" }, year = 2011,
			isOn = function(id)
				if id == "era_and_region" or id == "aom_window" then return true end
				if id == "vehicle_emissions" then return on end
				return nil
			end,
		}
	end
	local function lines(pop)
		local out = {}
		for _, sec in ipairs(pop.sections) do for _, l in ipairs(sec.lines) do out[#out + 1] = l end end
		return table.concat(out, "\n")
	end
	T.truthy(lines(view.popup(input(true))):find("排ガス規制が最も厳しく", 1, true))
	T.eq(lines(view.popup(input(false))):find("排ガス規制", 1, true), nil, "off")
	T.eq(lines(view.popup(input(nil))):find("排ガス規制", 1, true), nil, "not in the index")
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.truthy(build({ kind = "era", region = "europe", decade = 2010, emissions = true }, "en").description:find("strictest", 1, true))
	T.eq(build({ kind = "era", region = "europe", decade = 2010, emissions = false }, "en").description:find("Exhaust", 1, true), nil)
	T.eq(build({ kind = "era", region = "europe", decade = 1980, emissions = true }, "en").description:find("Exhaust", 1, true), nil, "no step in 1980 in Europe")
	T.truthy(build({ kind = "era", region = "japan", decade = 1980, emissions = true }, "en").description:find("Exhaust rules for road vehicles begin", 1, true), "Japan's 1980s")
end)

T.test("era lines: the decade check sends the switch with the notice", function()
	local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
	local sent = {}
	local saved = logic.notify
	logic.notify = function(_, p) sent[#sent + 1] = p end
	local function ctx(on)
		return { options = { notices = "notification" }, isOn = function(id)
			if id == "vehicle_emissions" then return on end
			return id == "passenger_speed_xp" or nil
		end }
	end
	local ok, err = pcall(function()
		local s = { region = "europe", decade = 1980 }
		logic.checkDecade(ctx(true), s, 1990)
		local s2 = { region = "europe", decade = 1980 }
		logic.checkDecade(ctx(false), s2, 1990)
	end)
	logic.notify = saved
	T.truthy(ok, err)
	T.eq(#sent, 2)
	T.eq(sent[1].emissions, true)
	T.eq(sent[2].emissions, false)
end)

------------------------------------------------------------------------
-- the AoM window
------------------------------------------------------------------------

T.test("window: the pollution tab has the feature's line with the multiplier", function()
	local line = tabs.rowsOf("vehicle_emissions")
	T.eq(line.tab, "pollution")
	local item
	local ja, en = {}, {}
	for _, r in ipairs(line.rows) do
		if r.option then item = r end
		ja[#ja + 1] = r.cond.ja .. r.res.ja; en[#en + 1] = r.cond.en .. r.res.en
	end
	ja, en = table.concat(ja, "|"), table.concat(en, "|")
	T.truthy(item)
	T.eq(item.option[2], "scale")
	T.truthy(item.res.ja:find("{1}", 1, true) and item.res.en:find("{1}", 1, true))
	T.eq(ja:find("本体", 1, true), nil)
	-- no row that only says x1.0 is vanilla's average (D-20261225-12), nor a dB aside (N24)
	T.eq(ja:find("平均がバニラと同じ", 1, true), nil)
	T.eq(ja:find("dB", 1, true), nil)
	-- no "段階" (J-4)
	T.eq(ja:find("段階", 1, true), nil)
end)

------------------------------------------------------------------------
-- the region of the steps
------------------------------------------------------------------------

-- runFn's config dict as the game hands it: a list of pairs
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local function load(nameList, climate)
	return { configDict = registry.configDictFrom({ { "climate", climate or "temperate" }, { "nameList", nameList } }) }
end

T.test("region: era_and_region's setting, or the map's name list under auto, picks the table's regional values", function()
	local key = "vehicle/bus/mb_o405g/mb_o405g.mdl" -- 1985
	local e = tbl.vehicles[key]
	T.truthy(e.byRegion and e.byRegion.japan and e.byRegion.north_america)
	local eu = run({}, "::/" .. key, vanillaData(), load("::/names/europe/europe.names"))
	local jp = run({ era_and_region__region = 4 }, "::/" .. key, vanillaData(), load("::/names/europe/europe.names"))
	-- auto: the name list decides
	local jpAuto = run({}, "::/" .. key, vanillaData(), load("::/names/japan/japan.names"))
	local naAuto = run({}, "::/" .. key, vanillaData(), load("::/names/usa/usa.names"))
	T.eq(jpAuto.metadata.emissions.pollution.idle, jp.metadata.emissions.pollution.idle, "auto + Japanese names = Japan")
	T.near(naAuto.metadata.emissions.pollution.idle, e.byRegion.north_america.pollution.idle * tbl.scale.pollution, 1e-9)
	-- no config dict (or an unknown list) under auto: Europe, era_and_region's default
	T.eq(run({}, "::/" .. key, vanillaData()).metadata.emissions.pollution.idle, eu.metadata.emissions.pollution.idle)
	T.eq(run({}, "::/" .. key, vanillaData(), load("mymod::/names/x/x.names")).metadata.emissions.pollution.idle, eu.metadata.emissions.pollution.idle)
	-- the setting wins over the list
	T.eq(run({ era_and_region__region = 2 }, "::/" .. key, vanillaData(), load("::/names/japan/japan.names")).metadata.emissions.pollution.idle,
		eu.metadata.emissions.pollution.idle)
	T.near(eu.metadata.emissions.pollution.idle, e.pollution.idle * tbl.scale.pollution, 1e-9)
	T.near(jp.metadata.emissions.pollution.idle, e.byRegion.japan.pollution.idle * tbl.scale.pollution, 1e-9)
	T.near(jp.metadata.emissions.pollution.idle / eu.metadata.emissions.pollution.idle, 0.6, 0.01, "1985: Japan's first step")
	local _, w = run({ era_and_region__region = 4 }, "::/" .. key, vanillaData())
	T.eq(w.logsWith("japan from setting"), 1, "the load line names the region and its source")
	T.near(jp.metadata.emissions.noise.speed, eu.metadata.emissions.noise.speed, 1e-9, "noise the same")
	-- a vehicle without regional values is the same everywhere
	local tram = "::/vehicle/tram/changchun3000/changchun3000.mdl"
	T.eq(tbl.vehicles["vehicle/tram/changchun3000/changchun3000.mdl"].byRegion, nil)
	T.eq(run({ era_and_region__region = 3 }, tram, vanillaData()).metadata.emissions.noise.idle,
		run({}, tram, vanillaData()).metadata.emissions.noise.idle)
	-- every regional entry is a road combustion vehicle (the table has no
	-- kind or year: the path says bus / truck, the values that the
	-- difference is the road steps, pollution only)
	local n = 0
	for key, v in pairs(tbl.vehicles) do
		if v.byRegion then
			n = n + 1
			T.eq(v.class, "combustion")
			T.truthy(key:find("^[%w_]*:?:?vehicle/bus/") or key:find("^[%w_]*:?:?vehicle/truck/"), key)
			for reg, rv in pairs(v.byRegion) do
				T.truthy(rv.pollution.idle < v.pollution.idle, key .. " " .. reg .. " cleaner")
				for _, c in ipairs(model.COMPONENTS) do T.eq(rv.noise[c], v.noise[c], key .. " noise") end
			end
		end
	end
	T.truthy(n > 10, n)
	-- other mods' vehicles: computed for the region
	local name = "::/vehicle/bus/somebody/somebody.mdl"
	local d = vanillaData({ availability = { yearFrom = 1985 } })
	local a = run({}, name, d).metadata.emissions.pollution.idle
	local b = run({ era_and_region__region = 3 }, name, vanillaData({ availability = { yearFrom = 1985 } })).metadata.emissions.pollution.idle
	T.near(b / a, 0.6, 0.01)
end)

T.test("region: a warning once per save when the load-time region and the recorded one differ", function()
	local check = require "hummer_age_of_mobility::/features/vehicle_emissions/region_check.lua"
	T.truthy(check.sameSteps("japan", "north_america"))
	T.eq(check.sameSteps("japan", "europe"), false)
	local saved = {}
	-- set: era_and_region's setting; recorded: its saved region
	local function ctx(set, recorded, broken)
		local logs = {}
		return {
			options = {},
			optionsOf = function(id) if id == "era_and_region" then return { region = set } end end,
			peek = function(id) if id == "era_and_region" then return recorded and { region = recorded } or nil end end,
			state = {
				get = function() local c = {} for k, v in pairs(saved) do c[k] = v end return c end,
				set = function(_, t) saved = t end,
				broken = function() return broken == true end,
			},
			log = { warn = function(m) logs[#logs + 1] = m end, info = function() end },
			logs = logs,
		}
	end
	local c = ctx("europe", "japan")
	T.truthy(check.run(c))
	T.eq(#c.logs, 1)
	T.truthy(c.logs[1]:find("values follow europe", 1, true) and c.logs[1]:find("records japan", 1, true), c.logs[1])
	T.eq(saved.warned, "europe>japan")
	local c2 = ctx("europe", "japan")
	T.eq(check.run(c2), nil, "once per save")
	T.eq(#c2.logs, 0)
	T.eq(check.run(ctx("japan", "north_america")), nil, "the same steps")
	T.eq(check.run(ctx("europe", nil)), nil, "no record yet")
	T.eq(check.run(ctx("europe", "atlantis")), nil, "unknown record")
	-- matched again: the mark goes, a new mismatch warns again
	T.eq(check.run(ctx("japan", "japan")), nil)
	T.eq(saved.warned, nil, "cleared on a match")
	T.truthy(check.run(ctx("europe", "japan")), "warned again")
	saved = {}
	T.eq(check.run(ctx("europe", "japan", true)), nil, "unreadable state: no warning, nothing written")
	T.eq(saved.warned, nil)
	-- auto: the game's config dict; unreadable (no api here) = nothing compared
	local saveApi = _G.api
	local ok, err = pcall(function()
		_G.api = nil
		T.eq(check.run(ctx("auto", "japan")), nil, "auto without a readable dict")
		_G.api = { engine = { config = { getConfigDict = function() return { { "climate", "temperate" }, { "nameList", "::/names/japan/japan.names" } } end } } }
		T.eq(check.run(ctx("auto", "japan")), nil, "auto + Japanese names = the record")
		T.truthy(check.run(ctx("auto", "europe")), "auto + Japanese names, recorded Europe")
	end)
	_G.api = saveApi
	if not ok then error(err, 0) end
end)

T.test("region: the game script warns once, then looks only every few hundred updates", function()
	local check = require "hummer_age_of_mobility::/features/vehicle_emissions/region_check.lua"
	-- a save whose era record is Japan, era_and_region set to Europe
	-- (the feature file read again: a fresh worker's counter)
	local peeked = 0
	local saved = {}
	local fakeCtx = function(n)
		return {
			options = {},
			optionsOf = function(id) if id == "era_and_region" then return { region = "europe" } end end,
			peek = function(id) peeked = peeked + 1 if id == "era_and_region" then return { region = "japan" } end end,
			state = { get = function() local c = {} for k, v in pairs(saved) do c[k] = v end return c end,
				set = function(_, t) saved = t end, broken = function() return false end },
			log = { warn = function() n.warns = n.warns + 1 end, info = function() end },
		}
	end
	local n = { warns = 0 }
	local f2 = T.feature("vehicle_emissions")
	local c = fakeCtx(n)
	f2.gameScript.update(c, 0)
	T.eq(n.warns, 1, "first update of the worker warns")
	T.eq(peeked, 1)
	for _ = 1, check.EVERY - 1 do f2.gameScript.update(c, 0) end
	T.eq(peeked, 1, "no look before EVERY updates")
	f2.gameScript.update(c, 0)
	T.eq(peeked, 2, "a look after EVERY updates")
	T.eq(n.warns, 1, "once per save")
end)

T.test("region: the load-time rule records what era_and_region's game script records", function()
	local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
	local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
	local lists = { "::/names/europe/europe.names", "::/names/usa/usa.names", "::/names/japan/japan.names", "mymod::/names/x/x.names" }
	local climates = { "temperate", "dry", "tropical" }
	local settings = { "auto", "europe", "north_america", "japan" }
	local saveApi = _G.api
	local ok, err = pcall(function()
		for _, nl in ipairs(lists) do
			for _, cl in ipairs(climates) do
				local pairsList = { { "climate", cl }, { "nameList", nl } }
				_G.api = { engine = { config = { getConfigDict = function() return pairsList end } } }
				for _, set in ipairs(settings) do
					local s = {}
					logic.decideRegion({ options = { region = set, notices = "off" }, log = { info = function() end, warn = function() end } }, s, 1950)
					local atLoad = region.atLoad({ region = set }, registry.configDictFrom(pairsList))
					T.eq(atLoad, s.region, set .. " " .. nl .. " " .. cl)
				end
			end
		end
	end)
	_G.api = saveApi
	if not ok then error(err, 0) end
end)

T.test("region: auto with no readable dict at load warns once and uses Europe", function()
	local d, w = run({}, D40, vanillaData(), { configDict = {} })
	T.eq(w.logsWith("config dict unreadable at load"), 1)
	run({}, D40, vanillaData(), { configDict = {} }) -- another install: its own line
	local _, w2 = run({ era_and_region__region = 4 }, D40, vanillaData(), { configDict = {} })
	T.eq(w2.logsWith("config dict unreadable at load"), 0, "a set region needs no dict")
	local _, w3 = run({}, D40, vanillaData(), load("::/names/japan/japan.names"))
	T.eq(w3.logsWith("config dict unreadable at load"), 0)
	T.truthy(d.metadata.emissions.pollution.idle)
end)

------------------------------------------------------------------------
-- bulk dust (D-20261116-78): open bulk wagons and dump trucks get an idle
------------------------------------------------------------------------

-- a vanilla-shaped freight car (one compartment, load configs with a
-- single cargoEntry as base's models have it); classes / types: its cargo
-- set; engines: nil = unpowered
local function freight(carrier, year, classes, types, engines)
	local part = { engines = engines or {}, topSpeed = 30 }
	return { metadata = {
		availability = { yearFrom = year, yearTo = 0 },
		emissions = { pollution = { score = 5, idle = 1.625, speed = 0.375, power = 0.5 }, noise = { score = 5, idle = 1, speed = 1, power = 1 } },
		railVehicle = carrier ~= "ROAD" and part or nil,
		roadVehicle = carrier == "ROAD" and part or nil,
		transportVehicle = { carrier = carrier, compartments = { { loadConfigs = { { cargoEntry = { capacity = 32,
			cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes or {}, cargoTypesExcluded = {}, cargoTypesIncluded = types or {} } } } } } } },
	} }
end
local DIESEL = { { type = "DIESEL", power = 200 } }
local SP = tbl.scale.pollution

-- the pollution idle the modifier writes, and what it would write without
-- the dust (x0)
local function idleOf(name, data, raw)
	local d = run(raw or {}, name, data)
	return d.metadata.emissions.pollution.idle
end
local function copy(t)
	if type(t) ~= "table" then return t end
	local o = {}
	for k, v in pairs(t) do o[k] = copy(v) end
	return o
end
local function dustOf(name, data, raw)
	local r = {}
	for k, v in pairs(raw or {}) do r[k] = v end
	local with = idleOf(name, copy(data), r)
	r.vehicle_emissions__dust = 1
	return with - idleOf(name, copy(data), r)
end

T.test("dust: vanilla's open bulk wagons, tram bulk cars and dump trucks get an idle", function()
	-- table vehicles (raw idle 0 for the wagons): the dust is all of it
	local w1 = "::/vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl"
	T.eq(tbl.vehicles["vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl"].pollution.idle, 0)
	T.near(idleOf(w1, freight("RAIL", 1891, { "BULK" })), 1 * SP, 1e-9, "1891 gondola")
	T.near(dustOf("::/vehicle/waggon/bulk_4_002/bulk_4_002.mdl", freight("RAIL", 1971, { "BULK" })), SP, 1e-9)
	T.near(dustOf("::/vehicle/tram/bulk_car_a/bulk_car_a.mdl", freight("TRAM", 1898, { "BULK" })), SP, 1e-9, "tram bulk car")
	-- a dump truck: its exhaust plus the same dust per vehicle
	local fh = "::/vehicle/truck/volvo_fh12/volvo_fh12_bulk.mdl"
	local e = tbl.vehicles["vehicle/truck/volvo_fh12/volvo_fh12_bulk.mdl"]
	T.near(idleOf(fh, freight("ROAD", 1999, { "BULK" }, nil, DIESEL)), (e.pollution.idle + 0.6) * SP, 1e-9, "1999 dump truck")
	-- other mods' wagons and trucks by the same rule
	T.near(dustOf("::/vehicle/waggon/somebody_hopper/h.mdl", freight("RAIL", 1950, { "BULK" })), SP, 1e-9)
	T.near(dustOf("::/vehicle/truck/somebody_dump/d.mdl", freight("ROAD", 1950, { "BULK" }, nil, DIESEL)), SP, 1e-9)
	-- standing still the engine emits the idle alone (probe G1): the dust
	-- is there at v = 0 and no power, empty or loaded
	local d = run({}, w1, freight("RAIL", 1891, { "BULK" })).metadata.emissions.pollution
	T.near(model.emissionAt(d, 50, 0, 0), SP, 1e-9)
	-- the size: a wagon about 1/8 of a combustion truck at cruise (raw)
	local truck = model.compute(row({ kind = "truck", capacity_passengers = 0, capacity_cargo = 20, yearFrom = 1960, topSpeed_kmh = 60 }))
	local cruise = model.emissionAt(truck.pollution, 60, 60, 0.3)
	local ratio = model.dustIdle("rail_unpowered", 1960, 1) / cruise
	T.truthy(ratio > 1 / 12 and ratio < 1 / 6, "1/8 of a truck at cruise: " .. ratio)
end)

T.test("dust: falls with the year, nearly nothing from 2010", function()
	local function at(y) return model.dustIdle("rail_unpowered", y, 1) end
	T.eq(at(1850), 1); T.eq(at(1989), 1)
	T.eq(at(1990), 0.6); T.eq(at(1999), 0.6)
	T.eq(at(2000), 0.3); T.eq(at(2009), 0.3)
	T.truthy(at(2010) > 0 and at(2010) <= 0.05, "nearly 0 from 2010")
	local prev = math.huge
	for y = 1850, 2040, 5 do
		T.truthy(at(y) <= prev, "never rises " .. y)
		prev = at(y)
	end
	-- the modifier follows the model's year
	T.near(dustOf("::/vehicle/waggon/bulk_5_falns/bulk_5_falns.mdl", freight("RAIL", 2001, { "BULK" })), 0.3 * SP, 1e-9)
	T.near(dustOf("::/vehicle/tram/bulk_car_c/bulk_car_c.mdl", freight("TRAM", 2015, { "BULK" })), 0.05 * SP, 1e-9)
	-- the decade introductions announce the three steps in every region
	for _, r in ipairs(model.REGIONS) do
		for _, dec in ipairs({ 1990, 2000, 2010 }) do
			local g = table.concat(texts.emissionGroups(r, dec), ",")
			T.truthy(g:find("dust", 1, true), r .. " " .. dec .. ": " .. g)
		end
		T.eq(table.concat(texts.emissionGroups(r, 1980), ","):find("dust", 1, true), nil, r .. " 1980")
	end
	T.eq(#texts.emission.dust, #model.DUST.steps, "one text per dust step")
	for i, t in ipairs(texts.emission.dust) do T.truthy(#t.ja > 0 and #t.en > 0, "dust text " .. i) end
	T.truthy(table.concat(texts.emissionLines("europe", 2010).ja, "\n"):find("粉じん", 1, true))
end)

T.test("dust: universal, box, tank, flatbed wagons, coaches and powered cars get none", function()
	local W = "::/vehicle/waggon/somebody_w/w.mdl"
	T.eq(dustOf(W, freight("RAIL", 1900, { "UNIVERSAL" })), 0, "universal")
	T.eq(dustOf(W, freight("RAIL", 1900, { "UNIVERSAL", "BULK" })), 0, "universal naming BULK too: a closed van")
	T.eq(dustOf(W, freight("RAIL", 1900, { "GOODS" })), 0, "box")
	T.eq(dustOf(W, freight("RAIL", 1900, { "LIQUID" })), 0, "tank")
	T.eq(dustOf(W, freight("RAIL", 1900, { "FLATBED" })), 0, "flatbed")
	T.eq(dustOf(W, freight("RAIL", 1900, {}, { "logs.cargo" })), 0, "a type that is not bulk")
	T.eq(dustOf(W, freight("RAIL", 1900, {}, { "coal.cargo", "logs.cargo" })), 0, "bulk mixed with other types")
	T.eq(dustOf("::/vehicle/waggon/univ_1_szap/univ_1_szap.mdl", freight("RAIL", 1899, { "UNIVERSAL" })), 0, "vanilla cargo car")
	T.eq(dustOf("::/vehicle/waggon/flatbed_1_1794/flatbed_1_1794.mdl", freight("RAIL", 1895, { "FLATBED" })), 0, "vanilla stake car")
	T.eq(dustOf("::/vehicle/waggon/liquid_1_n55/liquid_1_n55.mdl", freight("RAIL", 1899, { "LIQUID" })), 0, "vanilla tank car")
	-- a coach
	local coach = freight("RAIL", 1900, { "PASSENGERS" })
	T.eq(dustOf("::/vehicle/waggon/compartment_car/compartment_car.mdl", coach), 0, "coach")
	-- powered: a bulk tram (vanilla Tatra T4 Bulk), a freight railcar, a locomotive
	T.eq(dustOf("::/vehicle/tram/tatra_t4/tatra_t4_bulk.mdl", freight("TRAM", 1968, { "BULK" }, nil, { { type = "ELECTRIC", power = 140 } })), 0, "bulk tram")
	T.eq(dustOf(W, freight("RAIL", 1950, { "BULK" }, nil, DIESEL)), 0, "freight railcar")
	T.eq(select(1, apply.dustFor("l.mdl", { availability = { yearFrom = 1950 }, railVehicle = { engines = DIESEL }, transportVehicle = { carrier = "RAIL", compartments = {} } })), 0, "locomotive")
	-- a bus, ships and planes are not kinds that get it
	T.eq(model.dustIdle("bus", 1900, 1), 0); T.eq(model.dustIdle("ship", 1900, 1), 0); T.eq(model.dustIdle("locomotive", 1900, 1), 0)
	-- a non-bulk truck
	T.eq(dustOf("::/vehicle/truck/volvo_fh12/volvo_fh12_tank.mdl", freight("ROAD", 1999, { "LIQUID" }, nil, DIESEL)), 0, "tank truck")
end)

T.test("dust: grain and cement only are lighter", function()
	local W = "::/vehicle/waggon/somebody_hopper/h.mdl"
	local L = model.DUST.light
	T.truthy(L > 0 and L < 1)
	T.near(dustOf(W, freight("RAIL", 1950, { "BULK" }, { "grain.cargo" })), L * SP, 1e-9, "BULK narrowed to grain")
	T.near(dustOf(W, freight("RAIL", 1950, { "BULK" }, { "CEMENT", "grain.cargo" })), L * SP, 1e-9, "grain and cement, any spelling")
	T.near(dustOf(W, freight("RAIL", 1950, {}, { "cement.cargo" })), L * SP, 1e-9, "types only")
	T.near(dustOf(W, freight("RAIL", 1950, { "BULK" }, { "grain.cargo", "coal.cargo" })), SP, 1e-9, "grain and coal: full")
	T.near(dustOf(W, freight("RAIL", 1950, {}, { "coal.cargo" })), SP, 1e-9, "coal by type")
	-- alternatives: the dustiest load config counts
	local alt = freight("RAIL", 1950, { "BULK" }, { "grain.cargo" })
	local lc = alt.metadata.transportVehicle.compartments[1].loadConfigs
	lc[#lc + 1] = { cargoEntry = { capacity = 30, cargoTypeSet = { cargoClassesIncluded = { "BULK" } } } }
	T.near(dustOf(W, alt), SP, 1e-9)
	-- the older capacities form (a type per entry)
	T.eq(apply.dustWeight({ transportVehicle = { carrier = "ROAD", capacities = { { type = "COAL", capacity = 20 } } } }), 1)
	T.eq(apply.dustWeight({ transportVehicle = { carrier = "ROAD", capacities = { { type = "GRAIN", capacity = 20 } } } }), L)
	T.eq(apply.dustWeight({ transportVehicle = { carrier = "ROAD", capacities = { { type = "PASSENGERS", capacity = 20 } } } }), 0)
end)

T.test("dust: the setting x0 / x0.5 / x2, times the overall multiplier", function()
	local w1 = "::/vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl"
	T.eq(idleOf(w1, freight("RAIL", 1891, { "BULK" }), { vehicle_emissions__dust = 1 }), 0, "x0: none")
	T.near(idleOf(w1, freight("RAIL", 1891, { "BULK" }), { vehicle_emissions__dust = 2 }), 0.5 * SP, 1e-9)
	T.near(idleOf(w1, freight("RAIL", 1891, { "BULK" }), { vehicle_emissions__dust = 4 }), 2 * SP, 1e-9)
	T.near(idleOf(w1, freight("RAIL", 1891, { "BULK" }), { vehicle_emissions__scale = 1 }), 0.5 * SP, 1e-9, "overall x0.5")
	-- the setting does not touch the rest of a dump truck
	local fh = "::/vehicle/truck/volvo_fh12/volvo_fh12_bulk.mdl"
	local e = tbl.vehicles["vehicle/truck/volvo_fh12/volvo_fh12_bulk.mdl"]
	local d = run({ vehicle_emissions__dust = 1 }, fh, freight("ROAD", 1999, { "BULK" }, nil, DIESEL)).metadata.emissions
	T.near(d.pollution.idle, e.pollution.idle * SP, 1e-9)
	T.near(d.pollution.speed, e.pollution.speed * SP, 1e-9)
	-- "As they are" leaves other mods' wagons alone, dust included
	local other = freight("RAIL", 1891, { "BULK" })
	T.eq(idleOf("::/vehicle/waggon/somebody_w/w.mdl", other, { vehicle_emissions__other_mods = 2 }), 1.625)
	-- patch called without the setting: x1; junk: x1
	local p = apply.patch(w1, freight("RAIL", 1891, { "BULK" }), 1, true, nil)
	T.near(p.dust.idle, SP, 1e-9); T.eq(p.dust.kind, "rail_unpowered"); T.eq(p.dust.why, "BULK")
	T.near(apply.patch(w1, freight("RAIL", 1891, { "BULK" }), 1, true, nil, "x").dust.idle, SP, 1e-9)
	T.eq(apply.patch(w1, freight("RAIL", 1891, { "BULK" }), 1, true, nil, 0).dust, nil)
end)

T.test("dust: nil, userdata, cycles and odd data do not raise and give none", function()
	T.eq(apply.dustWeight(nil), 0)
	T.eq(apply.dustWeight({}), 0)
	T.eq(apply.dustWeight({ transportVehicle = T.mock.userdata({ compartments = {} }) }), 0)
	T.eq(select(1, apply.dustFor("x.mdl", nil)), 0)
	-- the cargo set or its lists handed as userdata: unreadable, no dust
	local u = freight("RAIL", 1900, { "BULK" })
	u.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.cargoTypeSet = T.mock.userdata({ cargoClassesIncluded = { "BULK" } })
	T.eq(apply.dustWeight(u.metadata), 0)
	u = freight("RAIL", 1900, {})
	u.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.cargoTypeSet.cargoClassesIncluded = T.mock.userdata({ "BULK" })
	u.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.cargoTypeSet.cargoTypesIncluded = T.mock.userdata({ "coal.cargo" })
	T.eq(apply.dustWeight(u.metadata), 0)
	-- empty lists, junk entries, a cycle
	T.eq(apply.dustWeight(freight("RAIL", 1900, {}, {}).metadata), 0)
	T.eq(apply.dustWeight(freight("RAIL", 1900, {}, { 42, false }).metadata), 0)
	local loop = freight("RAIL", 1900, { "BULK" })
	local c = loop.metadata.transportVehicle.compartments[1]
	c.self = c
	T.eq(apply.dustWeight(loop.metadata), 1)
	-- a bulk wagon without a year (unreadable row): none, no raise
	local noYear = freight("RAIL", 0, { "BULK" })
	T.eq(select(1, apply.dustFor("w.mdl", noYear.metadata)), 0)
	-- a bulk wagon without cargo capacity
	local empty = freight("RAIL", 1900, { "BULK" })
	empty.metadata.transportVehicle.compartments[1].loadConfigs[1].cargoEntry.capacity = 0
	T.eq(select(1, apply.dustFor("w.mdl", empty.metadata)), 0)
	T.eq(model.dustIdle("rail_unpowered", nil, 1), 1, "no year: before the first step")
	T.eq(model.dustIdle("rail_unpowered", 1900, nil), 0)
	T.eq(model.dustIdle(nil, 1900, 1), 0)
end)

T.test("dust: the load log counts the dusted vehicles by kind with the first of each", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	w.applyModifiers("loadModel", "::/vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl", freight("RAIL", 1891, { "BULK" }))
	w.applyModifiers("loadModel", "::/vehicle/waggon/univ_1_szap/univ_1_szap.mdl", freight("RAIL", 1899, { "UNIVERSAL" }))
	w.applyModifiers("loadModel", "::/vehicle/tram/bulk_car_a/bulk_car_a.mdl", freight("TRAM", 1898, { "BULK" }))
	w.applyModifiers("loadModel", "::/vehicle/truck/volvo_fh12/volvo_fh12_bulk.mdl", freight("ROAD", 1999, { "BULK" }, nil, DIESEL))
	w.applyModifiers("loadModel", "::/vehicle/waggon/x/x.mdl", freight("RAIL", 1950, { "BULK" }, { "grain.cargo" }))
	-- at 1, 2 and 4 dusted vehicles: three lines, the last with all kinds
	T.eq(w.logsWith("vehicle_emissions: bulk dust"), 3)
	T.eq(w.logsWith("4 so far (rail_unpowered 2, tram_unpowered 1, truck 1; grain/cement 1)"), 1)
	T.eq(w.logsWith("first: ::/vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl +"), 3)
	T.eq(w.logsWith("volvo_fh12_bulk.mdl +1.1"), 1)
	T.eq(w.logsWith("univ_1_szap"), 0, "the universal car is not counted")
	-- x0: nothing dusted, nothing logged
	local w0 = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, { vehicle_emissions__dust = 1 }), addModifier)
	w0.applyModifiers("loadModel", "::/vehicle/waggon/bulk_1_1794/bulk_1_1794.mdl", freight("RAIL", 1891, { "BULK" }))
	T.eq(w0.logsWith("bulk dust"), 0)
	-- postRunFn: one closing line with this Lua state's total (the count
	-- of every install in the tests, so only its form)
	local wp = T.mock.world()
	T.dispatch.runPostRun({ f }, T.options({ f }, {}))
	T.eq(wp.logsWith("vehicle_emissions: bulk dust total at postRunFn (x1): "), 1)
	T.eq(wp.logsWith("rail_unpowered "), 1)
end)
