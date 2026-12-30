-- The big events' halls: each building's file, who it lets in at which
-- stage, and vanilla's own scripts on it when they are at hand
-- (AOM_BASE_FILES: a folder with the game's content and scripts folders
-- unpacked, AOM_TL: the tl.lua that comes with the game).
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local site = require(ROOT .. "site/site.lua")
local EXPO = kinds.byId.expo

local function file(name)
	local env = setmetatable({ _ = function(key) return key end }, { __index = _G })
	assert(loadfile(T.root .. "/content/features/expo/" .. name, "t", env))()
	return env.data()
end

local function walk(v, fn, seen)
	seen = seen or {}
	if type(v) == "string" then return fn(v) end
	if type(v) ~= "table" or seen[v] then return end
	seen[v] = true
	for k, x in pairs(v) do walk(k, fn, seen) walk(x, fn, seen) end
end

T.test("the numbers agreed on", function()
	local t = EXPO.tuning
	T.eq(t.offerFrom, 1960); T.eq(t.offerTo, 1966); T.eq(t.rankFrom, 3); T.eq(t.rankTo, 7)
	T.eq(t.answerMonths, 12); T.eq(t.prepareMonths, 60); T.eq(t.openMonths, 12)
	T.eq(#t.materials, 2); T.eq(t.materials[1].amount, 400); T.eq(t.materials[2].amount, 400)
	T.eq(t.batch * t.cycles, 4000); T.eq(t.stock, 200)
	T.eq(t.openCapacity, 10000); T.eq(t.openWeight, 10); T.eq(t.shutCapacity, 1); T.eq(t.experience, 10); T.eq(t.reputationLeft, 0.5); T.eq(t.stopRadius, 60)
end)

T.test("X5, X16: the building's file: two materials, a rule each, free, in no menu, not counted as a landmark", function()
	for _, k in ipairs(kinds.LIST) do
		local con = file("site/" .. k.id .. "_site.con.lua")
		local b = con.metadata.constructionConfig
		T.eq(b.numLevels, 4); T.eq(#b.requirements, 2)
		T.eq(b.requirements[1].cargoType, "::/cargos/steel/steel.cargo"); T.eq(b.requirements[2].cargoType, "::/cargos/planks/planks.cargo")
		for i = 1, 2 do
			T.eq(b.requirements[i].amount, 400); T.eq(b.stocks[i].cargoType, b.requirements[i].cargoType)
			T.eq(b.stocks[i].type, "INPUT_STOCK"); T.eq(b.stocks[i].capacity, 200)
			T.eq(b.rules[i].capacity, 1000); T.eq(#b.rules[i].input, 1)
			for j = 1, 2 do T.eq(b.rules[i].input[1][j], i == j and 4 or 0) end
		end
		T.eq(next(b.effects), nil); T.eq(con.metadata.company, nil, "no rank, no permit"); T.eq(con.menuCategory, nil); T.eq(con.constructionTemplate, nil)
		T.eq(con.updateScript.params.kind, k.id); T.eq(con.updateScript.params.customTerrain, k.id == "games" or nil); T.eq(con.updateScript.params.constructionConfig, b); T.eq(con.updateScript.params.metadata.constructionConfig, b)
		T.truthy(not k.con:find("::/landmarks", 1, true))
		T.eq(k.con, ROOT .. "site/" .. k.id .. "_site.con", "saved with the building")
		T.eq(con.description.name, "hummer_age_of_mobility_expo__s__" .. k.id .. "_place_name")
		local strings = T.feature("expo").strings
		walk(con, function(s)
			local key = s:match("^hummer_age_of_mobility_expo__s__(.+)$")
			if key then T.truthy(strings[key], key) end
			if s:find("%.%a+$") then T.truthy(s:find("::/", 1, true), "relative: " .. s) end
		end)
		T.eq(type(T.mock.useFn(con.updateScript.fileName)), "function")
	end
end)

T.test("X12: the building's file reads the same in a released build", function()
	local function names() local out = {} for _, k in ipairs(kinds.LIST) do walk(file("site/" .. k.id .. "_site.con.lua"), function(s) out[#out + 1] = s end) end table.sort(out) return table.concat(out, "|") end
	local dev, released = names(), nil
	T.released(function() released = names() end)
	T.eq(released, dev)
end)

------------------------------------------------------------------------
-- the updateFn over a stand-in for vanilla's
------------------------------------------------------------------------

local function build(params)
	local w = T.mock.world()
	local asked = {}
	w.modules["/scripts/util.tl"] = { useFn = function(ref)
		asked[#asked + 1] = ref
		return function(captured, p)
			local b = captured.constructionConfig
			b.level = p.level or 0
			b.effects = {}
			return { cost = 0, metadata = { constructionConfig = b }, subconstructions = { {
				models = { { id = "opera_house.mdl" }, { id = "::/assets/x.mdl" } }, groundFaces = { { modes = { { key = captured.miscConfig.groundTexture } } }, { modes = { { key = "lvl4.gtex" } } } },
				byName = { ["opera_house_lvl1.mdl"] = 1 },
				personCapacity = { type = "COMMERCIAL", capacity = captured.miscConfig.commercialCapacity },
			}, { models = {} } } }
		end
	end }
	local con = file("site/expo_site.con.lua")
	local r = T.mock.useFn(con.updateScript.fileName)(con.updateScript.params, params)
	T.eq(asked[1], "::/landmarks/opera_house/opera_house.script@updateFn")
	T.eq(con.metadata.constructionConfig.level, 1, "the file's own is not written to")
	return r, r.subconstructions[1].personCapacity
end

T.test("X6, X8: few are let in but while it is open, then ten thousand, on foot and by public transport", function()
	for _, params in ipairs({ { seed = 1 }, { seed = 1, level = 1 }, { seed = 1, level = 3 }, { seed = 1, level = 4 }, { level = 3, expo_open = 1 }, { level = 4, expo_cars = 1 }, { level = 4, expo_open = 2 }, { level = 4, expo_open = 3 } }) do
		local r, pc = build(params)
		T.eq(pc.capacity, 1); T.eq(pc.destinationWeight, 1); T.eq(table.concat(pc.disallowedMoveModes, ","), "DRIVE")
		T.eq(r.metadata.constructionConfig.level, params.level or 0)
	end
	local _, pc = build(site.params(7, 4, { open = true }))
	T.eq(pc.capacity, 10000); T.eq(pc.destinationWeight, 10); T.eq(table.concat(pc.disallowedMoveModes, ","), "DRIVE")
	_, pc = build(site.params(7, 4, { open = true, cars = true }))
	T.eq(pc.capacity, 10000); T.eq(pc.disallowedMoveModes, nil)
	_, pc = build(site.params(7, 4, { open = false }))
	T.eq(pc.capacity, 1)
	-- the stadium over: in use; but not while it is unfinished
	local GAMES = kinds.byId.games
	T.eq(site.places(GAMES, { expo_open = 2 }, 4).capacity, 500); T.eq(site.places(GAMES, { expo_open = 2 }, 3).capacity, 1)
	T.eq(site.places(GAMES, { expo_open = 1 }, 4).capacity, 10000); T.eq(site.places(GAMES, {}, 4).capacity, 1)
end)

T.test("vanilla's file names are made whole, ours and others' left", function()
	local r = build({ seed = 1, level = 4 })
	local s = r.subconstructions[1]
	T.eq(s.models[1].id, "::/landmarks/opera_house/opera_house.mdl"); T.eq(s.models[2].id, "::/assets/x.mdl")
	T.eq(s.groundFaces[1].modes[1].key, "::/landmarks/opera_house/opera_house_fill.gtex"); T.eq(s.groundFaces[2].modes[1].key, "::/landmarks/opera_house/lvl4.gtex")
	T.eq(s.byName["::/landmarks/opera_house/opera_house_lvl1.mdl"], 1); T.eq(s.byName["opera_house_lvl1.mdl"], nil)
end)

T.test("the params of a hall built anew: always the level, nothing of the town or the dates", function()
	local p = site.params(nil, 4, { open = true, cars = false })
	T.eq(p.seed, 1); T.eq(p.level, 4); T.eq(p.expo_open, 1); T.eq(p.expo_cars, nil)
	local n = 0
	for _ in pairs(p) do n = n + 1 end
	T.eq(n, 3)
	T.eq(site.params(1, 4, { after = true }).expo_open, 2); T.eq(site.state({ expo_open = 2 }).after, true); T.eq(site.state({ expo_open = 2 }).open, false); T.eq(site.state(p).after, false)
	T.eq(site.state(nil).open, false); T.eq(site.state({ expo_cars = 1 }).cars, false); T.eq(site.state(p).open, true)
end)

------------------------------------------------------------------------
-- vanilla's own scripts
------------------------------------------------------------------------

local base, tlPath = os.getenv("AOM_BASE_FILES"), os.getenv("AOM_TL")
local withVanilla = base and tlPath
if not withVanilla then print("SKIP expo_site X4, X5, vanilla's own scripts on the halls: AOM_BASE_FILES and AOM_TL not set") end
for _, K in ipairs(withVanilla and kinds.LIST or {}) do
	T.test("X4, X5: vanilla's scripts build it stage by stage from what is delivered, and leave the open hall alone: " .. K.id, function()
		local tl = assert(loadfile(tlPath))()
		local loaded = {}
		local function find(name)
			local dir, rest = name:gsub("^::", ""):match("^/([^/]+)/(.*)$")
			for _, p in ipairs({ "/scripts/scripts/" .. rest, "/content/" .. dir .. "/" .. rest, "/content/" .. dir .. "/" .. dir .. "/" .. rest, "/content" .. K.looks.folder:gsub("^::", "") .. rest, "/content" .. K.looks.folder:gsub("^::", "") .. K.looks.folder:match("([^/]+)/$") .. "/" .. rest }) do
				for _, ext in ipairs({ "", ".lua" }) do
					local f = p:find("%.%a+$") and io.open(base .. p .. ext)
					if f then
						local s = f:read("*a")
						f:close()
						if s then return s, p end
					end
				end
			end
			error("no base file " .. name)
		end
		local env
		local function vanilla(name)
			if loaded[name] then return loaded[name] end
			local s, p = find(name)
			if p:find("%.tl$") then s = assert((tl.gen(s))) end
			local e = setmetatable({}, { __index = env })
			local r = assert(load(s, "@" .. p, "t", e))()
			if e.data ~= nil and r == nil then r = e.data() end
			loaded[name] = r
			return r
		end
		local w = T.mock.world()
		local strings = setmetatable({ starts = function(s, x) return s:sub(1, #x) == x end }, { __index = string })
		env = setmetatable({ ug_require = vanilla, require = vanilla, _ = function(s) return s end, string = strings,
			orderedPairs = function(t)
				local keys, i = {}, 0
				for k in pairs(t) do keys[#keys + 1] = k end
				table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
				return function() i = i + 1 if keys[i] ~= nil then return keys[i], t[keys[i]] end end
			end }, { __index = _G })
		-- the hall as the engine would have it
		local con = file("site/" .. K.id .. "_site.con.lua")
		w.modules["/scripts/util.tl"] = { useFn = function(ref) return vanilla((ref:gsub("@.*$", ".lua")))[ref:match("@(.*)$")] end }
		local updateFn = T.mock.useFn(con.updateScript.fileName)
		local result
		local function place(params)
			result = updateFn(con.updateScript.params, params)
			w.add(10, "CONSTRUCTION", { fileName = K.con, transf = {}, params = params, subconstructions = { 11 }, persistentMetadata = result.metadata })
			return result.metadata.constructionConfig.level
		end
		local factor = 1
		api.res.getBaseConfig = function() return { advancedOptions = { landmarkResources = factor } } end
		api.res.cargoTypeRep = { find = function(name) return name:find("steel") and 3 or name:find("planks") and 4 or -1 end }
		api.engine.system.streetConnectorSystem = {
			forEachConstructionWithMetadata = function(_, _, _, fn) fn(10, w.components[10].CONSTRUCTION, 1) end,
			getConstructionEntityForSubconstruction = function() return 10 end,
			getConstructionClosestTown = function() return 1 end,
		}
		api.type.SimpleProposal = { new = function() return {} end, ConstructionEntity = { new = function() return {} end } }
		api.cmd.makeWorldBuildProposalCmd = function(p) return { kind = "build", p = p } end
		api.engine.getRevision = function() return { num = { 1, 0, 0 } } end
		local landmarks, state = vanilla("::/landmarks/landmarks.script.tl"), T.mock.engineState()
		state.data = {}
		local function step()
			w.sent = {}
			landmarks.update({}, state, 0.2)
			for _, c in ipairs(w.sent) do if c.kind == "build" then return place(c.p.constructionsToAdd[1].params) end end
		end
		local id = 1000
		local function eat(n, cargo)
			local items = {}
			for i = 1, n do
				id = id + 1
				w.add(id, "SIM_CARGO", { cargoType = cargo })
				items[i] = id
			end
			landmarks.handleEvent({}, state, "", "StockListSystem", "ItemsAboutToBeConsumed", { items = { { 11, items } } })
		end
		-- every name whole, places for one, stocks and rules while it is built
		local function check(level)
			local s = result.subconstructions[1]
			walk(result, function(v) if v:find("%.%a+$") then T.truthy(v:find("::/", 1, true), "relative: " .. v) end end)
			T.eq(s.personCapacity.capacity, 1); T.eq(s.personCapacity.type, (level > 0 and level < 4) and "INDUSTRIAL" or "COMMERCIAL")
			T.eq(#s.rules, (level > 0 and level < 4) and 2 or 0); T.eq(result.cost, 0)
			-- where people go in is where stops are looked for
			local lane = s.laneLists[#s.laneLists]
			local first = lane.nodes[1][1]
			T.near(first[1], K.looks.entrance[1], 0.1); T.near(first[2], K.looks.entrance[2], 0.1)
		end
		T.eq(place({ seed = 1 }), 0); check(0)
		T.eq(step(), 1); check(1); T.eq(step(), nil)
		-- one material alone goes half the way, however much of it
		eat(266, 3); T.eq(step(), nil); eat(1, 3); T.eq(step(), 2); check(2)
		eat(500, 3); T.eq(step(), nil, "400 of them count")
		eat(134, 4); T.eq(step(), 3); check(3)
		eat(265, 4); T.eq(step(), nil); eat(1, 4); T.eq(step(), 4); check(4)
		place(site.params(1, 4, { open = true }))
		T.eq(result.subconstructions[1].personCapacity.capacity, 10000); T.eq(result.subconstructions[1].personCapacity.type, "COMMERCIAL")
		T.eq(step(), nil, "open: vanilla does nothing more")
		place(site.params(1, 4, { open = false }))
		T.eq(step(), nil); T.eq(result.subconstructions[1].personCapacity.capacity, 1)
		place(site.params(1, 4, { after = true }))
		T.eq(step(), nil); T.eq(result.subconstructions[1].personCapacity.capacity, K.tuning.afterCapacity)
		-- a difficulty without materials: complete at once
		factor, state.data = 0, {}
		place({ seed = 1 })
		T.eq(step(), 4)
	end)
end
