-- The closure card in the industry window: a plugin of the base entity
-- window's extension point (gui/entity_window/industry/industry_eow
-- IndustryEowExtensionPoint; industry.res.lua), so nothing of the base is
-- replaced. The attraction is no card any more: a tool of the build
-- menu's perks (attract_tool.script.lua, D-20261118-11).
--
-- No game API in a render: what a card shows comes from
-- api.gui.fireGuiScriptEvent (the GUI script builds the quote on the main
-- thread, industry_closure gui.handleEvent), asked on mount and on clicks;
-- the request goes to the game script as a command from enqueueJoin (as
-- aom_window does). The game script checks everything again and bills.
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local contentCard = guard.deferFields(ug_require "::/gui/main/content_card.tl", { "ContentCard" })
local panel = require "hummer_age_of_mobility::/features/industry_closure/panel.lua"
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"

local UI_ID = "hummer_age_of_mobility"
local EV = {
	quoteClose = "industry_closure.quote_close",
	result = "industry_closure.result",
	close = "industry_closure.close",
}

local said = {}
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	f("[AgeOfMobility] industry_closure: " .. msg)
end

local function ask(name, p)
	local ok, r = pcall(api.gui.fireGuiScriptEvent, UI_ID, name, p)
	if ok and type(r) == "table" then return r end
	if not ok then say("ask", name .. " failed: " .. tostring(r)) end
	return nil
end

local function send(name, p)
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", UI_ID, name, p))
		end)
		if not ok then say("send", name .. " not sent: " .. tostring(err)) end
	end, name)
end

-- a quote for another entity (a window turned to another one) is not shown
local function mine(q, entity)
	if type(q) == "table" and q.entity ~= nil and q.entity ~= entity then return nil end
	return q
end

local function empty()
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = {} }
end

-- A plugin's root must be a layout: base's react_transform rejects a
-- Component there ("Recipe child must be a layout", TransformDefault) and
-- the whole GUI reloads (2026-11-16, seen in the game). The body goes into base's
-- ContentCard (the card's ground, frame and padding, vanilla_ui_guideline
-- ch. 10) under the heading with the AoM tag (logo.lua withHeading;
-- ContentCard's own title is a string only), as industry_upgrades' card.
-- ContentCard opens its callouts through gameCtx (content_card.tl
-- InfoCalloutWrapper): without one, the body alone.
local function root(node, title, params, key)
	if node == nil then return empty() end
	local card
	if params.gameCtx ~= nil then
		card = contentCard.ContentCard{
			meta = { localKey = key },
			initialCalloutTextPermanent = "",
			extraChildrenPermanent = { node },
			initialCalloutTextCollapsible = "",
			gameCtx = params.gameCtx,
			showOnRightSide = params.showCalloutOnRightSide,
		}
	else
		card = builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = { node } }
	end
	return builtin.BoxLayout{
		meta = { class = "box-plugin-vertical-space" },
		orientation = builtin.type.Orientation.Vertical,
		children = { logo.withHeading(builtin, title, card) },
	}
end

-- the card's buttons guarded too: a click runs in react's step as well
local function guarded(name, window, entity, cb)
	local out = {}
	for k, fn in pairs(cb) do out[k] = guard.callback(name, window, entity, k, fn) end
	return out
end

local function industryWindow(industry_eow)
	local NAME = "AoM_IndustryClosure"
	-- guarded (core/plugin_guard.lua): an error leaves this card out, not
	-- the whole industry window, and goes to the log once
	return react.RegisterPluginRecipe(industry_eow.IndustryEowExtensionPoint, NAME, guard.render(NAME, "industry", function(params)
		params = params or {}
		local entity = params.entityId
		local q = react.useState(nil)
		local sel = react.useState({ step = "idle" })
		react.onMount(guard.callback(NAME, "industry", entity, "mount", function() q:set(ask(EV.quoteClose, { industry = entity })) end))
		local node = panel.closure(builtin, mine(q:old(), entity), sel:old(), guarded(NAME, "industry", entity, {
			-- asked again: the money or the year may have changed
			onArm = function()
				local nq = ask(EV.quoteClose, { industry = entity })
				q:set(nq)
				if nq and nq.ok and nq.enough then sel:set({ step = "confirm" }) end
			end,
			onConfirm = function()
				send(EV.close, { industry = entity })
				sel:set({ step = "sent" })
			end,
			onCancel = function() sel:set({ step = "idle" }) end,
			onResult = function()
				local r = ask(EV.result, { kind = "close", entity = entity })
				sel:set({ step = "sent", result = r and r.text or nil })
			end,
		}))
		return root(node, panel.closureTitle(q:old()), params, "hummer_aom_closure")
	end, empty))
end

-- a base module that cannot be loaded leaves that window without the card
local function base(path)
	local ok, m = pcall(ug_require, path)
	if ok and type(m) == "table" then return m end
	say("load", path .. " not loaded: " .. tostring(m))
	return nil
end

local exports = { EV = EV }
local industry_eow = base("::/gui/entity_window/industry/industry_eow.script.tl")
if industry_eow then exports.AoM_IndustryClosure = industryWindow(industry_eow) end

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
