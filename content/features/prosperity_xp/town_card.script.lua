-- prosperity_xp's card in base's town window (town_card.res.lua), after
-- the UI design (the design draft's "2. 町の窓", tone A "vanilla",
-- D-20261117-12): the town's demanded cargo types as their icons (the ones
-- not yet delivered steadily faded, the name in the tooltip), "x/y types
-- delivered steadily" under them (the rule in its tooltip), and at the
-- right the effect as base's boosters show theirs: the house icon with
-- "+z%" and the circle_check, green while it works.
--
-- No game API in a render or step (CONTRIBUTING; seen in the game 2026-11-15): the
-- data comes from one api.gui.fireGuiScriptEvent(READ) call made on mount
-- and on the GUI script's TICK (react events, allowed contexts as in
-- aom_window), and prosperity_xp.lua gui.handleEvent builds it on the
-- main thread (card.lua build). While the feature is off the GUI script
-- does not answer and the card is empty.
local react = ug_require "::/gui/main/react.lua"
local town_eow = ug_require "::/gui/entity_window/town/town_eow.script.tl"
local card = require "hummer_age_of_mobility::/features/prosperity_xp/card.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local mods = ui.load(ug_require, guard.deferFields)

local function key(c)
	if type(c) ~= "table" or type(c.title) ~= "string" then return "" end
	return ui.key(c)
end

local function read(town)
	if town == nil then return nil end
	local ok, res = pcall(api.gui.fireGuiScriptEvent, card.UI_ID, card.EV_READ, { town = town })
	if ok and type(res) == "table" and type(res.title) == "string" then return res end
	return nil
end

-- The card's rows from card.build's data: a pure function of builtin and
-- base's modules (the tests pass recorders)
local function rows(b, m, c)
	local out = {}
	if c.state == "ok" then
		local icons = {}
		for _, g in ipairs(type(c.cargos) == "table" and c.cargos or {}) do
			icons[#icons + 1] = b.ImageView{
				meta = { class = g.ok and "aom-cargo" or "aom-cargo, aom-cargo-missing", tooltip = g.tip },
				path = g.icon,
			}
		end
		-- the icons and the count take the free width (aom-grow-box), the
		-- effect none (aom-effect), so "+z%" and its check sit together at
		-- the right end. In game with base's horizontal-spacer here
		-- (2026-11-17, 40_town_barnstaple) the free width showed between
		-- "+0%" and the check instead, as in express_fare's row before
		local left = b.Component{ meta = { class = "aom-grow-box" }, layout = ui.vbox(b, {
			b.Component{ meta = { class = "aom-prosperity-cargos" }, layout = b.FlowLayout{ children = icons } },
			ui.text(b, c.count, "body", nil, c.countTip),
		}) }
		local xp = type(c.xp) == "table" and c.xp or {}
		out[#out + 1] = ui.hbox(b, {
			left,
			ui.effect(b, m, { icon = ui.ICON.house, label = xp.label, tooltip = xp.tooltip, on = xp.on == true, class = "aom-effect" }),
		})
	end
	if type(c.note) == "table" then
		out[#out + 1] = ui.text(b, c.note.text, "annotation", c.note.class)
	end
	return out
end

local NAME = "AoM_ProsperityCard"

-- guarded (core/plugin_guard.lua): an error leaves this card out, not the
-- whole town window, and goes to the log once
local AoM_ProsperityCard = react.RegisterPluginRecipe(town_eow.TownEowExtensionPoint, NAME, guard.render(NAME, "town", function(params)
	params = params or {}
	local town = params.entityId
	local data = react.useState(nil)
	local refresh = guard.callback(NAME, "town", town, "read", function()
		local c = read(town)
		if key(c) ~= key(data:old()) then data:set(c) end
	end)
	react.onMount(refresh)
	react.onEvent(card.EV_TICK, refresh)
	local c = data:old()
	if type(c) ~= "table" then return ui.empty(builtin) end
	-- base's ContentCard opens its callouts through gameCtx: without one,
	-- the rows in a plain layout (card_ui.lua card, needCtx)
	return ui.card(builtin, mods, { title = c.title, rows = rows(builtin, mods, c), params = params, needCtx = true })
end, function()
	-- a layout even when it fails: a recipe's root must be one
	return ui.empty(builtin)
end))

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_ProsperityCard = AoM_ProsperityCard, _key = key, _rows = rows }
end
