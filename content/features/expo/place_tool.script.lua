-- The build menu's items for the big events' halls, and the map's action
-- while one is chosen. Which event an item is for comes with its resource's
-- params (<kind>_tool.res.lua).
--
-- Made as heritage_train/place_tool.script.lua, which has the reasons:
-- whether a hall can be placed comes from the GUI script (expo.lua,
-- PLACE_STATUS), asked from a join on the main thread at most once a second.
-- Whether the spot is right is the GUI script's to say too, at each
-- proposal (placing.lua).
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local texts = require "hummer_age_of_mobility::/features/expo/words.lua"
local P = require "hummer_age_of_mobility::/features/expo/place_tool.lua"

local UI_ID = "hummer_age_of_mobility"
local FEATURE = "expo"
local STATUS = "expo.place_status"
local NAME = "AoM_ExpoPlaceTool"
local STATUS_SECONDS = 1

local said = {}
local function say(kind, msg)
	if said[kind] then return end
	said[kind] = true
	pcall(type(log) == "table" and log.message or print, "[AgeOfMobility] expo: " .. msg)
end

local okBase, cru = pcall(ug_require, "::/gui/construction/construction_react_util.tl")
if not okBase or type(cru) ~= "table" then
	say("base", "no placing: construction_react_util not loaded: " .. tostring(cru))
	cru = nil
end

local function feature()
	local ok, f = pcall(require, registry.modulePath(FEATURE))
	return ok and type(f) == "table" and f or nil
end

local function words(k)
	local f, lang = feature(), text.language()
	local function get(name)
		local key = texts.key(k.id, name)
		return f and text.get(FEATURE, key, f.strings[key], lang) or ""
	end
	-- vanilla's own word, on the key's prompt
	local okR, rotation = pcall(function() return _("Rotation") end)
	return { place_name = get("place_name"), place_desc = get("place_desc"), rotation = okR and type(rotation) == "string" and rotation or "Rotation" }
end

------------------------------------------------------------------------
-- the item
------------------------------------------------------------------------

local function mapEditor()
	local ok, v = pcall(function() return api.engine.config.getModParams()[""]["isMapEditor"] end)
	return ok and v == true
end

-- true: no item at all. In a released build there is none whatever the
-- settings: this file is read past the registry's list
local function isDisabled()
	local f = feature()
	return cru == nil or mapEditor() or f == nil or registry.withheld(f)
end

-- by kind id: { asked, reason, at, queuedAt }; reason nil: one can be placed
local status = {}
local function statusOf(k)
	if not status[k.id] then status[k.id] = { asked = false } end
	return status[k.id]
end

local function ask(k)
	local st = statusOf(k)
	st.queuedAt = nil
	local now = clock.now() or os.time()
	if st.at and now >= st.at and now - st.at < STATUS_SECONDS then return end
	st.at = now
	local ok, r = pcall(api.gui.fireGuiScriptEvent, UI_ID, STATUS, { kind = k.id })
	if not ok then say("status", STATUS .. " failed: " .. tostring(r)) end
	-- (no answer: the feature does not run)
	st.asked = ok and type(r) == "table"
	st.reason = st.asked and r.reason or nil
end

local steps = 0
local function askLater(k)
	local st = statusOf(k)
	steps = steps + 1
	-- a join dropped before it ran: told by the steps gone by, there is no
	-- clock in a step
	if st.queuedAt and steps - st.queuedAt < 600 then return end
	st.queuedAt = steps
	react.enqueueJoin(function() ask(k) end, NAME .. ".status")
end

local function free(k)
	local st = statusOf(k)
	return st.asked and st.reason == nil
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

local function mapAction(k, params, w)
	local ctx = params.gameCtx
	local angle = react.useState(kept)
	local shown = react.useState(free(k))
	local layers = react.useState(ctx.preferredLayerConfig:get())
	react.onEvent("preferredLayerConfig", guard.callback(NAME, "map", "-", "layers", function(_name, p) layers:set(p and p.config or nil) end))
	-- placed: nothing more under the cursor, before the menu lets go of us
	react.onStep(guard.callback(NAME, "map", "-", "step", function()
		local now = free(k)
		if now ~= shown:old() then shown:set(now) end
	end))
	local children = {}
	if shown:old() then
		local a = cru.getActionParams(P.building(k, api.type.ComponentType), { rotation = angle:old() }, nil, false, nil, nil,
			ctx.notificationCache.accessNotificationCacheFn, NO_BAR, true)
		local turned = guard.callback(NAME, "map", "-", "turn", function(degrees)
			kept = degrees
			angle:set(degrees)
		end)
		children[1] = builtin.ConstructionAction(P.steer(a.constructionActionParams, w, function() return kept end, turned, precise))
		if a.hudIconManagerParams then children[#children + 1] = builtin.HudIconManagerConfig(a.hudIconManagerParams) end
		local config = cru.mergeLayerConfig(a.layerConfig, layers:old())
		if config then children[#children + 1] = builtin.LayerConfig{ config = config } end
	end
	return builtin.ActionDescriptor{ tool = "construction-menu-perks", onBack = function() params.abort() end, children = children }
end

-- An item's own recipe: draws nothing, gives the menu the map's action
-- while the item is chosen
local Action = {}
for _, k in ipairs(kinds.LIST) do
	local name = NAME .. "_" .. k.id
	Action[k.id] = react.RegisterRecipe(name, guard.render(name, "build menu", function(params)
		react.setForceFocusable(true)
		react.setRestrictMouseFocus(true)
		react.onEvent("onProposalApply", function() statusOf(k).at = nil end)
		if not params.isActive then return nil end
		local w = words(k)
		params.setActionFn(guard.render(name, "map", function() return mapAction(k, params, w) end, function()
			return builtin.ActionDescriptor{ tool = "construction-menu-perks", onBack = function() params.abort() end, children = {} }
		end), name .. tostring(params.definition))
		return nil
	end))
end

local function getDefinition(resName, _repository, params)
	if cru == nil then return nil end
	local k = kinds.byId[params.kind]
	local key = texts.key(k.id, "tip_not_accepted")
	local none = text.runtime(FEATURE, key, feature().runtimeStrings[key], text.language())
	return P.definition(k, resName, words(k), Action[k.id], api.type.ComponentType, function()
		askLater(k)
		if free(k) then return nil end
		return statusOf(k).reason or none
	end)
end

local exports = { getDefinition = getDefinition, isDisabled = isDisabled }
-- for the tests
exports._self = exports

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
