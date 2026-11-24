-- ship_rework, stage 2, part 1 (D-20261123-21): the container yard. The
-- module file (base's large pier copied, SHIP only, x3 costs, hidden by its
-- years), the loadModule modifier (1966 when the feature is on; off, no
-- modifier runs and the file's -1 / -1 hide it), the updateFn wrapper on a
-- harbour shaped like base's (callbacks inside terminateConstructionHook,
-- lanes made by model name at its end), and the files' names.
local T = ...

local yard = require "hummer_age_of_mobility::/features/ship_rework/yard.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local CONTENT = T.root .. "/content/"
local MODULE = "stations/water/aom_container_yard.module.lua"
local SCRIPT = "features/ship_rework/yard.script.lua"

local function readFile(path)
	local fh = assert(io.open(path, "rb"), path)
	local s = fh:read("*a")
	fh:close()
	return s
end

-- a resource file's data() in an environment of its own; _ hands back the
-- key as the game does for a key it does not know
local function resource(rel, env)
	env = env or {}
	env._ = env._ or function(k) return k end
	setmetatable(env, { __index = _G })
	local chunk = assert(loadfile(CONTENT .. rel, "t", env))
	chunk()
	return rawget(env, "data")()
end

local function list(t) return table.concat(t or {}, ",") end

------------------------------------------------------------------------
-- the module file
------------------------------------------------------------------------

T.test("module: the large pier's slot, hidden by its years, three times its costs", function()
	local m = resource(MODULE)
	T.eq(m.type, "water_pier_100_12")
	T.eq(m.availability.yearFrom, -1)
	T.eq(m.availability.yearTo, -1)
	T.eq(m.metadata.pier, true)
	T.eq(m.metadata.price, yard.YARD.price)
	T.eq(m.metadata.maintenanceCost, yard.YARD.maintenance)
	T.eq(m.description.attributes.cost[1], yard.YARD.price)
	T.eq(m.description.attributes.maintenanceCost[1], yard.YARD.maintenance)
	T.eq(yard.YARD.price, 3 * 90000, "base's large pier x3")
	T.eq(yard.YARD.maintenance, 3 * 15000, "base's large pier x3")
	T.eq(m.menuCategory.categories[1].category, "modules_building")
	T.eq(m.menuCategory.categories[1].order, 71, "after base's large pier (70)")
end)

T.test("module: name and description are the feature's string keys, texts in yard.lua", function()
	local m = resource(MODULE)
	T.eq(m.description.name, registry.stringKey("ship_rework", "yard_name"))
	T.eq(m.description.description, registry.stringKey("ship_rework", "yard_desc"))
	for _, k in ipairs({ "yard_name", "yard_desc" }) do
		T.truthy(yard.STRINGS[k] and yard.STRINGS[k].ja and yard.STRINGS[k].en, k)
		T.truthy(k:match("^[a-z][a-z0-9_]*[a-z0-9]$") and not k:find("__", 1, true), k .. " is a valid string key")
	end
end)

T.test("module: the terminal of every berth model SHIP only; the runways kept", function()
	local m = resource(MODULE)
	local p = m.updateScript.params
	local n = 0
	for model, t in pairs(p.modelToTerminal) do
		n = n + 1
		T.eq(list(t.transportModes), "SHIP", model)
		T.truthy(type(t.vehicleNode) == "number" and #t.personEdges > 0 and #t.personEdges == #t.personNodes, model)
		T.truthy(p.modelToRunways[model] and #p.modelToRunways[model] == 2, model .. " runways")
	end
	T.eq(n, 12, "base's twelve models")
	-- every model base's updateFn can add has its terminal
	for _, dual in ipairs({ "", "_dual" }) do
		for _, v in ipairs({ "", "_l", "_r" }) do
			local model = "/stations/water/models/tn_medium_pier_passenger" .. dual .. v .. ".mdl"
			T.truthy(p.modelToTerminal[model], model)
			T.truthy(yard.isBerthModel(model), model)
		end
	end
end)

T.test("module: base's look and the yard's wrapper as update script", function()
	local m = resource(MODULE)
	T.eq(m.updateScript.fileName, "hummer_age_of_mobility::/features/ship_rework/yard.script@updateFn")
	T.eq(m.getModelsScript.fileName, "::/stations/water/modules.script@mediumPier.getModelsFn")
	-- the menu icon is AoM's own, next to the module, named as base names
	-- its icons (without "@2x"; the file on disk carries it); the preview
	-- stays base's
	T.eq(m.description.icon, "aom_container_yard.tga")
	T.eq(m.description.previewIcon, "::/stations/water/medium_pier_preview@2x.tga")
	local tga = readFile(CONTENT .. "stations/water/aom_container_yard@2x.tga")
	-- a TGA, uncompressed true colour (type 2), 240 x 150, 32 bits (RGBA)
	T.eq(tga:byte(3), 2, "TGA type")
	T.eq(tga:byte(13) + 256 * tga:byte(14), 240, "width")
	T.eq(tga:byte(15) + 256 * tga:byte(16), 150, "height")
	T.eq(tga:byte(17), 32, "bits per pixel")
	T.eq(yard.VANILLA_UPDATE, "::/stations/water/modules.script@mediumPier.updateFn")
	-- the copy's header names its source and what was changed
	local head = readFile(CONTENT .. MODULE):match("^[^\n]*")
	T.truthy(head:find("medium_pier.module.lua", 1, true) and head:find("changed:", 1, true), head)
	T.truthy(head:find("icon", 1, true), "the header lists the icon: " .. head)
end)

------------------------------------------------------------------------
-- the loadModule modifier (on/off)
------------------------------------------------------------------------

T.test("loadModule: the yard from 1966; other modules and odd names untouched", function()
	local lines = {}
	local ctx = { log = { info = function(m) lines[#lines + 1] = m end } }
	for _, name in ipairs({
		"hummer_age_of_mobility::/stations/water/aom_container_yard.module.lua",
		"hummer_age_of_mobility::/stations/water/aom_container_yard.module",
		"res/stations/water/aom_container_yard.module.lua",
		"stations/water/aom_container_yard.module",
	}) do
		local d = resource(MODULE)
		local r = yard.loadModule(name, d, ctx)
		T.eq(r, d, name)
		T.eq(d.availability.yearFrom, 1966, name)
		T.eq(d.availability.yearTo, 0, name)
	end
	T.eq(#lines, 4)
	for _, name in ipairs({
		"::/stations/water/medium_pier.module.lua",
		"x::/stations/water/aom_container_yard.module_v2.lua",
		"other_stations/water/aom_container_yard.module.lua",
	}) do
		local d = { availability = { yearFrom = 1900, yearTo = 0 } }
		T.eq(yard.loadModule(name, d, ctx), d, name)
		T.eq(d.availability.yearFrom, 1900, name)
	end
	T.eq(yard.loadModule(nil, nil, ctx), nil)
	T.eq(yard.loadModule("stations/water/aom_container_yard.module.lua", "x", nil), "x")
	-- no ctx: still sets the years
	local d = {}
	yard.loadModule("stations/water/aom_container_yard.module.lua", d)
	T.eq(d.availability.yearFrom, 1966)
end)

T.test("loadModule: through the dispatcher, on shows the yard, off leaves it hidden", function()
	local function run(enabled)
		local f = { id = "ship_rework", modifiers = { loadModule = yard.loadModule } }
		local registered = {}
		T.dispatch.installModifiers({ f }, { ship_rework = { enabled = enabled } }, function(kind, fn) registered[kind] = fn end)
		local d = resource(MODULE)
		if registered.loadModule then d = registered.loadModule("hummer_age_of_mobility::/stations/water/aom_container_yard.module.lua", d) end
		return d, registered.loadModule ~= nil
	end
	local on, hooked = run(true)
	T.truthy(hooked)
	T.eq(on.availability.yearFrom, 1966)
	local off, hookedOff = run(false)
	T.eq(hookedOff, false, "off: no modifier at all")
	T.eq(off.availability.yearFrom, -1)
	T.eq(off.availability.yearTo, -1)
end)

------------------------------------------------------------------------
-- the updateFn wrapper on a harbour shaped like base's
------------------------------------------------------------------------

-- base's lane modes, shared by every large pier (legacytransportnetworks)
local SHARED_SHIP = { "SHIP", "SMALL_SHIP" }
local SHARED_PERSON = { "PERSON" }

-- a harbour result as harbor_modular builds it: modules' updateFns
-- register callbacks; terminateConstructionHook runs them, then adds the
-- lanes of every berth model by its name, at the model's transf
local function harbour()
	local result = {
		models = {},
		addModuleData = {},
		passengerStation = { models = {}, terminalGroups = {}, runways = {} },
		subconstructions = {},
		addTerminalConfig = function() end,
	}
	result.terminateConstructionHook = function()
		local slots = {}
		for slot in pairs(result.addModuleData) do slots[#slots + 1] = slot end
		table.sort(slots)
		for _, slot in ipairs(slots) do
			result.addModuleData[slot]({ "tf" .. slot }, function(model, transf, models)
				models[#models + 1] = { id = model, transf = transf }
				return #models
			end)
		end
		local sub = { models = result.passengerStation.models, laneLists = {} }
		for _, inst in ipairs(sub.models) do
			if inst.id:find("tn_medium_pier_passenger", 1, true) then
				sub.laneLists[#sub.laneLists + 1] = { transf = inst.transf, transportModes = SHARED_SHIP }
				sub.laneLists[#sub.laneLists + 1] = { transf = inst.transf, transportModes = SHARED_PERSON }
			end
		end
		result.subconstructions[#result.subconstructions + 1] = sub
		return "done"
	end
	return result
end

-- base's updateFnMediumPier in short: a callback adding the berth model and
-- one terminal with the params' modes
local function basePier(captureParams, result, transform, tag, slotId)
	result.addModuleData[slotId] = function(tf, addModelFn)
		local model = "/stations/water/models/tn_medium_pier_passenger_dual.mdl"
		local id = addModelFn(model, { "berth" .. slotId }, result.passengerStation.models)
		local t = captureParams.modelToTerminal[model]
		table.insert(result.passengerStation.terminalGroups, {
			cargo = true, passengers = true, transportModes = t.transportModes, vehicleNode = { id - 1, t.vehicleNode },
		})
	end
end

local function lanesOf(result, slotTransfTag)
	local out = {}
	for _, sub in ipairs(result.subconstructions) do
		for _, lane in ipairs(sub.laneLists) do
			if lane.transf[1] == slotTransfTag then out[#out + 1] = lane end
		end
	end
	return out
end

local function sayer()
	local said = {}
	return function(key, msg) said[#said + 1] = key .. ": " .. msg end, said
end

-- fn with M.YARD.shipLanesOnly set to v, put back afterwards even on error
local function withLanes(v, fn)
	local was = yard.YARD.shipLanesOnly
	yard.YARD.shipLanesOnly = v
	local ok, err = pcall(fn)
	yard.YARD.shipLanesOnly = was
	if not ok then error(err, 0) end
end

-- the yard's ship lane as table.lua's flag makes it: SHIP only, or base's
local function yardShipLane()
	return yard.YARD.shipLanesOnly and "SHIP" or "SHIP,SMALL_SHIP"
end

T.test("updateFn: the yard's terminal goods at M.YARD's speed and length, SHIP only, passengers as M.YARD; its ship lane as M.YARD.shipLanesOnly", function()
	local params = resource(MODULE).updateScript.params
	local say, said = sayer()
	local yardFn = yard.wrapUpdateFn(basePier, say)
	local r = harbour()
	-- slot 1 a plain large pier (base's params), slot 2 the yard
	local vanillaParams = { modelToTerminal = { ["/stations/water/models/tn_medium_pier_passenger_dual.mdl"] = { transportModes = SHARED_SHIP, vehicleNode = 2 } } }
	basePier(vanillaParams, r, nil, nil, 1)
	yardFn(params, r, nil, nil, 2)
	T.eq(r.terminateConstructionHook(), "done", "base's hook's result passed on")
	local plain, y = r.passengerStation.terminalGroups[1], r.passengerStation.terminalGroups[2]
	T.eq(plain.cargoTransferSpeeds, nil, "the plain pier untouched")
	T.eq(list(plain.transportModes), "SHIP,SMALL_SHIP")
	T.eq(plain.passengers, true)
	T.eq(#y.cargoTransferSpeeds, 1, "one section")
	local s = y.cargoTransferSpeeds[1]
	T.eq(list(s.cargoTypeSet.cargoClassesIncluded), "GOODS")
	-- the numbers from table.lua (the specification's are pinned once, in
	-- ship_rework_test.lua): a playtest change edits the table alone
	T.eq(s.loadSpeedModifier, yard.YARD.loadSpeedModifier)
	T.eq(s.length, yard.YARD.length)
	T.eq(list(y.transportModes), "SHIP")
	-- passengers from table.lua; false here (goods only, measured again
	-- with a receiver in the catchment)
	T.eq(y.passengers, yard.YARD.passengers)
	T.eq(yard.YARD.passengers, false, "the yard takes no passengers")
	T.eq(y.cargo, true)
	-- lanes: the yard's ship lane as table.lua says, its person lane and
	-- the plain pier's lanes kept; base's shared tables unchanged
	local yl, pl = lanesOf(r, "berth2"), lanesOf(r, "berth1")
	T.eq(list(yl[1].transportModes), yardShipLane())
	T.eq(yl[2].transportModes, SHARED_PERSON)
	T.eq(pl[1].transportModes, SHARED_SHIP)
	T.eq(list(SHARED_SHIP), "SHIP,SMALL_SHIP", "base's shared modes untouched")
	T.eq(#said, 0, "nothing said when all went well: " .. table.concat(said, "; "))
end)

-- the flag (table.lua): on (the setting), the yard's ship lane is SHIP only
-- in a new table, which is what keeps small ships out (e2e 2026-11-23);
-- off, the lanes stay base's. The terminal is fixed either way.
T.test("updateFn: shipLanesOnly false leaves every lane base's, terminal still SHIP only", function()
	T.eq(yard.YARD.shipLanesOnly, true, "on as the table's setting")
	withLanes(false, function()
		local say, said = sayer()
		local r = harbour()
		yard.wrapUpdateFn(basePier, say)(resource(MODULE).updateScript.params, r, nil, nil, 1)
		T.eq(r.terminateConstructionHook(), "done")
		local l = lanesOf(r, "berth1")
		T.eq(l[1].transportModes, SHARED_SHIP, "base's own table, not a copy")
		T.eq(l[2].transportModes, SHARED_PERSON)
		local t = r.passengerStation.terminalGroups[1]
		T.eq(list(t.transportModes), "SHIP")
		T.eq(t.cargoTransferSpeeds[1].loadSpeedModifier, yard.YARD.loadSpeedModifier)
		T.eq(#said, 0, table.concat(said, "; "))
		-- no hook to wrap: nothing said, the lanes are not ours to change
		r = harbour()
		local hook = r.terminateConstructionHook
		r.terminateConstructionHook = nil
		say, said = sayer()
		yard.wrapUpdateFn(basePier, say)(resource(MODULE).updateScript.params, r, nil, nil, 1)
		hook()
		T.eq(r.passengerStation.terminalGroups[1].cargoTransferSpeeds[1].loadSpeedModifier, yard.YARD.loadSpeedModifier)
		T.eq(#said, 0, table.concat(said, "; "))
	end)
end)

T.test("updateFn: shipLanesOnly true makes the yard's ship lane SHIP only, a new table", function()
	withLanes(true, function()
		local say, said = sayer()
		local r = harbour()
		local vanillaParams = { modelToTerminal = { ["/stations/water/models/tn_medium_pier_passenger_dual.mdl"] = { transportModes = SHARED_SHIP, vehicleNode = 2 } } }
		basePier(vanillaParams, r, nil, nil, 1)
		yard.wrapUpdateFn(basePier, say)(resource(MODULE).updateScript.params, r, nil, nil, 2)
		T.eq(r.terminateConstructionHook(), "done", "base's hook's result passed on")
		local yl, pl = lanesOf(r, "berth2"), lanesOf(r, "berth1")
		T.eq(list(yl[1].transportModes), "SHIP")
		T.truthy(yl[1].transportModes ~= SHARED_SHIP, "a new table")
		T.eq(yl[2].transportModes, SHARED_PERSON)
		T.eq(pl[1].transportModes, SHARED_SHIP, "the plain pier's lane kept")
		T.eq(list(SHARED_SHIP), "SHIP,SMALL_SHIP", "base's shared modes untouched")
		T.eq(#said, 0, table.concat(said, "; "))
	end)
end)

T.test("updateFn: two yards in one harbour both changed; each terminal its own speeds table", function() withLanes(true, function()
	local params = resource(MODULE).updateScript.params
	local yardFn = yard.wrapUpdateFn(basePier, sayer())
	local r = harbour()
	yardFn(params, r, nil, nil, 1)
	yardFn(params, r, nil, nil, 2)
	r.terminateConstructionHook()
	for slot = 1, 2 do
		T.eq(list(lanesOf(r, "berth" .. slot)[1].transportModes), "SHIP", "slot " .. slot)
		T.eq(r.passengerStation.terminalGroups[slot].cargoTransferSpeeds[1].loadSpeedModifier, yard.YARD.loadSpeedModifier)
	end
	T.truthy(r.passengerStation.terminalGroups[1].cargoTransferSpeeds ~= r.passengerStation.terminalGroups[2].cargoTransferSpeeds)
end) end)

T.test("updateFn: a preview never finished leaves nothing behind; a later build of a new result works", function() withLanes(true, function()
	local params = resource(MODULE).updateScript.params
	local yardFn = yard.wrapUpdateFn(basePier, sayer())
	local preview = harbour()
	yardFn(params, preview, nil, nil, 1)
	local r = harbour()
	yardFn(params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.eq(list(lanesOf(r, "berth1")[1].transportModes), "SHIP")
	T.eq(#preview.subconstructions, 0)
end) end)

T.test("updateFn: a harbour not shaped as expected still gets base's pier, and says why once", function() withLanes(true, function()
	local params = resource(MODULE).updateScript.params
	-- no callback left by base's pier
	local say, said = sayer()
	local called = false
	yard.wrapUpdateFn(function() called = true end, say)(params, harbour(), nil, nil, 1)
	T.truthy(called)
	T.truthy(said[1] and said[1]:find("^nocallback"), said[1])
	-- no hook: terminal still fixed, lanes not
	say, said = sayer()
	local r = harbour()
	local hook = r.terminateConstructionHook
	r.terminateConstructionHook = nil
	yard.wrapUpdateFn(basePier, say)(params, r, nil, nil, 1)
	hook()
	T.eq(r.passengerStation.terminalGroups[1].cargoTransferSpeeds[1].loadSpeedModifier, yard.YARD.loadSpeedModifier)
	T.truthy(said[1] and said[1]:find("^nohook"), said[1])
	-- result not a table: no error out of the wrapper
	say, said = sayer()
	yard.wrapUpdateFn(function() end, say)(params, nil, nil, nil, 1)
	T.truthy(said[1] and said[1]:find("^nocallback"), said[1])
	-- a berth model we do not know: said, nothing changed
	say, said = sayer()
	r = harbour()
	yard.wrapUpdateFn(function(cp, res, tf, tag, slot)
		res.addModuleData[slot] = function(t, addModelFn)
			addModelFn("/stations/water/models/other.mdl", { "x" }, res.passengerStation.models)
			table.insert(res.passengerStation.terminalGroups, { transportModes = SHARED_SHIP })
		end
	end, say)(params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.truthy(table.concat(said, ";"):find("noberth"), table.concat(said, ";"))
	T.eq(list(SHARED_SHIP), "SHIP,SMALL_SHIP")
	-- the callback appending no terminal
	say, said = sayer()
	r = harbour()
	yard.wrapUpdateFn(function(cp, res, tf, tag, slot)
		res.addModuleData[slot] = function() end
	end, say)(params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.truthy(table.concat(said, ";"):find("noterminal"), table.concat(said, ";"))
end) end)

T.test("setShipLanes and fixTerminals: odd input", function()
	T.eq(yard.setShipLanes(nil, {}), 0)
	T.eq(yard.setShipLanes({}, nil), 0)
	T.eq(yard.setShipLanes({ {} }, { transf = 1 }), 0)
	T.eq(yard.setShipLanes({ { models = { "a" }, laneLists = { 5 } } }, { transf = 1 }), 0)
	T.eq(yard.fixTerminals(nil, 0), 0)
	T.eq(yard.fixTerminals({ 1, 2 }, 0), 0)
	T.eq(yard.fixTerminals({ {} }, nil), 1)
	T.truthy(not yard.isBerthModel(nil) and not yard.isBerthModel("/stations/water/models/tn_medium_pier.mdl"))
end)

T.test("fixTerminals: passengers true leaves base's value; false takes them out", function()
	local was = yard.YARD.passengers
	local ok, err = pcall(function()
		yard.YARD.passengers = true
		local g = { { passengers = true }, {} }
		yard.fixTerminals(g, 0)
		T.eq(g[1].passengers, true, "base's true kept")
		T.eq(g[2].passengers, nil, "nothing written when base had none")
		yard.YARD.passengers = false
		g = { { passengers = true } }
		yard.fixTerminals(g, 0)
		T.eq(g[1].passengers, false)
	end)
	yard.YARD.passengers = was
	if not ok then error(err, 0) end
end)

------------------------------------------------------------------------
-- the update script file
------------------------------------------------------------------------

T.test("yard.script: finds base's large pier through util.useFn and wraps it", function()
	local asked = {}
	local env = {
		require = function(path)
			asked[#asked + 1] = path
			if path == "::/scripts/util.tl" then
				return { useFn = function(ref) asked.ref = ref; return basePier end }
			end
			return require(path)
		end,
		log = { message = function() end },
	}
	local s = resource(SCRIPT, env)
	local r = harbour()
	s.updateFn(resource(MODULE).updateScript.params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.eq(asked.ref, yard.VANILLA_UPDATE)
	T.eq(list(lanesOf(r, "berth1")[1].transportModes), yardShipLane())
	-- base's function missing: a line, no error
	local lines = {}
	env = {
		require = function(path)
			if path == "::/scripts/util.tl" then return { useFn = function() error("missing") end } end
			return require(path)
		end,
		log = { message = function(m) lines[#lines + 1] = m end },
	}
	s = resource(SCRIPT, env)
	s.updateFn({}, harbour(), nil, nil, 1)
	s.updateFn({}, harbour(), nil, nil, 1)
	T.eq(#lines, 1, "once per Lua state")
	T.truthy(lines[1]:find("^%[AgeOfMobility%] ship_rework: "), lines[1])
end)

T.test("yard.script: without util.useFn, base's script read by require (a table, or its data())", function()
	local MODULES = "::/stations/water/modules.script.lua"
	-- base's script as a required table
	local env
	env = {
		require = function(path)
			if path == "::/scripts/util.tl" then return { useFn = function() error("no loaderHelper") end } end
			if path == MODULES then return { mediumPier = { updateFn = basePier } } end
			return require(path)
		end,
		log = { message = function(m) error("no line expected: " .. m) end },
	}
	local s = resource(SCRIPT, env)
	local r = harbour()
	s.updateFn(resource(MODULE).updateScript.params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.eq(list(lanesOf(r, "berth1")[1].transportModes), yardShipLane())
	-- base's script defining data(), the game's way: the script's own data
	-- is put back afterwards
	env = {
		require = function(path)
			if path == "::/scripts/util.tl" then return { useFn = function() return nil end } end
			if path == MODULES then
				rawset(env, "data", function() return { mediumPier = { updateFn = basePier } } end)
				return true
			end
			return require(path)
		end,
		log = { message = function(m) error("no line expected: " .. m) end },
	}
	s = resource(SCRIPT, env)
	local own = rawget(env, "data")
	r = harbour()
	s.updateFn(resource(MODULE).updateScript.params, r, nil, nil, 1)
	r.terminateConstructionHook()
	T.eq(list(lanesOf(r, "berth1")[1].transportModes), yardShipLane())
	T.eq(rawget(env, "data"), own, "the script's data() restored")
end)

------------------------------------------------------------------------
-- names: AoM's own, nothing of the test mods
------------------------------------------------------------------------

T.test("files: AoM's names only, no trace of the test mods", function()
	-- the word spelt in two parts, so this file passes the same check
	local word = "pro" .. "be"
	for _, rel in ipairs({ MODULE, SCRIPT, "features/ship_rework/yard.lua" }) do
		local s = readFile(CONTENT .. rel):lower()
		T.truthy(not s:find(word, 1, true), rel .. " names a test mod")
	end
	T.truthy(MODULE:find("/aom_", 1, true), "the module carries the aom_ prefix")
end)
