-- The upgrades' cards (view.lua cards) in base's industry window. Most of
-- the look is base's own: the booster rows sit in base's booster-widget
-- (entity_window.css.lua: green while boosted, grey while not), the
-- buttons are base's primary / secondary, the warning text base's
-- warning. Here only what base scopes to its own recipes, given to ours:
-- the stock bar of the trade volume (entity_window_util.css.lua
-- EntityStockCountsWidget), the buy area's ground (content_card.css.lua
-- card-content, aom_card_spec.md: BaseDark as a collapsible part), the
-- wrapping of the long texts and the spacing of the rows (base's values,
-- vanilla_ui_guideline.md 4 and 10).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- base's colours by name (industry_eow.script.tl does the same), the
-- guideline's values where the resources cannot be read
local FALLBACK = {
	NeutralLightest = { 1, 1, 1, 1 },
	NeutralLight = { 0xb3 / 255, 0xb3 / 255, 0xb3 / 255, 1 },
	BaseDark = { 0x1d / 255, 0x21 / 255, 0x26 / 255, 1 },
	BaseLightMedium = { 0x2e / 255, 0x36 / 255, 0x3d / 255, 1 },
	AccentLight = { 0x62 / 255, 0x9d / 255, 0xd9 / 255, 1 },
	Invisible = { 0, 0, 0, 0 },
}
local function colors()
	local ok, c = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find("::/gui/main/default_colors.gres")).data end)
	return setmetatable({}, { __index = function(_, k)
		local v = ok and type(c) == "table" and c[k] or nil
		return v ~= nil and v or FALLBACK[k]
	end })
end

-- base's inner card width (entity_window_sizes.lua InnerCardWidth, 400)
local function innerCardWidth()
	local ok, s = pcall(require, "::/gui/entity_window/entity_window_sizes.lua")
	return ok and type(s) == "table" and tonumber(s.InnerCardWidth) or 400
end

-- the card's own surface, as base's cards draw theirs (content_card.css.lua)
local SURFACE = { fileName = "::/gui/entity_window/design/card_surface.tga", horizontal = { 0, 6, 26, 32 }, vertical = { 0, 6, 26, 32 } }
-- the buy area's padding: base's card-formatting
local PAD = { 6, 10, 6, 10 }
-- the warning row's icon: 24 + base's gap of an icon and its number (8)
local WARN_ICON = 24 + 8
-- The fitted row's name (view.lua M.nameRoom): the card's width less what
-- its buttons take, n half ems of the body font (font_scaling.css.lua
-- font-scale-body: 14 / 17 / 19 at the small / medium / large font; the
-- largest where no font class is found), less the gap to the first button.
-- NAME_ROOM_MAX is view.lua's (the tests compare them): written out, as
-- the stylesheets here require base's modules only
local NAME_ROOM_MAX = 60
local BODY_PX = { { "font-small", 14 }, { "font-medium", 17 }, { "font-large", 19 } }
local NAME_GAP, NAME_MIN = 6, 100
-- base's button padding in the entity window (3 above,
-- entity_window.css.lua R::EntityWindowContent Button): the name that far
-- down, so its first line sits level with the buttons' labels
local BUTTON_PAD_TOP = 3
local function nameWidth(width, n, px)
	return math.max(NAME_MIN, width - math.ceil(n * px / 2) - NAME_GAP)
end

function data()
	local result = {}
	local a = ssu.makeAdder(result)
	local c = colors()
	local width = innerCardWidth()
	-- the rows of a part: the design's gap (6) between them
	a("!aom-upg-part > BoxLayout", { innerSpacing = { 6, 6 }, gravity = { -1, 0 } })
	a("!aom-upg-buy > BoxLayout", { innerSpacing = { 6, 6 } })
	a("!aom-upg-row", { gravity = { -1, 0 } })
	-- the long texts wrap inside the card, the window keeps its width;
	-- scoped as base's own rule for card texts (entity_window.css.lua
	-- R::EntityWindowContent R::ContentCard TextView, 400 wide), so ours
	-- comes after it for the texts beside an icon or in the buy area
	a([[R::EntityWindowContent R::ContentCard TextView!aom-upg-wrap,
		TextView!aom-upg-wrap]], { textAutoWrap = true, maxSize = { width, -1 } })
	a([[R::EntityWindowContent R::ContentCard TextView!aom-upg-warn-text,
		TextView!aom-upg-warn-text]], { textAutoWrap = true, maxSize = { width - WARN_ICON, -1 } })
	a([[R::EntityWindowContent R::ContentCard !aom-upg-buy TextView,
		!aom-upg-buy TextView]], { textAutoWrap = true, maxSize = { width - PAD[2] - PAD[4], -1 } })
	-- the fitted row: the name wraps beside its buttons (view.lua cards
	-- "fitted"), scoped as base's card text rule like the wraps above; then
	-- per font size, which outranks the plain one
	for n = 0, NAME_ROOM_MAX do
		local sel = "TextView!aom-upg-name-" .. n
		a("R::EntityWindowContent R::ContentCard " .. sel .. ", " .. sel,
			{ textAutoWrap = true, maxSize = { nameWidth(width, n, BODY_PX[#BODY_PX][2]), -1 } })
		for _, f in ipairs(BODY_PX) do
			a("!" .. f[1] .. " R::EntityWindowContent R::ContentCard " .. sel .. ", !" .. f[1] .. " " .. sel,
				{ textAutoWrap = true, maxSize = { nameWidth(width, n, f[2]), -1 } })
		end
	end
	-- every cell to the row's top: a name of two lines keeps the buttons
	-- beside its first, as a name of one line has them (base centres a
	-- button, builtin.css.lua Button gravity { 0, 0.5 })
	a("!aom-upg-fitted !aom-upg-fitted-cell", { gravity = { -1, 0 } })
	a("!aom-upg-fitted Button", { gravity = { 0, 0 } })
	a("!aom-upg-fitted TextView!aom-upg-name", { gravity = { 0, 0 }, margin = { BUTTON_PAD_TOP, 0, 0, 0 } })
	a("!aom-upg-warn > BoxLayout", { innerSpacing = { 8, 0 } })
	-- the trade volume's head (its label alone since the "shared" note went,
	-- D-20261118-15): base's gap of an icon and its number (8)
	a("!aom-upg-gate-head > BoxLayout", { innerSpacing = { 8, 0 } })
	-- the trade volume: base's stock bar (white on BaseLightMedium, no
	-- marks), 25 high by base's ProgressDisplay rule in the window
	a("!aom-upg-gate-bar", { gravity = { -1, 0.5 } })
	a([[R::EntityWindowContent !aom-upg-gate-bar R::ProgressDisplay ProgressBar,
		!aom-upg-gate-bar R::ProgressDisplay ProgressBar]], {
		color = c.NeutralLightest,
		backgroundColor1 = c.Invisible,
	})
	a([[R::EntityWindowContent !aom-upg-gate-bar R::ProgressDisplay ProgressBar!extra-progress,
		!aom-upg-gate-bar R::ProgressDisplay ProgressBar!extra-progress]], {
		color = c.NeutralLight,
		backgroundColor1 = c.BaseLightMedium,
	})
	-- the buy area: base's collapsible ground (BaseDark) on the card's surface
	a("!aom-upg-buy", { backgroundImage1 = SURFACE, backgroundColor1 = c.BaseDark, padding = PAD, gravity = { -1, 0 } })
	-- its button across the area, as base stretches a primary button
	-- (node_editor.css.lua TerrainEditor PreviewComp Button!primary)
	a("!aom-upg-buy Button!primary", { gravity = { -1, 0 } })
	-- the cargo a measure takes: base's stock icons' gap (10)
	a("!aom-upg-needs > BoxLayout", { innerSpacing = { 10, 0 } })
	-- "how it works": a link (base's link colour) with the card's arrow
	a("Button!aom-upg-how", { padding = { 0, 0, 0, 0 }, gravity = { 0, 0 } })
	a("Button!aom-upg-how R::Component > BoxLayout", { innerSpacing = { 4, 0 } })
	a("!aom-upg-how TextView!aom-upg-how-text", { color = c.AccentLight })
	a("!aom-upg-how ImageView!aom-upg-how-arrow", { color = c.AccentLight, gravity = { 0, 0.5 } })
	return result
end
