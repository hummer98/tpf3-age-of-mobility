-- Game script and GUI script of Age of Mobility Rework: hands every engine call to the
-- features (core/dispatch.lua). Features keep their data in the engine
-- state through ctx.state (core/state.lua), never in module locals: update
-- and handleEvent run in whichever worker Lua state the engine picks.
local core = require "hummer_age_of_mobility::/core/core.lua"
local dispatch = require "hummer_age_of_mobility::/core/dispatch.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

-- per worker, rebuilt on demand: the feature list and the options. Params
-- only change with a load, so one successful read is enough.
local features
local cachedOptions
local paramsWarned = false
local versionLogged = false

local function loadFeatures()
	if features then return features end
	local r = core.loadFeatures()
	for _, e in ipairs(r.errors) do core.say("feature skipped: " .. e) end
	features = r.list
	return features
end

-- second result false: the params could not be read and these are the
-- defaults (see dispatch.script)
local function options()
	if cachedOptions then return cachedOptions, true end
	local ok, all = pcall(api.engine.config.getModParams)
	local known = ok and type(all) == "table"
	local o = core.options(loadFeatures(), known and all[core.MOD_ID] or {})
	if known then
		cachedOptions = o
	elseif not paramsWarned then
		-- once per worker: enough to see it without a line per tick
		paramsWarned = true
		core.say("mod params unreadable: skipped until they can be read")
	end
	return o, known
end

-- The load-time report (core/load_marker.lua): one line per load, from the
-- first worker that gets to it, as "game running vN (build ...): load-time:
-- applied at postRunFn | SKIPPED ...". runFn's "running" line cannot tell:
-- the states made after the load run it with the new core while the load
-- itself ran on the old one. coreData.loadSeen (saved) holds the load's
-- stamp so the other workers stay quiet ("unknown" when the marker has
-- none); lastStamp covers a worker whose state cannot be saved. A worker
-- that has reported reads the marker again at most every RECHECK_S
-- seconds: bookkeeping comes every 100 updates, and each read is a find
-- and a copy in the resource repository. The restart notification comes
-- from the GUI (one Lua state per load), not from here.
local RECHECK_S = 60
local lastStamp = nil
local lastRead = nil

local function loadCheck(coreData, opts, _st)
	local now = os.time()
	if lastStamp ~= nil and lastRead ~= nil and now - lastRead < RECHECK_S then return false end
	lastRead = now
	local m, reason = loadMarker.read()
	local _, text = loadMarker.verdict(m, core.BUILD, reason)
	local stamp = type(m) == "table" and m.stamp or "unknown"
	if stamp == lastStamp or coreData.loadSeen == stamp then
		lastStamp = stamp
		return false
	end
	lastStamp = stamp
	-- perf.describe: the clock of this Lua state, its resolution and one
	-- measured call's cost, once per load (the game script's answer to
	-- "is there a ms clock here?")
	core.say("game running v" .. tostring(core.VERSION) .. " (build " .. tostring(core.BUILD) .. "): load-time: " ..
		text .. "; " .. core.describe(loadFeatures(), opts) .. "; " .. perf.describe())
	coreData.loadSeen = stamp
	return true
end

local inner

-- the GUI's load stamp (its first guiUpdate reads the marker), for
-- dispatch's ctx.gameOn; nil before that and in the game script's workers
local guiStamp = nil

local function get()
	if not inner then inner = dispatch.script(loadFeatures(), options, loadCheck, function() return guiStamp end) end
	return inner
end

local script = {}

function script.update(userParams, state, dt)
	return get().update(userParams, state, dt)
end

function script.handleEvent(userParams, state, src, id, name, param)
	return get().handleEvent(userParams, state, src, id, name, param)
end

-- the GUI runs in one Lua state: this line comes once per load
function script.guiUpdate(userParams, state, guiState)
	if not versionLogged then
		versionLogged = true
		-- the GUI's Lua state is new each load: its own one line, with the
		-- load-time result next to the build it runs
		local m, reason = loadMarker.read()
		local kind, text = loadMarker.verdict(m, core.BUILD, reason)
		-- the same stamp as loadCheck records ("unknown" without one)
		guiStamp = type(m) == "table" and m.stamp or "unknown"
		-- the load's modifier times, for the telemetry (core/perf.lua)
		if type(m) == "table" then perf.setLoadReport(m.perf) end
		local o, known = options()
		perf.configure(o)
		-- the features as the GUI's own params read them: the game script's
		-- line has its own; the two disagreed on dev_tests (2026-11-18)
		core.say("GUI running v" .. tostring(core.VERSION) .. " (build " .. tostring(core.BUILD) .. "), load-time: " .. text ..
			"; " .. perf.describe() .. "; " .. (perf.loadSummary(type(m) == "table" and m.perf or nil) or "load perf: none") ..
			"; GUI params " .. (known and "read" or "unreadable (defaults)") .. ": " .. core.describe(loadFeatures(), o))
		-- once per load: the GUI's state is new each load, and the game
		-- script's workers are many
		if kind == "skipped" then
			local ok, err = pcall(function()
				api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
					type = loadMarker.NOTICE_TYPE,
					params = loadMarker.noticeParams(m, core.BUILD),
				}))
			end)
			if not ok then core.say("restart notification not sent: " .. tostring(err)) end
		end
	end
	return get().guiUpdate(userParams, state, guiState)
end

function script.guiHandleEvent(userParams, state, guiState, src, id, name, param)
	return get().guiHandleEvent(userParams, state, guiState, src, id, name, param)
end

-- for tests: a new worker (or a reload) starts with empty module locals
function script._resetForTests()
	features, cachedOptions, paramsWarned, versionLogged, inner, guiStamp = nil, nil, false, false, nil, nil
	lastStamp, lastRead = nil, nil
end

function data()
	return script
end
