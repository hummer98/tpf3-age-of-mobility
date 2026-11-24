-- The AoM tag (logo.lua M.badge) wherever it goes, and the card heading
-- it sits in (logo.lua M.cardHeading). Not scoped to a window: the tag is
-- the same in the AoM window, the era popup and base's entity windows;
-- where it sits (its margins there) is in those windows' rules.
local ssu = require "::/gui/main/stylesheetutil.lua"

-- base's card width (entity_window_sizes.lua InnerCardWidth, 400): the
-- title wrapped inside it as base's ContentCard titles are
-- (entity_window.css.lua R::EntityWindowContent R::ContentCard TextView),
-- a rule that matches no more now the heading sits outside the card
local function innerCardWidth()
	local ok, s = pcall(require, "::/gui/entity_window/entity_window_sizes.lua")
	return ok and type(s) == "table" and tonumber(s.InnerCardWidth) or 400
end

-- logo.lua M.TAG_BG / M.INK (the tests compare them): written out, as the
-- other stylesheets here require base's modules only
local TAG_BG = { 0x3b / 255, 0x4a / 255, 0x5c / 255, 1.0 }
local INK = { 0xbc / 255, 0xd3 / 255, 0xee / 255, 1.0 }

-- the lettering on the tag, and the slate around it: 32x16 + 4 on every
-- side = the 40x24 tag
local IMAGE_W, IMAGE_H, PAD = 32, 16, 4
local TAG_W = IMAGE_W + 2 * PAD
-- the title's margins (base's card-title) and the tag's left one
local TITLE_MARGIN, TAG_GAP = 4, 2

local function fixed(w, h, more)
	local t = { size = { w, h }, minSize = { w, h }, maxSize = { w, h } }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	a("!aom-logo-badge", { backgroundColor = TAG_BG, gravity = { 0, 0.5 } })
	a("ImageView!aom-logo-badge-image", fixed(IMAGE_W, IMAGE_H, { color = INK, margin = { PAD, PAD, PAD, PAD } }))
	-- as a tab's indicator (the AoM window's About tab): base tints a tab's
	-- ImageView (builtin.css.lua TabWidget::Indicator ImageView); the
	-- lettering keeps its own colour
	a("TabWidget::Indicator ImageView!aom-logo-badge-image", { color = INK })
	-- the card heading: base's ContentCard title rules (content_card.css.lua
	-- R::ContentCard !card-title / !card-title-decor), which match only
	-- inside a ContentCard, given to our own heading above the card
	local titleW = innerCardWidth() - 2 * TITLE_MARGIN - TAG_GAP - TAG_W
	a("TextView!aom-card-title", { padding = { 0, 0, 0, 0 }, margin = { TITLE_MARGIN, TITLE_MARGIN, TITLE_MARGIN, TITLE_MARGIN },
		textAutoWrap = true, maxSize = { titleW, -1 } })
	a("!aom-card-badge", { margin = { 0, 0, 0, TAG_GAP } })
	a("ImageView!aom-card-title-decor", { margin = { 0, 3, 0, 1 }, gravity = { -1.0, 0.5 } })
	-- the upgrades card's upkeep icon (industry_upgrades/view.lua widgets):
	-- base's R::MaintenanceBar ImageView (entity_window_util.css.lua)
	a("ImageView!aom-upkeep-icon", { size = { 20, 20 }, padding = { 2, 10, 2, 2 } })
	return result
end
