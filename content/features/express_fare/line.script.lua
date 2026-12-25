-- The line window's express fare card (line.res.lua), after the UI design
-- (the design draft's "3. 路線の窓・車両の窓", tone A "vanilla", D-20261117-12):
-- the running speed (D-20261221-10) with its tier, the fare surcharge as base's boosters
-- show their effect (green while the line is rated), base's bar with marks
-- at the two thresholds, and how far the next tier is; under a separator,
-- the estimate as the line runs now, also a white mark on the bar (the
-- design's "3c", D-20261118-03). No game API in a
-- render or step (aom_window/window.script.lua: recipes may render where
-- the API is restricted): the card's data comes from one
-- api.gui.fireGuiScriptEvent(EV_READ) made on mount and on the GUI
-- script's tick (express_fare.lua gui.update fires it every 2 s), and the
-- GUI script builds it on the main thread (model.lineView; the estimate
-- read again at most every few seconds, express_fare.lua estimateOf). With the
-- feature off, or for a kind of line the setting does not rate, nothing
-- answers and the card is empty.
local react = ug_require "::/gui/main/react.lua"
local line_eow = ug_require "::/gui/entity_window/line/line_eow.script.tl"
local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"
local card = require "hummer_age_of_mobility::/features/express_fare/card.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local mods = ui.load(ug_require, guard.deferFields)

local MOD_ID = "hummer_age_of_mobility"

local said = 0
local function say(msg)
	said = said + 1
	if said > 3 then return end
	local f = log and log.message or print
	f("[AgeOfMobility] express_fare: " .. msg)
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	return ui.key(a) == ui.key(b)
end

-- the card's data for line, nil when nobody answers
local function read(line)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, MOD_ID, model.EV_READ, { line = line })
	if ok and type(res) == "table" and type(res.title) == "string" then return res end
	if not ok then say("read failed: " .. tostring(res)) end
	return nil
end

-- the card's rows (express_fare/card.lua, shared with the vehicle window)
local function rows(b, m, data)
	return card.rows(b, m, data)
end

local NAME = "AoM_ExpressFareLine"

local function empty()
	return ui.empty(builtin)
end

-- guarded (core/plugin_guard.lua): an error leaves this card out, not the
-- whole line window, and goes to the log once
local AoM_ExpressFareLine = react.RegisterPluginRecipe(line_eow.LineEowExtensionPoint, NAME, guard.render(NAME, "line", function(p)
	p = p or {}
	local line = p.entityId
	local data = react.useState(nil)
	local refresh = guard.callback(NAME, "line", line, "read", function()
		local v = read(line)
		if not same(v, data:old()) then data:set(v) end
	end)
	react.onMount(refresh)
	react.onEvent(model.EV_TICK, refresh)
	local v = data:old()
	if not v then return empty() end
	-- the estimate under base's separator line (the design's 3c)
	return ui.card(builtin, mods, { title = v.title, rows = rows(builtin, mods, v), more = card.estimateRows(builtin, v), params = p, localKey = "aomExpressFare" })
end, empty))

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_ExpressFareLine = AoM_ExpressFareLine, _testing = { same = same, rows = rows, read = read } }
end
