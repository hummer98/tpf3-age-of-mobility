-- The town window's attraction line (town_banner.script.lua): base's
-- notification entry's look (notifications.css.lua, content_card.css.lua:
-- the card's surface tinted an opportunity's colour at base's High
-- transparency, the card's contour in BaseVeryLight, 8 below; inside,
-- the entry's button's padding and its text's margin),
-- since base's rules match only inside its NotificationWidgetEntry. The
-- colours are read from base's colour files, as base's stylesheets read
-- them; the values written out below only when they cannot be (the tests).
-- The selector names the Component (R::Component!cls): a bare !cls does
-- not match a classed Component (tf3_gui_modding_notes, 2026-11-27).
local ssu = require "::/gui/main/stylesheetutil.lua"

-- base's values, used only without the gres: Opportunity.Active = grape
-- (color_internal.lua), BaseVeryLight (default_colors.gres.lua), High
local FALLBACK_OPPORTUNITY = { 0x6F / 255, 0x2D / 255, 0xA8 / 255, 1.0 }
local FALLBACK_CONTOUR = { 0x43 / 255, 0x4e / 255, 0x59 / 255, 1.0 }
local FALLBACK_HIGH = 0.25
local NINE = { 0, 6, 26, 32 }

local function gres(path)
	local ok, d = pcall(function() return api.gui.genericRep.get(api.gui.genericRep.find(path)).data end)
	return ok and type(d) == "table" and d or nil
end

local function colour(c, fallback)
	if type(c) ~= "table" and type(c) ~= "userdata" then return fallback end
	local ok, v = pcall(function() return { c[1] or c.x, c[2] or c.y, c[3] or c.z, c[4] or c.w or 1 } end)
	if not ok or type(v[1]) ~= "number" or type(v[2]) ~= "number" or type(v[3]) ~= "number" then return fallback end
	return v
end

function data()
	local n = gres("::/game_mechanics/notifications/gui/notification_colors.gres")
	local opp = colour(n and type(n.Opportunity) == "table" and n.Opportunity.Active or nil, FALLBACK_OPPORTUNITY)
	local base = gres("::/gui/main/default_colors.gres") or {}
	local contour = colour(base.BaseVeryLight, FALLBACK_CONTOUR)
	local t = gres("::/gui/main/transparency.gres")
	local high = t and tonumber(t.High) or FALLBACK_HIGH
	local result = {}
	local a = ssu.makeAdder(result)
	a("R::Component!aom-attract-banner", {
		backgroundImage1 = { fileName = "::/gui/entity_window/design/card_surface.tga", horizontal = NINE, vertical = NINE },
		backgroundColor1 = { opp[1], opp[2], opp[3], high },
		borderImage = { fileName = "::/gui/entity_window/design/card_contour.tga", horizontal = NINE, vertical = NINE },
		borderColor = contour,
		margin = { 0, 0, 8, 0 },
		padding = { 8, 10, 8, 10 },
		gravity = { -1, 0 },
	})
	a("R::Component!aom-attract-banner TextView!aom-attract-banner-text", { margin = { 2, 0, 2, 0 } })
	return result
end
