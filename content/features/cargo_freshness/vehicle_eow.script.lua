-- The vehicle window's freshness card of cargo_freshness
-- (vehicle_eow.res.lua), after the design draft's "3b": per perishable
-- cargo type aboard, base's booster row (industry_eow.script.tl
-- CargoBoosterRow: the cargo icon with "items at the full surcharge /
-- items", the oldest item's deadline left as a bar, the surcharge if
-- delivered now as the ticket icon and "+n%"), green while at the full
-- surcharge and grey after, by base's booster-widget rules; under it a
-- clock line; at the end a grey note that only town buildings pay. No
-- card at all when nothing perishable is aboard or the feature is off.
--
-- No game API in the render: the data comes from one
-- api.gui.fireGuiScriptEvent(EV_READ) made on mount and on the GUI
-- script's TICK (every 2 s while the feature is on), and
-- cargo_freshness.lua builds it on the main thread (card.lua build).
local react = ug_require "::/gui/main/react.lua"
local vehicle_eow = ug_require "::/gui/entity_window/vehicle/vehicle_eow.script.tl"
local card = require "hummer_age_of_mobility::/features/cargo_freshness/card.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local mods = ui.load(ug_require, guard.deferFields)

-- base's cargo icon with its count (industry_react_util IconAndLabelWidget,
-- the booster row's first cell), deferred like the rest; nil: plain widgets
local IconAndLabel = (function()
	local ok, m = pcall(ug_require, "::/gui/entity_window/industry_react_util.tl")
	if ok and type(m) == "table" and m.IconAndLabelWidget ~= nil then return guard.defer(m.IconAndLabelWidget) end
	return nil
end)()

local WATCH = "::/gui/entity_window/icons/symbol_stop_watch.tga"

-- { fresh = card or nil } for a vehicle; nil when it could not be read
-- (the old one stays)
local function read(entity)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, card.UI_ID, card.EV_READ, { entity = entity })
	if not ok or type(res) ~= "table" then return nil end
	local c = res.fresh
	if type(c) == "table" and type(c.title) == "string" and type(c.rows) == "table" then return { fresh = c } end
	if c == false then return { fresh = nil } end
	return nil
end

-- the card's rows from card.build's data: a pure function of builtin,
-- base's modules and the data (the tests pass recorders)
local function rows(b, m, icon, c)
	local H, V = b.type.Orientation.Horizontal, b.type.Orientation.Vertical
	local function box(children, o) return b.BoxLayout{ orientation = o or H, children = children } end
	-- a cell of a booster row: base's booster-widget rules colour what is in
	-- a "boosted" cell green, the rest grey
	local function cell(on, child) return b.Component{ meta = { class = on and "boosted" or "" }, layout = box({ child }) } end
	local function empty() return b.Component{ layout = box({}) } end
	local gru = m and m.gui_react_util
	local ewu = m and m.entity_window_util
	local tableRows = {}
	for _, r in ipairs(type(c.rows) == "table" and c.rows or {}) do
		r = type(r) == "table" and r or {}
		local count = tostring(r.inZone or 0) .. "/" .. tostring(r.total or 0)
		local first
		if icon then
			first = icon{ icon = r.icon, iconTooltip = r.name, count = count, countTooltip = r.countTip }
		else
			first = box({
				b.ImageView{ meta = { tooltip = r.name }, path = r.icon },
				ui.text(b, count, "body", nil, r.countTip),
			})
		end
		local bar = type(r.bar) == "table" and r.bar or {}
		local v = math.max(0, math.min(1, tonumber(bar.value) or 0))
		-- at the full surcharge base's main bar (green in a boosted cell),
		-- after it the extra one (grey), as base's waiting boosters; the text
		-- laid over with the tooltip too (card_ui.progressDisplay: base's
		-- ProgressDisplay gives it to the bars only), in a Component sized as
		-- base's booster bar (card.css.lua !aom-fresh-bar)
		local barNode = ui.progressDisplay(b, ewu, { value = bar.on and v or 0, extraValue = bar.on and 0 or v, text = bar.text, tooltip = bar.tooltip, class = "aom-fresh-bar" })
		if not barNode then
			barNode = b.ProgressBar{ meta = { class = "font-scale-annotation", tooltip = bar.tooltip }, value = v }
		end
		local fare = type(r.fare) == "table" and r.fare or {}
		local eff
		if gru and gru.IconLabelIndicator then
			eff = gru.IconLabelIndicator{ meta = { class = "boost-factor-indicator" }, iconPath = ui.ICON.fare, label = tostring(fare.label or ""), tooltip = fare.tooltip }
		else
			eff = box({ b.ImageView{ meta = { tooltip = fare.tooltip }, path = ui.ICON.fare }, ui.text(b, fare.label, "annotation", nil, fare.tooltip) }, V)
		end
		tableRows[#tableRows + 1] = b.Row{ cells = { cell(bar.on == true, first), cell(bar.on == true, barNode), cell(fare.on == true, eff) } }
		-- the clock line, from the icon's right (the bar's column): past the
		-- deadline in grey (aom-note), a state no action changes
		local clock = type(r.clock) == "table" and r.clock or {}
		tableRows[#tableRows + 1] = b.Row{ cells = {
			empty(),
			b.Component{ meta = { class = "aom-fresh-clock" }, layout = box({
				b.ImageView{ meta = { class = clock.late and "aom-fresh-watch, aom-note" or "aom-fresh-watch" }, path = WATCH },
				ui.text(b, clock.text, "annotation", clock.late and "aom-note" or nil),
			}) },
			empty(),
		} }
	end
	local out = {}
	if #tableRows > 0 then
		-- base's booster table: the bar's column takes the room
		out[1] = b.Component{ meta = { class = "booster-widget" }, layout = b.TableLayout{ rows = tableRows, columnWeights = { -1, 50, -1 } } }
	end
	if c.note then out[#out + 1] = ui.text(b, c.note, "annotation", "aom-note") end
	return out
end

local NAME = "AoM_CargoFreshness"

-- guarded (core/plugin_guard.lua): an error leaves the card out, not the
-- whole vehicle window, and goes to the log once
local AoM_CargoFreshness = react.RegisterPluginRecipe(vehicle_eow.VehicleEowExtensionPoint, NAME, guard.render(NAME, "vehicle", function(params)
	params = params or {}
	-- the data with the vehicle it was read for: the window may be turned
	-- to another vehicle, whose data comes with the next tick
	local cur = react.useState({ entity = nil, key = "" })
	local refresh = guard.callback(NAME, "vehicle", params.entityId, "read", function()
		local s = read(params.entityId)
		if s == nil then return end
		local k = ui.key(s)
		local old = cur:old()
		if k ~= old.key or old.entity ~= params.entityId then cur:set({ entity = params.entityId, key = k, data = s }) end
	end)
	react.onMount(refresh)
	react.onEvent(card.EV_TICK, refresh)
	local c = cur:old()
	local d = c.entity == params.entityId and c.data and c.data.fresh or nil
	-- the player's vehicles only (base's condition card does the same)
	local own = params.ownershipState == nil or params.ownershipState == "Player"
	if not d or not own then return ui.empty(builtin) end
	return ui.card(builtin, mods, { title = d.title, rows = rows(builtin, mods, IconAndLabel, d), params = params })
end, function()
	return ui.empty(builtin)
end))

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_CargoFreshness = AoM_CargoFreshness, _testing = { read = read, rows = rows } }
end
