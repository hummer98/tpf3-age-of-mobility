-- strawberries (D-20261117-09, prototype): the cargo file, the vehicle
-- models, the economy entry, the strawberry farm (a copy of vanilla's farm
-- with its paths wrapped), the placement rules, the game script's two
-- requests, the GUI quote and card, and severityRemove.
local T = ...

local f = T.feature("strawberries")
local defs = require "hummer_age_of_mobility::/features/strawberries/defs.lua"
local card = require "hummer_age_of_mobility::/features/strawberries/card.lua"
local fresh = require "hummer_age_of_mobility::/features/cargo_freshness/model.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local ID = "hummer_age_of_mobility"
local CONTENT = T.root .. "/content/"

local function exists(path)
	local fh = io.open(path, "rb")
	if fh then fh:close() end
	return fh ~= nil
end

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

local function has(list, v)
	for _, x in ipairs(list or {}) do if x == v then return true end end
	return false
end

-- os.time as the tests move it (the feature waits real seconds)
local realTime = os.time
local now = 2000000
os.time = function() return now end

------------------------------------------------------------------------
-- the cargo
------------------------------------------------------------------------

T.test("cargo: the shape of vanilla's fish, our category, 450 s, dearer than fish", function()
	local c = resource("cargos/strawberries/strawberries.cargo.lua")
	T.eq(c.name, registry.stringKey("strawberries", "cargo_name"), "name is the feature's string key")
	T.truthy(f.strings.cargo_name.ja == "いちご" and f.strings.cargo_name.en == "Strawberries")
	T.eq(c.category, defs.CATEGORY)
	T.eq(c.category, "strawberries")
	T.truthy(has(c.cargoClasses, "UNIVERSAL") and has(c.cargoClasses, "GOODS"), "cargo classes")
	T.eq(c.timeToDeliverInSeconds, 450, "half of meat's 900")
	T.truthy(fresh.isTarget(c.timeToDeliverInSeconds), "cargo_freshness takes it as perishable")
	T.eq(c.scriptRef.fileName, "::/economy/cargotype.script@incomeFactors.constantFn")
	T.truthy(c.scriptRef.params.initialPrice > 4 and c.scriptRef.params.finalPrice > 3.2, "above fish")
	T.eq(type(c.weightFactor), "number"); T.eq(type(c.order), "number"); T.eq(type(c.loadSpeedFactor), "number")
	T.eq(#c.color, 3)
	T.eq(c.icon, "strawberries.tga")
	T.truthy(exists(CONTENT .. "cargos/strawberries/strawberries@2x.tga"), "icon file")
end)

T.test("cargo: categoryList names every economy (else base's mod.script may hide it)", function()
	local c = resource("cargos/strawberries/strawberries.cargo.lua")
	for _, eco in ipairs({ "temperate.eco", "dry.eco", "tropic.eco", "subarctic.eco" }) do
		T.truthy(has(c.categoryList.categories, eco), eco)
	end
	-- the resource name the farm and defs use is this file's
	T.eq(defs.CARGO_FILE, "hummer_age_of_mobility::/cargos/strawberries/strawberries.cargo")
end)

T.test("models: vegetables' meshes from base, carrying strawberries, small and big", function()
	for _, size in ipairs({ { "small", "SMALL" }, { "big", "BIG" } }) do
		local m = resource("cargos/strawberries/strawberries_" .. size[1] .. ".mdl")
		local cm = m.metadata.cargoModel
		T.eq(table.concat(cm.cargoTypeSet.cargoTypesIncluded, ","), "strawberries.cargo", size[1])
		T.eq(cm.formats[1], size[2])
		for _, lod in ipairs(m.lods) do
			for _, ch in ipairs(lod.node.children) do
				T.truthy(ch.mesh:find("^::/cargos/vegetables/msh/vegetables_" .. size[1] .. "_lod%d%.msh$"), ch.mesh)
				for _, mat in ipairs(ch.materials) do T.truthy(mat:find("^::/cargos/shared/mat/"), mat) end
			end
		end
	end
end)

------------------------------------------------------------------------
-- the economy
------------------------------------------------------------------------

local function econ(raw, data)
	local w = T.mock.world()
	w.modParams = raw or {}
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w.applyModifiers("loadEconomy", "economy/temperate.eco.lua", data), w
end

T.test("economy: the category goes in (tier 3, commercial, no required industry); others kept", function()
	local data = econ(nil, { cargoCategories = { fish = { tier = 0, landUses = { "COMMERCIAL" } } } })
	local c = data.cargoCategories.strawberries
	T.eq(c.tier, 3); T.eq(c.landUses[1], "COMMERCIAL"); T.eq(#c.requiredIndustryTags, 0)
	T.eq(c.townConsumptionFactor, 0.5)
	T.eq(data.cargoCategories.fish.tier, 0)
	-- base's experience per item: 10 x 2^3
	T.eq(fresh.baseXp(10, c.tier), 80)
end)

T.test("economy: a town asks half as many strawberries as fish (D-20261210-11)", function()
	local c = defs.category()
	T.eq(c.townConsumptionFactor, 0.5)
	-- a fresh table each call: one economy's edits do not reach another's
	c.townConsumptionFactor = 9
	T.eq(defs.category().townConsumptionFactor, 0.5)
end)

T.test("economy: an entry already there is kept; no cargoCategories: made; off: nothing", function()
	local mine = { tier = 1 }
	local data = econ(nil, { cargoCategories = { strawberries = mine } })
	T.eq(data.cargoCategories.strawberries, mine)
	data = econ(nil, {})
	T.eq(data.cargoCategories.strawberries.tier, 3)
	data = econ({ strawberries = 1 }, { cargoCategories = {} })
	T.eq(data.cargoCategories.strawberries, nil, "off")
end)

------------------------------------------------------------------------
-- the farm
------------------------------------------------------------------------

local function farmCon()
	return resource("industries/strawberry_farm/strawberry_farm.con.lua", {
		require = function(path)
			T.eq(path, "::/industries/industryutil.lua")
			return { makeIndustryParams = function(stock, field) return { { key = "industrySize", stock = stock, field = field } } end }
		end,
	})
end

T.test("farm: an industry with no placementTag, making strawberries alone", function()
	local c = farmCon()
	T.eq(c.isIndustry, true)
	T.eq(c.placementTag, nil, "vanilla must never place it")
	local sl = c.updateScript.params.stockListConfig
	local outs = {}
	for _, s in ipairs(sl.stocks) do
		if s.type == "OUTPUT_STOCK" then outs[#outs + 1] = s.cargoType end
	end
	T.eq(table.concat(outs, ","), defs.CARGO_FILE)
	local made = {}
	for _, r in ipairs(sl.rules) do
		for cargo in pairs(r.output) do made[#made + 1] = cargo end
	end
	T.eq(table.concat(made, ","), defs.CARGO_FILE)
	T.eq(c.description.name, registry.stringKey("strawberries", "farm_name"))
	T.eq(c.description.description, registry.stringKey("strawberries", "farm_desc"))
	for _, eco in ipairs({ "temperate.eco", "dry.eco", "tropic.eco", "subarctic.eco" }) do
		T.truthy(has(c.categoryList.categories, eco), eco)
	end
	-- the farm's plots
	T.eq(c.updateScript.params.fieldConfig.type, "farm_field")
	T.eq(c.params[1].key, "industrySize")
	T.eq(c.menuCategory, nil, "not in the build menu: one on the map, AoM places it")
end)

T.test("farm: base's files named in full, the update script is this mod's wrapper, icons here", function()
	local c = farmCon()
	T.eq(c.updateScript.fileName, "hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.script@updateFn")
	T.truthy(exists(CONTENT .. "industries/strawberry_farm/strawberry_farm.script.lua"))
	T.eq(c.preProcessScript.fileName, "::/industries/farm/farm.script@preProcessFn")
	T.eq(c.createTemplateScript.fileName, "::/industries/farm/farm.script@createTemplateFn")
	T.eq(c.updateScript.params.miscConfig.groundTexture, "::/industries/farm/farm.gtex")
	T.eq(c.soundConfig.soundSet.name, "::/industries/farm/sound/farm.snd")
	T.eq(c.soundConfig.effects.select[1], "::/industries/farm/sound/selected_farm.wav")
	for _, k in ipairs({ "icon", "previewIcon", "lockedIcon" }) do
		local tga = c.description[k]:gsub("%.tga$", "@2x.tga")
		T.truthy(exists(CONTENT .. "industries/strawberry_farm/" .. tga), k .. " " .. tga)
	end
	-- defs knows the farm by this file
	T.eq(defs.FARM_FILE, "hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.con")
	T.truthy(defs.isFarm("hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.con"))
	T.truthy(not defs.isFarm("::/industries/farm/farm.con")); T.truthy(not defs.isFarm(nil))
end)

-- vanilla's farm pollution, copied from base build 40459,
-- content/industries/farm/farm/farm.con.lua lines 123-160 (D-20261211-02
-- (4)): 40459 lowered the boosted values (main 20/30 -> 15/20, field
-- 30/45 -> 22.5/30), and the strawberry farm follows vanilla's farm
local FARM_EMISSION_40459 = {
	main = { { 5.0, 10.0 }, { 5.0, 10.0 }, { 10.0, 15.0 }, { 15.0, 20.0 } },
	field = { { 1.0, 1.0 }, { 2.0, 15.0 }, { 4.0, 22.5 }, { 8.0, 30.0 } },
}
-- a copy of build 40459's base folder (the one holding content/) is the
-- maintainer's, not in this repository: its path in AOM_BASE_40459; with
-- it, the values above are read against that farm.con.lua as well
local BASE_40459 = os.getenv("AOM_BASE_40459")

local function sameEmission(got, want, label)
	for _, part in ipairs({ "main", "field" }) do
		T.eq(#got[part], #want[part], label .. " " .. part .. " states")
		for i, w in ipairs(want[part]) do
			T.eq(got[part][i].noise, w[1], label .. " " .. part .. "[" .. i .. "].noise")
			T.eq(got[part][i].pollution, w[2], label .. " " .. part .. "[" .. i .. "].pollution")
		end
	end
end

T.test("farm: emissions match vanilla's farm of build 40459, boosted states too", function()
	sameEmission(farmCon().updateScript.params.emissionConfig, FARM_EMISSION_40459, "strawberry farm")
	if BASE_40459 then
		local path = BASE_40459 .. "/content/industries/farm/farm/farm.con.lua"
		T.truthy(exists(path), "AOM_BASE_40459 holds no farm.con.lua: " .. path)
		local block = readFile(path):match("%-%-emission data start(.-)%-%-emission data end")
		T.truthy(block, "emission block in " .. path)
		local chunk = assert(load(block .. "\nreturn emissionConfig", "=farm40459", "t", {}))
		sameEmission(chunk(), FARM_EMISSION_40459, "base 40459 farm")
	end
end)

local function farmScript(useFn)
	return resource("industries/strawberry_farm/strawberry_farm.script.lua", {
		require = function(path)
			T.eq(path, "::/scripts/util.tl")
			return { useFn = useFn or function() error("no useFn") end }
		end,
	})
end

T.test("farm script: relative and base-rooted names point at base's farm; others left", function()
	local s = farmScript()
	local r = s._resource
	T.eq(r("farm_sm.mdl"), "::/industries/farm/farm_sm.mdl")
	T.eq(r("gtex/x.gtex"), "::/industries/farm/gtex/x.gtex")
	T.eq(r("a.mtl"), "::/industries/farm/a.mtl")
	T.eq(r("/industries/shared/stock_lane_1.mdl"), "::/industries/shared/stock_lane_1.mdl")
	T.eq(r("::/assets/x.mdl"), "::/assets/x.mdl")
	T.eq(r("other_mod::/x.mdl"), "other_mod::/x.mdl")
	T.eq(r("random_medium_tree_town.grp"), "random_medium_tree_town.grp")
	T.eq(r("lane_a_01"), "lane_a_01")
	T.eq(r(12), 12); T.eq(r(nil), nil)
end)

T.test("farm script: updateFn runs base's farm, fixes values and keys, again after the modules", function()
	local shared = { id = "f_particles.mdl" }
	local base = {
		models = { { id = "farm_sm.mdl" }, shared, shared },
		groups = { ["f_stock_grain_config.mdl"] = { 1 } },
		groundFaces = { { modes = { { key = "::/industries/farm/farm.gtex" } } } },
	}
	local asked, got = nil, nil
	local s = farmScript(function(ref)
		asked = ref
		return function(cap, params) got = { cap, params }; return base end
	end)
	local res = s.updateFn({ c = 1 }, { seed = 7 })
	T.eq(asked, "::/industries/farm/farm.script@updateFn")
	T.eq(got[1].c, 1); T.eq(got[2].seed, 7)
	T.eq(res.models[1].id, "::/industries/farm/farm_sm.mdl")
	T.eq(shared.id, "::/industries/farm/f_particles.mdl", "a shared table done once")
	T.eq(res.groups["f_stock_grain_config.mdl"], nil)
	T.eq(res.groups["::/industries/farm/f_stock_grain_config.mdl"][1], 1)
	T.eq(res.groundFaces[1].modes[1].key, "::/industries/farm/farm.gtex")
	-- a module's addition after updateFn, and base's own hook kept
	local hooked = false
	res = s._afterModules({ models = {}, terminateConstructionHook = function() hooked = true end })
	res.models[1] = { id = "pumpkin.mdl" }
	res.terminateConstructionHook()
	T.truthy(hooked)
	T.eq(res.models[1].id, "::/industries/farm/pumpkin.mdl")
	-- a cycle does not loop
	local a = {}; a.self = a; a.id = "x.mdl"
	s._normalize(a)
	T.eq(a.id, "::/industries/farm/x.mdl")
end)

------------------------------------------------------------------------
-- the pure rules
------------------------------------------------------------------------

T.test("needsWith: added to the commercial district; already there anywhere: unchanged", function()
	local out, added = defs.needsWith({ { 1 }, { 2, 3 }, { 4 } }, 9)
	T.truthy(added); T.eq(table.concat(out[2], ","), "2,3,9"); T.eq(out[1][1], 1); T.eq(out[3][1], 4)
	out, added = defs.needsWith({ {}, { 9 } }, 9)
	T.truthy(not added); T.eq(#out[3], 0)
	-- nil / empty needs
	out, added = defs.needsWith(nil, 9)
	T.truthy(added); T.eq(out[2][1], 9); T.eq(#out[1], 0)
end)

local TOWNS = {
	{ id = 1, x = 0, y = 0 },
	{ id = 2, x = 10000, y = 0 },
	{ id = 3, x = 0, y = 10000 },
}

T.test("check: one farm only; not in a demanding town's area; not within the distance", function()
	local demand = { [1] = true }
	-- town 2's area, 9 km from town 1: fine
	T.eq(defs.check({ x = 9000, y = 0 }, TOWNS, demand, 0, 2000), true)
	-- a farm already
	local ok, why = defs.check({ x = 9000, y = 0 }, TOWNS, demand, 1, 2000)
	T.eq(ok, false); T.eq(why, "one_only")
	-- town 1's area (nearest centre: the Voronoi cell)
	local town
	ok, why, town = defs.check({ x = 4000, y = 1000 }, TOWNS, demand, 0, 2000)
	T.eq(why, "demand_area"); T.eq(town, 1)
	-- town 2's area but within 6 km of town 1's centre
	ok, why, town = defs.check({ x = 5500, y = 0 }, TOWNS, demand, 0, 6000)
	T.eq(why, "too_close"); T.eq(town, 1)
	-- the same spot with 5 km: allowed
	T.eq(defs.check({ x = 5500, y = 0 }, TOWNS, demand, 0, 5000), true)
	-- no demanding town: anywhere
	T.eq(defs.check({ x = 1, y = 1 }, TOWNS, {}, 0, 2000), true)
	-- a spot that could not be read
	ok, why = defs.check({ x = nil }, TOWNS, demand, 0, 2000)
	T.eq(why, "no_spot")
	-- a demanding town without a position: refused (unknown is not far)
	ok, why = defs.check({ x = 1, y = 1 }, { { id = 1 }, { id = 2, x = 0, y = 0 } }, { [1] = true }, 0, 2000)
	T.eq(why, "unknown_town")
	-- the engine's area wins over the nearest centre
	ok, why = defs.check({ x = 9000, y = 0 }, TOWNS, demand, 0, 2000, 1)
	T.eq(why, "demand_area")
	T.eq(defs.check({ x = 4000, y = 0 }, TOWNS, demand, 0, 2000, 2), true)
end)

T.test("demandAllowed: no farm in the town's area nor within the distance", function()
	T.eq(defs.demandAllowed(TOWNS[1], TOWNS, {}, 2000), true)
	-- a farm in town 2's area, 9 km from town 1
	local farm = { id = 900, x = 9000, y = 0 }
	T.eq(defs.demandAllowed(TOWNS[1], TOWNS, { farm }, 2000), true)
	local ok, why, which = defs.demandAllowed(TOWNS[2], TOWNS, { farm }, 2000)
	T.eq(ok, false); T.eq(why, "demand_area"); T.eq(which, 900)
	ok, why = defs.demandAllowed(TOWNS[1], TOWNS, { farm }, 9500)
	T.eq(why, "too_close")
	-- the engine's area of the farm wins
	ok, why = defs.demandAllowed(TOWNS[1], TOWNS, { { id = 900, x = 9000, y = 0, cell = 1 } }, 2000)
	T.eq(why, "demand_area")
	-- a farm without a position: nothing to measure; a town without one: refused
	T.eq(defs.demandAllowed(TOWNS[1], TOWNS, { { id = 1 } }, 2000), true)
	ok, why = defs.demandAllowed({ id = 7 }, TOWNS, { farm }, 2000)
	T.eq(why, "unknown_town")
end)

T.test("cellOf / spotTowns: nearest centre; non-demanding towns, farthest first", function()
	local t, d = defs.cellOf({ x = 9000, y = 1000 }, TOWNS)
	T.eq(t.id, 2); T.near(d, math.sqrt(1000 * 1000 + 1000 * 1000), 1e-6)
	T.eq(defs.cellOf({ x = 0, y = 0 }, {}), nil)
	local list = defs.spotTowns({ { id = 1, x = 0, y = 0 }, { id = 2, x = 3000, y = 0 }, { id = 3, x = 9000, y = 0 } }, { [1] = true })
	T.eq(#list, 2); T.eq(list[1].id, 3); T.eq(list[2].id, 2)
	list = defs.spotTowns(TOWNS, {})
	T.eq(list[1].id, 1); T.eq(#list, 3)
end)

------------------------------------------------------------------------
-- the game script
------------------------------------------------------------------------

local CARGO_ID = 42
local FARM = "hummer_age_of_mobility::/industries/strawberry_farm/strawberry_farm.con"

-- towns 50 (0, 0), 51 (10 km east, or opts.town51x) and 52 (20 km east); the spawn
-- proposal's spot at w.spot; commands do what they ask (w.buildWorks)
local function game(opts)
	opts = opts or {}
	local w = T.mock.world()
	w.modParams = opts.modParams or {}
	local function town(id, x, y, needs)
		w.add(id, "TOWN", { cargoNeeds = T.mock.userdata(needs or { T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ 7, 1 }) }), T.mock.userdata({}) }) })
		w.components[id].BOUNDING_VOLUME = { bbox = { min = { x = x - 100, y = y - 100 }, max = { x = x + 100, y = y + 100 } } }
	end
	town(50, 0, 0, opts.needs50)
	town(51, opts.town51x or 10000, 0)
	town(52, 20000, 0)
	w.spot = opts.spot or { 15000, 500 }
	w.asked, w.firstMonth = {}, math.floor(w.gameTime / 100)
	-- people capacities per town (the size): 52 the biggest by default
	w.sizes = opts.sizes or { [50] = { 100, 50, 50 }, [51] = { 50, 10, 10 }, [52] = { 300, 100, 100 } }
	api.engine.system.townBuildingSystem.getTown2personCapacitiesMap = function()
		local out = {}
		for t, c in pairs(w.sizes) do out[t] = T.mock.userdata(c) end
		return out
	end
	w.buildWorks = opts.buildWorks ~= false
	w.nextId = 1000
	api.res.cargoTypeRep = {
		getAll = function() return { [7] = "vegetables.cargo", [CARGO_ID] = "strawberries.cargo" } end,
		get = function(id) return { category = id == CARGO_ID and "strawberries" or "vegetables" } end,
	}
	api.type.SimpleProposal = {
		-- as the engine's: an element written into the list is lost (in
		-- game "build done" with 0 entities); only a whole list assigned
		-- counts
		new = function() return { constructionsToAdd = setmetatable({}, { __newindex = function() end }) } end,
		ConstructionEntity = { new = function() return {} end },
	}
	api.engine.util.proposal = {
		makeIndustrySpawnProposal = function(tag, t)
			w.spawnAsked = { tag, t }
			-- every call with the game month it came in (draws)
			w.asked[#w.asked + 1] = { town = t, month = math.floor(w.gameTime / 100) }
			if w.spawnFails then return nil end
			-- w.spots[town]: a spot of its own per town, else w.spot
			local sp = w.spots and w.spots[t] or w.spot
			local transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, sp[1], sp[2], 0, 1 }
			-- a Proposal: its constructions are toAdd (type.d.tl), not
			-- SimpleProposal's constructionsToAdd
			return { toAdd = T.mock.userdata({ { transf = transf, construction = { params = { seed = 5, industrySize = 2 } } } }) }
		end,
	}
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	-- the engine's town area of a point: w.closest(x, y) when set
	api.engine.util.town = { getClosestTown = function(p)
		if not w.closest then error("not here") end
		return w.closest(p.x, p.y)
	end }
	w.builds = {}
	api.cmd.makeWorldBuildProposalCmd = function(p, ctx, ignore, player)
		local c = { kind = "build", p = p, ignore = ignore, player = player }
		w.builds[#w.builds + 1] = c
		if w.buildWorks then
			local ce = p.constructionsToAdd and p.constructionsToAdd[1] or p.toAdd[1]
			local ind, con = w.nextId, w.nextId + 1
			w.nextId = w.nextId + 2
			w.add(ind, "INDUSTRY", { construction = con })
			w.add(con, "CONSTRUCTION", { fileName = ce.fileName, transf = ce.transf })
		end
		return c
	end
	-- the command's callback with w.answer = { res, success } when set
	api.cmd.sendCommand = function(c, cb)
		w.sent[#w.sent + 1] = c
		c.cb = cb
		if cb and w.answer then cb(w.answer[1], w.answer[2], w.answer[3]) end
	end
	api.cmd.makeTownUpdateCargoNeedsCmd = function(t, needs, all)
		if w.needsWork ~= false then
			local d = {}
			for k, list in ipairs(needs) do
				local pairsList = {}
				for i, id in ipairs(list) do pairsList[i] = T.mock.userdata({ id, 1 }) end
				d[k] = T.mock.userdata(pairsList)
			end
			w.components[t].TOWN.cargoNeeds = T.mock.userdata(d)
		end
		return { kind = "needs", town = t, needs = needs, all = all }
	end
	-- the hand requests are tests (dev_tests): on here unless w.devTests
	-- is false, as they were before the switch
	local function worker()
		if w.devTests ~= false and type(w.modParams) == "table" and w.modParams.dev_tests == nil then w.modParams.dev_tests = 2 end
		return T.worker({ "strawberries", "dev_tests" }, w)
	end
	w.tick = function()
		now = now + 1
		worker().update(nil, w.state, 1)
	end
	w.event = function(name, p)
		return worker().handleEvent(nil, w.state, "", ID, name, p)
	end
	w.gui = function(name, p)
		return worker().guiHandleEvent(nil, w.state, w.guiState, "", ID, name, p)
	end
	w.kinds = function(kind)
		local out = {}
		for _, c in ipairs(w.sent) do if c.kind == kind then out[#out + 1] = c end end
		return out
	end
	return w
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.strawberries or {}
end

T.test("demand: the event only queues; update sends the needs with strawberries added, then sees it", function()
	local w = game()
	w.event(card.EV_DEMAND, { town = 50 })
	T.eq(#w.sent, 0, "nothing sent from the event")
	w.tick()
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1)
	T.eq(cmds[1].town, 50); T.eq(cmds[1].all, true)
	T.eq(table.concat(cmds[1].needs[2], ","), "7," .. CARGO_ID)
	T.eq(#cmds[1].needs[1], 0); T.eq(#cmds[1].needs[3], 0)
	T.truthy(slice(w).busy, "waits to see it")
	w.tick()
	T.eq(slice(w).busy, nil)
	T.eq(w.logsWith("now demands strawberries"), 1)
	-- again: already there, no command
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.eq(#w.kinds("needs"), 1)
	T.eq(w.logsWith("already demands"), 1)
end)

T.test("demand: not a town, cargo type missing, a town that never takes it", function()
	local w = game()
	w.event(card.EV_DEMAND, { town = 999 })
	w.tick()
	T.eq(#w.kinds("needs"), 0); T.eq(w.logsWith("is not a town"), 1)
	w = game()
	api.res.cargoTypeRep.getAll = function() return { [7] = "vegetables.cargo" } end
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.eq(#w.kinds("needs"), 0); T.eq(w.logsWith("cargo type was not found"), 1)
	w = game()
	w.needsWork = false
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	for _ = 1, 31 do w.tick() end
	T.eq(w.logsWith("still does not demand"), 1)
	T.eq(slice(w).busy, nil)
end)

T.test("place: vanilla's farm spot, built as the strawberry farm by nobody; the result logged", function()
	local w = game()
	w.event(card.EV_PLACE, { town = 52 })
	w.tick()
	T.eq(w.spawnAsked[1], "farm"); T.eq(w.spawnAsked[2], 52)
	T.eq(#w.builds, 1)
	local ce = w.builds[1].p.constructionsToAdd[1]
	T.eq(ce.fileName, FARM)
	T.eq(ce.playerEntity, -1)
	T.eq(ce.params.seed, 5); T.eq(ce.params.industrySize, 2)
	T.eq(ce.autoFillSlots, true, "no modules in the spawn params: filled as a new farm")
	T.eq(ce.transf[13], 15000)
	T.eq(w.builds[1].ignore, false); T.eq(w.builds[1].player, false)
	w.tick()
	T.eq(slice(w).busy, nil)
	T.eq(w.logsWith("farm built near"), 1)
	-- a second one: refused, one on the map
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 1)
	T.eq(w.logsWith("one_only"), 1)
end)

T.test("place: refused in a demanding town's area and within the distance; allowed farther", function()
	-- town 50 demands strawberries
	local needs = { T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) }
	-- spot in town 50's area
	local w = game({ needs50 = needs, spot = { 3000, 0 } })
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 0); T.eq(w.logsWith("demand_area"), 1)
	-- town 51's area, 6 km from town 50, with 2 km: allowed
	w = game({ needs50 = needs, spot = { 6000, 0 } })
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 1)
	-- town 51 at 6 km: its area starts at 3 km; a spot there 3.5 km from
	-- town 50 is too close with 6 km (the setting's 4th value)
	w = game({ needs50 = needs, town51x = 6000, spot = { 3500, 0 }, modParams = { strawberries__min_km = 4 } })
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 0); T.eq(w.logsWith("too_close"), 1)
end)

T.test("place: the engine's answer is logged, done or refused with its errors", function()
	local w = game({ buildWorks = false })
	w.answer = { { resultProposalData = { errorState = { critical = true, messages = T.mock.userdata({ "Collision", "Too steep" }), warnings = T.mock.userdata({}) },
		collisionInfo = { collisionEntities = T.mock.userdata({ {}, {} }) }, costs = 1234 }, resultEntities = T.mock.userdata({}) }, false }
	w.event(card.EV_PLACE, { town = 52 })
	w.tick()
	T.eq(w.logsWith("place: build REFUSED (simple near e52"), 1)
	T.eq(w.logsWith("critical true, errors Collision | Too steep, warnings -, collisions 2, cost 1234"), 1)
	-- done; an answer without data still makes a line
	w = game()
	w.answer = { { resultEntities = T.mock.userdata({ 1, 2 }) }, true }
	w.event(card.EV_PLACE, { town = 52 })
	w.tick()
	T.eq(w.logsWith("place: build done (simple near e52"), 1)
	T.eq(w.logsWith("entities 2, critical nil, errors -"), 1)
	-- the entities from the callback's third argument when the data has none
	w = game()
	w.answer = { {}, true, T.mock.userdata({ 7, 8, 9 }) }
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(w.logsWith("entities 3,"), 1)
	w = game()
	w.answer = { nil, false }
	w.event(card.EV_PLACE, { town = 52 })
	w.tick()
	T.eq(w.logsWith("place: build REFUSED"), 1)
end)

T.test("place modes: simple_ignore ignores errors; vanilla sends vanilla's proposal; swap is gone", function()
	local w = game()
	w.event(card.EV_PLACE, { town = 52, mode = "simple_ignore" })
	w.tick()
	T.eq(w.builds[1].ignore, true)
	T.eq(w.builds[1].p.constructionsToAdd[1].fileName, FARM)
	w = game({ buildWorks = false })
	w.event(card.EV_PLACE, { town = 52, mode = "vanilla" })
	w.tick()
	T.eq(w.builds[1].p.toAdd[1].fileName, nil, "left as vanilla made it")
	-- an unknown mode (swap included): the default
	w = game()
	w.event(card.EV_PLACE, { town = 52, mode = "swap" })
	w.tick()
	T.eq(w.builds[1].ignore, false); T.truthy(w.builds[1].p.constructionsToAdd)
end)

T.test("place: the engine's town area is used when it answers", function()
	local needs = { T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) }
	-- 6 km east: the nearest centre is 51, but the engine says 50's area
	local w = game({ needs50 = needs, spot = { 6000, 0 } })
	w.closest = function() return 50 end
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 0); T.eq(w.logsWith("demand_area"), 1)
end)

T.test("demand: refused for a town with the farm in its area or within the distance", function()
	local w = game({ spot = { 15000, 500 } })
	w.event(card.EV_PLACE, { town = 52 })
	w.tick(); w.tick()
	T.eq(w.logsWith("farm built near"), 1)
	-- the farm at 15 km is in town 51's area (nearer 10 km than 20 km)
	w.event(card.EV_DEMAND, { town = 51 })
	w.tick()
	T.eq(#w.kinds("needs"), 0); T.eq(w.logsWith("refused (demand_area"), 1)
	-- town 50, 15 km away: fine with 4 km (the default)
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.eq(#w.kinds("needs"), 1)
	-- town 51 at 8 km, the farm at 4.5 km: in 51's area, 4.5 km from town
	-- 50's centre; with 6 km (the 4th value) town 50 is refused
	local w2 = game({ town51x = 8000, spot = { 4500, 0 }, modParams = { strawberries__min_km = 4 } })
	w2.event(card.EV_PLACE, { town = 51 })
	w2.tick(); w2.tick()
	T.eq(w2.logsWith("farm built near"), 1)
	w2.event(card.EV_DEMAND, { town = 50 })
	w2.tick()
	T.eq(#w2.kinds("needs"), 0); T.eq(w2.logsWith("refused (too_close"), 1)
end)

T.test("place: no spot from vanilla, a build refused by the game", function()
	local w = game()
	w.spawnFails = true
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 0); T.eq(w.logsWith("vanilla found no spot"), 1)
	w = game({ buildWorks = false })
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 1)
	for _ = 1, 31 do w.tick() end
	T.eq(w.logsWith("no new farm after"), 1)
	T.eq(slice(w).busy, nil)
end)

T.test("queue: one request per town and kind; nothing between a build's pre and post", function()
	local w = game()
	w.event(card.EV_DEMAND, { town = 50 })
	w.event(card.EV_DEMAND, { town = 50 })
	T.eq(#slice(w).queue, 1, "the same request once")
	w.event("onPreBuildProposal", {})
	w.tick()
	T.eq(#w.sent, 0, "held during a build")
	-- a place request's own event is held too
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(#w.sent, 0); T.eq(#slice(w).queue, 2)
	w.event("onPostBuildProposal", {})
	w.tick()
	T.eq(#w.kinds("needs"), 1)
	-- bad params are ignored
	w.event(card.EV_PLACE, { town = "x" })
	w.event(card.EV_PLACE, nil)
	T.eq(#(slice(w).queue or {}), 1)
end)

T.test("place: starts in its own event (a callback is allowed there), or waits for the one before", function()
	local w = game()
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(#w.builds, 1, "built from the event, before any update")
	T.truthy(w.kinds("build")[1].cb, "with a callback")
	-- a request in progress: the next waits in the queue for the update
	w = game({ buildWorks = false })
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.truthy(slice(w).busy)
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(#w.builds, 0)
	T.eq(slice(w).queue[1].k, "place")
end)

T.test("place: where a callback is refused, the build goes without one", function()
	local w = game()
	local send = api.cmd.sendCommand
	api.cmd.sendCommand = function(c, cb)
		if cb then error("Callbacks are currently disallowed") end
		return send(c)
	end
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(#w.builds, 1)
	T.eq(w.logsWith("no callback here"), 1)
	w.tick()
	T.eq(w.logsWith("farm built near"), 1)
	-- another error is not taken for that: not sent
	w = game()
	api.cmd.sendCommand = function() error("boom", 0) end
	w.event(card.EV_PLACE, { town = 52 })
	T.eq(w.logsWith("build not sent: boom"), 1)
end)

T.test("off: no requests taken, no quote", function()
	local w = game({ modParams = { strawberries = 1 } })
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.eq(#w.sent, 0)
	T.eq(w.gui(card.EV_QUOTE, { town = 50 }), nil)
end)

------------------------------------------------------------------------
-- GUI
------------------------------------------------------------------------

local function builtin()
	local b = { type = { Orientation = { Horizontal = "h", Vertical = "v" } } }
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

local function flat(node, out)
	out = out or { texts = {}, buttons = {} }
	if type(node) ~= "table" then return out end
	if node.w == "TextView" then out.texts[#out.texts + 1] = node.text end
	if node.w == "Button" then out.buttons[#out.buttons + 1] = node end
	for _, k in ipairs({ "content", "layout" }) do flat(node[k], out) end
	for _, c in ipairs(node.children or {}) do flat(c, out) end
	return out
end

T.test("dev_tests off (the default): place and demand refused with one line each, no card", function()
	require("hummer_age_of_mobility::/features/dev_tests/switch.lua")._reset()
	local w = game({ modParams = { strawberries__dev_card = 2 } })
	w.devTests = false
	w.event(card.EV_PLACE, { town = 52 })
	w.event(card.EV_DEMAND, { town = 50 })
	w.event(card.EV_DEMAND, { town = 51 })
	w.tick(); w.tick()
	T.eq(#w.sent, 0, "nothing built, no demand")
	T.eq(w.logsWith("dev_tests: strawberries.place ignored: the development test tools are off"), 1)
	T.eq(w.logsWith("dev_tests: strawberries.demand ignored"), 1, "one line per event")
	T.eq(w.gui(card.EV_QUOTE, { town = 50 }), nil, "no card with dev_card on alone")
	-- on: the same requests are taken
	w.devTests = nil
	w.event(card.EV_DEMAND, { town = 50 })
	w.tick()
	T.truthy(#w.sent > 0)
	T.truthy(w.gui(card.EV_QUOTE, { town = 50 }))
end)

T.test("quote and card: none unless the developer setting is on", function()
	local w = game()
	T.eq(w.gui(card.EV_QUOTE, { town = 50 }), nil, "players see no card")
	w = game({ modParams = { strawberries__dev_card = 2 } })
	T.truthy(w.gui(card.EV_QUOTE, { town = 50 }))
end)

T.test("quote and card: demand or not, farms on the map, two buttons then one", function()
	local w = game({ modParams = { strawberries__dev_card = 2 } })
	local q = w.gui(card.EV_QUOTE, { town = 50 })
	T.eq(q.entity, 50); T.eq(q.cargo, CARGO_ID); T.eq(q.has, false); T.eq(q.farms, 0)
	T.eq(w.gui(card.EV_QUOTE, { town = 999 }), nil)
	local tree = card.build(builtin(), q, false, {})
	T.eq(tree.w, "BoxLayout", "a layout at the root")
	local got = flat(tree)
	T.eq(#got.buttons, 2)
	T.truthy(got.texts[#got.texts - 2]:find("0", 1, true))
	got = flat(card.build(builtin(), { has = true, farms = 0, t = {} }, true, {}))
	T.eq(#got.buttons, 1, "no demand button when the town has it")
	T.eq(got.texts[#got.texts - 1], "place_button")
	T.eq(got.texts[#got.texts], "sent")
	got = flat(card.build(builtin(), { has = false, farms = 1, t = {} }, false, {}))
	T.eq(#got.buttons, 1, "no place button with a farm on the map")
	T.eq(got.texts[#got.texts], "demand_button")
	T.eq(card.build(builtin(), nil), nil)
	T.truthy(card.forTown({ town = 50 }, 50)); T.truthy(not card.forTown({ town = 51 }, 50)); T.truthy(not card.forTown(nil, 50))
end)

T.test("plugin: in the town window; mount asks; a click and a react event send after the click", function()
	local w = game({ modParams = { strawberries__dev_card = 2 } })
	local R = { plugins = {}, joins = {}, mounts = {}, events = {}, states = {} }
	R.RegisterPluginRecipe = function(ext, name, fn)
		R.plugins[name] = { ext = ext, fn = fn }
		return name
	end
	R.useState = function(init)
		R.n = R.n + 1
		local key = R.n
		if R.states[key] == nil then R.states[key] = { v = init } end
		local cell = R.states[key]
		return { old = function() return cell.v end, set = function(_, x) cell.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.events[name] = fn end
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = builtin()
	w.modules["/gui/entity_window/town/town_eow.script.tl"] = { TownEowExtensionPoint = "TEOW" }
	api.gui = { fireGuiScriptEvent = function(id, name, p) T.eq(id, ID); return w.gui(name, p) end }
	local res = resource("features/strawberries/town.res.lua")
	T.eq(res.type, "react-plugin ::TownEowExtensionPoint")
	local ref = res.data.filePath
	T.eq(T.mock.useFn(ref), "AoM_StrawberriesTown")
	T.eq(R.plugins.AoM_StrawberriesTown.ext, "TEOW")
	local function render(params)
		R.n, R.mounts = 0, {}
		return R.plugins.AoM_StrawberriesTown.fn({ is_react_ref_info = true }, params)
	end
	T.eq(#flat(render({ entityId = 50 })).buttons, 0)
	for _, m in ipairs(R.mounts) do m() end
	local got = flat(render({ entityId = 50 }))
	T.eq(#got.buttons, 2)
	got.buttons[2].onClick()
	T.eq(#w.sent, 0, "sent after the click")
	for _, j in ipairs(R.joins) do j() end
	T.eq(w.sent[1].name, card.EV_DEMAND); T.eq(w.sent[1].p.town, 50); T.eq(w.sent[1].id, ID)
	-- react events for this town only
	R.joins = {}
	render({ entityId = 50 })
	R.events[card.EV_PLACE](nil, { town = 51 })
	T.eq(#R.joins, 0)
	R.events[card.EV_PLACE](nil, { town = 50 })
	for _, j in ipairs(R.joins) do j() end
	T.eq(w.sent[2].name, card.EV_PLACE)
end)

T.test("strings: every text has ja and en; the event names match the feature's", function()
	for k, v in pairs(f.strings) do
		T.truthy(type(v.ja) == "string" and v.ja ~= "" and type(v.en) == "string" and v.en ~= "", k)
	end
	for _, ev in ipairs({ card.EV_PLACE, card.EV_DEMAND, card.EV_QUOTE }) do
		T.truthy(has(f.gameScript.events, ev), ev)
	end
end)

T.test("mod.json: severityRemove is Critical (a save with the cargo needs the mod)", function()
	local mj = readFile(T.root .. "/mod.json")
	T.truthy(mj:find('"severityRemove": "Critical"', 1, true), "Critical")
	local G = dofile(T.root .. "/tools/generate.lua")
	T.truthy(table.concat(G.META.ja.notes, "\n"):find("いちご", 1, true), "ja note")
	T.truthy(table.concat(G.META.en.notes, "\n"):find("strawberries", 1, true), "en note")
end)

------------------------------------------------------------------------
-- the monthly look
------------------------------------------------------------------------

T.test("defs: START_YEAR 1910 (rail 80 km/h freight); needsWithout; pickDemandTown; farmTowns", function()
	T.eq(defs.START_YEAR, 1910)
	local out, removed = defs.needsWithout({ { 1 }, { 9, 2 }, { 9 } }, 9)
	T.truthy(removed); T.eq(table.concat(out[2], ","), "2"); T.eq(#out[3], 0)
	out, removed = defs.needsWithout(nil, 9)
	T.truthy(not removed); T.eq(#out[1], 0)
	local towns = { { id = 1, x = 0, y = 0, size = 10 }, { id = 2, x = 10000, y = 0, size = 50 }, { id = 3, x = 20000, y = 0, size = 30 } }
	T.eq(defs.pickDemandTown(towns, {}, 2000).id, 2, "the biggest")
	-- a farm in town 2's area: the next biggest the rules allow
	T.eq(defs.pickDemandTown(towns, { { id = 9, x = 9000, y = 0 } }, 2000).id, 3)
	-- ties by id; none allowed: nil
	T.eq(defs.pickDemandTown({ { id = 5, x = 0, y = 0, size = 1 }, { id = 4, x = 9000, y = 0, size = 1 } }, {}, 2000).id, 4)
	T.eq(defs.pickDemandTown({ { id = 1, x = 0, y = 0 } }, { { id = 9, x = 100, y = 0 } }, 2000), nil)
	-- farm towns: not demanding, at least minMetres away, nearest first
	local list = defs.farmTowns(towns, { [2] = true }, 2000)
	T.eq(#list, 2); T.eq(list[1].away, 10000)
	list = defs.farmTowns({ { id = 1, x = 0, y = 0 }, { id = 2, x = 1500, y = 0 }, { id = 3, x = 6000, y = 0 }, { id = 4, x = -4000, y = 0 } }, { [1] = true }, 2000)
	T.eq(list[1].id, 4); T.eq(list[2].id, 3); T.eq(#list, 2, "town 2 is too close")
	T.eq(#defs.farmTowns(towns, {}, 2000), 0, "no demanding town: nowhere yet")
end)

local function month(w)
	w.gameTime = w.gameTime + 100
	w.tick()
end

-- the towns vanilla was asked for a spot near, by the month (1: the first
-- after the start): "1:51 2:52,53"
local function draws(w)
	local out, last = {}, nil
	for _, d in ipairs(w.asked) do
		if d.month == last then out[#out] = out[#out] .. "," .. d.town
		else out[#out + 1] = (d.month - w.firstMonth) .. ":" .. d.town end
		last = d.month
	end
	return table.concat(out, " ")
end

T.test("monthly: nothing before 1910; in 1910 the farm first (near the next town), then the biggest town's demand", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1909
	month(w)
	T.eq(#w.sent, 0)
	w.year = 1910
	month(w)
	-- the farm near town 51 (the nearest other town to 52, 10 km); no demand yet
	T.eq(#w.builds, 1); T.eq(w.spawnAsked[2], 51)
	T.eq(w.builds[1].p.constructionsToAdd[1].fileName, FARM)
	T.eq(#w.kinds("needs"), 0, "no demand before the farm stands")
	T.eq(slice(w).auto.pending, 52)
	-- seen built: the demand for 52, and one notice naming both towns
	w.tick()
	local needs = w.kinds("needs")
	T.eq(#needs, 1); T.eq(needs[1].town, 52); T.eq(table.concat(needs[1].needs[2], ","), "7," .. CARGO_ID)
	local ev = {}
	for _, c in ipairs(w.kinds("event")) do if c.id == "Notifications" then ev[#ev + 1] = c end end
	T.eq(#ev, 1)
	T.eq(ev[1].p.type, "hummer_age_of_mobility::/features/strawberries/notice.script")
	T.eq(ev[1].p.params.kind, "born"); T.eq(ev[1].p.params.demand, "e52"); T.eq(ev[1].p.params.near, "e51")
	-- the kind as params.param: UI Overhaul's notification ridge groups by type + param
	T.eq(ev[1].p.params.param, "born")
	local build = T.mock.useFn("hummer_age_of_mobility::/features/strawberries/notice.script@build")
	local bare = { kind = "born", demand = "e52", near = "e51" }
	T.eq(build(ev[1].p.params, "ja").description, build(bare, "ja").description, "the text does not change")
	T.eq(slice(w).auto.announced, true); T.eq(slice(w).auto.pending, nil)
	-- next months: nothing more
	month(w); month(w)
	T.eq(#w.kinds("needs"), 1); T.eq(#w.builds, 1)
end)

T.test("monthly: a spot inside the chosen town's reach is refused while one far enough may come", function()
	-- town 51 at 3 km; town 50 the biggest; the spawn spot near 51 lies
	-- 1.6 km from town 50's centre, in town 52's area as well (no fallback:
	-- that spot is short of the distance; town 52 is past it)
	local w = game({ town51x = 3000, spot = { 1600, 0 }, sizes = { [50] = { 900 }, [51] = { 1 }, [52] = { 1 } } })
	-- vanilla gives a spot near 52 only next month: none this month
	w.spawnFails = true
	w.year = 1920
	month(w)
	T.eq(#w.kinds("needs"), 0, "no farm: no demand")
	T.eq(#w.builds, 0)
	T.eq(w.logsWith("vanilla found no spot"), 1, "only town 52 (20 km) is past 4 km: no fallback for a missing spot")
	T.eq(w.logsWith("the farthest of"), 0)
	T.eq(w.logsWith("no spot for the farm this month"), 1)
	-- town 52 was a candidate: no "why" list then
	T.eq(w.logsWith("no town at least"), 0)
	-- next month: tried again; the farm stands, then town 50's demand
	w.spawnFails = false
	w.spot = { 15000, 3000 }
	month(w)
	T.eq(#w.builds, 1)
	w.tick()
	T.eq(w.kinds("needs")[1].town, 50)
	T.eq(slice(w).auto.farmM, 4000, "placed with the setting")
end)

T.test("monthly: a demand against the rules is taken off; the notice names a demand made by hand", function()
	local n52 = { T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) }
	local w = game({ spot = { 11000, 0 } })
	w.components[52].TOWN.cargoNeeds = T.mock.userdata(n52)
	w.year = 1950
	month(w)
	-- 52 already demands: no new demand, the farm placed, the notice names 52
	T.eq(#w.kinds("needs"), 0)
	w.tick()
	T.eq(w.logsWith("notice born: demand e52, farm near e51"), 1)
	-- vanilla gives town 51 (the farm's area) the demand: taken off
	w.components[51].TOWN.cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ 7, 1 }), T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) })
	month(w)
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1); T.eq(cmds[1].town, 51); T.eq(table.concat(cmds[1].needs[2], ","), "7")
	T.eq(w.logsWith("demand taken off e51"), 1)
end)

T.test("monthly: a closed farm is placed again elsewhere, with the moved notice", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w)
	w.tick()
	local farm = slice(w).auto.farm
	T.truthy(farm)
	-- vanilla closes it
	local con = w.components[farm].INDUSTRY.construction
	w.entities[farm], w.byType.INDUSTRY[farm] = nil, nil
	w.entities[con] = nil
	month(w)
	T.eq(#w.builds, 2)
	T.eq(w.spawnAsked[2], 50, "not near town 51 again: the next town")
	w.tick()
	T.eq(w.logsWith("notice moved"), 1)
	T.eq(#w.kinds("needs"), 1, "the standing demand kept, not sent again")
	T.eq(w.logsWith("notice demand"), 0)
end)

T.test("monthly: a farm placed again with no demand left: the demand given, one notice only", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w); w.tick()
	local farm = slice(w).auto.farm
	w.entities[farm], w.byType.INDUSTRY[farm] = nil, nil
	-- the demand gone as well
	w.components[52].TOWN.cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata({}), T.mock.userdata({}) })
	month(w)
	T.eq(#w.kinds("needs"), 1, "no demand before the new farm stands")
	w.tick()
	T.eq(#w.kinds("needs"), 2)
	T.eq(w.logsWith("notice moved"), 1)
	T.eq(w.logsWith("notice demand"), 0, "the moved notice is the one")
end)

T.test("monthly: every farm counts when choosing the demand town", function()
	-- two farms by hand: one in town 52's area, one in town 50's area
	local w = game({ spot = { 11000, 0 } })
	w.add(7000, "INDUSTRY", { construction = 7001 })
	w.add(7001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 19500, 0, 0, 1 } })
	w.add(7002, "INDUSTRY", { construction = 7003 })
	w.add(7003, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 500, 0, 0, 1 } })
	w.year = 1910
	month(w)
	-- 52 (the biggest) and 50 each have a farm in their area: 51 it is
	T.eq(w.kinds("needs")[1].town, 51)
	T.eq(#w.builds, 0)
end)

T.test("monthly: the farm is sent from the update without a callback (never twice)", function()
	local w = game({ spot = { 11000, 0 } })
	local tried = 0
	local send = api.cmd.sendCommand
	api.cmd.sendCommand = function(c, cb)
		if cb then tried = tried + 1; error("Callbacks are currently disallowed") end
		return send(c)
	end
	w.year = 1910
	month(w)
	T.eq(tried, 0, "no callback tried from the update")
	T.eq(#w.builds, 1)
	T.eq(w.logsWith("from the update without a callback"), 1)
end)

T.test("monthly: held between a build's pre and post from 1910 on (the pre is recorded then)", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	w.event("onPreBuildProposal", {})
	T.truthy(slice(w).inBuild, "recorded although nothing waits")
	month(w)
	T.eq(#w.sent, 0)
	w.event("onPostBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 1, "the farm, after the post event")
	w.tick()
	T.eq(#w.kinds("needs"), 1)
	-- before 1910 a player's build costs no state write
	w = game()
	w.year = 1905
	w.event("onPreBuildProposal", {})
	T.eq(slice(w).inBuild, nil)
end)

T.test("monthly: a farm that stood up after the wait still gets its notice, once", function()
	local w = game({ spot = { 11000, 0 }, buildWorks = false })
	w.year = 1910
	month(w)
	T.eq(#w.builds, 1)
	for _ = 1, 31 do w.tick() end
	T.eq(w.logsWith("no new farm after"), 1)
	-- it stands now (the engine was slow)
	w.add(5000, "INDUSTRY", { construction = 5001 })
	w.add(5001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 11000, 0, 0, 1 } })
	month(w)
	T.eq(w.logsWith("notice born: demand e52, farm near e51"), 1)
	T.eq(#w.builds, 1, "no second farm")
	month(w)
	T.eq(w.logsWith("notice born"), 1)
end)

T.test("monthly: the biggest town is passed over when the farm is in its area", function()
	local w = game({ spot = { 11000, 0 } })
	-- a farm by hand in town 51's area, and 51 the biggest
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	T.eq(#w.builds, 1)
	w.modParams = { strawberries__min_km = 4 }
	w.sizes = { [51] = { 900 } }
	w.year = 1910
	month(w)
	-- 51 has the farm in its area; 50 (11 km) and 52 (9 km) are allowed
	-- with 6 km: the bigger of them (0 = 0: by id) takes it
	T.eq(w.kinds("needs")[1].town, 50)
	T.eq(#w.builds, 1, "a farm stands: none placed")
end)

T.test("monthly: no town may take the demand: nothing sent, tried next month", function()
	local w = game({ spot = { 11000, 0 } })
	-- every town's centre unreadable with a farm on the map: none allowed
	w.event(card.EV_PLACE, { town = 51 })
	w.tick()
	for _, t in ipairs({ 50, 51, 52 }) do w.components[t].BOUNDING_VOLUME = nil end
	w.year = 1910
	month(w)
	T.eq(#w.kinds("needs"), 0)
	T.eq(w.logsWith("no town may take the demand now"), 1)
	month(w)
	T.eq(w.logsWith("no town may take the demand now"), 2)
end)

T.test("monthly: no town past min_km: the log says the distances", function()
	-- all three towns within 1.5 km of each other (a tiny map), 52 the
	-- biggest is chosen, and with 6 km no other town is a candidate; the
	-- farthest spot vanilla gives is in 52's own area: no farm, so no
	-- farm, so no demand
	local w = game({ town51x = 800, spot = { 11000, 0 }, modParams = { strawberries__min_km = 4 } })
	w.components[52].BOUNDING_VOLUME = { bbox = { min = { x = 1400, y = -100 }, max = { x = 1600, y = 100 } } }
	w.year = 1910
	month(w)
	T.eq(#w.kinds("needs"), 0)
	T.eq(w.logsWith("e52 (town 52) chosen for the demand"), 1)
	T.eq(w.logsWith("no town at least 6000 m from a demanding town: e50 1500 m, e51 700 m"), 1)
end)

T.test("monthly: the demand moved to another town while the farm stands is told", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w)
	w.tick()
	T.eq(w.logsWith("notice born: demand e52, farm near e51"), 1)
	-- town 52 grows towards the farm: its centre now 500 m from it
	w.components[52].BOUNDING_VOLUME = { bbox = { min = { x = 11400, y = -100 }, max = { x = 11600, y = 100 } } }
	month(w)
	T.eq(w.logsWith("demand taken off e52"), 1)
	local cmds = w.kinds("needs")
	T.eq(cmds[#cmds].town, 50, "the next biggest allowed")
	T.eq(w.logsWith("notice demand: demand e50, farm near e51"), 1)
	T.eq(#w.builds, 1, "the farm stays")
end)

T.test("monthly: a moved demand names the farm standing now; none without a farm", function()
	-- no farm yet (none can stand: buildWorks off): the moved demand is not told
	local w = game({ spot = { 11000, 0 }, buildWorks = false })
	w.year = 1910
	month(w)
	w.components[52].BOUNDING_VOLUME = nil
	w.sizes = { [51] = { 900 } }
	month(w)
	T.eq(w.logsWith("notice demand"), 0)
	-- a farm by hand after the first one closed: the notice names its town
	w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w); w.tick()
	local farm = slice(w).auto.farm
	w.entities[farm], w.byType.INDUSTRY[farm] = nil, nil
	w.add(6000, "INDUSTRY", { construction = 6001 })
	w.add(6001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 19000, 0, 0, 1 } })
	-- 52 now has the farm in its area: the demand moves to 50
	month(w)
	T.eq(w.logsWith("notice demand: demand e50, farm near e52"), 1)
end)

T.test("monthly: the demand send failing when the farm stands: next look gives it, one born notice", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w)
	-- the needs command fails once
	local make = api.cmd.makeTownUpdateCargoNeedsCmd
	api.cmd.makeTownUpdateCargoNeedsCmd = function() error("not now") end
	w.tick()
	T.eq(#w.kinds("needs"), 0); T.eq(w.logsWith("notice born"), 0)
	api.cmd.makeTownUpdateCargoNeedsCmd = make
	month(w)
	T.eq(w.kinds("needs")[1].town, 52, "the town chosen with the farm")
	T.eq(w.logsWith("notice born: demand e52, farm near e51"), 1)
	month(w)
	T.eq(w.logsWith("notice born"), 1)
end)

T.test("monthly: a prototype save's farmEver counts as the first notice gone", function()
	local w = game({ spot = { 11000, 0 } })
	w.state.data = { f = { strawberries = { auto = { farmEver = true, near = 51 } } }, v = { strawberries = 1 } }
	w.year = 1950
	month(w)
	T.eq(slice(w).busy.notice, "moved")
end)

------------------------------------------------------------------------
-- the distance (D-20261118-19): 4 km by default, small maps, older saves
------------------------------------------------------------------------

T.test("min_km: 4 km by default; 3 / 4 / 5 / 6 km; an older save's index 2 reads 4 km", function()
	local p = f.params[1]
	T.eq(p.key, "min_km")
	local vs = {}
	for _, v in ipairs(p.values) do vs[#vs + 1] = v.value end
	T.eq(table.concat(vs, ","), "3000,4000,5000,6000")
	T.eq(p.values[p.default].value, 4000)
	for _, v in ipairs(p.values) do
		T.eq(v.ja, (v.value / 1000) .. "km"); T.eq(v.en, (v.value / 1000) .. " km")
	end
	local feats = { f }
	T.eq(registry.options(feats, {}).strawberries.min_km, 4000, "no index: the default")
	T.eq(registry.options(feats, { strawberries__min_km = 2 }).strawberries.min_km, 4000, "the old default's index")
	T.eq(registry.options(feats, { strawberries__min_km = 9 }).strawberries.min_km, 4000, "out of range: the default")
	T.eq(registry.options(feats, { strawberries__min_km = "4" }).strawberries.min_km, 6000)
	-- the tooltip is no longer provisional and tells the small map and the standing farm
	T.truthy(not p.tooltip.ja:find("仮", 1, true) and not p.tooltip.en:find("provisional", 1, true))
	T.truthy(p.tooltip.ja:find("4km", 1, true) and p.tooltip.en:find("4 km", 1, true))
	T.truthy(p.tooltip.ja:find("できるだけ遠い", 1, true) and p.tooltip.en:find("farthest", 1, true))
	T.truthy(f.description.ja:find("初期設定4km", 1, true) and f.description.en:find("4 km by default", 1, true))
end)

T.test("defs: nextFarmTown: each town once, nearest first, then the farthest spot (and odd input)", function()
	local list = { { id = 3 }, { id = 1 }, { id = 2 } }
	T.eq(defs.nextFarmTown(list, {}, 3).id, 3); T.eq(defs.nextFarmTown(list, nil, 3).id, 3)
	T.eq(defs.nextFarmTown(list, { 3, 2 }, 3).id, 1, "passed over so far")
	T.eq(defs.nextFarmTown(list, { 3, 1, 2 }, 3), nil)
	T.eq(defs.nextFarmTown(list, { 3, 1, 9 }, 3).id, 2, "3 looks, but not at every town")
	T.eq(defs.nextFarmTown({ { id = 1 }, { id = 2 } }, { 1, 2 }, 3).id, 1, "a second turn")
	T.eq(defs.nextFarmTown({ { id = 1 }, { id = 2 } }, { 1, 2, 1 }, 3), nil, "in the middle of it")
	T.eq(defs.nextFarmTown({}, {}, 3), nil); T.eq(defs.nextFarmTown(nil, nil, 3), nil)
end)

T.test("defs: farmMetres, nearestDemand, keepFor, fallbackTowns, farthest (and odd input)", function()
	T.eq(defs.farmMetres({ keep = 2500 }, 4000), 2500, "placed with less: keeps that")
	T.eq(defs.farmMetres({ keep = 4000 }, 3000), 3000, "the setting lowered: the setting")
	T.eq(defs.farmMetres({}, 4000), 4000); T.eq(defs.farmMetres(nil, nil), 0)
	T.eq(defs.farmMetres({ keep = "x" }, 4000), 4000)
	local towns = { { id = 1, x = 0, y = 0 }, { id = 2, x = 2500, y = 0 }, { id = 3, x = 3500, y = 0 }, { id = 4 } }
	-- the spot's own area's town is left out
	T.near(defs.nearestDemand({ x = 3400, y = 0 }, towns, { [1] = true, [3] = true }), 3400, 1e-6)
	T.eq(defs.nearestDemand({ x = 3400, y = 0 }, towns, { [4] = true }), nil, "no position")
	T.eq(defs.nearestDemand({}, towns, { [1] = true }), nil)
	T.eq(defs.nearestDemand({ x = 1, y = 1 }, nil, nil), nil)
	T.eq(defs.KEEP_SLACK, 500)
	T.near(defs.keepFor({ x = 3400, y = 0 }, towns, { [1] = true }, 4000), 2900, 1e-6, "the distance less the slack")
	T.near(defs.keepFor({ x = 4100, y = 0 }, towns, { [1] = true }, 4000), 3600, 1e-6, "just past the setting: the slack too")
	T.eq(defs.keepFor({ x = 300, y = 0 }, { { id = 1, x = 0, y = 0 }, { id = 2, x = 500, y = 0 } }, { [1] = true }, 4000, 2), 0, "not below 0")
	T.eq(defs.keepFor({ x = 9000, y = 0 }, towns, { [1] = true }, 4000), 4000, "far enough: the setting")
	T.eq(defs.keepFor({ x = 3400, y = 0 }, towns, {}, 4000), 4000, "no demand: the setting")
	T.eq(defs.keepFor(nil, nil, nil, nil), 0)
	local list = defs.fallbackTowns(towns, { [1] = true })
	T.eq(#list, 2, "positionless town 4 left out"); T.eq(list[1].id, 3); T.eq(list[2].id, 2)
	T.eq(#defs.fallbackTowns(towns, {}), 0, "no demanding town: nothing to be far from")
	T.eq(#defs.fallbackTowns(nil, nil), 0)
	T.eq(defs.farthest({ { away = 1 }, { away = 3, n = "a" }, { away = 3, n = "b" }, {} }).n, "a")
	T.eq(defs.farthest({}), nil); T.eq(defs.farthest(nil), nil)
	-- a spot past the setting: the nearest of those, not the map's far end
	T.eq(defs.farthest({ { away = 3900 }, { away = 29000, n = "far" }, { away = 5000, n = "next" } }, 4000).n, "next")
	T.eq(defs.farthest({ { away = 3900, n = "a" }, { away = 3000 } }, 4000).n, "a", "none past it: the farthest")
	-- pairOf: the paired town, else the waiting one, else every demand
	T.eq(next(defs.pairOf({ town = 5 }, { [5] = true, [6] = true })), 5)
	local pr = defs.pairOf({ town = 5, pending = 7 }, { [6] = true })
	T.truthy(pr[7] and not pr[6] and not pr[5], "the paired town no longer demands: the waiting one")
	pr = defs.pairOf(nil, { [6] = true })
	T.truthy(pr[6])
	T.eq(next(defs.pairOf({}, nil)), nil)
	-- demandAllowed with a farm's keep
	local farm = { id = 9, x = 3400, y = 0, cell = 3, keep = 3400 }
	T.eq(defs.demandAllowed(towns[1], towns, { farm }, 4000), true)
	farm.keep = nil
	T.eq(select(2, defs.demandAllowed(towns[1], towns, { farm }, 4000)), "too_close")
end)

-- a small map: towns 50 (0, 0), 51 (2.5 km) and 52 (3.5 km); 50 the biggest
local function smallMap(opts)
	local w = game({ town51x = 2500, sizes = { [50] = { 900 }, [51] = { 1 }, [52] = { 1 } }, modParams = opts and opts.modParams })
	w.components[52].BOUNDING_VOLUME = { bbox = { min = { x = 3400, y = -100 }, max = { x = 3600, y = 100 } } }
	w.spots = { [51] = { 2400, 200 }, [52] = { 3400, 300 } }
	return w
end

T.test("small map: no spot 4 km away: the farthest spot outside the demanding town's area, then the demand", function()
	local w = smallMap()
	w.year = 1910
	month(w)
	T.eq(#w.builds, 1, "placed although short of 4 km")
	T.eq(w.spawnAsked[2], 51, "both towns asked, 52 first (farthest)")
	T.eq(w.builds[1].p.constructionsToAdd[1].transf[13], 3400, "52's spot, the farther one")
	T.eq(w.logsWith("the farthest of 2 spot(s): near e52 (town 52), 3413 m"), 1)
	T.eq(#w.kinds("needs"), 0, "the farm first")
	w.tick()
	local needs = w.kinds("needs")
	T.eq(#needs, 1); T.eq(needs[1].town, 50, "the chosen town gets the demand")
	T.near(slice(w).auto.farmM, math.sqrt(3400 * 3400 + 300 * 300) - 500, 1e-6)
	T.eq(w.logsWith("notice born: demand e50, farm near e52"), 1)
	-- later months: the pair stays (no demand taken off, no second farm)
	month(w); month(w)
	T.eq(w.logsWith("demand taken off"), 0)
	T.eq(#w.builds, 1); T.eq(#w.kinds("needs"), 1)
end)

T.test("small map: a spot in the demanding town's area is never taken; the moved farm avoids the last town", function()
	local w = smallMap()
	-- 52's spot is nearer town 50 than 51 or 52: in 50's area
	w.spots[52] = { 1000, 0 }
	w.year = 1910
	month(w)
	T.eq(#w.builds, 1)
	T.eq(w.builds[1].p.constructionsToAdd[1].transf[13], 2400, "51's spot")
	T.truthy(w.logsWith("demand_area") >= 1)
	w.tick()
	-- the farm closes: placed again near 52 (not 51 again), at its spot
	local farm = slice(w).auto.farm
	w.entities[farm], w.byType.INDUSTRY[farm] = nil, nil
	w.spots[52] = { 3400, 300 }
	month(w)
	T.eq(#w.builds, 2)
	T.eq(w.builds[2].p.constructionsToAdd[1].transf[13], 3400)
	w.tick()
	T.eq(w.logsWith("notice moved"), 1)
	T.truthy(slice(w).auto.farm ~= farm)
	T.near(slice(w).auto.farmM, math.sqrt(3400 * 3400 + 300 * 300) - 500, 1e-6, "the new farm's own distance")
end)

T.test("small map: nothing outside the area: no farm, no demand, next month again", function()
	local w = smallMap()
	w.spots = { [51] = { 500, 0 }, [52] = { 600, 0 } }
	w.year = 1910
	month(w)
	T.eq(#w.builds, 0); T.eq(#w.kinds("needs"), 0)
	T.eq(w.logsWith("no spot for the farm this month"), 1)
	T.eq(w.logsWith("no town at least 4000 m from a demanding town: e52 3500 m, e51 2500 m"), 1)
end)

-- an older save: the farm placed with 2 km, 2.5 km from town 50 (which
-- demands) in town 51's area (4 km), recorded without farmM
local function oldSave(modParams)
	local n50 = { T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) }
	local w = game({ town51x = 4000, needs50 = n50, modParams = modParams })
	w.add(8000, "INDUSTRY", { construction = 8001 })
	w.add(8001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 2500, 0, 0, 1 } })
	w.state.data = { f = { strawberries = { auto = { farm = 8000, near = 51, town = 50, announced = true } } }, v = { strawberries = 1 } }
	w.year = 1930
	return w
end

T.test("older save: a farm placed with 2 km keeps its demand under 4 km (not closed, not moved)", function()
	local w = oldSave()
	month(w)
	T.eq(#w.kinds("needs"), 0, "the demand is not taken off")
	T.eq(#w.builds, 0, "no farm placed")
	T.truthy(w.entities[8000], "the farm stands")
	T.eq(slice(w).auto.farm, 8000)
	T.eq(slice(w).auto.farmM, 2000, "2.5 km less the slack")
	T.eq(w.logsWith("farm 8000 keeps 2000 m from the demanding towns"), 1)
	T.eq(w.logsWith("notice"), 0, "nothing told")
	-- months later, and with the setting raised to 6 km: still the same
	month(w)
	w.modParams.strawberries__min_km = 4
	month(w)
	T.eq(#w.kinds("needs"), 0); T.eq(#w.builds, 0)
	T.eq(slice(w).auto.farmM, 2000, "recorded once")
	T.eq(w.logsWith("farm 8000 keeps"), 1, "logged once")
	-- the area rule still holds: town 50 growing over the farm loses it
	w.components[50].BOUNDING_VOLUME = { bbox = { min = { x = 2300, y = -100 }, max = { x = 2500, y = 100 } } }
	month(w)
	T.eq(w.logsWith("demand taken off e50"), 1)
end)

T.test("older save: the paired town's centre shifting a little towards the farm keeps the pair", function()
	local w = oldSave()
	month(w)
	-- town 50 builds towards the farm: its centre 300 m nearer (2.2 km)
	w.components[50].BOUNDING_VOLUME = { bbox = { min = { x = 200, y = -100 }, max = { x = 400, y = 100 } } }
	month(w); month(w)
	T.eq(w.logsWith("demand taken off"), 0)
	T.eq(#w.kinds("needs"), 0)
end)

T.test("older save: a demand vanilla added near the farm does not lower its keep", function()
	local w = oldSave()
	-- town 51 (the farm's area: taken off anyway) and 52 moved 1.2 km from
	-- the farm in its own area, demanding too, before the first look
	w.components[52].BOUNDING_VOLUME = { bbox = { min = { x = 3600, y = 1100 }, max = { x = 3800, y = 1300 } } }
	w.components[52].TOWN.cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata({ T.mock.userdata({ CARGO_ID, 1 }) }), T.mock.userdata({}) })
	w.closest = function(x) return x < 3000 and 51 or 52 end
	month(w)
	T.eq(slice(w).auto.farmM, 2000, "measured to the paired town 50 only")
	T.eq(w.logsWith("demand taken off e52"), 1)
	T.eq(w.logsWith("demand taken off e50"), 0)
end)

T.test("small map: a farm seen only after the wait still gets the chosen town's demand", function()
	local w = smallMap()
	w.buildWorks = false
	w.year = 1910
	month(w)
	T.eq(#w.builds, 1)
	for _ = 1, 35 do w.tick() end
	T.eq(w.logsWith("no new farm after"), 1)
	-- it stands now, where it was sent (52's spot, 3.4 km from town 50)
	w.add(5000, "INDUSTRY", { construction = 5001 })
	w.add(5001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 3400, 300, 0, 1 } })
	month(w)
	T.eq(w.kinds("needs")[1].town, 50, "measured to the waiting town")
	T.near(slice(w).auto.farmM, math.sqrt(3400 * 3400 + 300 * 300) - 500, 1e-6)
	T.eq(w.logsWith("notice born: demand e50"), 1)
end)

T.test("towns past 4 km whose spots fall short: the farthest spot only after 3 looks", function()
	-- town 51 at 4.5 km and 52 at 20 km; both spots 3.9 km from town 50
	local w = game({ town51x = 4500, sizes = { [50] = { 900 }, [51] = { 1 }, [52] = { 1 } } })
	w.spots = { [51] = { 3900, 0 }, [52] = { 3900, 1 } }
	w.year = 1910
	month(w)
	-- a missing spot counts as a look too: the next month goes on
	w.spawnFails = true
	month(w)
	w.spawnFails = false
	T.eq(w.logsWith("vanilla found no spot"), 1)
	month(w)
	T.eq(#w.builds, 0, "three unlucky months: tried again")
	T.eq(w.logsWith("the farthest of"), 0)
	month(w)
	T.eq(#w.builds, 1, "the month after the third")
	T.eq(draws(w), "1:51 2:52 3:51 4:52,51")
	T.eq(w.logsWith("the farthest of 2 spot(s)"), 1)
	w.tick()
	T.eq(slice(w).auto.look, nil, "cleared")
	T.eq(w.kinds("needs")[1].town, 50)
end)

-- a map of n towns (51, 52, ... nearest first) at least 4 km from the
-- biggest, town 50; every spot falls short of 4 km (3.9 km, not in town
-- 50's area) unless w.spots gives a town its own
local FAR = { { 4500, 0 }, { 0, 5000 }, { -5500, 0 }, { 0, -6000 }, { 6500, 0 } }
local function putTown(w, id, x, y)
	if not w.entities[id] then
		w.add(id, "TOWN", { cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata({}), T.mock.userdata({}) }) })
	end
	w.components[id].BOUNDING_VOLUME = { bbox = { min = { x = x - 100, y = y - 100 }, max = { x = x + 100, y = y + 100 } } }
end
local function setDemand(w, id, on)
	w.components[id].TOWN.cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata(on and { T.mock.userdata({ CARGO_ID, 1 }) } or {}), T.mock.userdata({}) })
end
local function removeEntity(w, id, kind)
	w.entities[id], w.components[id], w.byType[kind][id] = nil, nil, nil
end
local function farMap(n, opts)
	local w = game({ sizes = { [50] = { 900 } }, spot = { 3900, 0 }, buildWorks = opts and opts.buildWorks })
	-- a town short of 4 km: never a candidate, but one for the farthest spot
	putTown(w, 51, 3000, 0); putTown(w, 52, 0, 3000)
	for i = 1, n do putTown(w, 50 + i, FAR[i][1], FAR[i][2]) end
	w.year = 1910
	return w
end
-- a month with looks enough for a sent build to be given up (30 s)
local function longMonth(w)
	month(w)
	for _ = 1, 35 do w.tick() end
end

T.test("one town a month: one spawn proposal a month however long no farm comes, three for the farthest spot", function()
	local w = farMap(5)
	-- every spot in town 50's own area: the farthest look finds none either
	w.spot = { 100, 0 }
	for _ = 1, 8 do longMonth(w) end
	T.eq(draws(w), "1:51 2:52 3:53 4:54 5:55 6:55,54,53 7:51 8:52", "after a farthest look without a spot: from the nearest again")
	T.eq(#w.builds, 0); T.eq(#w.kinds("needs"), 0)
end)

T.test("one town a month: refused near four towns, the farm comes near the fifth in the fifth month", function()
	local w = farMap(5)
	w.spots = { [55] = { 6400, 200 } }
	for _ = 1, 4 do longMonth(w) end
	T.eq(#w.builds, 0)
	longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53 4:54 5:55")
	T.eq(#w.builds, 1); T.eq(w.builds[1].p.constructionsToAdd[1].transf[13], 6400)
	T.eq(slice(w).auto.near, 55); T.eq(slice(w).auto.look, nil)
	T.eq(w.kinds("needs")[1].town, 50)
	longMonth(w)
	T.eq(#w.asked, 5, "the farm stands: no more looking")
end)

T.test("one town a month: all refused: the farthest spot once every town had its turn, after 3 looks at least", function()
	for n, want in pairs({
		[0] = "1:51,52", [1] = "1:51 2:51 3:51 4:51,52", [2] = "1:51 2:52 3:51 4:52,51",
		[3] = "1:51 2:52 3:53 4:53,52,51", [5] = "1:51 2:52 3:53 4:54 5:55 6:55,54,53",
	}) do
		local w = farMap(n)
		if n == 0 then w.spot = { 2900, 0 } end
		for _ = 1, 8 do longMonth(w) end
		T.eq(draws(w), want, n .. " towns")
		T.eq(#w.builds, 1, n .. " towns")
		T.eq(w.kinds("needs")[1].town, 50)
	end
end)

T.test("one town a month: goes on after a save and a load; an older save's count of short months is dropped", function()
	local w = farMap(5)
	w.state.data = { f = { strawberries = { auto = { short = 2, pending = 50 } } }, v = { strawberries = 1 } }
	local function copy(v)
		if type(v) ~= "table" then return v end
		local out = {}
		for k, x in pairs(v) do out[k] = copy(x) end
		return out
	end
	for _ = 1, 5 do
		longMonth(w)
		T.eq(slice(w).auto.short, nil)
		local data = copy(w.state.data)
		w.state = T.mock.engineState()
		w.state.data = data
	end
	T.eq(draws(w), "1:51 2:52 3:53 4:54 5:55")
end)

T.test("a save of 0.12.0 goes on: farm looked for, farm on its way, farm standing, nothing saved yet", function()
	-- the slices as 0.12.0 wrote them: auto.short, no auto.look
	local function saved(w, s)
		if s then s.autoMonth = w.firstMonth end
		w.state.data = { core = { on = { strawberries = true } }, f = { strawberries = s }, v = { strawberries = s and 1 or nil } }
	end
	-- no farm yet: one town a month from the nearest, for the town chosen
	-- in the round (0.12.0 chose it anew each month: the biggest now)
	for name, s in pairs({
		["short months counted"] = { auto = { pending = 50, short = 2 } },
		["nothing counted"] = { auto = { pending = 50 } },
		["another town chosen before"] = { auto = { pending = 53, short = 1 } },
		["before 1910"] = {},
		["no slice"] = false,
	}) do
		local w = farMap(5)
		w.spots = { [53] = { -5400, 200 } }
		saved(w, s or nil)
		for _ = 1, 3 do longMonth(w) end
		T.eq(draws(w), "1:51 2:52 3:53", name)
		T.eq(#w.builds, 1, name); T.eq(w.kinds("needs")[1].town, 50, name)
		T.eq(slice(w).auto.short, nil, name); T.eq(slice(w).auto.look, nil, name)
		T.eq(w.logsWith("notice born"), 1, name)
		T.eq(w.logsWith("failed"), 0, name)
	end
	-- saved between the build and its farm, which stands or never does
	for _, stands in ipairs({ true, false }) do
		local w = farMap(5)
		saved(w, { auto = { pending = 50, short = 1 }, busy = { k = "place", e = 55, before = {}, at = now,
			x = 6400, y = 200, auto = true, notice = "born", pending = 50 } })
		if stands then
			w.add(5000, "INDUSTRY", { construction = 5001 })
			w.add(5001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 6400, 200, 0, 1 } })
		end
		for _ = 1, 35 do w.tick() end
		T.eq(slice(w).busy, nil)
		longMonth(w); longMonth(w)
		if stands then
			T.eq(#w.asked, 0); T.eq(slice(w).auto.farm, 5000); T.eq(slice(w).auto.short, nil)
			T.eq(w.kinds("needs")[1].town, 50); T.eq(w.logsWith("notice born"), 1)
		else
			T.eq(draws(w), "1:51 2:52")
		end
		T.eq(w.logsWith("failed"), 0)
	end
	-- the farm stands: nothing happens; closed, it is looked for again
	local w = farMap(5)
	setDemand(w, 50, true)
	w.add(5000, "INDUSTRY", { construction = 5001 })
	w.add(5001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 6400, 200, 0, 1 } })
	saved(w, { auto = { announced = true, farm = 5000, farmM = 4000, near = 55, town = 50 } })
	longMonth(w); longMonth(w)
	T.eq(#w.asked, 0); T.eq(#w.sent, 0)
	T.eq(slice(w).auto.farm, 5000); T.eq(slice(w).auto.farmM, 4000); T.eq(slice(w).auto.town, 50)
	removeEntity(w, 5000, "INDUSTRY")
	w.spots = { [52] = { 200, 5000 } }
	longMonth(w); longMonth(w)
	T.eq(draws(w), "3:51 4:52")
	T.eq(#w.builds, 1); T.eq(w.logsWith("notice moved"), 1)
	T.eq(w.logsWith("failed"), 0)
end)

T.test("one town a month: another demanding town or distance starts from the nearest again", function()
	-- the setting raised to 5 km: 51 is no candidate any more
	local w = farMap(5)
	longMonth(w); longMonth(w); longMonth(w)
	w.modParams.strawberries__min_km = 3
	longMonth(w); longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53 4:52 5:53")
	-- vanilla gives town 55 the demand: measured from there, 51 is only 2 km
	-- away and no candidate; the nearest are 50 (6.5 km), then 52 (8.2 km)
	w = farMap(5)
	longMonth(w); longMonth(w)
	setDemand(w, 55, true)
	longMonth(w); longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:50 4:52")
	-- and it goes again: the town is chosen anew, by size as it is now
	setDemand(w, 55, false)
	w.sizes = { [50] = { 1 }, [54] = { 900 } }
	month(w)
	T.eq(slice(w).auto.pending, 54, "not the town waiting since before")
end)

T.test("one town a month: two demanding towns, told apart by who they are and not by their order", function()
	local w = farMap(5)
	setDemand(w, 50, true); setDemand(w, 55, true)
	longMonth(w)
	local look = slice(w).auto.look
	T.eq(table.concat(look.wants, ","), "50,55")
	longMonth(w)
	T.eq(#slice(w).auto.look.tried, 2, "the same round")
	setDemand(w, 55, false)
	longMonth(w)
	T.eq(#slice(w).auto.look.tried, 1, "one of them gone: from the start")
	-- one more in the middle of a round: from the start too (52, as 51 is
	-- only 2 km from town 55)
	w = farMap(5)
	setDemand(w, 50, true)
	longMonth(w); longMonth(w)
	setDemand(w, 55, true)
	longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:52")
end)

T.test("one town a month: towns changing places, gone or new do not start it again", function()
	local w = farMap(5)
	longMonth(w); longMonth(w)
	-- 51 and 53 change places, 54 goes, and a new town comes nearest
	putTown(w, 51, -5500, 0); putTown(w, 53, 4500, 0)
	removeEntity(w, 54, "TOWN")
	longMonth(w)
	putTown(w, 60, 4100, 300)
	longMonth(w); longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53 4:60 5:55")
end)

T.test("one town a month: the town chosen for the demand stays through the round, unless it is gone", function()
	local w = farMap(3)
	w.spots = { [53] = { -5400, 200 } }
	longMonth(w)
	w.sizes = { [50] = { 800 }, [52] = { 900 } }
	longMonth(w)
	w.sizes = { [50] = { 900 }, [52] = { 800 } }
	longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53")
	w = farMap(3)
	w.spots = { [53] = { -5400, 200 } }
	longMonth(w)
	w.sizes = { [50] = { 800 }, [52] = { 900 } }
	longMonth(w); longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53")
	T.eq(w.kinds("needs")[1].town, 50, "the town chosen first, not the biggest now")
	-- the chosen town gone: another is chosen, from the start
	w = farMap(3)
	longMonth(w)
	removeEntity(w, 50, "TOWN")
	w.sizes = { [52] = { 900 } }
	month(w)
	T.eq(slice(w).auto.pending, 52)
	T.eq(table.concat(slice(w).auto.look.wants, ","), "52"); T.eq(#slice(w).auto.look.tried, 1)
end)

T.test("one town a month: a build sent but no farm, or not sent at all: the next town next month", function()
	local w = farMap(5, { buildWorks = false })
	w.spots = { [51] = { 4500, 100 } }
	longMonth(w)
	T.eq(#w.builds, 1); T.eq(w.logsWith("no new farm after"), 1)
	longMonth(w)
	T.eq(draws(w), "1:51 2:52")
	w = farMap(5)
	w.spots = { [51] = { 4500, 100 } }
	api.cmd.makeWorldBuildProposalCmd = function() error("not now") end
	longMonth(w); longMonth(w)
	T.eq(w.logsWith("build not sent"), 1)
	T.eq(draws(w), "1:51 2:52")
end)

T.test("one town a month: the farthest spot's build sent but no farm: from the nearest town again", function()
	local w = farMap(3, { buildWorks = false })
	for _ = 1, 4 do longMonth(w) end
	T.eq(#w.builds, 1); T.eq(w.logsWith("the farthest of 3 spot(s)"), 1)
	T.eq(slice(w).auto.look, nil)
	T.eq(slice(w).auto.pending, 50, "kept: the farm may still come")
	longMonth(w); longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:53 4:53,52,51 5:51 6:52")
end)

T.test("one town a month: the same for a farm that closed, past the town it stood near", function()
	local w = farMap(5)
	w.spots = { [52] = { 200, 5000 } }
	longMonth(w); longMonth(w)
	local farm = slice(w).auto.farm
	T.truthy(farm); T.eq(slice(w).auto.near, 52)
	removeEntity(w, farm, "INDUSTRY")
	w.spots = { [54] = { 200, -6000 } }
	for _ = 1, 3 do longMonth(w) end
	T.eq(draws(w), "1:51 2:52 3:51 4:53 5:54")
	T.eq(#w.builds, 2); T.eq(w.logsWith("notice moved"), 1)
end)

T.test("one town a month: a farm placed by hand meanwhile ends the round", function()
	for _, how in ipairs({ "seen as it is built", "seen by the monthly look" }) do
		local w = farMap(5)
		longMonth(w); longMonth(w)
		T.eq(#slice(w).auto.look.tried, 2)
		local farm
		if how == "seen as it is built" then
			w.spots = { [55] = { 6400, 200 } }
			w.event(card.EV_PLACE, { town = 55 })
			w.tick()
			farm = w.nextId - 2
		else
			farm = 5000
			w.add(farm, "INDUSTRY", { construction = 5001 })
			w.add(5001, "CONSTRUCTION", { fileName = FARM, transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 6400, 200, 0, 1 } })
			longMonth(w)
		end
		T.eq(slice(w).auto.look, nil, how)
		if how == "seen by the monthly look" then T.eq(w.kinds("needs")[1].town, 50) end
		-- closed: from the nearest town
		removeEntity(w, farm, "INDUSTRY")
		w.spots = nil
		local n = #w.asked
		longMonth(w)
		T.eq(#w.asked, n + 1); T.eq(w.asked[n + 1].town, 51, how)
	end
end)

T.test("setting raised: a farm placed with 4 km keeps its demand", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w); w.tick()
	T.eq(slice(w).auto.farmM, 4000)
	-- 52 moves to 5 km from the farm (still outside its area), then 6 km
	w.components[52].BOUNDING_VOLUME = { bbox = { min = { x = 15900, y = -100 }, max = { x = 16100, y = 100 } } }
	w.modParams.strawberries__min_km = 4
	month(w); month(w)
	T.eq(w.logsWith("demand taken off"), 0)
	T.eq(#w.kinds("needs"), 1); T.eq(#w.builds, 1)
end)

T.test("onDisable keeps the monthly look's record", function()
	local w = game({ spot = { 11000, 0 } })
	w.year = 1910
	month(w)
	w.tick()
	w.modParams = { strawberries = 1 }
	w.tick()
	T.eq(slice(w).auto.announced, true)
	T.eq(slice(w).queue, nil)
	-- switched off while the farm is looked for: only the round goes
	w = farMap(5)
	longMonth(w); longMonth(w)
	w.modParams.strawberries = 1
	w.tick()
	T.eq(slice(w).auto.look, nil); T.eq(slice(w).auto.pending, 50)
	w.modParams.strawberries = nil
	longMonth(w)
	T.eq(draws(w), "1:51 2:52 3:51")
end)

T.test("notice: res label key, texts in both languages, unknown params nothing", function()
	local res = resource("features/strawberries/notice.res.lua")
	T.eq(res.type, "notification")
	T.eq(res.data.label, registry.stringKey("strawberries", "notice_label"))
	local N = resource("features/strawberries/notice.script.lua", { require = require })
	local b = N.build({ kind = "born", demand = "Bedford", near = "Ilkeston" }, "ja")
	T.eq(b.description, "Bedfordで、いちごが求められるようになりました。名産のいちご農園がIlkestonの近くに拓かれました。")
	T.eq(b.title, "いちご")
	b = N.build({ kind = "moved", near = "Ilkeston" }, "en")
	T.truthy(b.description:find("near Ilkeston", 1, true))
	b = N.build({ kind = "demand", demand = "Bulwell", near = "Ilkeston" }, "ja")
	T.eq(b.description, "Bulwellで、いちごが求められるようになりました。いちご農園はIlkestonの近くにあります。")
	T.eq(N.build({ kind = "x" }, "en"), nil); T.eq(N.build(nil, "en"), nil)
	-- the fallbacks are the feature's strings
	for k, v in pairs(N.FALLBACK) do T.eq(v.ja, f.strings[k].ja, k); T.eq(v.en, f.strings[k].en, k) end
end)

T.test("teardown: os.time back", function()
	os.time = realTime
end)
