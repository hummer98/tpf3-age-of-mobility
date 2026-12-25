-- The parts AoM's cards in base's entity windows (town, line, vehicle) are
-- built from, after the UI design (the design draft's "2. 町の窓" and
-- "3. 路線の窓・車両の窓", the notes on vanilla's UI ch. 10, tone A
-- "vanilla", D-20261117-12): base's own
-- widgets wherever base has one, so the cards look like base's and follow
-- the player's font size (font-scale-* classes only) and base's colours
-- (base's CSS classes, not colour values).
--
-- Pure: builtin and base's modules are passed in (recorders in the tests),
-- no game API. A base module that cannot be loaded is nil; every part then
-- falls back to plain builtin widgets, so a card still shows its numbers.
--
-- The card's data (text, numbers, which state) is built by the feature's
-- GUI script on the main thread; these functions only lay it out.
-- Kept beside logo.lua, which the cards also use: the files here are
-- there whether aom_window is on or not (content/core is the integrator's).
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"

local M = {}

-- base's icons (gui/entity_window/icons, 24x24 at 1x)
M.ICON = {
	check = "::/gui/entity_window/icons/circle_check.tga",
	house = "::/gui/entity_window/icons/building_house_arrow_up.tga",
	fare = "::/gui/entity_window/icons/preference_price.tga",
	speed = "::/gui/entity_window/icons/symbol_speed.tga",
	upkeep = "::/gui/entity_window/icons/symbol_dollar_gear.tga",
	pollution = "::/gui/entity_window/icons/symbol_pollution.tga",
	-- vanilla's vehicle window shows noise with it, after pollution
	-- (gui/entity_window/vehicle/vehicle.tl, build 40461)
	noise = "::/gui/entity_window/icons/symbol_noise.tga",
}

local function V(b) return b.type.Orientation.Vertical end
local function H(b) return b.type.Orientation.Horizontal end

-- base's modules the parts use, each nil when it cannot be loaded (the
-- plugin script calls this once, at load). defer: the plugin guard's
-- deferFields (core/plugin_guard.lua), which defers the recipes the parts
-- call, so that a failed render leaves no node outside the tree
function M.load(req, defer)
	local function get(path, names)
		local ok, m = pcall(req, path)
		m = ok and type(m) == "table" and m or nil
		if m and defer then m = defer(m, names) end
		return m
	end
	return {
		content_card = get("::/gui/main/content_card.tl", { "ContentCard" }),
		gui_react_util = get("::/gui/main/gui_react_util.tl", { "IconLabelIndicator" }),
		entity_window_util = get("::/gui/entity_window/entity_window_util.tl", { "ProgressDisplay" }),
	}
end

function M.vbox(b, children, class)
	return b.BoxLayout{ meta = class and { class = class } or nil, orientation = V(b), children = children }
end

function M.hbox(b, children, class)
	return b.BoxLayout{ meta = class and { class = class } or nil, orientation = H(b), children = children }
end

-- a text in one of base's sizes ("body", "headline", "annotation") and
-- base's text classes (warning, negative ...); tooltip optional
function M.text(b, s, size, more, tooltip)
	local class = "font-scale-" .. (size or "body") .. (more and (", " .. more) or "")
	return b.TextView{ meta = { class = class, tooltip = tooltip }, text = tostring(s or "") }
end

-- base's spacer: takes the free width of a row (default.css.lua
-- !horizontal-spacer gravity -1), so what follows sits at the right end
function M.spacer(b)
	return b.Component{ meta = { class = "horizontal-spacer" } }
end

-- An effect as base's boosters show theirs (industry_eow.script.tl
-- CargoBoosterRow): IconLabelIndicator (the icon, the "+30%" under it)
-- and the circle_check, green while it works and grey while it does not,
-- both coloured by base's own rules (entity_window.css.lua: !booster-widget
-- !boosted !boost-factor-indicator / !boost-tick-icon).
--   e = { icon, label, tooltip, on, class = more classes of the holder }
function M.effect(b, mods, e)
	local cls = e.on and "boosted" or ""
	local gru = mods and mods.gui_react_util
	local indicator
	if gru and gru.IconLabelIndicator then
		indicator = gru.IconLabelIndicator{
			meta = { class = "boost-factor-indicator" },
			iconPath = e.icon,
			label = tostring(e.label or ""),
			tooltip = e.tooltip,
		}
	else
		indicator = M.vbox(b, {
			b.ImageView{ meta = { tooltip = e.tooltip }, path = e.icon },
			M.text(b, e.label, "annotation", nil, e.tooltip),
		})
	end
	local function cell(item)
		return b.Component{ meta = { class = cls }, layout = M.hbox(b, { item }) }
	end
	return b.Component{
		meta = { class = "booster-widget" .. (e.class and (", " .. e.class) or "") },
		layout = M.hbox(b, {
			cell(indicator),
			cell(b.ImageView{ meta = { class = "boost-tick-icon" }, path = M.ICON.check }),
		}),
	}
end

-- A surcharge as an IconLabelIndicator in base's "negative" colour (the
-- label by base's labelFontColor, the icon by card_ui.css.lua
-- !aom-negative-indicator). e = { icon, label, tooltip }
function M.negative(b, mods, e)
	local gru = mods and mods.gui_react_util
	if gru and gru.IconLabelIndicator then
		return gru.IconLabelIndicator{
			meta = { class = "aom-negative-indicator" },
			iconPath = e.icon,
			label = tostring(e.label or ""),
			tooltip = e.tooltip,
			labelFontColor = "Negative",
		}
	end
	return M.vbox(b, {
		b.ImageView{ meta = { class = "aom-negative-icon", tooltip = e.tooltip }, path = e.icon },
		M.text(b, e.label, "annotation", "negative", e.tooltip),
	})
end

-- A bar as base's ProgressDisplay draws it in an entity window (25 high,
-- rounded, the text in it), inside a Component whose class picks the fill
-- colour (card_ui.css.lua). bar = { value 0..1, text, tooltip }
-- With both a text and a tooltip: base's ProgressDisplay puts the tooltip
-- on its two ProgressBars only, not on the TextView it lays over them
-- (entity_window_util.tl 1811-1851, build 40462), so the tooltip showed on
-- the bar but not over its text (the player's test play 2026-12-16). The
-- bars are then base's ProgressDisplay without the text, and the text is
-- laid over it here as base lays it (a FloatingLayoutChild v, h = 0.5, a
-- font-scale-annotation TextView), with the same tooltip. The bars stay
-- inside R::ProgressDisplay, so base's rules for them (25 high, margins,
-- colours: entity_window.css.lua 1071-1087) and AoM's
-- (!aom-aging-bar R::ProgressDisplay ProgressBar) still hold; copying
-- base's recipe into a plain layout would lose them
--
-- p = { value, extraValue, text, tooltip } as base's ProgressDisplay takes
-- them, and class: only when the text is laid over, the layout goes in a
-- Component of that class, for a caller whose place sizes base's
-- ProgressDisplay by CSS to size the overlay the same (a class on a bare
-- layout takes no size or padding: workers_gauge.lua, e2e 2026-12-15);
-- nil without base's ProgressDisplay. Shared with the freshness bar
-- (cargo_freshness/vehicle_eow.script.lua), which fills value and
-- extraValue its own way
function M.progressDisplay(b, ewu, p)
	if not (ewu and ewu.ProgressDisplay) then return nil end
	if p.text and p.tooltip and b.FloatingLayout and b.FloatingLayoutChild then
		local over = b.FloatingLayout{ children = {
			b.FloatingLayoutChild{ v = -1, h = -1, item = ewu.ProgressDisplay{ value = p.value, extraValue = p.extraValue, tooltip = p.tooltip } },
			b.FloatingLayoutChild{ v = 0.5, h = 0.5, item = b.TextView{ meta = { class = "font-scale-annotation", tooltip = p.tooltip }, text = p.text } },
		} }
		if p.class then return b.Component{ meta = { class = p.class }, layout = over } end
		return over
	end
	return ewu.ProgressDisplay{ value = p.value, extraValue = p.extraValue, text = p.text, tooltip = p.tooltip }
end

function M.progress(b, mods, bar, class)
	local ewu = mods and mods.entity_window_util
	local v = math.max(0, math.min(1, tonumber(bar.value) or 0))
	local item = M.progressDisplay(b, ewu, { value = v, extraValue = 0, text = bar.text, tooltip = bar.tooltip })
	if not item then
		item = b.ProgressBar{ meta = { class = "font-scale-annotation", tooltip = bar.tooltip }, value = v }
	end
	return b.Component{ meta = { class = class }, layout = M.hbox(b, { item }) }
end

-- The card: AoM's heading (the title, the AoM tag, base's heading line;
-- logo.lua) above base's ContentCard holding the rows, in the root layout
-- base's plugins use (box-plugin-vertical-space). Without base's
-- ContentCard, or without gameCtx when needCtx (ContentCard opens its
-- callouts through it), the rows in a plain layout under the heading.
-- The root is always a layout: a Component root fails base's C++
-- ("Recipe child must be a layout", seen in the game 2026-11-16).
--   p = { title, rows = { widget ... }, params = the plugin's params,
--         needCtx, localKey, more = { widget ... } }
-- more: rows under base's own separator line (ContentCard's
-- separatorBetweenExtraChildren, card-children-separator), nil or empty
-- for none
function M.card(b, mods, p)
	local params = p.params or {}
	local more = type(p.more) == "table" and #p.more > 0 and p.more or nil
	local cc = mods and mods.content_card
	local inner
	if cc and cc.ContentCard and (params.gameCtx ~= nil or not p.needCtx) then
		inner = cc.ContentCard{
			meta = p.localKey and { localKey = p.localKey } or nil,
			extraChildrenPermanent = more and { M.vbox(b, p.rows or {}), M.vbox(b, more) } or { M.vbox(b, p.rows or {}) },
			separatorBetweenExtraChildren = more and true or nil,
			gameCtx = params.gameCtx,
			showOnRightSide = params.showCalloutOnRightSide,
		}
	elseif more then
		inner = M.vbox(b, { M.vbox(b, p.rows or {}), b.Component{ meta = { class = "card-children-separator" } }, M.vbox(b, more) })
	else
		inner = M.vbox(b, p.rows or {})
	end
	return M.vbox(b, { logo.withHeading(b, p.title, inner) }, "box-plugin-vertical-space")
end

-- an empty root (no data, the feature off): a layout, as above
function M.empty(b)
	return M.vbox(b, {})
end

-- Why a button cannot be pressed (D-20261117-45), one way for every AoM
-- button: the button greyed (M.button), and its tooltip naming
-- every reason that holds, so fixing one does not read as enough; never
-- a warning line beside it. reasons: a list of short sentences in the
-- same tone ("所持金が足りません（$X 不足）"), no full stop; empty ones
-- skipped. One reason: itself; more: one a line, each after the bullet
-- of lang (core/text.lua bullet: "・" in Japanese, "- " else; lang nil:
-- the player's language, text.language). nil when there is none (the
-- button can be pressed).
function M.why(reasons, lang)
	local out = {}
	for _, r in ipairs(type(reasons) == "table" and reasons or {}) do
		if type(r) == "string" and r ~= "" then out[#out + 1] = r end
	end
	if #out == 0 then return nil end
	if #out == 1 then return out[1] end
	local head = text.bullet(lang or text.language())
	for i, r in ipairs(out) do out[i] = head .. r end
	return table.concat(out, "\n")
end

-- An AoM button whose text is its label, greyed with its reason (M.why)
-- when it cannot be pressed. The game shows no tooltip over a widget with
-- meta.enabled false (seen in the game 2026-12-18: a greyed "$X で導入"
-- showed none, the bar beside it did), so a button greyed for a reason
-- stays enabled, takes the class disabled (its grey: card_ui.css.lua
-- !aom-refused, as base greys a disabled one) and only its text is
-- disabled, as base's construction menu greys an item it refuses (the
-- item enabled with the class disabled, its icon disabled). Being
-- enabled, focus or Enter can press it: the press is dropped here.
-- With no reason (why nil or empty) a greyed button stays disabled as
-- before: there is no tooltip to keep.
--   p = { class (base's "primary" / "secondary" and our own, default
--         secondary), text, textClass (default font-scale-body), enabled,
--         why (the reason, M.why's text), tooltip (while it can be
--         pressed), onClick, focusable (meta.forceFocusable) }
function M.button(b, p)
	local refused = p.enabled == false and type(p.why) == "string" and p.why ~= ""
	local textMeta = { class = p.textClass or "font-scale-body" }
	if refused then textMeta.enabled = false end
	local class = p.class or "secondary"
	if refused then class = class .. ", disabled, aom-refused" end
	return b.Button{
		meta = { class = class, enabled = refused or p.enabled ~= false, tooltip = refused and p.why or (p.enabled ~= false and p.tooltip or nil),
			forceFocusable = p.focusable },
		content = b.TextView{ meta = textMeta, text = tostring(p.text or "") },
		onClick = function(...)
			if p.enabled == false or not p.onClick then return end
			return p.onClick(...)
		end,
	}
end

-- A key of a card's data for "has it changed" (plain tables of strings,
-- numbers and booleans; keys sorted, so the same data gives the same key)
function M.key(v, depth)
	depth = depth or 0
	if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
	if depth > 6 then return "{...}" end
	local ks = {}
	for k in pairs(v) do ks[#ks + 1] = k end
	table.sort(ks, function(a, c) return tostring(a) < tostring(c) end)
	local parts = {}
	for _, k in ipairs(ks) do parts[#parts + 1] = tostring(k) .. "=" .. M.key(v[k], depth + 1) end
	return "{" .. table.concat(parts, ",") .. "}"
end

return M
