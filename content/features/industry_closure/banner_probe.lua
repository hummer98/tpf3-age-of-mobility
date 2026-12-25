-- The town window's attraction line, made checkable in the game (an e2e
-- saw no line and no error: was the plugin loaded, did it
-- ask, for which town, and what did the GUI script answer).
-- Shared by the plugin (town_banner.script.lua) and the AoM button's
-- test event (aom_window/window.script.lua: one react Lua state, one
-- table): what the plugin did so far, and the line the test event logs.
-- Nothing here is logged every tick: the plugin logs its first read for a
-- town once, and only while the development test tools are on (the GUI
-- script's answer says so).
local M = {}

M.EV_TEST = "industry_closure.banner_test"
M.EV_STATE = "industry_closure.banner_state"

-- the plugin's side: loaded (its script ran), mounts (renders asked for
-- a line), reads, the last read ({ town, text })
local st = { loaded = false, reads = 0, logged = {} }

local function say(msg)
	pcall(log and log.message or print, "[AgeOfMobility] industry_closure: " .. msg)
end

function M.loaded()
	st.loaded = true
end

-- a read by the plugin: town asked, the answer's text (nil: none), dev
-- (the GUI script's answer carried the development switch)
function M.read(town, text, dev)
	st.reads = st.reads + 1
	st.last = { town = town, text = text }
	local k = tostring(town)
	if dev and not st.logged[k] then
		st.logged[k] = true
		say(string.format("town banner first read: town %s (%s), line %s", k, type(town), text and ("shown: " .. text) or "none"))
	end
end

-- the test event's line: the plugin's side and the GUI script's (gui:
-- its answer to EV_STATE, nil when it gave none)
function M.line(gui)
	local g = type(gui) == "table" and gui or nil
	local last = st.last
	local parts = {
		"town banner state:",
		"plugin " .. (st.loaded and "loaded" or "not loaded"),
		"reads " .. st.reads,
		"last read " .. (last and (tostring(last.town) .. " -> " .. (last.text or "none")) or "none"),
	}
	if g then
		parts[#parts + 1] = string.format("; GUI script: asked %s, last town asked %s, answered %s, job town %s (%s), phase %s",
			tostring(g.asked or 0), tostring(g.lastTown), tostring(g.lastAnswer or "none"), tostring(g.jobTown), tostring(g.jobTownType), tostring(g.phase))
	else
		parts[#parts + 1] = "; GUI script: no answer"
	end
	return table.concat(parts, " ")
end

-- the test event: asks the GUI script for its side and logs one line
function M.report()
	local ok, g = pcall(api.gui.fireGuiScriptEvent, "hummer_age_of_mobility", M.EV_STATE, {})
	local line = M.line(ok and g or nil)
	say(line)
	return line
end

function M._reset() st = { loaded = false, reads = 0, logged = {} } end

return M
