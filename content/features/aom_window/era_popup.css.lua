-- The era popup (window.script.lua AoMEraPopup, ui.lua eraPopup): unlike
-- the AoM window, an event card in the middle of the screen, sepia with a
-- gold frame and gold headings, so a new decade does not look like the
-- rules window opening again (the player could not tell them apart,
-- 2026-11-16). This look stays as the popup's own colour (D-20261117-20,
-- over the UI design's plain window: "vanilla look" means vanilla where it
-- does not matter, and the era popup is AoM's own). Window tints base's
-- surface and
-- contour images (backgroundColor1 / borderColor, gui/main/builtin.css.lua).
-- The vehicle lists keep base's collapsible ContentCard's shape
-- (gui/main/content_card.css.lua, whose rules match only inside a
-- ContentCard, R::ContentCard, so their values are given here), in sepia
-- tones: the first rows on the card's ground, the opened ones a step
-- darker, the fold's arrow and words in gold.
-- Narrower than the AoM window; the text wraps in the game (textAutoWrap)
-- at the page's inner width, whatever the UI scale.
local ssu = require "::/gui/main/stylesheetutil.lua"

local GOLD = { 0.93, 0.76, 0.42, 1.0 }
local GOLD_DIM = { 0.93, 0.76, 0.42, 0.55 }
local PAPER = { 0.96, 0.92, 0.82, 1.0 }
-- the window's ground; a list's first rows and its fold button, and its
-- opened rows a step darker (the UI design's canvas 5, D-20261117-20)
-- opaque (05, 2026-11-17: at 0.97 the AoM window showed through), as
-- base's opaque dialogs (Window!dialog: backgroundColor1 alpha 1)
local SEPIA = { 0.20, 0.14, 0.08, 1.0 }
local SEPIA_CARD = { 0.30, 0.22, 0.12, 1.0 }
local SEPIA_DARK = { 0.22, 0.16, 0.09, 1.0 }
-- the small notes (sources, the picture's credit, a list's count): the
-- old dim sepia { 0.7, 0.62, 0.5 } read a little faint in the game
-- (2026-11-17), so a lighter paper tone, still under the text's
local NOTE = { 0.86, 0.80, 0.68, 1.0 }

-- the scroll area, its page's padding (left / right) and the vertical
-- scroll bar (8, base builtin.css.lua) leave the text width
-- The heading sits above it, fixed (ui.lua eraPopup), and takes its
-- height from the scroll area's old 420, so the window keeps its outer
-- size: HEAD_H, the tag's 24 with its margins (8 above, 4 below; one
-- line of title-4 fits it at the usual font size; a two-line heading or a
-- large font makes the window that much taller)
local HEAD_H = 36
-- 560 with the heading (05, 2026-11-17: at 420 the picture left one and a
-- half lines of text in sight); the window then stands about 690 high,
-- inside a 1080-line screen at 1.5x UI scale (720)
local SCROLL_W, SCROLL_H = 600, 560 - HEAD_H
-- (SLACK: a few units spare, as in window.css.lua)
local PAGE_PAD, SCROLLBAR, SLACK = 16, 8, 4
local TEXT_W = SCROLL_W - 2 * PAGE_PAD - SCROLLBAR - SLACK
-- the heading after the AoM tag (logo.css.lua: 40 wide) and a gap, with
-- the page's side margins; outside the scroll area, so no scroll bar to
-- leave room for (as before ui-window)
local BADGE_W, BADGE_GAP = 40, 8
local HEADING_W = SCROLL_W - 2 * PAGE_PAD - BADGE_W - BADGE_GAP
-- a vehicle list's card: base's card padding (card-formatting { 6, 10,
-- 6, 10 }) and frame, a row's icon (24, base's mission end window) and
-- the gap to its text (8)
local CARD_PAD_V, CARD_PAD_H, CARD_FRAME = 6, 10, 1
local ICON, ICON_GAP = 24, 8
local ROW_TEXT_W = TEXT_W - 2 * CARD_PAD_H - 2 * CARD_FRAME - ICON - ICON_GAP
-- beside a section's title: its count and the least of its heading line
local TITLE_ROOM = 80
-- the picture's frame: the text's width (the UI design: the picture as wide
-- as the text, its credit's right edge on the text's), in the era art's
-- shape (720 x 405, 16:9). A maximum only let AutoFit draw it narrower and
-- at the left, under a credit aligned to the right (2026-11-17)
local IMAGE_W = TEXT_W
local IMAGE_H = math.floor(TEXT_W * 9 / 16 + 0.5)
-- base's card textures (content_card.css.lua)
local CARD_SURFACE = { fileName = "::/gui/entity_window/design/card_surface.tga", horizontal = { 0, 6, 26, 32 }, vertical = { 0, 6, 26, 32 } }
local CARD_CONTOUR = { fileName = "::/gui/entity_window/design/card_contour.tga", horizontal = { 0, 6, 26, 32 }, vertical = { 0, 6, 26, 32 } }

local function wrapping(w, more)
	local t = { size = { w, -1 }, maxSize = { w, -1 }, textAutoWrap = true }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

local function fixed(w, h, more)
	local t = { size = { w, h }, minSize = { w, h }, maxSize = { w, h } }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	-- centred on the screen: initialX / initialY 0.5 place the window's
	-- anchor point there, its top left by default (2026-11-17: the popup
	-- stood right of and below the centre); base's dialogs pair 0.5 with
	-- this anchor (popover_react_util.css.lua Window!popover!dialog)
	a("Window!aom-era-window", { backgroundColor1 = SEPIA, borderColor = GOLD, gravity = { 0.5, 0.5 }, anchorPoint = { 0.5, 0.5 } })
	a("Window!aom-era-window Window::Title", { color = GOLD })
	-- No square ground of our own under the content or the title bar: one
	-- covered the window's gold frame and round corners below the title
	-- (design review, 2026-11-17). The window's own ground is opaque at alpha 1:
	-- base's dialogs are drawn opaque the same way (popover_react_util.css.lua
	-- Window!dialog backgroundColor1 = BaseDarkMedium, on the same
	-- surface_simple.tga as a no-close-button window, builtin.css.lua).
	-- a thin gold line under the scroll area, 8 above the button (the
	-- footer's padding), the page's side margins
	a("Window!aom-era-window !aom-era-sep", { gravity = { -1, 0 }, size = { -1, 1 }, minSize = { -1, 1 }, maxSize = { -1, 1 }, margin = { 0, PAGE_PAD, 0, PAGE_PAD }, backgroundColor = GOLD_DIM })
	-- the scroll bar's handle in dim gold, so more below can be seen
	a("Window!aom-era-window ScrollBar::Handle", { backgroundColor1 = GOLD_DIM })
	-- one fixed size (min = max): the popup is placed by its first size and
	-- grew down off the screen with a long decade (2026-11-16)
	a("Window!aom-era-window ScrollArea!aom-era-scroll", fixed(SCROLL_W, SCROLL_H))
	a("Window!aom-era-window !aom-era-page", { padding = { 0, PAGE_PAD, 8, PAGE_PAD } })
	a("Window!aom-era-window ImageView!aom-era-image", fixed(IMAGE_W, IMAGE_H, { margin = { 0, 0, 2, 0 } }))
	-- the picture's credit: one small line at its right (it wraps when
	-- long), always shown: for a CC BY / BY-SA photo it is the required
	-- attribution (D-20261117-11)
	a("Window!aom-era-window TextView!aom-era-credit", wrapping(TEXT_W, { margin = { 0, 0, 8, 0 }, color = NOTE, textAlignment = { 1, 0 } }))
	-- the tag at the heading's first line (top), not at its middle
	a("Window!aom-era-window !aom-era-badge", { margin = { 8, 0, 4, PAGE_PAD }, gravity = { 0, 0 } })
	-- the heading: font-scale-title-4 (base's notification titles), gold
	a("Window!aom-era-window TextView!aom-era-heading", wrapping(HEADING_W, { margin = { 8, PAGE_PAD, 4, BADGE_GAP }, color = GOLD }))
	a("Window!aom-era-window TextView!aom-era-text", wrapping(TEXT_W, { margin = { 1, 0, 3, 0 }, color = PAPER }))
	a("Window!aom-era-window TextView!aom-era-item", { margin = { 0, 0, 8, 0 } })
	-- a section's title row (ui.lua sectionTitle): base's card-title
	-- margins, its heading line taking the rest of the row, both gold
	a("Window!aom-era-window !aom-era-title", { margin = { 8, 0, 0, 0 } })
	-- (wraps at a maximum, not a size: the count and the line keep their
	-- room beside a short title)
	a("Window!aom-era-window TextView!aom-era-label", { margin = { 4, 4, 4, 4 }, padding = { 0, 0, 0, 0 }, textAutoWrap = true, maxSize = { TEXT_W - 2 * 4 - TITLE_ROOM, -1 }, color = GOLD })
	a("Window!aom-era-window TextView!aom-era-count", { margin = { 4, 4, 4, 4 }, gravity = { 0, 0.5 }, color = NOTE })
	a("Window!aom-era-window ImageView!aom-title-decor", { margin = { 0, 3, 0, 1 }, gravity = { -1, 0.5 }, color = GOLD_DIM })
	-- the vehicle list: base's collapsible card's shape and textures, the
	-- first rows on the card's sepia, the opened ones a step darker, framed
	-- in dim gold
	a("Window!aom-era-window !aom-era-card", { gravity = { -1, 0 }, margin = { 0, 0, 4, 0 },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = SEPIA_DARK, borderImage = CARD_CONTOUR, borderColor = GOLD_DIM })
	a("Window!aom-era-window !aom-era-card-permanent", { gravity = { -1, 0 }, padding = { CARD_PAD_V, CARD_PAD_H, CARD_PAD_V, CARD_PAD_H },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = SEPIA_CARD })
	a("Window!aom-era-window !aom-era-card-collapsible", { gravity = { -1, 0 }, padding = { CARD_PAD_V, CARD_PAD_H, CARD_PAD_V, CARD_PAD_H } })
	-- a row: 8 between rows (base's mission end list: innerSpacing 8)
	a("Window!aom-era-window !aom-era-row", { margin = { 4, 0, 4, 0 } })
	a("Window!aom-era-window ImageView!aom-era-kind", fixed(ICON, ICON, { gravity = { 0, 0.5 }, color = PAPER }))
	a("Window!aom-era-window !aom-era-kind-ghost", fixed(ICON, ICON))
	a("Window!aom-era-window TextView!aom-era-row-text", wrapping(ROW_TEXT_W, { margin = { 2, 0, 0, ICON_GAP }, color = PAPER }))
	-- the fold button across the card's foot, on the first rows' ground
	-- (so a folded card shows no darker band under them); its arrow and
	-- words gold, as the old "show more" button's frame; the mouse brightens
	-- the ground as that button's hover did (base's blue would not suit)
	a("Window!aom-era-window Button!aom-era-toggle", { gravity = { -1, 0 }, padding = { 2, 0, 4, 0 }, backgroundColor1 = SEPIA_CARD })
	a("Window!aom-era-window Button!aom-era-toggle:hover", { backgroundColor1 = { 0.38, 0.28, 0.15, 1.0 } })
	-- (the frame too: base's Button:active turns it blue, builtin.css.lua)
	a("Window!aom-era-window Button!aom-era-toggle:active", { backgroundColor1 = { 0.22, 0.16, 0.09, 1.0 }, borderColor = GOLD_DIM })
	a("Window!aom-era-window !aom-era-toggle-row", { gravity = { -1, 0 } })
	a("Window!aom-era-window ImageView!aom-era-arrow", { gravity = { 0.5, 0.5 }, color = GOLD })
	a("Window!aom-era-window TextView!aom-era-toggle-text", { margin = { 0, 0, 0, 8 }, gravity = { 0, 0.5 }, color = GOLD })
	a("Window!aom-era-window !aom-spacer", { gravity = { -1, 0.5 } })
	a("Window!aom-era-window TextView!aom-era-sources-label", { margin = { 12, 0, 2, 0 }, color = NOTE })
	a("Window!aom-era-window TextView!aom-era-small", wrapping(TEXT_W, { margin = { 1, 0, 1, 0 }, color = NOTE }))
	-- the one button centred under the scroll area (spacers both sides),
	-- framed in gold on a warm fill as before ui-window (base's primary
	-- blue would not suit the sepia card); hover and press its own too
	a("Window!aom-era-window !aom-era-footer", { gravity = { -1, 0 }, padding = { 8, 8, 8, 8 } })
	a("Window!aom-era-window Button!aom-era-close", { minSize = { 200, -1 }, borderColor = GOLD, backgroundColor1 = { 0.42, 0.30, 0.14, 1.0 } })
	a("Window!aom-era-window Button!aom-era-close:hover", { borderColor = { 1.0, 0.88, 0.6, 1.0 }, backgroundColor1 = { 0.52, 0.38, 0.18, 1.0 } })
	a("Window!aom-era-window Button!aom-era-close:active", { backgroundColor1 = { 0.32, 0.23, 0.11, 1.0 }, borderColor = GOLD })
	a("Window!aom-era-window Button TextView", { color = PAPER, textAlignment = { 0.5, 0.5 } })
	return result
end
