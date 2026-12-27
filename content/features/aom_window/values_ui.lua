-- The widgets of values_view.lua's blocks (docs/aom_window_values_ingame.md).
-- Pure, as ui.lua: builtin is passed in, and what needs the game (the
-- chart's colours, base's rating bar) comes from window.script.lua. A
-- widget made and not put in the tree warns every frame, so each is made
-- only where it goes. The sizes are window.css.lua's aom-val-, aom-ix-,
-- aom-pyr-, aom-tv- and aom-tt- classes.
local M = {}

local BODY, SMALL = ", font-scale-body", ", font-scale-annotation"

local function card(b, U, children)
	return b.Component{ meta = { class = "aom-val-card" }, layout = U.column(b, children) }
end

local function box(b, class) return b.Component{ meta = { class = class } } end

------------------------------------------------------------------------
-- prices and wages
------------------------------------------------------------------------

-- base's chart colours 1 (prices) and 2 (wages); the years to come in the
-- same mixed into the card's ground, opaque
M.INDEX_COLOR = {
	wage = { 0xff, 0xff, 0x31 }, price = { 0x8a, 0xb9, 0xf1 },
	["wage-later"] = { 0x9e, 0xa1, 0x33 }, ["price-later"] = { 0x5e, 0x7b, 0x9d },
	now = { 0xff, 0xff, 0xff },
}

local function labels(t)
	-- called every frame: a look into the texts made with the block. The
	-- key as values_view.tickKey's; "" for a value that is no tick
	return function(v)
		if type(v) ~= "number" or v ~= v then return "" end
		return t[math.floor(v * 1000 + 0.5)] or ""
	end
end

-- what the drawn graph depends on (the window keeps its tree meanwhile):
-- the lines follow from the legend's rates and years
function M.indexKey(blk)
	local parts = { "indexchart", blk.now, blk.xMax, blk.yMax }
	for _, l in ipairs(blk.legend) do parts[#parts + 1] = l.name .. " " .. l.value end
	for _, y in ipairs(blk.yTicks) do parts[#parts + 1] = labels(blk.yLabels)(y) end
	for _, s in ipairs(blk.series) do parts[#parts + 1] = s.key .. " " .. string.format("%.6f", s.ys[#s.ys]) end
	for i, p in ipairs(parts) do parts[i] = tostring(p) end
	return table.concat(parts, "|")
end

-- vec4(r, g, b, a): the game's colour
function M.indexChart(b, blk, vec4)
	local row = {}
	local function legend(swatch, s)
		row[#row + 1] = b.Component{ meta = { class = "aom-ix-legend" }, layout = b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = {
			box(b, swatch), b.TextView{ meta = { class = "aom-ix-legend-text" .. BODY }, text = s } } } }
	end
	legend("aom-ix-key-now", blk.now)
	for _, l in ipairs(blk.legend) do legend("aom-ix-key-" .. l.key, l.name .. "  " .. l.value) end
	local series = {}
	for i, s in ipairs(blk.series) do
		local c = M.INDEX_COLOR[s.key]
		series[i] = b.Series{ label = "", type = "LINE", color = vec4(c[1] / 255, c[2] / 255, c[3] / 255, 1), lineWidth = 2,
			gradientFill = false, xValues = s.xs, yValues = s.ys }
	end
	local V = b.type.Orientation.Vertical
	return b.Component{ meta = { class = "aom-val-card" }, layout = b.BoxLayout{ orientation = V, children = {
		b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = row },
		b.Chart{
			meta = { class = "aom-ix-chart, chart" .. BODY, mouseTransparent = true },
			series = series, xAxisMin = blk.xMin, xAxisMax = blk.xMax, yAxisMin = 0, yAxisMax = blk.yMax,
			xAxisMarkers = blk.xTicks, yAxisMarkers = blk.yTicks,
			xAxisLabelFormatter = labels(blk.xLabels), yAxisLabelFormatter = labels(blk.yLabels),
		},
	} } }
end

------------------------------------------------------------------------
-- the industry unlock
------------------------------------------------------------------------

-- chips a line beside the label: with the longest one (Polish) three still
-- fit the card at the large font
M.CHIPS_UNLOCK = 3

-- U: ui.lua's module (its text, row, column, chips)
function M.unlock(b, blk, out, U)
	local parts = {}
	if blk.label then
		parts[1] = U.row(b, { U.text(b, blk.label, "aom-pyr-label"), U.chipLines(b, blk.chips, M.CHIPS_UNLOCK) })
	end
	if #blk.cols > 0 then
		local top = 0
		for _, c in ipairs(blk.cols) do top = math.max(top, c.now + c.miss + c.above) end
		local cols = {}
		for i, c in ipairs(blk.cols) do
			local steps = {}
			-- down to one ground: room over the lower ones
			local pad = top - c.now - c.miss - c.above
			if pad > 0 then steps[1] = box(b, "aom-pyr-pad-" .. pad) end
			for _, s in ipairs({ { "aom-pyr-above", c.above }, { "aom-pyr-short", c.miss }, { "aom-pyr-now", c.now } }) do
				for _ = 1, s[2] do steps[#steps + 1] = box(b, s[1]) end
			end
			steps[#steps + 1] = b.TextView{ meta = { class = "aom-pyr-name" .. SMALL, tooltip = c.tip }, text = c.name }
			steps[#steps + 1] = U.text(b, c.step, "aom-pyr-step")
			steps[#steps + 1] = U.text(b, c.note, c.short and "aom-pyr-note-short" or "aom-pyr-note")
			cols[i] = b.Component{ meta = { class = i > 1 and "aom-pyr-col, aom-pyr-gap" or "aom-pyr-col" }, layout = U.column(b, steps) }
		end
		parts[#parts + 1] = b.Component{ meta = { class = "aom-pyr-cols" }, layout = U.row(b, cols) }
		local legend = {}
		for _, k in ipairs({ "now", "short", "above" }) do
			legend[#legend + 1] = b.Component{ meta = { class = "aom-pyr-legend" }, layout = U.row(b, {
				box(b, "aom-pyr-key-" .. k), U.text(b, blk.legend[k], "aom-pyr-legend-text, font-scale-annotation") }) }
		end
		parts[#parts + 1] = U.row(b, legend)
	end
	out[#out + 1] = card(b, U, parts)
end

------------------------------------------------------------------------
-- the towns
------------------------------------------------------------------------

-- base's rating icons (town_util.tl getRatingByKey)
local ICONS = "::/game_mechanics/towns/icons/"
M.RATING_ICONS = {
	urban_care = ICONS .. "relation_shield_check_circle.tga", traffic_congestion = ICONS .. "vehicle_cars.tga",
	people_happiness = ICONS .. "relation_person_emote_happy.tga", cargo_delivery = ICONS .. "relation_cargo_time.tga",
	noise = ICONS .. "symbol_noise.tga", pollution = ICONS .. "symbol_pollution.tga",
}

-- a value in the middle of a step's sixth: base's bar counts the same step
-- from it, whatever its rounding
function M.stepValue(step) return (step + 0.5) / 6 end

local function lowest(b, U, low, cb)
	-- the icon beside the bar: the rating differs from town to town, so it
	-- cannot stand in the heading as in base's table
	local bar = cb.ratingBar and cb.ratingBar(M.stepValue(low.step), low.tip) or nil
	if not bar then
		bar = b.ProgressBar{ meta = { class = "aom-tv-bar, aom-tv-bar-" .. low.step, tooltip = low.tip }, value = low.step / 5, thresholds = { 0.2, 0.4, 0.6, 0.8 } }
	end
	return b.Component{ meta = { class = "aom-tv-lowest" }, layout = U.row(b, {
		b.ImageView{ meta = { class = "aom-tv-icon", tooltip = low.tip }, path = M.RATING_ICONS[low.key] },
		b.Component{ meta = { class = "aom-tv-gauge" }, layout = U.row(b, { bar }) },
	}) }
end

-- the button for the towns past blk.limit, as the window's other folds
-- (ui.lua kind "more")
local function moreTowns(b, blk, out, cb, open, U)
	if not blk.more then return end
	out[#out + 1] = b.Button{
		meta = { class = "aom-more" },
		content = b.Component{ meta = { class = "aom-more-row" }, layout = U.row(b, {
			b.ImageView{ meta = { class = "aom-more-arrow" }, path = open and U.ARROW_UP or U.ARROW_DOWN },
			U.text(b, open and blk.less or blk.more, "aom-more-text, font-scale-annotation"),
			box(b, "aom-spacer"),
		}) },
		onClick = function() if cb.onFold then cb.onFold(blk.key, open) end end,
	}
end

-- open: the towns past blk.limit too
function M.towns(b, blk, out, cb, open, U)
	local head = {}
	for i, c in ipairs(blk.columns) do head[i] = U.text(b, c.head, "aom-tv-" .. c.key .. ", aom-cell-header") end
	out[#out + 1] = U.row(b, head)
	for i, r in ipairs(blk.rows) do
		if i > blk.limit and not open then break end
		local cells = {}
		for j, c in ipairs(blk.columns) do
			local k = c.key
			if k == "lowest" and r.low then cells[j] = lowest(b, U, r.low, cb)
			else cells[j] = U.text(b, k ~= "lowest" and r[k] or blk.dash, "aom-tv-" .. k) end
		end
		out[#out + 1] = U.striped(b, i, U.row(b, cells))
	end
	moreTowns(b, blk, out, cb, open, U)
end

------------------------------------------------------------------------
-- where the travel time goes
------------------------------------------------------------------------

-- a table in a frame: the names left, the numbers right under their
-- headings, a part's heading with its colour before it; the bar in pieces of
-- set widths
function M.trips(b, blk, out, cb, open, U)
	local head = {}
	for i, c in ipairs(blk.columns) do
		if c.part then
			-- the spacer puts the two at the right, over the numbers
			head[i] = b.Component{ meta = { class = "aom-tt-head-" .. c.key }, layout = U.row(b, {
				box(b, "aom-spacer"), box(b, "aom-tt-key, aom-tt-c-" .. c.key), U.text(b, c.head, "aom-tt-label-" .. c.key .. ", aom-cell-header") }) }
		else
			head[i] = U.text(b, c.head, "aom-tt-" .. c.key .. ", aom-cell-header")
		end
	end
	local rows = { b.Component{ meta = { class = "aom-tt-row" }, layout = U.row(b, head) } }
	for i, r in ipairs(blk.rows) do
		if i > blk.limit and not open then break end
		local cells = {}
		for j, c in ipairs(blk.columns) do
			if c.key == "bar" then
				local pieces = {}
				for k, p in ipairs(r.bar) do pieces[k] = box(b, "aom-tt-piece, aom-tt-w-" .. p.w .. ", aom-tt-c-" .. p.key) end
				cells[j] = b.Component{ meta = { class = "aom-tt-bars" }, layout = #pieces > 0 and U.row(b, pieces) or nil }
			else
				cells[j] = U.text(b, r[c.key] or blk.dash, "aom-tt-" .. c.key)
			end
		end
		rows[#rows + 1] = b.Component{ meta = { class = i % 2 == 0 and "aom-tt-row, aom-tt-even" or "aom-tt-row" }, layout = U.row(b, cells) }
	end
	out[#out + 1] = b.Component{ meta = { class = "aom-tt-card" }, layout = U.column(b, rows) }
	moreTowns(b, blk, out, cb, open, U)
end

return M
