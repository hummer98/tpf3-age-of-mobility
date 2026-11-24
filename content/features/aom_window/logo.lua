-- The AoM lettering (w2_bold, the variant picked 2026-11-16; its source
-- and the other variants are kept outside the mod) as widgets: the
-- AoM button's face (window.script.lua) and the tag that marks what is
-- AoM's own, beside a heading (the AoM window, the era popup, AoM's cards
-- in base's entity windows). builtin is passed in (a recorder in the
-- tests), so the trees are testable without react. Pure: no game API.
--
-- The picture is white with alpha; its colour comes from the CSS (an
-- ImageView's color tints it, as base's statistics.css.lua does for
-- R::StationQualityCell ImageView!inferior), so one file serves every look.
-- 96x48 px, base's @2x pictures' density: 48x24 units, sharp up to 2x UI
-- scale at the sizes used (32x16, 30x15). Rows stored bottom-up like most
-- of base's GUI pictures (the designer's file had them top-down; flipped
-- when copied in, nothing else changed). Kept beside aom_window's code;
-- the other features' cards require this module (it is there whether
-- aom_window is on or not: files are not switched by the settings).
local M = {}

M.PATH = "hummer_age_of_mobility::/features/aom_window/aom_logo@2x.tga"

-- the tag's look (logo.css.lua): a 40x24 slate tag, the lettering 32x16
-- in a light blue on it (UI design, 2026-11-16)
M.TAG_BG = { 0x3b / 255, 0x4a / 255, 0x5c / 255, 1.0 }
M.INK = { 0xbc / 255, 0xd3 / 255, 0xee / 255, 1.0 }

-- base's card heading line (content_card.tl ContentCard's title), drawn
-- beside our own heading the same way
M.CARD_DECOR = "::/gui/entity_window/design/window_card_heading_decor.tga"

local function scaling(b)
	return b.type and b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil
end

-- the lettering alone, in a class that sizes and tints it
function M.image(b, class)
	return b.ImageView{ meta = { class = class }, path = M.PATH, scaling = scaling(b) }
end

-- the tag: the lettering on its slate. Its size comes from the picture's
-- (fixed) and its margins (logo.css.lua), not from a size of its own:
-- whether a size holds the padding is not known (window.css.lua), a
-- margin is. more: further classes (where the tag sits); tooltip: the
-- tag's tooltip (the About tab's, D-20261118-22), none when nil or empty.
-- It goes on the lettering's ImageView, not on the Component: an
-- ImageView with a tooltip inside a clickable (the AoM button) still lets
-- the click through, a Component with one is untried here
function M.badge(b, more, tooltip)
	-- (one ImageView either way: one made and dropped warns every frame)
	local img = (type(tooltip) == "string" and tooltip ~= "")
		and b.ImageView{ meta = { class = "aom-logo-badge-image", tooltip = tooltip }, path = M.PATH, scaling = scaling(b) }
		or M.image(b, "aom-logo-badge-image")
	return b.Component{
		meta = { class = "aom-logo-badge" .. (more and (", " .. more) or "") },
		layout = b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = { img } },
	}
end

-- The heading and its card in one plain vertical layout, as base's
-- ContentCard holds its title and body: the plugins' root layouts
-- (box-plugin-vertical-space) space their children 4 apart
-- (entity_window_util.css.lua innerSpacing), base's title sits on its card
-- ref: react's ref info (react.ref) for the heading's node, or nil (only
-- the industry window test puts one on: industry_upgrades/show_test.lua)
function M.withHeading(b, title, card, ref)
	return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = { M.cardHeading(b, title, ref), card } }
end

-- An AoM card's heading for base's entity windows: the title as base's
-- ContentCard draws it (headline font, its heading line to the right),
-- with the tag after the title. ContentCard takes the title as a string
-- only (content_card.tl), so the card goes without one and this sits
-- above it. A Component, not a layout: it goes inside the plugin's root
-- layout, never as the root (react_transform, seen in the game 2026-11-16).
function M.cardHeading(b, title, ref)
	local p = {
		meta = { class = "aom-card-heading" },
		layout = b.BoxLayout{
			orientation = b.type.Orientation.Horizontal,
			children = {
				b.TextView{ meta = { class = "font-scale-headline, aom-card-title" }, text = tostring(title or "") },
				M.badge(b, "aom-card-badge"),
				b.ImageView{ meta = { class = "aom-card-title-decor" }, path = M.CARD_DECOR },
			},
		},
	}
	-- base's widgets take the ref info first (react.lua splitParams)
	if ref ~= nil then return b.Component(ref, p) end
	return b.Component(p)
end

return M
