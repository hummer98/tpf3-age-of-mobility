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

T.test("progress: the bar's tooltip over its text too (base's ProgressDisplay gives it the bars only)", function()
	local b = builtin()
	local mods = { entity_window_util = { ProgressDisplay = recorder("PD") } }
	local p = ui.progress(b, mods, { value = 1.7, text = "10/10年", tooltip = "tip" }, "aom-aging-bar")
	T.eq(p.meta.class, "aom-aging-bar", "the holder as before")
	local fl = p.layout.children[1]
	T.eq(fl.w, "FloatingLayout")
	T.eq(fl.meta, nil, "no class of the freshness bar's (card_ui.progressDisplay's class)")
	T.eq(#fl.children, 2)
	local bars, over = fl.children[1], fl.children[2]
	T.eq(bars.w, "FloatingLayoutChild")
	T.eq(bars.v, -1); T.eq(bars.h, -1)
	-- the bars: base's ProgressDisplay (its R:: rules), the tooltip on its two ProgressBars, no text of its own
	T.eq(bars.item.w, "PD")
	T.eq(bars.item.value, 1, "clamped")
	T.eq(bars.item.extraValue, 0)
	T.eq(bars.item.tooltip, "tip")
	T.eq(bars.item.text, nil, "the text is drawn once, over it")
	-- the text: where and how base lays it, with the same tooltip
	T.eq(over.w, "FloatingLayoutChild")
	T.eq(over.v, 0.5); T.eq(over.h, 0.5)
	T.eq(over.item.w, "TextView")
	T.eq(over.item.text, "10/10年")
	T.eq(over.item.meta.class, "font-scale-annotation")
	T.eq(over.item.meta.tooltip, "tip")
end)

T.test("progress: without a tooltip, a text, or base's FloatingLayout: base's ProgressDisplay as before", function()
	local b = builtin()
	local mods = { entity_window_util = { ProgressDisplay = recorder("PD") } }
	local p = ui.progress(b, mods, { value = 0.5, text = "5/10年" }, "cls").layout.children[1]
	T.eq(p.w, "PD"); T.eq(p.text, "5/10年"); T.eq(p.tooltip, nil)
	p = ui.progress(b, mods, { value = 0.5, tooltip = "tip" }, "cls").layout.children[1]
	T.eq(p.w, "PD"); T.eq(p.tooltip, "tip"); T.eq(p.text, nil)
	local plain = { type = b.type }
	for _, k in ipairs({ "Component", "BoxLayout", "ProgressBar", "TextView" }) do plain[k] = b[k] end
	p = ui.progress(plain, mods, { value = 0.5, text = "5/10年", tooltip = "tip" }, "cls").layout.children[1]
	T.eq(p.w, "PD", "no FloatingLayout: base's ProgressDisplay")
	T.eq(p.text, "5/10年"); T.eq(p.tooltip, "tip")
	p = ui.progress(plain, nil, { value = 0.5, text = "5/10年", tooltip = "tip" }, "cls").layout.children[1]
	T.eq(p.w, "ProgressBar"); T.eq(p.meta.tooltip, "tip")
end)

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
	-- the ageing bar within the lifespan: across the card, base's own colour
	T.eq(r["!aom-aging-gauge"].gravity[1], -1, "across the card")
	for sel in pairs(r) do T.truthy(not (sel:find("aom-aging-gauge", 1, true) and sel:find("ProgressBar", 1, true)), sel) end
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

-- the classes of a node
local function classes(node)
	local out = {}
	for part in tostring(node and node.meta and node.meta.class or ""):gmatch("[^,%s]+") do out[part] = true end
	return out
end

T.test("regression (2026-12-18, D-20261117-45): button - greyed for a reason, it stays enabled with the class disabled, so the game shows its tooltip; only its text is disabled; a press does nothing", function()
	local b = builtin()
	local pressed = 0
	local p = ui.button(b, { class = "primary, aom-pay-button", text = "$1,857,101 で導入", textClass = "font-scale-body",
		enabled = false, why = "・a\n・b", onClick = function() pressed = pressed + 1 end })
	T.eq(p.w, "Button")
	-- the game shows no tooltip over a disabled widget (seen in the game: a
	-- greyed "$X で導入" showed none, 2026-12-18)
	T.eq(p.meta.enabled, true, "enabled for its tooltip")
	T.eq(p.meta.tooltip, "・a\n・b", "every reason")
	local c = classes(p)
	T.truthy(c.disabled, "the class disabled")
	T.truthy(c["aom-refused"], "AoM's grey (card_ui.css.lua) on AoM's buttons only")
	T.truthy(c.primary); T.truthy(c["aom-pay-button"], "its own classes kept")
	T.eq(p.content.w, "TextView")
	T.eq(p.content.text, "$1,857,101 で導入")
	T.eq(p.content.meta.enabled, false, "the text greyed as base's construction menu greys an item's icon")
	T.eq(p.content.meta.class, "font-scale-body")
	-- enabled now, so focus or Enter can press it: the press is held back here
	p.onClick()
	T.eq(pressed, 0, "a press does nothing")
end)

T.test("button: one that can be pressed, or greyed with no reason, as before", function()
	local b = builtin()
	local got = {}
	local function on(...) got[#got + 1] = select("#", ...) end
	-- pressable: its class, enabled, its own tooltip, the text not disabled
	local p = ui.button(b, { class = "secondary", text = "撤去", tooltip = "any time", onClick = on, focusable = true })
	T.eq(p.meta.class, "secondary", "no class disabled")
	T.eq(p.meta.enabled, true)
	T.eq(p.meta.tooltip, "any time")
	T.eq(p.meta.forceFocusable, true)
	T.eq(p.content.meta.enabled, nil)
	T.eq(p.content.meta.class, "font-scale-body", "base's body size by default")
	p.onClick()
	T.eq(#got, 1, "a press goes through")
	p = ui.button(b, { class = "primary", text = "x", enabled = true, onClick = on })
	T.eq(p.meta.enabled, true); T.eq(p.meta.tooltip, nil)
	-- greyed with no reason given (an empty one is none): disabled as
	-- before, no tooltip, a press does nothing
	for _, why in ipairs({ false, "" }) do
		p = ui.button(b, { class = "primary, aom-pay-button", text = "x", enabled = false, why = why or nil, tooltip = "t", onClick = on })
		T.eq(p.meta.enabled, false, tostring(why))
		T.eq(p.meta.tooltip, nil, "no reason: no tooltip")
		T.eq(p.meta.class, "primary, aom-pay-button")
		T.eq(p.content.meta.enabled, nil)
		p.onClick()
		T.eq(#got, 1, "a press does nothing")
	end
	-- no onClick: a press is harmless
	ui.button(b, { text = "x" }).onClick()
	ui.button(b, { text = "x", enabled = false, why = "w" }).onClick()
	T.eq(ui.button(b, { text = "x" }).meta.class, "secondary", "base's secondary by default")
end)

T.test("css: a button greyed for a reason (card_ui.button) looks as base's disabled one, also under the mouse and pressed", function()
	local r = css(nil)
	for _, st in ipairs({ "", ":hover", ":active" }) do
		-- primary: NeutralDark ground (default.css.lua 91-94), no border
		local p = r["Button!aom-refused!primary!disabled" .. st]
		T.truthy(p, "primary" .. st)
		T.near(p.backgroundColor1[1], 0.302, 1e-3, "NeutralDark")
		T.eq(p.borderColor[4], 0, "Invisible")
		-- secondary: NeutralDark border (default.css.lua 116-119), no ground
		local s = r["Button!aom-refused!secondary!disabled" .. st]
		T.truthy(s, "secondary" .. st)
		T.near(s.borderColor[1], 0.302, 1e-3, "NeutralDark")
		T.eq(s.backgroundColor1[4], 0, "Invisible")
	end
	-- the words: NeutralVeryDark on primary (default.css.lua 96-101),
	-- NeutralDark on secondary (builtin.css.lua 268-275)
	T.near(r["Button!aom-refused!primary!disabled Button::Layout TextView"].color[1], 0.2, 1e-3)
	T.near(r["Button!aom-refused!secondary!disabled Button::Layout TextView"].color[1], 0.302, 1e-3)
end)
