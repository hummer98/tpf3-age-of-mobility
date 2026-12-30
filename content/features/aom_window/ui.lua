-- The AoM window's widget tree from a view.lua snapshot. builtin is
-- passed in (ug_require "::/gui/main/builtin.lua" in the game, a recorder
-- in the tests), so the layout is testable without react. Pure: no game
-- API, no state; window.script.lua keeps the selection and calls back.
local M = {}

local logo = require "hummer_age_of_mobility::/features/aom_window/logo.lua"
local cardUi = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"
local paperUi = require "hummer_age_of_mobility::/features/aom_window/paper_ui.lua"
local statsUi = require "hummer_age_of_mobility::/features/aom_window/stats_ui.lua"
local valuesUi = require "hummer_age_of_mobility::/features/aom_window/values_ui.lua"

-- decade buttons per row on the era tab (14 decades from 1900 to 2030
-- in two full rows of the page)
M.DECADES_PER_ROW = 7

-- class: our own first (the stylesheets and the tests key on it), then
-- base's font class: font-scale-body unless the class says another
-- (gui/main/font_scaling.css.lua; no fontSize of our own, so the text
-- follows the player's small / medium / large setting)
-- anyFont: true for a text not in the player's language, drawn in the
-- game's font for Asian and European characters (base does so for mod
-- names); nil leaves the field out, so the usual font stays
local function text(b, s, class, anyFont)
	class = class or "aom-text"
	if not class:find("font%-scale%-") then class = class .. ", font-scale-body" end
	return b.TextView{ meta = { class = class }, text = tostring(s or ""), useUnicodeCompatibilityFont = anyFont }
end

local function row(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = children }
end

local function column(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = children }
end

-- A section's title as base's ContentCard draws a title-only card
-- (content_card.tl: the title in font-scale-headline and its
-- heading line to the right; the colours are the stylesheets'), built
-- here because this module is pure
-- (no react recipe) and the era popup's lists put their count beside it.
-- class: of the title row (its margins); extra: widgets after the title.
function M.sectionTitle(b, title, class, textClass, extra)
	local children = { text(b, title, (textClass or "aom-heading") .. ", font-scale-headline") }
	for _, w in ipairs(extra or {}) do children[#children + 1] = w end
	children[#children + 1] = b.ImageView{ meta = { class = "aom-title-decor" }, path = logo.CARD_DECOR }
	return b.Component{ meta = { class = class or "aom-section-title" }, layout = row(b, children) }
end

-- Base's button looks (gui/main/default.css.lua): "primary" filled with
-- the accent colour for the page's next step, "secondary" an accent frame
-- for the rest. A plain Button shows its frame only under the mouse, and
-- the window's buttons read as text (decision 2026-11-16).
M.PRIMARY = "primary"
M.SECONDARY = "secondary"

-- 1-based index of value in list by field, -1 when not there (no selection)
local function indexOf(list, field, value)
	for i, x in ipairs(list or {}) do
		if x[field] == value then return i end
	end
	return -1
end
M.indexOf = indexOf

-- the About page's tab key (view.ABOUT_TAB; ui.lua reads no view)
local ABOUT_KEY = "about"
M.ABOUT_KEY = ABOUT_KEY

-- a row on base's table ground, alternating (statistics window:
-- BaseLight / BaseMedium; window.css.lua aom-stripe-odd / -even)
local function striped(b, i, widget)
	return b.Component{ meta = { class = i % 2 == 1 and "aom-stripe-odd" or "aom-stripe-even" }, layout = row(b, { widget }) }
end
M.striped = striped
M.text, M.row, M.column = text, row, column

local function tableBlock(b, blk, out)
	-- wide: a table of words in two columns (the era tab's cultural
	-- regions), whose cells wrap at their own width; they take the text
	-- width 1 : 2 (aom-wcell-third / -twothirds)
	local first, other = "aom-cell-first", "aom-cell"
	if blk.wide then first, other = "aom-wcell-third", "aom-wcell-twothirds" end
	-- blk.weights: each column's share of the text width (aom-w<k>of<n>,
	-- n the sum, at most M.MAX_PARTS; the UI review 28). Every table but the
	-- wide one has them today; the plain cells stay for weights that do not
	-- add up to a class there is: a cell of no class has no width, and its
	-- columns would not line up
	local weights = type(blk.weights) == "table" and blk.weights or nil
	local parts = 0
	for _, w in ipairs(weights or {}) do parts = parts + w end
	if parts < 1 or parts > M.MAX_PARTS then weights = nil end
	local function cells(list, header)
		local cs = {}
		for i, c in ipairs(list) do
			local cls = weights and weights[i] and ("aom-w" .. weights[i] .. "of" .. parts) or (i == 1 and first or other)
			cs[#cs + 1] = text(b, c, cls .. (header and ", aom-cell-header" or ""))
		end
		return row(b, cs)
	end
	if blk.header then out[#out + 1] = cells(blk.header, true) end
	for i, r in ipairs(blk.rows or {}) do
		out[#out + 1] = blk.striped and striped(b, i, cells(r, false)) or cells(r, false)
	end
end

-- the decade buttons, a few per row; a click opens that decade's popup
-- (cb.onDecade). The introduction itself is not in the tab: it is the
-- popup's (M.eraPopup)
local function eras(b, snap, cb, out)
	if #(snap.eras or {}) == 0 then
		out[#out + 1] = text(b, snap.erasNone or "-")
		return
	end
	if snap.erasHint then out[#out + 1] = text(b, snap.erasHint, "aom-small, font-scale-annotation") end
	local per = M.DECADES_PER_ROW
	local line = {}
	for i, e in ipairs(snap.eras) do
		local d = e.decade
		line[#line + 1] = b.Button{
			meta = { class = "aom-decade, " .. M.SECONDARY },
			content = text(b, e.label, "aom-decade-text"),
			onClick = function() if cb.onDecade then cb.onDecade(d) end end,
		}
		if #line == per or i == #snap.eras then
			out[#out + 1] = row(b, line)
			line = {}
		end
	end
end

-- the buttons that open a one-off event's window or an extra edition again
-- (view.lua "again": the rows as they fit), looking as the decades'
local function again(b, blk, cb, out)
	out[#out + 1] = text(b, blk.hint, "aom-small, font-scale-annotation")
	for _, list in ipairs(blk.rows) do
		local line = {}
		for i, e in ipairs(list) do
			local key = e.key
			line[i] = b.Button{
				meta = { class = "aom-decade, " .. M.SECONDARY },
				content = text(b, e.label, "aom-decade-text"),
				onClick = function() if cb.onAgain then cb.onAgain(key) end end,
			}
		end
		out[#out + 1] = row(b, line)
	end
end

------------------------------------------------------------------------
-- the expected speed chart
------------------------------------------------------------------------

-- Drawn with plain coloured Components placed in a FloatingLayout (h / v
-- place a child like gravity: 0 left / top, 1 right / bottom, so a child
-- of size w at pixel x is at x / (W - w)). Each piece takes its size from
-- a CSS class (window.css.lua), not from an inline style: styleutil's
-- makeStyle calls api.gui.StyleSheet.new, and this window renders where
-- the API may be restricted (window.script.lua). A run of any length is
-- split into powers of two, so a few classes cover every length.
M.CHART = {
	W = 500, H = 178,          -- the chart's box (window.css aom-ch-box); room for two side by side
	gap = 16,                  -- after a chart's column (aom-ch-col)
	left = 40,                 -- the km/h labels
	-- the value label's row over the plot: the label (valueH) and 8 more.
	-- The levelling-off mark is centred on its line, so on the plot's top
	-- line it reaches 5 up into this row; at 26 it touched the number's
	-- foot (the large font's frame of 2026-12-24). 4 clear of the decimal
	-- comma of German and others, which hangs lower than the digits and can
	-- stand right over the mark
	top = 34,
	plotW = 448, plotH = 112,  -- 14 decades of 32 px (448 / 14), split into powers of two
	-- the label boxes hold base's font classes at the large setting
	-- (annotation 17, headline 21: font_scaling.css.lua), not only small's
	-- 12 / 16, so a bigger text setting does not cut them
	labelW = 40, labelH = 20,  -- the unit label (aom-ch-unit); a km/h label is labelGap narrower (aom-ch-ylabel)
	labelGap = 8,
	xlabelW = 60,              -- a decade label (aom-ch-xlabel), centred on its tick
	tick = 4,                  -- the tick under a labelled decade boundary (a power of two: one piece)
	valueW = 104, valueH = 26, -- the value of this decade (aom-ch-value), whole at the large font in every language
	mark = 10,                 -- the levelling-off mark (aom-ch-mark), larger than the thick line
	thick = 4, thin = 2,       -- the current region's line, the others'
	maxPiece = 512,            -- the longest piece class
	swatchW = 28, swatchH = 12,
}
-- line styles by region (colour classes in window.css.lua): a pattern of
-- { on, off } pixels, nil for solid, so the lines differ by more than colour.
-- Dashes of a power of two are one piece each (a chart is some 200 pieces,
-- not 450 as with 7/3 and 2/3 dashes)
M.LINE_STYLE = {
	north_america = { dash = { 8, 4 } },
	europe = { dash = nil },
	japan = { dash = { 4, 4 } },
}

-- a region's name in CSS class names ("_" is not allowed there)
function M.regionClass(region)
	return (tostring(region):gsub("_", "-"))
end

-- len split into powers of two (largest first, at most maxPiece each)
function M.pieceLengths(len)
	local out = {}
	len = math.floor(len + 0.5)
	local p = M.CHART.maxPiece
	while len > 0 do
		while p > len do p = p / 2 end
		out[#out + 1] = p
		len = len - p
	end
	return out
end

-- pieces of a run from (x, y) of length len and thickness t, along "h" or
-- "v", in the colour class color, dashed by pattern ({ on, off } or nil)
local function run(out, x, y, len, t, orient, color, pattern)
	local function solid(at, l)
		for _, p in ipairs(M.pieceLengths(l)) do
			if orient == "h" then
				out[#out + 1] = { x = x + at, y = y, w = p, h = t, class = "aom-ch-h" .. t .. "-" .. p .. ", " .. color }
			else
				out[#out + 1] = { x = x, y = y + at, w = t, h = p, class = "aom-ch-v" .. t .. "-" .. p .. ", " .. color }
			end
			at = at + p
		end
	end
	if not pattern then
		solid(0, len)
		return
	end
	local at = 0
	while at < len do
		solid(at, math.min(pattern[1], len - at))
		at = at + pattern[1] + pattern[2]
	end
end

-- the pixel row (from the top of the box) of value v on a chart up to top
function M.chartY(v, top)
	local c = M.CHART
	v = math.max(0, math.min(tonumber(v) or 0, top))
	return c.top + c.plotH - math.floor(v / top * c.plotH + 0.5)
end

-- The pieces of one chart (blk: view's speedchart block, chart: one of its
-- charts), as { x, y, w, h, class [, text] } in box pixels, in drawing
-- order: grid, this decade's band, the other regions' lines, the current
-- region's line on top, its levelling-off mark, the value (always in the
-- row over the plot), the labels.
-- A line is a step line: level across each decade, a riser where the next
-- decade's value differs.
function M.chartPieces(blk, chart)
	local c = M.CHART
	local out = {}
	local n = #(blk.decades or {})
	if n == 0 or type(chart) ~= "table" or #(chart.lines or {}) == 0 then return out end
	local dw = math.floor(c.plotW / n)
	local x0 = c.left
	local top = tonumber(chart.top) or 1
	if top <= 0 then top = 1 end
	-- grid and km/h labels
	local step = tonumber(chart.step) or top
	local v, i = 0, 1
	while v <= top + 1e-9 do
		local y = M.chartY(v, top)
		run(out, x0, y, dw * n, 1, "h", v == 0 and "aom-ch-axis" or "aom-ch-grid")
		-- a box 8 short of the plot, the number right aligned in it: 8 clear
		-- of the grid lines (the UI review 30: a padding did not hold)
		out[#out + 1] = { x = 0, y = y - c.labelH / 2, w = c.labelW - c.labelGap, h = c.labelH, class = "aom-ch-ylabel", text = type(chart.scale) == "table" and chart.scale[i] or string.format("%g", v) }
		v, i = v + step, i + 1
	end
	-- this decade
	local now = tonumber(blk.now)
	if now and now >= 1 and now <= n then
		local at = x0 + (now - 1) * dw
		for _, p in ipairs(M.pieceLengths(dw)) do
			out[#out + 1] = { x = at, y = c.top, w = p, h = c.plotH, class = "aom-ch-b-" .. p .. ", aom-ch-band" }
			at = at + p
		end
	end
	-- lines: others first, the current region last (on top)
	local order = {}
	for _, l in ipairs(chart.lines) do
		if not l.current then order[#order + 1] = l end
	end
	for _, l in ipairs(chart.lines) do
		if l.current then order[#order + 1] = l end
	end
	for _, l in ipairs(order) do
		local t = l.current and c.thick or c.thin
		local half = math.floor(t / 2)
		local style = M.LINE_STYLE[l.region] or {}
		local color = "aom-ch-c-" .. M.regionClass(l.region) .. (l.current and "" or "-dim")
		for i = 1, n do
			local y = M.chartY(l.values[i], top)
			run(out, x0 + (i - 1) * dw, y - half, dw, t, "h", color, style.dash)
			if i < n then
				local y2 = M.chartY(l.values[i + 1], top)
				if y2 ~= y then
					run(out, x0 + i * dw - half, math.min(y, y2) - half, math.abs(y2 - y) + t, t, "v", color, style.dash)
				end
			end
		end
		if l.current and tonumber(chart.plateau) then
			local k = tonumber(chart.plateau)
			local y = M.chartY(l.values[k], top)
			out[#out + 1] = { x = x0 + (k - 1) * dw - math.floor(c.mark / 2), y = y - math.floor(c.mark / 2), w = c.mark, h = c.mark,
				class = "aom-ch-mark, aom-ch-c-" .. M.regionClass(l.region), mark = true }
		end
		if l.current and now and now >= 1 and now <= n and chart.value then
			-- at the top of the box, not just over the line: the label is
			-- three decades wide, so there a riser, the mark or another
			-- region's line next to this decade ran through the number
			local x = x0 + (now - 1) * dw + dw / 2 - c.valueW / 2
			x = math.max(x0, math.min(x, x0 + dw * n - c.valueW))
			out[#out + 1] = { x = math.floor(x), y = 0, w = c.valueW, h = c.valueH,
				class = "aom-ch-value, aom-ch-t-" .. M.regionClass(l.region), text = chart.value }
		end
	end
	-- the decade labels under the plot: a tick at the boundary where the
	-- decade starts and its year centred on it, so a step (which happens at
	-- that boundary) sits right over its year. A label left-aligned at the
	-- boundary filled the column and read as its middle (1930 looked like
	-- a step around 1926, 2026-11-16). Every third decade from the first,
	-- and the last one too, so both ends (1900, 2030) are named; 14
	-- decades do not end on a third, and a label one decade before the last
	-- (32 px) would overlap it (60 px wide), so that one goes.
	local named = {}
	for i = 1, n, 3 do named[#named + 1] = i end
	if n > 1 and named[#named] ~= n then
		if n - named[#named] < 2 and #named > 1 then named[#named] = nil end
		named[#named + 1] = n
	end
	for _, i in ipairs(named) do
		local label = blk.labels and blk.labels[i] or tostring(blk.decades[i])
		local bx = x0 + (i - 1) * dw
		out[#out + 1] = { x = bx, y = c.top + c.plotH + 1, w = 1, h = c.tick, class = "aom-ch-v1-" .. c.tick .. ", aom-ch-axis", tick = true }
		out[#out + 1] = { x = bx - c.xlabelW / 2, y = c.top + c.plotH + c.tick + 2, w = c.xlabelW, h = c.labelH, class = "aom-ch-xlabel", text = label }
	end
	-- the unit above the km/h labels
	out[#out + 1] = { x = 0, y = 0, w = c.labelW, h = c.labelH, class = "aom-ch-unit", text = blk.unit or "km/h" }
	return out
end

-- a piece as a FloatingLayoutChild of a box W x H
local function place(b, pc, W, H)
	local item
	if pc.text then
		-- base's font classes by the label's role (the text's size,
		-- window.css.lua the box's)
		local font = pc.class:find("aom-ch-value", 1, true) and "font-scale-headline" or "font-scale-annotation"
		item = b.TextView{ meta = { class = pc.class .. ", " .. font }, text = tostring(pc.text) }
	else
		-- mouse transparent, as base does for what it lays over other
		-- widgets: the wheel goes on to the scroll area under the chart
		item = b.Component{ meta = { class = pc.class }, mouseTransparent = true }
	end
	local hf = W > pc.w and pc.x / (W - pc.w) or 0
	local vf = H > pc.h and pc.y / (H - pc.h) or 0
	return b.FloatingLayoutChild{ h = math.max(0, math.min(1, hf)), v = math.max(0, math.min(1, vf)), item = item }
end

-- The first child fills the box (class <class>-fill, W x H in
-- window.css.lua) and is drawn under the pieces: a FloatingLayout seems to
-- take its size from its children, not from the Component around it, and
-- the pieces' fractions are worked out for a W x H layout. Without it the
-- game drew both charts squashed into a strip about 250 x 10 at the box's
-- middle, the year labels over each other (2026-11-17; the box itself kept
-- its 620 x 170). (How the FloatingLayout sizes itself is read from that
-- picture and base's uses, which always give it a first child that
-- fills: not checked in the engine.)
local function chartBox(b, pieces, W, H, class)
	local children = { b.FloatingLayoutChild{ h = 0, v = 0, item = b.Component{ meta = { class = class .. "-fill" }, mouseTransparent = true } } }
	for _, pc in ipairs(pieces) do children[#children + 1] = place(b, pc, W, H) end
	return b.Component{ meta = { class = class }, mouseTransparent = true, layout = b.FloatingLayout{ children = children } }
end

-- a legend entry: a short piece of the line (or the band, or the mark) and its text
local function legendItem(b, pieces, label)
	local c = M.CHART
	return b.Component{ meta = { class = "aom-ch-legend" }, mouseTransparent = true, layout = row(b, {
		chartBox(b, pieces, c.swatchW, c.swatchH, "aom-ch-swatch"),
		text(b, label, "aom-ch-legend-text, font-scale-body"),
	}) }
end

-- the speed chart block: per chart its title, the chart and its note, then
-- the legend and the scale note
local function speedChart(b, blk, out)
	local c = M.CHART
	local items = {}
	for _, l in ipairs(blk.legend or {}) do
		local t = l.current and c.thick or c.thin
		local p = {}
		local style = M.LINE_STYLE[l.region] or {}
		run(p, 0, math.floor((c.swatchH - t) / 2), c.swatchW, t, "h", "aom-ch-c-" .. M.regionClass(l.region) .. (l.current and "" or "-dim"), style.dash)
		items[#items + 1] = legendItem(b, p, l.text)
	end
	if blk.now then
		items[#items + 1] = legendItem(b, { { x = 0, y = 0, w = c.swatchW, h = c.swatchH, class = "aom-ch-swatch-band, aom-ch-band" } }, blk.nowLabel)
	end
	local anyPlateau = false
	for _, chart in ipairs(blk.charts or {}) do
		if chart.plateau then anyPlateau = true end
	end
	if anyPlateau then
		local cur = "europe"
		for _, l in ipairs(blk.legend or {}) do
			if l.current then cur = l.region end
		end
		items[#items + 1] = legendItem(b, { { x = math.floor((c.swatchW - c.mark) / 2), y = math.floor((c.swatchH - c.mark) / 2), w = c.mark, h = c.mark,
			class = "aom-ch-mark, aom-ch-c-" .. M.regionClass(cur) } }, blk.plateauLabel)
	end
	-- two legend rows at most: three regions, then the band and the mark
	local first, second = {}, {}
	for i, it in ipairs(items) do
		if i <= #(blk.legend or {}) then first[#first + 1] = it else second[#second + 1] = it end
	end
	-- the charts side by side (one since D-20261126-04: between towns),
	-- each with its title and note, and one legend under them (the large window)
	local cols = {}
	for _, chart in ipairs(blk.charts or {}) do
		local parts = { text(b, chart.title, "aom-ch-title"), chartBox(b, M.chartPieces(blk, chart), c.W, c.H, "aom-ch-box") }
		if chart.note then parts[#parts + 1] = text(b, chart.note, "aom-ch-note, font-scale-annotation") end
		cols[#cols + 1] = b.Component{ meta = { class = "aom-ch-col" }, mouseTransparent = true, layout = column(b, parts) }
	end
	if #cols > 0 then out[#out + 1] = row(b, cols) end
	if #first > 0 then out[#out + 1] = row(b, first) end
	if #second > 0 then out[#out + 1] = row(b, second) end
	if blk.scaleNote then out[#out + 1] = text(b, blk.scaleNote, "aom-small, font-scale-annotation") end
end

-- a chart block whose every line has a number for every decade
function M.chartValid(blk)
	if type(blk) ~= "table" or type(blk.decades) ~= "table" or #blk.decades == 0 then return false end
	if type(blk.charts) ~= "table" or #blk.charts == 0 then return false end
	for _, chart in ipairs(blk.charts) do
		if type(chart) ~= "table" or type(chart.lines) ~= "table" or #chart.lines == 0 or not tonumber(chart.top) then return false end
		for _, l in ipairs(chart.lines) do
			if type(l) ~= "table" or type(l.values) ~= "table" or #l.values ~= #blk.decades then return false end
			for i = 1, #blk.decades do
				if type(l.values[i]) ~= "number" then return false end
			end
		end
	end
	return true
end

-- What a speed chart's tree depends on, as a string: the decades, this
-- decade, every line (region, current, values), the scales and every text
-- (so the language too). The window keeps the drawn tree while this stays
-- the same (window.script.lua AoM_SpeedChart): some 900 nodes are not
-- built again for every snapshot of the tab.
function M.chartKey(blk)
	local parts = { "speedchart", tostring(blk.now), tostring(blk.nowLabel), tostring(blk.plateauLabel), tostring(blk.scaleNote), tostring(blk.unit) }
	local function add(x) parts[#parts + 1] = tostring(x) end
	for i, d in ipairs(blk.decades or {}) do add(d); add(blk.labels and blk.labels[i]) end
	for _, chart in ipairs(blk.charts or {}) do
		add(chart.key); add(chart.title); add(chart.top); add(chart.step); add(chart.value); add(chart.plateau); add(chart.note)
		for _, s in ipairs(chart.scale or {}) do add(s) end
		for _, l in ipairs(chart.lines or {}) do
			add(l.region); add(l.current)
			for _, v in ipairs(l.values or {}) do add(v) end
		end
	end
	for _, l in ipairs(blk.legend or {}) do add(l.region); add(l.current); add(l.text) end
	return table.concat(parts, "|")
end

-- the speed chart, or nothing when it fails to lay out (the table under it
-- is then shown open: M.tabContent)
function M.speedChart(b, blk)
	if not M.chartValid(blk) then return nil end
	local out = {}
	local ok = pcall(speedChart, b, blk, out)
	if not ok or #out == 0 then return nil end
	return out
end

-- the page of a paged tab (the welcome) to show: sel.page inside the pages,
-- 1 for anything else; nil for a tab without pages
function M.pageOf(tab, sel)
	local pages = type(tab) == "table" and tab.pages or nil
	if type(pages) ~= "table" or #pages == 0 then return nil end
	local n = math.floor(tonumber(sel and sel.page) or 1)
	if n < 1 then n = 1 end
	if n > #pages then n = #pages end
	return n
end

-- Back / "n / N" / Next of a paged tab, as widgets for the footer
-- (M.footer); none for a tab without pages or with one page
function M.pageNav(b, snap, tab, n, cb)
	local children = {}
	if not n or type(tab) ~= "table" or type(tab.pages) ~= "table" or #tab.pages < 2 then return children end
	local nav = snap.nav or {}
	-- Back and Next always there, greyed out at the ends
	-- (card_ui.button): the count and the buttons stay in one place, and a
	-- quick second click on Next does not land on what moved under it
	-- why: the reason it is greyed, in its tooltip as every AoM button's
	-- (card_ui.why, D-20261117-45)
	-- (card_ui.button: a greyed one keeps its tooltip, a press of it does
	-- nothing)
	local function go(to, label, class, enabled, why)
		children[#children + 1] = cardUi.button(b, { class = "aom-nav, " .. class, text = label,
			textClass = "aom-nav-text, font-scale-body", enabled = enabled, why = not enabled and cardUi.why({ why }) or nil,
			onClick = function() if cb.onPage then cb.onPage(to) end end })
	end
	-- apart at the two ends, as base's mission window's bottom row;
	-- "Next" base's primary button, "Back" its framed secondary one (the UI
	-- review 13: plain buttons read as text)
	go(n - 1, nav.prev or "<", "aom-prev, " .. M.SECONDARY, n > 1, nav.first)
	children[#children + 1] = b.Component{ meta = { class = "aom-spacer" } }
	children[#children + 1] = text(b, tab.pages[n].label or (n .. " / " .. #tab.pages), "aom-page-count")
	children[#children + 1] = b.Component{ meta = { class = "aom-spacer" } }
	go(n + 1, nav.next or ">", "aom-next, " .. M.PRIMARY, n < #tab.pages, nav.last)
	return children
end

-- The row under the welcome's scroll area: its page turning. No close
-- button: the title bar's x closes the window (decision 2026-11-17), as
-- base's large windows have no bottom row. The other tabs have no footer
-- and a taller scroll area, so the window keeps its height.
function M.footer(b, navWidgets)
	local children = {}
	for _, w in ipairs(navWidgets or {}) do children[#children + 1] = w end
	if #children == 0 then children[1] = b.Component{ meta = { class = "aom-spacer" } } end
	return b.Component{ meta = { class = "aom-footer" }, layout = row(b, children) }
end

-- the selected tab's content (sel.page: the page of a paged tab)
function M.tabContent(b, snap, tab, cb, sel)
	local out = {}
	local n = M.pageOf(tab, sel)
	local list = tab and tab.blocks or {}
	if n then list = tab.pages[n].blocks or {} end
	-- sel.from: the test event's view of a tab's lower part (window.script.lua
	-- testView), from its n-th block; past the end, the last. The count takes
	-- in the blocks under a closed fold, which draw nothing: on the pollution
	-- tab from = 30 and 34 both fell inside the closed group pollution_g3 and
	-- showed the same page from the next group's title (2026-11-18, read as a
	-- scroll limit). So from may name a fold instead (a group's key or a
	-- folded table's), and the page starts at that fold's button, whatever
	-- the blocks before it, or a keyed heading (the growth tab's "pyramid"
	-- and "towns", the speed tab's "trips", values_view.lua); an unknown key leaves the page whole
	local from = type(sel) == "table" and (tonumber(sel.from) or sel.from) or nil
	if type(from) == "string" then
		local at = nil
		for i, blk in ipairs(list) do
			if (blk.kind == "more" and blk.key == from) or (blk.kind == "table" and blk.fold == from)
				or ((blk.kind == "h" or blk.kind == "sub") and blk.key == from) then at = i; break end
		end
		from = at
	end
	if type(from) == "number" and from > 1 and #list > 0 then
		local rest = {}
		for i = math.min(math.floor(from), #list), #list do rest[#rest + 1] = list[i] end
		list = rest
	end
	-- a folded table opens by itself when the chart above it did not draw
	local chartFailed = false
	-- consecutive rule rows go in one box, a line between rows (the UI
	-- review A1: the rows read as a wall of text)
	local box = nil
	local function flush()
		if box then
			out[#out + 1] = b.Component{ meta = { class = "aom-rule-box" }, layout = column(b, box) }
			box = nil
		end
	end
	-- a fold is open by sel.open[key] once the player (or the test event)
	-- set it, else by its default (a group fold's first group is open)
	local function isOpen(key, default)
		-- (not "and ... or nil": a fold closed by the player is false)
		local v = nil
		if type(sel) == "table" and type(sel.open) == "table" then v = sel.open[key] end
		if v == nil then return default == true end
		return v == true
	end
	for _, blk in ipairs(list) do
		if blk.kind ~= "rule" then flush() end
		-- a block under a fold (blk.under) only while that fold is open
		if blk.under and not isOpen(blk.under, blk.underOpen) then
			-- left out
		elseif blk.kind == "more" then
			-- base's fold arrow (content_card.tl): beside the group's title
			-- (blk.title, in the subtitle's light blue), or with the count of
			-- what it holds; its tooltip base's "Show More"
			local open = isOpen(blk.key, blk.open)
			local key = blk.key
			local label = blk.title and text(b, blk.title, "aom-group-title")
				or text(b, open and (blk.less or "-") or (blk.more or "+"), "aom-more-text, font-scale-annotation")
			out[#out + 1] = b.Button{
				-- no tooltip (see M.FOLD_TOOLTIPS)
				meta = { class = blk.title and "aom-group-toggle" or "aom-more", tooltip = M.FOLD_TOOLTIPS and (open and blk.lessTip or blk.moreTip) or nil },
				-- left aligned: the arrow, then the title, a spacer after them
				-- (the UI review 26: centred, the arrows stood at every place)
				content = b.Component{ meta = { class = "aom-more-row" }, layout = row(b, {
					b.ImageView{ meta = { class = "aom-more-arrow" }, path = open and M.ARROW_UP or M.ARROW_DOWN },
					label,
					b.Component{ meta = { class = "aom-spacer" } },
				}) },
				onClick = function() if cb.onFold then cb.onFold(key, open) end end,
			}
		elseif blk.kind == "speedchart" then
			-- cb.chart(blk): the window's recipe that keeps the drawn tree
			-- (window.script.lua); without it the widgets go in directly
			local widgets = M.chartValid(blk) and (cb.chart and { cb.chart(blk) } or M.speedChart(b, blk)) or nil
			if widgets and #widgets > 0 then
				for _, w in ipairs(widgets) do out[#out + 1] = w end
			else
				chartFailed = true
			end
		elseif blk.kind == "indexchart" then
			-- cb.indexChart(blk): the window's graph, nil when the game's
			-- chart cannot be used; then only the heading of the values under it
			local w = cb.indexChart and cb.indexChart(blk) or nil
			out[#out + 1] = M.sectionTitle(b, w and blk.title or blk.fallback)
			if w then out[#out + 1] = w end
		elseif blk.kind == "unlock" then
			valuesUi.unlock(b, blk, out, M)
		elseif blk.kind == "towns" then
			valuesUi.towns(b, blk, out, cb, isOpen(blk.key, false), M)
		elseif blk.kind == "trips" then
			valuesUi.trips(b, blk, out, cb, isOpen(blk.key, false), M)
		elseif blk.kind == "table" and blk.fold and not chartFailed then
			local open = isOpen(blk.fold, false)
			local key = blk.fold
			-- base's fold arrow left of the words, as the "more" folds above
			-- (the label carries no glyph of its own: the English font has
			-- no ▼ / ▲, and a "+" / "-" beside the arrow said it twice)
			out[#out + 1] = b.Button{
				meta = { class = "aom-fold, " .. M.SECONDARY },
				content = b.Component{ meta = { class = "aom-more-row" }, layout = row(b, {
					b.ImageView{ meta = { class = "aom-more-arrow" }, path = open and M.ARROW_UP or M.ARROW_DOWN },
					text(b, open and (blk.hide or "") or (blk.show or ""), "aom-fold-text"),
				}) },
				onClick = function() if cb.onFold then cb.onFold(key, open) end end,
			}
			if open then
				if blk.note then out[#out + 1] = text(b, blk.note) end
				tableBlock(b, blk, out)
			end
		elseif blk.kind == "image" then
			-- the welcome's banner (view.WELCOME_IMAGE); AutoFit keeps its
			-- shape inside the class's maximum (window.css.lua aom-banner)
			if type(blk.path) == "string" and blk.path ~= "" then
				out[#out + 1] = b.ImageView{ meta = { class = "aom-banner" }, path = blk.path, scaling = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil }
			end
		elseif blk.kind == "p" then
			out[#out + 1] = text(b, blk.text)
		elseif blk.kind == "why" then
			out[#out + 1] = text(b, blk.text, "aom-why")
		elseif blk.kind == "h" then
			out[#out + 1] = M.sectionTitle(b, blk.text)
		elseif blk.kind == "sub" then
			-- a group's small heading inside a part (the light blue of
			-- aom-subtitle, D-20261117-18); a levels table's heading (steps)
			-- white, as base's body text: under a fold's light-blue title it
			-- is a level below it (aom-ui's review, guideline 13.1)
			out[#out + 1] = text(b, blk.text, blk.steps and "aom-st-group" or "aom-subtitle")
		elseif blk.kind == "rule" then
			-- condition -> result, the result in a column of its own
			box = box or {}
			if #box > 0 then box[#box + 1] = b.Component{ meta = { class = "aom-rule-sep" } } end
			-- (one widget either way: one made and dropped warns every frame)
			local cond = blk.tip and b.TextView{ meta = { class = "aom-rule-cond, font-scale-body", tooltip = blk.tip }, text = tostring(blk.cond or "") }
				or text(b, blk.cond, "aom-rule-cond")
			-- the result: its text, or cargo chips (this game's perishable cargo)
			local res = blk.chips and M.chipLines(b, blk.chips, M.CHIPS_RULE) or text(b, blk.res, "aom-rule-res")
			box[#box + 1] = row(b, {
				cond,
				text(b, blk.arrow or "→", "aom-rule-arrow"),
				res,
			})
		elseif blk.kind == "steptable" then
			-- the levels of a measure: level, year, technology, cargo as
			-- chips (3 a line), effect on the right; striped as the values
			out[#out + 1] = row(b, {
				text(b, blk.header[1], "aom-st-level, aom-cell-header"), text(b, blk.header[2], "aom-st-year, aom-cell-header"),
				text(b, blk.header[3], "aom-st-tech, aom-cell-header"), text(b, blk.header[4], "aom-st-cargo, aom-cell-header"),
				text(b, blk.header[5], "aom-st-effect, aom-cell-header"),
			})
			for i, r in ipairs(blk.rows or {}) do
				out[#out + 1] = striped(b, i, row(b, {
					text(b, r.level, "aom-st-level"), text(b, r.year, "aom-st-year"), text(b, r.tech, "aom-st-tech"),
					-- the other candidates of a step that chooses (r.alt) as a
					-- small note under its chip
					b.Component{ meta = { class = "aom-st-cargo-cell" }, layout = column(b, r.alt and {
						M.chipLines(b, r.chips, M.CHIPS_TABLE), text(b, r.alt, "aom-st-alt, font-scale-annotation") }
						or { M.chipLines(b, r.chips, M.CHIPS_TABLE) }) },
					text(b, r.effect, "aom-st-effect"),
				}))
			end
		elseif blk.kind == "note" then
			-- a small grey note (under a levels table); grey: base's
			-- NeutralLight (#b3b3b3), for a state the player cannot change
			-- (D-20261117-42; aom-small's own grey is a little lighter)
			out[#out + 1] = text(b, blk.text, (blk.grey and "aom-small-grey" or "aom-small") .. ", font-scale-annotation")
		elseif blk.kind == "hint" then
			-- base's info icon (content_card.css.lua info-hint-icon) in a
			-- blue box (the UI review 14)
			out[#out + 1] = b.Component{ meta = { class = "aom-hint-box" }, layout = row(b, {
				b.ImageView{ meta = { class = "aom-hint-icon" }, path = M.INFO_ICON },
				text(b, blk.text, "aom-hint"),
			}) }
		elseif blk.kind == "values" then
			-- name | value on the right, one striped row each (the UI review B8)
			for i, r in ipairs(blk.rows or {}) do
				local v = tostring(r[2] or "")
				out[#out + 1] = striped(b, i, row(b, { text(b, r[1], "aom-value-name"), text(b, v, M.textWidth(v) > M.LONG_VALUE and "aom-value-long" or "aom-value") }))
			end
		elseif blk.kind == "feature" then
			out[#out + 1] = row(b, {
				text(b, blk.name, "aom-feature-name"),
				text(b, blk.state, blk.on and "aom-on" or "aom-off"),
			})
			if blk.text and blk.text ~= "" then out[#out + 1] = text(b, blk.text, "aom-feature-text") end
		elseif blk.kind == "table" then
			tableBlock(b, blk, out)
		elseif blk.kind == "eras" then
			eras(b, snap, cb, out)
		elseif blk.kind == "notice" then
			-- something of the player's own that waits (the heritage train's
			-- choice, its display, a big event): a card across the page, its
			-- button at the right end
			local class = blk.button and "aom-notice-text" or "aom-notice-wide"
			local line = { text(b, blk.text, class) }
			-- (a big event's: more lines, and what to do about its hall)
			if blk.lines or blk.warn then
				local all = { line[1] }
				for _, l in ipairs(blk.lines or {}) do all[#all + 1] = text(b, l, class) end
				if blk.warn then all[#all + 1] = text(b, blk.warn, class .. ", aom-notice-warn") end
				line[1] = column(b, all)
			end
			if blk.button then
				line[2] = b.Component{ meta = { class = "aom-spacer" } }
				line[3] = b.Button{ meta = { class = "aom-notice-button, " .. M.PRIMARY }, content = text(b, blk.button, "font-scale-body"),
					onClick = function() if cb.onChoose then cb.onChoose(blk.choose) end end }
			end
			out[#out + 1] = b.Component{ meta = { class = "aom-notice" }, layout = row(b, line) }
		elseif blk.kind == "again" then
			again(b, blk, cb, out)
		elseif blk.kind == "check" then
			-- base's CheckBox (builtin.lua: value 0 / 1, onValueChange), in a
			-- box of ours for its margins (it takes no meta). Its value:
			-- the player's click while the save has not answered yet
			-- (sel.checks, window.script.lua), else the snapshot's; value
			-- always wins over the box's own state, so without the first
			-- the box would flip back until the game script's answer comes
			local key = blk.key
			local v = blk.value
			if type(sel) == "table" and type(sel.checks) == "table" and sel.checks[key] ~= nil then v = sel.checks[key] end
			out[#out + 1] = b.Component{ meta = { class = "aom-check-row" }, layout = row(b, {
				b.CheckBox{
					value = v and 1 or 0,
					label = tostring(blk.label or ""),
					onValueChange = function(n) if cb.onCheck then cb.onCheck(key, n == 1) end end,
				},
			}) }
			-- the line under it: body white, a size smaller; not grey (grey
			-- is for what the player cannot act on)
			if blk.note then out[#out + 1] = text(b, blk.note, "aom-check-note, font-scale-annotation") end
		end
	end
	flush()
	return column(b, out)
end

-- The tab row on top of the window's content: the tabs, the first one
-- the About page's, its indicator the AoM tag (logo.lua; it stood beside
-- the tabs as a mark before, D-20261118-22: the English tabs already reach
-- the window's right edge, so a tab of text would not fit). As base's
-- entity windows put their tabs: first in the content
-- (make_entity_window.tl), not in builtin.Window's header slot, which the
-- engine draws inside the title bar, before the title. The window's title
-- stays the builtin text. aboutTip: the tag's tooltip (nil: none).
function M.windowHeader(b, tabs, selected, onTab, aboutTip)
	local all = { { key = ABOUT_KEY, badge = true, tooltip = aboutTip } }
	for _, t in ipairs(tabs or {}) do all[#all + 1] = t end
	return b.Component{
		meta = { class = "aom-header" },
		layout = row(b, { M.tabWidget(b, all, selected, onTab) }),
	}
end


-- the page in its fixed scroll area (window.css.lua aom-scroll)
-- tall: without the footer row under it, the scroll area takes that
-- height too, so the window keeps its size (aom-scroll-tall)
-- wide: the statistics tab's page, the scroll area's width (aom-page-wide);
-- the others keep the 1100 window's column (aom-page, D-20261215-11)
local function scroll(b, layout, tall, wide)
	return b.ScrollArea{
		meta = { class = tall and "aom-scroll-tall" or "aom-scroll" },
		horizontalPolicy = b.type.ScrollBarPolicy and b.type.ScrollBarPolicy.AlwaysOff or nil,
		content = b.Component{ meta = { class = wide and "aom-page-wide" or "aom-page" }, layout = layout },
	}
end
M.scroll = scroll

-- The tabs (base's TabWidget along the top). tabs: { { key, title,
-- badge (the AoM tag for its indicator), tooltip (the tag's) } };
-- selected: the key shown. The page is the window's content (ui.lua
-- M.content), built for the selected tab only, as a tab's tree is a few
-- hundred nodes. onTab(key) only for another tab than the one shown, so a
-- value handed back on a redraw does not loop.
--
-- Every tab's item is the same kind of node on every render (a Component
-- of class aom-tab-item, as base's town window keeps one TownInfoPage per
-- tab): only what is inside it changes. The item used to swap between an
-- empty Component and the page's ScrollArea when another tab was chosen,
-- and the game crashed on that click (2026-11-17: TabWidget.cpp InsertTab
-- "Assertion 'indicator != nullptr' failed", a C++ assertion no pcall
-- catches; seen in the game). The indicator is made for every tab, every render.
-- In the window's header the TabWidget shows its tabs only (class
-- no-content, as base's entity windows have it, make_entity_window.tl):
-- every item an empty Component, the page drawn by the window's content.
function M.tabWidget(b, tabs, selected, onTab)
	local children = {}
	for _, t in ipairs(tabs) do
		children[#children + 1] = b.TabWidgetChild{
			localKey = "aom-tab-" .. tostring(t.key),
			value = t.key,
			-- a tab marked badge (the About page's) shows the AoM tag
			indicator = t.badge and logo.badge(b, "aom-about-badge", t.tooltip)
				or text(b, t.title, "aom-tab, font-scale-tab-widget-indicator"),
			item = b.Component{ meta = { class = "aom-tab-item" }, layout = column(b, {}) },
		}
	end
	return b.TabWidget{
		meta = { class = "aom-tabs, no-content" },
		orientation = b.type.TabOrientation and b.type.TabOrientation.North or nil,
		deselectAllowed = false,
		value = selected,
		onValueChange = function(v)
			if v ~= nil and v ~= selected and onTab then onTab(v) end
		end,
		tabs = children,
	}
end

-- The window's content. snap: view.snapshot (nil while the first read has
-- not come back); sel: { tab = key, page = n, open = { [fold] = true } };
-- cb: { onTab(key), onDecade(d) (a decade button: open its popup),
-- onPage(n), onFold(key, open) (a fold's button, with what it showed), chart(blk) (the
-- speed chart as one node, optional), indexChart(blk) (the graph of prices
-- and wages, nil: not drawn), ratingBar(value, tip) (base's rating bar,
-- nil: our own), onStatsFilter(key), onLine(id) (the
-- statistics tab's filter and line buttons) }; sel.statsFilter: the
-- statistics tab's filter.
function M.content(b, snap, sel, cb)
	-- the page: one framed box of a fixed size per font setting, the scroll
	-- area in it (window.css.lua aom-page-box), under the tab row
	local function window(row, inner)
		return column(b, { row, b.Component{ meta = { class = "aom-page-box" }, layout = column(b, { inner }) } })
	end
	if type(snap) ~= "table" or #(snap.tabs or {}) == 0 then
		-- the same frame as the full window (the tab row, the page box):
		-- the window is placed by its first size, and a small first window
		-- grew off the screen once the snapshot came (2026-11-16)
		return window(M.windowHeader(b, { { key = "wait", title = " " } }, "wait"), scroll(b, column(b, { text(b, "…") }), true))
	end
	-- the About page (the AoM tag's tab) only when asked for: an unknown
	-- or missing selection still opens the first of snap.tabs (the welcome)
	local about = type(snap.about) == "table" and snap.about or nil
	local tab
	if about and sel and sel.tab == ABOUT_KEY then
		tab = about
	else
		local tabIndex = indexOf(snap.tabs, "key", sel and sel.tab)
		if tabIndex < 1 then tabIndex = 1 end
		tab = snap.tabs[tabIndex]
	end
	-- the page turning only for a paged tab (the welcome), inside the page
	-- box under a shorter scroll area; the other tabs' scroll area takes
	-- its height, so every tab gives the window one height
	local nav = M.pageNav(b, snap, tab, M.pageOf(tab, sel), cb)
	local inner
	if type(tab.stats) == "table" then
		-- the statistics tab: its tables (stats_ui.lua) on the wide page
		inner = scroll(b, statsUi.content(b, tab.stats, sel, cb, M, tab.records), true, true)
	else
		inner = scroll(b, M.tabContent(b, snap, tab, cb, sel), #nav == 0)
	end
	if #nav > 0 then inner = column(b, { inner, M.footer(b, nav) }) end
	return window(M.windowHeader(b, snap.tabs, tab.key, function(key)
		if cb.onTab then cb.onTab(key) end
	end, about and about.tooltip), inner)
end



-- the popup's heading with the AoM tag before it (the window's title
-- bar takes a string only); the heading wraps beside the tag
-- (era_popup.css.lua)
function M.eraHeading(b, heading)
	return b.Component{
		meta = { class = "aom-era-head" },
		layout = row(b, { logo.badge(b, "aom-era-badge"), text(b, heading, "aom-era-heading, font-scale-title-4") }),
	}
end

-- the vehicle kinds' icons: base's new-vehicle notification icons
-- (availability.script.tl relation_<kind>_plus), the same for both lists
-- as in the design (base's relation_<kind>_minus is its vehicle-problem
-- warning, vehicle_warning.script.tl, and would read as one)
local ICON_DIR = "::/game_mechanics/notifications/gui/icons/relation_"
M.VEHICLE_ICONS = {}
for _, k in ipairs({ "train", "tram", "bus", "truck", "ship", "airplane", "helicopter" }) do
	M.VEHICLE_ICONS[k] = ICON_DIR .. k .. "_plus.tga"
end

-- base's info hint's picture (content_card.tl: the outline over the
-- filled symbol, window.css.lua aom-hint-icon)
M.INFO_ICON = "::/gui/entity_window/design/symbol_info_outline.tga"
-- a value wider than this (half-width units: a full-width character counts
-- 2; bytes made 20 Japanese characters "long", the UI review 29) goes left
-- aligned: a sentence (the region switch) read badly right aligned. 76, not
-- 60: the longest translation of how the region was decided (72, French)
-- stays right under the region's name, and still fits one line at the large font
M.LONG_VALUE = 76
-- the most shares a table's columns may be cut into (window.css.lua aom-w<k>of<n>)
M.MAX_PARTS = 8

-- s's width in half-width units: 1 for ASCII and the two-byte characters
-- (accented Latin, Cyrillic: as narrow; at 2 every Russian value was "long"),
-- 2 for the longer ones (CJK)
function M.textWidth(s)
	local w = 0
	for ch in tostring(s or ""):gmatch("[%z\1-\127\194-\244][\128-\191]*") do w = w + (#ch <= 2 and 1 or 2) end
	return w
end

-- The fold buttons (the era popup's vehicle lists, the window's group and
-- background folds) carry no tooltip: their label already says what they
-- do ("あと N 件", the group's title), and a button scrolled out of a scroll
-- area still takes the mouse in the game: its "Show More" tooltip came up
-- over the bottom bar, far from the popup, where the folded list's button
-- lay hidden below the scroll area (2026-11-17). true brings them back.
M.FOLD_TOOLTIPS = false

-- cargo chips per line: a table's cargo column, a rule's result
M.CHIPS_TABLE, M.CHIPS_RULE = 3, 4

-- Cargo as icons (24, the cargo type's own) and names, a few per line
-- (BoxLayout does not wrap): chips = { { name, icon, dim, tip } }. A dimmed
-- one (towns never demand it) has its icon at 0.25 and a grey name, its
-- tooltip saying why.
function M.chipLines(b, chips, perLine)
	local lines, line = {}, {}
	for _, c in ipairs(chips or {}) do
		local parts = {}
		if type(c.icon) == "string" and c.icon ~= "" then
			parts[#parts + 1] = b.ImageView{ meta = { class = c.dim and "aom-chip-icon, aom-chip-dim" or "aom-chip-icon", tooltip = c.tip }, path = c.icon }
		end
		parts[#parts + 1] = b.TextView{ meta = { class = (c.dim and "aom-chip-name-dim" or "aom-chip-name") .. ", font-scale-body", tooltip = c.tip }, text = tostring(c.name or "") }
		line[#line + 1] = b.Component{ meta = { class = "aom-chip" }, layout = row(b, parts) }
		if #line >= perLine then
			lines[#lines + 1] = row(b, line)
			line = {}
		end
	end
	if #line > 0 then lines[#lines + 1] = row(b, line) end
	return b.Component{ meta = { class = "aom-chips" }, layout = column(b, lines) }
end

-- base's card fold arrows (content_card.tl)
M.ARROW_DOWN = "::/gui/entity_window/design/collapse_down.tga"
M.ARROW_UP = "::/gui/entity_window/design/collapse_up.tga"

-- one vehicle: its kind's icon (tooltip: the kind), then the line, as
-- base's mission end window lists what was won (mission_end_window_util.tl:
-- a 24 x 24 icon, the text 8 to its right); a kind not known keeps the
-- icon's room (base's ghost-icon), so the texts start in one column
local function vehicleRow(b, r)
	local icon = r.kind and M.VEHICLE_ICONS[r.kind]
	local lead
	if icon then
		lead = b.ImageView{ meta = { class = "aom-era-kind", tooltip = r.kindLabel }, path = icon }
	else
		lead = b.Component{ meta = { class = "aom-era-kind-ghost" } }
	end
	return b.Component{ meta = { class = "aom-era-row" }, layout = row(b, { lead, text(b, r.text, "aom-era-row-text") }) }
end

-- A vehicle list as base's collapsible ContentCard (content_card.tl): the
-- first rows on the card's own ground (card-permanent, BaseMedium), the
-- opened ones on the darker ground under them (card-collapsible), and at
-- the bottom centre the fold arrow (AccentLight) with "N more" / "Show
-- less" beside it, which base's arrow has not (the UI design: the arrow
-- alone did not say what it opens). Every row in the open ones; only the
-- first limit while folded.
local function vehicleList(b, sec, open, onMore)
	local rows = sec.rows or {}
	local limit = tonumber(sec.limit)
	local folding = limit ~= nil and #rows > limit
	-- the folded rows are made only while open: a widget made and not put
	-- in the tree is a "Preserved props ... not attached to the tree"
	-- warning every frame (2026-11-17: thousands of lines a second in the
	-- game's log with a long 1910s list)
	local first, rest = {}, {}
	for i, r in ipairs(rows) do
		if folding and i > limit then
			if open then rest[#rest + 1] = vehicleRow(b, r) end
		else first[#first + 1] = vehicleRow(b, r) end
	end
	local parts = { b.Component{ meta = { class = "aom-era-card-permanent" }, layout = column(b, first) } }
	if folding and open then
		parts[#parts + 1] = b.Component{ meta = { class = "aom-era-card-collapsible" }, layout = column(b, rest) }
	end
	if folding then
		local key = sec.key
		parts[#parts + 1] = b.Button{
			meta = { class = "aom-era-toggle", tooltip = M.FOLD_TOOLTIPS and (open and sec.lessTip or sec.moreTip) or nil },
			content = b.Component{ meta = { class = "aom-era-toggle-row" }, layout = row(b, {
				b.Component{ meta = { class = "aom-spacer" } },
				b.ImageView{ meta = { class = "aom-era-arrow" }, path = open and M.ARROW_UP or M.ARROW_DOWN },
				text(b, open and (sec.less or "-") or (sec.more or "+"), "aom-era-toggle-text, font-scale-annotation"),
				b.Component{ meta = { class = "aom-spacer" } },
			}) },
			onClick = function() if onMore then onMore(key) end end,
		}
	end
	return b.Component{ meta = { class = "aom-era-card" }, layout = column(b, parts) }
end

-- the popup's one button, centred as base's mission end window's row
-- (spacers on both sides), in the popup's gold (era_popup.css.lua; not
-- base's primary blue, which does not suit the sepia, D-20261117-20); its
-- label the decade's flavour text, its tooltip whose words they are (nil:
-- none)
local function okRow(b, label, tip, onClose)
	return b.Component{ meta = { class = "aom-era-footer" }, layout = row(b, {
		b.Component{ meta = { class = "aom-spacer" } },
		b.Button{
			meta = { class = "aom-era-close", tooltip = tip },
			content = text(b, label, "aom-era-close-text"),
			onClick = function() if onClose then onClose() end end,
		},
		b.Component{ meta = { class = "aom-spacer" } },
	}) }
end

local function eraScroll(b, page)
	return b.ScrollArea{
		meta = { class = "aom-era-scroll" },
		horizontalPolicy = b.type.ScrollBarPolicy and b.type.ScrollBarPolicy.AlwaysOff or nil,
		content = b.Component{ meta = { class = "aom-era-page" }, layout = column(b, page) },
	}
end

-- A big event's paper (expo/papers.lua): a paragraph or two under a page of
-- words. In the fixed scroll area half the window was empty, so it is as high
-- as what is on it, laid out as the offers' (heritage_train/petition_ui.lua,
-- whose aom-pt-* classes these are). Its window is read before it is added
-- (window.script.lua openPopup), as it is placed by its first size
local function wordsPaper(b, pop, onClose)
	local lines = {}
	for _, sec in ipairs(pop.sections or {}) do
		for _, l in ipairs(sec.lines or {}) do lines[#lines + 1] = text(b, l, "aom-era-text") end
	end
	return {
		b.Component{ meta = { class = "aom-era-head" }, layout = row(b, { logo.badge(b, "aom-era-badge"), text(b, pop.heading, "aom-pt-heading, font-scale-title-4") }) },
		b.Component{ meta = { class = "aom-pt-page" }, layout = column(b, {
			paperUi.paper(b, pop.paper), b.Component{ meta = { class = "aom-xt-story" }, layout = column(b, lines) } }) },
		b.Component{ meta = { class = "aom-era-sep" } },
		okRow(b, pop.button or "Close", pop.buttonTip, onClose),
	}
end

-- The era popup's content (its own window, window.script.lua AoMEraPopup),
-- the UI design's canvas 5 (D-20261117-12, -20): the sepia window
-- (era_popup.css.lua): the heading on top, fixed; under it one fixed
-- scroll area with the picture (where the data names one) and its credit,
-- the background, the new vehicles and the sale ends (each folds on its
-- own), the game changes, the borrowed note and the sources; under that
-- the one button (the decade's flavour text). Shows pop as it is: what
-- goes in it is view.popup's. pop: view.popup (nil while the read has not
-- come back, or nothing to show); cb: { onClose(), onMore(key) (a
-- vehicle list's fold button) }; sel: { open = { [section key] = true } }
-- (shown only, not saved).
-- The popup's parts in order, each made only when asked for (a part made
-- and dropped warns every frame): the test view (sel.from, window.script.lua
-- popupTestView) starts at the n-th one
function M.eraPopup(b, pop, cb, sel)
	cb = cb or {}
	-- the content's outer box (no ground of its own: the window's opaque
	-- ground shows, its frame and round corners kept, era_popup.css.lua)
	local function ground(children)
		return b.Component{ meta = { class = "aom-era-ground" }, layout = column(b, children) }
	end
	if type(pop) ~= "table" then
		-- the same frame as a full popup (a heading line, the fixed
		-- scroll area, the line, the button): the window is placed by its
		-- first size and grew off the screen from a small first one (2026-11-16)
		return ground({
			M.eraHeading(b, " "),
			eraScroll(b, { text(b, "…", "aom-era-text") }),
			b.Component{ meta = { class = "aom-era-sep" } },
			okRow(b, "Close", nil, cb.onClose),
		})
	end
	if pop.paper and pop.paper.form == "words" then return ground(wordsPaper(b, pop, cb.onClose)) end
	local parts = {}
	local function add(fn) parts[#parts + 1] = fn end
	-- an extra edition's front page in the picture's place
	if pop.paper then add(function() return paperUi.paper(b, pop.paper) end) end
	if pop.image then
		add(function() return b.ImageView{ meta = { class = "aom-era-image" }, path = pop.image, scaling = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil } end)
		-- its credit always in sight under it, not in a tooltip: for a
		-- CC BY / BY-SA photo this line is the required attribution
		-- (D-20261117-11)
		if pop.imageCredit then add(function() return text(b, pop.imageCredit, "aom-era-credit, font-scale-annotation") end) end
	end
	for _, sec in ipairs(pop.sections or {}) do
		if sec.rows then
			add(function() return M.sectionTitle(b, sec.label, "aom-era-title", "aom-era-label",
				{ text(b, sec.count or "", "aom-era-count, font-scale-annotation") }) end)
			local open = type(sel) == "table" and type(sel.open) == "table" and sel.open[sec.key] == true
			add(function() return vehicleList(b, sec, open, cb.onMore) end)
		else
			-- the background right under the heading, without a title of
			-- its own (the design); the other sections with theirs
			if sec.plain then
				add(function() return text(b, sec.label, "aom-xt-title, font-scale-headline") end)
			elseif sec.key ~= "background" then add(function() return M.sectionTitle(b, sec.label, "aom-era-title", "aom-era-label") end) end
			local cls = sec.key == "systems" and "aom-era-text, aom-era-item" or "aom-era-text"
			for _, l in ipairs(sec.lines or {}) do add(function() return text(b, l, cls) end) end
		end
	end
	if pop.borrowed then add(function() return text(b, pop.borrowed, "aom-era-small, font-scale-annotation") end) end
	if #(pop.sources or {}) > 0 then
		add(function() return text(b, pop.sourcesLabel or "Sources", "aom-era-sources-label, font-scale-annotation") end)
		for _, l in ipairs(pop.sources) do add(function() return text(b, l, "aom-era-small, font-scale-annotation", pop.sourcesAnyFont) end) end
	end
	local from = type(sel) == "table" and tonumber(sel.from) or nil
	from = (from and from > 1 and #parts > 0) and math.min(math.floor(from), #parts) or 1
	local page = {}
	for k = from, #parts do page[#page + 1] = parts[k]() end
	-- the heading above the scroll area, fixed: scrolled down a long
	-- decade, the player still sees which one it is (as before ui-window;
	-- the UI design, 2026-11-17); a gold line between the scroll area and
	-- the button (05: the text was cut right over it)
	return ground({
		M.eraHeading(b, pop.heading),
		eraScroll(b, page),
		b.Component{ meta = { class = "aom-era-sep" } },
		okRow(b, pop.button or "Close", pop.buttonTip, cb.onClose),
	})
end


-- The rule hint's window (window.script.lua AoMRuleHint; hints.lua popup):
-- in the middle of the screen in base's window colours, not the era
-- popup's sepia (the UI spec's 1A: a rule, not the decade's story). The
-- title bar says "Rule hint"; under it the AoM tag and the hint's heading
-- in the window's gold, its lines as bullets in the body's white, and at
-- the bottom right "Don't show again" (base's framed secondary button)
-- and OK (the primary one). hint: hints.popup (nil while the read has not
-- come back: the same frame with "…"); cb: { onOk(), onNever() }. A
-- layout at the root (a Component there failed in the game's C++ for a
-- card: "Recipe child must be a layout").
function M.ruleHint(b, hint, cb)
	cb = cb or {}
	local h = type(hint) == "table" and hint or nil
	local children = {
		b.Component{ meta = { class = "aom-rh-head" }, layout = row(b, {
			logo.badge(b, "aom-rh-badge"),
			text(b, h and h.heading or " ", "aom-rh-heading, font-scale-headline"),
		}) },
	}
	local lines = h and h.lines or { "…" }
	for _, l in ipairs(lines) do
		-- (the head by language: hints.popup's bullet; "- " without one)
		children[#children + 1] = text(b, h and ((h.bullet or "- ") .. tostring(l)) or l, "aom-rh-line")
	end
	children[#children + 1] = b.Component{ meta = { class = "aom-rh-footer" }, layout = row(b, {
		b.Component{ meta = { class = "aom-spacer" } },
		b.Button{
			meta = { class = "aom-rh-never, " .. M.SECONDARY },
			content = text(b, h and h.never or "Don't show again", "aom-rh-button-text"),
			onClick = function() if cb.onNever then cb.onNever() end end,
		},
		b.Button{
			meta = { class = "aom-rh-ok, " .. M.PRIMARY },
			content = text(b, h and h.ok or "OK", "aom-rh-button-text"),
			onClick = function() if cb.onOk then cb.onOk() end end,
		},
	}) }
	return column(b, children)
end

return M
