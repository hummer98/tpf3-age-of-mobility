-- industry_spawn_weights: the loadEconomy modifier rewrites the base
-- types' distanceWeights in every climate (processing towards the towns,
-- raw industries off the towns and towards their own kind), leaves other
-- types, other keys and other mods' values alone, does nothing while off;
-- the probe (a development test) asks vanilla's placement and logs the
-- distances, only with the development test tools on, building nothing.
local T = ...

local f = T.feature("industry_spawn_weights")
local plan = require "hummer_age_of_mobility::/features/industry_spawn_weights/plan.lua"
local probe = require "hummer_age_of_mobility::/features/industry_spawn_weights/probe.lua"

-- base 40444's economies, generated from economy.zip
local BASE = dofile(T.root .. "/tests/features/industry_spawn_weights/base_economies.lua")
local CLIMATES = { "all", "dry", "subarctic", "temperate", "tropic" }

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local function economy(climate)
	return { placementParams = copy(BASE[climate]) }
end

local function same(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function count(list, v)
	local n = 0
	for _, x in ipairs(list or {}) do if x == v then n = n + 1 end end
	return n
end

local DEV = T.feature("dev_tests")

-- options with the development test tools on or off; raw = this
-- feature's params
local function opts(raw, dev)
	raw = copy(raw or {})
	raw.dev_tests = dev == true and 2 or 1
	return T.options({ f, DEV }, raw)
end

local function run(data, raw, dev, fileName)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f, DEV }, opts(raw, dev), addModifier)
	return w.applyModifiers("loadEconomy", fileName or "economy/temperate.eco.lua", data), w
end

T.test("options: on by default, gathering by cargo tag", function()
	local o = T.options({ f }, {}).industry_spawn_weights
	T.eq(o.enabled, true)
	T.eq(o.weights, plan.MODE_TAG)
end)

T.test("every climate: each base type in the table gets its weights, the others stay as base has them", function()
	for _, c in ipairs(CLIMATES) do
		local d = run(economy(c), {}, false, "economy/" .. c .. ".eco.lua")
		for name, base in pairs(BASE[c]) do
			local t = plan.TYPES[name]
			local p = d.placementParams[name]
			if not t then
				T.truthy(same(p, base), c .. " " .. name .. " untouched")
			else
				local dw = p.distanceWeights
				T.eq(dw.TOWN, t.town[2], c .. " " .. name .. " TOWN")
				if t.raw then T.eq(dw.TYPE_RAW, t.raw[2], c .. " " .. name .. " TYPE_RAW") end
				-- the other keys are base's
				for k, v in pairs(base.distanceWeights) do
					if k ~= "TOWN" and k ~= "TYPE_RAW" then T.eq(dw[k], v, c .. " " .. name .. " " .. k) end
				end
				if t.same then
					local hasTag = count(p.tags, t.sameTag) == 1
					if hasTag then
						T.eq(dw[t.sameTag], t.same, c .. " " .. name .. " " .. t.sameTag)
					else
						-- the climate removed the tag (no such cargo): nothing to gather on
						T.eq(dw[t.sameTag], nil, c .. " " .. name)
					end
				end
			end
		end
	end
end)

-- the values written out, so a change to the table shows here
local EXPECT = {
	-- heavy industry: a little off towns (SOMEWHAT_FAR, weaker than base FAR)
	bricks_works = { TOWN = -0.5 }, cement_plant = { TOWN = -0.5 }, chemical_plant = { TOWN = -0.5 },
	glass_works = { TOWN = -0.5 }, oil_refinery = { TOWN = -0.5 }, steel_mill = { TOWN = -0.5 },
	vehicle_factory = { TOWN = 1 }, machine_factory = { TOWN = 1 }, tool_factory = { TOWN = 1 },
	textile_factory = { TOWN = 1 }, weaving_mill = { TOWN = 1 }, tire_factory = { TOWN = 1 },
	paper_mill = { TOWN = 0.5 }, saw_mill = { TOWN = 0.5 },
	brewery = { TOWN = 1 }, food_factory = { TOWN = 1 }, furniture_factory = { TOWN = 2 }, printing_press = { TOWN = 2 },
	farm = { TOWN = -0.5, TYPE_RAW = 0, OUTPUT_GRAIN = 1 },
	livestock_farm = { TOWN = -0.5, TYPE_RAW = 0, OUTPUT_MEAT = 1 },
	cotton_farm = { TOWN = -0.5, TYPE_RAW = 0, OUTPUT_WOOL = 1 },
	forest = { TOWN = -1, TYPE_RAW = 0, OUTPUT_LOGS = 1 },
	rubber_farm = { TOWN = -1, TYPE_RAW = 0, OUTPUT_RUBBER = 1 },
	coal_mine = { TOWN = -1, TYPE_RAW = 0, OUTPUT_COAL = 1 },
	iron_ore_mine = { TOWN = -1, TYPE_RAW = 0, OUTPUT_IRON_ORE = 1 },
	quarry = { TOWN = -1, TYPE_RAW = 0, OUTPUT_STONE = 1 },
	clay_pit = { TOWN = -1, TYPE_RAW = 0, OUTPUT_CLAY = 1 },
	-- their output tags are shared with water industries: no gathering key
	sand_pit = { TOWN = -1, TYPE_RAW = 0, OUTPUT_SAND = "none" },
	oil_well = { TOWN = -1, TYPE_RAW = 0, OUTPUT_CRUDE_OIL = "none" },
	-- water industries as base has them
	fishing_grounds = { TOWN = 1 }, oil_platform = { TOWN = -2 }, sand_excavator = { TOWN = 0 },
}

T.test("all climate: the weights of the design table", function()
	local d = run(economy("all"), {}, false, "economy/all.eco.lua")
	for name, keys in pairs(EXPECT) do
		for k, v in pairs(keys) do
			local got = d.placementParams[name].distanceWeights[k]
			if v == "none" then T.eq(got, nil, name .. " " .. k) else T.eq(got, v, name .. " " .. k) end
		end
	end
end)

T.test("every climate: a gathering tag is carried by its own type only", function()
	for _, c in ipairs(CLIMATES) do
		local d = run(economy(c), {}, false, "economy/" .. c .. ".eco.lua")
		for name, t in pairs(plan.TYPES) do
			if t.sameTag and d.placementParams[name] then
				for other, p in pairs(d.placementParams) do
					if other ~= name then T.eq(count(p.tags, t.sameTag), 0, c .. ": " .. other .. " carries " .. t.sameTag) end
				end
			end
		end
	end
end)

T.test("base's raw industries no longer push each other away, and keep off towns", function()
	local d = run(economy("temperate"))
	for _, name in ipairs({ "farm", "livestock_farm", "cotton_farm", "forest", "coal_mine", "iron_ore_mine", "quarry", "clay_pit", "sand_pit", "oil_well" }) do
		local dw = d.placementParams[name].distanceWeights
		T.eq(dw.TYPE_RAW, 0, name)
		T.truthy(dw.TOWN < 0, name .. " TOWN stays negative")
	end
	-- coal and iron mines keep off towns more than base's SOMEWHAT_FAR
	T.eq(d.placementParams.coal_mine.distanceWeights.TOWN, plan.FAR)
	T.eq(d.placementParams.coal_mine.distanceWeights.OUTPUT_COAL, plan.CLOSE)
	-- the other processing industries lean towards towns
	for _, name in ipairs({ "vehicle_factory", "machine_factory", "tool_factory", "textile_factory", "weaving_mill", "saw_mill" }) do
		T.truthy(d.placementParams[name].distanceWeights.TOWN > 0, name)
	end
	-- heavy industry stays a little off towns, less than in base (DONT_CARE
	-- drew steel mills too close in the measurement)
	for _, name in ipairs({ "bricks_works", "chemical_plant", "glass_works", "oil_refinery", "steel_mill" }) do
		T.eq(d.placementParams[name].distanceWeights.TOWN, plan.SOMEWHAT_FAR, name)
		T.truthy(plan.SOMEWHAT_FAR < 0 and plan.SOMEWHAT_FAR > plan.FAR, name)
	end
end)

T.test("livestock farms get the meat tag once, also when the economy is read again", function()
	local d = run(economy("dry"))
	T.eq(count(d.placementParams.livestock_farm.tags, "OUTPUT_MEAT"), 1)
	T.eq(d.placementParams.livestock_farm.distanceWeights.OUTPUT_MEAT, plan.CLOSE)
	local again, w = run(d)
	T.eq(count(again.placementParams.livestock_farm.tags, "OUTPUT_MEAT"), 1)
	T.eq(again.placementParams.livestock_farm.distanceWeights.TOWN, plan.SOMEWHAT_FAR)
	T.eq(w.logsWith("0 types changed"), 1)
	T.eq(w.logsWith("kept:"), 0)
end)

T.test("climates without a type: counted absent, nothing added; rubber only where its tag is", function()
	local d, w = run(economy("temperate"))
	T.eq(d.placementParams.cement_plant, nil)
	T.eq(d.placementParams.rubber_farm, nil)
	T.eq(w.logsWith("not in this climate"), 1)
	local tr = run(economy("tropic"))
	T.eq(tr.placementParams.rubber_farm.distanceWeights.OUTPUT_RUBBER, plan.CLOSE)
	T.eq(tr.placementParams.clay_pit, nil)
end)

T.test("other mods: their own types untouched, their values on base types kept and logged", function()
	local e = economy("temperate")
	e.placementParams.modded_mine = { tags = { "TYPE_RAW", "OUTPUT_GOLD" }, distanceWeights = { TOWN = -2, TYPE_RAW = -2 } }
	e.placementParams.coal_mine.distanceWeights.TOWN = 1.5
	e.placementParams.farm.distanceWeights.OUTPUT_GRAIN = -1
	local before = copy(e.placementParams.modded_mine)
	local d, w = run(e)
	T.truthy(same(d.placementParams.modded_mine, before))
	T.eq(d.placementParams.coal_mine.distanceWeights.TOWN, 1.5)
	-- the rest of the coal mine still changes
	T.eq(d.placementParams.coal_mine.distanceWeights.TYPE_RAW, 0)
	T.eq(d.placementParams.farm.distanceWeights.OUTPUT_GRAIN, -1)
	T.eq(w.logsWith("coal_mine kept TOWN=1.5"), 1)
	T.eq(w.logsWith("farm kept OUTPUT_GRAIN=-1"), 1)
end)

T.test("a type without distanceWeights, or an economy without placementParams: left alone, logged", function()
	local e = economy("temperate")
	e.placementParams.farm = { tags = { "TYPE_RAW" } }
	local d, w = run(e)
	T.eq(d.placementParams.farm.distanceWeights, nil)
	T.eq(w.logsWith("farm: no distanceWeights"), 1)
	local bare = { cargoCategories = {} }
	local d2, w2 = run(bare)
	T.eq(d2.placementParams, nil)
	T.eq(w2.logsWith("nothing changed (no placementParams)"), 1)
	-- a non-table placement param (a broken mod) does not stop the others
	local e3 = economy("temperate")
	e3.placementParams.quarry = "broken"
	local d3 = run(e3)
	T.eq(d3.placementParams.quarry, "broken")
	T.eq(d3.placementParams.coal_mine.distanceWeights.TOWN, plan.FAR)
end)

T.test("a gathering tag the type lacks: nothing added, logged; a value equal to ours passes quietly", function()
	local e = economy("temperate")
	e.placementParams.coal_mine.tags = { "INPUT_TOOLS", "TYPE_RAW" }
	e.placementParams.quarry.distanceWeights.TOWN = plan.FAR
	local d, w = run(e)
	T.eq(d.placementParams.coal_mine.distanceWeights.OUTPUT_COAL, nil)
	T.eq(d.placementParams.coal_mine.distanceWeights.TYPE_RAW, 0)
	T.eq(w.logsWith("coal_mine kept no tag OUTPUT_COAL"), 1)
	T.eq(d.placementParams.quarry.distanceWeights.TOWN, plan.FAR)
	T.eq(w.logsWith("quarry kept"), 0)
end)

T.test("off: no modifier, the economy as base has it", function()
	local e = economy("subarctic")
	local d = run(e, { industry_spawn_weights = 1 })
	T.truthy(same(d.placementParams, BASE.subarctic))
end)

T.test("development modes: only with the development test tools on", function()
	-- "none" without the tools: still rewritten
	local d = run(economy("temperate"), { industry_spawn_weights__weights = 3 }, false)
	T.eq(d.placementParams.coal_mine.distanceWeights.TOWN, plan.FAR)
	-- "none" with the tools: base's weights, to compare with
	local d2, w2 = run(economy("temperate"), { industry_spawn_weights__weights = 3 }, true)
	T.truthy(same(d2.placementParams, BASE.temperate))
	T.eq(w2.logsWith("(none): left as base has it"), 1)
	-- "type" with the tools: the type's own name, no tag added
	local d3, w3 = run(economy("temperate"), { industry_spawn_weights__weights = 2 }, true)
	T.eq(w3.logsWith("+tag"), 0)
	-- the types without a tag key gather by name here
	T.eq(d3.placementParams.oil_well.distanceWeights.oil_well, plan.CLOSE)
	T.eq(d3.placementParams.coal_mine.distanceWeights.coal_mine, plan.CLOSE)
	T.eq(d3.placementParams.coal_mine.distanceWeights.OUTPUT_COAL, nil)
	T.eq(d3.placementParams.livestock_farm.distanceWeights.livestock_farm, plan.CLOSE)
	T.eq(count(d3.placementParams.livestock_farm.tags, "OUTPUT_MEAT"), 0)
	-- the processing types do not gather
	T.eq(d3.placementParams.steel_mill.distanceWeights.steel_mill, nil)
end)

------------------------------------------------------------------------
-- probe: pure parts
------------------------------------------------------------------------

T.test("probe stats: median of odd and even lists, empty is nil", function()
	local s = probe.stats({ 5, 1, 3 })
	T.eq(s.min, 1); T.eq(s.med, 3); T.eq(s.max, 5); T.eq(s.n, 3)
	T.eq(probe.stats({ 4, 1, 3, 2 }).med, 2.5)
	T.eq(probe.stats({}), nil)
	T.eq(probe.stats(nil), nil)
end)

T.test("probe distinct and nearest", function()
	T.eq(probe.distinct({ { 0, 0 }, { 10, 10 }, { 500, 0 } }), 2)
	T.eq(probe.distinct({}), 0)
	T.eq(probe.nearest(0, 0, { { 300, 400 }, { 600, 800 } }), 500)
	T.eq(probe.nearest(0, 0, {}), nil)
end)

T.test("probe jobs: defaults of the climate, asked towns and types, caps and the ask count", function()
	local types = { "coal_mine", "farm", "steel_mill" }
	local jobs, n, notes = probe.jobs(nil, { 1, 2 }, types)
	T.eq(n, probe.N)
	-- the default types the climate has, each with every town
	T.eq(#jobs, 6)
	T.eq(jobs[1].tag, "farm"); T.eq(jobs[1].town, 1); T.eq(jobs[2].town, 2)
	T.truthy(#notes > 0, "the defaults the climate lacks are noted")
	jobs, n = probe.jobs({ towns = 2, types = { "coal_mine", "coal_mine", "gold_mine" }, n = 500 }, { 1, 2 }, types)
	T.eq(#jobs, 1); T.eq(jobs[1].town, 2); T.eq(jobs[1].tag, "coal_mine")
	T.eq(n, probe.N_MAX)
	T.eq(select(2, probe.jobs({ n = -3 }, { 1 }, types)), 1)
	local many = {}
	for i = 1, 20 do many[i] = i end
	jobs, _, notes = probe.jobs({ types = "farm" }, many, types)
	T.eq(#jobs, probe.TOWNS_MAX)
	T.truthy(notes[#notes]:find("towns cut", 1, true))
	local none, why = probe.jobs({ towns = { 99 } }, { 1 }, types)
	T.eq(none, nil); T.eq(why, "no town to ask")
	none, why = probe.jobs({ types = { "gold_mine" } }, { 1 }, types)
	T.eq(none, nil); T.eq(why, "no type to ask")
	none, why = probe.jobs({}, {}, {})
	T.eq(none, nil)
end)

T.test("probe line: distances to the town and to the nearest of the same type", function()
	local line = probe.line({ town = 5, tag = "coal_mine" }, "Ashby", { 0, 0 },
		{ { 3000, 4000 }, { 0, 1000 }, { 0, 1010 } }, 4, { { 0, 2000 } }, "TOWN=-1", 0)
	T.truthy(line:find("probe coal_mine near town 5 (Ashby): 4 asked, 3 spots (2 distinct)", 1, true), line)
	T.truthy(line:find("town m min 1000 med 1010 max 5000", 1, true), line)
	T.truthy(line:find("same type (1 now) m min 990 med 1000 max 3606", 1, true), line)
	local none = probe.line({ town = 5, tag = "farm" }, "Ashby", nil, {}, 4, {}, "unknown", 1)
	T.truthy(none:find("0 spots (0 distinct); town m town position unknown; same type (0 now) m none", 1, true), none)
end)

T.test("weights text: keys sorted, empty and non-tables", function()
	T.eq(probe.weightsText({ TYPE_RAW = 0, TOWN = -1, OUTPUT_COAL = 1 }), "OUTPUT_COAL=1 TOWN=-1 TYPE_RAW=0")
	T.eq(probe.weightsText({}), "none")
	T.eq(probe.weightsText(nil), "unknown")
end)

------------------------------------------------------------------------
-- probe: the game script
------------------------------------------------------------------------

local ID = "hummer_age_of_mobility"
local realTime = os.time
local now = 2000000

-- towns 50 (0, 0) and 51 (20000, 0); a coal mine (100) at (0, 3000);
-- vanilla's placement hands back w.spots in turn (nil = no place)
local function game(o)
	o = o or {}
	local w = T.mock.world()
	w.modParams = { dev_tests = o.dev == false and 1 or 2 }
	w.add(50, "TOWN", {})
	w.components[50].BOUNDING_VOLUME = { bbox = { min = { x = -100, y = -100 }, max = { x = 100, y = 100 } } }
	w.add(51, "TOWN", {})
	w.components[51].BOUNDING_VOLUME = { bbox = { min = { x = 19900, y = -100 }, max = { x = 20100, y = 100 } } }
	w.add(100, "INDUSTRY", { construction = 200 })
	w.add(200, "CONSTRUCTION", { fileName = "industry/coal_mine.con", transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 3000, 0, 1 } })
	api.res.constructionRep = {
		find = function(name) return name == "industry/coal_mine.con" and 1 or -1 end,
		get = function(_id) return { placementTag = "coal_mine", isIndustry = true, description = { name = "Coal mine" } } end,
	}
	api.res.getBaseConfig = function() return { economyId = "temperate" } end
	api.res.economyRep = {
		find = function() return 3 end,
		get = function() return { placementParams = {
			coal_mine = { distanceWeights = o.weights or { TOWN = -1, TYPE_RAW = 0, OUTPUT_COAL = 1 } },
			farm = {}, steel_mill = {},
		} } end,
	}
	w.spots = o.spots or { { 0, 1000 }, { 0, 2000 } }
	w.asked = 0
	api.engine.util.proposal = {
		makeIndustrySpawnProposal = function(tag, town)
			w.asked = w.asked + 1
			w.lastAsk = { tag, town }
			local s = w.spots[(w.asked - 1) % #w.spots + 1]
			if s == false then return nil end
			return { toAdd = T.mock.userdata({ { transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, s[1], s[2], 0, 1 } } }) }
		end,
	}
	api.cmd.sendCommand = function(c) w.sent[#w.sent + 1] = c end
	local function script()
		package.loaded[T.registry.modulePath("industry_spawn_weights")] = nil
		return T.gameScript({ T.feature("industry_spawn_weights"), T.feature("dev_tests") }, w)
	end
	w.tick = function()
		now = now + 1
		script().update(nil, w.state, 1)
	end
	w.event = function(p, sc)
		return (sc or script()).handleEvent(nil, w.state, "", ID, probe.EV, p)
	end
	w.script = script
	return w
end

T.test("probe with the tools off: refused with one line per Lua state, nothing asked", function()
	os.time = function() return now end
	require("hummer_age_of_mobility::/features/dev_tests/switch.lua")._reset()
	local w = game({ dev = false })
	local sc = w.script()
	w.event({}, sc)
	w.event({}, sc)
	w.tick()
	T.eq(w.asked, 0)
	T.eq(w.logsWith("dev_tests: industry_spawn_weights.probe ignored: the development test tools are off"), 1)
	-- nothing was queued: the tools switched on later find no probe
	w.modParams.dev_tests = 2
	w.tick()
	T.eq(w.asked, 0)
	os.time = realTime
end)

T.test("probe: one pair a second, distances logged, nothing built, state emptied", function()
	os.time = function() return now end
	local w = game()
	w.event({ types = { "coal_mine" }, n = 4 })
	T.eq(w.logsWith("probe start: 2 pairs x 4 asks, weights tag"), 1)
	T.eq(w.asked, 0, "the event only queues")
	w.tick()
	T.eq(w.asked, 4)
	T.eq(w.lastAsk[1], "coal_mine"); T.eq(w.lastAsk[2], 50)
	local line = w.logs[#w.logs]
	T.truthy(line:find("probe coal_mine near town 50", 1, true), line)
	T.truthy(line:find("4 asked, 4 spots (2 distinct)", 1, true), line)
	T.truthy(line:find("town m min 1000 med 1500 max 2000", 1, true), line)
	T.truthy(line:find("same type (1 now) m min 1000 med 1500 max 2000", 1, true), line)
	T.truthy(line:find("weights OUTPUT_COAL=1 TOWN=-1 TYPE_RAW=0", 1, true), line)
	-- a second event while it runs does not start another
	w.event({})
	T.eq(w.logsWith("probe already running, 1 pairs left"), 1)
	w.tick()
	T.eq(w.lastAsk[2], 51)
	T.eq(w.logsWith("probe done"), 1)
	T.eq(#w.sent, 0, "nothing sent, nothing built")
	w.tick()
	T.eq(w.asked, 8, "nothing left to ask")
	-- the state is empty again: a new probe can start
	w.event({ types = "coal_mine", towns = 50, n = 1 })
	T.eq(w.logsWith("probe start: 1 pairs x 1 asks"), 1)
	os.time = realTime
end)

T.test("probe: no place found and unreadable weights still give a line", function()
	os.time = function() return now end
	local w = game({ spots = { false }, weights = T.mock.userdata({}) })
	w.event({ types = "coal_mine", towns = 51, n = 3 })
	w.tick()
	local line = w.logs[#w.logs - 1]
	T.truthy(line:find("3 asked, 0 spots (0 distinct)", 1, true), line)
	T.truthy(line:find("weights none", 1, true), line)
	os.time = realTime
end)

T.test("probe: nothing to ask is logged, the state stays empty", function()
	os.time = function() return now end
	local w = game()
	w.event({ types = { "gold_mine" } })
	T.eq(w.logsWith("probe not started: no type to ask"), 1)
	w.tick()
	T.eq(w.asked, 0)
	os.time = realTime
end)

T.test("probe: weights read key by key from the engine's map; the tools off holds it, on again goes on", function()
	os.time = function() return now end
	local w = game({ weights = T.mock.userdata({ TOWN = -1, TYPE_RAW = 0, OUTPUT_COAL = 1, coal_mine = 1 }) })
	w.event({ types = "coal_mine", n = 1 })
	w.tick()
	T.truthy(w.logsWith("weights OUTPUT_COAL=1 TOWN=-1 TYPE_RAW=0 coal_mine=1") == 1, "the key by key read")
	w.modParams.dev_tests = 1
	w.tick()
	T.eq(w.asked, 1, "held while the tools are off")
	w.modParams.dev_tests = 2
	w.tick()
	T.eq(w.asked, 2)
	T.eq(w.logsWith("probe done"), 1)
	os.time = realTime
end)

T.test("probe: a pair whose calls fail is dropped, the next one runs; switched off, nothing is left", function()
	os.time = function() return now end
	local w = game()
	w.event({ types = "coal_mine", n = 1 })
	local real = api.engine.util.proposal.makeIndustrySpawnProposal
	api.engine.util.proposal.makeIndustrySpawnProposal = function() error("engine says no") end
	w.tick()
	api.engine.util.proposal.makeIndustrySpawnProposal = real
	-- the spawnProposal helper swallows the error: the pair still logs, with no spots
	T.eq(w.logsWith("1 asked, 0 spots"), 1)
	w.tick()
	T.eq(w.asked, 1)
	-- onDisable empties the state: on again, nothing runs
	w.event({ types = "coal_mine", n = 1 })
	w.modParams.industry_spawn_weights = 1
	w.tick()
	w.modParams.industry_spawn_weights = 2
	w.tick(); w.tick()
	T.eq(w.asked, 1, "the dropped probe does not come back")
	os.time = realTime
end)
