-- The petition's window (petition_ui.lua): the era popup's window and
-- colours (era_popup.css.lua: its class aom-era-window is on it too, so the
-- ground, the gold frame, the title and the buttons come from there) and
-- the extra edition's paper (paper.css.lua). The sizes are the mock's
-- (the UI design's). Unlike those two it has no fixed height:
-- it has no scroll area, everything on it is in sight.
local ssu = require "::/gui/main/stylesheetutil.lua"

-- era_popup.css.lua's
local GOLD = { 0.93, 0.76, 0.42, 1.0 }
local PAPER = { 0.96, 0.92, 0.82, 1.0 }
local NOTE = { 0.86, 0.80, 0.68, 1.0 }
-- base's (default_colors.gres), used only where that cannot be read
local FALLBACK = {
	Warning = { 0xda / 255, 0xa5 / 255, 0x20 / 255, 1.0 },
	NeutralDark = { 0x4d / 255, 0x4d / 255, 0x4d / 255, 1.0 },
	NeutralVeryDark = { 0x33 / 255, 0x33 / 255, 0x33 / 255, 1.0 },
}

-- the paper with its padding, as wide as the era popup's text; the page's
-- sides; the paper's inside (paper.css.lua INNER)
local W, PAD, INNER = 556, 16, 524
local GAP = 16
local CHOICE_W = (W - GAP) / 2
-- the heading beside the AoM tag (40 wide, 8 between)
local HEADING_W = W - 40 - 8

local function colours()
	local ok, d = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/default_colors.gres")).data end)
	d = ok and type(d) == "table" and d or {}
	local out = {}
	for k, v in pairs(FALLBACK) do out[k] = d[k] or v end
	return out
end

function data()
	local result = {}
	local add = ssu.makeAdder(result)
	local function a(sel, t) add("Window!aom-era-window " .. sel, t) end
	local c = colours()
	local function wrapping(w, color, margin)
		return { size = { w, -1 }, maxSize = { w, -1 }, textAutoWrap = true, color = color, margin = margin }
	end
	a("TextView!aom-pt-heading", wrapping(HEADING_W, GOLD, { 8, PAD, 4, 8 }))
	a("!aom-pt-page", { minSize = { W, -1 }, maxSize = { W, -1 }, padding = { 0, PAD, 0, PAD } })
	-- the paper is as high as what is on it: without a picture lower
	a("!aom-pt-paper", { minSize = { INNER, -1 }, maxSize = { INNER, -1 } })
	a("TextView!aom-pt-body", wrapping(W, PAPER, { 8, 0, 8, 0 }))
	-- an offer's materials: the title as the extra edition's under its page
	-- (paper.css.lua aom-xt-title); a cargo's icon (24, its texture's own) 8
	-- from its words, 15 between two, as base has an icon with a figure
	a("!aom-pt-materials", { gravity = { 0, 0 }, margin = { 0, 0, 8, 0 } })
	a("TextView!aom-pt-title", { textAutoWrap = true, maxSize = { W, -1 }, margin = { 0, 0, 4, 0 }, color = GOLD, fontWeight = "Bold" })
	a("!aom-pt-cargos", { gravity = { 0, 0 } })
	a("!aom-pt-cargo", { gravity = { 0, 0.5 }, margin = { 0, 15, 0, 0 } })
	a("ImageView!aom-pt-cargo-icon", { size = { 24, 24 }, minSize = { 24, 24 }, maxSize = { 24, 24 }, gravity = { 0, 0.5 } })
	a("TextView!aom-pt-cargo-text", { gravity = { 0, 0.5 }, margin = { 0, 0, 0, 8 }, color = PAPER })
	a("TextView!aom-pt-cargo-bare", { gravity = { 0, 0.5 }, color = PAPER })
	a("!aom-pt-choices", { margin = { 8, 0, 0, 0 } })
	-- (with nothing under them: the last line's room below)
	a("!aom-pt-last", { margin = { 8, 0, 8, 0 } })
	a("!aom-pt-choice", { minSize = { CHOICE_W, -1 }, maxSize = { CHOICE_W, -1 }, gravity = { 0, 0 } })
	a("!aom-pt-second", { margin = { 0, 0, 0, GAP } })
	-- across the column
	a("Button!aom-pt-button", { gravity = { -1, 0 } })
	-- base's greyed primary button (default.css.lua Button!primary:disabled),
	-- said again: the era popup's rules for its buttons would colour its words
	for _, st in ipairs({ "", ":disabled" }) do
		a("Button!aom-pt-poor" .. st, { gravity = { -1, 0 }, backgroundColor1 = c.NeutralDark })
		a("Button!aom-pt-poor" .. st .. " TextView", { color = c.NeutralVeryDark, textAlignment = { 0.5, 0.5 } })
	end
	a("TextView!aom-pt-why", wrapping(CHOICE_W, c.Warning, { 6, 0, 0, 0 }))
	a("TextView!aom-pt-note", wrapping(CHOICE_W, PAPER, { 6, 0, 0, 0 }))
	a("TextView!aom-pt-later", wrapping(W, NOTE, { 10, 0, 8, 0 }))
	return result
end
