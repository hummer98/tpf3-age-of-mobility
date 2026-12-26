-- The statistics tab's widgets (D-20261215-11, laid out anew by
-- D-20261225-02) from stats_view.model: the card with the figures at a
-- glance and the filter, then two columns twice: table 1 (balance by
-- mode) beside table 2 (costs), and table 3's two lists (the lines making a
-- loss, the best ones); over them all the company's records. builtin is passed in (a recorder in the tests);
-- pure: no game API, no state. The window (window.script.lua) keeps the
-- filter and takes the callbacks. The sizes are window.css.lua's aom-stat-*
-- classes.
local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"

local M = {}

-- base's line manager icon (gui/hud/icons, the mock's
-- i-line_vehicle_manager), at the texture's own size (guideline 15)
M.LINE_ICON = "::/gui/hud/icons/line_vehicle_manager.tga"
-- base's button looks (ui.lua M.SECONDARY): a framed button beside the
-- values of a row (guideline 15.2)
M.SECONDARY = "secondary"

local function sized(b, s, class, scale, tooltip)
	return b.TextView{ meta = { class = class .. ", font-scale-" .. scale, tooltip = tooltip }, text = tostring(s or "") }
end

local function text(b, s, class, tooltip) return sized(b, s, class, "body", tooltip) end

local function row(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = children }
end

local function column(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = children }
end

local function box(b, class, layout)
	return b.Component{ meta = { class = class }, layout = layout }
end

local function space(b, class) return b.Component{ meta = { class = class } } end

-- a table row: the header's (no ground) or the i-th on the alternating ground
local function tableRow(b, i, cells)
	local class = i == 0 and "aom-stat-head" or (i % 2 == 1 and "aom-stat-odd" or "aom-stat-even")
	return box(b, class, row(b, cells))
end

-- a class with its colour's (stats_view's "pos" / "neg")
local function coloured(class, cls)
	return class .. (cls and (", aom-stat-" .. cls) or "")
end

-- base's ProgressBar of length v (0..1)
local function bar(b, v, class)
	return b.ProgressBar{ meta = { class = class }, value = math.max(0, math.min(1, v or 0)) }
end

-- a column of the page: a card's title (the window's section title, gold,
-- its heading line), then its rows on base's card ground. col: the width
-- (window.css.lua ST.SPLIT)
local function cardColumn(b, ui, col, title, rows)
	return box(b, "aom-stat-col-" .. col, column(b, {
		ui.sectionTitle(b, title, "aom-section-title", "aom-stat-heading-" .. col),
		box(b, "aom-stat-card", column(b, rows)),
	}))
end

-- the filter (base's ComboBox, one per option: aom-ui's choice over the
-- mock's segmented buttons, five options do not fit). Its items keyed by
-- their option and words, so a list that changed is made anew (base's
-- closed box kept an old item's text, TF3ナレッジ gui.md)
local function filter(b, model, chosen, onFilter)
	local items, keys = {}, {}
	for _, o in ipairs(model.options) do
		keys[#keys + 1] = o.key .. "=" .. o.label
		items[#items + 1] = b.ComboBoxItem{ meta = { localKey = "aom-stat-opt-" .. o.key .. "-" .. o.label }, value = o.key,
			content = b.TextView{ meta = { class = "font-scale-body" }, text = o.label } }
	end
	return box(b, "aom-stat-filter-cell", row(b, {
		b.ComboBox{ meta = { class = "aom-stat-filter", localKey = "aom-stat-filter-" .. table.concat(keys, "|") }, items = items, value = chosen,
			onValueChange = function(v)
				v = tostring(v)
				if v ~= chosen and onFilter then onFilter(v) end
			end },
	}))
end

-- The card on top: the figures side by side, the filter right of them. Laid
-- out in rows (titles, values, the grey lines), not a column a figure, so
-- the values stay on one line where a title wraps or the balance's font is
-- larger; a row nothing is in is left out.
local function topCard(b, items, filterBox)
	local function line(cell)
		local cells = {}
		for i, it in ipairs(items) do
			if i > 1 then cells[#cells + 1] = space(b, "aom-stat-top-line") end
			cells[#cells + 1] = box(b, "aom-stat-top-cell", row(b, { cell(it) }))
		end
		return box(b, "aom-stat-top-row", row(b, cells))
	end
	local rows = {
		line(function(it)
			if not it.badge then return sized(b, it.title, "aom-stat-top-note", "annotation") end
			return box(b, "aom-stat-top-tag", row(b, { logo.badge(b, "aom-stat-badge"), sized(b, it.title, "aom-stat-top-tagged", "annotation") }))
		end),
		line(function(it)
			return sized(b, it.value, coloured("aom-stat-top-value", it.cls), it.key == "balance" and "title-1" or "headline")
		end),
	}
	for _, field in ipairs({ "sub", "extra" }) do
		local any = false
		for _, it in ipairs(items) do any = any or it[field] ~= nil end
		if any then rows[#rows + 1] = line(function(it) return sized(b, it[field], "aom-stat-top-note", "annotation") end) end
	end
	return box(b, "aom-stat-top", row(b, { column(b, rows), space(b, "aom-stat-top-line"), filterBox }))
end

-- table 1: the balance by mode, each with its income's bar over its cost's
local function table1(b, t1)
	-- the bars' header is their legend; it takes the name's empty header too
	local rows = {}
	local head = { box(b, "aom-stat-key", row(b, {
		space(b, "aom-spacer"),
		space(b, "aom-stat-swatch-income"), sized(b, t1.legend.income, "aom-stat-key-text, aom-cell-header", "annotation"),
		space(b, "aom-stat-swatch-cost"), sized(b, t1.legend.cost, "aom-stat-key-text, aom-cell-header", "annotation"),
	})) }
	-- the last column, the balance, holds a sign too
	local function class(i, n) return i == n and "aom-stat-t1-signed" or "aom-stat-t1-num" end
	for i = 2, #t1.header do head[#head + 1] = text(b, t1.header[i], class(i, #t1.header) .. ", aom-cell-header") end
	rows[1] = tableRow(b, 0, head)
	local function add(i, r, bars)
		local cells = { text(b, r.name, "aom-stat-t1-name"), bars }
		for k, s in ipairs(r.cells) do cells[#cells + 1] = text(b, s, coloured(class(k, #r.cells), r.cls[k])) end
		rows[#rows + 1] = tableRow(b, i, cells)
	end
	for i, r in ipairs(t1.rows) do
		-- (the game's own subsidies: neither an income nor a cost, no bars)
		add(i, r, not r.incomeBar and space(b, "aom-stat-t1-bars") or box(b, "aom-stat-t1-bars", column(b, { bar(b, r.incomeBar, "aom-stat-bar-income"), bar(b, r.costBar, "aom-stat-bar-cost") })))
	end
	add(#t1.rows + 1, t1.total, space(b, "aom-stat-t1-bars"))
	return rows
end

-- table 2: where the money goes. narrow: beside the wider table 1
local function table2(b, t2, narrow)
	if t2.message then return { tableRow(b, 1, { text(b, t2.message, "aom-stat-msg") }) } end
	local n = narrow and "-narrow" or ""
	local rows = {}
	for i, r in ipairs(t2.rows) do
		local words = { text(b, r.name, "aom-stat-t2-label" .. n) }
		if r.note then words[2] = sized(b, r.note, "aom-stat-t2-note" .. n, "annotation") end
		rows[i] = tableRow(b, i, {
			box(b, "aom-stat-t2-name" .. n, row(b, { r.aom and logo.badge(b, "aom-stat-badge") or space(b, "aom-stat-badge-space"), column(b, words) })),
			bar(b, r.bar, "aom-stat-bar" .. n), text(b, r.amount, "aom-stat-num", r.tip), text(b, r.share, "aom-stat-share"),
		})
	end
	return rows
end

-- One list of table 3: the header and the lines, or the one row of a list
-- without lines (calculating, none, "-"). onLine(id): the line window's
-- button
local function lineList(b, t3, list, tip, onLine)
	local h = t3.header
	local function class(name) return "aom-stat-t3-" .. name .. "-" .. t3.class end
	local rows = { tableRow(b, 0, {
		text(b, h[1], class("name") .. ", aom-cell-header"), space(b, "aom-stat-t3-mode"),
		text(b, h[3], class("veh") .. ", aom-cell-header"), text(b, h[4], class("num") .. ", aom-cell-header"),
		text(b, h[5], class("num") .. ", aom-cell-header"), text(b, h[6], class("signed") .. ", aom-cell-header"),
		space(b, "aom-stat-t3-btn"),
	}) }
	if list.message then
		rows[#rows + 1] = tableRow(b, 1, { text(b, list.message, "aom-stat-msg") })
		return rows
	end
	for i, r in ipairs(list.rows) do
		local id = r.id
		-- the column's width is in its class, the size in base's alone
		local function amount(key, cls) return sized(b, r[key], cls, r.small[key] and "annotation" or "body") end
		rows[#rows + 1] = tableRow(b, i, {
			text(b, r.name, class("name")),
			-- the mode's name in the icon's tooltip (D-20261225-02)
			r.icon and b.Component{ meta = { class = "aom-stat-t3-mode", tooltip = r.mode },
				layout = row(b, { b.ImageView{ meta = { class = "aom-stat-t3-icon" }, path = r.icon } }) } or space(b, "aom-stat-t3-mode"),
			text(b, r.vehicles, class("veh")), amount("income", class("num")), amount("cost", class("num")),
			amount("balance", coloured(class("signed"), r.balanceCls)),
			box(b, "aom-stat-t3-btn", row(b, { b.Button{
				meta = { class = "aom-stat-open, " .. M.SECONDARY, tooltip = tip },
				content = b.ImageView{ meta = { class = "aom-stat-open-icon" }, path = M.LINE_ICON },
				onClick = function() if onLine then onLine(id) end end,
			} })),
		})
	end
	return rows
end

-- The company's records (extras.records) side by side: the speed, the train
-- that ran it, its line (the name of then: the line may be gone, so no
-- button) and the year; a record not set yet is a "-" alone.
local function records(b, items)
	local out = {}
	for i, it in ipairs(items) do
		local value = { sized(b, it.value, "aom-stat-rec-value", "title-0", it.tip) }
		if it.unit then value[2] = text(b, it.unit, "aom-stat-rec-unit") end
		local rows = { sized(b, it.title, "aom-stat-rec-note", "annotation"), row(b, value) }
		if it.vehicle or it.picture then
			local train = {}
			if it.picture then
				train[1] = b.ImageView{ meta = { class = "aom-stat-rec-icon" }, path = it.picture,
					scaling = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil }
			end
			if it.vehicle then train[#train + 1] = text(b, it.vehicle, "aom-stat-rec-train") end
			rows[#rows + 1] = row(b, train)
		end
		if it.line then rows[#rows + 1] = text(b, it.line, "aom-stat-rec-line") end
		if it.year then rows[#rows + 1] = sized(b, it.year, "aom-stat-rec-note", "annotation") end
		out[i] = box(b, "aom-stat-rec", column(b, rows))
	end
	return { row(b, out) }
end

-- The tab's page. model: stats_view.model; sel.statsFilter: the option
-- chosen (stats_view.filterOf picks all when it is not one); cb: {
-- onStatsFilter(key), onLine(id) }; ui: ui.lua (its sectionTitle); recs:
-- extras.records (nil: no card), over the rest, in sight without scrolling.
function M.content(b, model, sel, cb, ui, recs)
	cb = cb or {}
	local chosen = statsView.filterOf(model, type(sel) == "table" and sel.statsFilter or nil)
	local t1, t2, t3 = model.t1, model.t2[chosen], model.t3[chosen]
	local lists = {}
	for i, list in ipairs(t3.lists) do
		lists[i] = cardColumn(b, ui, i == 1 and "l" or "r", list.title, lineList(b, t3, list, model.openTip, cb.onLine))
	end
	local out = {}
	if recs then out[1] = cardColumn(b, ui, "full", recs.title, records(b, recs.items)) end
	for _, part in ipairs({
		topCard(b, model.card[chosen], filter(b, model, chosen, cb.onStatsFilter)),
		row(b, {
			cardColumn(b, ui, t1.subsidy and "wide" or "l", t1.title, table1(b, t1)),
			cardColumn(b, ui, t1.subsidy and "narrow" or "r", t2.title, table2(b, t2, t1.subsidy)),
		}),
		row(b, lists),
	}) do out[#out + 1] = part end
	return column(b, out)
end

return M
