-- The vehicle window's ageing card of vehicle_aging, after the UI design
-- (the design draft's "3. 路線の窓・車両の窓", tone A "vanilla", D-20261117-12):
-- past the lifespan, the age and the lifespan, the running cost and the
-- emission surcharges as icons with "+x%" in base's negative colour, the
-- years past the lifespan as a bar in base's warning colour, and that a
-- new vehicle sets it back; within the lifespan, the years left. With
-- vehicle_aging off, vehicle_lifespans' rail line ("Rail vehicles last
-- long (lifespan N years)") alone, as before. Both features answer the
-- same read and both fire the TICK; the rail line goes under the card
-- while the vehicle is within its lifespan.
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
	local ok, res = pcall(api.gui.fireGuiScriptEvent, model.UI_ID, model.EV_READ, { entity = entity })
	if not ok or type(res) ~= "table" then return nil end
	local aging = type(res.aging) == "table" and type(res.aging.title) == "string" and res.aging or nil
	local rail = type(res.rail) == "string" and res.rail ~= "" and res.rail or nil
	return { aging = aging, rail = rail }
end

-- the card's rows: a pure function of builtin, base's modules and the
-- data (model.vehicleView), so the tests can build it
local function rows(b, m, a, rail)
	local out = {}
	if a.state == "aged" then
		local cost = type(a.cost) == "table" and a.cost or {}
		local em = type(a.emission) == "table" and a.emission or {}
		out[#out + 1] = ui.hbox(b, {
			-- the age takes the free width, the surcharges none: they are
			-- held in one aom-effect (gravity 0) as express_fare's fare is.
			-- Each IconLabelIndicator alone in the row took a share of the
			-- free width in game (2026-11-17, 30_vehicle: ~35 units right
			-- of "+50%", the two spread apart)
			ui.text(b, a.age, "body", "aom-grow"),
			-- each in a cell Component as the fare's indicator is in
			-- ui.effect, so !aom-effect Component holds it as there
			b.Component{ meta = { class = "aom-effect" }, layout = ui.hbox(b, {
				b.Component{ layout = ui.hbox(b, { ui.negative(b, m, { icon = ui.ICON.upkeep, label = cost.label, tooltip = cost.tooltip }) }) },
				b.Component{ layout = ui.hbox(b, { ui.negative(b, m, { icon = ui.ICON.pollution, label = em.label, tooltip = em.tooltip }) }) },
			}) },
		})
		if type(a.bar) == "table" then out[#out + 1] = ui.progress(b, m, a.bar, "aom-aging-bar") end
		if a.note then out[#out + 1] = ui.text(b, a.note, "annotation") end
	else
		-- within the lifespan: the years left and the rail line are states
		-- the player cannot change by an action, in grey (aom-note)
		if a.note then out[#out + 1] = ui.text(b, a.note, "annotation", "aom-note") end
		if rail then out[#out + 1] = ui.text(b, rail, "annotation", "aom-note") end
	end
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
		return ui.card(builtin, mods, { title = d.aging.title, rows = rows(builtin, mods, d.aging, d.rail), params = params })
	end
	if d.rail then
		-- grey as under the ageing card: a state no action changes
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
