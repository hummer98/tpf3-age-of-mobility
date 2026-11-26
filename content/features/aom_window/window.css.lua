-- The AoM window: fixed width, the page scrolls. The text wraps in the
-- game (textAutoWrap) at the page's inner width.
local ssu = require "::/gui/main/stylesheetutil.lua"

-- The window's size, as base's large windows have it (the vehicle store,
-- line_vehicle_mgmt/vehicle_store.css.lua): Window::Content one fixed
-- size per font setting (!font-small / -medium / -large), 1100 wide (a
-- 1280-unit screen still holds it), 740 / 760 / 800 high. No window can be
-- resized by the player or fitted to the screen (no API for either).
local CONTENT_W = 1100
local CONTENT_H = { small = 740, medium = 760, large = 800 }
-- Window::Content's padding (base's 8), the row of the AoM tag and the
-- tabs in the window's header (the tab indicators' height and a gap), and
-- the page's frame (padding 8 on every side, as base's TabWidget::Content
-- draws it, builtin.css.lua) around the scroll area
local WIN_PAD, TABROW_H, FRAME_PAD = 8, 48, 8
-- the About tab's left and right padding: with the 40 wide tag, the 48 the
-- tag and its gap took beside the tabs (ui.lua windowHeader)
local ABOUT_TAB_PAD = 4
local PAGE_W = CONTENT_W - 2 * WIN_PAD
local SCROLL_W = PAGE_W - 2 * FRAME_PAD
-- the page's frame and the scroll area's height for a font setting: the
-- tall one for the tabs without a footer, the footer under the welcome's
local function pageH(font) return CONTENT_H[font] - 2 * WIN_PAD - TABROW_H end
local function tallH(font) return pageH(font) - 2 * FRAME_PAD end
-- the page inside it: its padding (left, right) and the vertical scroll
-- bar (8, base builtin.css.lua ScrollBar!vertical) leave the text width.
-- A size in UI units, so it scales with the font: at any UI scale the
-- text fills the page (view.lua broke the lines by a character count
-- before, and they filled only 70 % of the page at 1.5x; 2026-11-16).
-- SLACK: a few units spare, so a frame or gap the scroll area may add
-- does not cut the right edge of the text (horizontal scrolling is off)
local PAGE_PAD_L, PAGE_PAD_R, SCROLLBAR, SLACK = 8, 12, 8, 4
local TEXT_W = SCROLL_W - PAGE_PAD_L - PAGE_PAD_R - SCROLLBAR - SLACK
-- the feature descriptions are indented (aom-feature-text margin)
local FEATURE_INDENT = 16
-- the rule hints' note under its check (ui.lua kind "check"): indented
-- under the label, past base's 16 px box and its gap
local CHECK_INDENT = 24
-- the on / off label beside a feature's name
local STATE_W = 80
-- a rule row (ui.lua kind "rule"): the condition's column, the arrow,
-- the result's column (the rest of the text width)
-- The rows sit in a box (aom-rule-box: its padding and 1 px frame), so
-- the columns fill the box's inner width (the UI review A1)
-- condition : result = 3 : 4 of what the arrow leaves (fewer wrapped results)
local RULE_BOX_PAD, RULE_ARROW_W = 10, 28
local RULE_INNER_W = TEXT_W - 2 * RULE_BOX_PAD - 2 - RULE_ARROW_W
local RULE_COND_W = math.floor(RULE_INNER_W * 3 / 7)
local RULE_RES_W = RULE_INNER_W - RULE_COND_W
-- the footer row (the page turning) under a paged tab; the other tabs'
-- scroll area takes its height (aom-scroll-tall, the UI review B5)
-- fixed (min = max): the welcome's footer sits inside the fixed page box
-- (aom-page-box) under a scroll area this much shorter. 80: in the
-- game the row took about 76 (a screenshot of 2026-11-17, intro page 2, at 1.47x),
-- more than the 56 set before (a min = max smaller than what the buttons
-- need does not hold), so the page now leaves it that room
local FOOTER_H = 80
-- a hint: base's info icon (24) and a gap beside the text, in a box
local HINT_PAD, HINT_ICON, HINT_GAP = 10, 24, 8
-- the values of this game: the name's column
local VALUE_NAME_W = 300
-- a table of words (ratings, cultural regions): the first column and the
-- others (two others at most fill the text width)
local WCELL_FIRST_W = 200
local WCELL_W = math.floor((TEXT_W - WCELL_FIRST_W - 3 * 4) / 2)
-- two columns of words: 1 : 2 of the text width (the UI review A4)
local WCELL_THIRD_W = math.floor((TEXT_W - 2 * 4) / 3)
-- the most parts a table's columns are cut into (ui.lua MAX_PARTS)
local MAX_PARTS = 8
local WCELL_TWOTHIRDS_W = TEXT_W - 2 * 4 - WCELL_THIRD_W
-- the least of a section title's heading line beside a long title
local DECOR_MIN = 24
-- the levels table of a measure (ui.lua steptable): fixed columns, the
-- cargo column takes the rest of the text width (each cell's right margin 4)
local ST_LEVEL_W, ST_YEAR_W, ST_TECH_W, ST_EFFECT_W = 70, 56, 180, 130
local ST_CARGO_W = TEXT_W - ST_LEVEL_W - ST_YEAR_W - ST_TECH_W - ST_EFFECT_W - 4 * 4
-- the background paragraphs: at most 860 wide, a long line reads badly
local WHY_W = math.min(TEXT_W, 860)
-- the welcome's banner (view.WELCOME_IMAGE, 2072x710 px): a wide band
-- the text's full width (a narrower picture left wide margins beside
-- it and cut the train's wheels), in the picture's shape.
-- A maximum, not a size: whatever the game draws for an image it cannot
-- load stays inside it, and may take less. 2072 px stay sharp up to 2x
-- UI scale; 355 high leaves the heading in view even with small text
local BANNER_W = TEXT_W
local BANNER_H = math.floor(BANNER_W * 710 / 2072 + 0.5)

-- base colours (gui/main/default_colors.gres), so the off state follows
-- a recoloured UI like base's own; the base theme's values when the
-- repository cannot be read (the tests)
local FALLBACK = {
	NeutralMedium = { 0.5, 0.5, 0.5, 1.0 },
	BaseDarkMedium = { 0.133, 0.157, 0.180, 1.0 },
	BaseMedium = { 0.157, 0.184, 0.212, 1.0 },
	BaseLight = { 0.204, 0.235, 0.271, 1.0 },
	BaseVeryLight = { 0.263, 0.306, 0.349, 1.0 },
	AccentLight = { 0.541, 0.725, 0.945, 1.0 },
	NeutralLight = { 0xb3 / 255, 0xb3 / 255, 0xb3 / 255, 1.0 },
}
-- base's TabWidget page textures (builtin.css.lua TabWidget::Content):
-- the page box keeps the look the page had inside the TabWidget
local TAB_SURFACE = { fileName = "::/gui/builtin/tabwidget/content_none_surface@2x.tga", horizontal = { 0, 14, 16, 30 }, vertical = { 0, 14, 16, 30 } }
local TAB_CONTOUR = { fileName = "::/gui/builtin/tabwidget/content_none_contour@2x.tga", horizontal = { 0, 14, 16, 30 }, vertical = { 0, 14, 16, 30 } }
-- base's card textures (content_card.css.lua): the rule and hint boxes
local CARD_SURFACE = { fileName = "::/gui/entity_window/design/card_surface.tga", horizontal = { 0, 6, 26, 32 }, vertical = { 0, 6, 26, 32 } }
local CARD_CONTOUR = { fileName = "::/gui/entity_window/design/card_contour.tga", horizontal = { 0, 6, 26, 32 }, vertical = { 0, 6, 26, 32 } }
-- the hint box's blue (the UI design's canvas, #2b3e58)
local HINT_BLUE = { 0.169, 0.243, 0.345, 1.0 }
-- the window's own colours, kept over base's white and blue (decision
-- D-20261117-18: "vanilla look" means vanilla where it does not matter):
-- gold section titles, green "on"
local GOLD = { 1.0, 0.85, 0.5, 1.0 }
local GREEN = { 0.45, 0.85, 0.5, 1.0 }
local function baseColors()
	local ok, c = pcall(function()
		return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/default_colors.gres")).data
	end)
	local out = {}
	for k, v in pairs(FALLBACK) do out[k] = (ok and type(c) == "table" and type(c[k]) == "table") and c[k] or v end
	return out
end

-- a text that wraps at width (textAutoWrap needs a width to wrap at;
-- base does the same, e.g. popover_react_util.css.lua !about TextView)
local function wrapping(w, more)
	local t = { size = { w, -1 }, maxSize = { w, -1 }, textAutoWrap = true }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

-- the expected speed chart (ui.lua M.CHART, the tests compare them)
local CHART = { labelGap = 8, gap = 16, W = 500, H = 170, plotH = 112, labelW = 40, labelH = 20, xlabelW = 60, valueW = 96, valueH = 26, mark = 10, swatchW = 28, swatchH = 12, maxPiece = 512 }
-- line colours by region (class names: "_" is not allowed in a CSS class,
-- stylesheetutil matches [%a%d%-]); the other regions' lines are dimmer (and thinner, ui.lua)
local REGION_COLOR = {
	["north-america"] = { 0.40, 0.66, 1.00 },
	europe = { 1.00, 0.66, 0.28 },
	japan = { 0.52, 0.86, 0.45 },
}

-- The rule hint's window (ui.lua ruleHint): a small one, its content this
-- wide (min = max; the height follows the lines). 560 with the padding
-- leaves the lines 536 to wrap in: "Don't show again" and OK stay on one
-- row at the large font and in English (each button about 150 and 80 at
-- most there).
local RH_W, RH_PAD = 560, 12
local RH_TEXT_W = RH_W - 2 * RH_PAD
-- the heading beside the AoM tag (logo.css.lua: 40 wide) and its gap
local RH_BADGE_W, RH_BADGE_GAP = 40, 8

local function fixed(w, h, more)
	local t = { size = { w, h }, minSize = { w, h }, maxSize = { w, h } }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	local colors = baseColors()
	-- the window's class (window.script.lua AoMWindow meta.class), not its
	-- id: base's stylesheetutil reads an id as #[%a%d%-%.]+, so the "_" of
	-- "#hummer_age_of_mobility.aom_window" cut it to "#hummer" and the rule
	-- never matched (2026-11-17: the window stayed right of and below the
	-- centre while the era popup, styled by its class, was centred). No size
	-- (the size is Window::Content's, below); centred: initialX / initialY 0.5 place the anchor
	-- point at the screen's centre, the top left by default; base's
	-- dialogs pair 0.5 with this (popover_react_util.css.lua
	-- Window!popover!dialog), its finance window uses the same gravity
	a("Window!aom-window", { gravity = { 0.5, 0.5 }, anchorPoint = { 0.5, 0.5 } })
	-- square like the layer buttons beside it; the lettering is wide
	-- (2:1), so the padding leaves 30x16 for its 30x15, not base's 24x24
	a("R::AoM_Button ToggleButton!aom-button", {
		size = { 32, 32 }, minSize = { 32, 32 }, maxSize = { 32, 32 },
		padding = { 8, 1, 8, 1 }, margin = { 0, 0, 0, 1 }, gravity = { 0.5, 0.5 },
	})
	-- no colour of its own: base's ToggleButton rules tint it like the layer
	-- icons beside it (builtin.css.lua, lighter / darker when checked)
	a("R::AoM_Button ImageView!aom-button-logo", {
		size = { 30, 15 }, minSize = { 30, 15 }, maxSize = { 30, 15 }, gravity = { 0.5, 0.5 },
	})
	-- One fixed size per font setting (min = max), the medium one also
	-- without a font class: the window is placed by its first size, and a
	-- long tab grew it off the screen (2026-11-16). The page's frame and
	-- scroll area follow, so every tab gives the window one height (the
	-- welcome's footer inside its page, under a shorter scroll area).
	local function sized(prefix, font)
		a(prefix .. "Window!aom-window Window::Content", fixed(CONTENT_W, CONTENT_H[font], { padding = { WIN_PAD, WIN_PAD, WIN_PAD, WIN_PAD } }))
		-- folded by UI Overhaul's minimize (its class on the window): the
		-- content is hidden, so the frame keeps its width and lets go of its
		-- height, as UI Overhaul does for base's fixed windows (minimize.css.lua)
		a(prefix .. "Window!aom-window!uio-window-folded Window::Content", { size = { CONTENT_W, -1 }, minSize = { CONTENT_W, 0 }, maxSize = { CONTENT_W, -1 } })
		a(prefix .. "Window!aom-window !aom-page-box", fixed(PAGE_W, pageH(font), {
			padding = { FRAME_PAD, FRAME_PAD, FRAME_PAD, FRAME_PAD },
			backgroundImage1 = TAB_SURFACE, backgroundColor1 = colors.BaseLight, borderImage = TAB_CONTOUR, borderColor = colors.BaseVeryLight }))
		a(prefix .. "Window!aom-window ScrollArea!aom-scroll-tall", fixed(SCROLL_W, tallH(font)))
		a(prefix .. "Window!aom-window ScrollArea!aom-scroll", fixed(SCROLL_W, tallH(font) - FOOTER_H))
	end
	sized("", "medium")
	for _, font in ipairs({ "small", "medium", "large" }) do sized("!font-" .. font .. " ", font) end
	-- the tab row on top of the content (ui.lua windowHeader): base's
	-- TabWidget showing tabs only (its pages are this window's page box:
	-- no-content, as base's entity windows put a TabWidget first in their
	-- content), the AoM tag the first tab's (About's) indicator
	-- (D-20261118-22). The row must be no wider than with the tag beside
	-- the tabs (40 + 8 to its right): base's indicator pads 18 left and
	-- right (builtin.css.lua TabWidget::Indicator), so the first tab's goes
	-- down to 4 + 4 and the tag keeps no margin of its own (its lettering's
	-- colour in a tab: logo.css.lua)
	a("Window!aom-window !aom-header", { minSize = { -1, TABROW_H }, maxSize = { -1, TABROW_H } })
	a("Window!aom-window !aom-header !aom-logo-badge", { margin = { 0, 0, 0, 0 }, gravity = { 0, 0.5 } })
	a("Window!aom-window TabWidget!aom-tabs TabWidget::IndicatorLayout!north TabWidget::Indicator!first", { padding = { 10, ABOUT_TAB_PAD, 10, ABOUT_TAB_PAD } })
	a("Window!aom-window TabWidget!aom-tabs", { gravity = { 0, 1 } })
	a("Window!aom-window !aom-page", { padding = { 4, PAGE_PAD_R, 8, PAGE_PAD_L } })
	a("Window!aom-window Button!aom-decade", { minSize = { 96, -1 }, margin = { 2, 6, 2, 0 } })
	a("Window!aom-window ImageView!aom-banner", { maxSize = { BANNER_W, BANNER_H }, margin = { 0, 0, 6, 0 }, gravity = { 0.5, 0 } })
	a("Window!aom-window TextView!aom-text", wrapping(TEXT_W, { margin = { 2, 0, 4, 0 } }))
	-- the why paragraphs at the top of a tab: warmer than the rules below
	a("Window!aom-window TextView!aom-why", wrapping(WHY_W, { margin = { 2, 0, 8, 0 }, color = { 0.95, 0.9, 0.75, 1.0 } }))
	-- a section's title laid out as base's title-only ContentCard (ui.lua
	-- sectionTitle; content_card.css.lua card-title / card-title-decor,
	-- which match only inside a ContentCard): headline, its heading line
	-- in the rest of the row, both in the window's gold (D-20261117-18;
	-- base's are white). Wraps at a maximum, not a size, so the line keeps
	-- some room beside a short title
	a("Window!aom-window !aom-section-title", { margin = { 6, 0, 0, 0 } })
	a("Window!aom-window TextView!aom-heading", { margin = { 4, 4, 4, 4 }, padding = { 0, 0, 0, 0 }, textAutoWrap = true, maxSize = { TEXT_W - 2 * 4 - DECOR_MIN, -1 }, color = GOLD })
	a("Window!aom-window ImageView!aom-title-decor", { margin = { 0, 3, 0, 1 }, gravity = { -1, 0.5 }, color = GOLD })
	-- 12 above: a group's title read as one more rule row (the UI review A2)
	a("Window!aom-window TextView!aom-subtitle", wrapping(TEXT_W, { margin = { 12, 0, 6, 0 }, color = { 0.85, 0.9, 1.0, 1.0 } }))
	-- a levels table's heading (ui.lua, a "sub" of steps): no colour, the
	-- body's white, so the fold's light-blue title above it reads as the
	-- level above (guideline 13.1); 20 above, wider than a row's 6 + 6
	-- inside the table before it, so it starts the next table
	a("Window!aom-window TextView!aom-st-group", wrapping(TEXT_W, { margin = { 20, 0, 6, 0 } }))
	-- a group's title as a fold (aom-group-toggle), in the same blue
	a("Window!aom-window Button!aom-group-toggle", { gravity = { -1, 0 }, margin = { 12, 0, 4, 0 }, padding = { 2, 0, 2, 0 } })
	a("Window!aom-window TextView!aom-group-title", { margin = { 0, 0, 0, 8 }, gravity = { 0, 0.5 }, color = { 0.85, 0.9, 1.0, 1.0 } })
	a("Window!aom-window Button!aom-more", { margin = { 2, 0, 6, 0 }, padding = { 2, 4, 2, 4 } })
	-- the fold's row fills its button, left aligned (a spacer at its end)
	a("Window!aom-window Button!aom-group-toggle !aom-more-row", { gravity = { -1, 0.5 } })
	a("Window!aom-window ImageView!aom-more-arrow", { gravity = { 0, 0.5 }, color = colors.AccentLight })
	a("Window!aom-window TextView!aom-more-text", { margin = { 0, 0, 0, 8 }, gravity = { 0, 0.5 }, color = colors.AccentLight })
	a("Window!aom-window TextView!aom-feature-name", wrapping(TEXT_W - STATE_W - 8, { margin = { 8, 8, 0, 0 } }))
	a("Window!aom-window TextView!aom-feature-text", wrapping(TEXT_W - FEATURE_INDENT, { margin = { 0, 0, 4, FEATURE_INDENT } }))
	-- on: the window's green (D-20261117-18); off: base's NeutralMedium
	-- on / off in a column of their own, to the right edge (the UI review B10)
	a("Window!aom-window TextView!aom-on", { minSize = { STATE_W, -1 }, maxSize = { STATE_W, -1 }, textAlignment = { 1, 0 }, margin = { 8, 0, 0, 0 }, color = GREEN })
	a("Window!aom-window TextView!aom-off", { minSize = { STATE_W, -1 }, maxSize = { STATE_W, -1 }, textAlignment = { 1, 0 }, margin = { 8, 0, 0, 0 }, color = colors.NeutralMedium })
	a("Window!aom-window TextView!aom-cell-first", { minSize = { 200, -1 }, maxSize = { 200, -1 }, margin = { 1, 4, 1, 0 } })
	a("Window!aom-window TextView!aom-cell", { minSize = { 140, -1 }, maxSize = { 140, -1 }, margin = { 1, 4, 1, 0 } })
	a("Window!aom-window TextView!aom-cell-header", { color = { 0.75, 0.75, 0.75, 1.0 } })
	-- a rule: condition, arrow, result side by side, each wrapping in its
	-- column (the UI design's "condition -> result" rows)
	-- a group's rows in one box on base's card ground, a line between rows
	-- (the UI review A1: BaseMedium, a 1 px BaseVeryLight frame, round corners)
	a("Window!aom-window !aom-rule-box", { gravity = { -1, 0 }, margin = { 2, 0, 6, 0 }, padding = { 0, RULE_BOX_PAD, 0, RULE_BOX_PAD },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = colors.BaseMedium, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	a("Window!aom-window !aom-rule-sep", { gravity = { -1, 0 }, minSize = { -1, 1 }, maxSize = { -1, 1 }, size = { -1, 1 }, backgroundColor = colors.BaseVeryLight })
	a("Window!aom-window TextView!aom-rule-cond", wrapping(RULE_COND_W, { margin = { 6, 0, 6, 0 } }))
	a("Window!aom-window TextView!aom-rule-arrow", { minSize = { RULE_ARROW_W, -1 }, maxSize = { RULE_ARROW_W, -1 }, margin = { 6, 0, 6, 0 }, textAlignment = { 0.5, 0 }, color = { 0.7, 0.7, 0.7, 1.0 } })
	-- cargo chips: the icon (24) and the name 4 apart, 12 between chips,
	-- 4 between lines; a dimmed chip's icon at 0.25, its name grey
	-- (as wide as a rule's result at most; 6 above, 2 + the last line's 4 below)
	a("Window!aom-window !aom-chips", { maxSize = { RULE_RES_W, -1 }, margin = { 6, 0, 2, 0 } })
	a("Window!aom-window !aom-chip", { margin = { 0, 12, 4, 0 } })
	a("Window!aom-window ImageView!aom-chip-icon", fixed(24, 24, { gravity = { 0, 0.5 } }))
	a("Window!aom-window ImageView!aom-chip-dim", { color = { 1.0, 1.0, 1.0, 0.25 } })
	a("Window!aom-window TextView!aom-chip-name", { margin = { 0, 0, 0, 4 }, gravity = { 0, 0.5 }, color = { 1.0, 1.0, 1.0, 1.0 } })
	a("Window!aom-window TextView!aom-chip-name-dim", { margin = { 0, 0, 0, 4 }, gravity = { 0, 0.5 }, color = { 0.702, 0.702, 0.702, 1.0 } })
	-- the levels table: level 70, year 56, technology 180, cargo the rest,
	-- effect 130 on the right (the header "Pollution, noise" / 「公害・騒音」 fits whole)
	a("Window!aom-window TextView!aom-st-level", fixed(ST_LEVEL_W, -1, { margin = { 6, 4, 6, 0 } }))
	a("Window!aom-window TextView!aom-st-year", fixed(ST_YEAR_W, -1, { margin = { 6, 4, 6, 0 } }))
	a("Window!aom-window TextView!aom-st-tech", wrapping(ST_TECH_W, { margin = { 6, 4, 6, 0 } }))
	a("Window!aom-window TextView!aom-st-cargo", wrapping(ST_CARGO_W, { margin = { 6, 4, 6, 0 } }))
	-- the other candidates under a chip (a step that chooses its cargo),
	-- the cell's width, grey as aom-small
	a("Window!aom-window TextView!aom-st-alt", wrapping(ST_CARGO_W, { margin = { 0, 4, 6, 0 }, color = { 0.75, 0.75, 0.75, 1.0 } }))
	a("Window!aom-window !aom-st-cargo-cell", { minSize = { ST_CARGO_W, -1 }, maxSize = { ST_CARGO_W, -1 }, margin = { 0, 4, 0, 0 } })
	a("Window!aom-window TextView!aom-st-effect", fixed(ST_EFFECT_W, -1, { margin = { 6, 0, 6, 0 }, textAlignment = { 1, 0 } }))
	a("Window!aom-window TextView!aom-rule-res", wrapping(RULE_RES_W, { margin = { 6, 0, 6, 0 } }))
	-- a hint: base's info icon in a blue box (the UI review 14)
	a("Window!aom-window !aom-hint-box", { gravity = { -1, 0 }, margin = { 2, 0, 4, 0 }, padding = { 6, HINT_PAD, 6, HINT_PAD },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = HINT_BLUE, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	-- base's info hint: the outline as the picture, the filled circle as
	-- its ground in the colour (content_card.tl / .css.lua info-hint-icon)
	a("Window!aom-window ImageView!aom-hint-icon", fixed(HINT_ICON, HINT_ICON, { gravity = { 0, 0 },
		backgroundImage1 = { fileName = "::/gui/entity_window/design/symbol_info.tga" }, backgroundColor1 = colors.AccentLight }))
	a("Window!aom-window TextView!aom-hint", wrapping(TEXT_W - 2 * HINT_PAD - 2 - HINT_ICON - HINT_GAP, { margin = { 2, 0, 0, HINT_GAP } }))
	-- table rows on base's alternating ground (statistics window)
	-- as wide as the text (not the page: filling it ran 12 past the other
	-- rows' right edge, the UI review 29)
	a("Window!aom-window !aom-stripe-odd", { minSize = { TEXT_W, -1 }, maxSize = { TEXT_W, -1 }, backgroundColor = colors.BaseLight })
	a("Window!aom-window !aom-stripe-even", { minSize = { TEXT_W, -1 }, maxSize = { TEXT_W, -1 }, backgroundColor = colors.BaseMedium })
	-- a gap between a table and the values right under it (28)
	a("Window!aom-window !aom-gap", { minSize = { -1, 10 }, maxSize = { -1, 10 } })
	-- columns as shares of the text width: aom-w<k>of<n>, k of n parts,
	-- each cell's 4 margin taken out first (28)
	for n = 1, MAX_PARTS do
		local part = (TEXT_W - n * 4) / n
		for k = 1, n do a("Window!aom-window TextView!aom-w" .. k .. "of" .. n, wrapping(math.floor(k * part + (k - 1) * 4), { margin = { 1, 4, 1, 0 } })) end
	end
	-- this game's values: name | value
	a("Window!aom-window TextView!aom-value-name", wrapping(VALUE_NAME_W, { margin = { 1, 4, 1, 0 } }))
	a("Window!aom-window TextView!aom-value", wrapping(TEXT_W - VALUE_NAME_W - 4, { margin = { 1, 0, 1, 0 }, textAlignment = { 1, 0 } }))
	-- a value that runs over a line reads left aligned (ui.lua LONG_VALUE)
	a("Window!aom-window TextView!aom-value-long", wrapping(TEXT_W - VALUE_NAME_W - 4, { margin = { 1, 0, 1, 0 } }))
	-- a table of words: wrapping cells
	a("Window!aom-window TextView!aom-wcell-first", wrapping(WCELL_FIRST_W, { margin = { 1, 4, 1, 0 } }))
	a("Window!aom-window TextView!aom-wcell", wrapping(WCELL_W, { margin = { 1, 4, 1, 0 } }))
	a("Window!aom-window TextView!aom-wcell-third", wrapping(WCELL_THIRD_W, { margin = { 1, 4, 1, 0 } }))
	a("Window!aom-window TextView!aom-wcell-twothirds", wrapping(WCELL_TWOTHIRDS_W, { margin = { 1, 4, 1, 0 } }))
	-- a column of numbers, aligned right (the UI review 16, 21)
	a("Window!aom-window TextView!aom-cell-num", { textAlignment = { 1, 0 } })
	-- a number column centred, clear of its neighbours (the UI review 27:
	-- right aligned, "15 公害 28%" read as one cell; a padding does not hold
	-- on a fixed-size TextView in the game)
	a("Window!aom-window TextView!aom-cell-mid", { textAlignment = { 0.5, 0 } })
	a("Window!aom-window TextView!aom-small", wrapping(TEXT_W, { margin = { 2, 0, 2, 0 }, color = { 0.75, 0.75, 0.75, 1.0 } }))
	-- the same in base's NeutralLight (#b3b3b3): a state the player cannot
	-- change (D-20261117-42), as the cards' aom-note (ui.lua kind "note", grey)
	a("Window!aom-window TextView!aom-small-grey", wrapping(TEXT_W, { margin = { 2, 0, 2, 0 }, color = colors.NeutralLight }))
	-- the footer under the welcome's scroll area (ui.lua M.content): the
	-- page turning; the other tabs have none and a taller scroll area
	-- (aom-scroll-tall), so the window keeps its height. As wide as the
	-- column by gravity, its height fixed (FOOTER_H). On the window's own
	-- ground (the UI review 13: the map showed through), a plain fill as
	-- base's card separators have it (backgroundColor1 tints a picture)
	a("Window!aom-window !aom-footer", { gravity = { -1, 0 }, minSize = { -1, FOOTER_H }, maxSize = { -1, FOOTER_H }, padding = { 6, 8, 8, 8 }, backgroundColor = colors.BaseDarkMedium })
	a("Window!aom-window !aom-spacer", { gravity = { -1, 0.5 } })
	a("Window!aom-window Button!aom-nav", { minSize = { 72, -1 }, gravity = { 0, 0.5 } })
	a("Window!aom-window TextView!aom-page-count", { gravity = { 0, 0.5 }, color = { 0.75, 0.75, 0.75, 1.0 } })
	-- the button text centred in a button wider than it
	a("Window!aom-window Button TextView", { textAlignment = { 0.5, 0.5 } })
	-- the chart: a box of fixed size, pieces sized by class (ui.lua run)
	a("Window!aom-window !aom-ch-box", fixed(CHART.W, CHART.H))
	-- the boxes' first child, as large as the box (ui.lua chartBox)
	a("Window!aom-window !aom-ch-box-fill", fixed(CHART.W, CHART.H))
	a("Window!aom-window !aom-ch-swatch-fill", fixed(CHART.swatchW, CHART.swatchH))
	a("Window!aom-window !aom-ch-swatch", fixed(CHART.swatchW, CHART.swatchH))
	a("Window!aom-window !aom-ch-swatch-band", fixed(CHART.swatchW, CHART.swatchH))
	local p = 1
	while p <= CHART.maxPiece do
		for _, t in ipairs({ 1, 2, 4 }) do
			a("Window!aom-window !aom-ch-h" .. t .. "-" .. p, fixed(p, t))
			a("Window!aom-window !aom-ch-v" .. t .. "-" .. p, fixed(t, p))
		end
		a("Window!aom-window !aom-ch-b-" .. p, fixed(p, CHART.plotH))
		p = p * 2
	end
	a("Window!aom-window !aom-ch-mark", fixed(CHART.mark, CHART.mark))
	for region, c in pairs(REGION_COLOR) do
		a("Window!aom-window !aom-ch-c-" .. region, { backgroundColor = { c[1], c[2], c[3], 1.0 } })
		a("Window!aom-window !aom-ch-c-" .. region .. "-dim", { backgroundColor = { c[1], c[2], c[3], 0.6 } })
		a("Window!aom-window TextView!aom-ch-t-" .. region, { color = { c[1], c[2], c[3], 1.0 } })
	end
	a("Window!aom-window !aom-ch-grid", { backgroundColor = { 1.0, 1.0, 1.0, 0.12 } })
	a("Window!aom-window !aom-ch-axis", { backgroundColor = { 1.0, 1.0, 1.0, 0.45 } })
	a("Window!aom-window !aom-ch-band", { backgroundColor = { 1.0, 0.85, 0.5, 0.16 } })
	-- the labels' sizes: base's font classes (ui.lua place: annotation,
	-- the value headline), not a fontSize of ours
	-- the km/h numbers: a box labelGap short of the plot, right aligned
	-- (no padding: it did not keep the "0" off the grid line, the UI review 30)
	a("Window!aom-window TextView!aom-ch-ylabel", fixed(CHART.labelW - CHART.labelGap, CHART.labelH, { textAlignment = { 1, 0.5 }, color = { 0.75, 0.75, 0.75, 1.0 } }))
	-- the unit above them: their old 4, so "km/h" keeps its room
	a("Window!aom-window TextView!aom-ch-unit", fixed(CHART.labelW, CHART.labelH, { textAlignment = { 1, 0.5 }, color = { 0.75, 0.75, 0.75, 1.0 }, padding = { 0, 4, 0, 0 } }))
	a("Window!aom-window TextView!aom-ch-xlabel", fixed(CHART.xlabelW, CHART.labelH, { textAlignment = { 0.5, 0.5 }, color = { 0.75, 0.75, 0.75, 1.0 } }))
	a("Window!aom-window TextView!aom-ch-value", fixed(CHART.valueW, CHART.valueH, { textAlignment = { 0.5, 0.5 } }))
	a("Window!aom-window TextView!aom-ch-title", { margin = { 8, 0, 2, 0 }, color = { 0.85, 0.9, 1.0, 1.0 } })
	-- the two charts side by side: a column each, a gap between
	a("Window!aom-window !aom-ch-col", { minSize = { CHART.W, -1 }, maxSize = { CHART.W, -1 }, margin = { 0, CHART.gap, 0, 0 } })
	a("Window!aom-window TextView!aom-ch-note", wrapping(CHART.W, { margin = { 2, 0, 2, 0 }, color = { 0.75, 0.75, 0.75, 1.0 } }))
	a("Window!aom-window !aom-ch-legend", { margin = { 4, 14, 2, 0 } })
	a("Window!aom-window TextView!aom-ch-legend-text", { margin = { 0, 0, 0, 6 } })
	a("Window!aom-window Button!aom-fold", { margin = { 6, 0, 4, 0 } })
	-- its words right of the arrow, spaced as the "more" folds' (aom-more-text)
	a("Window!aom-window TextView!aom-fold-text", { margin = { 0, 0, 0, 8 }, gravity = { 0, 0.5 } })
	-- the rule hints' check on the welcome's last page (ui.lua kind
	-- "check") and its line, body white a size smaller (not grey: the
	-- player acts on it)
	a("Window!aom-window !aom-check-row", { margin = { 12, 0, 2, 0 } })
	a("Window!aom-window TextView!aom-check-note", wrapping(TEXT_W - CHECK_INDENT, { margin = { 0, 0, 4, CHECK_INDENT } }))
	-- the rule hint's window (ui.lua ruleHint), centred as the AoM window
	a("Window!aom-rule-hint", { gravity = { 0.5, 0.5 }, anchorPoint = { 0.5, 0.5 } })
	a("Window!aom-rule-hint Window::Content", { size = { RH_W, -1 }, minSize = { RH_W, -1 }, maxSize = { RH_W, -1 }, padding = { RH_PAD, RH_PAD, RH_PAD, RH_PAD } })
	a("Window!aom-rule-hint !aom-rh-head", { margin = { 0, 0, 6, 0 } })
	a("Window!aom-rule-hint !aom-rh-badge", { margin = { 0, RH_BADGE_GAP, 0, 0 }, gravity = { 0, 0.5 } })
	a("Window!aom-rule-hint TextView!aom-rh-heading", wrapping(RH_TEXT_W - RH_BADGE_W - RH_BADGE_GAP, { gravity = { 0, 0.5 }, color = GOLD }))
	a("Window!aom-rule-hint TextView!aom-rh-line", wrapping(RH_TEXT_W, { margin = { 2, 0, 2, 0 } }))
	a("Window!aom-rule-hint !aom-rh-footer", { gravity = { -1, 0 }, margin = { 12, 0, 0, 0 } })
	a("Window!aom-rule-hint !aom-spacer", { gravity = { -1, 0.5 } })
	a("Window!aom-rule-hint Button!aom-rh-never", { gravity = { 0, 0.5 } })
	a("Window!aom-rule-hint Button!aom-rh-ok", { minSize = { 72, -1 }, margin = { 0, 0, 0, 8 }, gravity = { 0, 0.5 } })
	a("Window!aom-rule-hint TextView!aom-rh-button-text", { textAlignment = { 0.5, 0.5 } })
	return result
end
