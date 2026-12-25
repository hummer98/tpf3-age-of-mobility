-- AoM's values in vanilla's vehicle shop (D-20261130-14): the score the
-- loadModel modifier writes (apply.lua scoreOf), the number after the
-- detail table's rating (shop.lua, shop.script.lua) and the table's widths
-- (shop.css.lua).
local T = ...

local f = T.feature("vehicle_emissions")
local apply = require "hummer_age_of_mobility::/features/vehicle_emissions/apply.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local tbl = require "hummer_age_of_mobility::/features/vehicle_emissions/table.lua"
local shop = require "hummer_age_of_mobility::/features/vehicle_emissions/shop.lua"

local era = T.feature("era_and_region")

local function run(raw, fileName, data)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f, era }, raw), addModifier)
	return w.applyModifiers("loadModel", fileName, data), w
end

-- a model's data after base's conversion (as vehicle_emissions_test.lua)
local function busData()
	return { metadata = {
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
	} }
end

local function tramData()
	local d = busData()
	d.metadata.transportVehicle.carrier = "TRAM"
	d.metadata.transportVehicle.transportModes = { "TRAM" }
	d.metadata.landVehicle.engines = { { power = 200, tractiveEffort = 30, type = "ELECTRIC" } }
	return d
end

local D40 = "::/vehicle/bus/d40/d40.mdl"
local CHANGCHUN = "::/vehicle/tram/changchun3000/changchun3000.mdl"

------------------------------------------------------------------------
-- the score (apply.lua)
------------------------------------------------------------------------

T.test("score: road and tram values (vehicle_values_draft.csv rows) and the table's through the modifier", function()
	-- the csv's noise_* and pollution_* (idle, speed, power) of a bus and
	-- two trams, as written values: road and tram map noise 0-120 and
	-- pollution 0-40 (base model_metadata_util.lua)
	local function v3(a) return { idle = a[1], speed = a[2], power = a[3] } end
	local CSV = {
		{ "D40", "road", { 10.491, 31.476, 13.116 }, { 4.7, 3.625, 6.377 } },
		{ "Changchun 3000", "tram", { 1.073, 7.513, 1.61 }, { 0, 0.214, 0 } },
		{ "Tatra T4", "tram", { 2.453, 13.486, 3.678 }, { 0, 0.203, 0 } },
	}
	for _, c in ipairs(CSV) do
		T.near(apply.scoreOf("noise", c[2], v3(c[3])), (c[3][1] + c[3][2] + c[3][3]) / 120 * 100, 1e-9, c[1])
		T.near(apply.scoreOf("pollution", c[2], v3(c[4])), (c[4][1] + c[4][2] + c[4][3]) / 40 * 100, 1e-9, c[1])
	end
	T.near(apply.scoreOf("noise", "road", v3(CSV[1][3])), 45.9025, 1e-4)
	T.near(apply.scoreOf("noise", "tram", v3(CSV[2][3])), 8.4967, 1e-4)
	T.near(apply.scoreOf("pollution", "tram", v3(CSV[2][4])), 0.535, 1e-9)
	-- the table's D40 and Changchun through the modifier: the score of what
	-- was written (table x scale)
	for name, data in pairs({ [D40] = busData, [CHANGCHUN] = tramData }) do
		local e = apply.entryOf(name)
		local em = run({}, name, data()).metadata.emissions
		for _, m in ipairs(model.METRICS) do
			local sum = 0
			for _, comp in ipairs(model.COMPONENTS) do sum = sum + e[m][comp] * tbl.scale[m] end
			T.near(em[m].score, math.min(100, sum / (m == "noise" and 120 or 40) * 100), 1e-9, name .. " " .. m)
		end
	end
	local bus = run({}, D40, busData()).metadata.emissions
	local tram = run({}, CHANGCHUN, tramData()).metadata.emissions
	T.truthy(tram.noise.score < bus.noise.score, "the electric tram quieter than the bus")
	T.truthy(tram.pollution.score < 2, "and nearly clean: " .. tram.pollution.score)
end)

T.test("score: every carrier of base's table, clamped to 0-100; others and odd values give none", function()
	local t = { idle = 30, speed = 10, power = 20 }
	T.near(apply.scoreOf("noise", "road", t), 50); T.near(apply.scoreOf("noise", "tram", t), 50)
	T.near(apply.scoreOf("noise", "rail", t), 25); T.near(apply.scoreOf("noise", "water", t), 40)
	T.near(apply.scoreOf("pollution", "road", t), 100, 1e-9, "60 / 40: clamped")
	T.near(apply.scoreOf("pollution", "rail", { idle = 5, speed = 5, power = 15 }), 50)
	T.near(apply.scoreOf("pollution", "water", { idle = 5, speed = 5, power = 15 }), 50)
	-- air: 500-2000 and 50-500, below the minimum is 0
	T.near(apply.scoreOf("noise", "air", { idle = 500, speed = 500, power = 250 }), 50)
	T.eq(apply.scoreOf("noise", "air", t), 0)
	T.near(apply.scoreOf("pollution", "air", { idle = 100, speed = 100, power = 75 }), 50)
	T.eq(apply.scoreOf("noise", "space", t), nil)
	T.eq(apply.scoreOf("noise", nil, t), nil)
	T.eq(apply.scoreOf("smell", "road", t), nil)
	T.eq(apply.scoreOf("noise", "road", nil), nil)
	T.eq(apply.scoreOf("noise", "road", {}), nil)
	T.eq(apply.scoreOf("noise", "road", { idle = 1, speed = 1 }), nil)
	T.eq(apply.scoreOf("noise", "road", { idle = 0 / 0, speed = 1, power = 1 }), nil)
end)

T.test("score: a carrier the ranges do not know keeps its score (values still written)", function()
	local d = busData()
	d.metadata.transportVehicle.carrier = "SPACE"
	-- a table vehicle: written by the table whatever its carrier says
	local out = apply.patch(D40, d, 1, true, nil, 1)
	T.truthy(out, "written")
	T.eq(d.metadata.emissions.noise.score, 48.52)
	T.eq(d.metadata.emissions.pollution.score, 70)
	T.eq(next(out.score), nil, "no score written")
	T.truthy(d.metadata.emissions.noise.idle ~= 40.76, "the values are")
end)

T.test("score: the model noise ratio is decided by the score before it is written", function()
	local name = "somemod::/vehicle/tram/loud/loud.mdl"
	local function tram(score)
		local d = tramData()
		d.metadata.emissions.noise.score = score
		return d
	end
	local ref = model.noiseRefAt(tbl.noiseRef, "tram", 1990)
	T.truthy(ref and ref > 0, "a tram median at 1990")
	-- the values before the write: from the model's own score
	local loudV = apply.valuesFor(name, tram(ref * 1.4).metadata, true)
	local sameV = apply.valuesFor(name, tram(ref).metadata, true)
	local loud = tram(ref * 1.4)
	local out = apply.patch(name, loud, 1, true, nil, 1)
	local n = loud.metadata.emissions.noise
	for _, c in ipairs(model.COMPONENTS) do
		T.near(n[c], loudV.noise[c] * tbl.scale.noise, 1e-9, c)
		T.truthy(n[c] >= sameV.noise[c] * tbl.scale.noise, "louder than the median's " .. c)
	end
	T.near(n.score, (n.idle + n.speed + n.power) / 120 * 100, 1e-9, "then ours")
	T.near(out.score.noise, n.score, 1e-9)
	T.truthy(math.abs(n.score - ref * 1.4) > 1e-6, "not the model's own any more")
	-- a second load reads the model again as base made it: the same
	local again = tram(ref * 1.4)
	apply.patch(name, again, 1, true, nil, 1)
	T.near(again.metadata.emissions.noise.speed, n.speed, 1e-9)
end)

T.test("score: dust counts in the pollution score; left-alone models keep theirs", function()
	-- an open bulk wagon (rail, unpowered) of another mod
	local md = {
		availability = { yearFrom = 1920 },
		emissions = { noise = { score = 40, idle = 1, speed = 1, power = 1 }, pollution = { score = 10, idle = 1, speed = 0, power = 0 } },
		railVehicle = { engines = {}, topSpeed = 20 },
		transportVehicle = { carrier = "RAIL", compartments = { { loadConfigs = { { cargoEntries = { { capacity = 20, cargoTypeSet = { cargoClassesIncluded = { "BULK" } } } } } } } } },
	}
	local d = { metadata = md }
	local out = apply.patch("somemod::/vehicle/waggon/open.mdl", d, 1, true, nil, 1)
	T.truthy(out and out.dust, "dust")
	local p = md.emissions.pollution
	T.near(p.score, math.min(100, (p.idle + p.speed + p.power) / 50 * 100), 1e-9)
	-- other mods' vehicles "as they are": nothing written, the score too
	local kept = run({ vehicle_emissions__other_mods = 2 }, "somemod::/vehicle/bus/b/b.mdl", busData())
	T.eq(kept.metadata.emissions.noise.score, 48.52)
	T.eq(kept.metadata.emissions.pollution.score, 70)
	-- the feature off: no modifier at all
	local off = run({ vehicle_emissions = 1 }, D40, busData())
	T.eq(off.metadata.emissions.noise.score, 48.52)
end)

------------------------------------------------------------------------
-- the shop's values and text (shop.lua)
------------------------------------------------------------------------

T.test("shop value: idle + speed + power x 0.3, a train the sum of its parts", function()
	local a = { emissions = { noise = { idle = 2, speed = 10, power = 10 }, pollution = { idle = 0, speed = 1, power = 0 } } }
	local b = { emissions = { noise = { idle = 1, speed = 4, power = 0 }, pollution = { idle = 0.5, speed = 0, power = 2 } } }
	T.near(shop.partValue(a.emissions, "noise"), 15)
	local v = shop.values({ a })
	T.near(v.noise, 15); T.near(v.pollution, 1)
	local train = shop.values({ a, b, b })
	T.near(train.noise, 15 + 5 + 5); T.near(train.pollution, 1 + 1.1 + 1.1)
	-- as the model's written values give it
	local em = run({}, CHANGCHUN, tramData()).metadata.emissions
	T.near(shop.values({ { emissions = em } }).noise, em.noise.idle + em.noise.speed + 0.3 * em.noise.power, 1e-9)
end)

T.test("shop value: nil, empty, missing or odd values give none (or leave the metric out)", function()
	T.eq(shop.values(nil), nil)
	T.eq(shop.values({}), nil)
	T.eq(shop.values("x"), nil)
	T.eq(shop.values({ {} }), nil, "no emissions")
	T.eq(shop.values({ { emissions = {} } }), nil)
	T.eq(shop.values({ { emissions = { noise = { idle = 1, speed = 1 } } } }), nil, "no power")
	T.eq(shop.values({ { emissions = { noise = { idle = "x", speed = 1, power = 1 } } } }), nil)
	T.eq(shop.values({ { emissions = { noise = { idle = 0 / 0, speed = 1, power = 1 } } } }), nil)
	-- one part without pollution: pollution left out, noise kept
	local good = { emissions = { noise = { idle = 1, speed = 1, power = 1 }, pollution = { idle = 1, speed = 1, power = 1 } } }
	local half = { emissions = { noise = { idle = 1, speed = 1, power = 1 } } }
	local v = shop.values({ good, half })
	T.near(v.noise, 4.6); T.eq(v.pollution, nil)
	-- the engine's userdata: indexing raises
	local ud = setmetatable({}, { __index = function() error("no such member") end })
	T.eq(shop.partValue(ud, "noise"), nil)
	T.eq(shop.values({ { emissions = ud } }), nil)
	T.eq(shop.partValue(nil, "noise"), nil)
	-- strings as numbers are read
	T.near(shop.partValue({ noise = { idle = "1", speed = "2", power = "10" } }, "noise"), 6)
end)

T.test("shop text: vanilla's rating and the whole number in the player's format; the rating alone without a value", function()
	local function fmt(n) return (tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) end
	T.eq(shop.label("Good", 34.4, fmt), "Good 34")
	T.eq(shop.label("良", 33.5, fmt), "良 34")
	T.eq(shop.label("Very Poor", 1862.6, fmt), "Very Poor 1,863")
	T.eq(shop.label("Very Good", 0.2, fmt), "Very Good 0")
	T.eq(shop.label("Good", nil, fmt), "Good")
	T.eq(shop.label("Good", 0 / 0, fmt), "Good")
	T.eq(shop.label("Good", math.huge, fmt), "Good")
	T.eq(shop.label("Good", "x", fmt), "Good")
	T.eq(shop.label("Good", 12.5), "Good 13", "no formatter: plain digits")
	T.eq(shop.label("Good", 12, function() error("x") end), "Good 12", "a failing formatter")
	T.eq(shop.label("Good", 12, function() return nil end), "Good 12")
	T.eq(shop.label("", 12, fmt), "12")
	T.eq(shop.label(nil, 12, fmt), "12")
end)

------------------------------------------------------------------------
-- the shop's hooks (shop.lua install, shop.script.lua)
------------------------------------------------------------------------

local NOISE = "::/gui/line_vehicle_mgmt/icons/symbol_noise.tga"
local POLLUTION = "::/gui/line_vehicle_mgmt/icons/symbol_pollution.tga"
local SPEED = "::/gui/line_vehicle_mgmt/icons/symbol_speed.tga"

-- base's pieces as far as the shop uses them: vehicle_store_util (rows
-- recorded), react's ids, the window's and the table's recipes at vanilla's
-- distance, the detail table's recipe making its three rows
local function harness(opts)
	opts = opts or {}
	local rows = {}
	local util = {}
	util.goodnessToTextString = function(p) return p >= 0.6 and "Good" or "Poor" end
	util.collectVehicleData = function(vehicles)
		local d = { noise = 0, pollution = 0 }
		for _, v in ipairs(vehicles or {}) do
			local s = v.emissions and v.emissions.noise and v.emissions.noise.score or 0
			d.noise = math.max(d.noise, s / 100)
		end
		return d
	end
	util.makeVehicleProgressBarRow = function(icon, tooltip, percentage, text, cmp, sorted)
		rows[#rows + 1] = { icon = icon, text = text, cmp = cmp, sorted = sorted }
		return "row"
	end
	local ids = {}
	local react = { GetRecipeId = function(fn) return ids[fn] end }
	local storeTable, window = function() end, { VehicleStoreWindow = function() end }
	local TABLE = 100
	ids[storeTable] = TABLE
	ids[window.VehicleStoreWindow] = TABLE + (opts.windowGap or 27)
	local internals = { recipes = {}, recipeReplace = {}, originalRecipeFn = {} }
	-- VehicleStatsTable's body: noise and pollution rows (and speed)
	local function statsBody(param)
		local vd = param.vehicleData
		if type(vd) ~= "table" then return end
		util.makeVehicleProgressBarRow(SPEED, "Top Speed", 0.5, "80 km/h")
		util.makeVehicleProgressBarRow(NOISE, "Noise", 1 - vd.noise, util.goodnessToTextString(1 - vd.noise), param.comparisonData and 0.3 or nil, true)
		util.makeVehicleProgressBarRow(POLLUTION, "Pollution", 0.9, util.goodnessToTextString(0.9))
	end
	internals.recipes[TABLE + 5] = function(ctx, cppProps)
		local props = cppProps and cppProps.props
		if props then statsBody(table.unpack(props)) end
		ctx.done = true
	end
	internals.recipes[TABLE + 1] = function(_ctx, _cppProps) end
	local logs = {}
	local deps = {
		enabled = opts.enabled,
		react = react,
		util = util,
		storeTable = storeTable,
		storeWindow = window,
		internals = internals,
		formatInt = function(n) return "<" .. tostring(n) .. ">" end,
	}
	local function say(line) logs[#logs + 1] = line end
	local function render(vehicles, extra)
		local vd = util.collectVehicleData(vehicles)
		local p = { vehicleData = vd, ranges = { noiseScoreRange = { 0, 1 } } }
		for k, v in pairs(extra or {}) do p[k] = v end
		local first = #rows + 1
		internals.recipes[TABLE + 5]({}, { props = { p } })
		local out = {}
		for i = first, #rows do out[#out + 1] = rows[i] end
		return out
	end
	return { deps = deps, util = util, internals = internals, react = react, rows = rows, logs = logs, say = say,
		render = render, TABLE = TABLE, ids = ids }
end

local function veh(noise, pollution, score)
	return { emissions = {
		noise = { idle = noise[1], speed = noise[2], power = noise[3], score = score or 40 },
		pollution = { idle = pollution[1], speed = pollution[2], power = pollution[3], score = 10 },
	} }
end

T.test("shop: the detail table's noise and pollution rows read the rating and the value; other rows as they were", function()
	local h = harness()
	local done = shop.install(h.deps, h.say)
	T.eq(table.concat(done, ","), "vehicle data,rows,detail table")
	local rows = h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }, 30) })
	T.eq(#rows, 3)
	T.eq(rows[1].text, "80 km/h", "speed untouched")
	T.eq(rows[2].text, "Good <15>")
	T.eq(rows[2].sorted, true, "the other params passed on")
	T.eq(rows[3].text, "Good <1>")
	-- a train: the sum of its parts
	local train = h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }), veh({ 1, 4, 0 }, { 0.5, 0, 2 }) })
	T.eq(train[2].text, "Good <20>")
	T.eq(train[3].text, "Good <2>", "1 + 1.1, rounded")
	-- a row outside the table (another window calling the util): as it came
	h.util.makeVehicleProgressBarRow(NOISE, "Noise", 0.5, "Mediocre")
	T.eq(h.rows[#h.rows].text, "Mediocre")
	T.eq(shop.current(), nil, "nothing rendered now")
	T.truthy(#h.logs == 1 and h.logs[1]:find("noise and pollution values in the shop", 1, true), h.logs[1])
end)

T.test("shop: a comparison shows the shown vehicle's value only; bars' comparison passed on", function()
	local h = harness()
	shop.install(h.deps, h.say)
	local other = h.util.collectVehicleData({ veh({ 50, 50, 50 }, { 9, 9, 9 }) })
	local rows = h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) }, { comparisonData = other })
	T.eq(rows[2].text, "Good <15>")
	T.eq(rows[2].cmp, 0.3)
end)

T.test("shop: the feature off, nothing goes in; vehicle data without values keeps the rating only", function()
	local h = harness({ enabled = false })
	local before = { h.util.collectVehicleData, h.util.makeVehicleProgressBarRow, h.internals.recipes[h.TABLE + 5] }
	T.eq(#shop.install(h.deps, h.say), 0)
	T.eq(h.util.collectVehicleData, before[1]); T.eq(h.util.makeVehicleProgressBarRow, before[2])
	T.eq(h.internals.recipes[h.TABLE + 5], before[3])
	T.eq(h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good")
	T.eq(#h.logs, 0)
	-- on, but the models' values cannot be read: the rating alone
	local h2 = harness()
	shop.install(h2.deps, h2.say)
	local rows = h2.render({ { emissions = { noise = { score = 30 } } } })
	T.eq(rows[2].text, "Good"); T.eq(rows[3].text, "Good")
	-- an empty train (no vehicles)
	local empty = h2.render({})
	T.eq(empty[2].text, "Good")
	-- nil vehicles to the wrapped collect: passed on
	T.truthy(h2.util.collectVehicleData(nil))
end)

T.test("shop: installed once per GUI state; base not as read leaves the parts out with a line", function()
	local h = harness()
	shop.install(h.deps, h.say)
	local wrapped = h.util.makeVehicleProgressBarRow
	T.eq(#shop.install(h.deps, h.say), 0, "the second prepare")
	T.eq(h.util.makeVehicleProgressBarRow, wrapped)
	T.eq(h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good <15>", "not twice")
	-- the window moved away from the table (a game update): no hook, rows vanilla's
	local moved = harness({ windowGap = 28 })
	local done = shop.install(moved.deps, moved.say)
	T.eq(table.concat(done, ","), "vehicle data,rows")
	T.truthy(moved.logs[1]:find("detail table left as vanilla's", 1, true), moved.logs[1])
	T.eq(moved.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good")
	-- no util at all
	local logs = {}
	T.eq(#shop.install({ util = nil }, function(l) logs[#logs + 1] = l end), 0)
	T.truthy(logs[1]:find("not loaded", 1, true))
	T.eq(#shop.install(nil, print), 0)
	-- functions missing in base
	local bare = harness()
	bare.util.collectVehicleData = nil
	bare.util.makeVehicleProgressBarRow = nil
	local d = shop.install(bare.deps, bare.say)
	T.eq(table.concat(d, ","), "detail table")
	T.eq(#bare.logs, 3)
end)

T.test("shop: a recipe at the id whose params are not the table's changes nothing, said once", function()
	local h = harness()
	shop.install(h.deps, h.say)
	local exec = h.internals.recipes[h.TABLE + 5]
	exec({}, { props = { { something = 1 } } })
	exec({}, { props = { { something = 2 } } })
	T.eq(#h.logs, 2, "the install line and one warning")
	T.truthy(h.logs[2]:find("not the shop's detail table", 1, true), h.logs[2])
	-- no props, odd cppProps: no warning, no error
	exec({}, nil)
	exec({}, {})
	T.eq(#h.logs, 2)
	T.eq(shop.current(), nil)
end)

T.test("shop: an error in the table's recipe is raised again and the rendered data reset", function()
	local h = harness()
	h.internals.recipes[h.TABLE + 5] = function() error("broken recipe") end
	shop.install(h.deps, h.say)
	local err = T.raises(function() h.internals.recipes[h.TABLE + 5]({}, { props = { { vehicleData = {}, ranges = { noiseScoreRange = {} } } } }) end)
	T.truthy(err:find("broken recipe", 1, true), err)
	T.eq(shop.current(), nil)
end)

T.test("shop: another mod's replacement of the table is wrapped too", function()
	local h = harness()
	local replacement = function() end
	h.ids[replacement] = 500
	h.internals.recipeReplace[h.TABLE + 5] = replacement
	local seen = {}
	h.internals.recipes[500] = function(_ctx, cppProps)
		local p = cppProps.props[1]
		seen[#seen + 1] = shop.rowText(NOISE, "Good", h.deps.formatInt)
		seen[#seen + 1] = shop.current() == p.vehicleData
	end
	shop.install(h.deps, h.say)
	local vd = h.util.collectVehicleData({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })
	h.internals.recipes[500]({}, { props = { { vehicleData = vd, ranges = { noiseScoreRange = { 0, 1 } } } } })
	T.eq(seen[1], "Good <15>"); T.eq(seen[2], true)
end)

-- shop.script.lua as the GUI loads it: base's modules by ug_require
local function loadScript(modParams, fail)
	local h = harness()
	local env = setmetatable({}, { __index = _G })
	local lines = {}
	env.log = { message = function(l) lines[#lines + 1] = l end }
	env._react = h.internals
	env.api = { engine = { config = { getModParams = function() return modParams end } } }
	env.ug_require = function(name)
		if fail and name:find(fail, 1, true) then error("cannot load " .. name) end
		if name == "::/scripts/lang_util.tl" then return { formatInt = function(n) return "#" .. n end } end
		if name == "::/gui/main/react.lua" then return h.react end
		if name == "::/gui/line_vehicle_mgmt/vehicle_store_util.tl" then return h.util end
		if name == "::/gui/line_vehicle_mgmt/vehicle_store_table.tl" then
			for fn, id in pairs(h.ids) do if id == h.TABLE then return fn end end
		end
		if name == "::/gui/line_vehicle_mgmt/vehicle_store_window.tl" then
			for fn, id in pairs(h.ids) do if id == h.TABLE + 27 then return { VehicleStoreWindow = fn } end end
		end
		error("no " .. name)
	end
	assert(loadfile(T.root .. "/content/features/vehicle_emissions/shop.script.lua", "t", env))()
	-- shop.lua's state per load, as a GUI state of its own would have it
	env.data().prepare({})
	return h, lines
end

T.test("shop.script: prepare puts the parts in with base's modules; the feature switched off keeps vanilla", function()
	local h, lines = loadScript({ hummer_age_of_mobility = {} })
	T.eq(h.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good #15")
	T.truthy(lines[1]:find("noise and pollution values in the shop", 1, true), lines[1])
	local off, offLines = loadScript({ hummer_age_of_mobility = { vehicle_emissions = 1 } })
	T.eq(off.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good")
	T.eq(#offLines, 0)
	-- params unreadable: on (the values are the models' either way)
	local un = loadScript(nil)
	T.eq(un.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good #15")
	-- a base module missing: one line, the shop as vanilla's
	local miss, missLines = loadScript({}, "vehicle_store_window")
	T.eq(miss.render({ veh({ 2, 10, 10 }, { 0, 1, 0 }) })[2].text, "Good")
	T.eq(#missLines, 1)
	T.truthy(missLines[1]:find("shop left as vanilla's", 1, true), missLines[1])
	T.eq(loadfile(T.root .. "/content/features/vehicle_emissions/shop.res.lua") ~= nil, true)
end)

T.test("shop.res: a react-replacement-config pointing at shop.script's prepare", function()
	local env = {}
	assert(loadfile(T.root .. "/content/features/vehicle_emissions/shop.res.lua", "t", env))()
	local r = env.data()
	T.eq(r.type, "react-replacement-config")
	T.eq(r.data.filePath, "hummer_age_of_mobility::/features/vehicle_emissions/shop.script")
	T.eq(r.data.doReplaceFn, "prepare")
	T.truthy(io.open(T.root .. "/content/features/vehicle_emissions/shop.script.lua"), "the script is there")
end)

------------------------------------------------------------------------
-- the widths (shop.css.lua)
------------------------------------------------------------------------

local function css(modParams, paramsFail)
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.api = { engine = { config = { getModParams = function()
		if paramsFail then error("no params") end
		return modParams
	end } } }
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/vehicle_emissions/shop.css.lua", "t", env))()
	env.data()
	return rules
end

T.test("css: the rows' text 150 / 166 / 184 wide by font size, the bars that much shorter, the row as wide as base's at every size", function()
	local r = css({ hummer_age_of_mobility = {} })
	local BASE = { small = 295, medium = 285, large = 265 }
	local TEXT = { small = 150, medium = 166, large = 184 }
	local n = 0
	for _ in pairs(r) do n = n + 1 end
	T.eq(n, 6)
	for font, bar in pairs(BASE) do
		local t = r["!font-" .. font .. " R::VehicleStatsTable TextView!progress-text"]
		local b = r["!font-" .. font .. " R::VehicleStatsTable ProgressBar!with-border"]
		T.truthy(t and b, font)
		T.eq(t.size[1], TEXT[font], font); T.eq(t.size[2], -1)
		T.eq(b.size[1], bar - (TEXT[font] - 110), font); T.eq(b.size[2], 10)
		T.eq(t.size[1] + b.size[1], 110 + bar, font .. ": the row's width")
	end
	T.eq(r["R::VehicleStatsTable TextView!property-text"], nil, "the right column as base's")
	-- params unreadable: the rules
	local n2 = 0
	for _ in pairs(css(nil, true)) do n2 = n2 + 1 end
	T.eq(n2, 6)
	-- the feature off: none
	T.eq(next(css({ hummer_age_of_mobility = { vehicle_emissions = 1 } })), nil)
end)
