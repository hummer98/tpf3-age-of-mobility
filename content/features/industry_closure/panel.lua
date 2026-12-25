-- The body of the closure card (industry window), from a quote the GUI
-- script made (industry_closure gui.handleEvent). builtin is passed in (the game's builtin.lua, a
-- recorder in the tests), so the cards are testable without react. Pure:
-- no game API, no state; panel.script.lua keeps the step, calls back and
-- puts the body in base's ContentCard under the heading with the AoM tag
-- (aom_window/logo.lua withHeading), as the other AoM cards are.
--
-- The look is the UI design's tone A (vanilla's, D-20261117-12; the
-- design draft's "閉鎖"; the notes on vanilla's UI ch. 10): body
-- text font-scale-body, notes font-scale-annotation, the paying button
-- primary with the cost first, the others secondary; a button that cannot
-- be pressed greyed, every reason why in its tooltip (card_ui.why).
--
-- q: nil (the feature is off, or nothing was read): no card at all.
-- sel.step: "idle", "confirm" (asked once more), "sent"; sel.result: the
-- answer of "see result". The attraction's card (town window) gave way to
-- the perks tool (attract_tool.lua, D-20261118-11).
local M = {}

local cardUi = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

-- {1}, {2}, ... in s replaced by the arguments
function M.fill(s, ...)
	local args = { ... }
	return (tostring(s or ""):gsub("{(%d+)}", function(i)
		local v = args[tonumber(i)]
		return v ~= nil and tostring(v) or ""
	end))
end

local function text(b, s, class)
	return b.TextView{ meta = { class = class or "font-scale-body" }, text = tostring(s or "") }
end

-- kind: "primary" (it pays) or "secondary" (base's default.css.lua).
-- PAY: the paying button, the card's width wide (panel.css.lua; UI
-- design 05, 2026-11-17)
-- reasons: why it cannot be pressed (card_ui.why: greyed, every reason
-- in its tooltip, D-20261117-45); none or nil: it can. A greyed one keeps
-- its tooltip and a press of it does nothing (card_ui.button)
local function button(b, label, onClick, enabled, kind, reasons)
	local why = cardUi.why(reasons)
	return cardUi.button(b, { class = kind or "secondary", text = label,
		enabled = enabled ~= false and why == nil, why = why, onClick = onClick })
end

local PAY = "primary, aom-pay-button"

local function row(b, children, class)
	return b.BoxLayout{ meta = class and { class = class } or nil, orientation = b.type.Orientation.Horizontal, children = children }
end

local function body(b, children)
	return b.Component{
		meta = { class = "aom-closure-body" },
		layout = b.BoxLayout{ meta = { class = "aom-closure-lines" }, orientation = b.type.Orientation.Vertical, children = children },
	}
end

-- a label of the quote; the key itself when the quote has none (an odd
-- answer must not break the card)
local function tr(q, key)
	local t = type(q) == "table" and type(q.t) == "table" and q.t or nil
	return t and t[key] or key
end

-- the card's heading (logo.lua withHeading draws it)
function M.closureTitle(q) return tr(q, "close_title") end

local function sentRows(b, q, sel, cb, out, sentKey)
	out[#out + 1] = text(b, tr(q, sentKey))
	if sel.result then out[#out + 1] = text(b, sel.result) end
	out[#out + 1] = button(b, tr(q, "result"), cb.onResult)
end

-- the money short, with how much when the quote says (q.shortText)
local function poorReason(q)
	if q.enough then return nil end
	return M.fill(tr(q, "poor"), q.shortText or q.costText)
end

-- the industry window's card
function M.closure(b, q, sel, cb)
	if type(q) ~= "table" then return nil end
	sel = sel or {}
	cb = cb or {}
	local out = {}
	if sel.step == "sent" then
		sentRows(b, q, sel, cb, out, "close_sent")
		return body(b, out)
	end
	if not q.ok then
		-- why it cannot be closed: a state the player cannot change by an
		-- action, grey (aom-note)
		out[#out + 1] = text(b, q.why or tr(q, "not_closable"), "font-scale-body, aom-note")
		return body(b, out)
	end
	local label = M.fill(tr(q, "close_button"), q.costText)
	if not q.enough or q.upgrading then
		-- greyed, every reason in its tooltip (no warning line, D-20261117-45)
		out[#out + 1] = text(b, tr(q, "close_lead"))
		local reasons = {}
		if q.upgrading then reasons[#reasons + 1] = tr(q, "rebuilding") end
		reasons[#reasons + 1] = poorReason(q)
		out[#out + 1] = button(b, label, cb.onArm, false, PAY, reasons)
		return body(b, out)
	end
	if sel.step == "confirm" then
		out[#out + 1] = text(b, M.fill(tr(q, "close_confirm"), q.name))
		out[#out + 1] = row(b, {
			button(b, label, cb.onConfirm, true, PAY),
			button(b, tr(q, "cancel"), cb.onCancel),
		}, "aom-closure-buttons")
		return body(b, out)
	end
	out[#out + 1] = text(b, tr(q, "close_lead"))
	out[#out + 1] = button(b, label, cb.onArm, true, PAY)
	return body(b, out)
end

return M
