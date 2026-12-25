-- The attraction's confirmation (the spec's 3.2, the UI design's 2): a
-- town clicked with the attraction tool opens vanilla's dialog window
-- (gui/menu/dialog_react_util.tl DialogWindow, as the pause menu's "Quit
-- Game" asks), in place of the map tooltip's second click, whose
-- see-through background was hard to read. The type, the town, the days
-- and the refund in its text, the cost on the attracting button ("$X で
-- 誘致", the cost leads a paying button, D-20261118-18), "Cancel" beside
-- it. A button that cannot be pressed is greyed, and every reason
-- (D-20261117-45) stands above the text, one a line, red as in the map
-- tooltip: the game shows no tooltip over a greyed button, and the text
-- is one string that cannot be coloured, so the lines come from the
-- window's makeContent (D-20261218-26). A base without makeContent
-- (before build 40459) leaves them out; the tooltip keeps them too.
-- One at a time: a click on another town shows that town instead.
-- "Cancel" (and Esc) closes it and leaves the tool on; the attracting
-- button sends the request and leaves the tool (done()).
-- The react side's main thread only (a click's callback, a react event's
-- handler): it asks the GUI script for the quote and opens a window.
-- Base's modules are read when a dialog opens (not when this loads).
local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"

local M = {}

M.UI_ID = "hummer_age_of_mobility"
M.EV_QUOTE = "industry_closure.quote_tool"
M.EV_ATTRACT = "industry_closure.attract"
-- the e2e's events (react events, the AoM button hears them while the
-- development test tools are on; aom_window/window.script.lua)
M.EV_TEST_OPEN = "industry_closure.attract_dialog"
M.EV_TEST_CONFIRM = "industry_closure.attract_confirm"

local said = {}
local function say(kind, msg)
	said[kind] = (said[kind] or 0) + 1
	if said[kind] > 3 then return end
	local f = log and log.message or print
	pcall(f, "[AgeOfMobility] industry_closure: " .. msg)
end

local function base(path)
	local ok, m = pcall(ug_require, path)
	if ok and type(m) == "table" then return m end
	say("load", path .. " not loaded: " .. tostring(m))
	return nil
end

local function windowApi()
	local g = base("::/gui/main/game_react_globals.tl")
	if not g then return nil end
	local ok, w = pcall(function() return g.getDefaultWindowApi() end)
	return ok and w or nil
end

local function recipe()
	local d = base("::/gui/menu/dialog_react_util.tl")
	return d and d.DialogWindow or nil
end

-- makeContent for the reasons: a column of red lines, made when the
-- window renders (vanilla calls it inside its own render, so an error
-- here would fail the GUI's step: logged, and an empty column instead;
-- only when even that cannot be made, nil. Vanilla inserts what this
-- returns at the head of its children as it is (dialog_react_util.tl
-- 47-49) and adds the buttons' row after it, so a nil leaves a hole at
-- the head and the text and the buttons might not show; a failed
-- TextView may still leave a BoxLayout that can be made). Each line carries the
-- dialog's own class beside the map tooltip's red (dialog.css.lua: the
-- text's width and wrap, padding, the gap between them); the last one is
-- marked so the gap does not add to the text's own space below it.
local REASON_CLASS = A.CLASSES.bad .. ", aom-attract-reason"
local REASON_LAST = ", aom-attract-reason-last"
local function reasonLines(b, reasons)
	return function()
		local ok, node = pcall(function()
			local children = {}
			for i, r in ipairs(reasons) do
				children[#children + 1] = b.TextView{ meta = { class = REASON_CLASS .. (i == #reasons and REASON_LAST or "") }, text = r }
			end
			return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = children }
		end)
		if ok then return node end
		say("reasons", "reason lines not made: " .. tostring(node))
		local okE, empty = pcall(function() return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = {} } end)
		return okE and empty or nil
	end
end

-- the dialog shown: { town, tag, ok, text, reasons, confirm }; nil once closed. latest:
-- the one opened last, still pressable after its close (vanilla's
-- button calls onClose first, then the choice's onClick), once.
local current, latest = nil, nil

-- the quote for town and type from the GUI script (main thread), nil when
-- it does not answer (the feature off, the map editor)
function M.ask(town, tag)
	local ok, q = pcall(api.gui.fireGuiScriptEvent, M.UI_ID, M.EV_QUOTE, { town = town, type = tag })
	if not ok then
		say("quote", M.EV_QUOTE .. " failed: " .. tostring(q))
		return nil
	end
	return type(q) == "table" and q or nil
end

-- the request to the game script, a command from a join (as the cards
-- send theirs); the game script checks everything again
function M.send(react, town, tag)
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", M.UI_ID, M.EV_ATTRACT, { town = town, type = tag }))
		end)
		if not ok then say("send", M.EV_ATTRACT .. " not sent: " .. tostring(err)) end
	end, M.EV_ATTRACT)
end

function M.close()
	current = nil
	local w, r = windowApi(), recipe()
	if w and r then pcall(w.removeAllWindows, r) end
end

-- Opens the dialog for quote q (a town's, the GUI script's quote_tool);
-- done() runs after the request is sent (the tool leaves). True when the
-- window went up.
function M.open(react, q, done)
	local d = A.dialog(q)
	if not d then return false end
	local w, r = windowApi(), recipe()
	if not w or not r then
		say("open", "no window container or dialog window: no confirmation")
		return false
	end
	local town, tag = q.entity, q.tag
	local me = { town = town, tag = tag, ok = d.okEnabled, text = d.text, reasons = d.reasons }
	-- the reason lines, only when it cannot be pressed (one that can is
	-- shown as before)
	local b = d.reasons and base("::/gui/main/builtin.lua") or nil
	local makeContent = b and reasonLines(b, d.reasons) or nil
	me.confirm = function()
		if latest ~= me or me.sent or not me.ok then return false end
		me.sent = true
		if current == me then current = nil end
		M.send(react, town, tag)
		if type(done) == "function" then pcall(done) end
		return true
	end
	local ok, err = pcall(function()
		-- the one before goes (another town clicked while it was open)
		w.removeAllWindows(r)
		w.addSingletonWindow(r, {
			x = 0.5, y = 0.5,
			windowTitle = d.title,
			displayText = d.text,
			makeContent = makeContent,
			-- the window's own close (a click outside it, Esc): as Cancel
			onClose = function()
				if current == me then current = nil end
				pcall(w.removeAllWindows, r)
			end,
			choices = {
				{ text = d.okText, enabled = d.okEnabled, tooltip = d.okTip, onClick = function() me.confirm() end },
				{ text = d.cancelText, isSecondary = true },
			},
			-- Esc presses Cancel
			onBackChoiceIndex = 2,
		})
	end)
	if not ok then
		say("open", "dialog not shown: " .. tostring(err))
		return false
	end
	current, latest = me, me
	return true
end

-- what is shown: { town, tag, ok, text, reasons } or nil (the tests, the
-- test event); reasons: the red lines, nil when it can be pressed
function M.shown()
	if not current then return nil end
	local reasons = nil
	if current.reasons then
		reasons = {}
		for i, r in ipairs(current.reasons) do reasons[i] = r end
	end
	return { town = current.town, tag = current.tag, ok = current.ok, text = current.text, reasons = reasons }
end

-- the attracting button pressed (the test event): false when no dialog is
-- open or its button is greyed
function M.confirm()
	local c = current
	if not c or not c.ok then return false end
	local w, r = windowApi(), recipe()
	if w and r then pcall(w.removeAllWindows, r) end
	return c.confirm()
end

-- the e2e's open: p = { town, tag } (tag: the type's placement tag, as
-- the tool's items carry it); a log line says what was shown, the red
-- lines above the text when greyed
function M.testOpen(react, p)
	p = type(p) == "table" and p or {}
	local town, tag = tonumber(p.town), type(p.tag) == "string" and p.tag or nil
	local q = town and tag and M.ask(town, tag) or nil
	local ok = q ~= nil and M.open(react, q, nil)
	local s = ok and M.shown() or nil
	pcall(log and log.message or print, string.format("[AgeOfMobility] industry_closure: test dialog %s for %s near %s: %s",
		ok and "shown" or "not shown", tostring(tag), tostring(town), s and (s.ok and "can attract" or "greyed: " .. table.concat(s.reasons or {}, " / ")) or "no quote"))
	return ok
end

-- the e2e's press of the attracting button
function M.testConfirm()
	local ok = M.confirm()
	pcall(log and log.message or print, "[AgeOfMobility] industry_closure: test confirm " .. (ok and "sent" or "refused (no dialog, or its button greyed)"))
	return ok
end

function M._reset() current, latest = nil, nil; said = {} end

return M
