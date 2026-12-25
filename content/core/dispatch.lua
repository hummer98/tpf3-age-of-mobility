-- Calls the features' hooks: modifiers and postRunFn at load, the game
-- script and GUI hooks while playing. Every hook runs in a pcall, so one
-- broken feature costs only itself.
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"
local State = require "hummer_age_of_mobility::/core/state.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local retired = require "hummer_age_of_mobility::/core/retired.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"

local M = {}

-- a hook that fails this often in one Lua state is switched off there:
-- a failure per tick would fill the log in seconds
M.MAX_FAILURES = 5

-- see bookkeeping in M.script
M.CORE_CHECK_EVERY = 100
-- calls of a worker between looks at the game month (core/perf.lua): a
-- worker gets one engine call in many, and a month closed late reaches
-- the telemetry late
M.PERF_CHECK_EVERY = 25

-- peek: ctx.peek in the game script and the GUI (see M.script).
-- ctx.isOn(id): whether another feature is switched on (true / false), nil
-- for an id not in the index; a feature only gets its own options, and the
-- AoM window lists every feature with its state.
-- ctx.optionsOf(id): a copy of another feature's options (its settings as
-- chosen, also when it is off), nil for an id not in the index: for a
-- load-time feature that must follow another's setting (vehicle_emissions
-- and era_and_region's region), as the setting is all there is at load.
-- load (load time only, nil elsewhere): { configDict = plain table, see
-- registry.configDictFrom } as ctx.configDict.
-- ring (game script and GUI, nil at load): ctx.ring, AoM's own bookings
-- by month column (core/bill_ring.lua handle; add does nothing in the GUI).
local function ctxFor(f, opts, peek, load, ring)
	local function isOn(id)
		local o = opts and opts[id]
		if type(o) ~= "table" then return nil end
		return o.enabled == true
	end
	local function optionsOf(id)
		local o = opts and opts[id]
		if type(o) ~= "table" then return nil end
		local copy = {}
		for k, v in pairs(o) do copy[k] = v end
		return copy
	end
	-- each feature its own copy of the dict: one feature changing it must
	-- not change what the next one reads
	local dict
	if type(load) == "table" and type(load.configDict) == "table" then
		dict = {}
		for k, v in pairs(load.configDict) do dict[k] = v end
	end
	return { id = f.id, options = opts and opts[f.id] or { enabled = false }, log = logs.named(f.id), peek = peek, isOn = isOn,
		optionsOf = optionsOf, configDict = dict, ring = ring }
end

------------------------------------------------------------------------
-- load time (mod.script runFn / postRunFn)
------------------------------------------------------------------------

-- A modifier that raises makes the game skip that resource; on 2026-11-15
-- every model was skipped that way (mechanics probe, stale core), the
-- placeholder model went missing too and the game crashed while loading.
-- So the data table goes back on any error (patches applied before the error
-- stay; the table is still valid), and the first error per feature and kind
-- is logged.
local function safeStep(f, kind, fn, ctx)
	local warned = false
	-- made once: no string per resource
	local perfKind = "modifier:" .. kind
	return function(fileName, data)
		local t0 = perf.start()
		local ok, result = pcall(fn, fileName, data, ctx)
		perf.stopLoad(f.id, perfKind, t0)
		if ok then
			-- nil = patched in place
			if result == nil or type(result) == "table" then return result or data end
			-- `return patch(data)` handing back a boolean would reach the next
			-- feature and the engine in place of the resource
			result = "returned a " .. type(result) .. ", not the data table"
		end
		if not warned then
			warned = true
			ctx.log.warn(kind .. " modifier failed, resource passed on as-is (may be partly patched): " ..
				tostring(result) .. " (first: " .. tostring(fileName) .. ")")
		end
		return data
	end
end

-- One addModifier per kind for all features, in index order: fewer engine
-- callbacks per resource, and the order between features is the index's.
-- addModifierFn: the global addModifier (tests inject one).
-- Returns the number of kinds registered and a list of failures.
-- load: { configDict } for ctx.configDict (optional).
function M.installModifiers(features, opts, addModifierFn, load)
	perf.configure(opts)
	registry.noteLoadOptions(opts)
	-- a load without preRunFn starts its measurement here
	if not perf.loadOpen() then perf.resetLoad() end
	local kinds, order = {}, {}
	local on = {}
	for _, f in ipairs(registry.enabled(features, opts)) do on[f] = true end
	-- index order; a feature's alwaysModifiers go in on or off (not for a
	-- hidden one: kept in the mod, but never doing anything), after its
	-- own modifiers
	for _, f in ipairs(features or {}) do
		local sets = {}
		if on[f] then sets[#sets + 1] = f.modifiers end
		if f.hidden ~= true then sets[#sets + 1] = f.alwaysModifiers end
		local ctx
		for _, set in ipairs(sets) do
			for kind, fn in pairs(type(set) == "table" and set or {}) do
				ctx = ctx or ctxFor(f, opts, nil, load)
				if not kinds[kind] then
					kinds[kind] = {}
					order[#order + 1] = kind
				end
				kinds[kind][#kinds[kind] + 1] = safeStep(f, kind, fn, ctx)
			end
		end
	end
	-- pairs order differs between runs; sorted, the log reads the same
	table.sort(order)
	local failed = {}
	for _, kind in ipairs(order) do
		local steps = kinds[kind]
		-- pcall: an unknown kind raises in addModifier, and the other kinds
		-- must still go in
		local ok, err = pcall(addModifierFn, kind, function(fileName, data)
			for _, step in ipairs(steps) do data = step(fileName, data) end
			return data
		end)
		if not ok then failed[#failed + 1] = kind .. ": " .. tostring(err) end
	end
	return #order - #failed, failed
end

-- The base config (baseConfig: costs, year tables, ...) can only be
-- written here: base's own preRunFn fills it, the mods' preRunFn run after
-- it (Buy Industries 6423899 sets closureProbability there), and later it
-- is only readable (api.res.getBaseConfig). baseParams: base's settings
-- (allModParams[""]), {} when missing.
function M.runPreRun(features, opts, baseConfig, baseParams)
	-- the first hook of a load (base runs preRunFn, then runFn with the
	-- addModifier calls, then postRunFn): the load states live on between loads
	perf.configure(opts)
	perf.resetLoad()
	local ran, failed = 0, {}
	for _, f in ipairs(registry.enabled(features, opts)) do
		if f.preRunFn then
			local t0 = perf.start()
			local ok, err = pcall(f.preRunFn, ctxFor(f, opts), baseConfig, baseParams or {})
			perf.stopLoad(f.id, "preRun", t0)
			if ok then ran = ran + 1 else failed[#failed + 1] = f.id .. ": " .. tostring(err) end
		end
	end
	return ran, failed
end

-- Config rewrites belong here, not in runFn: calling the generic resource
-- rep from runFn (config_util.changeScriptConfig) left the simulation
-- thread asserting in map_util.h every frame (game time froze, 2026-11-15).
function M.runPostRun(features, opts, load)
	perf.configure(opts)
	local ran, failed = 0, {}
	for _, f in ipairs(registry.enabled(features, opts)) do
		if f.postRunFn then
			local t0 = perf.start()
			local ok, err = pcall(f.postRunFn, ctxFor(f, opts, nil, load))
			perf.stopLoad(f.id, "postRun", t0)
			if ok then ran = ran + 1 else failed[#failed + 1] = f.id .. ": " .. tostring(err) end
		end
	end
	return ran, failed
end

------------------------------------------------------------------------
-- results of several handlers for one event
------------------------------------------------------------------------

-- Several features may answer one event (fare: rank correction, price
-- index, express). Numbers under the same key multiply, which is what a
-- fare multiplier ({[0] = m}) needs; anything else keeps the first answer.
-- The first answer is copied before anything is multiplied into it: a
-- feature may return the same table every time (local X2 = {[0] = 2}),
-- and multiplying into that would grow the fare with every event.
local function shallow(t)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	return out
end

-- first: true when a is still a handler's own table (not yet copied)
function M.combine(a, b, first)
	if a == nil then return b end
	if b == nil then return a end
	if type(a) ~= "table" or type(b) ~= "table" then return a end
	if first then a = shallow(a) end
	for k, v in pairs(b) do
		if type(a[k]) == "number" and type(v) == "number" then
			a[k] = a[k] * v
		elseif a[k] == nil then
			a[k] = v
		end
	end
	return a
end

-- The fare event's answer with [0] ("for all rides") folded into the
-- rides: when the answer has both [0] (price index without the
-- minimum-distance fare, rank correction) and [i] (express fare, minimum
-- fare), whether the engine multiplies them or takes [i] alone for that
-- ride is not known (2026-11-16). An answer of [i] only, one for every
-- ride of the event, means the same under either reading: so every ride
-- 1..n gets [i] x [0] (x 1 where it had none) and [0] goes. Keeping [0]
-- as well would charge it twice if the engine multiplies. An answer with
-- [0] alone stays as it is (vanilla's own form, company_growth). param:
-- the event's list of rides (userdata or a table).
function M.foldFare(result, param)
	if type(result) ~= "table" then return result end
	local all = tonumber(result[0])
	if not all then return result end
	local top = 0
	for k, v in pairs(result) do
		if type(k) == "number" and k >= 1 and k % 1 == 0 and type(v) == "number" and k > top then top = k end
	end
	if top == 0 then return result end
	local n = 0
	pcall(function() n = #param end)
	n = math.max(tonumber(n) or 0, top)
	local out = {}
	for k, v in pairs(result) do
		if not (type(k) == "number" and k >= 0 and k % 1 == 0) then out[k] = v end
	end
	for i = 1, n do
		local m = result[i]
		-- a ride's answer that is not a number is not a multiplier: kept
		if m ~= nil and type(m) ~= "number" then out[i] = m else out[i] = (m or 1) * all end
	end
	return out
end

M.FARE_EVENT = "OnCalcTicketPrice"

------------------------------------------------------------------------
-- game script and GUI
------------------------------------------------------------------------

-- getOptions(): opts, known. known false = the params could not be read and
-- these are defaults; update skips such a call rather than treat the
-- defaults as the player's settings (that would switch features off and on).
-- Returns the table the engine calls (update, handleEvent, guiUpdate,
-- guiHandleEvent). Module locals of the returned closures are per worker:
-- only failure counts live there, which are fine to lose.
-- onCheck(coreData, opts, st): optional, called with the core's bookkeeping
-- (first update of a worker, then every CORE_CHECK_EVERY-th); true when it
-- changed coreData (the load-time report, age_of_mobility.script.lua).
-- loadStamp(): optional, the GUI's stamp of the load it runs in (the
-- load marker's, as onCheck records it in coreData.loadSeen); with it the
-- GUI's ctx.gameOn takes core.on only once the game script has done its
-- bookkeeping in this load (a save's record is the switches it was saved
-- with).
function M.script(features, getOptions, onCheck, loadStamp)
	local failures = {}
	local byEvent = {}
	local byId = {}
	for _, f in ipairs(features) do
		byId[f.id] = f
	end
	-- ctx.peek(id) on one state wrapper: another feature's saved slice as a
	-- copy, nil for an id not in the index (or see State:peek). Whether
	-- that feature is on does not matter: what it saved still describes
	-- the save (era_and_region's region).
	local function peeker(st)
		return function(id)
			local g = byId[id]
			if not g then return nil end
			return st:peek(g)
		end
	end
	for _, f in ipairs(features) do
		for _, name in ipairs(f.gameScript and f.gameScript.events or {}) do
			byEvent[name] = byEvent[name] or {}
			byEvent[name][#byEvent[name] + 1] = f
		end
	end

	-- perf names of the events, made once per name: no string per call
	local eventKind = setmetatable({}, { __index = function(t, name)
		local v = "event:" .. tostring(name)
		t[name] = v
		return v
	end })

	-- kind: what core/perf.lua sums the call's time under
	local function guarded(f, hook, kind, fn, ...)
		local key = f.id .. "." .. hook
		local n = failures[key] or 0
		if n >= M.MAX_FAILURES then return false end
		local t0 = perf.start()
		local ok, res = pcall(fn, ...)
		perf.stop(f.id, kind, t0)
		if ok then return true, res end
		n = n + 1
		failures[key] = n
		logs.say(f.id .. ": " .. hook .. " failed (" .. n .. "): " .. tostring(res) ..
			(n >= M.MAX_FAILURES and " - off in this Lua state until reload" or ""))
		return false
	end

	local script = {}

	local updates = 0
	local brokenLogged = false
	local checkFailed = false

	-- once per worker: a state that cannot be read is never written, so the
	-- features' work of that worker is lost; the line says why
	local function noteBroken(st)
		if st.broken and not brokenLogged then
			brokenLogged = true
			logs.say("game state unreadable in this Lua state: nothing is saved from here")
		end
	end

	-- The core's bookkeeping (subscriptions, on/off) reads the whole state;
	-- every tick that would copy all features' data even when no feature
	-- touches it. Settings only change with a load, so the first update of
	-- a worker and then every CORE_CHECK_EVERY-th one are enough.
	local function bookkeeping(st, state, opts)
		local core = st:coreData()
		if onCheck then
			local ok, changed = pcall(onCheck, core, opts, st)
			if not ok then
				-- once per worker: bookkeeping comes back every 100 updates
				if not checkFailed then logs.say("core check failed: " .. tostring(changed)) end
				checkFailed = true
			elseif changed then
				st:markDirty()
			end
		end
		-- subscriptions: tracked in the state because a worker cannot tell
		-- which ones another worker made; when the engine reports none, a
		-- load dropped them, so the record is cleared and they are made again
		local okHas, has = pcall(function() return state:hasEventSubscriptions() end)
		if okHas and not has and next(core.subs) ~= nil then
			core.subs = {}
			st:markDirty()
		end
		for _, f in ipairs(registry.enabled(features, opts)) do
			for _, name in ipairs(f.gameScript and f.gameScript.events or {}) do
				if not core.subs[name] then
					local ok, err = pcall(function() state:subscribeToEvent(name) end)
					if ok then
						core.subs[name] = true
						st:markDirty()
					else
						logs.say("subscribe " .. name .. " failed: " .. tostring(err))
					end
				end
			end
		end
		for _, f in ipairs(features) do
			local gs = f.gameScript
			if opts[f.id] and opts[f.id].enabled then
				if not core.on[f.id] then
					core.on[f.id] = true
					st:markDirty()
				end
			elseif core.on[f.id] then
				-- once per switch-off: what the feature put into the save
				-- (town sensitivities, ...) can be undone here. Retried while
				-- it fails (up to MAX_FAILURES): an undo lost to one error
				-- would stay in the save for good.
				local done = true
				if gs and gs.onDisable then
					local ctx = ctxFor(f, opts, peeker(st), nil, billRing.handle(st))
					ctx.state = st:feature(f, ctx)
					done = guarded(f, "onDisable", "onDisable", gs.onDisable, ctx)
				end
				if done then
					core.on[f.id] = nil
					st:markDirty()
				end
			end
		end
		-- a save made while a feature now taken out of the mod was on: its
		-- undo runs once here, then its slice goes (core/retired.lua)
		for _, f in ipairs(retired.list) do
			if core.on[f.id] and not byId[f.id] then
				local ctx = ctxFor(f, opts, peeker(st), nil, billRing.handle(st))
				ctx.state = st:feature(f, ctx)
				if guarded(f, "onDisable", "onDisable", f.gameScript.onDisable, ctx) then
					local root = st:root()
					core.on[f.id] = nil
					root.f[f.id], root.v[f.id] = nil, nil
					st:markDirty()
				end
			end
		end
	end

	-- The game month is looked at every PERF_CHECK_EVERY calls of this
	-- worker, before the features run (so the call is counted in the month
	-- it runs in); a month that ended (or, detail on, what the month has so
	-- far) goes into the saved core.perf after them, where the telemetry
	-- reads it. Off: an old core.perf is dropped, so the save does not keep
	-- stale numbers. Returns whether perfHandIn is due.
	local perfCalls = 0
	local perfLooks = 0
	-- detail on: the running month goes into the state every DETAIL_EVERY
	-- looks, not every look (each hand-in writes the whole state back)
	local DETAIL_EVERY = 10
	local function perfLook()
		perfCalls = perfCalls + 1
		if (perfCalls - 1) % M.PERF_CHECK_EVERY ~= 0 then return false end
		perfLooks = perfLooks + 1
		if perf.isOn() then perf.rollover(perf.monthKey()) end
		return true
	end

	local function perfHandIn(st)
		if not perf.isOn() then
			if (perfCalls - 1) % (M.PERF_CHECK_EVERY * 40) == 0 then
				local core = st:coreData()
				if core.perf ~= nil then
					core.perf = nil
					st:markDirty()
				end
			end
			return
		end
		-- the engine calls the game script one call at a time (the state's
		-- get/set design rests on it); a state that cannot be read is never
		-- written (State:flush), so a month taken out here is then lost, not
		-- counted twice
		local months = perf.drain(perf.isDetail() and (perfLooks - 1) % DETAIL_EVERY == 0)
		if months == nil then return end
		local core = st:coreData()
		local p = type(core.perf) == "table" and core.perf or {}
		p.months = perf.mergeMonths(p.months, months)
		local S = perf.shared()
		p.clock, p.calibUs, p.resUs = S.clockName, S.calibUs, S.clockResUs
		core.perf = p
		st:markDirty()
	end

	function script.update(_userParams, state, dt)
		local opts, known = getOptions()
		if not known then return end
		perf.configure(opts)
		local t0 = perf.start()
		local handIn = perfLook()
		local st = State.new(state)
		if updates % M.CORE_CHECK_EVERY == 0 then bookkeeping(st, state, opts) end
		updates = updates + 1
		local peek = peeker(st)
		local ring = billRing.handle(st)
		for _, f in ipairs(registry.enabled(features, opts)) do
			local gs = f.gameScript
			if gs and gs.update then
				local ctx = ctxFor(f, opts, peek, nil, ring)
				ctx.state = st:feature(f, ctx)
				guarded(f, "update", "update", gs.update, ctx, dt)
			end
		end
		if handIn then perfHandIn(st) end
		st:flush()
		noteBroken(st)
		-- the whole call, the core's state copy and write-back included
		perf.stop("_all", "update", t0)
	end

	function script.handleEvent(_userParams, state, src, id, name, param)
		local list = byEvent[name]
		-- most events are for nobody here: no options read, no state copy
		if not list then return nil end
		local opts, known = getOptions()
		if not known then return nil end
		perf.configure(opts)
		local kind = eventKind[name]
		local t0 = perf.start()
		local handIn = perfLook()
		local st = State.new(state)
		local result
		local answers = 0
		local peek = peeker(st)
		local ring = billRing.handle(st)
		for _, f in ipairs(list) do
			if opts[f.id] and opts[f.id].enabled then
				local ctx = ctxFor(f, opts, peek, nil, ring)
				ctx.state = st:feature(f, ctx)
				local ok, res = guarded(f, "handleEvent", kind, f.gameScript.handleEvent, ctx, src, id, name, param)
				if ok and res ~= nil then
					result = M.combine(result, res, answers == 1)
					answers = answers + 1
				end
			end
		end
		if handIn then perfHandIn(st) end
		st:flush()
		noteBroken(st)
		if name == M.FARE_EVENT then result = M.foldFare(result, param) end
		perf.stop("_all", kind, t0)
		return result
	end

	-- GUI: one Lua state, but the same shape as the game script so a
	-- feature reads its options the same way. ctx.gameState is read-only.
	local guiKinds = { update = "gui.update", handleEvent = "gui.event" }
	local guiCalls = 0
	local function guiCall(hook, state, guiState, ...)
		local opts, known = getOptions()
		if not known then return nil end
		perf.configure(opts)
		local kind = guiKinds[hook] or hook
		local t0 = perf.start()
		-- the GUI keeps its months itself (one Lua state, read by the
		-- telemetry from core/perf.lua's shared table)
		guiCalls = guiCalls + 1
		if hook == "update" and (guiCalls - 1) % M.PERF_CHECK_EVERY == 0 and perf.isOn() then perf.rollover(perf.monthKey()) end
		local game = State.new(state, true)
		local gui = State.new(guiState)
		local result
		local answers = 0
		local peek = peeker(game)
		-- read only: the GUI's wrapper never writes the game state
		local ring = billRing.handle(game)
		-- ctx.gameOn(id): whether the game script has the feature on, from
		-- its bookkeeping in the saved state (core.on, set from the game
		-- script's own params); nil while that cannot be told (state
		-- unreadable, nothing recorded yet). The GUI's own read of the
		-- params is not taken for dev_tests: in the game it refused the
		-- tests while the game script had the switch on (2026-11-18)
		local function gameOn(id)
			local core = game:coreData()
			if game.broken or next(core.on) == nil then return nil end
			if loadStamp then
				local ok, stamp = pcall(loadStamp)
				if not ok or stamp == nil or core.loadSeen ~= stamp then return nil end
			end
			return core.on[id] == true
		end
		for _, f in ipairs(registry.enabled(features, opts)) do
			local fn = f.gui and f.gui[hook]
			if fn then
				local ctx = ctxFor(f, opts, peek, nil, ring)
				ctx.gameState = game:feature(f, ctx)
				ctx.guiState = gui:guiFeature(f)
				ctx.gameOn = gameOn
				local ok, res = guarded(f, "gui." .. hook, kind, fn, ctx, ...)
				if ok and res ~= nil then
					result = M.combine(result, res, answers == 1)
					answers = answers + 1
				end
			end
		end
		gui:flush()
		perf.stop("_all", kind, t0)
		return result
	end

	function script.guiUpdate(_userParams, state, guiState)
		guiCall("update", state, guiState)
	end

	function script.guiHandleEvent(_userParams, state, guiState, src, id, name, param)
		return guiCall("handleEvent", state, guiState, src, id, name, param)
	end

	function script._resetForTests() failures = {}; brokenLogged = false; perfCalls = 0; perfLooks = 0; guiCalls = 0 end

	return script
end

return M
