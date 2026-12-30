-- The extra editions: the window that opens once per game and milestone of
-- the company (company.lua: the first express, limited express, super
-- express, 100, 200 and 300 km/h). It is the era popup's window
-- (window.script.lua AoMEraPopup) with a newspaper's front page where the
-- picture stands (paper_ui.lua), as events.lua's one-off events are; the
-- same marks too (aom_window's s.events[key], set when the window closes),
-- so its keys carry a prefix. Plain data, no react; what it needs of the
-- game comes in with the input (company_world.lua).
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local company = require "hummer_age_of_mobility::/features/aom_window/company.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"
local texts = require "hummer_age_of_mobility::/features/aom_window/extra_text.lua"

local M = {}

local ID = "aom_window"
local PREFIX = "extra_"
local FIELDS = { "kind", "headline", "subhead", "title", "body", "button" }

-- the editions' keys, and each one's milestone
M.ORDER, M.MARK = {}, {}
for i, mark in ipairs(company.ORDER) do
	M.ORDER[i] = PREFIX .. mark
	M.MARK[PREFIX .. mark] = mark
end

-- the milestones shown on the limited express's paper
M.PAST = 3
-- The paper's forms: "side" the picture beside the speed, "past" beside
-- the company's way so far and the speed, "record" beside the top speed, "front" across the page
-- over the headline. Without a picture every one is "figures" (the speed
-- in the picture's place)
M.FORM = { express = "side", limited = "past", super = "front", speed100 = "record", speed200 = "record", speed300 = "front" }
-- The width a train's and a line's name have on each form, by the player's
-- text size (paper.css.lua's captions), and their font (annotation, base's
-- gui/main/font_scaling.css.lua): a longer one ends in an ellipsis
local function every(w) return { small = w, medium = w, large = w } end
local PAGE = every(524)
local FOOT = { small = 352, medium = 312, large = 282 }
M.NAME_W = {
	side = { vehicle = every(328), line = PAGE },
	past = { vehicle = { small = 312, medium = 266, large = 234 }, line = PAGE },
	record = { vehicle = every(328), line = PAGE },
	front = { vehicle = FOOT, line = FOOT },
	figures = { vehicle = PAGE, line = PAGE },
}
local NAME_PX = { small = 12, medium = 15, large = 17 }
-- the width the statistics tab has for a record's line (window.css.lua
-- aom-stat-rec-line), and that text's font (body) by the text size
M.REC_LINE_W = 563
local BODY_PX = { small = 14, medium = 17, large = 19 }
-- the figures of a test view in a game that has not reached the milestone
M.SAMPLE = {
	express = { kmh = 58.6, y = 1908, m = 4, d = 1 }, limited = { kmh = 84.2, y = 1937, m = 6, d = 1 },
	super = { kmh = 163.2, y = 1993, m = 9, d = 1 }, speed100 = { kmh = 100, y = 1926, m = 8, d = 14 },
	speed200 = { kmh = 203.6, y = 1968, m = 5, d = 23 }, speed300 = { kmh = 301.8, y = 2018, m = 3, d = 9 },
}

function M.valid(key) return type(key) == "string" and M.MARK[key] ~= nil end

local function textKey(key, field) return text.runtimeKey(ID, key .. "_" .. field) end

-- the texts for aom_window's F.runtimeStrings
function M.runtimeStrings()
	local out = {}
	for key, mark in pairs(M.MARK) do
		for _, f in ipairs(FIELDS) do out[key .. "_" .. f] = { ja = texts[mark][f].ja, en = texts[mark][f].en } end
	end
	return out
end

-- The first edition not shown yet, by day, or nil. c: the company's table
-- (company.clean's); tiersOn: express fares are on; seenGame, seenGui: as
-- events.due
function M.due(c, tiersOn, seenGame, seenGui)
	seenGame = type(seenGame) == "table" and seenGame or {}
	seenGui = type(seenGui) == "table" and seenGui or {}
	for _, e in ipairs(company.editions(c, tiersOn)) do
		local key = PREFIX .. e.key
		if not seenGame[key] and not seenGui[key] then return key end
	end
	return nil
end

-- a milestone's short name: a tier's as the line window has it, a speed's
local function markName(mark, input)
	if company.KMH[mark] then return text.fill(input.ui("mark_speed"), company.KMH[mark]) end
	return input.tierName(mark)
end

-- The buttons that open the editions again (the era tab): { { key, label
-- ("1926: 100 km/h") } }, by day. input: ui, tierName
function M.buttons(c, tiersOn, input)
	local out = {}
	for i, e in ipairs(company.editions(c, tiersOn)) do
		out[i] = { key = PREFIX .. e.key, label = text.fill(input.ui("extra_label"), e.mark.y or "?", markName(e.key, input)) }
	end
	return out
end

-- a speed as the paper and the statistics tab write it
function M.kmh(v, lang) return number.decimal(v, 1, lang) end

-- The statistics tab's card of the two records: { title, items = { { title,
-- tip, value ("-" without a record), picture, vehicle, line, leg, year } } };
-- the average running speed's only while express fares measure it (tiersOn).
-- line: the line's name, the top speed's with the two stations it was
-- reached between behind it; leg: these alone, for a row of their own,
-- when both do not fit in one (names are never cut here: they wrap).
-- input: lang, font (nil: as the large one), ui, nameOf, pictureOf, test (a
-- test view: { line, from, to } in place of the top speed's, for pictures of
-- long names; a company without the record gets M.SAMPLE's figures)
function M.records(c, tiersOn, input)
	local ui = input.ui
	local function item(e, title, tip)
		if not e then return { title = title, tip = tip, value = ui("dash") } end
		return { title = title, tip = tip, value = M.kmh(e.kmh, input.lang), unit = ui("unit_kmh"), picture = input.pictureOf(e), vehicle = input.nameOf(e),
			line = e.line, year = e.y and text.fill(ui("stats_rec_year"), e.y) or nil }
	end
	local speed, test = c.speed, input.test
	if test then
		speed = {}
		for k, v in pairs(c.speed or M.SAMPLE.speed300) do speed[k] = v end
		speed.line, speed.from, speed.to = test.line or speed.line, test.from, test.to
	end
	local items = { item(speed, ui("extra_top_speed"), ui("stats_rec_speed_tip")) }
	if speed and speed.line and speed.from and speed.to then
		local leg = speed.from .. " → " .. speed.to
		-- (the form "name (more)" the tables' group titles have)
		local whole = text.fill(ui("st_group_with"), speed.line, leg)
		if width.oneLine(whole, input.lang, BODY_PX[input.font] or BODY_PX.large) <= M.REC_LINE_W then
			items[1].line = whole
		else
			items[1].leg = leg
		end
	end
	if tiersOn then items[2] = item(c.service, ui("stats_rec_service"), ui("stats_rec_service_tip")) end
	return { title = ui("stats_records"), items = items }
end

-- The edition's window as data, in the era popup's shape (view.popup), with
-- paper in the picture's place:
--   paper = { form, date, headline, subhead, picture (nil: form "figures"),
--     vehicle, line, label, value, unit, reached (100, 200 or 300; nil for a
--     tier), past = { title, rows = { { name, date } } } (nil: none) }
-- input: lang, font (the player's text size; nil: as the large one, which
-- fits at every size), ui(key), tierName(tier), event (the key), company
-- (company.clean's), pending (the key due), nameOf(entry), pictureOf(entry),
-- dateText(entry), test (a test view: { model, noPicture, sample,
-- vehicle, line }: sample, or a milestone not reached, shows M.SAMPLE;
-- vehicle, line: names in place of the train's and its line's). nil for an unknown key, or a
-- milestone this company has not reached.
function M.popup(input)
	local key = input.event
	if not M.valid(key) then return nil end
	local mark, c, lang, ui = M.MARK[key], input.company, input.lang, input.ui
	local e, test = c.marks[mark], input.test
	local sample = test and (test.sample == true or not e)
	if sample then
		c = company.clean({ marks = { express = M.SAMPLE.express, speed100 = M.SAMPLE.speed100 } })
		c.marks.express.n, c.marks.speed100.n = 1, 2
		e = { n = 3 }
		for k, v in pairs(M.SAMPLE[mark]) do e[k] = v end
		e.model, e.name, e.line = test.model, "Train", "London - Manchester"
		if e.model then e.name = input.nameOf(e) end
		c.marks[mark] = e
	end
	if not e then return nil end
	local t = {}
	for _, f in ipairs(FIELDS) do t[f] = text.pick(texts[mark][f], lang, textKey(key, f)) end
	local picture = not (test and test.noPicture == true) and input.pictureOf(e) or nil
	local past = nil
	if mark == "limited" then
		local rows = {}
		for i, x in ipairs(company.past(c, mark, M.PAST)) do rows[i] = { name = markName(x.key, input), date = input.dateText(x.mark) } end
		if #rows > 0 then past = { title = ui("extra_past"), rows = rows } end
	end
	-- (no way so far: the plain form, its picture is wider)
	local form = picture and (M.FORM[mark] == "past" and not past and "side" or M.FORM[mark]) or "figures"
	local font = NAME_PX[input.font] and input.font or "large"
	local function name(field, s) return width.fit(s, lang, NAME_PX[font], M.NAME_W[form][field][font]) end
	return {
		event = key,
		title = ui("extra_title"),
		heading = t.kind,
		paper = {
			form = form,
			date = input.dateText(e), headline = t.headline, subhead = t.subhead, picture = picture,
			vehicle = name("vehicle", test and test.vehicle or input.nameOf(e)), line = name("line", test and test.line or e.line),
			label = ui(company.KMH[mark] and "extra_top_speed" or "extra_service"), value = M.kmh(e.kmh, lang), unit = ui("unit_kmh"),
			reached = company.KMH[mark], past = picture and past or nil,
		},
		-- (the story's title stands over its text, not beside base's
		-- heading line: plain)
		sections = { { key = "story", label = t.title, plain = true, lines = { t.body } } },
		sources = {},
		button = t.button,
		pending = input.pending == key and key or nil,
	}
end

return M
