-- The petition's window on the react side: opened by the GUI script's SHOW
-- (heritage_train.lua, every second while it is due) or by the button of the
-- AoM window's era tab, read again every second while it is open, closed by
-- its x or once something was chosen. Loaded by aom_window/window.script.lua,
-- whose button in the game's bar is always there and hears the events (M.new).
-- The big events' offers have the same window (expo/offer_window.lua): what
-- differs comes with M.new's spec.
--
-- As there: no game API in a render. Everything shown comes from one
-- fireGuiScriptEvent (petition.READ), made from react events and clicks.
local petition = require "hummer_age_of_mobility::/features/heritage_train/petition.lua"
local petitionUi = require "hummer_age_of_mobility::/features/heritage_train/petition_ui.lua"

local M = {}

-- seconds (SHOWs) a press is waited for before the buttons work again: its
-- command may have been lost
M.WAIT = 5
-- SHOWs between two times the game script is asked to look at the town again
-- while the window is open
M.LOOK_EVERY = 3

-- the petition's own; another window's says:
--   events   the names READ, STATE, SEEN, LOOK, CHOOSE, SHOW, TEST and UI_ID
--   name     in the log and at the test hide; tag: whose test it is
--   recipe, id   react's name and the window's
--   kind     goes with every event, and only events with it are heard (nil:
--            none has one); first: what an incoming one without it is for
--   how      what the first and the second button choose, as CHOOSE and TEST
--            have it
--   payload  (how, what is shown) -> CHOOSE's
M.PETITION = {
	events = petition, name = "petition", tag = "heritage_train", recipe = "AoM_Petition", id = "hummer_age_of_mobility.aom_petition",
	how = { keep = "keep", force = "force" },
	payload = function(how, snap) return { how = how, falls = snap.force.falls } end,
}

-- deps: react, builtin, windowApi(); same(a, b); busy(): another of AoM's
-- windows is open; say(kind, message); devTests (dev_tests/switch.lua)
function M.new(deps, spec)
	spec = spec or M.PETITION
	local events, NAME = spec.events, spec.name
	local react, builtin, say, devTests = deps.react, deps.builtin, deps.say, deps.devTests
	local W = {}
	-- open; snap: what it shows; redraw: its render's; pressed: { refused
	-- (how many refused before it), waits } while a press is under way
	local open, snap, redraw, pressed = false, nil, nil, nil
	-- all windows were closed at once, not this one by the player: not seen
	-- (window.script.lua swept). Its own, as the AoM window's is put back by
	-- that feature's TICK
	local swept = false
	-- SHOWs until the town is to be looked at again
	local lookIn = 0
	-- a test view, shown whatever the save has: read with it, its buttons and
	-- its close tell nobody
	local sample
	local Window

	local function mine(p) return (p.kind or spec.first) == spec.kind end

	local function fire(name, p)
		p.kind = spec.kind
		return pcall(api.gui.fireGuiScriptEvent, events.UI_ID, name, p)
	end

	-- a command goes after the click
	local function send(name, p, unless)
		p.kind = spec.kind
		react.enqueueJoin(function()
			if unless and unless() then return end
			local ok, err = pcall(function() api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", events.UI_ID, name, p)) end)
			if not ok then say(NAME, name .. " not sent: " .. tostring(err)) end
		end, name)
	end

	-- true and the snapshot; false: there is nothing to choose; nil: could
	-- not be read
	local function read()
		local ok, res = fire(events.READ, { sample = sample })
		if ok and type(res) == "table" and res.none then return false end
		if ok and type(res) == "table" and res.keep and res.force then return true, res end
		say(NAME, "read failed: " .. tostring(ok and type(res) or res))
		return nil
	end

	-- seen: by the player, so it does not open by itself again
	local function close(seen)
		-- removing the window calls onClose again
		if not open then return false end
		local test = sample ~= nil
		open, snap, pressed, sample = false, nil, nil, nil
		fire(events.STATE, { open = false, test = test or nil })
		if seen and not test then send(events.SEEN, {}, function() return swept end) end
		local w = deps.windowApi()
		if w then pcall(w.removeAllWindows, Window) end
		return true
	end

	local function look()
		lookIn = M.LOOK_EVERY
		if not sample then send(events.LOOK, {}) end
	end

	local function refresh()
		local there, s = read()
		-- chosen (or, by a test event, started over): nothing left to ask
		if there == false then return close(false) end
		if not there then return end
		lookIn = lookIn - 1
		if lookIn <= 0 then look() end
		if pressed then
			pressed.waits = s.asked and 0 or pressed.waits + 1
			if s.refused ~= pressed.refused or pressed.waits >= M.WAIT then pressed = nil end
		end
		if not deps.same(s, snap) then
			snap = s
			if redraw then redraw() end
		end
	end

	-- Read first: the window is placed by its first size, and one with
	-- nothing to ask helps nobody. test: what the test view shows. Returns
	-- whether it is open
	local function show(test)
		local w = deps.windowApi()
		if open then
			if w then pcall(w.moveSingletonWindowToFront, Window) end
			return true
		end
		sample = test
		local there, s = read()
		if not there or not w then
			sample = nil
			return false
		end
		snap, pressed, swept = s, nil, false
		local ok, err = pcall(function()
			w.addSingletonWindow(Window, {})
			w.moveSingletonWindowToFront(Window)
		end)
		if not ok then
			say(NAME, "window not shown: " .. tostring(err))
			sample = nil
			return false
		end
		open = true
		fire(events.STATE, { open = true, test = sample ~= nil or nil })
		-- (what is shown, for the readout: the read before was not of an open one)
		read()
		-- (the game script's answer may be of long ago; the next SHOW has it)
		look()
		return true
	end

	-- a button of the window: how = "keep" or "force". Returns whether it counted
	local function press(how)
		if not open or not snap or pressed or snap.asked then return false end
		if how == "keep" and not snap.keep.enabled then return false end
		if sample then return close(false) end
		pressed = { refused = snap.refused, waits = 0 }
		send(events.CHOOSE, spec.payload(spec.how[how], snap))
		return true
	end

	Window = react.RegisterWrapperRecipe(spec.recipe, builtin.Window, function(_params)
		local turns = react.useState(0)
		redraw = function() turns:set((turns:old() or 0) + 1) end
		-- gone without onClose (a load): not seen, so it comes again
		if react.onUnmount then react.onUnmount(function() open, redraw = false, nil end) end
		return builtin.Window{
			id = spec.id,
			-- (the era popup's look, era_popup.css.lua)
			meta = { class = "aom-era-window" },
			title = snap and snap.title or "Age of Mobility",
			closable = true, movable = true, initialX = 0.5, initialY = 0.5,
			onClose = function() close(true) end,
			content = petitionUi.content(builtin, snap, { onKeep = function() press("keep") end, onForce = function() press("force") end }),
		}
	end)

	-- by hand, with the development test tools on: the same ways as the clicks
	local ACTS = {
		open = function(p) return show(p.sample) end, close = function() return close(true) end,
		[spec.how.keep] = function() return press("keep") end, [spec.how.force] = function() return press("force") end,
	}

	-- called in the button's render, as its other onEvent
	function W.listen()
		react.onEvent(events.SHOW, function(_, p)
			p = type(p) == "table" and p or {}
			if not mine(p) then return end
			devTests.noteTick(p)
			swept = false
			if open then return refresh() end
			if p.due then
				-- it waits, asked again every second
				if not deps.busy() then show() end
			elseif p.open then
				fire(events.STATE, { open = false })
			end
		end)
		react.onEvent(events.TEST, function(_, p)
			p = type(p) == "table" and p or {}
			if not mine(p) then return end
			if not devTests.guiOn() then return devTests.refuse(events.TEST) end
			local act = tostring(p.act)
			local done = ACTS[act] and ACTS[act](p)
			local f = log and log.message or print
			f("[AgeOfMobility] " .. spec.tag .. ": test " .. act .. ": " .. (done and "done" or "nothing done"))
		end)
	end

	-- "closeAllWindows"
	function W.sweep() swept = true end
	function W.isOpen() return open end
	function W.snap() return snap end
	W.name, W.show, W.close, W.recipe = NAME, function() return show() end, close, Window
	function W.reset() open, snap, redraw, pressed, swept, sample = false, nil, nil, nil, false, nil end
	return W
end

return M
