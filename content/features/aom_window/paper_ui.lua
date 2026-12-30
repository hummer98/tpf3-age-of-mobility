-- The extra edition's front page (extras.lua popup's paper) where the era
-- popup has its picture, and as wide: on paper, in sepia, the
-- nameplate with the day, a double rule, the headline, and by the form the
-- train's picture beside or over the figures. builtin is passed in (a
-- recorder in the tests); pure. The sizes are paper.css.lua's aom-xt-*
-- classes.
local M = {}

M.NAMEPLATE = "hummer_age_of_mobility::/features/aom_window/nameplate.tga"

local function words(b, s, class, scale)
	return b.TextView{ meta = { class = class .. ", font-scale-" .. scale }, text = tostring(s or "") }
end

local function row(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = children }
end

local function column(b, children)
	return b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = children }
end

local function box(b, class, layout) return b.Component{ meta = { class = class }, layout = layout } end

local function space(b, class) return b.Component{ meta = { class = class } } end

local function image(b, path, class)
	return b.ImageView{ meta = { class = class }, path = path, scaling = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil }
end

-- the train and under it its line (none for a train on no line)
local function caption(b, p, class)
	local out = { words(b, p.vehicle, class or "aom-xt-text", "annotation") }
	if p.line then out[2] = words(b, p.line, class or "aom-xt-text", "annotation") end
	return out
end

local function photo(b, p, form)
	return box(b, "aom-xt-frame-" .. form, row(b, { image(b, p.picture, "aom-xt-photo-" .. form) }))
end

-- the names under a picture; at the right beside the record, whose picture
-- is there: the line's name from the page's left edge would stand apart from
-- the train's, under the three speeds
local function nameClass(p) return p.form == "record" and "aom-xt-right" or "aom-xt-text" end

-- the picture beside the figures, the train's name under it as wide as it
local function photoColumn(b, p)
	return column(b, { photo(b, p, p.form), box(b, "aom-xt-caption-" .. p.form, column(b, { words(b, p.vehicle, nameClass(p), "annotation") })) })
end

-- the three speeds, those reached dark
local function cells(b, reached)
	local out = {}
	for i, k in ipairs({ 100, 200, 300 }) do
		local on = k <= reached and "-on" or ""
		out[i] = box(b, "aom-xt-cell" .. on, row(b, { words(b, k, "aom-xt-cell-text" .. on, "body") }))
	end
	return box(b, "aom-xt-cells", row(b, out))
end

local function side(b, p)
	local right = {}
	if p.past then
		right[#right + 1] = words(b, p.past.title, "aom-xt-bold", "body")
		right[#right + 1] = space(b, "aom-xt-rule-side")
		for _, r in ipairs(p.past.rows) do
			right[#right + 1] = box(b, "aom-xt-past", row(b, {
				words(b, r.name, "aom-xt-text", "annotation"), space(b, "aom-xt-spacer"), words(b, r.date, "aom-xt-text", "annotation") }))
		end
	end
	right[#right + 1] = space(b, "aom-xt-rule-speed-" .. p.form)
	right[#right + 1] = words(b, p.label, "aom-xt-text", "annotation")
	right[#right + 1] = row(b, { words(b, p.value, "aom-xt-bold", "title-2"), words(b, p.unit, "aom-xt-unit", "body") })
	return box(b, "aom-xt-body", row(b, {
		box(b, "aom-xt-photo-column", photoColumn(b, p)),
		box(b, "aom-xt-column-" .. p.form, column(b, right)),
	}))
end

local function record(b, p)
	return box(b, "aom-xt-body", row(b, {
		box(b, "aom-xt-record", column(b, {
			words(b, p.label, "aom-xt-middle", "body"),
			words(b, p.value, "aom-xt-middle-bold", "title-0"),
			words(b, p.unit, "aom-xt-middle", "headline"),
			cells(b, p.reached),
		})),
		photoColumn(b, p),
	}))
end

local function figures(b, p)
	local inner = {
		words(b, p.label, "aom-xt-across", "headline"),
		box(b, "aom-xt-middle-row", row(b, { words(b, p.value, "aom-xt-bold", "title-0"), words(b, p.unit, "aom-xt-unit", "title-2") })),
	}
	if p.reached then inner[#inner + 1] = cells(b, p.reached) end
	return {
		space(b, "aom-xt-rule, aom-xt-rule-gap"),
		box(b, "aom-xt-figures", column(b, inner)),
		space(b, "aom-xt-rule"),
		box(b, "aom-xt-caption-figures", column(b, caption(b, p, "aom-xt-across"))),
	}
end

-- the nameplate with the day, and the double rule under it
local function masthead(b, date)
	return {
		box(b, "aom-xt-plate-row", row(b, { image(b, M.NAMEPLATE, "aom-xt-plate"), space(b, "aom-xt-spacer"), words(b, date, "aom-xt-date", "body") })),
		space(b, "aom-xt-rule, aom-xt-rule-top"),
		space(b, "aom-xt-rule, aom-xt-rule-under"),
	}
end

-- the page of the heritage train's petition (heritage_train/petition_ui.lua):
-- the picture across it (none: no place for one), the headline, the train
-- and its line. As high as what is on it (petition.css.lua aom-pt-paper).
-- p: { date, picture, head, subhead, vehicle, line }; the big events' offers
-- (expo/papers.lua) have a subhead, no train
function M.petition(b, p)
	local parts = masthead(b, p.date)
	if p.picture then parts[#parts + 1] = photo(b, p, "front") end
	parts[#parts + 1] = words(b, p.head, "aom-xt-headline", "title-1")
	if p.subhead then parts[#parts + 1] = words(b, p.subhead, "aom-xt-subhead", "headline") end
	for _, s in ipairs({ p.vehicle or false, p.line or false }) do
		if s then parts[#parts + 1] = words(b, s, "aom-xt-text", "annotation") end
	end
	return box(b, "aom-xt-paper, aom-pt-paper", column(b, parts))
end

-- the page; p: extras.lua popup's paper
function M.paper(b, p)
	local parts = masthead(b, p.date)
	-- no picture and no figures (the big events', expo/papers.lua): as high
	-- as its words
	if p.form == "words" then
		parts[#parts + 1] = words(b, p.headline, "aom-xt-headline, aom-xt-words-first", "title-1")
		parts[#parts + 1] = words(b, p.subhead, "aom-xt-subhead, aom-xt-words-last", "headline")
		return box(b, "aom-xt-paper, aom-xt-page-words", column(b, parts))
	end
	local function add(x) parts[#parts + 1] = x end
	if p.form == "front" then add(photo(b, p, "front")) end
	add(words(b, p.headline, "aom-xt-headline", "title-1"))
	add(words(b, p.subhead, "aom-xt-middle", "headline"))
	if p.form == "side" or p.form == "past" then
		add(side(b, p))
	elseif p.form == "record" then
		add(record(b, p))
	elseif p.form == "front" then
		-- the speed has a place of its own: a long name is cut before it
		add(box(b, "aom-xt-foot", row(b, {
			box(b, "aom-xt-foot-names", column(b, caption(b, p))),
			box(b, "aom-xt-foot-speed", column(b, {
				words(b, p.label, "aom-xt-foot-label", "annotation"),
				box(b, "aom-xt-foot-value", row(b, { words(b, p.value, "aom-xt-bold", "body"), words(b, p.unit, "aom-xt-foot-unit", "body") })),
			})),
		})))
	else
		for _, x in ipairs(figures(b, p)) do add(x) end
	end
	-- beside figures the line's name has the page's whole width, under both
	if p.line and (p.form == "side" or p.form == "past" or p.form == "record") then
		add(box(b, "aom-xt-caption-line", column(b, { words(b, p.line, nameClass(p), "annotation") })))
	end
	return box(b, "aom-xt-paper, aom-xt-page" .. (p.form == "past" and "-past" or ""), column(b, parts))
end

return M
