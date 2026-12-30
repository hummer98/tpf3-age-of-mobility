-- The heritage train's display (features/heritage_train/display/): which
-- vehicles, their display models, the building, the reputation. What is
-- drawn, and that the engine takes the models, is for the game to show.
local T = ...

local DIR = "hummer_age_of_mobility::/features/heritage_train/display/"
local variant = require(DIR .. "variant.lua")
local variants = require(DIR .. "variants.lua")
local choice = require(DIR .. "choice.lua")
local layout = require(DIR .. "layout.lua")
local recovery = require(DIR .. "recovery.lua")

local function file(path, tr) -- what a resource file's data() gives; tr: the game's _
	_G.ug_require = nil -- (the mock's knows no file of the mod)
	assert(loadfile(T.root .. "/content/features/heritage_train/display/" .. path))()
	-- the game gives every file it reads a _; the key itself for one it does
	-- not know
	local saved = _G._
	_G._ = tr or function(k) return k end
	local ok, d = pcall(data)
	_G._ = saved
	if not ok then error(d, 0) end
	return d
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end
local function clone(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = clone(v) end
	return out
end

------------------------------------------------------------------------
-- which vehicles
------------------------------------------------------------------------

-- "loco:1 car:2r" -> parts; the number is the purchase time, r = reversed
local function parts(text)
	local out = {}
	for model, bought, r in text:gmatch("(%a+):(%d+)(r?)") do
		out[#out + 1] = { model = model, bought = tonumber(bought), reversed = r == "r" }
	end
	return out
end
local SEATS = { car = true, dining = true, railcar = true, loco = false, power = false, wagon = false }
local function seats(model) return SEATS[model] end
local function pick(text, lead, bought)
	local p = choice.pick(parts(text), lead, bought, seats)
	return p and (p.lead .. (p.car and " " .. p.car or "") .. (p.turned and " turned" or ""))
end

T.test("choice: a leading vehicle with seats stands alone", function()
	T.eq(pick("railcar:1", "railcar", 1), "railcar")
	T.eq(pick("railcar:1 car:1 railcar:1r", "railcar", 1), "railcar")
end)

T.test("choice: without seats, the first coach from the front comes with it", function()
	T.eq(pick("loco:1 wagon:2 dining:3 car:4", "loco", 1), "loco dining")
	T.eq(pick("power:1 car:1 car:1 power:1r", "power", 1), "power car", "a multiple unit's power car")
end)

T.test("choice: a train without coaches: the next vehicle, or the lead alone", function()
	T.eq(pick("loco:1 wagon:2 wagon:3", "loco", 1), "loco wagon")
	T.eq(pick("loco:1", "loco", 1), "loco")
end)

T.test("choice: the lead of the ten years, wherever it is now", function()
	T.eq(pick("power:9 loco:1 car:2", "loco", 1), "loco car", "an engine was put in front")
	T.eq(pick("car:5 loco:1", "loco", 1), "loco car")
	T.eq(pick("power:9 loco:1", "loco", 1), "loco power", "last in the train, no coach")
	T.eq(pick("loco:1 wagon:2 loco:3 power:4", "loco", 3), "loco power", "of two alike, the one bought then")
	T.eq(pick("wagon:1 car:2", "loco", 1), "loco car", "not in the train any more")
	T.eq(pick("wagon:1", "loco", 1), "loco")
end)

T.test("choice: the car keeps the way it faced towards the lead", function()
	T.eq(pick("power:1 power:1r", "power", 1), "power power turned")
	T.eq(pick("loco:1r car:2r", "loco", 1), "loco car", "both reversed: as if neither")
	T.eq(pick("loco:1r car:2", "loco", 1), "loco car turned")
end)

T.test("choice: nothing known, nothing raised", function()
	T.eq(choice.pick(nil, nil, nil, seats), nil)
	T.eq(choice.pick({}, "", 1, seats), nil)
	T.eq(choice.pick(nil, "gone", 1, seats).car, nil)
	T.eq(pick("gone:1 car:2", "gone", 1), "gone car", "seats that cannot be read are no seats")
end)

T.test("choice: the building params carry it over and back", function()
	local function back(p) return choice.vehicles(choice.params(p)) end
	local two = back({ lead = "::/a.mdl", car = "m::/b.mdl", turned = true })
	T.eq(#two, 2); T.eq(two[1].model, "::/a.mdl"); T.eq(two[1].turned, false)
	T.eq(two[2].model, "m::/b.mdl"); T.eq(two[2].turned, true)
	T.eq(#back({ lead = "::/a.mdl", turned = false }), 1)
	T.eq(back({ lead = "::/a.mdl", car = "::/b.mdl", turned = false })[2].turned, false)
	for _, odd in ipairs({ {}, { [choice.LEAD] = "" }, { [choice.LEAD] = 7 }, T.mock.userdata({}) }) do T.eq(#choice.vehicles(odd), 0) end
	T.eq(#choice.vehicles(nil), 0)
	-- saved with every display: another name would empty them
	T.eq(choice.LEAD, "hummer_aom_heritage_lead"); T.eq(choice.CAR, "hummer_aom_heritage_car"); T.eq(choice.CAR_TURNED, "hummer_aom_heritage_car_turned")
end)

-- compartments: { { capacity, class or "" }, ... }
local function withSeats(compartments, list)
	list = list or function(t) return t end
	local cs = {}
	for i, c in ipairs(compartments) do
		cs[i] = { loadConfigs = list({ { cargoEntry = { capacity = c[1],
			cargoTypeSet = { cargoClassesIncluded = c[2] == "" and {} or { c[2] }, cargoTypesIncluded = {} } } } }) }
	end
	T.mock.world()
	api.res.modelRep = {
		find = function(n) return n == "x" and 3 or -1 end,
		get = function() return { metadata = { transportVehicle = { compartments = list(cs) } } } end,
	}
	api.res.cargoTypeRep = {
		getPassengerCargoTypeId = function() return 0 end,
		-- a set that names nothing is given everything: the worst case
		forEachCargoType = function(set, fn)
			local class = set.cargoClassesIncluded[1]
			if class ~= "MAIL" then fn(0) end
			if class ~= "PASSENGERS" then fn(1) end
		end,
	}
	return choice.seats("x")
end

T.test("seats: passengers' only, not mail and not a power car's capacity for nothing", function()
	T.eq(withSeats({ { 60, "PASSENGERS" } }), true)
	T.eq(withSeats({ { 28, "" } }), false, "hst_125_front")
	T.eq(withSeats({ { 4, "" } }), false, "ice1_front")
	T.eq(withSeats({ { 20, "MAIL" } }), false)
	T.eq(withSeats({ { 0, "PASSENGERS" } }), false)
	T.eq(withSeats({ { 20, "MAIL" }, { 8, "PASSENGERS" } }), true, "a second compartment")
	T.eq(withSeats({}), false)
	T.eq(withSeats({ { 60, "PASSENGERS" } }, T.mock.userdata), true, "engine lists")
end)

T.test("seats: a model that is not there, or no api, is not known", function()
	withSeats({})
	T.eq(choice.seats("gone"), nil)
	T.eq(choice.seats(nil), nil)
	T.mock.world()
	T.eq(choice.seats("x"), nil)
end)

------------------------------------------------------------------------
-- the display models
------------------------------------------------------------------------

local function train(carrier)
	return {
		boundingInfo = { bbMin = { -9 } }, collider = { type = "BOX" },
		metadata = {
			extent = { bbMin = { x = -5 }, bbMax = { x = 6 } }, railVehicle = {}, cost = { price = 5 }, maintenance = { runningCosts = 2 },
			emissions = { noise = { idle = 3 }, pollution = { idle = 1 } }, soundConfig = { soundSet = { name = "s" } },
			particleSystem = { emitters = { {} } }, seatProvider = { seats = { { crew = true } } },
			lightSourceList = { lights = { { child = "headlights" } } },
			transportVehicle = { carrier = carrier or "RAIL" },
			transformatorConfig = { skipFromLod = 2, params = { a = 1 }, transformator = { name = "default_train.trf" } },
		},
	}
end

-- api with this modelRep content; opts: refuse, raise, noTable (parts of
-- names that fail), noCon
local function world(models, opts)
	opts = opts or {}
	local w = T.mock.world()
	local list, ids = {}, {}
	local function put(name, model)
		list[#list + 1] = { name = name, model = model, visible = true }
		ids[name] = #list
		return #list
	end
	local names = {}
	for name in pairs(models) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do put(name, models[name]) end
	local function hit(what, name) return opts[what] and name:find(opts[what], 1, true) end
	w.list = list
	w.con = { updateScript = { fileName = "f", params = {} } }
	api.res.modelRep = {
		forEachModelWithMetadata = function(key, fn)
			for _, e in ipairs(list) do if e.model.metadata[key] then fn(e.name) end end
		end,
		find = function(n) return ids[n] or -1 end,
		get = function(i) return list[i].model end,
		getAsTable = function(i)
			if hit("noTable", list[i].name) then error("no table") end
			return list[i].model
		end,
		addAsTable = function(name, model)
			assert(not ids[name], "added twice: " .. name)
			if hit("refuse", name) then return -1 end
			if hit("raise", name) then error("raised") end
			return put(name, model)
		end,
		setVisible = function(i, v) list[i].visible = v end,
	}
	api.res.constructionRep = {
		find = function(n) return n == variants.CON and not opts.noCon and 7 or -1 end,
		get = function(i) assert(i == 7) return w.con end,
	}
	api.type.ScriptRef = { new = function() return {} end }
	w.vehicles = function() return w.con.updateScript.params.vehicles end
	return w
end

T.test("variant: the names stay as they were published", function()
	-- a saved display finds its models by these
	T.eq(variant.name("::/vehicle/train/a/a.mdl", "lead"), "hummer_age_of_mobility::/heritage_display/lead/_/vehicle/train/a/a.mdl")
	T.eq(variant.name("m::/a.mdl", "tail"), "hummer_age_of_mobility::/heritage_display/tail/m/a.mdl")
	T.eq(variant.name("no owner", "lead"), nil)
end)

T.test("variant: nothing of the vehicle but lights and transformator, the source untouched", function()
	local source = train()
	local before = clone(source)
	local v = variant.make(source, "::/a.mdl", "tail")
	T.truthy(same(source, before), "the source changed")
	T.eq(v.modelPath, "::/a.mdl")
	T.truthy(same(v.boundingInfo, source.boundingInfo)); T.truthy(same(v.collider, source.collider))
	for key in pairs(v.metadata) do T.truthy(key == "lightSourceList" or key == "transformatorConfig", key) end
	local config = v.metadata.transformatorConfig
	T.eq(config.transformator.name, variant.TRANSFORMATOR); T.eq(config.skipFromLod, 2)
	T.truthy(same(config.params, { [variant.PARAM] = "tail" }))
	-- no table in both: a change to the one would change the other
	local seen = {}
	local function mark(t) if type(t) == "table" then seen[t] = true; for _, x in pairs(t) do mark(x) end end end
	local function look(t) if type(t) == "table" then T.truthy(not seen[t], "shared"); for _, x in pairs(t) do look(x) end end end
	mark(source); look(v)
	T.truthy(same(v.metadata.lightSourceList, before.metadata.lightSourceList), "the lights")
	T.eq(next(variant.make({}, "::/x.mdl", "lead").metadata), nil, "a model without metadata")
end)

T.test("variant: the geometry is where the source's own table says, else at its name", function()
	local source = train()
	source.modelPath = "m::/shared/body.mdl"
	T.eq(variant.make(source, "m::/red.mdl", "lead").modelPath, "m::/shared/body.mdl")
	for _, odd in ipairs({ "", 7, false }) do
		source.modelPath = odd
		T.eq(variant.make(source, "m::/red.mdl", "lead").modelPath, "m::/red.mdl")
	end
end)

-- What vanilla's transformator_util.addAnimationStatesRailVehicles (build
-- 40464) sends for a vehicle not reversed that is the train's front end or its
-- back end; the last one is addBrakeLightsAnimationState's, not
-- braking. Written down here, and compared with the function's own text where
-- the game's scripts folder is given (AOM_BASE_SCRIPTS).
local VANILLA = {
	lead = { side = { true, false }, "front_forward_parts_on", "front_backward_parts_off", "back_forward_parts_off", "back_backward_parts_off",
		"inner_forward_parts_off", "inner_backward_parts_off", "single_forward_parts_off", "single_backward_parts_off",
		"forward_parts_on", "backward_parts_off", "has_previous_off", "has_no_previous_on", "has_no_next_off", "has_next_on", "brake_lights_off" },
	tail = { side = { false, true }, "front_forward_parts_off", "front_backward_parts_off", "back_forward_parts_on", "back_backward_parts_off",
		"inner_forward_parts_off", "inner_backward_parts_off", "single_forward_parts_off", "single_backward_parts_off",
		"forward_parts_on", "backward_parts_off", "has_previous_on", "has_no_previous_off", "has_no_next_on", "has_next_off", "brake_lights_off" },
}
local function sorted(list)
	local out = {}
	for i, s in ipairs(list) do out[i] = s end
	table.sort(out)
	return table.concat(out, " ")
end

T.test("pose: the states are vanilla's for the place, none missing, none too many", function()
	local n = 0
	for _ in pairs(VANILLA) do n = n + 1 end
	T.eq(#variant.POSES, n)
	for _, pose in ipairs(variant.POSES) do T.eq(sorted(variant.states(pose)), sorted(VANILLA[pose]), pose) end
	T.eq(variant.states(nil), variant.states("lead"))
end)

T.test("pose: the list above is what vanilla's function sends", function()
	local scripts = os.getenv("AOM_BASE_SCRIPTS")
	if not scripts then print("     (AOM_BASE_SCRIPTS not set: not compared)") return end
	local f = assert(io.open(scripts .. "/transformator_util.tl"))
	local source = f:read("*a")
	f:close()
	-- plain Lua but for the types in the parameter lists, which are left out
	local function run(name, params, ...)
		local body = assert(source:match("\ntransformator_util%." .. name .. " = function%b()(.-\nend)\n"), name)
		local sent, args = {}, { ... }
		args[#args + 1] = { addAnimationState = function(_, state) sent[#sent + 1] = state end }
		assert(loadstring("return function(" .. params .. ")" .. body))()(unpack(args))
		return sent
	end
	for pose, want in pairs(VANILLA) do
		local sent = run("addAnimationStatesRailVehicles", "side, reversed, transfsOutput", want.side, false)
		for _, s in ipairs(run("addBrakeLightsAnimationState", "brakingTimer, time, transfsOutput", 0, 0)) do sent[#sent + 1] = s end
		T.eq(sorted(sent), sorted(want), pose)
	end
end)

T.test("pose: the transformator sends the states of its variant's place", function()
	local fn = file("pose.script.lua").updateFn
	local function sent(params)
		local out = {}
		fn({}, params, { addAnimationState = function(_, name, start, time, loop, reversed)
			T.eq(start, -1); T.eq(time, 0); T.eq(loop, false); T.eq(reversed, false)
			out[#out + 1] = name
		end })
		return sorted(out)
	end
	for _, pose in ipairs(variant.POSES) do
		T.eq(sent({ transformatorConfigParams = { [variant.PARAM] = pose } }), sorted(VANILLA[pose]), pose)
	end
	T.eq(sent({}), sorted(VANILLA.lead), "without params")
end)

T.test("load: hidden models of each train, one a pose, none for trams and stand-ins, sources as they were", function()
	local models = { ["::/a.mdl"] = train(), ["m::/b.mdl"] = train(), ["::/t.mdl"] = train("TRAM"), ["::/placeholders/x.mdl"] = train() }
	local before = clone(models)
	local w = world(models)
	variants.run()
	T.truthy(same(models, before), "a source changed")
	T.eq(#w.list, 8)
	for i, e in ipairs(w.list) do
		T.eq(e.visible, i <= 4, e.name)
		if i > 4 then
			for _, key in ipairs({ "railVehicle", "transportVehicle", "emissions", "soundConfig", "particleSystem", "seatProvider", "cost", "maintenance" }) do T.eq(e.model.metadata[key], nil, key) end
		end
	end
	local v = w.vehicles()
	T.eq(w.con.updateScript.fileName, "f")
	T.truthy(same(v["m::/b.mdl"], { min = -5, max = 6, lead = variant.name("m::/b.mdl", "lead"), tail = variant.name("m::/b.mdl", "tail") }))
	T.eq(v["::/t.mdl"], nil); T.eq(v["::/placeholders/x.mdl"], nil)
	T.eq(#w.logs, 1, "one line")
	T.eq(w.logsWith("heritage_train: display models of 2 vehicles: 4 made, 0 reused, 0 failed, 0 with a modelPath in the table, "), 1)
	models["m::/b.mdl"].modelPath = "m::/body.mdl"
	w = world(models)
	variants.run()
	T.eq(w.logsWith("0 failed, 1 with a modelPath in the table, "), 1)
end)

T.test("load: again on the same models, the old ones are used", function()
	local w = world({ ["::/a.mdl"] = train() })
	variants.run()
	local first = w.vehicles()
	variants.run()
	T.eq(#w.list, 3)
	T.eq(w.logsWith("0 made, 2 reused, 0 failed"), 1)
	T.truthy(same(first, w.vehicles()))
end)

T.test("load: the models are made and handed over in a released build as in a development one", function()
	T.eitherBuild(function()
		local w = world({ ["::/a.mdl"] = train() })
		variants.run()
		T.eq(#w.list, 3); T.truthy(w.vehicles()["::/a.mdl"].lead)
	end)
end)

T.test("load: one vehicle that fails stops neither the others nor the load", function()
	local w = world({ ["::/a.mdl"] = train(), ["::/b.mdl"] = train(), ["::/c.mdl"] = train(), ["::/d.mdl"] = train(), ["odd"] = train() },
		{ refuse = "lead/_/a.mdl", raise = "tail/_/b.mdl", noTable = "::/c.mdl" })
	variants.run()
	local v = w.vehicles()
	T.eq(v["::/a.mdl"].lead, nil); T.truthy(v["::/a.mdl"].tail)
	T.truthy(v["::/b.mdl"].lead); T.eq(v["::/b.mdl"].tail, nil)
	T.eq(next(v["::/c.mdl"]), nil, "there, without a model")
	T.truthy(v["::/d.mdl"].lead and v["::/d.mdl"].tail)
	T.eq(w.logsWith("5 vehicles: 4 made, 0 reused, 5 failed"), 1)
	T.eq(w.logsWith("the train's own is shown: ::/a.mdl (lead): addAsTable did not add it; "), 1)
	T.eq(w.logsWith("; ..."), 1, "not all of them named")
	T.eq(#w.logs, 2)
end)

local function postRun() T.modScript().postRunFn({}, {}, { hummer_age_of_mobility = {} }) end
local NOT_READY = "heritage train display models not ready: "

T.test("load: nothing to work with is logged and raises nothing", function()
	local w = world({})
	postRun()
	T.eq(w.vehicles(), nil); T.eq(w.logsWith(NOT_READY .. "no train vehicle found"), 1)
	w = world({ ["::/a.mdl"] = train() }, { noCon = true })
	postRun()
	T.eq(w.vehicles(), nil); T.eq(w.logsWith(NOT_READY .. "not found: "), 1)
	-- a length that cannot be read
	local bare = train(); bare.metadata.extent = nil
	w = world({ ["::/a.mdl"] = bare })
	variants.run()
	T.eq(w.vehicles()["::/a.mdl"].min, nil); T.truthy(w.vehicles()["::/a.mdl"].lead)
end)

T.test("load: mod.script does it with the features off, and with a stale core", function()
	local w = world({ ["::/a.mdl"] = train() })
	T.modScript().postRunFn({}, {}, { hummer_age_of_mobility = { heritage_train = 1 } })
	T.truthy(w.vehicles())
	w = world({ ["::/a.mdl"] = train() })
	local build = T.core.BUILD
	T.core.BUILD = "00000000"
	pcall(function() T.modScript().postRunFn({}, {}, {}) end)
	T.core.BUILD = build
	T.truthy(w.vehicles())
end)

T.test("load: files of another version still in the process stop nothing", function()
	-- what comes after the display in postRunFn still runs
	local ran = 0
	local runPostRun = T.core.runPostRun
	T.core.runPostRun = function() ran = ran + 1; return 0, {} end
	local path, logs = DIR .. "variants.lua", require "hummer_age_of_mobility::/core/log.lua"
	local named = logs.named
	local ok, err = pcall(function()
		for i, old in ipairs({ {}, true, { run = 5 }, { run = function() error("raised") end }, { run = function() error({}) end } }) do
			package.loaded[path] = old
			local w = world({ ["::/a.mdl"] = train() })
			postRun()
			T.eq(ran, i); T.eq(w.logsWith(NOT_READY), 1)
		end
		package.loaded[path] = variants
		ran, logs.named = 0, nil
		local w = world({ ["::/a.mdl"] = train() })
		postRun()
		T.eq(ran, 1); T.eq(w.logsWith(NOT_READY), 1)
	end)
	T.core.runPostRun, package.loaded[path], logs.named = runPostRun, variants, named
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- the building
------------------------------------------------------------------------

local update = file("heritage_display.script.lua").updateFn

local function known(...)
	local out = {}
	for _, model in ipairs({ ... }) do
		out[model] = { min = -10, max = 12, lead = variant.name(model, "lead"), tail = variant.name(model, "tail") }
	end
	return { vehicles = out }
end
local function build(cap, lead, car, turned)
	local r = update(cap, { [choice.LEAD] = lead, [choice.CAR] = car, [choice.CAR_TURNED] = turned })
	local vehicles, track = {}, 0
	for _, m in ipairs(r.subconstructions[1].models) do
		if m.id:find("m_standard.mdl", 1, true) then track = track + 1 else vehicles[#vehicles + 1] = m end
	end
	T.truthy(track > 0, "no track")
	return r, vehicles
end

T.test("building: costs nothing, also after vanilla's scaling", function()
	local r = build(known("::/a.mdl"), "::/a.mdl")
	T.eq(r.cost, 0); T.eq(r.maintenanceCost, 0); T.eq(r.noCostAtAll, true); T.eq(r.bulldozeCost, 0)
	-- applyConstructionCostScale (construction.script.tl): no upkeep = a sixth of the cost
	T.eq(r.cost / 6, 0)
end)

T.test("building: snaps beside a street, its front edge 1 m off", function()
	local s = build(known("::/a.mdl"), "::/a.mdl").snapPoint
	T.eq(table.concat(s.snapToBaseEdgeTypes, " "), "STREET")
	T.eq(s.transf[14], -layout.HALF_DEPTH - 1)
end)

T.test("building: 5% more experience, in the .con and in the result", function()
	T.eq(build(known("::/a.mdl"), "::/a.mdl").metadata.town_growth.xpIncrease, 0.05)
	T.eq(file("heritage_display.con.lua").metadata.town_growth.xpIncrease, 0.05)
end)

T.test("building: one vehicle in the middle, two coupled, the display models on the rails", function()
	local a, b = "::/a.mdl", "m::/b.mdl"
	local r, v = build(known(a, b), a)
	T.eq(#v, 1); T.eq(v[1].id, variant.name(a, "lead"), "alone: no red lights on its nose"); T.eq(v[1].transf[13], -1); T.eq(v[1].transf[15], layout.RAIL_TOP)
	r, v = build(known(a, b), a, b)
	T.eq(#v, 2); T.eq(v[1].id, variant.name(a, "lead")); T.eq(v[2].id, variant.name(b, "tail"))
	T.near(v[1].transf[13] - 10, v[2].transf[13] + 12, 1e-9, "coupled")
	T.near(v[1].transf[13] + 12, 22, 1e-9, "centred")
	-- none of the variants emits, so nothing is said about it
	T.eq(next(r.subconstructions[1].metadata), nil); T.eq(r.subconstructions[1].emissionEmitter, nil)
	_, v = build(known(a, b), a, b, 1)
	T.eq(v[2].id, variant.name(b, "lead"), "turned: its front is outside")
	T.eq(v[2].transf[1], -1); T.eq(v[2].transf[6], -1); T.eq(v[2].transf[11], 1)
	T.near(v[1].transf[13] - 10, v[2].transf[13] + 10, 1e-9, "coupled by its other end")
end)

T.test("building: a vehicle whose mod is gone is left out, alone", function()
	local w = T.mock.world()
	local r, v = build(known("::/a.mdl"), "gone::/x.mdl", "::/a.mdl")
	T.eq(#v, 1); T.eq(v[1].id, variant.name("::/a.mdl", "lead")); T.eq(v[1].transf[13], -1)
	T.eq(w.logsWith("not on display, not loaded: gone::/x.mdl"), 1)
	r, v = build(known("::/a.mdl"), "gone::/x.mdl", "gone::/y.mdl")
	T.eq(#v, 0); T.eq(r.metadata.town_growth.xpIncrease, 0.05, "the rest stays")
	build(known("::/a.mdl"), "gone::/x.mdl")
	T.eq(w.logsWith("gone::/x.mdl"), 1, "said once")
end)

T.test("building: without a display model the train's own, its emissions written over", function()
	local r, v = build({ vehicles = { ["::/a.mdl"] = {} } }, "::/a.mdl")
	T.eq(v[1].id, "::/a.mdl")
	local sub = r.subconstructions[1]
	T.eq(sub.metadata.emissions[1].noise, 0); T.eq(sub.metadata.emissions[1].pollution, 0)
	T.eq(sub.emissionEmitter.noisePower, 0); T.eq(sub.emissionEmitter.pollutionPower, 0)
end)

T.test("building: without the list only the base game's vehicles; nothing at all still builds", function()
	local _, v = build({}, "::/a.mdl", "m::/b.mdl")
	T.eq(#v, 1); T.eq(v[1].id, "::/a.mdl")
	T.eq(#select(2, build(nil)), 0)
	T.truthy(update(nil, nil).subconstructions[1].models[1])
	T.truthy(update(T.mock.userdata({}), T.mock.userdata({})).subconstructions[1].models[1])
end)

T.test("building: not in the build menu, and its names lead to files", function()
	local con = file("heritage_display.con.lua")
	T.eq(con.menuCategory, nil); T.eq(con.constructionTemplates, nil); T.eq(con.createTemplateScript, nil)
	T.eq(variants.CON, DIR .. "heritage_display.con")
	local function resolves(ref)
		local path = ref:match("^" .. DIR:gsub("%p", "%%%0") .. "(.*)@updateFn$")
		T.eq(type(file(path .. ".lua").updateFn), "function", ref)
	end
	resolves(con.updateScript.fileName)
	T.eq(variant.TRANSFORMATOR, DIR .. "pose.trf")
	resolves(file("pose.trf.lua").updateScript.fileName)
end)

T.test("building: its name and description from strings.json, in every language", function()
	local G = dofile(T.root .. "/tools/generate.lua")
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local sj, own = G.stringsJson(T.registry.loadIndex().list), T.feature("heritage_train").strings
	for _, lang in ipairs(l10n.LANGS) do
		local block = assert(sj:match('\n\t"' .. lang .. '": {\n(.-)\n\t}'), lang)
		local d = file("heritage_display.con.lua", function(k) return block:match('"' .. k .. '": "([^"\n]*)"') or k end).description
		for field, key in pairs({ name = "place_name", description = "place_desc" }) do
			local k = T.registry.stringKey("heritage_train", key)
			local want = own[key][lang] or l10n.load(lang)[k].text
			T.eq(d[field], want, lang)
			T.truthy(lang == "en" or want ~= own[key].en, lang .. " is the English: " .. want)
		end
	end
end)

T.test("layout: the track joins up, is centred and longer than the train", function()
	for _, length in ipairs({ 0, 7, 29.93, 50, 199 }) do
		local track, total = layout.track(length)
		T.truthy(total >= length + 2 and total < length + 9)
		local x = -total / 2
		for _, t in ipairs(track) do T.near(t.x - t.size / 2, x, 1e-9); x = x + t.size end
		T.near(x, total / 2, 1e-9)
	end
end)

T.test("layout: a length that is unknown or broken is 20 m", function()
	local nan = 0 / 0
	for _, e in ipairs({ {}, { min = 5, max = -5 }, { min = nan, max = nan }, { min = -math.huge, max = math.huge }, { min = "a" } }) do
		T.eq(select(2, layout.train({ { model = "x" } }, { x = e })), 20)
	end
end)

------------------------------------------------------------------------
-- the reputation
------------------------------------------------------------------------

T.test("recovery: 1/4320 a second, every 120 s, nothing before", function()
	T.eq(recovery.step(nil, 5000), 5000, "begins"); T.eq(select(2, recovery.step(nil, 5000)), nil)
	local last, amount = recovery.step(0, 119999)
	T.eq(last, 0); T.eq(amount, nil)
	last, amount = recovery.step(0, 120000)
	T.eq(last, 120000); T.near(amount, 120 / 4320)
	last, amount = recovery.step(0, 120400)
	T.eq(last, 120400); T.near(amount, 120.4 / 4320, 1e-12, "what passed, no rounding")
end)

T.test("recovery: a long gap is not given back, a clock set back begins again", function()
	local last, amount = recovery.step(0, 90 * 120000)
	T.eq(last, 90 * 120000); T.near(amount, 240 / 4320)
	last, amount = recovery.step(500000, 1000)
	T.eq(last, 1000); T.eq(amount, nil)
	last, amount = recovery.step(1000, nil)
	T.eq(last, 1000); T.eq(amount, nil)
	last, amount = recovery.step(0 / 0, 1000)
	T.eq(last, 1000); T.eq(amount, nil)
end)

-- a game with one display (entity 9) at the town w.town
local function town(first)
	local w = T.mock.world()
	w.town = first
	w.components[9] = { CONSTRUCTION = { fileName = variants.CON } }
	api.engine.util.getWorld = function() return 1 end
	w.components[1] = { GAME_TIME = { gameTime = 0 } }
	api.engine.system = { streetConnectorSystem = { getConstructionClosestTown = function(e) assert(e == 9) return w.town end } }
	w.at = function(seconds) w.components[1].GAME_TIME.gameTime = seconds * 1000 end
	return w
end

T.test("recovery: 720 s give the nearest town vanilla's third half again", function()
	local w = town(5)
	local last = recovery.tick(9, nil)
	for s = 1, 720 do w.at(s); last = recovery.tick(9, last) end
	T.eq(#w.sent, 6)
	local sum = 0
	for _, c in ipairs(w.sent) do
		T.eq(c.id, "Towns"); T.eq(c.name, "decreaseReputation"); T.eq(c.p.townEntity, 5)
		sum = sum + c.p.amount
	end
	T.near(sum + 720 / 2160, 0.5, 1e-9)
end)

T.test("recovery: another town becomes the nearest and gets the next one", function()
	local w = town(5)
	local last = recovery.tick(9, 0)
	w.at(120); last = recovery.tick(9, last)
	w.town = 6
	w.at(240); recovery.tick(9, last)
	T.eq(w.sent[1].p.townEntity, 5); T.eq(w.sent[2].p.townEntity, 6); T.eq(#w.sent, 2)
end)

T.test("recovery: no town: asked again; display gone, or its id something else's: over", function()
	local w = town(-1)
	w.at(130)
	T.eq(recovery.tick(9, 0), 0); T.eq(#w.sent, 0)
	w.town = 5
	w.at(131)
	T.eq(recovery.tick(9, 0), 131000); T.near(w.sent[1].p.amount, 131 / 4320)
	w.at(300)
	w.components[9].CONSTRUCTION = { fileName = "::/depots/road/road_depot.con" }
	T.eq(recovery.look(9), "gone")
	local last, what = recovery.tick(9, 131000)
	T.eq(last, nil); T.eq(what, "gone")
	w.components[9] = nil
	T.eq(recovery.look(9), "gone", "no component, whatever entityExists says")
	T.eq(select(2, recovery.tick(9, 131000)), "gone")
	T.eq(#w.sent, 1)
end)

T.test("recovery: a display that cannot be read is not gone, and is asked again", function()
	local w = town(5)
	local last, what, sentTo, amount = recovery.tick(9, 0)
	T.eq(last, 0); T.eq(what, nil)
	w.at(130)
	local get, exists = api.engine.getComponent, true
	api.engine.getComponent = function(e, t) if e == 9 then error("Invalid entity") end return get(e, t) end
	api.engine.entityExists = function() if exists == nil then error("no") end return exists end
	T.eq(recovery.look(9), nil)
	last, what = recovery.tick(9, 0)
	T.eq(last, 0); T.eq(what, nil); T.eq(#w.sent, 0)
	exists = nil
	T.eq(recovery.look(9), nil)
	exists = false
	T.eq(recovery.look(9), "gone", "raises, and is no entity any more")
	api.engine.getComponent = get
	w.components[9] = { CONSTRUCTION = {} }
	T.eq(recovery.look(9), nil, "a construction without a name")
	for _, odd in ipairs({ -1, "9", 0 / 0 }) do T.eq(recovery.look(odd), nil) end
	T.eq(recovery.look(nil), nil)
	last, what = recovery.tick(nil, 0)
	T.eq(last, 0); T.eq(what, nil)
	-- readable again: what passed is given
	w.components[9] = { CONSTRUCTION = { fileName = variants.CON } }
	T.eq(recovery.look(9), "there")
	last, what, sentTo, amount = recovery.tick(9, 0)
	T.eq(last, 130000); T.eq(what, "sent"); T.eq(sentTo, 5); T.near(amount, 130 / 4320)
end)
