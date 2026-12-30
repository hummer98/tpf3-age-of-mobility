-- The build menu's item for the heritage train's display, and the map's
-- action while it is chosen (place_tool.lua has the definitions and why the
-- action is our own).
--
-- Whether one can be placed, why not, and the vehicles come from the GUI
-- script (heritage_train.lua, PLACE_STATUS), asked from a join on the main
-- thread at most once a second: a recipe's body and steps may run on a
-- worker thread. The attraction tool does the same.
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local P = require "hummer_age_of_mobility::/features/heritage_train/place_tool.lua"
local statsReadout = require "hummer_age_of_mobility::/features/aom_window/stats_readout.lua"

local UI_ID = "hummer_age_of_mobility"
local FEATURE = "heritage_train"
local STATUS = "heritage_train.place_status"
local NAME = "AoM_HeritagePlaceTool"
local STATUS_SECONDS = 1

local said = {}
local function say(kind, msg)
	if said[kind] then return end
	said[kind] = true
	pcall(type(log) == "table" and log.message or print, "[AgeOfMobility] heritage_train: " .. msg)
end

local okBase, cru = pcall(ug_require, "::/gui/construction/construction_react_util.tl")
if not okBase or type(cru) ~= "table" then
	say("base", "no placing: construction_react_util not loaded: " .. tostring(cru))
	cru = nil
end

local function words()
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	local lang, out = text.language(), {}
	if okF and type(f) == "table" then
		for k, t in pairs(f.strings or {}) do out[k] = text.get(FEATURE, k, t, lang) end
		for k, t in pairs(f.runtimeStrings or {}) do out[k] = text.runtime(FEATURE, k, t, lang) end
	end
	-- vanilla's own word, on the key's prompt
	local okR, rotation = pcall(function() return _("Rotation") end)
	out.rotation = okR and type(rotation) == "string" and rotation or "Rotation"
	return out
end

------------------------------------------------------------------------
-- the item
------------------------------------------------------------------------

-- Whether the feature is on. The mod's params were not readable in this Lua
-- state once (dev_tests, 2026-11-18); the game script's record in its saved
-- state is asked then
local function switchedOn()
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	if not okF or type(f) ~= "table" then return false end
	local okP, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okP and type(all) == "table" and all[registry.MOD_ID] or nil
	if type(raw) == "table" then
		local okO, opts = pcall(registry.options, { f }, raw)
		return okO and opts[FEATURE].enabled == true
	end
	local root = statsReadout.root()
	local on = root and type(root.core) == "table" and root.core.on
	return type(on) == "table" and on[FEATURE] == true
end

local function mapEditor()
	local ok, v = pcall(function() return api.engine.config.getModParams()[""]["isMapEditor"] end)
	return ok and v == true
end

-- true: no item at all (construction_react_util.tl 2829)
local function isDisabled()
	return cru == nil or mapEditor() or not switchedOn()
end

-- reason: why none can be placed (nil: one can, display's vehicles). A new
-- display table only when it is another
local status = { asked = false, reason = nil, display = nil, at = nil, queuedAt = nil }

local function ask()
	status.queuedAt = nil
	local now = clock.now() or os.time()
	if status.at and now >= status.at and now - status.at < STATUS_SECONDS then return end
	status.at = now
	local ok, r = pcall(api.gui.fireGuiScriptEvent, UI_ID, STATUS, {})
	if not ok then say("status", STATUS .. " failed: " .. tostring(r)) end
	r = ok and type(r) == "table" and r or {}
	status.asked = true
	local d, old = type(r.display) == "table" and r.display or nil, status.display
	status.reason = r.reason
	if not (d and old and d.lead == old.lead and d.car == old.car and d.turned == old.turned) then status.display = d end
end

local steps = 0
local function askLater()
	steps = steps + 1
	-- a join dropped before it ran: told by the steps gone by, there is no
	-- clock in a step
	if status.queuedAt and steps - status.queuedAt < 600 then return end
	status.queuedAt = steps
	react.enqueueJoin(ask, NAME .. ".status")
end

-- the vehicles to place, nil when none can be
local function due()
	return status.asked and status.reason == nil and status.display or nil
end

------------------------------------------------------------------------
-- the map
------------------------------------------------------------------------

-- the angle, kept from one time the tool is taken up to the next
local kept = 0

-- base's getActionParams asks the bottom bar for its values; ours has none
local NO_BAR = { hasExpired = function() return true end }

local function precise()
	local ok, v = pcall(function() return api.gui.inputAction.modifierOnlyActionIsActive("IA_PRECISION_MODE") end)
	return ok and v == true
end

local function mapAction(params, w)
	local ctx, types = params.gameCtx, api.type.ComponentType
	local angle = react.useState(kept)
	local shown = react.useState(due() or false)
	local layers = react.useState(ctx.preferredLayerConfig:get())
	react.onEvent("preferredLayerConfig", guard.callback(NAME, "map", "-", "layers", function(_name, p) layers:set(p and p.config or nil) end))
	-- placed: nothing more under the cursor, before the menu lets go of us
	react.onStep(guard.callback(NAME, "map", "-", "step", function()
		local now = due() or false
		if now ~= shown:old() then shown:set(now) end
	end))
	local children = {}
	local display = shown:old()
	if display then
		local a = cru.getActionParams(P.building(types), { rotation = angle:old() }, nil, false, nil, nil,
			ctx.notificationCache.accessNotificationCacheFn, NO_BAR, true)
		local turned = guard.callback(NAME, "map", "-", "turn", function(degrees)
			kept = degrees
			angle:set(degrees)
		end)
		children[1] = builtin.ConstructionAction(P.fill(a.constructionActionParams, display, w, function() return kept end, turned, precise))
		if a.hudIconManagerParams then children[#children + 1] = builtin.HudIconManagerConfig(a.hudIconManagerParams) end
		local config = cru.mergeLayerConfig(a.layerConfig, layers:old())
		if config then children[#children + 1] = builtin.LayerConfig{ config = config } end
	end
	return builtin.ActionDescriptor{ tool = "construction-menu-perks", onBack = function() params.abort() end, children = children }
end

-- the item's own recipe: draws nothing, gives the menu the map's action
-- while the item is chosen (as base's RegisterCustomSelectorBasedActionRecipe)
local Action = react.RegisterRecipe(NAME, guard.render(NAME, "build menu", function(params)
	react.setForceFocusable(true)
	react.setRestrictMouseFocus(true)
	react.onEvent("onProposalApply", function() status.at = nil end)
	if not params.isActive then return nil end
	local w = words()
	params.setActionFn(guard.render(NAME, "map", function() return mapAction(params, w) end, function()
		return builtin.ActionDescriptor{ tool = "construction-menu-perks", onBack = function() params.abort() end, children = {} }
	end), NAME .. tostring(params.definition))
	return nil
end))

local function getDefinition(resName)
	if cru == nil then return nil end
	local w = words()
	return P.definition(resName, w, Action, api.type.ComponentType, function()
		askLater()
		if due() then return nil end
		return status.reason or w.tip_none
	end)
end

local exports = { getDefinition = getDefinition, isDisabled = isDisabled }
-- for the tests
exports._self = exports
exports._status = status
exports._reset = function()
	status.asked, status.reason, status.display, status.at, status.queuedAt = false, nil, nil, nil, nil
	kept, said = 0, {}
end

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
