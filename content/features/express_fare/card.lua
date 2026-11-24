-- The express fare card's rows, shared by the line window
-- (line.script.lua) and the vehicle window (vehicle_eow.script.lua): a
-- pure function of builtin, base's modules and the card's data
-- (model.lineView / model.vehicleView), so the tests can build it and the
-- two windows show the same parts (the design's "3c", D-20261118-03).
local ui = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"
local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"

local M = {}

-- base's stop watch (gui/entity_window/icons), as the freshness card's
-- clock line has it
M.WATCH = "::/gui/entity_window/icons/symbol_stop_watch.tga"

-- The speed's bar: base's ProgressBar with its threshold marks (as base's
-- RatingBar passes them); its look: card_ui.css.lua ProgressBar!aom-fare-bar.
-- With an estimate, a white mark over it at the estimate: the bar and the
-- mark as children of a FloatingLayout, the bar filling it as in base's
-- ProgressDisplay (entity_window_util.tl), the mark placed by h
-- (model.markH) and mouse transparent, so the bar keeps its tooltip.
local function bar(b, data)
	local br = type(data.bar) == "table" and data.bar or {}
	local pb = b.ProgressBar{
		meta = { class = "aom-fare-bar, font-scale-annotation", tooltip = br.tooltip },
		value = tonumber(br.value) or 0,
		thresholds = type(br.marks) == "table" and br.marks or {},
	}
	local est = tonumber(br.est)
	if not est then return pb end
	return b.Component{ meta = { class = "aom-fare-barbox" }, layout = b.FloatingLayout{ children = {
		b.FloatingLayoutChild{ h = -1, v = -1, item = pb },
		b.FloatingLayoutChild{ h = model.markH(est), v = 0.5, item = b.Component{ meta = { class = "aom-fare-est-mark" }, mouseTransparent = true } },
	} } }
end

-- the card's rows (rated: the speed, its name, the tier, the fare's
-- effect; the bar; how far off the next tier is. Otherwise the notes, in
-- grey)
function M.rows(b, m, data)
	local out = {}
	if data.state == "rated" then
		local fare = type(data.fare) == "table" and data.fare or {}
		local top = {
			b.ImageView{ meta = { tooltip = data.speedTip }, path = ui.ICON.speed },
			ui.text(b, data.speed, "headline", nil, data.speedTip),
		}
		-- the tier takes the free width (card_ui.css.lua aom-fare-tier:
		-- gravity, a gap after the speed) and the effect none
		-- (aom-effect), so the fare and its check sit together at the
		-- right end. In game with base's horizontal-spacer here
		-- (2026-11-17, 43_line_99755) the tier stuck to the speed and
		-- the free width showed between the fare and the check
		top[#top + 1] = ui.text(b, data.tier, "body", "aom-fare-tier")
		top[#top + 1] = ui.effect(b, m, { icon = ui.ICON.fare, label = fare.label, tooltip = fare.tooltip, on = fare.on == true, class = "aom-effect" })
		out[#out + 1] = ui.hbox(b, top)
		-- what the number is, in grey right under it (it read as the top
		-- speed). Its own row: beside the number, in English the tier was
		-- cut to "Lim" (2026-11-19, express_fare_card_overflow_20261119)
		if type(data.speedName) == "string" then out[#out + 1] = ui.text(b, data.speedName, "annotation", "aom-note, aom-fare-speed-name", data.speedTip) end
		out[#out + 1] = bar(b, data)
	end
	-- not measured yet, a kind of line not rated, a freight-only line, a
	-- vehicle on no line: states the player cannot change by an action, in
	-- grey (aom-note); the rated card's "N km/h more" stays white
	local muted = data.state ~= "rated" and "aom-note" or nil
	for _, s in ipairs(type(data.notes) == "table" and data.notes or {}) do
		out[#out + 1] = ui.text(b, s, "annotation", muted, type(data.notesTip) == "string" and data.notesTip or nil)
	end
	return out
end

-- The estimate's rows, under the card's separator (ui.card more): the
-- clock, "as run now" and the speed in bold with its tier, then the grey
-- note that the rating can differ. Empty without an estimate.
function M.estimateRows(b, data)
	local e = type(data.estimate) == "table" and data.estimate or nil
	if not e then return {} end
	return {
		b.Component{ meta = { class = "aom-fare-est" }, layout = ui.hbox(b, {
			b.ImageView{ meta = { class = "aom-fare-est-clock" }, path = M.WATCH },
			ui.text(b, e.label, "annotation"),
			ui.text(b, e.value, "annotation", "aom-fare-est-value"),
		}) },
		-- the tier on its own row: in English it ran past the window's edge
		ui.text(b, e.tier, "annotation", "aom-fare-est-tier"),
		ui.text(b, e.note, "annotation", "aom-note"),
	}
end

-- The vehicle window's first row: "the rating of line X", grey, as a
-- button that opens the line's window (base's vehicle window opens it the
-- same way: react.fireEvent "selectEntity"); onClick nil: the text alone.
function M.lineRow(b, data, onClick)
	local l = type(data.line) == "table" and data.line or nil
	if not l then return nil end
	local t = ui.text(b, l.text, "annotation", "aom-note", l.tip)
	if not onClick then return t end
	return b.Button{ meta = { class = "aom-fare-line-link", tooltip = l.tip }, content = ui.hbox(b, { t }), onClick = onClick }
end

return M
