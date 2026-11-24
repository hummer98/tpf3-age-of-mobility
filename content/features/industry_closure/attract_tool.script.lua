-- The attraction tool of the build menu's perks (attract_tool.lua: the
-- slots, the definitions, the two clicks, the tooltip's lines; this file:
-- the engine and react around them). The slot resources
-- (slots/attract_NN.res.lua) point here: isDisabled hides a slot without
-- a type (and all of them while the feature is off or in the map
-- editor), getDefinition makes a slot's item.
--
-- On the map: vanilla's selector helper for town tools
-- (construction_react_util.RegisterCustomSelectorBasedActionRecipe, as
-- the marketing campaign and the prospection use): the town under the
-- mouse is lit, its tooltip is ours (one line per reason, D-20261117-45),
-- a click goes to onSelect. The first click picks the town, the second on
-- the same town within attract_tool.CONFIRM_SECONDS sends the request;
-- another town or the time running out forgets the first. Right click or
-- Esc leave the tool, as in vanilla. The helper puts a new tooltip up
-- only on a hover, so the tooltip itself looks at the first click every
-- step (it carries the lines of both).
--
-- No game API in a render: the quote comes from the GUI script
-- (api.gui.fireGuiScriptEvent, industry_closure gui.handleEvent) in the
-- hover and the click, which run in react's callbacks, and the request
-- goes to the game script as a command from enqueueJoin (as the cards
-- do). The game script checks everything again and bills.
-- One exception: an item's "no demand" grey (D-20261119-10) is read by
-- the menu inside its step (attract_tool.definition), so world.demand
-- reads the engine there, a walk over the towns and industries once a
-- calendar month (api.engine only, which react's deferred phase allows),
-- otherwise its cached snapshot.
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"

local UI_ID = "hummer_age_of_mobility"
local FEATURE = "industry_closure"
local EV = { quote = "industry_closure.quote_tool", attract = "industry_closure.attract" }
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
local eru = base("::/gui/main/engine_react_util.tl")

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

-- the first click (attract_tool.lua: arm) and the request sent, for the
-- whole GUI: one tool is active at a time; expiryQueued: a join to look
-- at the first click's time is on its way (expireLater)
local st = { arm = nil, sent = nil, expiryQueued = nil }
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

local function send(town, tag)
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", UI_ID, EV.attract, { town = town, type = tag }))
		end)
		if not ok then say("send", EV.attract .. " not sent: " .. tostring(err)) end
	end, EV.attract)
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

-- The first click's time, looked at from react's join (the main thread,
-- core/clock.lua) while the tooltip stands: with the mouse still no hover
-- comes, and the armed lines must still go when the time runs out. Queued
-- once at a time from the tooltip's step (base's construction menu
-- queues a join from a step too, its onStepTimer). A new first click
-- clears the flag: base runs the joins without pcall, so one that raised
-- before ours may drop it, and the flag would else stay set for good.
local function expireLater()
	if st.arm == nil or st.expiryQueued then return end
	st.expiryQueued = true
	react.enqueueJoin(function()
		st.expiryQueued = nil
		A.expire(st, now())
	end, NAME .. ".expire")
end

-- The tooltip: the lines of a hover, or of the first click while it holds
-- for this town and type (looked at every step: the helper renews the
-- tooltip only on a hover). p = { town, tag, hover, armed }.
-- No clock here: the step state's function runs in the render too
-- (useStateLazy), on react's worker threads; it reads st.arm only, which
-- the hover, the click and the join above change on the main thread.
local Tooltip = react.RegisterRecipe(NAME .. "Tooltip", guard.render(NAME .. "Tooltip", "map", function(p)
	p = type(p) == "table" and p or {}
	local armed = false
	if eru then
		armed = eru.useStepState(function() return A.armedFor(st.arm, p.town, p.tag) end):old() == true
		react.onStep(expireLater)
	end
	local lines = armed and p.armed or p.hover
	local children = {}
	for _, l in ipairs(type(lines) == "table" and lines or {}) do
		children[#children + 1] = builtin.TextView{ meta = { class = A.CLASSES[l.kind] or A.CLASSES.info }, text = tostring(l.text) }
	end
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = children }
end, empty))

local onHover = guard.callback(NAME, "map", "-", "hover", function(params, entity)
	local tag = type(params) == "table" and type(params.customParam) == "table" and params.customParam.tag or nil
	local town = townAt(entity)
	A.hover(st, town, tag, now())
	local q = quote(town, tag, false)
	local t = now()
	-- a request sent long ago whose outcome was never seen (another
	-- result came after it, or the tool was left): not waited for
	if st.sent and not A.sentOpen(st.sent, t) then st.sent = nil end
	-- the request sent from here: built, the tool closes (the wait has
	-- begun); any other outcome leaves it open for another town. Only the
	-- tool that sent it is closed: one left and opened again (another
	-- abort) stays open
	local out = A.outcome(st.sent, q)
	if out then
		local abort = st.sent.abort
		local mine = type(params) == "table" and params.abort == abort
		st.sent = nil
		if out == "close" and mine and type(abort) == "function" then
			react.enqueueJoin(function() pcall(abort) end, NAME .. ".close")
		end
	end
	if q == nil then return nil end
	if st.sent then q = A.withPending(q) end
	return {
		param = { recipe = Tooltip, param = { town = town, tag = tag, hover = A.lines(q, town and "hover" or "none"), armed = A.lines(q, "armed") } },
		mouseCursor = cursor(),
	}
end)

local onSelect = guard.callback(NAME, "map", "-", "select", function(params, entity)
	local tag = type(params) == "table" and type(params.customParam) == "table" and params.customParam.tag or nil
	local town = townAt(entity)
	if town == nil or tag == nil then return end
	-- asked afresh: the money, the wait or the year may have changed
	local q = quote(town, tag, true)
	local t = now()
	if st.sent and A.sentOpen(st.sent, t) and A.outcome(st.sent, q) == nil then q = A.withPending(q) end
	local act = A.click(st, town, tag, t, q)
	if act == "armed" then st.expiryQueued = nil end
	if act == "send" then
		send(town, tag)
		st.sent = { town = town, tag = tag, seq = q.seq, abort = params.abort, at = t }
		-- the next hover asks again (it shows "being processed", tip_pending)
		quotes = {}
	end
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
	local o = options() or {}
	local len = cooldown.length(o.attract_cooldown)
	local cd = len > 0 and cooldown.text(len, world.calendarSpans(), t) or nil
	-- greyed while the map has no demand or use for it (D-20261119-10)
	-- the menu reads it twice an item every frame: the reason is made
	-- again only when the snapshot (a table per month) changes
	local lastSnap, lastWhy, made = nil, nil, false
	local function why()
		local snap = world.demand()
		if made and snap == lastSnap then return lastWhy end
		lastSnap, lastWhy, made = snap, A.demandReason(entry, snap, t), true
		reasonsMade = reasonsMade + 1
		return lastWhy
	end
	return A.definition(resName, i, entry, t, Action, api.type.ComponentType.TOWN, cd, why)
end

local exports = { getDefinition = getDefinition, isDisabled = isDisabled }
-- for the tests: the state of the two clicks and the map's callbacks
exports._st = st
exports._onHover = onHover
exports._onSelect = onSelect
exports._Tooltip = Tooltip
exports._self = exports
exports._reasonsMade = function() return reasonsMade end
exports._reset = function()
	st.arm, st.sent, st.expiryQueued = nil, nil, nil
	quotes = {}
	slotsCache = nil
end

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return exports
end
