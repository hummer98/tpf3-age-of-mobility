-- The attraction tool of the build menu's perks (attract_tool.lua: the
-- slots, the definitions, the dialog's contents, the tooltip's lines;
-- dialog.lua: the confirmation's window; this file:
-- the engine and react around them). The slot resources
-- (slots/attract_NN.res.lua) point here: isDisabled hides a slot without
-- a type (and all of them while the feature is off or in the map
-- editor), getDefinition makes a slot's item.
--
-- On the map: vanilla's selector helper for town tools
-- (construction_react_util.RegisterCustomSelectorBasedActionRecipe, as
-- the marketing campaign and the prospection use): the town under the
-- mouse is lit, its tooltip is ours (the town's name, and one line per
-- reason when it cannot be attracted to, D-20261117-45), a click goes to
-- onSelect, which opens the confirmation (dialog.lua); its attracting
-- button sends the request and leaves the tool, Cancel leaves the tool
-- on. Right click or Esc leave the tool, as in vanilla.
--
-- No game API in a render: the quote comes from the GUI script
-- (api.gui.fireGuiScriptEvent, industry_closure gui.handleEvent) in the
-- hover and the click, which run in react's callbacks, and the request
-- goes to the game script as a command from enqueueJoin (as the cards
-- do). The game script checks everything again and bills.
-- One exception: an item's grey (no demand, D-20261119-10; one under way
-- or the next attraction's condition, D-20261128-07; not unlocked yet,
-- D-20261129-22, from the same status answer) is read by the menu
-- inside its step (attract_tool.definition), so world.demand reads the
-- engine there, a walk over the towns and industries once a calendar
-- month (api.engine only, which react's deferred phase allows), otherwise
-- its cached snapshot; the map-wide reasons are asked of the GUI script
-- from a join (main thread), at most once every A.STATUS_SECONDS, and the
-- step reads the answer kept.
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local dialog = require "hummer_age_of_mobility::/features/industry_closure/dialog.lua"

local UI_ID = "hummer_age_of_mobility"
local FEATURE = "industry_closure"
local EV = { quote = "industry_closure.quote_tool", status = "industry_closure.attract_status" }
local NAME = "AoM_AttractTool"

local said = {}
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	pcall(f, "[AgeOfMobility] industry_closure: " .. msg)
end

-- a base module, nil when it cannot be loaded (the tool then does without)
local function base(path)
	local ok, m = pcall(ug_require, path)
	if ok and type(m) == "table" then return m end
	say("load", path .. " not loaded: " .. tostring(m))
	return nil
end

local cru = base("::/gui/construction/construction_react_util.tl")
local gru = base("::/gui/main/gui_react_util.tl")

-- the real seconds of the GUI's clock (core/clock.lua), whole seconds
-- of os.time where it cannot be read
local function now()
	return clock.now() or os.time()
end

------------------------------------------------------------------------
-- the menu: slots and definitions
------------------------------------------------------------------------

-- the feature's settings as the core reads them (a tool runs outside the
-- feature's hooks); nil when the feature file cannot be read
local function options()
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	if not okF or type(f) ~= "table" then return nil end
	local okP, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okP and type(all) == "table" and all[registry.MOD_ID] or {}
	local okO, opts = pcall(registry.options, { f }, raw)
	return okO and opts[FEATURE] or nil
end

local function mapEditor()
	local ok, v = pcall(function() return api.engine.config.getModParams()[""]["isMapEditor"] end)
	return ok and v == true
end

-- the slots, once per Lua state: the climate and the resources do not
-- change in a game, and the menu reads its tools once
local slotsCache = nil
local function slots()
	if slotsCache then return slotsCache end
	local list, over = A.slots(world.types(), world.typeInfos())
	if over > 0 then say("slots", over .. " industry type(s) beyond the " .. A.SLOTS .. " slots of the attraction tab, left out") end
	-- an empty list may be a repository not readable yet: asked again
	if #list > 0 then slotsCache = list end
	return list
end

local function labels(lang)
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	local strings = okF and type(f) == "table" and f.strings or {}
	local t = {}
	for k, v in pairs(strings) do t[k] = text.get(FEATURE, k, v, lang) end
	return t
end

local function slotOf(params)
	return type(params) == "table" and tonumber(params.slot) or nil
end

-- isDisabledFn: true hides the slot (construction_react_util then never
-- asks for its definition)
local function isDisabled(_resName, _repository, params)
	local o = options()
	if not o or not o.enabled or mapEditor() then return true end
	local i = slotOf(params)
	return i == nil or slots()[i] == nil
end

------------------------------------------------------------------------
-- the map
------------------------------------------------------------------------

-- quotes kept for A.QUOTE_SECONDS while the mouse moves, by town and type
local quotes = {}

local function quote(town, tag, fresh)
	local key = tostring(town) .. "|" .. tostring(tag)
	local t = now()
	local hit = quotes[key]
	if not fresh and hit and t >= hit.at and t - hit.at < A.QUOTE_SECONDS then return hit.q end
	local ok, q = pcall(api.gui.fireGuiScriptEvent, UI_ID, EV.quote, { town = town, type = tag })
	if not ok then
		say("quote", EV.quote .. " failed: " .. tostring(q))
		q = nil
	end
	if type(q) ~= "table" then q = nil end
	quotes[key] = { at = t, q = q }
	return q
end

-- The map-wide reasons (one under way, the next attraction's condition)
-- for the build menu's grey: kept in status.reasons (a new table only
-- when they change, so the items make their text again only then), asked
-- from a join at most once every A.STATUS_SECONDS (queued from the menu's
-- step, one at a time; a join dropped before it ran is queued again by a
-- step A.STATUS_SECONDS later).
-- status.locked: the types not unlocked yet, each with the name of the
-- cargo that opens it or true (D-20261129-22/23, the GUI script's
-- attract.lockedTypes), kept the same way (a new table only when
-- the set changes); kept as it was when the answer fails.
local status = { reasons = nil, locked = nil, at = nil, queued = nil, queuedAt = nil }

local function sameList(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	if #a ~= #b then return false end
	for i = 1, #a do if a[i] ~= b[i] then return false end end
	return true
end

-- the same keys with the same values (a type's cargo name)
local function sameSet(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k, v in pairs(b) do if a[k] ~= v then return false end end
	return true
end

local function askStatus()
	status.queued = nil
	local t = now()
	if status.at and t >= status.at and t - status.at < A.STATUS_SECONDS then return end
	status.at = t
	local ok, r = pcall(api.gui.fireGuiScriptEvent, UI_ID, EV.status, {})
	local list = ok and type(r) == "table" and type(r.reasons) == "table" and r.reasons or nil
	if not ok then say("status", EV.status .. " failed: " .. tostring(r)) end
	if not sameList(list, status.reasons) then status.reasons = list end
	if ok then
		local locked = type(r) == "table" and type(r.locked) == "table" and r.locked or nil
		if not sameSet(locked, status.locked) then status.locked = locked end
	end
end

local steps = 0
local function statusLater()
	steps = steps + 1
	-- (no clock in a step: a lost join is told by the steps gone by)
	if status.queued and steps - status.queuedAt < 600 then return end
	status.queued, status.queuedAt = true, steps
	react.enqueueJoin(askStatus, NAME .. ".status")
end

local function townAt(entity)
	local e = tonumber(entity)
	if not e or e < 0 then return nil end
	local ok, there = pcall(api.engine.entityExists, e)
	if not ok or not there then return nil end
	return world.isTown(e) and e or nil
end

local function cursor()
	if not gru then return 0 end
	local ok, c = pcall(gru.getMouseCursorInteger, "Prospection")
	return ok and c or 0
end

local function empty()
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = {} }
end

-- The tooltip: the lines of the hover. p = { town, tag, hover }.
local Tooltip = react.RegisterRecipe(NAME .. "Tooltip", guard.render(NAME .. "Tooltip", "map", function(p)
	p = type(p) == "table" and p or {}
	local children = {}
	for _, l in ipairs(type(p.hover) == "table" and p.hover or {}) do
		children[#children + 1] = builtin.TextView{ meta = { class = A.CLASSES[l.kind] or A.CLASSES.info }, text = tostring(l.text) }
	end
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = children }
end, empty))

local onHover = guard.callback(NAME, "map", "-", "hover", function(params, entity)
	local tag = type(params) == "table" and type(params.customParam) == "table" and params.customParam.tag or nil
	local town = townAt(entity)
	local q = quote(town, tag, false)
	if q == nil then return nil end
	return {
		param = { recipe = Tooltip, param = { town = town, tag = tag, hover = A.lines(q, town and "hover" or "none") } },
		mouseCursor = cursor(),
	}
end)

-- a click on a town: the confirmation, asked afresh (the money, the
-- condition or the year may have changed); its attracting button leaves
-- the tool (params.abort, from a join as base's tools leave)
local onSelect = guard.callback(NAME, "map", "-", "select", function(params, entity)
	local tag = type(params) == "table" and type(params.customParam) == "table" and params.customParam.tag or nil
	local town = townAt(entity)
	if town == nil or tag == nil then return end
	local q = quote(town, tag, true)
	if q == nil then return end
	local abort = params.abort
	dialog.open(react, q, function()
		quotes = {}
		status.at = nil
		if type(abort) == "function" then react.enqueueJoin(function() pcall(abort) end, NAME .. ".close") end
	end)
end)

local Action = nil
if cru and cru.RegisterCustomSelectorBasedActionRecipe then
	local ok, r = pcall(cru.RegisterCustomSelectorBasedActionRecipe, NAME, {
		isAvailable = function() return true end,
		onHover = onHover,
		onSelect = onSelect,
		filter = function(entity) return townAt(entity) ~= nil end,
	})
	if ok then Action = r else say("recipe", "the map action not registered: " .. tostring(r)) end
end

------------------------------------------------------------------------
-- the definitions
------------------------------------------------------------------------

-- reasons made by the items (the tests count them)
local reasonsMade = 0

local function getDefinition(resName, _repository, params)
	local i = slotOf(params)
	local entry = i and slots()[i] or nil
	if entry == nil or Action == nil then return nil end
	local t = labels(text.language())
	-- greyed while the map has no demand or use for it (D-20261119-10)
	-- the menu reads it twice an item every frame: the reason is made
	-- again only when the snapshot (a table per month) changes
	-- (and the map-wide reasons, kept in status: the same table until
	-- they change)
	-- not unlocked yet (D-20261129-22): that reason alone, in place of the
	-- demand's (D-20261129-23)
	local lastSnap, lastStatus, lastLocked, lastWhy, made = nil, nil, nil, nil, false
	local function why()
		statusLater()
		local snap, map, locked = world.demand(), status.reasons, status.locked
		if made and snap == lastSnap and map == lastStatus and locked == lastLocked then return lastWhy end
		lastSnap, lastStatus, lastLocked, made = snap, map, locked, true
		lastWhy = A.menuReason(A.ownReason(entry, locked, snap, t), map)
		reasonsMade = reasonsMade + 1
		return lastWhy
	end
	return A.definition(resName, i, entry, t, Action, api.type.ComponentType.TOWN, why)
end

local exports = { getDefinition = getDefinition, isDisabled = isDisabled }
-- for the tests: the map's callbacks and the status kept
exports._status = status
exports._onHover = onHover
exports._onSelect = onSelect
exports._Tooltip = Tooltip
exports._self = exports
exports._reasonsMade = function() return reasonsMade end
exports._reset = function()
	quotes = {}
	status.reasons, status.locked, status.at, status.queued, status.queuedAt = nil, nil, nil, nil, nil
	dialog._reset()
	slotsCache = nil
end

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
