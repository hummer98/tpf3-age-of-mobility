-- The vehicle window's express fare card (vehicle_eow.res.lua), after the
-- UI design (the design's "3c", D-20261118-03): the rating of the
-- vehicle's line as the line window shows it (express_fare/card.lua),
-- under a grey line naming that line, which opens the line's window. A
-- vehicle of a kind not rated (setting "Lines rated") gets no card; one of
-- a rated kind on no line a grey line that it pays no express fare. The
-- train's own last lap is for later.
--
-- No game API in the render: the data comes from one
-- api.gui.fireGuiScriptEvent(EV_VEHICLE) made on mount and on the GUI
-- script's TICK (every 2 s while the feature is on), and express_fare.lua
-- builds it on the main thread (vehicleInfo, model.vehicleView).
local react = ug_require "::/gui/main/react.lua"
local vehicle_eow = ug_require "::/gui/entity_window/vehicle/vehicle_eow.script.tl"
local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"
local card = require "hummer_age_of_mobility::/features/express_fare/card.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local mods = ui.load(ug_require, guard.deferFields)

local MOD_ID = "hummer_age_of_mobility"

-- { fare = card or nil } for a vehicle; nil when it could not be read or
-- the answer is odd (the old one stays)
local function read(entity)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, MOD_ID, model.EV_VEHICLE, { entity = entity })
	-- nobody answering (the feature off): no card, as the line window's
	if ok and res == nil then return { fare = nil } end
	if not ok or type(res) ~= "table" then return nil end
	local c = res.fare
	if type(c) == "table" and type(c.title) == "string" then return { fare = c } end
	if c == false then return { fare = nil } end
	return nil
end

-- the card's rows: the line's row (a button when onClick), then the line
-- window's rows (card.rows); a pure function of builtin, base's modules
-- and the data
local function rows(b, m, c, onClick)
	local out = {}
	local first = card.lineRow(b, c, onClick)
	if first then out[1] = first end
	for _, r in ipairs(card.rows(b, m, c)) do out[#out + 1] = r end
	return out
end

local NAME = "AoM_ExpressFareVehicle"

-- guarded (core/plugin_guard.lua): an error leaves the card out, not the
-- whole vehicle window, and goes to the log once
local AoM_ExpressFareVehicle = react.RegisterPluginRecipe(vehicle_eow.VehicleEowExtensionPoint, NAME, guard.render(NAME, "vehicle", function(params)
	params = params or {}
	-- the data with the vehicle it was read for: the window may be turned
	-- to another vehicle, whose data comes with the next tick
	local cur = react.useState({ entity = nil, key = "" })
	-- the player's vehicles only (base's condition card does the same):
	-- another company's are not read at all
	local own = params.ownershipState == nil or params.ownershipState == "Player"
	local refresh = guard.callback(NAME, "vehicle", params.entityId, "read", function()
		if not own then return end
		local s = read(params.entityId)
		if s == nil then return end
		local k = ui.key(s)
		local old = cur:old()
		if k ~= old.key or old.entity ~= params.entityId then cur:set({ entity = params.entityId, key = k, data = s }) end
	end)
	react.onMount(refresh)
	react.onEvent(model.EV_TICK, refresh)
	local c = cur:old()
	local d = c.entity == params.entityId and c.data and c.data.fare or nil
	if not d or not own then return ui.empty(builtin) end
	-- the line's window, as base's vehicle window opens it from its line.
	-- Only a missing fireEvent leaves the row plain text: base's react.lua
	-- hands on api.gui.react.fireEvent, a callable engine value whose type()
	-- is "table", not "function" (build 40460, BHP's e2e of 2026-12-12), so
	-- a type check never made the button. A call that raises is caught by
	-- guard.callback and logged once.
	local line = type(d.line) == "table" and d.line.entity or nil
	local open = line ~= nil and react.fireEvent ~= nil and guard.callback(NAME, "vehicle", params.entityId, "open line", function()
		react.fireEvent(nil, "selectEntity", { entity = line, stack = true })
	end) or nil
	return ui.card(builtin, mods, { title = d.title, rows = rows(builtin, mods, d, open), params = params, localKey = "aomExpressFareVehicle" })
end, function()
	return ui.empty(builtin)
end))

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_ExpressFareVehicle = AoM_ExpressFareVehicle, _testing = { read = read, rows = rows } }
end
