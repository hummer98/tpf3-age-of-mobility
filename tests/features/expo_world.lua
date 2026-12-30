-- A save with towns, a calendar and room for a big event's hall, for the
-- tests of the feature expo; not a test file itself. Given T, returns the
-- helpers.
local T = ...

local ROOT = "hummer_age_of_mobility::/features/expo/"
local kinds = require(ROOT .. "kinds.lua")
local reads = require(ROOT .. "world.lua")
local EXPO = kinds.byId.expo
local MONTH = 100000
local function at(y, m) return y * 12 + m - 1 end

------------------------------------------------------------------------
-- a world with towns, a calendar and room for a hall
------------------------------------------------------------------------

local function transf(x, y, degrees)
	local a = math.rad(degrees or 0)
	local c, s = math.cos(a), math.sin(a)
	return {
		getTransl = function() return { x = x, y = y, z = 0 } end,
		cols = function(_, i) return i == 0 and { x = c, y = s } or i == 1 and { x = -s, y = c } or error("cols " .. tostring(i)) end,
	}
end

-- a landmark's experience, as vanilla's level 5 at 8000 and 7 at 20000: any
-- rising steps will do
local function levelAt(xp) return math.floor(xp / 1000) + 1 end

-- year, month: the calendar's at the start. towns: { residents, ... }, ids
-- from 1; id 7's middle is at x = 7000
-- games: the international games too; without it they are over, for the
-- tests of the fair alone
local function world(year, month, towns, games)
	local w = T.mock.world()
	w.modParams = { dev_tests = 2 }
	if not games then w.state.data = { f = { expo = { kinds = { games = { phase = "none" } } } }, v = { expo = 1 } } end
	w.first, w.xp, w.score, w.halls, w.landmarks = at(year, month or 1), {}, {}, {}, {}
	w.sensitivity, w.factor, w.nextId = 1, 1, 500
	api.engine.util.getCalendarDate = function(t)
		if w.noDate then error("no date") end
		local n = w.first + math.floor(t / MONTH)
		return { year = math.floor(n / 12), month = n % 12 + 1, day = 1 }
	end
	local sizes = {}
	for id, n in ipairs(towns or { 900, 800, 700, 600, 500, 400, 300, 200, 100 }) do
		w.add(id, "TOWN", { developmentActive = true })
		sizes[id] = T.mock.userdata({ n, 50 * id, 9000 - n })
		w.xp[id], w.score[id] = 4000, 0.8
	end
	w.sizes = sizes
	api.engine.system.townBuildingSystem.getTown2personCapacitiesMap = function() return sizes end
	api.engine.util.town.getClosestTown = function(p)
		if w.noTown then error("no town") end
		return math.floor(p.x / 1000 + 0.5)
	end
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name) return name end }
	-- vanilla's states, by the script's name; native where the engine has it
	local function script(name, get)
		w.components[name] = { GAME_SCRIPT = { state_native = { findPath = function(_, path)
			local v = get()
			for _, k in ipairs(path) do v = v and v[k] end
			return v ~= nil and { asTable = function() return T.mock.deepcopy(v) end } or nil
		end } } }
	end
	script("::/game_mechanics/towns/town_cargo.gs", function()
		local s = {}
		for id, xp in pairs(w.xp) do s[id] = { experience = xp, level = 1 } end
		return { townState = s }
	end)
	script("::/landmarks/landmarks.gs", function() return { entity2cargoType2count = w.landmarks } end)
	w.modules["/game_mechanics/towns/town_cargo_util.tl"] = { getLevelAndFraction = function(xp) return levelAt(xp), 0, 0, 0 end }
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		externalGetTownStateViaNative = function(town) return w.score[town] and { eventFactors = { score = w.score[town] } } end,
		level2name = function(level) return "Level " .. level end,
		getRatingSensitivity = function(_, what) T.eq(what, "urban_care") return w.sensitivity end,
	}
	api.res.getBaseConfig = function() return { advancedOptions = { landmarkResources = w.factor } } end
	api.res.cargoTypeRep = { find = function(name) return name:find("steel") and 11 or name:find("planks") and 12 or -1 end,
		get = function(id) return id == 11 and { name = "鋼鉄", icon = "steel.tga" } or id == 12 and { name = "板", icon = "planks.tga" } or nil end }
	api.engine.system.streetConnectorSystem = { forEachConstructionWithMetadata = function(key, desc, instance, fn)
		T.eq(key, "constructionConfig"); T.eq(desc, false); T.eq(instance, true)
		if w.noHalls then error("no halls") end
		for _, id in ipairs(w.halls) do
			-- (an error out of it would go through the engine)
			if not pcall(fn, id, w.components[id].CONSTRUCTION, -1) then w.thrown = (w.thrown or 0) + 1 end
		end
	end }
	-- a hall stands near the town from now on
	function w.build(town, level, params, id, file)
		w.nextId = w.nextId + 10
		id = id or w.nextId
		w.add(id, "CONSTRUCTION", { fileName = file or EXPO.con, transf = transf(town * 1000 + 100, 0), params = params or { seed = 7 },
			subconstructions = T.mock.userdata({ id + 1 }), persistentMetadata = { constructionConfig = { level = level or 0, numLevels = 4 } } })
		w.halls[#w.halls + 1] = id
		return id
	end
	-- a building nothing can be read of; returns what undoes it
	function w.hide(id)
		local c = w.components[id]
		local was = c.CONSTRUCTION
		c.CONSTRUCTION = setmetatable({}, { __index = function() error("unreadable") end })
		return function() c.CONSTRUCTION = was end
	end
	function w.remove(id)
		w.components[id] = nil
		for i, x in ipairs(w.halls) do if x == id then table.remove(w.halls, i) break end end
	end
	api.type.SimpleProposal = { new = function() return {} end, ConstructionEntity = { new = function() return {} end } }
	api.cmd.makeWorldBuildProposalCmd = function(p, context, ignoreErrors, player)
		T.eq(context, nil); T.eq(ignoreErrors, true); T.eq(player, false)
		return { kind = "build", p = p }
	end
	-- what the engine does with a command, unless w.hold
	w.commands = {}
	local function carry(c)
		if c.kind == "build" then
			local ce, old = c.p.constructionsToAdd[1], c.p.constructionsToRemove[1]
			T.eq(c.p.old2new[old], 0); T.eq(#c.p.constructionsToAdd, 1)
			local con = w.components[old].CONSTRUCTION
			T.eq(ce.transf, con.transf); T.eq(ce.fileName, con.fileName); T.eq(ce.playerEntity, 99)
			T.truthy(ce.params.level, "a level, or vanilla starts over")
			con.params, con.persistentMetadata = ce.params, { constructionConfig = { level = ce.params.level, numLevels = 4 } }
		elseif c.name == "_debugAddExperience" then
			T.truthy(w.xp[c.p.entity], "a town without a record: vanilla raises")
			w.xp[c.p.entity] = w.xp[c.p.entity] + c.p.amount
		elseif c.name == "decreaseReputation" then
			w.score[c.p.townEntity] = math.max(0, w.score[c.p.townEntity] + c.p.amount)
		end
	end
	api.cmd.sendCommand = function(c)
		w.commands[#w.commands + 1] = c
		if not w.hold then carry(c) end
	end
	function w.letGo()
		w.hold = false
		for _, c in ipairs(w.commands) do carry(c) end
	end
	function w.sentOf(name)
		local out = {}
		for _, c in ipairs(w.commands) do if (c.name or c.kind) == name then out[#out + 1] = c end end
		return out
	end
	function w.rec(id) return (((w.state:get() or {}).f or {}).expo or { kinds = {} }).kinds[id or "expo"] end
	return w
end

local WALK, DRIVE, LINES = T.mock.MOVE_MODE.WALK, T.mock.MOVE_MODE.DRIVE, T.mock.MOVE_MODE.LINES

-- How the engine's calls are shared out among the Lua states. The game has
-- been seen to run update and the events in different threads (its log's
-- thread names, 328 logs), so by default some workers get only updates and
-- others only events. ears: how many of the latter; "mixed": every worker
-- gets both
local H = { ears = 1 }

-- one run of the game; draws: what the draw gives, in turn (then always 1).
-- S.all: the workers that get the updates, S.ears those that get the events
local function session(w, draws, workers, features)
	local S = { all = {}, ears = {}, turn = 0, heard = 0, asked = {} }
	draws = draws or {}
	reads.draw = function(n)
		S.asked[#S.asked + 1] = n
		local d = table.remove(draws, 1) or 1
		T.truthy(d >= 1 and d <= n, d .. " of " .. n)
		return d
	end
	local function worker() return (T.worker(features or { "dev_tests", "expo" }, w)) end
	for i = 1, workers or 3 do S.all[i] = worker() end
	if H.ears == "mixed" then S.ears = S.all else for i = 1, H.ears do S.ears[i] = worker() end end
	-- somebody arrives somewhere else
	function S.stray() S.arrive({ { 77, WALK } }) end
	function S.update(n)
		for _ = 1, n or 1 do
			S.turn = S.turn % #S.all + 1
			S.all[S.turn].update(nil, w.state, 0.2)
			w.gameTime = w.gameTime + 200
		end
	end
	-- n months on, each time to the first of the next, looked at by every
	-- worker
	function S.months(n)
		for _ = 1, n do
			w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
			S.update(#S.all)
		end
	end
	function S.to(y, m) S.months(at(y, m) - w.first - math.floor(w.gameTime / MONTH)) end
	function S.event(name, p, id)
		S.heard = S.heard % #S.ears + 1
		return S.ears[S.heard].handleEvent(nil, w.state, "", id or "hummer_age_of_mobility", name, p)
	end
	-- people arrive: { { where, mode }, ... }
	function S.arrive(list, id)
		local people = {}
		for i, p in ipairs(list) do
			w.add(9000 + i, "SIM_PERSON", { targetOrAtEntity = p[1], lastMoveMode = p[2] })
			people[i] = 9000 + i
		end
		S.event("OnToArriveAtDestination", { entities = T.mock.userdata(people) }, id or "SimPersonSystem")
	end
	S.update()
	return S
end

-- n Lua states that hear of the arrivals and nothing else, none of which has
-- been called before; list: { { where, mode }, ... }
local function states(w, n)
	local A, all = {}, {}
	for i = 1, n do all[i] = T.worker({ "dev_tests", "expo" }, w) end
	function A.arrive(i, list)
		local people = {}
		for j, p in ipairs(list) do
			w.add(9000 + j, "SIM_PERSON", { targetOrAtEntity = p[1], lastMoveMode = p[2] })
			people[j] = 9000 + j
		end
		all[i].handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(people) })
	end
	return A
end

-- accepted, in town 4 (the second candidate), to open in 1965-03
local function prepared(workers)
	local w = world(1960, 3)
	local S = session(w, { 1, 2 }, workers)
	T.eq(w.rec().phase, "offer"); T.eq(w.rec().town, 4)
	T.eq(S.event("expo.choose", { kind = "expo", how = "accept" }), true)
	T.eq(w.rec().phase, "prep"); T.eq(w.rec().opensAt, at(1965, 3))
	return w, S
end

local function opened(workers)
	local w, S = prepared(workers)
	local hall = w.build(4, 4)
	S.to(1965, 3)
	T.eq(w.rec().phase, "open")
	return w, S, hall
end

local function isOpen(w, hall) return w.components[hall].CONSTRUCTION.params.expo_open == 1 end

for name, v in pairs({ MONTH = MONTH, at = at, transf = transf, levelAt = levelAt, world = world, session = session, states = states, prepared = prepared, opened = opened,
	isOpen = isOpen, WALK = WALK, DRIVE = DRIVE, LINES = LINES }) do H[name] = v end
return H
