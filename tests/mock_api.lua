-- Mock of the parts of api the core and features use, shaped after what the
-- game did (build 40444), not after the documentation. Add what your feature
-- needs to the world you get from M.world(), in your own test file; change
-- this file only for behaviour every feature should see.
local M = {}

local function deepcopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepcopy(x) end
	return out
end
M.deepcopy = deepcopy

-- In game, ipairs/pairs over an engine list (userdata) yield nothing
-- without an error. LuaJIT on its own raises instead, so the tests get the
-- game's behaviour: code that loops over an engine list with ipairs sees an
-- empty list here too, and its test fails.
local rawIpairs, rawPairs = ipairs, pairs
local function none() return nil end
_G.ipairs = function(t, ...)
	if type(t) == "userdata" then return none, t, 0 end
	return rawIpairs(t, ...)
end
_G.pairs = function(t, ...)
	if type(t) == "userdata" then return none, t, nil end
	return rawPairs(t, ...)
end

-- an engine vector: # and [i] work (1-based), ipairs/pairs see nothing
function M.userdata(list)
	list = list or {}
	local u = newproxy(true)
	local mt = getmetatable(u)
	mt.__index = function(_, i) return list[i] end
	mt.__len = function() return #list end
	return u
end

-- the engine's state: get/set copy, like the engine, so only what is set
-- comes back
function M.engineState()
	local subs = {}
	return {
		data = nil, sets = 0, subscriptions = subs,
		get = function(self) return self.data and deepcopy(self.data) end,
		set = function(self, d) self.sets = self.sets + 1; self.data = deepcopy(d) end,
		hasEventSubscriptions = function() return #subs > 0 end,
		subscribeToEvent = function(_, n) subs[#subs + 1] = n end,
	}
end

-- api.res.genericRep holding entries = { {name, data[, typeName]}, ... };
-- the id of an entry is its position plus opts.idBase (default 0; set it
-- to tell a position in the getAllOfType list from an id). Shaped like the engine as far as the
-- features use it: get hands out a copy of the data, so only setData
-- stores; find answers -1 for an unknown name; getAllOfType returns a
-- userdata list (ipairs sees nothing). opts.noFind: find misses every
-- name, so only the scan by getName can find a resource.
-- Test helpers on the rep: rep.sets (setData calls), rep.data(id) and
-- rep.written[name] (the data last set; nil while never set).
function M.genericRep(entries, opts)
	entries = entries or {}
	opts = opts or {}
	local base = opts.idBase or 0
	local names, types, store = {}, {}, {}
	for i, e in ipairs(entries) do
		names[i + base] = e[1]
		store[i + base] = e[2]
		types[i + base] = e[3] or "game_script_config"
	end
	local r = { sets = 0, written = {} }
	r.find = function(n)
		if opts.noFind then return -1 end
		for i = base + 1, base + #entries do if names[i] == n then return i end end
		return -1
	end
	r.getName = function(id) return names[id] end
	r.getAllOfType = function(typeName, _includeInvisible)
		local ids = {}
		for i = base + 1, base + #entries do if types[i] == typeName then ids[#ids + 1] = i end end
		return M.userdata(ids)
	end
	r.get = function(id)
		if names[id] == nil then return nil end
		return {
			type = types[id],
			data = deepcopy(store[id]),
			setData = function(_self, d)
				store[id] = deepcopy(d)
				r.written[names[id]] = deepcopy(d)
				r.sets = r.sets + 1
			end,
		}
	end
	r.data = function(id) return store[id] end
	return r
end

-- The function a "modid::/path.script@fn" reference names, loaded the way
-- the game's util.useFn does: the file's data() table, then the name after
-- "@". Only this mod's files (content/<path>.lua) can be read here; any
-- other reference raises. The file runs in its own environment, so its
-- global data() does not leak into the test.
local mockDir = debug.getinfo(1, "S").source:sub(2):match("^(.*)/[^/]*$") or "tests"
function M.useFn(ref)
	if type(ref) ~= "string" then error("useFn: reference is " .. type(ref), 2) end
	local rel, fn = ref:match("^hummer_age_of_mobility::/(.-)@(.+)$")
	if not rel then error("useFn: not a hummer_age_of_mobility::/x@fn reference: " .. ref, 2) end
	-- the file's own environment, 5.2 style (the game has no setfenv)
	local env = setmetatable({}, { __index = _G })
	local chunk, err = loadfile(mockDir .. "/../content/" .. rel .. ".lua", "t", env)
	if not chunk then error("useFn: " .. tostring(err), 2) end
	chunk()
	-- rawget: a data() some other script left in _G is not this file's
	if type(rawget(env, "data")) ~= "function" then error("useFn: " .. rel .. " has no data()", 2) end
	return env.data()[fn]
end

-- The engine's enum numbers (build 40444) the features read
M.LAND_USE = { RESIDENTIAL = 0, COMMERCIAL = 1, INDUSTRIAL = 2 }
M.MOVE_MODE = { WALK = 0, DRIVE = 1, LINES = 2 }

-- A world with entities and components; installs _G.api, _G.log,
-- _G.addModifier and _G.ug_require. Fields a test sets:
--   w.modParams     this mod's raw params ({key = 1-based index})
--   w.year          api.engine.util.getYear (nil: no year yet)
--   w.configDict    api.engine.config.getConfigDict (nil: raises, not loaded)
--   w.neighbours(a, b)  makes towns a and b neighbours (isNeighbourTown)
--   w.modules[path] base modules for ug_require, by path without a leading
--                   "::" ("/game_mechanics/towns/town_util.tl"); an unknown
--                   path raises. w.required: the paths asked, as given.
--   w.emissionAt(x, y, kind)  the emission grid's value (power, default 0);
--                   w.gridCalls counts getInterpolatedEmission
--   w.townBuildings[town] = {building...}  getTown2BuildingMap's map
--                   (plain tables); w.mapCalls counts the builds
function M.world()
	local w = {
		logs = {}, sent = {}, components = {}, entities = {}, byType = {},
		gameTime = 0, modParams = {}, modifiers = {}, paramsFail = false,
		year = nil, configDict = nil, neighbourPairs = {}, modules = {}, required = {},
		townBuildings = {}, gridCalls = 0, mapCalls = 0,
	}
	w.emissionAt = function() return 0 end
	w.neighbours = function(a, b)
		w.neighbourPairs[tostring(a) .. ":" .. tostring(b)] = true
		w.neighbourPairs[tostring(b) .. ":" .. tostring(a)] = true
	end
	_G.ug_require = function(path)
		w.required[#w.required + 1] = path
		local key = type(path) == "string" and path:gsub("^::", "") or path
		local m = w.modules[key]
		if m == nil then error("module not found: " .. tostring(path)) end
		return m
	end
	local CT = setmetatable({}, { __index = function(_, k) return k end })
	local function comp(e, t) return w.components[e] and w.components[e][t] end
	_G.log = { message = function(m) w.logs[#w.logs + 1] = m end }
	_G.addModifier = function(kind, fn)
		if w.unknownModifiers and w.unknownModifiers[kind] then error("unknown modifier " .. kind) end
		w.modifiers[kind] = w.modifiers[kind] or {}
		w.modifiers[kind][#w.modifiers[kind] + 1] = fn
	end
	_G.api = {
		type = {
			ComponentType = CT,
			enum = { LandUseType = deepcopy(M.LAND_USE), MoveMode = deepcopy(M.MOVE_MODE) },
			EmissionGrid = { Type = { Pollution = "POLLUTION", Noise = "NOISE" } },
			Vec2f = { new = function(x, y) return { x = x, y = y } end },
		},
		util = {
			getDefaultYearDuration = function() return 1200 end,
			-- vanilla: -inf for 0, NaN below
			powerToDecibel = function(v) return 10 * math.log(v, 10) end,
		},
		res = {},
		cmd = {
			sendCommand = function(c) w.sent[#w.sent + 1] = c end,
			makeScriptingSendEventCmd = function(src, id, name, p) return { kind = "event", src = src, id = id, name = name, p = p } end,
		},
		engine = {
			config = {
				getModParams = function()
					if w.paramsFail then error("not ready") end
					return { hummer_age_of_mobility = w.modParams }
				end,
				getConfigDict = function()
					if w.configDict == nil then error("not ready") end
					return w.configDict
				end,
			},
			getComponent = function(e, t)
				if w.iterating then error("std::exception") end
				return comp(e, t)
			end,
			entityExists = function(e)
				if w.iterating then error("std::exception") end
				return w.entities[e] == true
			end,
			forEachEntityWithComponent = function(fn, t)
				if t == "LINE" then error("Cannot loop over this component type") end
				local list = {}
				for e in pairs(w.byType[t] or {}) do list[#list + 1] = e end
				table.sort(list)
				-- on a big save, engine calls from inside the walk ended it
				-- with std::exception: every engine call made here fails
				w.iterating = true
				for _, e in ipairs(list) do
					local ok, err = pcall(fn, e)
					if not ok then w.iterating = false; error(err) end
				end
				w.iterating = false
			end,
			system = {
				lineSystem = { getLines = function()
					local list = {}
					for e in pairs(w.byType.LINE or {}) do list[#list + 1] = e end
					table.sort(list)
					return M.userdata(list)
				end },
				emissionGridSystem = {
					getInterpolatedEmission = function(p, _interpolate, kind)
						w.gridCalls = w.gridCalls + 1
						return w.emissionAt(p.x, p.y, kind)
					end,
				},
				townBuildingSystem = {
					getTown2BuildingMap = function()
						w.mapCalls = w.mapCalls + 1
						return w.townBuildings
					end,
				},
			},
			util = {
				getYear = function() return w.year end,
				town = { isNeighbourTown = function(a, b)
					return w.neighbourPairs[tostring(a) .. ":" .. tostring(b)] == true
				end },
				getWorld = function() return 0 end,
				getPlayer = function() return 99 end,
				getEntityName = function(e)
					if w.iterating then error("std::exception") end
					return "e" .. tostring(e)
				end,
			},
		},
	}
	w.add = function(e, t, c)
		w.entities[e] = true
		w.components[e] = w.components[e] or {}
		w.components[e][t] = c
		w.byType[t] = w.byType[t] or {}
		w.byType[t][e] = true
	end
	-- installs M.genericRep(entries, opts) as api.res.genericRep, returns it
	w.genericRep = function(entries, opts)
		local r = M.genericRep(entries, opts)
		_G.api.res.genericRep = r
		return r
	end
	w.components[0] = { GAME_TIME = setmetatable({}, { __index = function() return w.gameTime end }) }
	w.state = M.engineState()
	w.guiState = M.engineState()
	-- how many log lines contain needle
	w.logsWith = function(needle)
		local n = 0
		for _, l in ipairs(w.logs) do if l:find(needle, 1, true) then n = n + 1 end end
		return n
	end
	-- runs every modifier registered for kind over one resource
	w.applyModifiers = function(kind, fileName, data)
		for _, fn in ipairs(w.modifiers[kind] or {}) do data = fn(fileName, data) end
		return data
	end
	return w
end

-- base's builtin (gui/main/builtin.lua) as the game hands it out: a widget
-- call makes a node and returns its id, a number (react.lua
-- makeNodeWithProps), so a built widget's fields cannot be read back
-- (reading .layout of one raised "attempt to index field '?' (a number
-- value)" in the game, 2026-11-16). The params of each node are
-- kept on the side for the tests: R.tree(x) gives x with every node id in
-- it replaced by { w = widget, <its params> }, its params resolved the same
-- way. R.made counts the nodes made; R.broken makes every call raise.
-- R.recipe(name) is one of base's recipes (ContentCard ...) made the same
-- way. R.outside(root) lists the nodes made that root does not hold (base
-- warns "Preserved props ... not attached to the tree" for each): every
-- node this builtin ever made counts, so use a fresh builtin per render.
local nextId = 900000
-- opts.tabItems: a table kept by the caller across renders; a
-- TabWidgetChild whose item is another kind of node than the last render
-- gave the same localKey raises (the game's C++ TabWidget crashed on such
-- a swap, InsertTab "indicator != nullptr", 2026-11-17: what this checks is
-- the swap that led to it, not the C++ itself, which a test cannot run)
function M.builtin(opts)
	local R = { made = 0, nodes = {} }
	local tabItems = type(opts) == "table" and opts.tabItems or nil
	local b = { type = { Orientation = { Vertical = "v", Horizontal = "h" }, ImageViewScaling = { AutoFit = "fit" },
		ScrollBarPolicy = { AlwaysOff = "off" }, TabOrientation = { North = "north" } } }
	-- the game takes only ids, strings, numbers, functions and plain tables
	-- (react.lua makeUserdata): a table with a metatable in the params (a
	-- deferred widget of core/plugin_guard.lua left unmade) fails there
	local function plain(v, where, seen)
		if type(v) ~= "table" then return end
		if getmetatable(v) ~= nil then error("builtin " .. where .. ": a table with a metatable in its params (a widget not made?)", 3) end
		if seen[v] then return end
		seen[v] = true
		for _, x in pairs(v) do plain(x, where, seen) end
	end
	-- what base's TabWidgetChild needs (builtin.lua: an indicator, an item
	-- and a value; the game's C++ TabWidget asserts the indicator and
	-- crashes, 2026-11-17), and a TabWidget whose tabs are such children
	local function tabChecks(w, p)
		if w == "TabWidgetChild" then
			for _, k in ipairs({ "indicator", "item", "value" }) do
				if type(p) ~= "table" or p[k] == nil then error("builtin TabWidgetChild without " .. k, 4) end
				if k ~= "value" and not (type(p[k]) == "number" and R.nodes[p[k]]) then error("builtin TabWidgetChild: " .. k .. " is not a node", 4) end
			end
			if tabItems and p.localKey ~= nil then
				local kind = R.nodes[p.item].w
				local last = tabItems[p.localKey]
				if last ~= nil and last ~= kind then error("builtin TabWidgetChild " .. tostring(p.localKey) .. ": item was a " .. last .. ", now a " .. kind, 4) end
				tabItems[p.localKey] = kind
			end
		elseif w == "TabWidget" then
			for _, c in ipairs(type(p) == "table" and p.tabs or {}) do
				if not (R.nodes[c] and R.nodes[c].w == "TabWidgetChild") then error("builtin TabWidget: a tab that is not a TabWidgetChild", 4) end
			end
		end
	end
	function R.recipe(w)
		return function(p)
			if R.broken then error("builtin " .. w .. " broken") end
			plain(p, w, {})
			tabChecks(w, p)
			nextId = nextId + 1
			R.made = R.made + 1
			R.nodes[nextId] = { w = w, p = p }
			return nextId
		end
	end
	setmetatable(b, { __index = function(_, w) return R.recipe(w) end })
	R.b = b
	function R.tree(x, seen)
		seen = seen or {}
		if type(x) == "number" and R.nodes[x] then
			local n = R.nodes[x]
			local t = R.tree(n.p, seen)
			if type(t) ~= "table" then t = {} end
			t.w = n.w
			return t
		end
		if type(x) ~= "table" or getmetatable(x) ~= nil then return x end
		if seen[x] then return seen[x] end
		local out = {}
		seen[x] = out
		for k, v in pairs(x) do out[k] = R.tree(v, seen) end
		return out
	end
	function R.outside(root)
		local held, seen = {}, {}
		local function walk(x)
			if type(x) == "number" and R.nodes[x] and not held[x] then
				held[x] = true
				walk(R.nodes[x].p)
			elseif type(x) == "table" and getmetatable(x) == nil and not seen[x] then
				seen[x] = true
				for _, v in pairs(x) do walk(v) end
			end
		end
		walk(root)
		local out = {}
		for id, n in pairs(R.nodes) do
			if not held[id] then
				local cls = type(n.p) == "table" and type(n.p.meta) == "table" and n.p.meta.class
				out[#out + 1] = tostring(n.w) .. (cls and (" " .. tostring(cls)) or "")
			end
		end
		table.sort(out)
		return out
	end
	return R
end

return M
