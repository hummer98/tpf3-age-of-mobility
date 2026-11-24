local T = ...

-- aom_window/card_ui.lua (the parts of AoM's town, line and vehicle cards) and
-- its stylesheet card_ui.css.lua.

local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"

local function builtin()
	return setmetatable({ type = { Orientation = { Vertical = "v", Horizontal = "h" } } }, { __index = function(_, name)
		return function(p) local t = { w = name }; for k, v in pairs(p or {}) do t[k] = v end; return t end
	end })
end

local function recorder(kind)
	return function(p) local t = { w = kind }; for k, v in pairs(p or {}) do t[k] = v end; return t end
end

local function css(api_gui)
	local rules = {}
	local env = setmetatable({}, { __index = _G })
	env.api = { gui = api_gui }
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/card_ui.css.lua", "t", env))()
	env.data()
	return rules
end

T.test("load: base's modules by path, nil for one that cannot be loaded", function()
	local got = {}
	local m = ui.load(function(p)
		got[#got + 1] = p
		if p == "::/gui/main/content_card.tl" then return { ContentCard = 1 } end
		if p == "::/gui/main/gui_react_util.tl" then return 5 end
		error("no " .. p)
	end)
	T.eq(m.content_card.ContentCard, 1)
	T.eq(m.gui_react_util, nil, "not a table")
	T.eq(m.entity_window_util, nil, "raised")
	T.eq(#got, 3)
end)

T.test("effect: base's booster look, boosted cells while on; plain icon and label without gui_react_util", function()
	local b = builtin()
	local mods = { gui_react_util = { IconLabelIndicator = recorder("ILI") } }
	local on = ui.effect(b, mods, { icon = "i.tga", label = "+5%", tooltip = "t", on = true })
	T.eq(on.meta.class, "booster-widget")
	T.eq(ui.effect(b, mods, { icon = "i.tga", class = "aom-effect" }).meta.class, "booster-widget, aom-effect")
	local cells = on.layout.children
	T.eq(#cells, 2)
	T.eq(cells[1].meta.class, "boosted")
	T.eq(cells[2].meta.class, "boosted")
	local ili = cells[1].layout.children[1]
	T.eq(ili.w, "ILI")
	T.eq(ili.meta.class, "boost-factor-indicator")
	T.eq(ili.iconPath, "i.tga"); T.eq(ili.label, "+5%"); T.eq(ili.tooltip, "t")
	local tick = cells[2].layout.children[1]
	T.eq(tick.meta.class, "boost-tick-icon")
	T.eq(tick.path, ui.ICON.check)
	local off = ui.effect(b, mods, { icon = "i.tga", label = "+0%", on = false })
	T.eq(off.layout.children[1].meta.class, "")
	-- no gui_react_util, no label: still a layout of an icon and a text
	local plain = ui.effect(b, nil, { icon = "i.tga" })
	local inner = plain.layout.children[1].layout.children[1]
	T.eq(inner.w, "BoxLayout")
	T.eq(inner.children[1].path, "i.tga")
	T.eq(inner.children[2].text, "")
end)

T.test("negative, progress and text: base's widgets, or plain ones without", function()
	local b = builtin()
	local mods = { gui_react_util = { IconLabelIndicator = recorder("ILI") }, entity_window_util = { ProgressDisplay = recorder("PD") } }
	local n = ui.negative(b, mods, { icon = "g.tga", label = "+7%", tooltip = "x" })
	T.eq(n.labelFontColor, "Negative")
	T.eq(n.meta.class, "aom-negative-indicator")
	local pn = ui.negative(b, {}, { icon = "g.tga", label = "+7%" })
	T.eq(pn.children[1].meta.class, "aom-negative-icon")
	T.eq(pn.children[2].meta.class, "font-scale-annotation, negative")
	local p = ui.progress(b, mods, { value = 1.7, text = "a" }, "cls")
	T.eq(p.meta.class, "cls")
	T.eq(p.layout.children[1].w, "PD")
	T.eq(p.layout.children[1].value, 1, "clamped")
	T.eq(ui.progress(b, mods, { value = "x" }, "cls").layout.children[1].value, 0, "not a number")
	T.eq(ui.progress(b, nil, { value = 0.5 }, "cls").layout.children[1].w, "ProgressBar")
	local t = ui.text(b, nil, "annotation", "warning", "tip")
	T.eq(t.text, "")
	T.eq(t.meta.class, "font-scale-annotation, warning")
	T.eq(t.meta.tooltip, "tip")
	T.eq(ui.text(b, 5).meta.class, "font-scale-body")
end)

T.test("card: the heading with the AoM tag over base's ContentCard; plain rows without it or without gameCtx when needed", function()
	local b = builtin()
	local mods = { content_card = { ContentCard = recorder("CC") } }
	local rows = { b.TextView{ text = "r" } }
	local c = ui.card(b, mods, { title = "T", rows = rows, params = { gameCtx = {}, showCalloutOnRightSide = true }, localKey = "k" })
	T.eq(c.w, "BoxLayout")
	T.eq(c.meta.class, "box-plugin-vertical-space")
	local box = c.children[1]
	T.eq(box.children[1].meta.class, "aom-card-heading")
	T.eq(box.children[1].layout.children[1].text, "T")
	local cc = box.children[2]
	T.eq(cc.w, "CC")
	T.eq(cc.title, nil)
	T.eq(cc.meta.localKey, "k")
	T.eq(cc.showOnRightSide, true)
	T.eq(cc.extraChildrenPermanent[1].children[1].text, "r")
	-- needCtx without gameCtx: the rows plain under the heading
	local plain = ui.card(b, mods, { title = "T", rows = rows, params = {}, needCtx = true })
	T.eq(plain.children[1].children[2].w, "BoxLayout")
	-- not needed: ContentCard anyway
	T.eq(ui.card(b, mods, { title = "T", rows = rows }).children[1].children[2].w, "CC")
	-- no content_card at all
	T.eq(ui.card(b, nil, { title = "T" }).children[1].children[2].w, "BoxLayout")
	T.eq(ui.empty(b).w, "BoxLayout")
end)

T.test("key: the same data gives the same key whatever the order; a change gives another; cycles stop", function()
	T.eq(ui.key({ a = 1, b = { "x", true } }), ui.key({ b = { "x", true }, a = 1 }))
	T.truthy(ui.key({ a = 1 }) ~= ui.key({ a = "1" }), "type counts")
	T.truthy(ui.key({ a = { b = "x" } }) ~= ui.key({ a = { b = "y" } }))
	T.eq(ui.key(nil), "nil:nil")
	local loop = {}
	loop.self = loop
	T.truthy(type(ui.key(loop)) == "string", "a cycle does not recurse forever")
end)

T.test("css: the bars' fill, the surcharge tint, the faded cargo, the icon width; colours from base's gres, else base's values", function()
	-- no gres (the tests): base's values written out
	local r = css(nil)
	local fare = r["ProgressBar!aom-fare-bar"]
	T.eq(fare.size[2], 25)
	T.near(fare.color[1], 0x62 / 255, 1e-9)
	T.near(fare.backgroundColor1[1], 0x43 / 255, 1e-9)
	T.near(r["!aom-aging-bar R::ProgressDisplay ProgressBar"].color[1], 0xda / 255, 1e-9)
	T.truthy(r["R::EntityWindowContent !aom-aging-bar R::ProgressDisplay ProgressBar"])
	T.eq(r["!aom-aging-bar"].gravity[1], -1, "across the card")
	-- a row's text that takes the free width; the tier with a gap before it
	T.eq(r["TextView!aom-grow"].gravity[1], -1)
	T.eq(r["TextView!aom-fare-tier"].gravity[1], -1)
	T.eq(table.concat(r["TextView!aom-fare-tier"].margin, ","), "0,0,0,8")
	-- the rows moved under the top and clock rows, their left edges on the texts
	T.eq(table.concat(r["TextView!aom-fare-speed-name"].margin, ","), "0,0,4,24")
	T.eq(table.concat(r["TextView!aom-fare-est-tier"].margin, ","), "0,0,2,26")
	T.eq(r["!aom-effect"].gravity[1], 0, "the effect takes no free width")
	T.eq(r["!aom-effect Component"].gravity[1], 0, "nor its cells")
	T.eq(r["!aom-grow-box"].gravity[1], -1)
	-- a grey note: base's NeutralLight
	T.near(r["TextView!aom-note"].color[1], 0xb3 / 255, 1e-9)
	T.near(r["!aom-negative-indicator ImageView"].color[1], 0xf0 / 255, 1e-9)
	T.truthy(r["ImageView!aom-negative-icon"])
	T.eq(r["ImageView!aom-cargo-missing"].color[4], 0.25)
	T.eq(r["!aom-prosperity-cargos"].maxSize[1], 400 - 20 - 68 - 40)
	T.eq(r["!aom-prosperity-cargos FlowLayout"].innerSpacing[1], 10)
	-- with base's gres: its colours by name
	local colors = { Warning = { 0.1, 0.2, 0.3, 1 } }
	local gui = { genericRep = {
		find = function(p) return p end,
		get = function(p)
			if p == "::/gui/main/default_colors.gres" then return { data = colors } end
			if p == "::/gui/main/transparency.gres" then return { data = { High = 0.3 } } end
		end,
	} }
	r = css(gui)
	T.eq(r["!aom-aging-bar R::ProgressDisplay ProgressBar"].color, colors.Warning)
	T.eq(r["ImageView!aom-cargo-missing"].color[4], 0.3)
	T.near(r["ProgressBar!aom-fare-bar"].color[1], 0x62 / 255, 1e-9, "a colour the gres lacks: base's value")
end)
