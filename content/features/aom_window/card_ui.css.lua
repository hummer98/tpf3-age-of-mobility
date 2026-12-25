-- The few rules AoM's entity window cards (aom_window/card_ui.lua) need beyond
-- base's own: the fill colour of two bars, the tint of a surcharge's icon
-- and of a cargo not yet delivered, and the width the prosperity card's
-- cargo icons wrap at; and the grey of an AoM button greyed for a reason
-- (card_ui.lua button, on the cards and in the AoM window). Colours by name from base's colour files, as base's
-- stylesheets take them (entity_window.css.lua); the values written out
-- below only when those cannot be read (the tests).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- base's values (vanilla_ui_guideline.md 1.1): used only without the gres
local FALLBACK = {
	AccentLight = { 0x62 / 255, 0x9d / 255, 0xd9 / 255, 1.0 },
	BaseVeryLight = { 0x43 / 255, 0x4e / 255, 0x59 / 255, 1.0 },
	Warning = { 0xda / 255, 0xa5 / 255, 0x20 / 255, 1.0 },
	Negative = { 0xf0 / 255, 0x80 / 255, 0x80 / 255, 1.0 },
	NeutralLightest = { 1.0, 1.0, 1.0, 1.0 },
	NeutralLight = { 0xb3 / 255, 0xb3 / 255, 0xb3 / 255, 1.0 },
	NeutralDark = { 0x4d / 255, 0x4d / 255, 0x4d / 255, 1.0 },
	NeutralVeryDark = { 0x33 / 255, 0x33 / 255, 0x33 / 255, 1.0 },
	Invisible = { 0, 0, 0, 0 },
}
-- base's transparency.gres High (an opacity, transparency.gres.lua)
local FALLBACK_HIGH = 0.25

local function gres(path)
	local ok, d = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find(path)).data end)
	return ok and type(d) == "table" and d or nil
end

local function colours()
	local c = gres("::/gui/main/default_colors.gres") or {}
	local out = {}
	for k, v in pairs(FALLBACK) do out[k] = c[k] or v end
	local t = gres("::/gui/main/transparency.gres")
	out.high = t and tonumber(t.High) or FALLBACK_HIGH
	return out
end

-- the cargo icons' width in the prosperity card: base's card width
-- (entity_window_sizes.lua InnerCardWidth 400) less the card's padding
-- (content_card.css.lua card-formatting: 10 left and right) and the
-- effect beside them (IconLabelIndicator 52 + 2 x 8 padding, circle_check
-- 24 + 2 x 8, gui_react_util.css.lua / entity_window.css.lua
-- !booster-widget ImageView)
local CARGO_W = 400 - 2 * 10 - (52 + 16) - (24 + 16)

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	local c = colours()
	-- express_fare: the average running speed's bar, base's entity window bar
	-- (entity_window.css.lua R::EntityWindowContent R::ProgressDisplay
	-- ProgressBar / !extra-progress: 25 high, AccentLight on BaseVeryLight)
	-- with base's threshold marks for the two tiers
	a("ProgressBar!aom-fare-bar", {
		size = { -1, 25 },
		margin = { 2, 2, 2, 2 },
		gravity = { -1, 0.5 },
		color = c.AccentLight,
		backgroundColor1 = c.BaseVeryLight,
	})
	-- express_fare's estimate (express_fare/card.lua, the design's 3c): the
	-- bar's holder across the card as the bar is, the white mark (3 wide,
	-- the bar's height) laid over the bar in it
	a("!aom-fare-barbox", { gravity = { -1, 0.5 } })
	a("!aom-fare-est-mark", { size = { 3, 25 }, minSize = { 3, 25 }, maxSize = { 3, 25 }, backgroundColor = c.NeutralLightest })
	-- the clock row: the watch at 18 with base's gap of an icon and its
	-- text (8), the speed in bold, the texts centred on the icon
	a("!aom-fare-est ImageView!aom-fare-est-clock", { size = { 18, 18 }, minSize = { 18, 18 }, maxSize = { 18, 18 }, padding = { 0, 0, 0, 0 }, margin = { 0, 8, 0, 0 }, gravity = { 0, 0.5 } })
	a("!aom-fare-est TextView", { gravity = { 0, 0.5 } })
	a("!aom-fare-est TextView!aom-fare-est-value", { fontWeight = "Bold", margin = { 0, 4, 0, 4 } })
	-- the tier under the clock row, its left edge on the text after the
	-- clock (18 + 8)
	a("TextView!aom-fare-est-tier", { margin = { 0, 0, 2, 26 } })
	-- the speed's name under the number (grey by aom-note), its left edge
	-- on the number: after base's speed icon (24, as circle_check)
	a("TextView!aom-fare-speed-name", { margin = { 0, 0, 4, 24 } })
	-- vehicle_aging: the bar past the lifespan, full, in base's warning
	-- colour (as base's full maintenance depot, entity_window.css.lua
	-- R::MaintenanceStationPoolProgressBar !full): a vehicle the player
	-- can act on by replacing it (D-20261216-01)
	a("R::EntityWindowContent !aom-aging-bar R::ProgressDisplay ProgressBar", { color = c.Warning })
	a("!aom-aging-bar R::ProgressDisplay ProgressBar", { color = c.Warning })
	-- the bar's holder across the card, as base's ProgressDisplay is
	-- (entity_window.css.lua: gravity -1 across)
	a("!aom-aging-bar", { gravity = { -1, 0 } })
	-- the same bar within the lifespan: across the card too, in base's
	-- own colour (no colour rule)
	a("!aom-aging-gauge", { gravity = { -1, 0 } })
	-- a text that takes the free width of its row, so what follows sits
	-- at the right end (express_fare's tier with a gap after the speed,
	-- vehicle_aging's age): margins top, right, bottom, left
	a("TextView!aom-grow", { gravity = { -1, 0.5 } })
	a("TextView!aom-fare-tier", { gravity = { -1, 0.5 }, margin = { 0, 0, 0, 8 } })
	-- the effect (card_ui.lua effect) only as wide as the fare and its
	-- check: in game the free width went inside it, between the two
	-- (2026-11-17), so it must not take any
	a("!aom-effect", { gravity = { 0, 0.5 } })
	a("!aom-effect Component", { gravity = { 0, 0.5 } })
	-- a part of a row that is not a text and takes its free width (the
	-- prosperity card's icons and count)
	a("!aom-grow-box", { gravity = { -1, 0.5 } })
	-- a note about a state the player cannot change by an action (not
	-- measured yet, below the level, a kind of line not rated, within the
	-- lifespan): grey, as base greys what is off. The warning yellow stays
	-- for what the player can act on (cargo not delivered, too little
	-- money). Base has no muted text class in the entity windows, so the
	-- colour is ours, by base's name: NeutralLight, which keeps the small
	-- text readable on the card (NeutralMedium is base's disabled grey)
	a("TextView!aom-note", { color = c.NeutralLight })
	-- vehicle_aging: a surcharge's icon in base's negative colour (its
	-- label takes base's labelFontColor "Negative")
	a("!aom-negative-indicator ImageView", { color = c.Negative })
	a("ImageView!aom-negative-icon", { color = c.Negative })
	-- prosperity_xp: a cargo not yet delivered steadily, faded
	a("ImageView!aom-cargo-missing", { color = { c.NeutralLightest[1], c.NeutralLightest[2], c.NeutralLightest[3], c.high } })
	a("!aom-prosperity-cargos", { maxSize = { CARGO_W, -1 } })
	-- base's in-row gap between cargo icons (entity_window_util.css.lua
	-- stocks: 10), and base's plugin gap between the rows
	a("!aom-prosperity-cargos FlowLayout", { innerSpacing = { 10, 4 } })
	-- a button greyed for a reason (card_ui.lua button): enabled for its
	-- tooltip, with the classes disabled and aom-refused, so base's
	-- :disabled rules do not reach it; these copy them. Primary: the
	-- ground NeutralDark (default.css.lua 91-94), the words NeutralVeryDark
	-- (96-101); secondary: the border NeutralDark (116-119), the words
	-- NeutralDark (builtin.css.lua 268-275). Under the mouse and pressed it
	-- keeps that look: base's :hover and :active would light it as a
	-- pressable one (builtin.css.lua 203-226, default.css.lua 81-90,
	-- 108-115). On aom-refused only, so another mod's Button with the
	-- classes primary and disabled is left alone
	local PRIM, SEC = "Button!aom-refused!primary!disabled", "Button!aom-refused!secondary!disabled"
	for _, st in ipairs({ "", ":hover", ":active" }) do
		a(PRIM .. st, { backgroundColor1 = c.NeutralDark, borderColor = c.Invisible })
		a(SEC .. st, { borderColor = c.NeutralDark, backgroundColor1 = c.Invisible })
	end
	a(PRIM .. " Button::Layout TextView", { color = c.NeutralVeryDark })
	a(SEC .. " Button::Layout TextView", { color = c.NeutralDark })
	return result
end
