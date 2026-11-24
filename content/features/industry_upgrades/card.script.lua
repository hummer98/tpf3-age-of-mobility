-- The upgrades' cards' recipe (card.res.lua): pollution control, the
-- boost and storage (view.lua cards, D-20261118-15), each a base ContentCard under an
-- AoM heading. No game API in a render or
-- step (CONTRIBUTING: recipes may render on a worker or in react's deferred
-- step, where the API is restricted): the model comes from one
-- api.gui.fireGuiScriptEvent(EV_READ) call, made on mount and on the GUI
-- script's TICK (a react event, every 2 s), and the GUI script builds it on
-- the main thread (industry_upgrades.lua gui.handleEvent). A button sends
-- the request to the game script as a command, after the click
-- (react.enqueueJoin), and reads again.
local react = ug_require "::/gui/main/react.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
-- deferred (core/plugin_guard.lua builder): the card's nodes are made only
-- after its render succeeded, so a failed one leaves none outside the tree
local builtin = guard.builder(ug_require "::/gui/main/builtin.lua")
local contentCard = guard.deferFields(ug_require "::/gui/main/content_card.tl", { "ContentCard" })
local industryEow = ug_require "::/gui/entity_window/industry/industry_eow.script.tl"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local stockTest = require "hummer_age_of_mobility::/features/industry_upgrades/stock_test.lua"
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
-- the industry window test (dev_tests on): scrolls the window to these cards
local industryShow = require "hummer_age_of_mobility::/features/industry_upgrades/show_test.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

-- base's parts of the booster and stock cards (view.lua partsOf): read
-- once, each on its own, so a base without one only loses that part's look
local function part(path, name)
	local ok, m = pcall(ug_require, path)
	if ok and type(m) == "table" and m[name] ~= nil then return guard.defer(m[name]) end
	local f = log and log.message or print
	f("[AgeOfMobility] industry_upgrades: base part " .. name .. " not found, plain widgets instead")
	return nil
end
local PARTS = {
	ProgressDisplay = part("::/gui/entity_window/entity_window_util.tl", "ProgressDisplay"),
	IconLabelIndicator = part("::/gui/main/gui_react_util.tl", "IconLabelIndicator"),
	IconAndLabelWidget = part("::/gui/entity_window/industry_react_util.tl", "IconAndLabelWidget"),
}

local CARD_KEY = "hummer_aom_upgrades"

-- a few lines per kind, then quiet: the reads come every 2 s
local said = {}
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	f("[AgeOfMobility] industry_upgrades: " .. msg)
end

local function read(entity)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_READ, { industry = entity })
	if ok and type(res) == "table" and type(res.cards) == "table" then return res end
	say("read", "card read failed: " .. tostring(ok and type(res) or res))
	return nil
end

-- the same model, field by field (any change redraws; a tooltip alone too)
local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not same(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

local function apply(btn, refresh)
	local p = { construction = btn.construction, kind = btn.kind or "pollution", step = btn.step }
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", view.UI_ID, view.EV_APPLY, p))
		end)
		if not ok then say("apply", "request not sent: " .. tostring(err)) end
		refresh()
	end, "industry_upgrades.apply")
end

-- The stock limit test (stock_test.lua), fired by hand as a react event:
-- the window of the industry it names hands it to the game script as a
-- command (only that window: one command however many windows are open),
-- plain values only. Returns whether it was sent.
local function forwardStockTest(entity, p)
	if type(p) ~= "table" or p.industry == nil or tonumber(p.industry) ~= tonumber(entity) then return false end
	local q = { industry = tonumber(p.industry), stocks = tonumber(p.stocks), reset = p.reset == true or nil, one = p.one == true or nil }
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", view.UI_ID, stockTest.EV, q))
		end)
		if not ok then local f = log and log.message or print
			f("[AgeOfMobility] stock_test: not sent to the game script: " .. tostring(err)) end
	end, "industry_upgrades.stock_test")
	return true
end

local function empty()
	return builtin.BoxLayout{ orientation = builtin.type.Orientation.Vertical, children = {} }
end

local NAME = "AoM_IndustryUpgradesCard"

-- guarded (core/plugin_guard.lua): an error leaves this card out, not the
-- whole industry window, and goes to the log once. The params come through
-- guard.unwrap like the other AoM plugins' (a ref info first is skipped).
local UpgradesCard = react.RegisterPluginRecipe(industryEow.IndustryEowExtensionPoint, NAME, guard.render(NAME, "industry", function(params)
	params = params or {}
	local entity = params.entityId
	local data = react.useState(nil)
	local refresh = guard.callback(NAME, "industry", entity, "read", function()
		local m = read(entity)
		if m and not same(m, data:old()) then data:set(m) end
	end)
	react.onMount(refresh)
	react.onEvent(view.EV_TICK, refresh)
	react.onEvent(stockTest.EV, guard.callback(NAME, "industry", entity, "stock_test", function(_, p) forwardStockTest(entity, p) end))
	local m = data:old()
	-- the cards whose "how it works" is open (view.lua cards)
	local how = react.useState({})
	-- the industry window test (show_test.lua): its job, and the node refs
	-- put on the first heading and the last card while it runs (boost_end:
	-- the boost's card only, show_test.lua lastIndex) (a react
	-- without node refs or steps, as the tests' mocks: no scroll, and the
	-- job ends with a line)
	-- The job's progress is changed in place (steps, attached, done), so it
	-- lives in a ref, as base keeps what it changes in place
	-- (useRef(...):get(), town.tl, vehicle.tl): a state's value may come
	-- back as a copy. The state only redraws when a job starts or ends.
	local job = react.useState(nil)
	local jobRef = react.useRef and react.useRef(nil) or nil
	local function current()
		if jobRef then return jobRef:get() end
		return job:old()
	end
	local function setJob(j)
		if jobRef then jobRef:set(j) end
		job:set(j)
	end
	local refs = react.useNodeRef and { head = react.useNodeRef(), last = react.useNodeRef() } or nil
	react.onEvent(industryShow.EV_SCROLL, guard.callback(NAME, "industry", entity, "show_test", function(_, p)
		if not industryShow.forCard(p, entity, current()) then return end
		if not devTests.guiOn() then
			devTests.refuse(industryShow.EV_SCROLL)
			return
		end
		setJob({ seq = p.seq, steps = 0, card = p.card })
	end))
	-- the job over: a new tree without the refs (the seq kept, so the same
	-- ask is not taken again)
	local function ended(j) setJob({ seq = j.seq, done = true }) end
	-- every frame, only while a job runs (base registers its steps on a
	-- condition too: entity_window_hud.tl); the render after a job starts
	-- or ends (setJob) adds or drops it. A plain pcall, not
	-- guard.callback, which times each call. The other hooks above are
	-- declared on every render, in the same order
	local running = current()
	if react.onStep and type(running) == "table" and not running.done then
		react.onStep(function()
			local ok, err = pcall(industryShow.cardStep, react, current(), entity, data:old(), refs, ended)
			if not ok then guard.report(NAME, "industry", entity, "show_test step", err) end
		end)
	end
	-- nothing read (the feature off, or not answered yet): no card
	if not m then return empty() end
	local j = current()
	local attach = industryShow.attach(j, m, refs) and react.ref ~= nil
	if attach then j.attached = true end
	-- the card the "last" ref goes on; boost_end: the boost's, no heading ref
	local lastAt = attach and industryShow.lastIndex(j, m) or nil
	local headRef = attach and j.card ~= "boost_end"
	local onApply = guard.callback(NAME, "industry", entity, "click", function(btn) apply(btn, refresh) end)
	local cards = view.cards(builtin, m, {
		onApply = onApply,
		howOpen = how:old(),
		onHow = guard.callback(NAME, "industry", entity, "how", function(id)
			local open = {}
			for k, v in pairs(how:old() or {}) do open[k] = v end
			open[id] = not open[id] or nil
			how:set(open)
		end),
	}, PARTS)
	local children = {}
	for i, c in ipairs(cards) do
		-- base's ContentCard opens its callouts through gameCtx
		-- (content_card.tl InfoCalloutWrapper): without one, the parts
		-- alone. The title with the AoM tag (logo.lua cardHeading) above the
		-- card: ContentCard's own title is a string only
		local card
		local lastRef = attach and i == lastAt and react.ref(refs.last) or nil
		if params.gameCtx ~= nil then
			local cardParams = {
				meta = { localKey = CARD_KEY .. "_" .. tostring(c.id) },
				initialCalloutTextPermanent = "",
				extraChildrenPermanent = c.children,
				-- base's card separator between fitted, buy and the kinds
				-- (vanilla_ui_guideline.md 10)
				separatorBetweenExtraChildren = true,
				initialCalloutTextCollapsible = "",
				gameCtx = params.gameCtx,
				showOnRightSide = params.showCalloutOnRightSide,
			}
			-- base's recipes take the ref info first, as base's station
			-- window puts one on a ContentCard (station_group.tl)
			if lastRef then card = contentCard.ContentCard(lastRef, cardParams) else card = contentCard.ContentCard(cardParams) end
		else
			local boxParams = { orientation = builtin.type.Orientation.Vertical, children = c.children }
			if lastRef then card = builtin.BoxLayout(lastRef, boxParams) else card = builtin.BoxLayout(boxParams) end
		end
		children[#children + 1] = logo.withHeading(builtin, c.title, card, headRef and i == 1 and react.ref(refs.head) or nil)
	end
	return builtin.BoxLayout{
		meta = { class = "box-plugin-vertical-space" },
		orientation = builtin.type.Orientation.Vertical,
		children = children,
	}
end, empty))

-- for tests
local testing = { read = read, same = same, apply = apply, forwardStockTest = forwardStockTest, reset = function() said = {} end }

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return { UpgradesCard = UpgradesCard, _testing = testing }
end
