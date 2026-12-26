-- The switch of the development test tools (dev_tests.lua), read by every
-- feature that keeps a test in the release: the test events sent by hand
-- (the remote tool's `event`), the test lines in the log and the test
-- settings work only while it is on. Off, a test event is dropped with one
-- log line per Lua state and event, so a tool sending it learns why.
-- Pure: the GUI side's read (M.guiOn) calls the game API only when called.
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local M = {}

M.ID = "dev_tests"
-- the mod param (registry.paramKey of the switch): 1 = off, 2 = on
M.PARAM = "dev_tests"
-- react -> GUI script (fireGuiScriptEvent): { on = true } while the tools
-- are on; nothing answers while they are off (the feature's hooks do not
-- run then). M.guiOn's cross-check, not what decides (see there)
M.UI_ID = "hummer_age_of_mobility"
M.EV_READ = "dev_tests.read"

-- the game script's switch as the GUI script sees it (ctx.gameOn): true /
-- false, nil when it cannot be told (not the GUI script, nothing recorded)
function M.gameOn(ctx)
	if type(ctx) ~= "table" or type(ctx.gameOn) ~= "function" then return nil end
	local g = ctx.gameOn(M.ID)
	if g == nil then return nil end
	return g == true
end

-- game script and GUI script hooks: whether the tools are on. In the GUI
-- script the game script's record decides (ctx.gameOn, see
-- dispatch.lua) while it can be told; ctx.isOn (the params as this Lua
-- state reads them) only before that.
function M.on(ctx)
	if type(ctx) ~= "table" then return false end
	local g = M.gameOn(ctx)
	if g ~= nil then return g end
	return type(ctx.isOn) == "function" and ctx.isOn(M.ID) == true
end

-- what has been refused in this Lua state (one line each), whether a
-- failed read and the first read's report were logged, and the game
-- script's switch as the last TICK brought it (nil: none yet)
local refused = {}
local readFailed = false
local reported = false
local tickOn = nil

local function say(msg)
	local f = log and log.message or print
	f("[AgeOfMobility] dev_tests: " .. msg)
end

-- api's call at that path, or nil. Looked up in pcall and tested for nil
-- only: the engine's calls are callable values whose type() may be
-- "table" (api.engine's and react's fireEvent in the GUI, 2026-11-26 and
-- 2026-12-12), and a type() == "function" test read every such call as
-- missing ("no api.engine.config.getModParams" in each GUI read line).
local function apiCall(a, b, c)
	local ok, f = pcall(function()
		local t = api[a][b]
		if c ~= nil then t = t[c] end
		return t
	end)
	if ok then return f end
	return nil
end

-- the switch as the mod params give it here: true / false, or nil and why
-- they cannot be read; third: the raw value. The same index rule as the
-- game script's options (registry.options: 2 = on, else the default, off).
function M.paramRead()
	local getModParams = apiCall("engine", "config", "getModParams")
	if getModParams == nil then return nil, "no api.engine.config.getModParams" end
	local ok, all = pcall(getModParams)
	if not ok then return nil, "getModParams failed: " .. tostring(all) end
	if type(all) ~= "table" then return nil, "getModParams gave " .. type(all) end
	local raw = all[registry.MOD_ID]
	local v = type(raw) == "table" and raw[registry.paramKey(M.ID)] or nil
	local on = registry.options({ { id = M.ID, defaultEnabled = false } }, raw)[M.ID].enabled == true
	return on, type(raw) == "table" and "read" or ("no " .. registry.MOD_ID .. " in it (" .. type(raw) .. ")"), v
end

function M.paramOn()
	return (M.paramRead())
end

-- the GUI script's answer (EV_READ): true, false (an answer without on),
-- "none" (no answer: nil), nil when the call failed (its error logged once)
local function scriptOn()
	local fire = apiCall("gui", "fireGuiScriptEvent")
	if fire == nil then return nil end
	local ok, res = pcall(fire, M.UI_ID, M.EV_READ, {})
	if not ok then
		if not readFailed then
			readFailed = true
			say("the GUI script could not be asked: " .. tostring(res))
		end
		return nil
	end
	if res == nil then return "none" end
	return type(res) == "table" and res.on == true
end

local function word(v)
	if v == nil then return "unknown" end
	if v == "none" then return "no answer" end
	return v and "on" or "off"
end

-- aom_window's TICK (every 2 s from the GUI script, main thread) carries
-- the game script's switch: { devTests = true / false }, absent while the
-- GUI script cannot tell
function M.noteTick(p)
	if type(p) == "table" and type(p.devTests) == "boolean" then tickOn = p.devTests end
end

-- react recipes (no ctx there): whether the tools are on. Only on a test
-- event or a click, never per frame (the API is restricted in renders).
-- What decides, first known first:
-- 1. the game script's switch as aom_window's TICK brought it (the GUI
--    script reads the game script's record in the saved state),
-- 2. the mod params as read here,
-- 3. the GUI script's answer to EV_READ.
-- Before the first TICK (a test sent in the first seconds of a load, or
-- with aom_window off) 2 and 3 decide as before.
-- 2 and 3 alone refused the tests sent from an outside tool while the
-- game script had the switch on (2026-11-18, twice): neither the params
-- read on the GUI side nor that answer can be trusted to agree with the
-- game. The first call in a Lua state logs one line with all three.
function M.guiOn()
	local p, why, raw
	local s
	if not reported or tickOn == nil then
		p, why, raw = M.paramRead()
	end
	if not reported then
		reported = true
		s = scriptOn()
		local verdict
		if tickOn ~= nil then verdict = tickOn elseif p ~= nil then verdict = p else verdict = s == true end
		say("GUI read: game script (tick) " .. word(tickOn) .. "; mod params " .. word(p) .. " (" .. tostring(why) ..
			", raw " .. tostring(raw) .. "); GUI script " .. word(s) .. " -> " .. (verdict and "on" or "off"))
	end
	if tickOn ~= nil then return tickOn end
	if p ~= nil then return p end
	if s == nil then s = scriptOn() end
	return s == true
end

-- Test events only the game script takes (its handleEvent), sent by hand
-- as react events (an outside tool's `event` fires them on the GUI side,
-- where the game script never hears them). The AoM button, always there,
-- hands them on as commands (M.relay). The ones with a window of their own
-- (industry_upgrades.stock_test, strawberries.place / demand) are handed
-- on by that window and are not listed here. One fired before the button
-- is drawn, or with aom_window off, reaches nobody (no line either).
-- aom_window's rule hint tests: a hint's seen mark cleared, the save's
-- switch set, the welcome / decade / hint marked seen as a close would
-- (aom_window/view.lua EV_HINT_RESET / EV_HINTS_SET / EV_SEEN_TEST);
-- the company records' reading times set to zero (EV_LOOK_RESET)
M.RELAYED = { "industry_spawn_weights.probe", "aom_window.hint_reset", "aom_window.hints_set", "aom_window.seen_test", "industry_closure.attract_skip", "aom_window.look_reset" }

-- plain values only, as a command takes them: strings, numbers, booleans
-- and one level of lists / maps of them (ids, tags, a count)
local MAX_ITEMS = 64
local function plainValue(v)
	local t = type(v)
	if t == "string" or t == "boolean" then return v end
	if t == "number" then return v == v and v or nil end
	return nil
end
function M.plain(p)
	if type(p) ~= "table" then return {} end
	local out, n = {}, 0
	for k, v in pairs(p) do
		if n >= MAX_ITEMS then break end
		if type(k) == "string" or type(k) == "number" then
			local pv = plainValue(v)
			if pv == nil and type(v) == "table" then
				pv = {}
				local m = 0
				for k2, v2 in pairs(v) do
					if m >= MAX_ITEMS then break end
					local q = plainValue(v2)
					if q ~= nil and (type(k2) == "string" or type(k2) == "number") then pv[k2] = q; m = m + 1 end
				end
			end
			if pv ~= nil then out[k] = pv; n = n + 1 end
		end
	end
	return out
end

-- One of M.RELAYED fired as a react event: to the game script as a command
-- while the tools are on (the game script checks again), refused with
-- its one line while off. react: the GUI's react module (enqueueJoin: the
-- command goes from the main thread). Returns whether it was sent.
function M.relay(react, name, p)
	if not M.guiOn() then
		M.refuse(name)
		return false
	end
	local q = M.plain(p)
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", M.UI_ID, name, q))
		end)
		-- one line per relayed test event (sent by hand, a few at most): a
		-- test sees which of its events the GUI fired (an outside tool that
		-- sends two in one second may get only the last fired)
		if ok then say(name .. " relayed to the game script") else say(name .. " not sent to the game script: " .. tostring(err)) end
	end, "dev_tests.relay")
	return true
end

-- A test event that came while the tools are off: one line per what (an
-- event name) in this Lua state. Returns whether it logged.
function M.refuse(what)
	what = tostring(what)
	if refused[what] then return false end
	refused[what] = true
	say(what .. " ignored: the development test tools are off (mod setting " .. M.PARAM .. ")")
	return true
end

-- for tests
function M._reset() refused, readFailed, reported, tickOn = {}, false, false, nil end

return M
