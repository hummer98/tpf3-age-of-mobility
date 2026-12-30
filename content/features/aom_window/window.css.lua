-- The AoM window: fixed width, the page scrolls. The text wraps in the
-- game (textAutoWrap) at the page's inner width.
local ssu = require "::/gui/main/stylesheetutil.lua"

-- The window's size, as base's large windows have it (the vehicle store,
-- line_vehicle_mgmt/vehicle_store.css.lua): Window::Content one fixed
-- size per font setting (!font-small / -medium / -large), 1100 wide (a
-- 1280-unit screen still holds it), 740 / 760 / 800 high. No window can be
-- resized by the player or fitted to the screen (no API for either).
-- 1240 since the statistics tab (D-20261215-11, replacing D-20261117-47's
-- 1100): its two columns of tables side by side under a full-width card; a
-- 1280-unit screen still holds it.
-- Only that tab uses the width: the others keep the column they had in
-- the 1100 window (COLUMN_W), left, the rest of the page empty (as the
-- agreed mock has it), so their text, tables and banner stay as they were.
local CONTENT_W = 1240
local COLUMN_W = 1100
local CONTENT_H = { small = 740, medium = 760, large = 800 }
-- Window::Content's padding (base's 8), the row of the AoM tag and the
-- tabs in the window's header (the tab indicators' height and a gap), and
-- the page's frame (padding 8 on every side, as base's TabWidget::Content
-- draws it, builtin.css.lua) around the scroll area
local WIN_PAD, TABROW_H, FRAME_PAD = 8, 48, 8
-- the About tab's left and right padding: with the 40 wide tag, the 48 the
-- tag and its gap took beside the tabs (ui.lua windowHeader)
local ABOUT_TAB_PAD = 4
-- the page's frame and the scroll area take the window's width (the
-- scroll bar at the window's right edge)
local PAGE_W = CONTENT_W - 2 * WIN_PAD
local SCROLL_W = PAGE_W - 2 * FRAME_PAD
-- the scroll area the other tabs' widths come from: the one of the 1100 window
local COLUMN_SCROLL_W = COLUMN_W - 2 * WIN_PAD - 2 * FRAME_PAD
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
local TEXT_W = COLUMN_SCROLL_W - PAGE_PAD_L - PAGE_PAD_R - SCROLLBAR - SLACK
-- The page in the scroll area (aom-page; its padding inside): as wide as
-- the column of the 1100 window, left, for every tab but statistics, so
-- what fills its width (the rule and hint boxes) or is centred in it (the
-- welcome's banner) stays where it was; the statistics tab's page
-- (aom-page-wide) as wide as the scroll area
local COLUMN_PAGE_W = COLUMN_SCROLL_W - SCROLLBAR
local WIDE_PAGE_W = SCROLL_W - SCROLLBAR
-- the statistics tab's width for its tables (as TEXT_W of the wide page)
local STATS_W = WIDE_PAGE_W - PAGE_PAD_L - PAGE_PAD_R - SLACK
-- The statistics tab (stats_ui.lua; the mock of D-20261225-02): a card the
-- full width with the figures at a glance, table 1 beside table 2, table
-- 3's two lists beside each other. Each table a card of base's ground, its
-- rows striped across it (ST.ROW_PAD inside, a 1 frame around); every cell
-- a fixed width and a ST.CELL_GAP right margin, the names wrapping. The
-- number columns hold an amount and its header at the large font in every
-- language (worked out from the texts and the font's advance widths,
-- 2026-12-25)
-- (one table: data() holds no more upvalues than Lua allows)
local ST = { GAP = 8, ROW_PAD = 8, CELL_GAP = 6, FRAME = 1 }
local function statInner(w) return w - 2 * ST.FRAME - 2 * ST.ROW_PAD end
ST.inner = statInner
ST.COLUMN_PAGE_W, ST.WIDE_PAGE_W, ST.STATS_W, ST.COLUMN_SCROLL_W = COLUMN_PAGE_W, WIDE_PAGE_W, STATS_W, COLUMN_SCROLL_W
-- The two columns (l, r), halves; and tables 1 and 2 when table 1 has the
-- subsidy column (a carrier has a subsidy: the public transport subsidy
-- on): a fourth amount needs a wider table 1 (wide), and table 2 (narrow)
-- has names that can wrap
ST.HALF_W, ST.WIDE_W = math.floor((STATS_W - ST.GAP) / 2), 688
ST.SPLIT = { l = ST.HALF_W, r = ST.HALF_W, wide = ST.WIDE_W, narrow = STATS_W - ST.GAP - ST.WIDE_W, full = STATS_W }
-- the card on top: the filter (the longest mode at the large font and the
-- box's arrow), and four figures in the rest, a 1 line right of each.
-- TOP_CELL_W is a figure's room with its padding, TOP_TEXT_W what its rule
-- takes: the game adds a padding outside minSize / maxSize (the filter was
-- pushed 96 out of the card, 2026-12-25)
ST.TOP_PAD, ST.FILTER_W, ST.TOP_LINE = 12, 210, 1
ST.TOP_CELL_W = math.floor((STATS_W - 2 * ST.FRAME - (ST.FILTER_W + 2 * ST.TOP_PAD)) / 4) - ST.TOP_LINE
ST.TOP_TEXT_W = ST.TOP_CELL_W - 2 * ST.TOP_PAD
-- the AoM tag before an AoM figure (logo.lua: 40 x 24) and its gap
ST.BADGE_W, ST.BADGE_H, ST.BADGE_GAP = 40, 24, 4
ST.REC_ICON_W, ST.REC_ICON_H = 132, 42
-- the bars (aom-ui, 2026-12-25): 6 high, table 1's two of a mode 2 apart
ST.BAR_H, ST.BAR_GAP, ST.BAR_MX = 6, 2, 6
-- table 1: the name (its longest word), the amounts, the balance (with a
-- sign); the bars the rest
ST.T1_NAME_W, ST.T1_NUM_W, ST.T1_SIGNED_W = 139, 106, 110
ST.T1_BARS_W = statInner(ST.HALF_W) - (ST.T1_NAME_W + ST.CELL_GAP) - 2 * (ST.T1_NUM_W + ST.CELL_GAP) - (ST.T1_SIGNED_W + ST.CELL_GAP) - 2 * ST.BAR_MX
ST.T1_BARS_WIDE_W = statInner(ST.WIDE_W) - (ST.T1_NAME_W + ST.CELL_GAP) - 3 * (ST.T1_NUM_W + ST.CELL_GAP) - (ST.T1_SIGNED_W + ST.CELL_GAP) - 2 * ST.BAR_MX
-- table 2: the bar, the amount, the share ("100 %" in German); the name the rest, its
-- longest word whole beside the tag in the narrow one too
ST.NUM_W, ST.SHARE_W, ST.BAR_W, ST.BAR_NARROW_W = 107, 54, 70, 62
function ST.t2Name(w, bar) return statInner(w) - (bar + 2 * ST.BAR_MX) - (ST.NUM_W + ST.CELL_GAP) - (ST.SHARE_W + ST.CELL_GAP) - ST.CELL_GAP end
ST.T2_NAME_W, ST.T2_NAME_NARROW_W = ST.t2Name(ST.HALF_W, ST.BAR_W), ST.t2Name(ST.SPLIT.narrow, ST.BAR_NARROW_W)
-- table 3: the mode's icon and the line window's button; the numbers by
-- language (stats_view.lineSize) and font size (small, medium, large), each
-- { income and expenses, balance, vehicles }: the widest of the header and
-- an amount (stats.lua M.money). The name takes the rest (T3_GAP apart; more
-- after the vehicles, whose "1" ran into an income of "8,593", 2026-12-25)
ST.T3_ICON_W, ST.T3_BTN_W, ST.T3_GAP, ST.T3_VEH_GAP = 24, 40, 4, 12
ST.T3_LANG = {
	ja = { { 55, 63, 30 }, { 67, 77, 36 }, { 75, 85, 40 } },
	en = { { 60, 59, 53 }, { 72, 71, 65 }, { 80, 79, 72 } },
	de = { { 72, 81, 44 }, { 88, 97, 53 }, { 98, 109, 59 } },
	es = { { 63, 71, 62 }, { 76, 86, 75 }, { 85, 96, 83 } },
	fr = { { 63, 62, 61 }, { 76, 75, 74 }, { 84, 84, 82 } },
	it = { { 64, 72, 44 }, { 77, 87, 52 }, { 86, 97, 58 } },
	nl = { { 67, 72, 42 }, { 80, 87, 50 }, { 90, 97, 56 } },
	pl = { { 67, 76, 50 }, { 81, 91, 60 }, { 91, 102, 67 } },
	["pt-br"] = { { 60, 68, 54 }, { 73, 82, 65 }, { 81, 91, 73 } },
	ru = { { 72, 80, 48 }, { 87, 97, 57 }, { 97, 108, 64 } },
	ko = { { 49, 56, 51 }, { 60, 68, 62 }, { 66, 75, 68 } },
	zh = { { 49, 56, 25 }, { 60, 68, 30 }, { 66, 75, 33 } },
}
function ST.t3Name(w)
	return statInner(ST.HALF_W) - (ST.T3_ICON_W + ST.T3_GAP) - 2 * (w[1] + ST.T3_GAP) - (w[2] + ST.T3_GAP) - (w[3] + ST.T3_VEH_GAP)
		- (ST.T3_BTN_W + ST.T3_GAP) - ST.T3_GAP
end
-- the feature descriptions are indented (aom-feature-text margin)
local FEATURE_INDENT = 16
-- the rule hints' note under its check (ui.lua kind "check"): indented
-- under the label, past base's 16 px box and its gap
local CHECK_INDENT = 24
-- the on / off label beside a feature's name (whole at the large font in
-- every language)
local STATE_W = 86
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
-- a table of words (cultural regions), two columns: 1 : 2 of the text
-- width (the UI review A4)
local WCELL_THIRD_W = math.floor((TEXT_W - 2 * 4) / 3)
-- the most parts a table's columns are cut into (ui.lua MAX_PARTS)
local MAX_PARTS = 8
local WCELL_TWOTHIRDS_W = TEXT_W - 2 * 4 - WCELL_THIRD_W
-- the least of a section title's heading line beside a long title
local DECOR_MIN = 24
-- the levels table of a measure (ui.lua steptable): fixed columns, the
-- cargo column takes the rest of the text width (each cell's right margin
-- 4). The fixed ones hold their texts at the large font in every language;
-- the cargo column wraps, so it gives the room
local ST_LEVEL_W, ST_YEAR_W, ST_TECH_W, ST_EFFECT_W = 76, 56, 192, 160
local ST_CARGO_W = TEXT_W - ST_LEVEL_W - ST_YEAR_W - ST_TECH_W - ST_EFFECT_W - 4 * 4
-- the background paragraphs: at most 860 wide, a long line reads badly
local WHY_W = math.min(TEXT_W, 860)
-- the notice card's sides (base's card padding), and its button's room
local NOTICE_PAD, NOTICE_BUTTON_W = 10, 160
-- the welcome's banner (view.WELCOME_IMAGE, 2072x400 px): a low band
-- the text's full width (a narrower picture left wide margins beside
-- it and cut the train's wheels), in the picture's shape.
-- A maximum, not a size: whatever the game draws for an image it cannot
-- load stays inside it, and may take less. 2072 px stay sharp up to 2x
-- UI scale; 200 high, as under a 355 one the first screen showed only
-- the first of the page's three themes
local BANNER_W = TEXT_W
local BANNER_H = math.floor(BANNER_W * 400 / 2072 + 0.5)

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
	-- base's good and bad numbers (jordyBlue, lightCoral): the statistics
	-- tab's balances
	Positive = { 0x8a / 255, 0xb9 / 255, 0xf1 / 255, 1.0 },
	Negative = { 0xf0 / 255, 0x80 / 255, 0x80 / 255, 1.0 },
	-- the growth and economy tabs' pictures
	BaseVeryDark = { 0x17 / 255, 0x1b / 255, 0x1f / 255, 1.0 },
	AccentDark = { 0x34 / 255, 0x53 / 255, 0x73 / 255, 1.0 },
	Warning = { 0xda / 255, 0xa5 / 255, 0x20 / 255, 1.0 },
	NeutralLightest = { 1.0, 1.0, 1.0, 1.0 },
}
-- base's chart colours 1 to 4 (gui/main/chart_colors.gres): the travel
-- times' parts
local CHART_COLORS = {
	{ 0x8a / 255, 0xb9 / 255, 0xf1 / 255, 1.0 }, { 1.0, 1.0, 0x31 / 255, 1.0 }, { 0xf0 / 255, 0x80 / 255, 0x80 / 255, 1.0 }, { 0.4, 0xdd / 255, 0.4, 1.0 },
}
-- a rating's colours (gui/entity_window/gameplay_colors.gres Satisfaction)
local SATISFACTION = {
	Sad = { 0xee / 255, 0x20 / 255, 0x4e / 255, 1.0 }, Aloof = { 1.0, 0xd7 / 255, 0.0, 1.0 }, Happy = { 0.0, 0x9e / 255, 0x60 / 255, 1.0 },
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

local function satisfaction()
	local ok, c = pcall(function()
		return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/entity_window/gameplay_colors.gres")).data.Satisfaction
	end)
	local out = {}
	for k, v in pairs(SATISFACTION) do out[k] = (ok and type(c) == "table" and type(c[k]) == "table") and c[k] or v end
	return out
end

local function chartColors()
	local ok, c = pcall(function()
		return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/chart_colors.gres")).data
	end)
	local out = {}
	for i, v in ipairs(CHART_COLORS) do out[i] = (ok and type(c) == "table" and type(c[i]) == "table") and c[i] or v end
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
local CHART = { labelGap = 8, gap = 16, W = 500, H = 178, plotH = 112, labelW = 40, labelH = 20, xlabelW = 60, valueW = 104, valueH = 26, mark = 10, swatchW = 28, swatchH = 12, maxPiece = 512 }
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

-- The pictures of the growth and economy tabs (values_ui.lua). Cards of
-- the text's width, base's chart card padding inside: CARD_W is what the
-- card's rule takes, as the game adds the padding outside minSize /
-- maxSize (the page cut it off on the right, and the pyramid stood left of
-- the middle, 2026-12-25). The pyramid: at most
-- eight columns in the card, a level 14 high and 2 apart, at most 13 high
-- (Lv12 and the one step above it); a name two lines of the annotation
-- font, in every language and font size. The town table's columns and
-- their CELL_GAP fill the text width: each holds its heading in two lines
-- at the large font in every language. That font has widths of its own:
-- the Japanese "Lowest rating" needs 152, and 4 more as the game wraps some
-- lines up to 3.3 short. They come from the columns with room to spare at
-- that size (Russian "Level" needs 73, Polish "Experience" 126) and from the
-- gap after the last column; the smaller fonts put longer headings in one
-- line, which need the other widths
local VAL = { PAD_Y = 10, PAD_X = 18, CHART_H = 266, STEP_H = 14, STEP_GAP = 2, STEPS = 13, COL_W = 123, COL_GAP = 2, CELL_GAP = 4,
	NAME_H = { small = 32, medium = 40, large = 46 }, COLS = { town = 192, level = 80, lowest = 140, speed = 235, cargo = 240, exp = 125 },
	COLS_LARGE = { town = 192, level = 75, lowest = 156, speed = 232, cargo = 233, exp = 128 }, INDEX = {
		wage = { 1.0, 1.0, 0x31 / 255, 1.0 }, price = { 0x8a / 255, 0xb9 / 255, 0xf1 / 255, 1.0 } } }
VAL.CARD_W = TEXT_W - 2 * VAL.PAD_X
VAL.INNER_W = VAL.CARD_W - 2
-- The travel times' table (the mock of D-20261227-01, its px / 1.5): a 1
-- frame as wide as the text, rows across it, every other one on
-- BaseMedium. The columns: their widths, GAP to the right of each, PAD_L
-- before the first and BAR_L more before the bars. Each holds its
-- heading, its colour's square with it, in two lines at the large font in
-- every language, no word cut (the bars gave the room, D-20261227-01). BARS:
-- the longest bar with the gaps between its four pieces and what rounding
-- to the step may add
VAL.TT = { FRAME = 1, PAD_L = 8, GAP = 4, BAR_L = 20, BARS = 198, BAR_W = 184, STEP = 2, BAR_H = 12, PIECE_GAP = 2, KEY = 10, KEY_GAP = 6,
	COLS = { town = 188, ratio = 112, total = 100, walk = 84, wait = 96, ride = 84, change = 116 }, PARTS = { "walk", "wait", "ride", "change" } }

local function valueRules(a, colors)
	local W = "Window!aom-window "
	a(W .. "!aom-val-card", { minSize = { VAL.CARD_W, -1 }, maxSize = { VAL.CARD_W, -1 }, margin = { 2, 0, 8, 0 },
		padding = { VAL.PAD_Y, VAL.PAD_X, VAL.PAD_Y, VAL.PAD_X },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = colors.BaseMedium, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	-- the graph: its legend over it (a line's colour 32 x 2, now's line
	-- upright), then the chart
	a(W .. "Chart!aom-ix-chart", fixed(VAL.INNER_W, VAL.CHART_H, { gravity = { 0, 0 } }))
	a(W .. "!aom-ix-legend", { margin = { 0, 24, 6, 0 } })
	a(W .. "TextView!aom-ix-legend-text", { gravity = { 0, 0.5 }, margin = { 0, 0, 0, 6 } })
	a(W .. "!aom-ix-key-now", fixed(1, 14, { gravity = { 0, 0.5 }, backgroundColor = colors.NeutralLightest }))
	for k, c in pairs(VAL.INDEX) do a(W .. "!aom-ix-key-" .. k, fixed(32, 2, { gravity = { 0, 0.5 }, backgroundColor = c })) end
	-- the pyramid
	a(W .. "TextView!aom-pyr-label", { margin = { 6, 16, 6, 0 }, gravity = { 0, 0 } })
	a(W .. "!aom-pyr-cols", { gravity = { 0.5, 0 }, margin = { 8, 0, 0, 0 } })
	a(W .. "!aom-pyr-col", { minSize = { VAL.COL_W, -1 }, maxSize = { VAL.COL_W, -1 }, gravity = { 0, 0 } })
	a(W .. "!aom-pyr-gap", { margin = { 0, 0, 0, VAL.COL_GAP } })
	local looks = {
		now = { backgroundColor = colors.AccentLight },
		short = { borderWidth = { 1, 1, 1, 1 }, borderColor = colors.Warning },
		-- its fill alone is lost on the card's ground
		above = { backgroundColor = colors.AccentDark, borderWidth = { 1, 1, 1, 1 }, borderColor = colors.AccentLight },
	}
	for k, look in pairs(looks) do
		-- the game adds a frame outside the size: a framed level that much
		-- smaller, or its column stands higher than the others
		local f = look.borderWidth and 2 or 0
		local step, key = fixed(VAL.COL_W - f, VAL.STEP_H - f, { margin = { 0, 0, VAL.STEP_GAP, 0 } }), fixed(18 - f, 10 - f, { gravity = { 0, 0.5 } })
		for p, v in pairs(look) do step[p], key[p] = v, v end
		a(W .. "!aom-pyr-" .. k, step)
		a(W .. "!aom-pyr-key-" .. k, key)
	end
	for n = 1, VAL.STEPS do a(W .. "!aom-pyr-pad-" .. n, fixed(VAL.COL_W, n * (VAL.STEP_H + VAL.STEP_GAP))) end
	local function name(prefix, font)
		a(prefix .. W .. "TextView!aom-pyr-name", fixed(VAL.COL_W, VAL.NAME_H[font], { textAutoWrap = true, textAlignment = { 0.5, 0 }, margin = { 2, 0, 0, 0 } }))
	end
	name("", "medium")
	for _, font in ipairs({ "small", "medium", "large" }) do name("!font-" .. font .. " ", font) end
	local function line(color) return fixed(VAL.COL_W, -1, { textAlignment = { 0.5, 0 }, color = color }) end
	local GREY = { 0.75, 0.75, 0.75, 1.0 }
	a(W .. "TextView!aom-pyr-step", line(GREY))
	a(W .. "TextView!aom-pyr-note", line(GREY))
	a(W .. "TextView!aom-pyr-note-short", line(colors.Warning))
	a(W .. "!aom-pyr-legend", { margin = { 8, 16, 0, 0 } })
	a(W .. "TextView!aom-pyr-legend-text", { gravity = { 0, 0.5 }, margin = { 0, 0, 0, 4 } })
	-- the towns: names and ratings left, the numbers centred (as the
	-- window's other tables: right aligned they ran into the next column)
	local function columns(prefix, cols, lastGap)
		for k, w in pairs(cols) do
			a(prefix .. W .. "TextView!aom-tv-" .. k, wrapping(w, { minSize = { w, -1 }, margin = { 3, k == "exp" and lastGap or VAL.CELL_GAP, 3, 0 }, gravity = { 0, 0.5 },
				textAlignment = { (k == "town" or k == "lowest") and 0 or 0.5, 0.5 } }))
		end
		a(prefix .. W .. "!aom-tv-lowest", { minSize = { cols.lowest, -1 }, maxSize = { cols.lowest, -1 }, margin = { 3, VAL.CELL_GAP, 3, 0 }, gravity = { 0, 0.5 } })
	end
	columns("", VAL.COLS, VAL.CELL_GAP)
	columns("!font-large ", VAL.COLS_LARGE, 0)
	a(W .. "ImageView!aom-tv-icon", fixed(16, 16, { gravity = { 0, 0.5 } }))
	a(W .. "!aom-tv-gauge", { gravity = { 0, 0.5 }, margin = { 0, 0, 0, 6 } })
	-- base's rating bar at its statistics table's size: minSize too, as
	-- base's own rule has 1200 there. The ground darker than base's, which
	-- is the colour of every other row
	local sad = satisfaction()
	local ground = { backgroundColor1 = colors.BaseVeryDark, gravity = { 0, 0.5 } }
	local empty = { backgroundColor1 = { sad.Sad[1], sad.Sad[2], sad.Sad[3], 0.1 }, borderColor = sad.Sad }
	a(W .. "!aom-tv-gauge R::RatingBar ProgressBar", fixed(40, 12, ground))
	-- after it, or the empty bar loses base's red
	a(W .. "!aom-tv-gauge R::RatingBar!rating-bar-value-0 ProgressBar", empty)
	-- the same steps without base's recipe
	a(W .. "ProgressBar!aom-tv-bar", fixed(40, 12, ground))
	for step, c in pairs({ [0] = sad.Sad, sad.Sad, sad.Aloof, sad.Aloof, sad.Happy, sad.Happy }) do a(W .. "ProgressBar!aom-tv-bar-" .. step, { color = c }) end
	a(W .. "ProgressBar!aom-tv-bar!aom-tv-bar-0", empty)
	-- the travel times
	local tt = VAL.TT
	local rowW = TEXT_W - 2 * tt.FRAME
	a(W .. "!aom-tt-card", { minSize = { rowW, -1 }, maxSize = { rowW, -1 }, margin = { 2, 0, 8, 0 }, padding = { 6, tt.FRAME, 6, tt.FRAME },
		borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	a(W .. "!aom-tt-row", { minSize = { rowW, -1 }, maxSize = { rowW, -1 } })
	a(W .. "!aom-tt-even", { backgroundColor = colors.BaseMedium })
	for k, w in pairs(tt.COLS) do
		local town = k == "town"
		a(W .. "TextView!aom-tt-" .. k, wrapping(w, { minSize = { w, -1 }, margin = { 3, tt.GAP, 3, town and tt.PAD_L or 0 }, gravity = { 0, 0.5 },
			textAlignment = { town and 0 or 1, 0.5 } }))
	end
	a(W .. "TextView!aom-tt-bar", wrapping(tt.BARS, { minSize = { tt.BARS, -1 }, margin = { 3, 0, 3, tt.BAR_L }, gravity = { 0, 0.5 } }))
	a(W .. "!aom-tt-bars", { minSize = { tt.BARS, tt.BAR_H }, maxSize = { tt.BARS, tt.BAR_H }, margin = { 3, 0, 3, tt.BAR_L }, gravity = { 0, 0.5 } })
	a(W .. "!aom-tt-key", fixed(tt.KEY, tt.KEY, { gravity = { 0, 0.5 }, margin = { 0, tt.KEY_GAP, 0, 0 } }))
	a(W .. "!aom-tt-piece", { margin = { 0, tt.PIECE_GAP, 0, 0 }, gravity = { 0, 0.5 } })
	for w = tt.STEP, tt.BAR_W, tt.STEP do a(W .. "!aom-tt-w-" .. w, fixed(w, tt.BAR_H)) end
	local chart = chartColors()
	for i, k in ipairs(tt.PARTS) do
		local w = tt.COLS[k]
		a(W .. "!aom-tt-head-" .. k, { minSize = { w, -1 }, maxSize = { w, -1 }, margin = { 3, tt.GAP, 3, 0 }, gravity = { 0, 0.5 } })
		-- a maximum, not a size: the square stands beside a short word
		a(W .. "TextView!aom-tt-label-" .. k, { textAutoWrap = true, maxSize = { w - tt.KEY - tt.KEY_GAP, -1 }, gravity = { 0, 0.5 }, textAlignment = { 1, 0.5 } })
		a(W .. "!aom-tt-c-" .. k, { backgroundColor = chart[i] })
	end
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
	-- The button: the outer box of UI Overhaul's catchment toggles and
	-- base's layer buttons beside it (catchment.css.lua, layers.css.lua):
	-- size is the face inside the padding, so 32 + 4 + 4 + margins 1, 1,
	-- 2, 1 is 42 x 43, theirs. Selected by the classes, as UI Overhaul's
	-- are: base's stylesheetutil reads an element as [%a%d%-]+, so the
	-- "_" of the plugin's name "AoM_Button" cut "R::AoM_Button" to
	-- "R::AoM" and no rule of it ever matched; the button kept base's
	-- padding 8 around the picture's own 48 x 24, 64 x 40, and looked
	-- stuck to the next button (2026-12-07)
	a("ToggleButton!aom-button", {
		size = { 32, 32 }, minSize = { 32, 32 }, maxSize = { 32, 32 },
		padding = { 4, 4, 4, 4 }, margin = { 1, 1, 2, 1 }, gravity = { 0.5, 0.5 },
	})
	-- the lettering is wide (2:1): 30 x 15 centred in the 32 x 32 face,
	-- a little room at its sides too. No colour of its own: base's
	-- ToggleButton rules tint it like the layer icons (builtin.css.lua,
	-- lighter / darker when checked)
	a("ToggleButton!aom-button ImageView!aom-button-logo", {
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
	-- the page: the 1100 window's column, the statistics tab the scroll
	-- area's width (fixed, min = max: the scroll area's content would else
	-- take its whole width and widen the boxes that fill it)
	a("Window!aom-window !aom-page", { padding = { 4, PAGE_PAD_R, 8, PAGE_PAD_L },
		minSize = { ST.COLUMN_PAGE_W, -1 }, maxSize = { ST.COLUMN_PAGE_W, -1 }, gravity = { 0, 0 } })
	a("Window!aom-window !aom-page-wide", { padding = { 4, PAGE_PAD_R, 8, PAGE_PAD_L },
		minSize = { ST.WIDE_PAGE_W, -1 }, maxSize = { ST.WIDE_PAGE_W, -1 }, gravity = { 0, 0 } })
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
	-- the levels table: level 76, year 56, technology 192, cargo the rest,
	-- effect 160 on the right (the header "Pollution, noise" / 「公害・騒音」 fits whole)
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
	-- something that waits for the player (ui.lua kind "notice"): base's card
	-- ground and frame across the page; the words wrap at a maximum, so the
	-- button keeps its room at the right end
	a("Window!aom-window !aom-notice", { gravity = { -1, 0 }, margin = { 2, 0, 6, 0 }, padding = { 6, NOTICE_PAD, 6, NOTICE_PAD },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = colors.BaseMedium, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	a("Window!aom-window TextView!aom-notice-text", { gravity = { 0, 0.5 }, textAutoWrap = true, maxSize = { TEXT_W - 2 * NOTICE_PAD - 2 - NOTICE_BUTTON_W, -1 } })
	a("Window!aom-window TextView!aom-notice-wide", { gravity = { 0, 0.5 }, textAutoWrap = true, maxSize = { TEXT_W - 2 * NOTICE_PAD - 2, -1 } })
	a("Window!aom-window TextView!aom-notice-warn", { color = colors.Warning })
	a("Window!aom-window Button!aom-notice-button", { gravity = { 0, 0.5 } })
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
	a("Window!aom-window TextView!aom-wcell-third", wrapping(WCELL_THIRD_W, { margin = { 1, 4, 1, 0 } }))
	a("Window!aom-window TextView!aom-wcell-twothirds", wrapping(WCELL_TWOTHIRDS_W, { margin = { 1, 4, 1, 0 } }))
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
	-- (no wider than the 1100 window's scroll area: the page turning stays
	-- under the column, D-20261215-11)
	a("Window!aom-window !aom-footer", { gravity = { -1, 0 }, minSize = { -1, FOOTER_H }, maxSize = { ST.COLUMN_SCROLL_W, FOOTER_H }, padding = { 6, 8, 8, 8 }, backgroundColor = colors.BaseDarkMedium })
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
	valueRules(a, colors)
	-- the statistics tab (stats_ui.lua): the cards' columns, side by side,
	-- and a card's title as the other tabs' section titles (gold, the
	-- heading line beside it), wrapping in its column
	for col, w in pairs(ST.SPLIT) do
		a("Window!aom-window !aom-stat-col-" .. col, { minSize = { w, -1 }, maxSize = { w, -1 }, gravity = { 0, 0 },
			margin = { 0, (col == "l" or col == "wide") and ST.GAP or 0, 0, 0 } })
		a("Window!aom-window TextView!aom-stat-heading-" .. col, { margin = { 4, 4, 4, 4 }, padding = { 0, 0, 0, 0 }, textAutoWrap = true,
			maxSize = { w - 2 * 4 - DECOR_MIN, -1 }, color = GOLD })
	end
	-- the card: base's card ground and frame (as the rule box), the rows
	-- across it
	a("Window!aom-window !aom-stat-card", { gravity = { -1, 0 }, margin = { 2, 0, 8, 0 }, padding = { 6, 0, 6, 0 },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = colors.BaseMedium, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	-- rows on base's alternating table ground (the finance table's), the
	-- header without
	a("Window!aom-window !aom-stat-head", { gravity = { -1, 0 }, padding = { 0, ST.ROW_PAD, 0, ST.ROW_PAD } })
	a("Window!aom-window !aom-stat-odd", { gravity = { -1, 0 }, padding = { 0, ST.ROW_PAD, 0, ST.ROW_PAD }, backgroundColor = colors.BaseLight })
	a("Window!aom-window !aom-stat-even", { gravity = { -1, 0 }, padding = { 0, ST.ROW_PAD, 0, ST.ROW_PAD }, backgroundColor = colors.BaseMedium })
	-- the card on top: its rows of four figures (the lines between them from
	-- row to row unbroken: no gap), each at the bottom of its row so the
	-- values stand on one line; the filter in the middle of the height
	local grey = { 0.75, 0.75, 0.75, 1.0 }
	a("Window!aom-window !aom-stat-top", { minSize = { ST.STATS_W, -1 }, maxSize = { ST.STATS_W, -1 }, margin = { 2, 0, 8, 0 }, padding = { 8, 0, 8, 0 },
		backgroundImage1 = CARD_SURFACE, backgroundColor1 = colors.BaseMedium, borderImage = CARD_CONTOUR, borderColor = colors.BaseVeryLight })
	a("Window!aom-window !aom-stat-top-row", { gravity = { 0, 0 } })
	a("Window!aom-window !aom-stat-top-cell", { minSize = { ST.TOP_TEXT_W, -1 }, maxSize = { ST.TOP_TEXT_W, -1 }, gravity = { 0, 1 }, padding = { 0, ST.TOP_PAD, 0, ST.TOP_PAD } })
	a("Window!aom-window !aom-stat-top-line", { minSize = { ST.TOP_LINE, -1 }, maxSize = { ST.TOP_LINE, -1 }, gravity = { 0, -1 }, backgroundColor = colors.BaseVeryLight })
	a("Window!aom-window TextView!aom-stat-top-note", { textAutoWrap = true, maxSize = { ST.TOP_TEXT_W, -1 }, color = grey })
	a("Window!aom-window TextView!aom-stat-top-tagged", { textAutoWrap = true, maxSize = { ST.TOP_TEXT_W - ST.BADGE_W - ST.BADGE_GAP, -1 }, gravity = { 0, 0.5 }, color = grey })
	a("Window!aom-window TextView!aom-stat-top-value", { maxSize = { ST.TOP_TEXT_W, -1 } })
	a("Window!aom-window !aom-stat-filter-cell", { gravity = { 0, 0.5 }, padding = { 0, ST.TOP_PAD, 0, ST.TOP_PAD } })
	a("Window!aom-window ComboBox!aom-stat-filter", { minSize = { ST.FILTER_W, -1 }, maxSize = { ST.FILTER_W, -1 }, gravity = { 0, 0.5 } })
	-- the company's records: two halves of the card, the train's picture at
	-- the shop's shape beside its name (recText: extras.lua REC_LINE_W too)
	local rec = math.floor((ST.STATS_W - 2 * ST.FRAME) / 2)
	local recText = rec - 2 * ST.TOP_PAD
	a("Window!aom-window !aom-stat-rec", { minSize = { recText, -1 }, maxSize = { recText, -1 }, gravity = { 0, 0 }, padding = { 0, ST.TOP_PAD, 0, ST.TOP_PAD } })
	a("Window!aom-window TextView!aom-stat-rec-note", { textAutoWrap = true, maxSize = { recText, -1 }, color = grey })
	a("Window!aom-window TextView!aom-stat-rec-value", { gravity = { 0, 1 } })
	a("Window!aom-window TextView!aom-stat-rec-unit", { gravity = { 0, 1 }, margin = { 0, 0, 5, 6 }, color = colors.NeutralLight })
	a("Window!aom-window ImageView!aom-stat-rec-icon", fixed(ST.REC_ICON_W, ST.REC_ICON_H, { margin = { 4, 8, 4, 0 }, gravity = { 0, 0.5 } }))
	a("Window!aom-window TextView!aom-stat-rec-train", { textAutoWrap = true, maxSize = { recText - ST.REC_ICON_W - 8, -1 }, gravity = { 0, 0.5 } })
	a("Window!aom-window TextView!aom-stat-rec-line", { textAutoWrap = true, maxSize = { recText, -1 } })
	-- the cells: fixed widths, a gap on the right; numbers right aligned,
	-- names wrapping
	local function cell(w, more)
		local t = { minSize = { w, -1 }, maxSize = { w, -1 }, margin = { 3, ST.CELL_GAP, 3, 0 }, gravity = { 0, 0.5 } }
		for k, v in pairs(more or {}) do t[k] = v end
		return t
	end
	local right, wrap = { textAlignment = { 1, 0.5 } }, { textAutoWrap = true }
	a("Window!aom-window TextView!aom-stat-t1-name", cell(ST.T1_NAME_W, wrap))
	a("Window!aom-window TextView!aom-stat-t1-num", cell(ST.T1_NUM_W, right))
	a("Window!aom-window TextView!aom-stat-t1-signed", cell(ST.T1_SIGNED_W, right))
	a("Window!aom-window TextView!aom-stat-num", cell(ST.NUM_W, right))
	a("Window!aom-window TextView!aom-stat-share", cell(ST.SHARE_W, right))
	for suffix, w in pairs({ [""] = ST.T2_NAME_W, ["-narrow"] = ST.T2_NAME_NARROW_W }) do
		local words = w - ST.BADGE_W - ST.BADGE_GAP
		a("Window!aom-window !aom-stat-t2-name" .. suffix, cell(w))
		a("Window!aom-window TextView!aom-stat-t2-label" .. suffix, { textAutoWrap = true, minSize = { words, -1 }, maxSize = { words, -1 }, gravity = { 0, 0.5 } })
		a("Window!aom-window TextView!aom-stat-t2-note" .. suffix, { textAutoWrap = true, minSize = { words, -1 }, maxSize = { words, -1 }, color = grey })
	end
	a("Window!aom-window !aom-stat-badge", { margin = { 0, ST.BADGE_GAP, 0, 0 }, gravity = { 0, 0.5 } })
	a("Window!aom-window !aom-stat-badge-space", fixed(ST.BADGE_W, ST.BADGE_H, { margin = { 0, ST.BADGE_GAP, 0, 0 } }))
	-- table 3's columns: without a font class at the large font's widths
	for lang, sizes in pairs(ST.T3_LANG) do
		for i, font in ipairs({ "small", "medium", "large" }) do
			local w = sizes[i]
			local widths = { num = { w[1], right }, signed = { w[2], right }, veh = { w[3], right }, name = { ST.t3Name(w), wrap } }
			for name, c in pairs(widths) do
				local t = cell(c[1], c[2])
				t.margin = { 3, name == "veh" and ST.T3_VEH_GAP or ST.T3_GAP, 3, 0 }
				local sel = "Window!aom-window TextView!aom-stat-t3-" .. name .. "-" .. lang
				a("!font-" .. font .. " " .. sel, t)
				if font == "large" then a(sel, t) end
			end
		end
	end
	a("Window!aom-window !aom-stat-t3-mode", cell(ST.T3_ICON_W, { margin = { 3, ST.T3_GAP, 3, 0 } }))
	a("Window!aom-window ImageView!aom-stat-t3-icon", fixed(ST.T3_ICON_W, ST.T3_ICON_W, { gravity = { 0, 0.5 } }))
	a("Window!aom-window !aom-stat-t3-btn", cell(ST.T3_BTN_W, { margin = { 3, ST.T3_GAP, 3, 0 } }))
	-- the line window's button: framed (secondary), base's entity window
	-- button padding (guideline 4.3), its icon at the texture's size
	a("Window!aom-window Button!aom-stat-open", { padding = { 3, 4, 3, 4 }, gravity = { 0, 0.5 } })
	-- the one row of a table without rows (calculating, no lines, "-"), as
	-- wide as the narrowest card
	a("Window!aom-window TextView!aom-stat-msg", { textAutoWrap = true, minSize = { ST.inner(ST.SPLIT.narrow), -1 }, maxSize = { ST.inner(ST.SPLIT.narrow), -1 }, margin = { 3, 0, 3, 0 } })
	-- the balances' colours: base's Positive / Negative (good / bad numbers)
	a("Window!aom-window TextView!aom-stat-pos", { color = colors.Positive })
	a("Window!aom-window TextView!aom-stat-neg", { color = colors.Negative })
	-- the bars: base's ProgressBar without its ground, the income's in the
	-- accent colour, a cost's grey (aom-ui: both seen on the lighter stripe)
	local INCOME, COST = colors.AccentLight, colors.NeutralLight
	local function barRule(w, color, my, mx)
		return fixed(w, ST.BAR_H, { margin = { my, mx, my, mx }, gravity = { 0, 0.5 }, color = color, backgroundColor1 = { 0, 0, 0, 0 } })
	end
	a("Window!aom-window ProgressBar!aom-stat-bar", barRule(ST.BAR_W, COST, 0, ST.BAR_MX))
	a("Window!aom-window ProgressBar!aom-stat-bar-narrow", barRule(ST.BAR_NARROW_W, COST, 0, ST.BAR_MX))
	for col, w in pairs({ l = ST.T1_BARS_W, wide = ST.T1_BARS_WIDE_W }) do
		local at = "Window!aom-window !aom-stat-col-" .. col .. " "
		a(at .. "!aom-stat-t1-bars", { minSize = { w, -1 }, maxSize = { w, -1 }, margin = { 0, ST.BAR_MX, 0, ST.BAR_MX }, gravity = { 0, 0.5 } })
		a(at .. "ProgressBar!aom-stat-bar-income", barRule(w, INCOME, ST.BAR_GAP / 2, 0))
		a(at .. "ProgressBar!aom-stat-bar-cost", barRule(w, COST, ST.BAR_GAP / 2, 0))
		-- the legend over the name and the bars, ending with them
		local key = ST.T1_NAME_W + ST.CELL_GAP + w + ST.BAR_MX
		a(at .. "!aom-stat-key", { minSize = { key, -1 }, maxSize = { key, -1 }, margin = { 3, ST.BAR_MX, 3, 0 }, gravity = { 0, 0.5 } })
	end
	a("Window!aom-window TextView!aom-stat-key-text", { gravity = { 0, 0.5 } })
	for name, color in pairs({ income = INCOME, cost = COST }) do
		a("Window!aom-window !aom-stat-swatch-" .. name, fixed(10, ST.BAR_H, { margin = { 0, 4, 0, 8 }, gravity = { 0, 0.5 }, backgroundColor = color }))
	end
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
