-- The AoM button (in the game's mod button area at the top left, next to
-- the layer buttons: gui/main/game.tl "layer-buttons-ridge" holds
-- ExpandableLayerButton and main_mod_button_area.MainModButtonArea, whose
-- MainModButtonAreaExtension takes plugins; button.res.lua), the AoM
-- window it opens, and the era popup: one decade's introduction in a
-- window of its own (its look: era_popup.css.lua), opened by a new decade
-- or a decade button of the era tab. It is not the AoM window because the
-- player, closing the welcome page, saw the same window open again for the
-- decade and could not tell what had happened (2026-11-16).
--
-- No game API in any render or step here: recipes may render on a worker
-- of the Main Pool or in react's deferred step, where the API is restricted
-- (seen in the game 2026-11-15; Dashboard Export: fireGuiScriptEvent from a step
-- timer answers "API is currently restricted"). Everything the window
-- shows comes from one api.gui.fireGuiScriptEvent(READ) call, made from
-- react events and clicks only (allowed contexts, as in Dashboard Export);
-- the GUI script (aom_window.lua gui.handleEvent) builds it on the main
-- thread. The GUI script fires TICK every 2 s while the feature is on
-- (the window re-reads; the button shows itself on the first one) and SHOW
-- when a new decade is to be introduced (the popup opens), or
-- { welcome = true } when the welcome page is (the AoM window opens on it;
-- once per save, before any decade), or { event = <key> } when a one-off
-- event or an extra edition is (aom_window/events.lua, extras.lua: the
-- popup opens on it, after any decade),
-- or { hint = <key> } when a rule hint is (aom_window/hints.lua: a small
-- window of its own, AoMRuleHint, last of all).
local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local main_mod_button_area = ug_require "::/gui/main/main_mod_button_area.tl"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
-- plain data (no api, no react): the known one-off events
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
local extras = require "hummer_age_of_mobility::/features/aom_window/extras.lua"
local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
local ui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
local valuesUi = require "hummer_age_of_mobility::/features/aom_window/values_ui.lua"
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
-- the industry window test event (a test of the upgrades' cards, taken
-- here because this button is always mounted)
local industryShow = require "hummer_age_of_mobility::/features/industry_upgrades/show_test.lua"
-- the vehicle shop test event (vehicle_emissions' rows in vanilla's shop),
-- taken here for the same reason
local storeTest = require "hummer_age_of_mobility::/features/vehicle_emissions/store_test.lua"
local attractDialog = require "hummer_age_of_mobility::/features/industry_closure/dialog.lua"
local offerWindow = require "hummer_age_of_mobility::/features/expo/offer_window.lua"
local papers = require "hummer_age_of_mobility::/features/expo/papers.lua"
local petitionWindow = require "hummer_age_of_mobility::/features/heritage_train/petition_window.lua"
local bannerProbe = require "hummer_age_of_mobility::/features/industry_closure/banner_probe.lua"

-- GUI Lua state, one per game: what the window shows and what is selected
local windowOpen = false
local openState = nil      -- the button's pressed state while the window is open
local sel = { tab = nil, page = 1, open = {} }
-- the window was opened by the test event (testView), not by the player or
-- the welcome: closing it marks nothing seen
local testOpened = false
local lastSnap = nil
-- the era popup: open, the decade it shows, its last read, and the open
-- popup's re-read (set by its render)
local popupOpen = false
local popupDecade = nil
local popupSnap = nil
local popupRefresh = nil
-- the popup's folded sections opened by the player ({ vehicles = true }),
-- this decade only: shown, not saved
local popupSel = { open = {} }
-- the popup was opened by the test event (popupTestView), not by a decade
-- turning, a decade button or the GUI script: its close marks nothing seen
local popupTest = false
-- the popup recipe's redraw (a test view changes no snapshot)
local popupRedraw = nil
-- the decade due that this popup has shown (a read with pending), marked
-- seen when it closes even if the player turned it to another decade
local popupPending = nil
-- the one-off event the popup shows instead of a decade (events.lua; nil:
-- a decade), and the event due it has shown (a read with pending), marked
-- seen when it closes even if the player turned it to a decade
local popupEvent = nil
local popupEventPending = nil
-- the event window was opened by the test event: its reads ask for no
-- pending mark, so it is never marked seen (not even when a decade's real
-- SHOW over it ends the test view), until the event's real SHOW
local popupEventTest = false
-- what the test event asked of an extra edition's window ({ sample, picture,
-- model, vehicle, line }: extras.lua popup's test; { values }:
-- expo/papers.lua popup's)
local popupEventView = nil
-- the event window was opened by its button in the era tab: its reads ask
-- for no pending mark either, and the event's own SHOW waits until it is
-- closed (so the marks and the queue stay as they were)
local popupAgain = false
-- the window's key while a paper of words is in it (openPopup), a new one for
-- each; nil: the one window of the decades, events and trains' editions
local popupKey = nil
local popupKeys = 0

local function knownEvent(key) return events.valid(key) or extras.valid(key) or papers.valid(key) end
-- the decade of the last SHOW followed ("welcome" for the welcome): SHOW
-- comes every second until the GUI script has the "shown" answer, and must
-- not pull the player back each time
local followed = nil
-- the window was opened on (or pulled to) the welcome page and is not
-- closed yet; welcomeUnsent: it went without onClose, and the GUI script
-- still has to learn it is closed (told from the next TICK, an event)
local welcomeOpen = false
local welcomeUnsent = false
-- api.gui.closeAllWindows (base's uiCloseAll key, Ctrl+1 by default;
-- or an external development tool) broadcasts "closeAllWindows" to the
-- react side. A welcome or decade swept away with every other window was
-- not read: it is not marked seen, so it comes again after a load (the
-- 1900s were seen in a test save nobody had read them in, 2026-11-16).
-- Only a close through the window (onClose: the title bar's x or the
-- window removed) is taken as swept; the window's own close button is
-- always the player's (other mods fire the event too: a vehicle window mod
-- on each reopening, an undo mod on each undo). Cleared on the next TICK
-- (2 s), so a later close counts again; checked when the close's command
-- would go (enqueueJoin), as the event may come after the windows' onClose
-- in the same frame.
local swept = false
local said = {}
-- the rule hint's window (hints.lua): open, the hint it shows, its last
-- read, its re-read (set by its render); hintTest: opened by the test
-- event, its close marks nothing
local hintOpen = false
local hintKey = nil
local hintSnap = nil
local hintRefresh = nil
local hintTest = false
-- the welcome page's check as the player clicked it ({ hints = true /
-- false }), until the snapshot brings the save's value back the same
-- (ui.lua kind "check": the box shows this meanwhile)
local checks = {}
-- The statistics tab (D-20261215-11): whether the GUI script was last told
-- it is on screen (EV_STATS; nil: never told), and the window's redraw
-- (set by its render) for a filter chosen by the test event. The filter
-- itself is sel.statsFilter, kept while the window is open (not saved).
local statsTold = nil
local statsFilterTold = nil
local windowRedraw = nil

-- a few lines per kind, then quiet: SHOW and the reads come every second
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: " .. msg)
end

-- A test event (the remote tool cannot scroll or click): SHOW with
-- { tab = <key> } opens the window on that tab, page = n turns a paged
-- tab, from = n starts the tab's page at its n-th block (to see the lower
-- part without scrolling; blocks under a closed fold count too, though
-- they draw nothing), from = <fold key> at that fold's button, or at a
-- keyed heading (the growth tab's "pyramid" and "towns"; ui.lua
-- tabContent), open = <fold key> opens a folded table, record =
-- { line, from, to } puts these names on the statistics tab's top speed
-- (extras.lua records' test; the save's record stays). Only
-- what this window shows changes; nothing is sent to the game, and the
-- GUI script never fires such a SHOW. The view of the test (from, record) goes
-- with the next tab click or close. Returns whether p was one.
-- whether SHOW's p asks for a test view (testView or popupTestView), not
-- the welcome or a decade shown for real
local function isTestShow(p)
	if type(p) ~= "table" or p.welcome then return false end
	return type(p.tab) == "string" or (tonumber(p.decade) ~= nil and (p.from ~= nil or p.open ~= nil))
end

local function testView(p)
	if type(p) ~= "table" or type(p.tab) ~= "string" then return false end
	sel.tab = p.tab
	sel.page = math.max(1, math.floor(tonumber(p.page) or 1))
	local from = tonumber(p.from)
	sel.from = from and from >= 1 and math.floor(from) or nil
	if type(p.from) == "string" and not from and p.from ~= "" then sel.from = p.from end
	sel.record = nil
	if type(p.record) == "table" then
		local function name(k) return type(p.record[k]) == "string" and p.record[k] ~= "" and p.record[k] or nil end
		sel.record = { line = name("line"), from = name("from"), to = name("to") }
	end
	-- open: a fold's key, or a list of them (e.g. "expected", "bg_economy",
	-- "pollution_g3": view.groupKey)
	local asked = type(p.open) == "string" and { p.open } or (type(p.open) == "table" and p.open or {})
	local opens = {}
	sel.open = type(sel.open) == "table" and sel.open or {}
	for _, k in ipairs(asked) do
		if type(k) == "string" then
			sel.open[k] = true
			opens[#opens + 1] = k
		end
	end
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: test view: tab " .. p.tab .. ", page " .. sel.page .. ", from " .. (type(sel.from) == "string" and ("fold " .. sel.from) or ("block " .. tostring(sel.from or 1))) ..
		(#opens > 0 and (", open " .. table.concat(opens, " ")) or "") .. (sel.record and ", record's names given" or ""))
	return true
end

-- the era popup's sections by the names the test event takes
local POPUP_OPEN = { new = "vehicles", vehicles = "vehicles", retired = "ended", ended = "ended" }

-- The era popup's test view (the remote tool cannot scroll, click or
-- hover): SHOW with { decade = d, from = n, open = { "new", "retired" } }
-- (from or open marks it a test) opens the popup on d from its n-th part,
-- those vehicle lists open, and logs the decade's button text and its
-- tooltip (seen only under the mouse). Nothing goes to the game script or
-- the GUI script: no "shown", no "seen" when it closes (a popup it did not
-- open itself keeps its own marks). Returns whether p was one.
local openPopup, popupTestView, readPopup, openAgain
-- a decade shown for real (the GUI script's SHOW, a decade button) over a
-- popup the test opened: it counts as shown again (marked seen on close),
-- from its first part (the review: else it never got marked and came back
-- after every load)
local function endPopupTest()
	if popupTest or popupSel.from then
		popupTest = false
		popupSel.from = nil
		if popupRedraw then popupRedraw() end
	end
end
popupTestView = function(p)
	if type(p) ~= "table" or not tonumber(p.decade) or (p.from == nil and p.open == nil) then return false end
	local d = tonumber(p.decade)
	local fresh = not popupOpen
	if not openPopup(d) then return true end
	if fresh then popupTest = true end
	local from = tonumber(p.from)
	popupSel.from = from and from >= 1 and math.floor(from) or nil
	local asked = type(p.open) == "string" and { p.open } or (type(p.open) == "table" and p.open or {})
	local opened = {}
	for _, k in ipairs(asked) do
		local key = type(k) == "string" and POPUP_OPEN[k] or nil
		if key then
			popupSel.open[key] = true
			opened[#opened + 1] = key
		end
	end
	-- a popup already open draws again with the view; a new one reads it
	-- when it is first drawn (the last one's redraw is gone with it)
	if not fresh and popupRedraw then popupRedraw() end
	-- read now: a new popup reads only when it is first drawn, after this
	-- line (the review: the log said "?" and "none" then)
	local snap = readPopup(d) or popupSnap
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: test view: era popup " .. tostring(d) .. ", from part " .. tostring(popupSel.from or 1) ..
		(#opened > 0 and (", open " .. table.concat(opened, " ")) or "") ..
		"; button \"" .. tostring(snap and snap.button or "?") .. "\", tooltip \"" .. tostring(snap and snap.buttonTip or "none") .. "\"")
	return true
end

-- One line per fold click (a player's click, so a few at most): whether a
-- fold button scrolled out of sight still takes clicks (its tooltip came
-- up over the bottom bar, 2026-11-17) shows in the log as a fold that
-- opened or closed with no click on it. A test line: only with the
-- development test tools on.
local function foldClicked(where, key, opened)
	if not devTests.guiOn() then return end
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: fold " .. tostring(key) .. " " .. (opened and "opened" or "closed") .. " by a click (" .. where .. ")")
end

local function windowApi()
	local ok, w = pcall(function() return ug_require("::/gui/main/game_react_globals.tl").getDefaultWindowApi() end)
	return ok and w or nil
end

-- Tells the GUI script whether the statistics tab is on screen (the
-- window open on it), so its reader reads only then (stats_live.lua), and
-- the filter chosen; only when that changed, or force (a new filter).
-- From clicks and react events (allowed contexts, as read()). A failed
-- call is not taken as told: the next TICK tries again.
local function syncStats(force)
	local want = windowOpen and sel.tab == view.STATS_TAB
	-- (a filter that could not be sent goes again too)
	if want == statsTold and sel.statsFilter == statsFilterTold and not force then return end
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_STATS, { open = want, filter = sel.statsFilter })
	if ok then
		statsTold, statsFilterTold = want, sel.statsFilter
	else
		say("stats", "statistics tab state not sent: " .. tostring(res))
	end
end

-- The line window of line over the others (base's line manager does the
-- same: selectEntity, stack = true keeps the open windows, this one too).
-- A click's handler only. Returns whether the event went.
local function openLine(line)
	if line == nil or react.fireEvent == nil then return false end
	local ok, err = pcall(react.fireEvent, nil, "selectEntity", { entity = line, stack = true })
	if not ok then say("line", "line window not opened: " .. tostring(err)) end
	return ok
end

-- The windows with something for the player to choose: the heritage train's
-- petition and the big events' offers, each a window of its own. One waits
-- while another of these is open, or another of AoM's, and the decades,
-- events and hints wait while one is
local choices = {}
local function choosing()
	for _, c in ipairs(choices) do if c.isOpen() then return true end end
	return false
end
local function choiceDeps()
	return {
		react = react, builtin = builtin, windowApi = windowApi, same = view.same, say = say, devTests = devTests,
		busy = function() return windowOpen or popupOpen or hintOpen or welcomeOpen or choosing() end,
	}
end
local petition = petitionWindow.new(choiceDeps())
choices[1] = petition
-- the offers by their kind
local offers = {}
for _, o in ipairs(offerWindow.all(choiceDeps)) do offers[o.kind], choices[#choices + 1] = o.window, o.window end

-- the snapshot for the current selection; nil keeps what is shown
local function read()
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_READ, { record = sel.record })
	if ok and type(res) == "table" and type(res.tabs) == "table" then
		lastSnap = res
		return res
	end
	-- the window keeps the last snapshot
	say("read", "read failed: " .. tostring(ok and type(res) or res))
	return nil
end

-- the statistics tab's filter chosen (its ComboBox, or the test event)
local function chooseStatsFilter(key)
	sel.statsFilter = key
	syncStats(true)
	-- read at once: the GUI script gives what is drawn now to the readout
	-- (stats_live.setShown), not two seconds later (a click or a react
	-- event: an allowed context)
	if windowOpen then read() end
	if windowRedraw then windowRedraw() end
end

-- the welcome page (AoM window) and the decade the popup opened by itself
-- on (snap.pending) are marked seen in the save (game script) when their
-- window closes; a command, so it goes after the click (enqueueJoin)
-- via: "button" (the window's own close button, the AoM button), "esc"
-- (the popup's Esc) or "window" (the title bar's x, or the window removed
-- by the game), for the game script's line
local function markSeen(snap, via)
	local d = snap and tonumber(snap.pending)
	local w = snap and snap.welcome == true or false
	local ev = snap and type(snap.event) == "string" and snap.event or nil
	-- a rule hint, and its "Don't show again" (hintsOff)
	local h = snap and type(snap.hint) == "string" and snap.hint or nil
	if not d and not w and not ev and not h then return end
	local p = { decade = d, welcome = w or nil, event = ev, hint = h, hintsOff = (h and snap.hintsOff == true) or nil, via = via }
	react.enqueueJoin(function()
		-- (Esc is the player's own close too: never taken as swept)
		if swept and via ~= "button" and via ~= "esc" then
			say("swept", "closed with all windows, not marked seen: " .. (w and "welcome page" or "") .. (w and d and ", " or "") ..
				(d and ("decade " .. tostring(d)) or "") .. (ev and ((w or d) and ", " or "") .. "event " .. ev or "") ..
				(h and ((w or d or ev) and ", " or "") .. "rule hint " .. h or "") .. " (comes again after a load)")
			return
		end
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", view.UI_ID, view.EV_SEEN, p))
		end)
		if not ok then say("seen", "seen not sent: " .. tostring(err)) end
	end, "aom_window.seen")
end

-- the GUI script lets the decades go on once the welcome is closed in this
-- session (the save may learn it a moment later, or never when the
-- command is lost: then the welcome comes again after a load)
local function welcomeClosed()
	welcomeOpen, welcomeUnsent = false, false
	pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { welcome = "closed" })
end

local AoMWindow, AoMEraPopup, AoMRuleHint
-- the statistics tab's test events (below the window)
local statsTestFilter, statsTestLine

-- the snapshot of a decade, or of the one-off event ev (then d is not
-- read); nil when there is none to show. Changes nothing
local function askPopup(d, ev, again)
	local param = ev and { popup = true, event = ev, test = popupEventTest or nil, view = popupEventTest and popupEventView or nil,
		again = again or nil } or { popup = true, decade = d }
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_READ, param)
	if ok and type(res) == "table" then
		if ev and res.event == ev or not ev and tonumber(res.decade) then return res end
	end
	say("popup", "popup read failed: " .. tostring(ok and type(res) or res))
	return nil
end

-- res is what the popup shows from now on, and what is due in it is marked
-- when it closes
local function takePopup(res, ev)
	popupSnap = res
	if ev then
		if res.pending == ev then popupEventPending = ev end
		return
	end
	local p = tonumber(res.pending)
	if p and not (popupPending and popupPending >= p) then popupPending = p end
end

-- the popup's snapshot, taken; nil when there is none to show
function readPopup(d, ev)
	local res = askPopup(d, ev, popupAgain)
	if res then takePopup(res, ev) end
	return res
end

-- The fanfare as the popup opens or turns to another decade or event
-- (D-20261119-06): not when it is only drawn or read again on the same
-- one (SHOW comes every second until the GUI script hears "shown"). The
-- music plays on under it, as under base's level-up sound. Called from
-- openPopup only, so from react events and clicks (allowed contexts, as
-- fireGuiScriptEvent), never from a render. Test views ring too: what is
-- checked with them is the window as the player gets it. Not from the AoM
-- window's decade buttons (D-20261210-02): the player asked for that
-- introduction, so it is not news to announce, nor when such a button turns
-- the open popup (whoever opened it) to another decade. A missing sound
-- API or resource leaves the popup as it was, with one log line.
local FANFARE_RES = "hummer_age_of_mobility::/features/aom_window/sound/aom_window_sfx.gres"
local fanfareFiles = nil
-- the first failure is logged, then quiet (it would fail the same way on
-- every popup)
local fanfareSaid = false
local function fanfare()
	local ok, err = pcall(function()
		if not fanfareFiles then
			local r = api.gui.genericRep
			-- find answers -1 when the resource is missing: not handed to get
			local id = r.find(FANFARE_RES)
			if type(id) ~= "number" or id < 0 then error("no " .. FANFARE_RES) end
			local files = r.get(id).data.EraPopup
			if type(files) ~= "table" or #files == 0 then error("no EraPopup files in " .. FANFARE_RES) end
			fanfareFiles = files
		end
		api.gui.sound.playRandomSoundEffect(fanfareFiles)
	end)
	if not ok then
		fanfareFiles = nil
		if not fanfareSaid then
			fanfareSaid = true
			local f = log and log.message or print
			f("[AgeOfMobility] aom_window: fanfare not played: " .. tostring(err))
		end
	end
end

local function closePopup(via)
	-- removing the window calls onClose again
	if not popupOpen then return end
	popupOpen = false
	if popupTest then
		-- opened by the test event: the save and the GUI script learn nothing
		popupTest = false
	else
		markSeen({ pending = popupPending, event = popupEventPending }, via or "window")
	end
	popupPending, popupEventPending, popupEventTest, popupAgain = nil, nil, false, false
	local w = windowApi()
	if w then pcall(w.removeAllWindows, AoMEraPopup) end
end

-- opens the popup on decade d (or the one-off event ev, events.lua), or
-- turns the open one to it; quiet: no fanfare (a decade button,
-- D-20261210-02); again: by the event's button (popupAgain).
-- A big event's paper (expo/papers.lua) is as high as its words, and a window
-- is placed by its first size: it is read before its window is added, and
-- turned to it or from it the window is made anew. Not a close: the marks
-- (popupPending) stay for when the player closes what is open then.
-- Returns whether it is shown, and whether it is not because the paper could
-- not be read
function openPopup(d, ev, quiet, again)
	ev = type(ev) == "string" and ev or nil
	d = not ev and tonumber(d) or nil
	if not d and not ev then return false end
	local w = windowApi()
	if not w then
		say("open", "no window container")
		return false
	end
	local turned = popupOpen and (d ~= popupDecade or ev ~= popupEvent)
	local snap
	if papers.valid(ev) then
		snap = askPopup(nil, ev, again == true)
		-- (what is open stays)
		if not snap then return false, true end
	end
	local anew = turned and (snap ~= nil or popupKey ~= nil) or popupOpen and snap ~= nil and not view.same(snap, popupSnap)
	if popupOpen and not anew then
		-- read again even on the same decade: one opened from a button while
		-- the welcome was up has no pending mark yet, and the SHOW that
		-- follows the welcome must give it one (else it comes after every load)
		-- (one open by itself stays so when its button is pressed too)
		if turned then popupSel, popupAgain = { open = {} }, again == true end
		popupDecade, popupEvent = d, ev
		if popupRefresh then popupRefresh() end
		if popupKey then
			pcall(w.moveWindowToFront, AoMEraPopup, popupKey)
		else
			pcall(w.moveSingletonWindowToFront, AoMEraPopup)
		end
		if turned and not quiet then fanfare() end
		return true
	end
	if not popupOpen then popupPending, popupEventPending = nil, nil end
	if turned or not popupOpen then popupSel, popupAgain = { open = {} }, again == true end
	popupDecade, popupEvent, popupSnap = d, ev, nil
	if snap then takePopup(snap, ev) end
	-- a key of its own: with the one before it, react would keep the window
	-- that stands (builtin.lua WindowContainerDelegate: removed and added in
	-- one step the list is the same)
	if snap then popupKeys = popupKeys + 1 end
	popupKey = snap and "aom_paper_" .. popupKeys or nil
	local ok, err = pcall(function()
		if anew then
			popupRefresh, popupRedraw = nil, nil
			w.removeAllWindows(AoMEraPopup)
		end
		if popupKey then
			w.addWindow(AoMEraPopup, popupKey, { key = popupKey })
			w.moveWindowToFront(AoMEraPopup, popupKey)
		else
			w.addSingletonWindow(AoMEraPopup, {})
			w.moveSingletonWindowToFront(AoMEraPopup)
		end
	end)
	if not ok then
		say("open", "popup not shown: " .. tostring(err))
		popupOpen = false
		return false
	end
	popupOpen = true
	if not quiet and (turned or not anew) then fanfare() end
	return true
end

-- a button of the era tab: the event's window or the extra edition again
openAgain = function(key)
	-- asked first: an empty window for one the game cannot show helps nobody
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_READ, { popup = true, event = key, again = true })
	if not ok or type(res) ~= "table" or res.event ~= key then
		return say("again", "no window to open again for " .. tostring(key):sub(1, 32))
	end
	popupEventTest = false
	if openPopup(nil, key, true, true) then endPopupTest() end
end

-- the hint's snapshot (hints.lua popup through the GUI script); nil when
-- the read failed (the window keeps the last one)
local function readHint(key)
	local ok, res = pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_READ, { hint = key, test = hintTest or nil })
	if ok and type(res) == "table" and res.hint == key then
		hintSnap = res
		return res
	end
	say("hint", "rule hint read failed: " .. tostring(ok and type(res) or res))
	return nil
end

-- closes the hint's window. via: "button" (OK, "Don't show again"),
-- "window" (the title bar's x, or the window removed by the game); never:
-- "Don't show again" (the save's switch goes off too). Marked seen in
-- the save unless the test event opened it, or it went with all windows
-- (markSeen's sweep rule: then it comes again after a load).
local function closeHint(via, never)
	-- removing the window calls onClose again
	if not hintOpen then return end
	hintOpen = false
	if not hintTest and hintKey then
		markSeen({ hint = hintKey, hintsOff = never == true }, via or "window")
	end
	hintKey, hintSnap, hintTest = nil, nil, false
	local w = windowApi()
	if w then pcall(w.removeAllWindows, AoMRuleHint) end
end

-- opens the hint's window on key (or turns the open one to it)
local function openHint(key)
	local w = windowApi()
	if not w then
		say("open", "no window container")
		return false
	end
	if hintOpen then
		if key ~= hintKey then
			hintKey, hintSnap = key, nil
			if hintRefresh then hintRefresh() end
		end
		pcall(w.moveSingletonWindowToFront, AoMRuleHint)
		return true
	end
	hintKey, hintSnap = key, nil
	local ok, err = pcall(function()
		w.addSingletonWindow(AoMRuleHint, {})
		w.moveSingletonWindowToFront(AoMRuleHint)
	end)
	if not ok then
		say("open", "rule hint not shown: " .. tostring(err))
		return false
	end
	hintOpen = true
	return true
end

-- The rule hint's window (the UI spec's 1A): base's window colours, an x
-- in the title bar (closes it as OK does), no sound
AoMRuleHint = react.RegisterWrapperRecipe("AoM_RuleHint", builtin.Window, function(_params)
	local data = react.useState(hintSnap)
	local function refresh()
		local s = hintKey and readHint(hintKey) or nil
		if s and not view.same(s, data:old()) then data:set(s) end
	end
	hintRefresh = refresh
	react.onMount(refresh)
	-- gone without onClose (a load): not marked seen, so it comes again
	if react.onUnmount then
		react.onUnmount(function()
			hintOpen = false
			hintRefresh = nil
		end)
	end
	local h = data:old()
	return builtin.Window{
		id = "hummer_age_of_mobility.aom_rule_hint",
		meta = { class = "aom-rule-hint" },
		title = h and h.title or "Rule hint",
		closable = true,
		movable = true,
		initialX = 0.5,
		initialY = 0.5,
		onClose = function() closeHint("window") end,
		content = ui.ruleHint(builtin, h, {
			onOk = function() closeHint("button") end,
			onNever = function() closeHint("button", true) end,
		}),
	}
end)

AoMEraPopup = react.RegisterWrapperRecipe("AoM_EraPopup", builtin.Window, function(params)
	-- Whether this is the window that is open. One another was opened in place
	-- of is told of its end after that (openPopup): the engine calls onClose
	-- for a window taken out too, and that is not the player closing the next
	local key = type(params) == "table" and params.key or nil
	local function current() return popupKey == key end
	local data = react.useState(popupSnap)
	-- opening a folded section changes no snapshot: this makes the new tree
	local turns = react.useState(0)
	local function refresh()
		local s = readPopup(popupDecade, popupEvent)
		if s and not view.same(s, data:old()) then data:set(s) end
	end
	popupRefresh = refresh
	popupRedraw = function() turns:set((turns:old() or 0) + 1) end
	react.onMount(refresh)
	-- gone without onClose (a load): not marked seen, so it comes again
	if react.onUnmount then
		react.onUnmount(function()
			if not current() then return end
			popupOpen = false
			popupRedraw = nil
		end)
	end
	-- Esc: the window has no x (below), so the key closes it as the
	-- decade's button does. Base windows that capture "back" take
	-- IA_CLOSE_TOPMOST_WINDOW (construction.tl, callout_react_util.tl)
	if react.useInputAction and react.iaHandler then
		react.useInputAction("IA_CLOSE_TOPMOST_WINDOW", react.iaHandler(function()
			say("esc", "era popup closed with Esc")
			closePopup("esc")
		end))
	end
	local pop = data:old()
	return builtin.Window{
		id = "hummer_age_of_mobility.aom_era_popup",
		-- no x in the title bar: the decade's own button closes it (the
		-- user, D-20261117-20). closable = false with base's no-close-button
		-- class, which hides the x (builtin.css.lua Window!no-close-button
		-- ... Button!close), as base's cargo filter and dialogs have it
		meta = { class = "aom-era-window, no-close-button" },
		title = pop and pop.title or "Age of Mobility",
		closable = false,
		-- the focus, so Esc (an input action goes up from the focused
		-- widget) reaches this window when it opened by itself over the map
		autoFocusOnBecomingVisible = true,
		movable = true,
		initialX = 0.5,
		initialY = 0.5,
		onClose = function() if current() then closePopup("window") end end,
		content = ui.eraPopup(builtin, pop, {
			onClose = function() closePopup("button") end,
			onMore = function(key)
				popupSel.open[key] = not popupSel.open[key] or nil
				foldClicked("era popup " .. tostring(popupEvent or popupDecade), key, popupSel.open[key] == true)
				turns:set((turns:old() or 0) + 1)
			end,
		}, popupSel),
	}
end)

-- The speed chart as its own recipe that hands back its last tree while
-- the chart is the same (ui.chartKey: region, decade, language, values):
-- base's ConstructionCategoryWrapper does the same with
-- findOldChildByLocalKey. Some 900 nodes are then not built again when the
-- tab's snapshot changes for its town rows. Mouse transparent like its
-- pieces, so the wheel scrolls the page over the chart.
local AoMSpeedChart = react.RegisterRecipe("AoM_SpeedChart", function(blk)
	if react.setMouseTransparent then react.setMouseTransparent(true) end
	local key = ui.chartKey(blk)
	local old = react.findOldChildByLocalKey and react.findOldChildByLocalKey(key) or nil
	if old ~= nil then return old end
	local widgets = ui.speedChart(builtin, blk)
	if not widgets then
		say("chart", "speed chart not drawn")
		widgets = {}
	end
	return builtin.BoxLayout{ meta = { localKey = key }, orientation = builtin.type.Orientation.Vertical, children = widgets }
end)

-- a colour of the graph (a chart's series takes no plain table); nil when
-- the game does not make one
local function vec4(r, g, b, a)
	local ok, v = pcall(function() return api.type.Vec4f.new(r, g, b, a) end)
	return ok and v or nil
end

-- The graph of prices and wages as its own recipe, its last tree kept
-- while it is the same (as the speed chart): the tab's snapshot changes
-- with every value on it. Mouse transparent, so the wheel scrolls the
-- page over it, and the chart's own tooltip (the logarithms) stays away.
local AoMIndexChart = react.RegisterRecipe("AoM_IndexChart", function(blk)
	if react.setMouseTransparent then react.setMouseTransparent(true) end
	local key = valuesUi.indexKey(blk)
	local old = react.findOldChildByLocalKey and react.findOldChildByLocalKey(key) or nil
	if old ~= nil then return old end
	return builtin.BoxLayout{ meta = { localKey = key }, orientation = builtin.type.Orientation.Vertical,
		children = { valuesUi.indexChart(builtin, blk, vec4) } }
end)

local function indexChart(blk)
	if builtin.Chart == nil or builtin.Series == nil or vec4(1, 1, 1, 1) == nil then
		say("index", "graph of prices and wages not drawn: no chart")
		return nil
	end
	return AoMIndexChart(blk)
end

-- base's rating bar, as its statistics window's town table has it (not
-- entity_window_util's of the same name, which fills otherwise); nil when
-- this build has none (values_ui.lua then draws the same steps itself)
local townReact = nil
do
	local ok, m = pcall(ug_require, "::/game_mechanics/towns/town_react_util.tl")
	townReact = ok and type(m) == "table" and m.RatingBar ~= nil and m or nil
end

local function ratingBar(value, tip)
	if not townReact then
		say("bar", "base's rating bar not found, our own drawn")
		return nil
	end
	return townReact.RatingBar{ value = value, numFractions = 5, hideText = true, showIcon = false, barTooltip = tip }
end

local function closeWindow(via)
	-- removing the window calls onClose again
	if not windowOpen then return end
	windowOpen = false
	if testOpened then
		-- a window the test event opened was never the welcome's nor a
		-- decade's: the save and this session learn nothing from its close
		testOpened = false
	else
		markSeen(lastSnap, via or "window")
		if welcomeOpen or (lastSnap and lastSnap.welcome) then welcomeClosed() end
	end
	-- the welcome starts on its first page the next time; a test view ends
	sel.page = 1
	sel.from, sel.record = nil, nil
	-- the statistics filter only while the window is open; its reader stops
	sel.statsFilter = nil
	syncStats()
	local w = windowApi()
	if w then pcall(w.removeAllWindows, AoMWindow) end
	if openState then pcall(function() openState:set(false) end) end
end

-- A test event (the remote tool sends neither Esc nor a click), the only
-- one taken with the development test tools off as well: HIDE closes
-- the window, the era popup, the rule hint and the heritage train's
-- petition, or only the one named ({ window = true } / { popup = true } /
-- { hint = true } / { petition = true } / { offer = true }), as the test
-- views do: nothing is marked seen in the save, and the GUI script is not told the welcome closed, so a welcome or
-- decade hidden this way comes again after a load. Returns what it closed.
local function hideAll(p)
	local only = type(p) == "table" and (p.window == true or p.popup == true or p.hint == true or p.petition == true or p.offer == true)
	local closed = {}
	if windowOpen and (not only or p.window == true) then
		testOpened = true
		-- the welcome hidden, not read: its onUnmount must not send it closed
		welcomeOpen, welcomeUnsent = false, false
		closeWindow("hide")
		closed[#closed + 1] = "window"
	end
	if popupOpen and (not only or p.popup == true) then
		popupTest = true
		closePopup("hide")
		closed[#closed + 1] = "era popup"
	end
	-- the rule hint's window ({ hint = true }: that one only)
	if hintOpen and (not only or p.hint == true) then
		hintTest = true
		closeHint("hide")
		closed[#closed + 1] = "rule hint"
	end
	for _, c in ipairs(choices) do
		if (not only or p[c == petition and "petition" or "offer"] == true) and c.close(false) then closed[#closed + 1] = c.name end
	end
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: test hide: " .. (#closed > 0 and table.concat(closed, ", ") or "nothing open") .. " (nothing marked seen)")
	return closed
end

AoMWindow = react.RegisterWrapperRecipe("AoM_Window", builtin.Window, function(_params)
	local data = react.useState(lastSnap)
	-- turning a page changes no snapshot: this makes the new tree
	local turns = react.useState(0)
	local function redraw() turns:set((turns:old() or 0) + 1) end
	windowRedraw = redraw
	-- a new tree only when the content changed: every new tree may put the
	-- scroll area back to the top
	local function refresh()
		local s = read()
		-- the check's click answered: the save's value shows again
		if s and checks.hints ~= nil and s.hintsOn == checks.hints then checks.hints = nil end
		if s and not view.same(s, data:old()) then data:set(s) end
	end
	react.onMount(refresh)
	-- gone without onClose (all windows closed at once, a load): the button
	-- must not think it is still open
	if react.onUnmount then
		react.onUnmount(function()
			if windowOpen and (welcomeOpen or (lastSnap and lastSnap.welcome)) then welcomeUnsent = true end
			windowOpen = false
			windowRedraw = nil
			sel.statsFilter, sel.record = nil, nil
			-- the reader stops on the next TICK (syncStats there): no game API
			-- here, an unmount runs in the tree's rebuild (as welcomeUnsent)
			if openState then pcall(function() openState:set(false) end) end
		end)
	end
	react.onEvent(view.EV_TICK, refresh)
	-- the statistics reader has new figures (aom_window.lua gui.update)
	react.onEvent(view.EV_STATS_READY, refresh)
	react.onEvent(view.EV_SHOW, function(_, p)
		if type(p) == "table" and p.welcome then
			-- the welcome shown in it: its close counts again
			testOpened = false
			if followed ~= "welcome" then
				followed, welcomeOpen = "welcome", true
				sel.tab, sel.page = view.INTRO_TAB, 1
				refresh()
				redraw()
			end
			return
		end
		-- the test event: the button's handler opens the window, this one
		-- turns an open one (testView already set sel). With the test tools
		-- off the button's handler refused it (and logged): nothing here,
		-- not even a redraw (it may scroll the page back to the top)
		if type(p) == "table" and type(p.tab) == "string" then
			if not devTests.guiOn() then return end
			-- the statistics tab shown or left by the test view (its reader)
			syncStats()
			refresh()
			redraw()
			return
		end
		-- a decade opens the popup (the button's handler), not this window
	end)
	sel.checks = checks
	local content = ui.content(builtin, data:old(), sel, {
		onTab = function(key)
			sel.tab = key
			sel.from, sel.record = nil, nil
			-- the statistics tab shown or left (its reader)
			syncStats()
			refresh()
			-- the snapshot does not change with the tab: a new tree anyway
			redraw()
		end,
		-- a decade button: its introduction in the popup, without the
		-- fanfare (asked for by the player, D-20261210-02)
		onDecade = function(d)
			if openPopup(d, nil, true) then endPopupTest() end
		end,
		-- an event's or an extra edition's button: its window, as quiet
		onAgain = function(key) openAgain(key) end,
		-- the heritage train's choice again, or a big event's (its kind)
		onChoose = function(kind) (offers[kind] or petition).show() end,
		onPage = function(n)
			sel.page = n
			sel.from = nil
			redraw()
		end,
		chart = function(blk) return AoMSpeedChart(blk) end,
		indexChart = indexChart,
		ratingBar = ratingBar,
		-- the welcome page's check (the rule hints' switch): to the game
		-- script as a command, after the click; the box shows the click
		-- until the save's value comes back the same
		onCheck = function(key, on)
			if key ~= "hints" then return end
			checks.hints = on
			react.enqueueJoin(function()
				local ok, err = pcall(function()
					api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", view.UI_ID, view.EV_HINTS, { on = on }))
				end)
				if not ok then
					say("hints", "rule hints switch not sent: " .. tostring(err))
					-- the box shows the save's value again
					checks.hints = nil
				end
			end, "aom_window.hints")
			redraw()
		end,
		-- the statistics tab: its filter (kept while the window is open), a
		-- line's button: the line window over this one (which stays)
		onStatsFilter = function(key) chooseStatsFilter(key) end,
		onLine = function(id) openLine(id) end,
		-- a folded table (the expected speeds under their chart): open / close
		-- open: what the fold showed when clicked (a fold may be open by
		-- default: ui.lua isOpen), so the click turns that over
		onFold = function(key, open)
			sel.open = type(sel.open) == "table" and sel.open or {}
			if open == nil then open = sel.open[key] == true end
			sel.open[key] = not open
			foldClicked("window " .. tostring(sel.tab), key, not open)
			redraw()
		end,
	})
	local snap = data:old()
	return builtin.Window{
		id = "hummer_age_of_mobility.aom_window",
		meta = { class = "aom-window" },
		title = snap and snap.title or "Age of Mobility",
		closable = true,
		movable = true,
		-- relative to the screen: 0.5 / 0.5 is the centre (base dialogs,
		-- mod_selector_page.tl, dialog_react_util.tl)
		initialX = 0.5,
		initialY = 0.5,
		onClose = function() closeWindow("window") end,
		content = content,
	}
end)

local function openWindow(tab)
	sel.tab = tab or sel.tab
	local w = windowApi()
	if not w then
		say("open", "no window container")
		return false
	end
	local ok, err = pcall(function()
		w.addSingletonWindow(AoMWindow, {})
		w.moveSingletonWindowToFront(AoMWindow)
	end)
	if not ok then
		say("open", "window not shown: " .. tostring(err))
		return false
	end
	windowOpen = true
	if openState then pcall(function() openState:set(true) end) end
	-- opened on the statistics tab: its reader starts
	syncStats()
	return true
end

-- the statistics tab's model in the last snapshot (stats_view.model), or nil
local function statsModel()
	for _, t in ipairs(lastSnap and lastSnap.tabs or {}) do
		if t.key == view.STATS_TAB and type(t.stats) == "table" then return t.stats end
	end
	return nil
end

-- One line for each statistics test event, so an e2e can tell from the
-- log what it did
local function testSay(msg)
	local f = log and log.message or print
	f("[AgeOfMobility] aom_window: test statistics: " .. msg)
end

-- The test event stats_filter ({ filter = "all" | "ROAD" | ... }): the
-- filter chosen as the ComboBox would, on the statistics tab open (aom_window.show
-- { tab = "stats" } first); one not among the options is refused
statsTestFilter = function(p)
	local key = type(p) == "table" and p.filter ~= nil and tostring(p.filter) or nil
	local m = statsModel()
	if not (windowOpen and sel.tab == view.STATS_TAB) or not m then
		testSay("filter " .. tostring(key) .. " not chosen: the statistics tab is not open")
		return
	end
	local keys = {}
	for _, o in ipairs(m.options) do keys[#keys + 1] = o.key end
	if statsView.filterOf(m, key) ~= key then
		testSay("filter " .. tostring(key) .. " not chosen (options: " .. table.concat(keys, ", ") .. ")")
		return
	end
	chooseStatsFilter(key)
	testSay("filter " .. key .. " chosen (options: " .. table.concat(keys, ", ") .. ")")
end

-- The test event stats_line ({ list = "losing" | "top", row = n }): the
-- n-th line's button of that list (of the filter chosen) pressed
statsTestLine = function(p)
	local which = type(p) == "table" and p.list ~= nil and tostring(p.list) or "top"
	local n = type(p) == "table" and math.floor(tonumber(p.row) or 1) or 1
	local m = statsModel()
	if not (windowOpen and sel.tab == view.STATS_TAB) or not m then
		testSay("line button " .. which .. " " .. n .. " not pressed: the statistics tab is not open")
		return
	end
	local f = statsView.filterOf(m, sel.statsFilter)
	local t3 = m.t3[f]
	local row = nil
	for _, l in ipairs(t3 and t3.lists or {}) do
		if l.which == which then row = l.rows[n] end
	end
	if not row then
		testSay("line button " .. which .. " " .. n .. " not pressed: no such row (filter " .. f .. ", table 3 " .. tostring(t3 and t3.status) .. ")")
		return
	end
	local sent = openLine(row.id)
	testSay("line button " .. which .. " " .. n .. " pressed: line " .. tostring(row.id) .. " " .. tostring(row.name):sub(1, 40) ..
		" (filter " .. f .. "), selectEntity " .. (sent and "sent" or "not sent"))
end

-- the test event seen_test (view.EV_SEEN_TEST): the open windows it
-- names closed as by their own buttons
local function seenTestClose(p)
	if type(p) ~= "table" then return end
	if p.welcome == true and windowOpen and (welcomeOpen or (lastSnap and lastSnap.welcome)) then closeWindow("button") end
	if p.era == true and popupOpen and not popupEvent then closePopup("button") end
	if knownEvent(p.event) and popupOpen and popupEvent == p.event then closePopup("button") end
	if hints.valid(p.hint) and hintOpen and hintKey == p.hint then closeHint("button") end
end

local AoM_Button = react.RegisterPluginRecipe(main_mod_button_area.MainModButtonAreaExtension, "AoM_Button", function()
	-- shown once the GUI script says the feature is on (its first TICK)
	local visible = react.useState(false)
	local open = react.useState(windowOpen)
	-- an aom_store.open waiting for its steps (vehicle_emissions/store_test.lua)
	local storeWaiting = react.useState(false)
	openState = open
	react.onEvent(view.EV_TICK, function(_, p)
		-- the game script's dev_tests switch, for devTests.guiOn
		devTests.noteTick(p)
		if not visible:old() then visible:set(true) end
		if welcomeUnsent and not windowOpen then welcomeClosed() end
		-- a statistics state that could not be sent, again
		syncStats()
		swept = false
		-- the industry window test's scroll asked again (show_test.lua)
		industryShow.tick(react)
	end)
	-- the test events only the game script takes: handed on from here (the
	-- button is always there)
	for _, name in ipairs(devTests.RELAYED) do
		-- (one handler per name: whether react calls two of one recipe for
		-- the same event is not known)
		react.onEvent(name, function(_, p)
			-- seen_test: the windows it marks close as the player's close
			-- would (their own seen commands go too; the marks are the same)
			if name == view.EV_SEEN_TEST and devTests.guiOn() then seenTestClose(p) end
			-- hint_reset clears this GUI session's shown mark too, so the
			-- hint can come again without a load
			if devTests.relay(react, name, p) and name == view.EV_HINT_RESET then
				pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { hintReset = type(p) == "table" and p.hint or nil })
			end
		end)
	end
	-- the industry window test (dev_tests on): opened here, scrolled by the
	-- upgrades' card (industry_upgrades/show_test.lua)
	react.onEvent(industryShow.EV, function(_, p) industryShow.show(react, devTests, p) end)
	react.onEvent(industryShow.EV_DONE, function(_, p) industryShow.done(p) end)
	-- the vehicle shop test (dev_tests on): vanilla's shop opened through
	-- its own "buyVehicles" a step after the open one is closed, and
	-- closed (vehicle_emissions/store_test.lua). The step is registered
	-- only while an open waits, as the upgrades' card does: with the tools
	-- off it never is. What decides is the test's own job (storeTest.hasJob);
	-- storeWaiting is set, never compared, only to have the button drawn
	-- again (its old() may still give the last render's value, so a close
	-- and an open in one frame could leave it wrong either way).
	-- aom_store.state only logs this state's record (any time)
	local storeDeps = { windowApi = windowApi, setWaiting = function(on) storeWaiting:set(on) end }
	react.onEvent(storeTest.EV_OPEN, function(_, p) storeTest.open(react, devTests, p, storeDeps) end)
	react.onEvent(storeTest.EV_CLOSE, function() storeTest.close(react, devTests, storeDeps) end)
	react.onEvent(storeTest.EV_STATE, function() storeTest.report() end)
	if react.onStep and (storeWaiting:old() or storeTest.hasJob()) then
		react.onStep(function()
			local ok, err = pcall(storeTest.step, react)
			if not ok then storeTest.say("step failed: " .. tostring(err)) end
		end)
	end
	-- the attraction's confirmation (dev_tests on; e2e sends no clicks):
	-- opened for { town, tag } as a click with the tool would, and its
	-- attracting button pressed (industry_closure/dialog.lua)
	react.onEvent(attractDialog.EV_TEST_OPEN, function(_, p)
		if not devTests.guiOn() then return devTests.refuse(attractDialog.EV_TEST_OPEN) end
		attractDialog.testOpen(react, p)
	end)
	react.onEvent(attractDialog.EV_TEST_CONFIRM, function()
		if not devTests.guiOn() then return devTests.refuse(attractDialog.EV_TEST_CONFIRM) end
		attractDialog.testConfirm()
	end)
	-- the town window's attraction line, one log line of its state
	-- (industry_closure/banner_probe.lua)
	react.onEvent(bannerProbe.EV_TEST, function()
		if not devTests.guiOn() then return devTests.refuse(bannerProbe.EV_TEST) end
		bannerProbe.report()
	end)
	-- the button is always there (also while hidden): it hears the sweep
	react.onEvent("closeAllWindows", function()
		swept = true
		for _, c in ipairs(choices) do c.sweep() end
	end)
	-- the test hide: taken with the development test tools off as well. An
	-- automated in-game test that loads a map without them still has to
	-- clear the centre of the screen (the welcome, a decade's popup, an
	-- event's window, a rule hint) for its frames; it only closes, marks
	-- nothing, and comes only from an outside tool
	react.onEvent(view.EV_HIDE, function(_, p) hideAll(p) end)
	for _, c in ipairs(choices) do c.listen() end
	-- the statistics tab's test events (dev_tests on; e2e sends no clicks):
	-- its filter chosen, a line's button pressed, as the player would
	react.onEvent(view.EV_STATS_FILTER, function(_, p)
		if not devTests.guiOn() then return devTests.refuse(view.EV_STATS_FILTER) end
		statsTestFilter(p)
	end)
	react.onEvent(view.EV_STATS_LINE, function(_, p)
		if not devTests.guiOn() then return devTests.refuse(view.EV_STATS_LINE) end
		statsTestLine(p)
	end)
	-- the other test events: only with the development test tools on
	react.onEvent(view.EV_SHOW, function(_, p)
		-- what the GUI script shows by itself waits for the choice to be
		-- closed: it asks again every second
		if choosing() and type(p) == "table" and not (p.test or p.again or isTestShow(p)) then return end
		if type(p) == "table" and p.welcome then
			if not visible:old() then visible:set(true) end
			local shown = windowOpen
			if not shown then
				followed, sel.page = "welcome", 1
				shown = openWindow(view.INTRO_TAB)
				if shown then welcomeOpen = true end
			end
			if shown then pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { welcome = "shown" }) end
			return
		end
		-- a rule hint (hints.lua): from the GUI script, or by hand with
		-- test = true (dev_tests on: opens it any time, marks nothing)
		local hk = type(p) == "table" and type(p.hint) == "string" and p.hint or nil
		if hk then
			if p.test then
				if not devTests.guiOn() then
					devTests.refuse(view.EV_SHOW .. " (test hint)")
					return
				end
				local f = log and log.message or print
				if not hints.valid(hk) then
					f("[AgeOfMobility] aom_window: test view: no rule hint " .. hk:sub(1, 32) .. " (known: " .. table.concat(hints.ORDER, ", ") .. ")")
					return
				end
				-- a hint the player has open is not turned into a test under them
				if hintOpen and not hintTest then
					f("[AgeOfMobility] aom_window: test view: rule hint " .. tostring(hintKey) .. " is open, test hint " .. hk .. " not shown")
					return
				end
				if not visible:old() then visible:set(true) end
				hintTest = true
				openHint(hk)
				f("[AgeOfMobility] aom_window: test view: rule hint " .. hk .. " (nothing marked seen)")
				return
			end
			if not hints.valid(hk) then return end
			if not visible:old() then visible:set(true) end
			-- the welcome, a decade or an event open (read or not): the hint
			-- waits, the GUI script asks again every second until it can open
			if popupOpen or welcomeOpen then return end
			-- another hint open (one at a time)
			if hintOpen and hintKey ~= hk then return end
			-- the test's window of the same hint: from now on the real one
			if hintOpen and hintTest then
				hintTest = false
				if hintRefresh then hintRefresh() end
			end
			if openHint(hk) then
				pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { hint = hk })
			end
			return
		end
		-- a one-off event (events.lua): from the GUI script, or by hand with
		-- test = true (dev_tests on: opens it any time, marks nothing)
		local ev = type(p) == "table" and type(p.event) == "string" and p.event or nil
		if ev then
			if p.test or p.again then
				if not devTests.guiOn() then
					devTests.refuse(view.EV_SHOW .. " (test event)")
					return
				end
				if not knownEvent(ev) then
					local f = log and log.message or print
					f("[AgeOfMobility] aom_window: test view: no event " .. ev:sub(1, 32) .. " (known: " .. table.concat(events.ORDER, ", ") .. ", " .. table.concat(extras.ORDER, ", ") .. ", " .. table.concat(papers.ORDER, ", ") .. ")")
					return
				end
				if not visible:old() then visible:set(true) end
				-- as its button in the era tab would (e2e sends no clicks)
				if p.again then return openAgain(ev) end
				local fresh = not popupOpen
				local wasTest, wasView = popupEventTest, popupEventView
				popupEventTest, popupEventView = true, { sample = p.sample, picture = p.picture, model = p.model, vehicle = p.vehicle, line = p.line,
					values = p.values }
				if not openPopup(nil, ev) then
					-- (what is open is no test for that)
					popupEventTest, popupEventView = wasTest, wasView
					return
				end
				if fresh then popupTest = true end
				local f = log and log.message or print
				f("[AgeOfMobility] aom_window: test view: event " .. ev .. (fresh and "" or " (over the open popup)") .. " (nothing marked seen)")
				return
			end
			if not knownEvent(ev) then return end
			if not visible:old() then visible:set(true) end
			-- a rule hint the player has open: the event waits until it is closed
			if hintOpen and not hintTest then return end
			-- another popup open (a decade, read or not): the event waits, the
			-- GUI script asks again every second until it can open
			if popupOpen and (popupEvent ~= ev or popupAgain) then return end
			-- open already (the test event's): read again, so the event due
			-- gets its pending mark
			popupEventTest = false
			local shown, unread = openPopup(nil, ev)
			if shown then endPopupTest() end
			-- A paper that cannot be read is given up until the next load, not
			-- asked for every second: errors in a row would switch the GUI
			-- script's reads off for the whole window (core/dispatch.lua), and
			-- what is due after it would wait. Not marked seen: it was not
			if shown or unread then
				pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { event = ev })
			end
			return
		end
		if isTestShow(p) and not devTests.guiOn() then
			devTests.refuse(view.EV_SHOW .. " (test view)")
			return
		end
		if testView(p) then
			if not visible:old() then visible:set(true) end
			if not windowOpen and openWindow(p.tab) then testOpened = true end
			return
		end
		if popupTestView(p) then
			if not visible:old() then visible:set(true) end
			return
		end
		local d = type(p) == "table" and tonumber(p.decade) or nil
		if not d then return end
		if not visible:old() then visible:set(true) end
		-- a one-off event the player has open is not turned away under them:
		-- the decade waits until it is closed (a test view gives way)
		if popupOpen and popupEvent and not popupTest then return end
		-- so is a rule hint (its test window gives way)
		if hintOpen and not hintTest then return end
		local shown = popupOpen and d == followed
		if not shown then
			followed = d
			shown = openPopup(d)
		end
		-- the real decade over a test view: shown as a decade, marked on close
		if shown then endPopupTest() end
		if shown then
			-- the GUI script stops firing SHOW for this decade (this GUI
			-- session); the save learns it when the popup closes
			pcall(api.gui.fireGuiScriptEvent, view.UI_ID, view.EV_SHOWN, { decade = d })
		end
	end)
	if not visible:old() then return builtin.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = {} } end
	return builtin.BoxLayout{
		orientation = builtin.type.Orientation.Horizontal,
		children = {
			builtin.ToggleButton{
				meta = { id = "hummer_age_of_mobility.aom_button", class = "aom-button" },
				-- the AoM lettering (logo.lua), not a borrowed base icon
				-- (base's temple until 2026-11-16); its size: window.css.lua
				content = builtin.ImageView{
					meta = { class = "aom-button-logo", tooltip = lastSnap and lastSnap.tooltip or "Age of Mobility" },
					path = logo.PATH,
					scaling = builtin.type.ImageViewScaling and builtin.type.ImageViewScaling.AutoFit or nil,
				},
				value = open:old() and 1 or 0,
				onValueChange = function(v)
					if v == 1 and not windowOpen then
						openWindow(sel.tab)
					elseif v == 0 and windowOpen then
						closeWindow("button")
					else
						open:set(windowOpen)
					end
				end,
			},
		},
	}
end)

-- for tests
local testing = {
	state = function() return { open = windowOpen, sel = sel, snap = lastSnap, welcomeOpen = welcomeOpen, welcomeUnsent = welcomeUnsent,
		popupOpen = popupOpen, popupDecade = popupDecade, popup = popupSnap, popupSel = popupSel, popupKey = popupKey,
		popupEvent = popupEvent, popupTest = popupTest, popupAgain = popupAgain,
		hintOpen = hintOpen, hintKey = hintKey, hint = hintSnap, hintTest = hintTest, checks = checks, statsTold = statsTold } end,
	open = openWindow, close = closeWindow, read = read,
	openPopup = openPopup, closePopup = closePopup, hide = hideAll, isTestShow = isTestShow,
	openHint = openHint, closeHint = closeHint, petition = petition, offers = offers,
	reset = function()
		windowOpen, openState, sel, lastSnap, followed, said = false, nil, { tab = nil, page = 1, open = {} }, nil, nil, {}
		welcomeOpen, welcomeUnsent, swept = false, false, false
		popupOpen, popupDecade, popupSnap, popupRefresh, popupPending = false, nil, nil, nil, nil
		popupEvent, popupEventPending, popupEventTest, popupAgain = nil, nil, false, false
		popupSel = { open = {} }
		popupTest, popupRedraw, popupKey = false, nil, nil
		fanfareFiles, fanfareSaid = nil, false
		hintOpen, hintKey, hintSnap, hintRefresh, hintTest, checks = false, nil, nil, nil, false, {}
		statsTold, statsFilterTold, windowRedraw = nil, nil, nil
		for _, c in ipairs(choices) do c.reset() end
	end,
}

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	local out = { AoM_Button = AoM_Button, AoM_Window = AoMWindow, AoM_EraPopup = AoMEraPopup, AoM_RuleHint = AoMRuleHint, AoM_Petition = petition.recipe, _testing = testing }
	for kind, w in pairs(offers) do out["AoM_Offer_" .. kind] = w.recipe end
	return out
end
