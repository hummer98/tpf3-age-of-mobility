-- The petition's window laid out (petition.lua view): the era popup's
-- window and the extra edition's paper (era_popup.css.lua, paper.css.lua),
-- under them the two choices side by side, what each brings under its
-- button. builtin is passed in (a recorder in the tests); pure. The sizes
-- are petition.css.lua's aom-pt-* classes.
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
local paper = require "hummer_age_of_mobility::/features/aom_window/paper_ui.lua"

local M = {}

local function words(b, s, class, scale)
	return b.TextView{ meta = { class = class .. ", font-scale-" .. scale }, text = tostring(s or "") }
end

local function box(b, class, children, orientation)
	return b.Component{ meta = { class = class }, layout = b.BoxLayout{ orientation = b.type.Orientation[orientation or "Vertical"], children = children } }
end

-- a choice: its button, why it cannot be pressed, what it brings
local function choice(b, c, class, onClick)
	local off = c.enabled == false
	local out = { b.Button{
		-- (greyed as base's primary button; with no choice of colour the
		-- window's own, the era popup's)
		meta = { class = off and "primary, aom-pt-poor" or "aom-era-close, aom-pt-button", enabled = not off },
		content = b.TextView{ meta = { class = "font-scale-body" }, text = tostring(c.text or "") },
		onClick = function() if not off then onClick() end end,
	} }
	if c.why then out[#out + 1] = words(b, c.why, "aom-pt-why", "annotation") end
	if c.note then out[#out + 1] = words(b, c.note, "aom-pt-note", "annotation") end
	return box(b, class, out)
end

-- What is needed, seen before the choices: a title and each cargo's icon
-- with its name and figure (an offer's, expo/papers.lua; the petition has none)
local function needed(b, m)
	local cells = {}
	for i, c in ipairs(m.list) do
		local parts = {}
		if c.icon then parts[1] = b.ImageView{ meta = { class = "aom-pt-cargo-icon" }, path = c.icon } end
		parts[#parts + 1] = words(b, c.text, c.icon and "aom-pt-cargo-text" or "aom-pt-cargo-bare", "body")
		cells[i] = box(b, "aom-pt-cargo", parts, "Horizontal")
	end
	return box(b, "aom-pt-materials", { words(b, m.title, "aom-pt-title", "headline"), box(b, "aom-pt-cargos", cells, "Horizontal") })
end

-- p: petition.lua view, nil before the first read; cb: { onKeep, onForce }
function M.content(b, p, cb)
	if type(p) ~= "table" then return box(b, "aom-pt-page", {}) end
	local foot = { box(b, p.later and "aom-pt-choices" or "aom-pt-choices, aom-pt-last", {
		choice(b, p.keep, "aom-pt-choice", cb.onKeep),
		choice(b, p.force, "aom-pt-choice, aom-pt-second", cb.onForce),
	}, "Horizontal") }
	if p.later then foot[2] = words(b, p.later, "aom-pt-later", "annotation") end
	local page = { paper.petition(b, p), words(b, p.body, "aom-pt-body", "body") }
	if p.materials then page[3] = needed(b, p.materials) end
	return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = {
		box(b, "aom-era-head", { logo.badge(b, "aom-era-badge"), words(b, p.sub, "aom-pt-heading", "title-4") }, "Horizontal"),
		box(b, "aom-pt-page", page),
		b.Component{ meta = { class = "aom-era-sep" } },
		box(b, "aom-pt-page", foot),
	} }
end

return M
