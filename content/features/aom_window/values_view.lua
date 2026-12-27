-- The AoM window's values of this game as pictures, as plain data (no api,
-- no react; docs/aom_window_values_ingame.md): the economy tab's graph of
-- prices and wages (M.index), the growth tab's industry unlock (M.unlock)
-- and its town table (M.towns), the speed tab's table of travel times
-- (M.trips). view.lua puts them in the tabs,
-- values_ui.lua lays them out, M.shown gives the readout what they said.
-- Values only: the rules are the tabs' own rows (D-20261126-22).
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"
local prosperityModel = require "hummer_age_of_mobility::/features/prosperity_xp/model.lua"

local M = {}

local fill = text.fill

-- v as a number, nil for NaN, the infinities and anything else
local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- "x1.06", in the language's own form (tabs.UI value_index)
local function times(v, input, ui)
	return fill(ui("value_index"), number.decimal(v, 2, input.lang))
end

local function percent(v) return math.floor(v * 100 + 0.5) end

------------------------------------------------------------------------
-- prices and wages
------------------------------------------------------------------------

-- the axis: 1900 to 2050, and by half centuries once the game is past that
M.INDEX_FROM, M.INDEX_TO, M.INDEX_MORE = 1900, 2050, 50
-- more ticks than this up the axis: only the powers of ten
M.INDEX_TICKS = 8

-- A tick's place in the label tables. The chart hands its formatter the
-- marker back, perhaps through a 32 bit float, so not the number itself.
function M.tickKey(v)
	v = num(v)
	return v and math.floor(v * 1000 + 0.5) or nil
end

local function log10(v) return math.log(v) / math.log(10) end

-- 1, 2, 5, 10, 20 .. up to the first at or above top
local function steps125(top)
	local out, unit = {}, 1
	while true do
		for _, k in ipairs({ 1, 2, 5 }) do
			out[#out + 1] = k * unit
			if k * unit >= top then return out end
		end
		unit = unit * 10
	end
end

-- The graph's block: { kind = "indexchart", key, title, fallback (the
-- heading when it cannot be drawn), year, now (its text), legend = { {
-- key, name, value } }, xMin, xMax, yMax, xTicks, xLabels, yTicks, yLabels
-- (by M.tickKey), series = { { key, xs, ys } } in drawing order (the first
-- on top, as the game draws them) }. y is the logarithm of the index. nil
-- with price_index off, without a year or the rates, and with vanilla's
-- inflation at "None" (two flat lines).
function M.index(input, ui, fallback)
	local rates, year = input.inflation, num(input.year)
	if input.isOn("price_index") ~= true or type(rates) ~= "table" or not year or year < M.INDEX_FROM then return nil end
	if not (num(rates.wage) and num(rates.price)) or (rates.wage <= 0 and rates.price <= 0) then return nil end
	local last = M.INDEX_TO
	while last < year do last = last + M.INDEX_MORE end
	local b = { kind = "indexchart", key = "index", title = ui("index_heading"), fallback = fallback, year = year, now = fill(ui("index_now"), year),
		xMin = M.INDEX_FROM, xMax = last, xTicks = {}, xLabels = {}, yTicks = {}, yLabels = {}, series = {}, legend = {} }
	-- every 30 years as far as 2050, then every 50 (30 would leave the end
	-- without a year)
	local span = last - M.INDEX_FROM
	for y = M.INDEX_FROM, last, span <= 150 and 30 or 50 * math.ceil(span / 400) do
		b.xTicks[#b.xTicks + 1] = y
		b.xLabels[M.tickKey(y)] = tostring(y)
	end
	local lines = { { key = "wage", name = "stats_wage", at = priceIndex.wageAt }, { key = "price", name = "stats_price", at = priceIndex.priceAt } }
	local highest = 1
	for _, l in ipairs(lines) do highest = math.max(highest, l.at(last, rates)) end
	local ticks = steps125(highest)
	b.yMax = log10(ticks[#ticks])
	local thin = #ticks > M.INDEX_TICKS
	for _, v in ipairs(ticks) do
		local power = tostring(string.format("%.0f", v)):match("^10*$") ~= nil
		if not thin or power then
			b.yTicks[#b.yTicks + 1] = log10(v)
			b.yLabels[M.tickKey(log10(v))] = fill(ui("value_index"), number.whole(v, input.lang))
		end
	end
	-- by decades, and this year: the lines are straight on this scale
	local function part(l, key, from, to)
		if from >= to then return end
		local xs, ys = { from }, {}
		for y = (math.floor(from / 10) + 1) * 10, to - 1, 10 do xs[#xs + 1] = y end
		xs[#xs + 1] = to
		for i, y in ipairs(xs) do ys[i] = log10(l.at(y, rates)) end
		b.series[#b.series + 1] = { key = key, xs = xs, ys = ys }
	end
	for _, l in ipairs(lines) do
		part(l, l.key, M.INDEX_FROM, year)
		b.legend[#b.legend + 1] = { key = l.key, name = ui(l.name), value = times(l.at(year, rates), input, ui) }
	end
	for _, l in ipairs(lines) do part(l, l.key .. "-later", year, last) end
	b.series[#b.series + 1] = { key = "now", xs = { year, year }, ys = { 0, b.yMax } }
	return b
end

------------------------------------------------------------------------
-- the industry unlock
------------------------------------------------------------------------

-- a town name of more letters than this may need two lines in its column
M.NAME_LETTERS = 14
-- What a line of a name may take: the column (window.css.lua VAL.COL_W); 4
-- less for one the game could wrap, as it wraps some up to 3.3 px short of
-- their box (e2e pictures). The names' font (annotation) by the player's text
-- size, as base's gui/main/font_scaling.css.lua has it
M.NAME_W, M.NAME_WRAP = 123, 4
M.NAME_PX = { small = 12, medium = 15, large = 17 }

local LETTER = "[%z\1-\127\194-\244][\128-\191]*"

-- The name as its column shows it: at most two lines, none wider than
-- M.NAME_W (the game clips a word wider than the column).
-- 1. more than M.NAME_LETTERS with a hyphen: a break after the hyphen that
--    leaves the longer line shortest
-- 2. one that fits, or that the game wraps in two (at spaces and hyphens):
--    as it is
-- 3. a word too wide: a break inside it, both lines about as wide, with a
--    hyphen between Latin or Cyrillic letters
-- 4. too long for two lines: its end left out (the tooltip has the name)
-- font: "small", "medium" or "large"; unknown: the large one, which fits at
-- every size.
function M.breakName(name, lang, font)
	name = tostring(name)
	local size = M.NAME_PX[font] or M.NAME_PX.large
	local function fits(s)
		return width.px(s, lang, size) <= M.NAME_W - (s:find("[ %-].") and M.NAME_WRAP or 0)
	end
	local list = {}
	for ch in name:gmatch(LETTER) do list[#list + 1] = ch end
	-- (not UTF-8: nothing to cut safely)
	if table.concat(list) ~= name then return name end
	local function part(i, j) return (table.concat(list, "", i, j):gsub("^ +", ""):gsub(" +$", "")) end
	-- of the breaks after letter i that lines(i) gives two lines for, the one
	-- whose longer line measures shortest
	local function best(measure, lines)
		local shortest, a, z
		for i = 1, #list - 1 do
			local l, r = lines(i)
			local longer = l and math.max(measure(l), measure(r))
			if longer and (not shortest or longer < shortest) then shortest, a, z = longer, l, r end
		end
		return a, z
	end
	-- (by letters, not px: the name breaks alike at every size)
	if #list > M.NAME_LETTERS then
		local a, z = best(function(s) return select(2, s:gsub("[^\128-\191]", "")) end, function(i)
			if list[i] == "-" then return part(1, i), part(i + 1, #list) end
		end)
		if a and fits(a) and fits(z) then return a .. "\n" .. z end
	end
	-- the lines as the game wraps them
	local from, last, n, wide = 1, nil, 1, false
	for i = 1, #list do
		local stop = i == #list or list[i] == " " or list[i] == "-"
		if stop and not fits(part(from, i)) then
			if last then from, n = last + 1, n + 1 end
			wide = wide or not fits(part(from, i))
		end
		if stop then last = i end
	end
	if n <= 2 and not wide then return name end
	-- a letter of an alphabet: ASCII, or two bytes (Latin, Cyrillic)
	local function alphabetic(ch) return #ch == 2 or ch:find("^%a$") ~= nil end
	local function lines(i)
		local a = part(1, i)
		if alphabetic(list[i]) and alphabetic(list[i + 1]) then a = a .. "-" end
		return a, part(i + 1, #list)
	end
	local a, z = best(function(s) return width.px(s, lang, size) end, function(i)
		local l, r = lines(i)
		if fits(l) and fits(r) then return l, r end
	end)
	if a then return a .. "\n" .. z end
	-- the longest first line, at a space or a hyphen where there is one
	local at, word = 1, nil
	for i = 1, #list - 1 do
		if fits((lines(i))) then at = i end
		if (list[i] == " " or list[i] == "-") and fits(part(1, i)) then word = i end
	end
	at = word or at
	a = lines(at)
	local to = #list
	while to > at + 1 and not fits(part(at + 1, to) .. "…") do to = to - 1 end
	return a .. "\n" .. part(at + 1, to) .. "…"
end

-- Industry_unlock's pyramid (D-20261225-04) against the next unlock's
-- height. input.unlock: its saved slice; input.unlockRules:
-- industry_unlock/rules.lua; input.font: the player's text size (breakName);
-- chip(c): a cargo as { name, icon }.
-- The section's blocks: its heading (key "pyramid": a test view may start
-- there), then { kind = "unlock", height, label, chips (both nil before the
-- game script's first look), cols = { { id, name, tip, level, need, now,
-- miss, above (steps), step, note, short } } from left to right, legend }.
-- None once everything is unlocked, or with nothing left to unlock.
function M.unlock(input, ui, blocks, chip)
	local R, s = input.unlockRules, input.unlock
	if input.isOn("industry_unlock") ~= true or type(R) ~= "table" then return end
	s = type(s) == "table" and s or {}
	if s.allDone == true then return end
	local n = type(s.next) == "table" and s.next or nil
	-- looked at (s.month) and nothing next: nothing this map can unlock
	if not n and s.month ~= nil then return end
	n = n or {}
	local soon = n.soon == true
	-- the next unlock's height, not the one above the last: some heights
	-- have nothing to unlock and are passed over
	local height = num(n.h) or R.FIRST
	local b = { kind = "unlock", height = height, soon = soon or nil, cols = {},
		legend = { now = ui("legend_now"), short = ui("legend_short"), above = ui("legend_above") } }
	local ids = type(n.ids) == "table" and n.ids or {}
	if #ids > 0 then
		b.label = ui((soon and "unlock_soon_" or "unlock_next_") .. (#ids > 1 and "many" or "one"))
		b.chips = {}
		chip = chip or function(c)
			local info = type(input.cargoInfo) == "function" and input.cargoInfo(c) or nil
			return { name = type(info) == "table" and info.name or tostring(c), icon = type(info) == "table" and info.icon or nil }
		end
		for i, id in ipairs(ids) do b.chips[i] = chip(id) end
	end
	-- the towns whose level this GUI read (the game script leaves the
	-- others out of the pyramid too)
	local read = {}
	for _, t in ipairs(type(input.towns) == "table" and input.towns or {}) do
		if num(t.level) then read[#read + 1] = t end
	end
	local left, right = {}, {}
	for i, r in ipairs(R.rows(read, height)) do
		-- next month's unlock goes by the height recorded: reached,
		-- whatever the town's level has become since
		local short = soon and 0 or r.short
		local name = r.name or tostring(r.id)
		local above = r.level > r.need
		local c = { id = r.id, name = M.breakName(name, input.lang, input.font), tip = name, level = r.level, need = r.need,
			now = r.need - short, miss = short, above = above and 1 or 0,
			step = short > 0 and fill(ui("pyramid_step"), r.level, r.need) or fill(ui("pyramid_need"), r.level),
			note = short > 0 and fill(ui("pyramid_short"), short) or ui("pyramid_done"), short = short > 0 or nil }
		-- the first in the middle, the second left of it, the third right
		if i % 2 == 1 then right[#right + 1] = c else table.insert(left, 1, c) end
	end
	for _, list in ipairs({ left, right }) do for _, c in ipairs(list) do b.cols[#b.cols + 1] = c end end
	blocks[#blocks + 1] = { kind = "h", text = ui("unlock_heading"), key = "pyramid" }
	if b.label or #b.cols > 0 then blocks[#blocks + 1] = b end
	if #b.cols == 0 then blocks[#blocks + 1] = { kind = "p", text = ui("no_towns") } end
end

------------------------------------------------------------------------
-- the towns
------------------------------------------------------------------------

-- the six ratings of base town_util.GetRatings, in its order; names are
-- base's own strings (_("Reputation") ...), these the fallback
M.RATINGS = {
	{ key = "urban_care", base = "Reputation", ja = "評判", en = "Reputation" },
	{ key = "traffic_congestion", base = "Traffic", ja = "交通", en = "Traffic" },
	{ key = "people_happiness", base = "Happiness", ja = "幸福度（住民の満足）", en = "Happiness" },
	{ key = "cargo_delivery", base = "Delivery", ja = "配達", en = "Delivery" },
	{ key = "noise", base = "Noise", ja = "騒音", en = "Noise" },
	{ key = "pollution", base = "Pollution", ja = "公害", en = "Pollution" },
}

-- towns shown before the rest are asked for
M.TOWNS_SHOWN = 10
-- the columns in order: the rows' field, the heading
M.COLUMNS = {
	{ key = "town", head = "col_town" }, { key = "level", head = "col_level" }, { key = "lowest", head = "col_lowest", field = "low" },
	{ key = "speed", head = "col_trip_speed" }, { key = "cargo", head = "col_steady_cargo" }, { key = "exp", head = "col_town_exp" },
}

-- a rating's filled marks of 5, as base's RatingBar counts them
-- (town_react_util.tl: numFractions 5, so by sixths)
function M.ratingStep(v)
	return math.max(0, math.min(5, math.floor(v / (1 / 6))))
end

-- Every town by its lowest rating, the lowest first: { kind = "towns",
-- key, columns = { { key, head } }, rows = { { id, town, level,
-- low = { key, step, pct, tip }, speed, cargo, exp } }, limit, more, less,
-- dash }. A value a town lacks is nil (drawn as dash); a column without
-- any is left out.
function M.towns(input, ui, blocks)
	local speedModel = input.isOn("passenger_speed_xp") == true and input.models and input.models.speed or nil
	local prosperityOn = input.isOn("prosperity_xp") == true
	local hist = type(input.psx) == "table" and type(input.psx.hist) == "table" and input.psx.hist or {}
	local steady = prosperityOn and type(input.prosperity) == "table" and type(input.prosperity.towns) == "table" and input.prosperity.towns or {}
	local rows = {}
	for _, t in ipairs(type(input.towns) == "table" and input.towns or {}) do
		local id = tostring(t.id)
		local low, rating
		for _, r in ipairs(M.RATINGS) do
			local v = type(t.ratings) == "table" and num(t.ratings[r.key]) or nil
			if v and (low == nil or v < low) then low, rating = v, r end
		end
		local row = { id = t.id, town = tostring(t.name or id), level = num(t.level) and tostring(t.level) or nil }
		if low then
			local name = input.ratingName and input.ratingName(rating) or text.pick(rating, input.lang)
			-- the rating, then the heading and what lowers it, where there is
			-- a cause to tell. Joined by line breaks only: a colon or a
			-- bracket differs by language
			local tip, lowers = { fill(ui("rating_tip"), name, percent(low)) }, tabs.RATING_LOWERS[rating.key]
			if lowers then
				tip[2], tip[3] = ui("col_rating_lowers"), input.tr("aom_window", "rating_lowers_" .. rating.key, lowers)
			end
			row.low = { key = rating.key, step = M.ratingStep(low), pct = percent(low), tip = table.concat(tip, "\n") }
		end
		-- the trips to other towns only: those within a town are not rated
		-- (D-20261126-04)
		local mult = 1
		if speedModel then
			local h = hist[id]
			local mean, n = speedModel.mean(type(h) == "table" and h.o or nil)
			mean = num(mean)
			if mean then
				row.speed = number.percent(percent(mean), input.lang)
				mult = speedModel.multiplier(mean, n)
			end
		end
		local p = steady[id]
		if type(p) == "table" and (num(p.need) or 0) > 0 then
			row.cargo = fill(ui("types_cell"), num(p.have) or 0, p.need)
		end
		-- as the game script applies them: added up (D-20261116-63)
		if speedModel or prosperityOn then
			row.exp = times(prosperityModel.combine(mult, prosperityOn and prosperityModel.extra(input.prosperity, id) or 0), input, ui)
		end
		rows[#rows + 1] = { low = low, row = row }
	end
	table.sort(rows, function(a, b)
		if (a.low == nil) ~= (b.low == nil) then return a.low ~= nil end
		if a.low ~= b.low then return a.low < b.low end
		if a.row.town ~= b.row.town then return a.row.town < b.row.town end
		return tostring(a.row.id) < tostring(b.row.id)
	end)
	blocks[#blocks + 1] = { kind = "h", text = ui("towns_heading"), key = "towns" }
	local b = { kind = "towns", key = "towns", columns = {}, rows = {}, limit = M.TOWNS_SHOWN, dash = ui("dash") }
	for i, r in ipairs(rows) do b.rows[i] = r.row end
	for _, c in ipairs(M.COLUMNS) do
		local any = false
		for _, r in ipairs(b.rows) do if r[c.field or c.key] ~= nil then any = true; break end end
		if any then b.columns[#b.columns + 1] = { key = c.key, head = ui(c.head) } end
	end
	if #b.columns <= 1 then
		blocks[#blocks + 1] = { kind = "p", text = ui("no_towns") }
		return
	end
	if #b.rows > b.limit then b.more, b.less = fill(ui("more_towns"), #b.rows - b.limit), ui("show_less") end
	blocks[#blocks + 1] = b
end

------------------------------------------------------------------------
-- where the travel time goes
------------------------------------------------------------------------

-- the columns in order: the rows' field, the heading; part: one of the
-- four the bar is made of (its colour's class too)
M.TRIP_COLUMNS = {
	{ key = "town", head = "col_town" }, { key = "ratio", head = "col_trip_ratio" }, { key = "total", head = "col_trip_total" },
	{ key = "walk", head = "col_trip_walk", part = true }, { key = "wait", head = "col_trip_wait", part = true },
	{ key = "ride", head = "col_trip_ride", part = true }, { key = "change", head = "col_trip_change", part = true },
	{ key = "bar", head = "col_trip_bar" },
}
-- the longest bar of the table, and the step its pieces' widths go by (a
-- class each: window.css.lua)
M.TRIP_BAR_W, M.TRIP_BAR_STEP = 184, 2
-- from this share of trips whose departure the log had already dropped, the
-- total is given as "at least": what is missing is each trip's beginning
M.TRIP_LOWER_SHARE = 0.25

-- a piece's width for sec seconds where the longest bar is top seconds; at
-- least a step, so no part with a value is missing from the bar
function M.tripPiece(sec, top)
	local step = M.TRIP_BAR_STEP
	return math.max(step, math.floor(sec / top * M.TRIP_BAR_W / step + 0.5) * step)
end

-- Every town by its passengers' speed, the slowest first: { kind = "trips",
-- key, columns = { { key, head, part } }, rows = { { id, town, ratio, total,
-- walk, wait, ride, change (texts, minutes), bar = { { key, w } }, secs } },
-- limit, more, less, dash }. secs: the same in seconds, for the readout
-- (passenger_speed_xp/model.lua timeMean). A value a town lacks, or that
-- would read 0.0, is nil (drawn as dash) and has no piece; the total counts it. None with the feature off or before any
-- town has travel times.
function M.trips(input, ui, blocks)
	local model = input.isOn("passenger_speed_xp") == true and input.models and input.models.speed or nil
	if not model then return end
	local hist = type(input.psx) == "table" and type(input.psx.hist) == "table" and input.psx.hist or {}
	local rows, top = {}, 0
	for _, t in ipairs(type(input.towns) == "table" and input.towns or {}) do
		local id = tostring(t.id)
		local h = type(hist[id]) == "table" and hist[id] or {}
		local times = model.timeMean(h.ot)
		if times and not (num(times.total) and times.total > 0) then times = nil end
		if times then top = math.max(top, times.total) end
		rows[#rows + 1] = { ratio = num((model.mean(h.o))), times = times, id = t.id, town = tostring(t.name or id) }
	end
	-- (the longest is of every town, those under the fold too: opening it
	-- leaves the bars as they are)
	if top <= 0 then return end
	table.sort(rows, function(a, b)
		if (a.ratio == nil) ~= (b.ratio == nil) then return a.ratio ~= nil end
		if a.ratio ~= b.ratio then return a.ratio < b.ratio end
		if a.town ~= b.town then return a.town < b.town end
		return tostring(a.id) < tostring(b.id)
	end)
	local function minutes(sec) return number.decimal(sec / 60, 1, input.lang) end
	local b = { kind = "trips", key = "trips", columns = {}, rows = {}, limit = M.TOWNS_SHOWN, dash = ui("dash") }
	for i, c in ipairs(M.TRIP_COLUMNS) do b.columns[i] = { key = c.key, head = ui(c.head), part = c.part } end
	for i, r in ipairs(rows) do
		local row = { id = r.id, town = r.town, ratio = r.ratio and number.percent(percent(r.ratio), input.lang) or nil, secs = r.times, bar = {} }
		if r.times then
			row.total = minutes(r.times.total)
			if r.times.lower >= M.TRIP_LOWER_SHARE then row.total = fill(ui("trip_at_least"), row.total) end
			for _, c in ipairs(M.TRIP_COLUMNS) do
				local sec = c.part and r.times[c.key] or 0
				-- as it would be written, not in the player's decimal mark
				if tonumber(number.decimal(sec / 60, 1)) > 0 then
					row[c.key] = minutes(sec)
					row.bar[#row.bar + 1] = { key = c.key, w = M.tripPiece(sec, top) }
				end
			end
		end
		b.rows[i] = row
	end
	if #b.rows > b.limit then b.more, b.less = fill(ui("more_towns"), #b.rows - b.limit), ui("show_less") end
	blocks[#blocks + 1] = { kind = "h", text = ui("trips_heading"), key = "trips" }
	blocks[#blocks + 1] = b
end

------------------------------------------------------------------------
-- for the readout
------------------------------------------------------------------------

-- The four blocks of a view.snapshot as the window lays them out, nil for
-- one that is not on its tab: { index, unlock, towns, trips }
function M.shown(snap)
	local out = {}
	local as = { indexchart = "index", unlock = "unlock", towns = "towns", trips = "trips" }
	for _, t in ipairs(type(snap) == "table" and type(snap.tabs) == "table" and snap.tabs or {}) do
		for _, b in ipairs(type(t.blocks) == "table" and t.blocks or {}) do
			if as[b.kind] then out[as[b.kind]] = b end
		end
	end
	return out
end

return M
