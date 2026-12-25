-- The vehicle window's ageing card of vehicle_aging, after the UI design
-- (the design draft's "3. 路線の窓・車両の窓", tone A "vanilla", D-20261117-12)
-- and the gauge of D-20261216-01 (as its mock
-- draws it): a bar of the age over the lifespan
-- ("28/35 years"), in base's colour within the lifespan and alone in the
-- card; past it, above the bar, the running cost, pollution and noise
-- surcharges as icons with "+x%" in base's negative colour (noise after
-- pollution, as vanilla's vehicle window has them), the bar full in
-- base's warning colour, and under it that a new vehicle sets it back.
-- With vehicle_aging off, vehicle_lifespans' rail line ("Rail vehicles
-- last long (lifespan N years)") alone, as before; with it on, the rail
-- line is left out (the bar's text has the lifespan). Both features
-- answer the same read and both fire the TICK.
--
-- No game API in the render: the data comes from one
-- api.gui.fireGuiScriptEvent(EV_READ) call made from react events only
-- (the mount and vehicle_aging's TICK, fired every 2 s by its GUI script
-- while the feature is on), as the AoM window does (CONTRIBUTING: recipes
-- may render where the API is restricted). The GUI script builds the data
-- on the main thread (vehicle_aging.lua vehicleLine, model.vehicleView).
local react = ug_require "::/gui/main/react.lua"
local vehicle_eow = ug_require "::/gui/entity_window/vehicle/vehicle_eow.script.tl"
local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
-- this react state's wrap of vanilla's vehicle ages (age_display.lua): its
-- counts go with the read, the only way they reach the read-only readout
-- (an eval cannot read the react state)
local ageDisplay = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local mods = ui.load(ug_require, guard.deferFields)

-- the plugin's params, whichever way the extension point hands them
local unwrap = guard.unwrap

-- { aging = the card's data or nil, rail = the rail line or nil } for a
-- vehicle; nil when it could not be read (the old one stays)
local function read(entity)
	local okD, display = pcall(ageDisplay.report)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, model.UI_ID, model.EV_READ, { entity = entity, display = okD and display or nil })
	if not ok or type(res) ~= "table" then return nil end
	local aging = type(res.aging) == "table" and type(res.aging.title) == "string" and res.aging or nil
	local rail = type(res.rail) == "string" and res.rail ~= "" and res.rail or nil
	return { aging = aging, rail = rail }
end

-- the card's rows: a pure function of builtin, base's modules and the
-- data (model.vehicleView), so the tests can build it. The rail line is
-- not among them (D-20261216-01 addendum 2: the bar's text has the
-- lifespan); it shows only with the ageing off (below).
local function rows(b, m, a)
	local out = {}
	if a.state == "aged" then
		local cost = type(a.cost) == "table" and a.cost or {}
		local pol = type(a.pollution) == "table" and a.pollution or {}
		local noise = type(a.noise) == "table" and a.noise or {}
		out[#out + 1] = ui.hbox(b, {
			-- an empty text takes the free width so the surcharges sit at
			-- the right end, as when the age stood there (the mock keeps
			-- them right). They take none: held in one aom-effect
			-- (gravity 0) as express_fare's fare is. Each
			-- IconLabelIndicator alone in the row took a share of the free
			-- width in game (2026-11-17, 30_vehicle: ~35 units right of
			-- "+50%", the two spread apart)
			ui.text(b, "", "body", "aom-grow"),
			-- each in a cell Component as the fare's indicator is in
			-- ui.effect, so !aom-effect Component holds it as there
			b.Component{ meta = { class = "aom-effect" }, layout = ui.hbox(b, {
				b.Component{ layout = ui.hbox(b, { ui.negative(b, m, { icon = ui.ICON.upkeep, label = cost.label, tooltip = cost.tooltip }) }) },
				b.Component{ layout = ui.hbox(b, { ui.negative(b, m, { icon = ui.ICON.pollution, label = pol.label, tooltip = pol.tooltip }) }) },
				b.Component{ layout = ui.hbox(b, { ui.negative(b, m, { icon = ui.ICON.noise, label = noise.label, tooltip = noise.tooltip }) }) },
			}) },
		})
	end
	-- the bar's tooltip tells the surcharges' rules (D-20261216-15, model.
	-- barTip). Full and yellow past the lifespan
	-- (aom-aging-bar), base's colour before it (aom-aging-gauge: across
	-- the card only)
	if type(a.bar) == "table" then
		local full = a.state == "aged"
		out[#out + 1] = ui.progress(b, m, { value = a.bar.value, text = a.bar.text, tooltip = a.bar.tooltip }, full and "aom-aging-bar" or "aom-aging-gauge")
	end
	if a.state == "aged" and a.note then out[#out + 1] = ui.text(b, a.note, "annotation") end
	return out
end

local NAME = "AoM_VehicleAging"

-- guarded (core/plugin_guard.lua): an error leaves the card out, not the
-- whole vehicle window, and goes to the log once
local AoM_VehicleAging = react.RegisterPluginRecipe(vehicle_eow.VehicleEowExtensionPoint, NAME, guard.render(NAME, "vehicle", function(params)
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
	react.onEvent(model.EV_TICK, refresh)
	local c = cur:old()
	local d = c.entity == params.entityId and c.data or nil
	-- the player's vehicles only (vanilla's condition card does the same)
	local own = params.ownershipState == nil or params.ownershipState == "Player"
	if not d or not own then return ui.empty(builtin) end
	if d.aging then
		return ui.card(builtin, mods, { title = d.aging.title, rows = rows(builtin, mods, d.aging), params = params })
	end
	if d.rail then
		-- grey: a state no action changes
		return ui.vbox(builtin, { ui.text(builtin, d.rail, "body", "aom-note") }, "box-plugin-vertical-space")
	end
	return ui.empty(builtin)
end, function()
	return ui.empty(builtin)
end))

-- for tests
local testing = { read = read, unwrap = unwrap, rows = rows }

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { AoM_VehicleAging = AoM_VehicleAging, _testing = testing }
end
