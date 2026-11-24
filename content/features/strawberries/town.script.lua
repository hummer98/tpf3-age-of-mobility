-- strawberries' prototype card in base's town window (town.res.lua): the
-- town's strawberry demand, the strawberry farms on the map, and two buttons:
-- place a farm near this town, add the demand to this town.
--
-- No game API in a render (CONTRIBUTING): what the card shows comes from
-- api.gui.fireGuiScriptEvent (strawberries gui.handleEvent, main thread),
-- asked on mount and after a click; the requests go to the game script as
-- a command from enqueueJoin (as industry_closure does). The react events
-- card.EV_PLACE / EV_DEMAND with { town = id } do what the buttons do,
-- for the card of that town's window (sent from an external tool).
local react = ug_require "::/gui/main/react.lua"
local card = require "hummer_age_of_mobility::/features/strawberries/card.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")

local said = {}
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	f("[AgeOfMobility] strawberries: " .. msg)
end

local function ask(town)
	if town == nil then return nil end
	local ok, r = pcall(api.gui.fireGuiScriptEvent, card.UI_ID, card.EV_QUOTE, { town = town })
	if ok and type(r) == "table" then return r end
	if not ok then say("ask", "quote failed: " .. tostring(r)) end
	return nil
end

local function send(name, town)
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", card.UI_ID, name, { town = town }))
		end)
		if not ok then say("send", name .. " not sent: " .. tostring(err)) end
	end, name)
end

local function empty()
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = {} }
end

local NAME = "AoM_StrawberriesTown"

local exports = {}
local okT, town_eow = pcall(ug_require, "::/gui/entity_window/town/town_eow.script.tl")
if okT and type(town_eow) == "table" then
	exports.AoM_StrawberriesTown = react.RegisterPluginRecipe(town_eow.TownEowExtensionPoint, NAME, guard.render(NAME, "town", function(params)
		params = params or {}
		local town = params.entityId
		local q = react.useState(nil)
		local sent = react.useState(false)
		local function request(name)
			send(name, town)
			sent:set(true)
			q:set(ask(town))
		end
		react.onMount(guard.callback(NAME, "town", town, "mount", function() q:set(ask(town)) end))
		react.onEvent(card.EV_PLACE, guard.callback(NAME, "town", town, "event", function(_, p)
			if card.forTown(p, town) then request(card.EV_PLACE) end
		end))
		react.onEvent(card.EV_DEMAND, guard.callback(NAME, "town", town, "event", function(_, p)
			if card.forTown(p, town) then request(card.EV_DEMAND) end
		end))
		local node = card.build(builtin, q:old(), sent:old(), {
			onPlace = guard.callback(NAME, "town", town, "place", function() request(card.EV_PLACE) end),
			onDemand = guard.callback(NAME, "town", town, "demand", function() request(card.EV_DEMAND) end),
		})
		return node or empty()
	end, empty))
else
	say("load", "town window module not loaded: " .. tostring(town_eow))
end

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
