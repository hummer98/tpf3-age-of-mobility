-- The AoM window's values as pictures (docs/aom_window_values_ingame.md):
-- the economy tab's graph of prices and wages, the growth tab's industry
-- unlock and its town table, and the readout of what they drew.
local T = ...

local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local values = require "hummer_age_of_mobility::/features/aom_window/values_view.lua"
local valuesUi = require "hummer_age_of_mobility::/features/aom_window/values_ui.lua"
local readout = require "hummer_age_of_mobility::/features/aom_window/values_readout.lua"
local ui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local rules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
local price = require "hummer_age_of_mobility::/core/price_index.lua"
local psx = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

local function words(lang) return function(k) local s = assert(tabs.UI[k], k); return s[lang] or s.en end end

local function mockBuiltin()
	return setmetatable({ type = { Orientation = { Horizontal = "h", Vertical = "v" } } }, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

local function each(t, fn, seen)
	seen = seen or {}
	if type(t) ~= "table" or seen[t] then return end
	seen[t] = true
	if t.w then fn(t) end
	for _, v in pairs(t) do each(v, fn, seen) end
end

local function hasClass(t, cls)
	for x in tostring(t.meta and t.meta.class or ""):gmatch("[^,%s]+") do if x == cls then return true end end
	return false
end

local function count(tree, cls)
	local n = 0
	each(tree, function(t) if hasClass(t, cls) then n = n + 1 end end)
	return n
end

local function only(blocks, kind)
	local out = {}
	for _, b in ipairs(blocks) do if b.kind == kind then out[#out + 1] = b end end
	return out
end

local function css()
	local out = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then return { makeAdder = function() return function(sel, p) out[sel] = p end end } end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	return out
end

local function allOn() return true end

------------------------------------------------------------------------
-- B: prices and wages
------------------------------------------------------------------------

local function index(year, level, extra)
	local input = { lang = "en", year = year, isOn = allOn, inflation = price.rates(level) }
	for k, v in pairs(extra or {}) do input[k] = v end
	return values.index(input, words(input.lang), "now")
end

T.test("graph: the legend's values are priceAt and wageAt, every level and year (B1)", function()
	for _, year in ipairs({ 1900, 1920, 2015, 2050, 2060 }) do
		for level = 2, 5 do
			local g = index(year, level)
			local rates = price.rates(level)
			T.eq(g.legend[1].key, "wage", "wages first")
			T.eq(g.legend[1].value, string.format("x%.2f", price.wageAt(year, rates)))
			T.eq(g.legend[2].value, string.format("x%.2f", price.priceAt(year, rates)))
			T.eq(g.now, "Now (" .. year .. ")")
			for _, s in ipairs(g.series) do
				T.eq(#s.xs, #s.ys)
				for i, x in ipairs(s.xs) do
					T.truthy(x >= g.xMin and x <= g.xMax and s.ys[i] >= 0 and s.ys[i] <= g.yMax + 1e-9, year .. "/" .. level .. " " .. s.key)
					if s.key == "wage" then T.near(s.ys[i], math.log(price.wageAt(x, rates)) / math.log(10), 1e-9) end
				end
			end
		end
	end
end)

T.test("graph: 1900 to 2050, past 2050 to the next half century; its labels", function()
	local function years(g) return table.concat(g.xTicks, ",") end
	T.eq(index(1920, 3).xMax, 2050)
	T.eq(index(2050, 3).xMax, 2050)
	T.eq(index(2051, 3).xMax, 2100)
	T.eq(index(2060, 3).xMax, 2100)
	T.eq(index(2101, 3).xMax, 2150)
	T.eq(years(index(2015, 3)), "1900,1930,1960,1990,2020,2050")
	T.eq(years(index(2060, 3)), "1900,1950,2000,2050,2100")
end)

T.test("graph: the scale is logarithmic, 1-2-5, up to the last year's wages; past 8 only the powers of ten", function()
	local function ticks(g)
		local out = {}
		for _, y in ipairs(g.yTicks) do out[#out + 1] = g.yLabels[values.tickKey(y)] end
		return table.concat(out, " ")
	end
	T.eq(ticks(index(2015, 2)), "x1 x2 x5 x10")
	T.eq(ticks(index(2015, 3)), "x1 x2 x5 x10 x20 x50")
	T.eq(ticks(index(2015, 4)), "x1 x2 x5 x10 x20 x50 x100")
	T.eq(ticks(index(2015, 5)), "x1 x2 x5 x10 x20 x50 x100 x200", "eight still stand")
	local g = index(2060, 5)
	T.eq(ticks(g), "x1 x10 x100 x1,000")
	T.truthy(10 ^ g.yMax >= price.wageAt(2100, price.rates(5)))
end)

T.test("graph: solid to this year, paler after it, the line of now last (the first drawn on top)", function()
	local function keys(g)
		local out = {}
		for _, s in ipairs(g.series) do out[#out + 1] = s.key end
		return table.concat(out, ",")
	end
	local g = index(2015, 4)
	T.eq(keys(g), "wage,price,wage-later,price-later,now")
	T.eq(g.series[1].xs[#g.series[1].xs], 2015)
	T.eq(g.series[3].xs[1], 2015)
	T.eq(g.series[3].xs[#g.series[3].xs], 2050)
	T.eq(g.series[5].xs[1], 2015); T.eq(g.series[5].xs[2], 2015)
	T.eq(g.series[5].ys[1], 0); T.eq(g.series[5].ys[2], g.yMax)
	-- a line needs two points: nothing behind 1900, nothing after 2050
	T.eq(keys(index(1900, 4)), "wage-later,price-later,now")
	T.eq(keys(index(2050, 4)), "wage,price,now")
end)

T.test("graph: none without inflation, the feature, the year or the rates (B2)", function()
	T.eq(index(2015, 1), nil, "inflation None")
	T.eq(index(nil, 3), nil)
	T.eq(index(0 / 0, 3), nil)
	T.eq(index(1899, 3), nil)
	T.eq(index(2015, 3, { inflation = false }), nil)
	T.eq(index(2015, 3, { isOn = function() return false end }), nil)
end)

local function economy(level, on)
	for _, t in ipairs(tabs.TABS) do
		if t.key == "economy" then
			local input = { lang = "en", year = 2015, isOn = function(id) return id ~= "price_index" or on end, inflation = price.rates(level),
				tr = function(_, _, fb) return type(fb) == "table" and (fb.en or "") or tostring(fb or "") end }
			return view.ruleTab(input, words(), t, {}, "In this game now")
		end
	end
end

local function headings(blocks)
	local out = {}
	for _, b in ipairs(only(blocks, "h")) do out[#out + 1] = b.text end
	return "|" .. table.concat(out, "|") .. "|"
end

T.test("economy tab: the graph in place of this game's values, the setting under it", function()
	local b = economy(4, true)
	local at
	for i, x in ipairs(b) do if x.kind == "indexchart" then at = i end end
	T.truthy(at)
	T.eq(b[at].title, tabs.UI.index_heading.en)
	T.eq(b[at + 1].kind, "values")
	T.eq(#b[at + 1].rows, 1, "only the inflation setting: no index rows, no ageing rows")
	T.eq(b[at + 1].rows[1][1], tabs.UI.value_inflation.en)
	T.truthy(not headings(b):find("|In this game now|", 1, true), "its heading is the graph's own")
	b = economy(1, true)
	T.eq(#only(b, "indexchart"), 0)
	T.eq(#only(b, "values")[1].rows, 1)
	T.truthy(headings(b):find("|In this game now|", 1, true))
	b = economy(4, false)
	T.eq(#only(b, "indexchart"), 0)
	T.eq(#only(b, "values"), 0)
end)

local function vec4(r, g, b, a) return { r, g, b, a } end

T.test("graph widget: opaque lines without a fill, formatters that only look up", function()
	local g = index(2015, 4)
	local w = valuesUi.indexChart(mockBuiltin(), g, vec4)
	local chart
	each(w, function(t) if t.w == "Chart" then chart = t end end)
	T.eq(#chart.series, 5)
	for _, s in ipairs(chart.series) do
		T.eq(s.gradientFill, false); T.eq(s.type, "LINE"); T.eq(s.lineWidth, 2); T.eq(s.color[4], 1)
	end
	T.near(chart.series[3].color[1], 0x9e / 255, 1e-9)
	T.near(chart.series[4].color[3], 0x9d / 255, 1e-9)
	T.eq(chart.meta.mouseTransparent, true, "the wheel goes to the page")
	T.eq(chart.xAxisLabelFormatter(1930), "1930")
	T.eq(chart.xAxisLabelFormatter(1931), "")
	T.eq(chart.yAxisLabelFormatter(0), "x1")
	-- as a 32 bit float gives log10(2) back
	T.eq(chart.yAxisLabelFormatter(0.30103000998497), "x2")
	for _, v in ipairs({ 0.5, -1, 0 / 0, 1 / 0 }) do T.eq(chart.yAxisLabelFormatter(v), "") end
	T.eq(chart.yAxisLabelFormatter(nil), "")
end)

T.test("graph not drawn: this game's heading and the setting still there", function()
	local blocks = { index(2015, 4), { kind = "values", rows = { { "Inflation", "High" } } } }
	for _, cb in ipairs({ {}, { indexChart = function() return nil end } }) do
		local tree = ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "economy", blocks = blocks }, cb, {})
		local seen = {}
		each(tree, function(t) if t.w == "TextView" then seen[t.text] = true end end)
		T.truthy(seen["now"] and seen["Inflation"] and not seen[tabs.UI.index_heading.en])
	end
	local tree = ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "economy", blocks = blocks }, { indexChart = function() return { w = "Drawn" } end }, {})
	local seen = {}
	each(tree, function(t) seen[t.text or t.w] = true end)
	T.truthy(seen.Drawn and seen[tabs.UI.index_heading.en] and not seen["now"])
end)

------------------------------------------------------------------------
-- C: the industry unlock
------------------------------------------------------------------------

local function towns(levels)
	local out = {}
	for i, l in ipairs(levels) do out[i] = { id = i, name = "T" .. i, level = l or nil } end
	return out
end

local function unlock(slice, list, extra)
	local blocks = {}
	local input = { lang = "en", isOn = allOn, unlock = slice, unlockRules = rules, towns = list,
		cargoInfo = function(id) return { name = "N" .. tostring(id), icon = "i" .. tostring(id) } end }
	for k, v in pairs(extra or {}) do input[k] = v end
	values.unlock(input, words(input.lang), blocks)
	return blocks, only(blocks, "unlock")[1]
end

local function names(u)
	local out = {}
	for _, c in ipairs(u.cols) do out[#out + 1] = c.name end
	return table.concat(out, ",")
end

T.test("unlock: the towns of rules.rows, the first in the middle, the second left of it (C1)", function()
	local s = { month = 1, next = { h = 5, ids = { 6, 7 }, soon = false } }
	T.eq(names(select(2, unlock(s, towns({ 3 })))), "T1")
	T.eq(names(select(2, unlock(s, towns({ 3, 2, 1 })))), "T2,T1,T3")
	-- the top eight tenths
	T.eq(names(select(2, unlock(s, towns({ 8, 7, 6, 5, 4, 3, 2, 1 })))), "T6,T4,T2,T1,T3,T5,T7")
	T.eq(names(select(2, unlock(s, towns({ 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1 })))), "T8,T6,T4,T2,T1,T3,T5,T7")
end)

T.test("unlock: short, reached and above", function()
	local b, u = unlock({ month = 1, next = { h = 5, ids = { 6, 7 }, soon = false } }, towns({ 3, 4, 9, 1 }))
	T.eq(b[1].text, tabs.UI.unlock_heading.en)
	T.eq(b[1].key, "pyramid")
	T.eq(u.label, tabs.UI.unlock_next_many.en)
	T.eq(u.chips[1].name, "N6"); T.eq(u.chips[2].icon, "i7")
	-- ranked: T3 Lv9, T2 Lv4, T1 Lv3, T4 Lv1 against 5, 4, 3, 2
	T.eq(names(u), "T4,T2,T3,T1")
	local t4, t2, t3 = u.cols[1], u.cols[2], u.cols[3]
	T.eq(t4.now .. "/" .. t4.miss .. "/" .. t4.above, "1/1/0")
	T.eq(t4.step, "Lv1 → Lv2"); T.eq(t4.note, "1 to go"); T.eq(t4.short, true)
	T.eq(t2.now .. "/" .. t2.miss .. "/" .. t2.above, "4/0/0")
	T.eq(t2.step, "Lv4"); T.eq(t2.note, "Reached"); T.eq(t2.short, nil)
	T.eq(t3.now .. "/" .. t3.miss .. "/" .. t3.above, "5/0/1", "only one step above, the number in words")
	T.eq(t3.step, "Lv9")
end)

T.test("unlock: the picture is of the next unlock's height, which may skip (10 to 12, 6 to 8)", function()
	local list = towns({ 9, 9, 9, 9, 9, 9, 9, 9, 9, 9 })
	local function need(h) local _, u = unlock({ month = 1, height = h == 12 and 10 or 6, next = { h = h, ids = { 1 }, soon = false } }, list)
		local c = u.cols[5]
		return c.now + c.miss, u
	end
	T.eq((need(12)), 12)
	local n, u = need(8)
	T.eq(n, 8)
	T.eq(u.label, tabs.UI.unlock_next_one.en, "one cargo left")
end)

T.test("unlock: next month's, every town reached whatever its level now", function()
	-- (two heights at once: the towns' own levels are far below)
	local _, u = unlock({ month = 1, height = 7, next = { h = 6, ids = { 1, 2 }, soon = true } }, towns({ 4, 1, 9 }))
	T.eq(u.label, tabs.UI.unlock_soon_many.en)
	for _, c in ipairs(u.cols) do T.eq(c.note, "Reached"); T.eq(c.miss, 0) end
	_, u = unlock({ month = 1, next = { h = 6, ids = { 1 }, soon = true } }, towns({ 4 }))
	T.eq(u.label, tabs.UI.unlock_soon_one.en)
end)

T.test("unlock: before the first look the first height without candidates; after it nothing", function()
	for _, s in ipairs({ {}, { height = 0 }, false }) do
		local _, u = unlock(s, towns({ 1 }))
		T.eq(u.label, nil); T.eq(u.chips, nil)
		T.eq(u.cols[1].now + u.cols[1].miss, rules.FIRST)
	end
	T.eq(#unlock({ month = 3 }, towns({ 1 })), 0)
end)

T.test("unlock: no section once all is unlocked, or with the feature off (C2)", function()
	T.eq(#unlock({ month = 3, allDone = true, next = { h = 12, ids = { 1 } } }, towns({ 1 })), 0)
	T.eq(#unlock({ month = 3 }, towns({ 1 }), { isOn = function() return false end }), 0)
	T.eq(#unlock({ month = 3 }, towns({ 1 }), { unlockRules = false }), 0)
end)

T.test("unlock: towns without a level left out; none at all, one line", function()
	local s = { month = 1, next = { h = 5, ids = { 1 }, soon = false } }
	T.eq(names(select(2, unlock(s, towns({ false, 2 })))), "T2")
	for _, list in ipairs({ {}, towns({ false }) }) do
		local b, u = unlock(s, list)
		T.eq(#u.cols, 0)
		T.eq(b[#b].text, tabs.UI.no_towns.en)
	end
	T.truthy(pcall(unlock, s, nil))
end)

local textWidth = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"

T.test("town names: a long one breaks after one hyphen, a short one stays", function()
	for font in pairs(values.NAME_PX) do
		local function name(s) return values.breakName(s, "en", font) end
		T.eq(name("Stoke-on-Trent"), "Stoke-on-Trent", "14 letters")
		T.eq(name("Stratford-upon-Avon"), "Stratford-\nupon-Avon", "one break: two lines")
		T.eq(name("Villefranche-"), "Villefranche-")
		T.eq(name("Saint-Étienne-sur"), "Saint-\nÉtienne-sur")
		T.eq(name("Canvey Island"), "Canvey Island")
		T.eq(name(""), "")
	end
end)

T.test("town names: a word wider than its column breaks inside, by the text size and the language's font", function()
	local b = values.breakName
	-- clipped at the large text (e2e, 2026-12-25)
	T.eq(b("Moretonhampstead", "nl", "large"), "Moretonh-\nampstead")
	T.eq(b("Moretonhampstead", "nl", "medium"), "Moretonh-\nampstead")
	T.eq(b("Moretonhampstead", "nl", "small"), "Moretonhampstead", "one line holds it")
	T.eq(b("Moretonhampstead", "nl", nil), "Moretonh-\nampstead", "size unknown: as the large one")
	T.eq(b("Новоалександровск", "ru", "large"), "Новоалек-\nсандровск")
	T.eq(b("Peacehaven", "nl", "large"), "Peacehaven")
	-- Japanese: no hyphen
	T.eq(b("ニュルブルクリンク市", "ja", "large"), "ニュルブル\nクリンク市")
	T.eq(b("かすみがうら", "ja", "large"), "かすみがうら")
	-- a word beside a short one
	T.eq(b("Bad Frankenhausen", "ja", "large"), "Bad Frank-\nenhausen")
	-- too long for two lines: cut, not a third line
	T.eq(b("Burnham-on-Sea and Highbridge", "en", "large"), "Burnham-on-\nSea and High…")
	T.eq(b("\255\254" .. ("x"):rep(30), "en", "large"), "\255\254" .. ("x"):rep(30), "not UTF-8: left alone")
end)

T.test("town names: broken by the wide count, which the extra editions' own does not change", function()
	-- base's names, as they broke before text_width.lua had M.drawn; its
	-- smaller Korean and Chinese would leave each of them in one line
	local b = values.breakName
	for _, lang in ipairs({ "ko", "zh_CN", "zh_TW" }) do
		T.eq(b("Североуральск", lang, "large"), "Северо-\nуральск", lang)
		T.eq(b("Gräfenhainichen", lang, "large"), "Gräfenh-\nainichen", lang)
		T.eq(b("Casalpusterlengo", lang, "large"), "Casalpu-\nsterlengo", lang)
		T.eq(b("Swanscombe and Greenhithe", lang, "large"), "Swanscombe\nand Greenhi…", lang)
	end
	-- the count itself
	T.near(textWidth.px("한", "ko", 17), 17); T.near(textWidth.px("–…", "en", 17), 17 * 2 * 2071 / 2000)
	T.near(textWidth.px("a", "zh_CN", 17), 17 * 0.561)
end)

T.test("town names: at every size at most two lines, each within the column, whole letters, no letter lost", function()
	local LETTER = "[%z\1-\127\194-\244][\128-\191]*"
	-- base's longest without a hyphen (names.zip, 2026-12-25), its widest
	-- with one, and made ones
	local list = { "Moretonhampstead", "Johanngeorgenstadt", "Neckarbischofsheim", "Tauberbischofsheim", "Blagoweschtschensk", "Fürstenfeldbruck",
		"Llanfairpwllgwyngyll", "Wwwwwwwwwwwwww", "Новоалександровск", "Железнодорожный", "Староконстантинов", "Щщщщщщщщщщ",
		"Petropawlowsk-Kamtschatski", "Sainte-Geneviève-des-Bois", "Saint-Sébastien-sur-Loire", "Петропавловск-Камчатский", "Conflans-Sainte-Honorine",
		"Bad Frankenhausen", "Royal Leamington Spa", "ニュルブルクリンク市街区", "つくばみらい市北条町", "블라디보스토크남부시", "呼和浩特市新城区东街" }
	local broken = 0
	for _, lang in ipairs({ "en", "ru", "ja", "ko", "zh_CN" }) do
		for font, size in pairs(values.NAME_PX) do
			for _, name in ipairs(list) do
				local shown = values.breakName(name, lang, font)
				local what = lang .. " " .. font .. ": " .. shown
				local _, breaks = shown:gsub("\n", "")
				T.truthy(breaks <= 1, what)
				if breaks == 1 then
					broken = broken + 1
					for l in shown:gmatch("[^\n]+") do
						T.truthy(textWidth.px(l, lang, size) <= values.NAME_W, what)
						local whole = {}
						for ch in l:gmatch(LETTER) do whole[#whole + 1] = ch end
						T.eq(table.concat(whole), l, what)
					end
					if not shown:find("…", 1, true) then
						-- the name again, with the break's own hyphen or space
						local joined = false
						for _, by in ipairs({ { "\n", "" }, { "-\n", "" }, { "\n", " " } }) do joined = joined or shown:gsub(by[1], by[2]) == name end
						T.truthy(joined, what)
					end
				elseif not name:find("[ -]") then
					T.truthy(textWidth.px(shown, lang, size) <= values.NAME_W, what)
				end
			end
		end
	end
	T.truthy(broken > 100, broken)
end)

T.test("town names: the pyramid shows the broken name and keeps the whole one for the tooltip", function()
	local list = { { id = 1, name = "Moretonhampstead", level = 3 } }
	local s = { month = 1, next = { h = 5, ids = { 6 }, soon = false } }
	for font, want in pairs({ small = "Moretonhampstead", large = "Moretonh-\nampstead" }) do
		local _, u = unlock(s, list, { font = font })
		T.eq(u.cols[1].name, want); T.eq(u.cols[1].tip, "Moretonhampstead")
	end
end)

T.test("town names: the pyramid measures them in the language's font", function()
	local s = { month = 1, next = { h = 5, ids = { 6 }, soon = false } }
	-- too wide for its column in Noto Sans, not in Lato
	for lang, want in pairs({ ja = "Eberma-\nnnstadt", nl = "Ebermannstadt" }) do
		local _, u = unlock(s, { { id = 1, name = "Ebermannstadt", level = 3 } }, { lang = lang, font = "large" })
		T.eq(u.cols[1].name, want, lang)
	end
end)

T.test("unlock widget: a step per level, from the same ground", function()
	local _, u = unlock({ month = 1, next = { h = 5, ids = { 6, 7 }, soon = false } }, towns({ 3, 4, 9, 1 }))
	local out = {}
	valuesUi.unlock(mockBuiltin(), u, out, ui)
	T.eq(count(out, "aom-pyr-now"), 1 + 4 + 5 + 3)
	T.eq(count(out, "aom-pyr-short"), 1)
	T.eq(count(out, "aom-pyr-above"), 1)
	T.eq(count(out, "aom-pyr-pad-4"), 1, "2 of the 6 high")
	T.eq(count(out, "aom-pyr-pad-2"), 1); T.eq(count(out, "aom-pyr-pad-3"), 1)
	T.eq(count(out, "aom-pyr-key-now") + count(out, "aom-pyr-key-short") + count(out, "aom-pyr-key-above"), 3)
	local tip
	each(out, function(t) if hasClass(t, "aom-pyr-name") and t.text == "T3" then tip = t.meta.tooltip end end)
	T.eq(tip, "T3")
end)

------------------------------------------------------------------------
-- D: the town table
------------------------------------------------------------------------

local function table_(list, extra)
	local blocks = {}
	local input = { lang = "en", isOn = allOn, towns = list, models = { speed = psx }, ratingName = function(r) return r.en end,
		tr = function(_, _, fb) return fb.en end }
	for k, v in pairs(extra or {}) do input[k] = v end
	values.towns(input, words(input.lang), blocks)
	return only(blocks, "towns")[1], blocks
end

local function rated(id, name, v) return { id = id, name = name, level = 3, ratings = { pollution = v, noise = 0.99 } } end

local function cols(t)
	local out = {}
	for _, c in ipairs(t.columns) do out[#out + 1] = c.key end
	return table.concat(out, ",")
end

local function order(t)
	local out = {}
	for _, r in ipairs(t.rows) do out[#out + 1] = r.town end
	return table.concat(out, ",")
end

T.test("towns: the lowest rating first, then the name; those without one last (D1)", function()
	local t, b = table_({ rated(1, "D", 0.5), rated(2, "C", 0.2), { id = 3, name = "A", level = 1 }, rated(4, "B", 0.2), { id = 5, name = "E", level = 1, ratings = { noise = 0 / 0 } } })
	T.eq(b[1].text, tabs.UI.towns_heading.en)
	T.eq(b[1].key, "towns")
	T.eq(order(t), "B,C,D,A,E")
	T.eq(t.rows[1].low.key, "pollution"); T.eq(t.rows[1].low.tip, "Pollution: 20%")
	T.eq(t.rows[4].low, nil); T.eq(t.rows[5].low, nil)
end)

T.test("towns: ten, the rest behind the button", function()
	for _, n in ipairs({ 0, 1, 10, 11, 30 }) do
		local list = {}
		for i = 1, n do list[i] = rated(i, string.format("T%02d", i), i / 100) end
		local t, blocks = table_(list)
		if n == 0 then
			T.eq(t, nil); T.eq(blocks[2].text, tabs.UI.no_towns.en)
		else
			T.eq(#t.rows, n)
			T.eq(t.more, n > 10 and ("More towns: " .. (n - 10)) or nil)
			for _, open in ipairs({ false, true }) do
				local out = {}
				valuesUi.towns(mockBuiltin(), t, out, {}, open, ui)
				T.eq(count(out, "aom-tv-town") - 1, open and n or math.min(n, 10), n .. " " .. tostring(open))
				T.eq(count(out, "aom-more"), n > 10 and 1 or 0)
			end
		end
	end
	T.truthy(pcall(table_, nil))
end)

local HIST = { hist = { ["1"] = { o = { { 100, 90 }, { 100, 110 } } }, ["2"] = { o = { { 200, 300 } } } } }
local PROSPERITY = { towns = { ["2"] = { have = 3, need = 9, mult = 1 + 0.5 / 3 } } }

T.test("towns: the values, and the two bonuses added up, not multiplied", function()
	local t = table_({ rated(1, "A", 0.1), rated(2, "B", 0.2), rated(3, "C", 0.3) }, { psx = HIST, prosperity = PROSPERITY })
	T.eq(cols(t), "town,level,lowest,speed,cargo,exp")
	local a, b, c = t.rows[1], t.rows[2], t.rows[3]
	T.eq(a.speed, "100%"); T.eq(b.speed, "150%"); T.eq(c.speed, nil)
	T.eq(b.cargo, "3/9 types"); T.eq(a.cargo, nil)
	local speed = psx.multiplier(1.5, 200)
	T.eq(b.exp, string.format("x%.2f", speed + 0.5 / 3))
	T.eq(c.exp, "x1.00")
	-- only one of the two on: its own share
	t = table_({ rated(2, "B", 0.2) }, { psx = HIST, prosperity = PROSPERITY, isOn = function(id) return id == "prosperity_xp" end })
	T.eq(t.rows[1].exp, string.format("x%.2f", 1 + 0.5 / 3))
	T.eq(cols(t), "town,level,lowest,cargo,exp")
	t = table_({ rated(2, "B", 0.2) }, { psx = HIST, prosperity = PROSPERITY, isOn = function(id) return id == "passenger_speed_xp" end })
	T.eq(t.rows[1].exp, string.format("x%.2f", speed))
	T.eq(cols(t), "town,level,lowest,speed,exp")
	-- both off: no such columns, whatever the save still holds
	t = table_({ rated(2, "B", 0.2) }, { psx = HIST, prosperity = PROSPERITY, isOn = function() return false end })
	T.eq(cols(t), "town,level,lowest")
end)

-- D-20261126-04: trips within a town earn nothing, so a history of only
-- those (an older save's) is as none; neither does an odd one raise
T.test("towns: a history of trips within the town only, or no table: no speed, experience x1.00", function()
	local t = table_({ rated(1, "A", 0.1), rated(2, "B", 0.2), rated(3, "C", 0.3), rated(4, "D", 0.4) }, { psx = { hist = {
		["1"] = { i = { { 100, 300 } }, o = {} }, ["2"] = { i = { { 100, 300 } } }, ["3"] = 7, ["4"] = { o = { { 200, 300 } } } } } })
	for i = 1, 3 do T.eq(t.rows[i].speed, nil, t.rows[i].town); T.eq(t.rows[i].exp, "x1.00", t.rows[i].town) end
	T.eq(t.rows[4].speed, "150%")
end)

T.test("towns: the bar's steps are vanilla's sixths (D2)", function()
	for _, c in ipairs({ { 0, 0 }, { 0.166, 0 }, { 1 / 6, 1 }, { 0.33, 1 }, { 1 / 3, 2 }, { 0.5, 3 }, { 0.66, 3 }, { 2 / 3, 4 }, { 0.83, 4 }, { 5 / 6, 5 }, { 1, 5 }, { 1.2, 5 }, { -0.1, 0 } }) do
		T.eq(values.ratingStep(c[1]), c[2], tostring(c[1]))
		-- what the bar is given falls in the same step of vanilla's own sum
		T.eq(math.floor(valuesUi.stepValue(c[2]) / (1 / 6)), c[2])
	end
end)

T.test("towns widget: vanilla's bar with the icon beside it, our own without it", function()
	local t = table_({ rated(1, "A", 0.1), { id = 2, name = "B", level = 2 } })
	local got = {}
	local out = {}
	valuesUi.towns(mockBuiltin(), t, out, { ratingBar = function(value, tip) got[#got + 1] = { value, tip }; return { w = "RatingBar" } end }, false, ui)
	local tip = "Pollution: 10%"
	T.eq(#got, 1); T.eq(got[1][2], tip)
	local icon
	each(out, function(x) if hasClass(x, "aom-tv-icon") then icon = x end end)
	T.eq(icon.path, "::/game_mechanics/towns/icons/symbol_pollution.tga")
	T.eq(icon.meta.tooltip, tip)
	for _, cb in ipairs({ {}, { ratingBar = function() return nil end } }) do
		out = {}
		valuesUi.towns(mockBuiltin(), t, out, cb, false, ui)
		local bar
		each(out, function(x) if x.w == "ProgressBar" then bar = x end end)
		T.eq(bar.value, 0); T.truthy(hasClass(bar, "aom-tv-bar-0")); T.eq(#bar.thresholds, 4); T.eq(bar.meta.tooltip, tip)
	end
end)

-- D-20261225-06: the ratings' table went; what it said stands here. What
-- lowers noise and pollution is the noise and the pollution: no cause told
T.test("towns: the tooltip of every rating in the 13 languages: the rating, the heading, what lowers it; noise and pollution the rating alone", function()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	T.eq(#l10n.LANGS, 13)
	local n = 0
	for _, lang in ipairs(l10n.LANGS) do
		local function get(key, fb)
			if lang == "ja" or lang == "en" then return fb[lang] end
			return assert(l10n.lookup(lang, T.registry.stringKey("aom_window", key), fb.en), lang .. ": " .. key .. " not translated")
		end
		for _, r in ipairs(view.RATINGS) do
			local list = {}
			values.towns({ lang = lang, isOn = allOn, towns = { { id = 1, name = "A", ratings = { [r.key] = 0.34 } } }, models = {},
				ratingName = function() return "NAME" end, tr = function(id, key, fb) T.eq(id, "aom_window"); return get(key, fb) end },
				function(k) return get(k, assert(tabs.UI[k], k)) end, list)
			local tip = only(list, "towns")[1].rows[1].low.tip
			local lines = {}
			for l in (tip .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
			local what = lang .. " " .. r.key .. ": " .. tip
			local alone = r.key == "noise" or r.key == "pollution"
			T.eq(#lines, alone and 1 or 3, what)
			T.truthy(lines[1]:find("NAME", 1, true) and lines[1]:find("34", 1, true), what)
			if alone then
				T.eq(tabs.RATING_LOWERS[r.key], nil)
				local key = T.registry.stringKey("aom_window", "rating_lowers_" .. r.key)
				T.eq(lang ~= "ja" and lang ~= "en" and l10n.load(lang)[key] or nil, nil, what .. ": its text is gone")
			else
				T.eq(lines[2], get("col_rating_lowers", tabs.UI.col_rating_lowers), what)
				T.eq(lines[3], get("rating_lowers_" .. r.key, tabs.RATING_LOWERS[r.key]), what)
			end
			T.eq(tip:find("{", 1, true), nil, what)
			n = n + 1
		end
	end
	T.eq(n, 78)
end)

T.test("every rating has its icon: vanilla's (town_util.tl getRatingByKey)", function()
	local want = { urban_care = "relation_shield_check_circle", traffic_congestion = "vehicle_cars", people_happiness = "relation_person_emote_happy",
		cargo_delivery = "relation_cargo_time", noise = "symbol_noise", pollution = "symbol_pollution" }
	for _, r in ipairs(view.RATINGS) do T.eq(valuesUi.RATING_ICONS[r.key], "::/game_mechanics/towns/icons/" .. want[r.key] .. ".tga", r.key) end
end)

local function tab(key, extra)
	local input = { lang = "en", year = 1950, isOn = allOn, towns = { rated(1, "A", 0.1) }, models = { speed = psx }, psx = HIST, unlock = {}, unlockRules = rules,
		tr = function(_, _, fb) return type(fb) == "table" and (fb.en or "") or tostring(fb or "") end }
	for k, v in pairs(extra or {}) do input[k] = v end
	for _, t in ipairs(tabs.TABS) do if t.key == key then return view.ruleTab(input, words(), t, {}, "In this game now") end end
end

T.test("tabs: the growth tab begins with the two sections; no town table on the other two (D3)", function()
	local b = tab("growth")
	T.eq(b[1].text, tabs.UI.unlock_heading.en)
	T.eq(b[3].text, tabs.UI.towns_heading.en)
	T.eq(b[5].text, tabs.UI.bg_heading.en)
	T.truthy(not headings(b):find("|In this game now|", 1, true), "no heading over nothing")
	b = tab("speed")
	T.eq(#only(b, "towns"), 0)
	local p = {}
	for _, x in ipairs(only(b, "p")) do p[#p + 1] = x.text end
	T.truthy(table.concat(p, "|"):find("Expected speed this year", 1, true))
	b = tab("pollution")
	T.eq(#only(b, "towns"), 0)
	for _, x in ipairs(only(b, "table")) do T.truthy(x.header[1] ~= tabs.UI.col_town.en) end
end)

T.test("a test view starts at a keyed heading (from = \"towns\")", function()
	local tree = ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "growth", blocks = tab("growth") }, {}, { from = "towns" })
	T.eq(count(tree, "aom-pyr-name"), 0)
	T.truthy(count(tree, "aom-tv-town") > 0)
end)

------------------------------------------------------------------------
-- where the travel time goes (the speed tab)
------------------------------------------------------------------------

-- a town's history: n trips of a ratio, minutes of walk, wait, ride and
-- change each, lower of them without their departure (kept in whole seconds)
local function times(ratio, walk, wait, ride, change, n, lower)
	n = n or 8
	local sum = { n, walk * 60 * n, wait * 60 * n, ride * 60 * n, change * 60 * n, lower or 0, (walk + wait + ride + change) * 60 * n }
	return { o = { { n, ratio * n } }, ot = psx.pushTimes(nil, 0, sum) }
end

local function trips(list, hist, extra)
	local blocks = {}
	local input = { lang = "en", isOn = allOn, towns = list, models = { speed = psx }, psx = { hist = hist } }
	for k, v in pairs(extra or {}) do input[k] = v end
	values.trips(input, words(input.lang), blocks)
	return only(blocks, "trips")[1], blocks
end

T.test("travel times: the slowest town first, then the name; those without a value last, in dashes (A5)", function()
	local t, b = trips({ { id = 1, name = "D" }, { id = 2, name = "C" }, { id = 3, name = "A" }, { id = 4, name = "B" }, { id = 5, name = "E" } },
		{ ["1"] = times(1.34, 6, 3, 9, 0), ["2"] = times(0.62, 5.12, 3.2, 9.4, 14.9), ["4"] = times(0.62, 6, 0, 9, 0),
			-- saved before the travel times: its ratio alone
			["5"] = { o = { { 5, 4 } } } })
	T.eq(b[1].kind, "h"); T.eq(b[1].text, tabs.UI.trips_heading.en); T.eq(b[1].key, "trips")
	T.eq(#b, 2, "no hint, no explanation")
	T.eq(order(t), "B,C,E,D,A")
	T.eq(cols(t), "town,ratio,total,walk,wait,ride,change,bar")
	local c = t.rows[2]
	T.eq(table.concat({ c.ratio, c.total, c.walk, c.wait, c.ride, c.change }, " "), "62% 32.6 5.1 3.2 9.4 14.9")
	T.eq(#c.bar, 4)
	-- a part of nothing: no value, no piece
	local r = t.rows[1]
	T.eq(r.wait, nil); T.eq(r.change, nil); T.eq(#r.bar, 2); T.eq(r.bar[2].key, "ride")
	T.eq(t.rows[3].ratio, "80%"); T.eq(t.rows[3].total, nil); T.eq(#t.rows[3].bar, 0)
	local a = t.rows[5]
	for _, col in ipairs(t.columns) do if col.key ~= "town" and col.key ~= "bar" then T.eq(a[col.key], nil, col.key) end end
	T.eq(#a.bar, 0)
	-- in seconds, for the readout: the total is what the ratios divided by
	T.near(c.secs.total, 32.62 * 60, 0.5 / 8); T.near(c.secs.charged, c.secs.total, 1e-6); T.eq(c.secs.n, 8)
	-- the player's language's decimal mark, percent sign
	local de = trips({ { id = 2, name = "C" } }, { ["2"] = times(0.62, 5.12, 3.2, 9.4, 14.9) }, { lang = "de" })
	T.eq(de.rows[1].total, "32,6"); T.eq(de.rows[1].ratio, "62\194\160%")
end)

T.test("travel times: \"at least\" from a quarter of the trips without their departure (A5)", function()
	local list = { { id = 1, name = "A" } }
	local function total(n, lower, lang) return trips(list, { ["1"] = times(0.5, 10, 0, 20, 2.6, n, lower) }, { lang = lang }).rows[1].total end
	T.eq(total(100, 24), "32.6"); T.eq(total(100, 25), "32.6+"); T.eq(total(4, 1, "ja"), "32.6以上"); T.eq(total(5, 1, "ja"), "32.6"); T.eq(total(3, 3), "32.6+")
	T.eq(total(8, 0), "32.6")
end)

T.test("travel times: ten towns, the rest behind the button; the bars by the longest of all (A5)", function()
	for _, n in ipairs({ 1, 10, 11, 25 }) do
		local list, hist = {}, {}
		for i = 1, n do list[i], hist[tostring(i)] = { id = i, name = string.format("T%02d", i) }, times(i / 100, 2, 2, 2, i == n and 54 or 0) end
		local t = trips(list, hist)
		T.eq(#t.rows, n)
		T.eq(t.more, n > 10 and ("More towns: " .. (n - 10)) or nil)
		-- the longest stands under the fold; the others are measured by it
		if n > 1 then T.eq(t.rows[1].bar[1].w, 6, "2 of 60 minutes") end
		T.eq(t.rows[n].bar[4].w, 166)
		for _, open in ipairs({ false, true }) do
			local tree = ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "speed", blocks = { t } }, {}, { open = { trips = open } })
			T.eq(count(tree, "aom-tt-town") - 1, open and n or math.min(n, 10), n .. " " .. tostring(open))
			T.eq(count(tree, "aom-more"), n > 10 and 1 or 0)
		end
	end
end)

T.test("travel times: a bar's pieces in steps of 2, none lost, the longest within its place (A5)", function()
	T.eq(values.tripPiece(60, 60), 184); T.eq(values.tripPiece(0.1, 6000), 2); T.eq(values.tripPiece(30, 184), 30); T.eq(values.tripPiece(30.9, 184), 30)
	T.eq(values.tripPiece(31.1, 184), 32)
	for _, m in ipairs({ { 1, 1, 1, 1 }, { 0.06, 0.06, 0.06, 60 }, { 20.1, 20.1, 0.06, 20.1 }, { 3, 5, 7, 11 } }) do
		local bar = trips({ { id = 1, name = "A" } }, { ["1"] = times(1, m[1], m[2], m[3], m[4]) }).rows[1].bar
		local w = 0
		for _, p in ipairs(bar) do w = w + p.w; T.eq(p.w % 2, 0); T.truthy(p.w >= 2 and p.w <= 184) end
		T.eq(#bar, 4); T.truthy(w + 4 * 2 <= css()["Window!aom-window !aom-tt-bars"].maxSize[1], w)
	end
end)

T.test("travel times: a part that would read 0.0 is a dash without a piece, and still in the total", function()
	-- seconds of waiting in a trip of 10 minutes on foot
	local function row(sec, lang)
		return trips({ { id = 1, name = "A" } }, { ["1"] = times(1, 10, sec / 60, 0, 0) }, { lang = lang }).rows[1]
	end
	for _, lang in ipairs({ "en", "de" }) do
		local r = row(2.9, lang)
		T.eq(r.wait, nil); T.eq(#r.bar, 1); T.near(r.secs.total, 602.9, 0.5 / 8)
		r = row(3.1, lang)
		T.eq(r.wait, lang == "de" and "0,1" or "0.1"); T.eq(#r.bar, 2); T.eq(r.bar[2].w, 2)
	end
	-- the total as before: 10.04 + 0.04 minutes
	local r = trips({ { id = 1, name = "A" } }, { ["1"] = times(1, 10.04, 0.04, 0, 0) }).rows[1]
	T.eq(r.walk, "10.0"); T.eq(r.wait, nil); T.eq(r.total, "10.1")
end)

T.test("travel times: nothing with the feature off, without a value or a model (A5)", function()
	local list, hist = { { id = 1, name = "A" } }, { ["1"] = times(1, 1, 1, 1, 1) }
	T.eq(#select(2, trips(list, hist, { isOn = function(id) return id ~= "passenger_speed_xp" end })), 0)
	T.eq(#select(2, trips(list, hist, { models = {} })), 0)
	for _, h in ipairs({ {}, { ["1"] = {} }, { ["1"] = 7 }, { ["1"] = { o = { { 0, 0 } } } }, { ["1"] = { o = { { 5, 4 } } } }, { ["1"] = { o = { { 5, 4, { 5, 300, 0, 300, 0, 0, 600 } } } } },
		{ ["1"] = { o = { { 5, 4 } }, ot = "5,300" } }, { ["9"] = times(1, 1, 1, 1, 1) } }) do
		T.eq(#select(2, trips(list, h)), 0)
	end
	T.eq(#select(2, trips({}, hist)), 0)
	T.eq(#select(2, trips(nil, hist)), 0)
	T.eq(#select(2, trips(list, nil, { psx = false })), 0)
end)

T.test("travel times widget: squares over the parts, pieces and stripes in classes that have a rule", function()
	local t = trips({ { id = 1, name = "A" }, { id = 2, name = "B" }, { id = 3, name = "C" } }, { ["1"] = times(0.5, 10, 5, 20, 0), ["2"] = times(0.6, 1, 1, 1, 9) })
	local out = {}
	valuesUi.trips(mockBuiltin(), t, out, {}, false, ui)
	T.eq(count(out, "aom-tt-key"), 4); T.eq(count(out, "aom-tt-piece"), 3 + 4); T.eq(count(out, "aom-tt-even"), 1)
	T.eq(count(out, "aom-tt-c-walk"), 1 + 2); T.eq(count(out, "aom-tt-c-change"), 1 + 1)
	local dashes = 0
	each(out, function(x) if x.text == tabs.UI.dash.en then dashes = dashes + 1 end end)
	T.eq(dashes, 1 + 6)
	local c = css()
	each(out, function(x)
		for cls in tostring(x.meta and x.meta.class or ""):gmatch("aom%-tt%-[%w%-]+") do
			T.truthy(c["Window!aom-window !" .. cls] or c["Window!aom-window TextView!" .. cls], cls)
		end
	end)
	for w = values.TRIP_BAR_STEP, values.TRIP_BAR_W, values.TRIP_BAR_STEP do T.eq(c["Window!aom-window !aom-tt-w-" .. w].maxSize[1], w) end
end)

T.test("tabs: the speed tab begins with the travel times; the expected speed stays with this game's values (D-20261227-01)", function()
	local b = tab("speed", { psx = { hist = { ["1"] = times(1, 1, 1, 1, 1) } } })
	T.eq(b[1].text, tabs.UI.trips_heading.en); T.eq(b[2].kind, "trips"); T.eq(b[3].text, tabs.UI.bg_heading.en)
	T.truthy(headings(b):find("|In this game now|", 1, true))
	T.eq(tab("speed")[1].text, tabs.UI.bg_heading.en, "no value yet: as it was")
	T.eq(#only(tab("growth", { psx = { hist = { ["1"] = times(1, 1, 1, 1, 1) } } }), "trips"), 0)
	local shown = values.shown({ tabs = { { key = "speed", blocks = b } } })
	T.eq(shown.trips.rows[1].secs.total, 240)
	-- the test event's from
	T.truthy(count(ui.tabContent(mockBuiltin(), { tabs = {} }, { key = "speed", blocks = b }, {}, { from = "trips" }), "aom-tt-town") > 0)
end)

T.test("css: the travel times' columns fit the frame, the frame the text's width; the parts in base's chart colours", function()
	local c = css()
	local function r(s) return c["Window!aom-window " .. s] end
	local sum = 0
	for _, col in ipairs(values.TRIP_COLUMNS) do
		local x = r("TextView!aom-tt-" .. col.key)
		T.eq(x.minSize[1], x.maxSize[1])
		sum = sum + x.maxSize[1] + x.margin[2] + x.margin[4]
		local head = r("!aom-tt-head-" .. col.key)
		if col.part then T.eq(head.maxSize[1], x.maxSize[1]); T.eq(head.margin[2], x.margin[2]) end
	end
	local card = r("!aom-tt-card")
	T.truthy(sum <= card.maxSize[1] and sum >= card.maxSize[1] - 4, sum)
	T.eq(card.maxSize[1] + card.padding[2] + card.padding[4], r("!aom-stripe-odd").maxSize[1])
	T.eq(r("!aom-tt-bars").maxSize[1], r("TextView!aom-tt-bar").maxSize[1])
	for k, n in pairs({ walk = 0x8ab9f1, wait = 0xffff31, ride = 0xf08080, change = 0x66dd66 }) do
		local x = r("!aom-tt-c-" .. k).backgroundColor
		T.near(x[1], math.floor(n / 65536) / 255, 1e-3, k); T.near(x[2], math.floor(n / 256) % 256 / 255, 1e-3, k); T.near(x[3], n % 256 / 255, 1e-3, k)
	end
end)

------------------------------------------------------------------------
-- the readout, the widths
------------------------------------------------------------------------

T.test("readout: what the last snapshot drew, from any environment of the Lua state", function()
	readout.setShown(nil, nil)
	T.eq(readout.readout({ source = false }).shown, nil)
	local snap = { tabs = { { key = "growth", blocks = tab("growth") }, { key = "economy", blocks = economy(4, true) } } }
	readout.setShown(values.shown(snap), 12)
	package.loaded["hummer_age_of_mobility::/features/aom_window/values_readout.lua"] = nil
	local r = require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout({ source = false })
	T.eq(r.shownAt, 12)
	T.eq(r.shown.towns.rows[1].town, "A")
	T.eq(r.shown.towns.rows[1].low.step, 0)
	T.eq(r.shown.unlock.cols[1].name, "A")
	T.eq(r.shown.index.legend[1].key, "wage")
	T.eq(r.shown.index.year, 2015)
	-- nothing drawn: no table, no error
	T.eq(values.shown({ tabs = {} }).towns, nil)
	T.truthy(pcall(r and readout.readout), "the source unreadable outside the game: said, not raised")
	readout.setShown(nil, nil)
end)

T.test("town names: the column's width and the fonts' sizes are those of the css", function()
	local c = css()
	T.eq(c["Window!aom-window TextView!aom-pyr-name"].maxSize[1], values.NAME_W)
	T.eq(c["Window!aom-window !aom-pyr-col"].maxSize[1], values.NAME_W)
	-- two lines of each size have their height
	for font, size in pairs(values.NAME_PX) do
		T.truthy(c["!font-" .. font .. " Window!aom-window TextView!aom-pyr-name"].maxSize[2] >= 2 * size * 1.3, font)
	end
	-- as the game drew it: 19 px Lato, its cut at 145
	T.truthy(math.abs(textWidth.px("Expected betwee", "en", 19) - 145) < 1)
	T.near(textWidth.px("Moretonhampstead", "nl", 17), 147.65, 0.01); T.near(textWidth.px("Moretonhampstead", "ja", 17), 159.49, 0.01)
	T.near(textWidth.px("Ю한", "ru", 20), 20.88 + 20.71, 0.01)
end)

T.test("css: the graph's legend in its lines' colours, the pyramid's frames and fills, the empty bar's red", function()
	local c = css()
	local function same(a, b, what) for i = 1, 3 do T.near(a[i], b[i], 1e-3, what) end end
	local function hex(n) return { math.floor(n / 65536) / 255, math.floor(n / 256) % 256 / 255, n % 256 / 255 } end
	for key, n in pairs({ wage = 0xffff31, price = 0x8ab9f1, now = 0xffffff }) do
		local line = valuesUi.INDEX_COLOR[key]
		same({ line[1] / 255, line[2] / 255, line[3] / 255 }, hex(n), key)
		same(c["Window!aom-window !aom-ix-key-" .. key].backgroundColor, hex(n), key .. ": the legend")
	end
	for _, at in ipairs({ "", "key-" }) do
		local now, short, above = c["Window!aom-window !aom-pyr-" .. at .. "now"], c["Window!aom-window !aom-pyr-" .. at .. "short"], c["Window!aom-window !aom-pyr-" .. at .. "above"]
		T.truthy(now.backgroundColor); T.eq(now.borderColor, nil)
		T.eq(short.backgroundColor, nil, "missing: a frame alone"); same(short.borderColor, hex(0xdaa520), "Warning")
		same(above.backgroundColor, hex(0x345373), "AccentDark"); same(above.borderColor, now.backgroundColor, "framed in the levels' blue")
		for _, r in ipairs({ short, above }) do T.eq(table.concat(r.borderWidth, ","), "1,1,1,1") end
	end
	local bar, own = c["Window!aom-window !aom-tv-gauge R::RatingBar!rating-bar-value-0 ProgressBar"], c["Window!aom-window ProgressBar!aom-tv-bar!aom-tv-bar-0"]
	for _, r in ipairs({ bar, own }) do
		same(r.borderColor, hex(0xee204e), "Sad"); same(r.backgroundColor1, hex(0xee204e)); T.near(r.backgroundColor1[4], 0.1, 1e-9)
	end
	-- our own bar: red, yellow, green by twos, as vanilla's
	for step, n in pairs({ [0] = 0xee204e, 0xee204e, 0xffd700, 0xffd700, 0x009e60, 0x009e60 }) do same(c["Window!aom-window ProgressBar!aom-tv-bar-" .. step].color, hex(n), "step " .. step) end
end)

T.test("css: a framed level of the pyramid as large as a plain one, its frame counted, and the legend's too", function()
	local c = css()
	-- the game adds a borderWidth outside size, as it does a padding
	local function outer(r, key)
		local f = r.borderWidth or { 0, 0, 0, 0 }
		return (r[key][1] + f[2] + f[4]) .. "x" .. (r[key][2] + f[1] + f[3])
	end
	for at, want in pairs({ [""] = "123x14", ["key-"] = "18x10" }) do
		for _, k in ipairs({ "now", "short", "above" }) do
			local r = c["Window!aom-window !aom-pyr-" .. at .. k]
			for _, key in ipairs({ "size", "minSize", "maxSize" }) do T.eq(outer(r, key), want, at .. k .. " " .. key) end
		end
	end
end)

T.test("css: the table's six columns fill the text width; the pyramid's eight its card", function()
	local c = css()
	for _, at in ipairs({ "", "!font-large " }) do
		local sum = 0
		for _, col in ipairs(values.COLUMNS) do
			local r = c[at .. "Window!aom-window TextView!aom-tv-" .. col.key]
			T.truthy(r, at .. col.key)
			T.eq(r.minSize[1], r.maxSize[1], at .. col.key)
			sum = sum + r.maxSize[1] + r.margin[2]
		end
		T.eq(sum, c["Window!aom-window !aom-stripe-odd"].maxSize[1], at)
		-- the rating's cell (an icon and a bar) as wide as its heading
		local cell, head = c[at .. "Window!aom-window !aom-tv-lowest"], c[at .. "Window!aom-window TextView!aom-tv-lowest"]
		T.eq(cell.minSize[1], head.minSize[1], at); T.eq(cell.maxSize[1], head.maxSize[1], at); T.eq(cell.margin[2], head.margin[2], at)
	end
	local card, col = c["Window!aom-window !aom-val-card"], c["Window!aom-window !aom-pyr-col"]
	-- the game adds the padding outside minSize / maxSize: with it the card
	-- is as wide as the text, and what it holds sits as far from both sides
	local inner = card.maxSize[1]
	T.eq(card.minSize[1], inner)
	T.eq(inner + card.padding[2] + card.padding[4], c["Window!aom-window !aom-stripe-odd"].maxSize[1], "the card the text's width")
	local pyramid, chart = 8 * col.maxSize[1] + 7 * c["Window!aom-window !aom-pyr-gap"].margin[4], c["Window!aom-window Chart!aom-ix-chart"].maxSize[1]
	for what, used in pairs({ pyramid = pyramid, chart = chart }) do T.truthy(used <= inner and used >= inner - 2, what .. " " .. used .. " in " .. inner) end
	for n = 1, 13 do T.eq(c["Window!aom-window !aom-pyr-pad-" .. n].size[2], n * 16) end
	-- the bar: all three sizes, or vanilla's minSize of 1200 wins; the empty
	-- bar's red after the plain ground
	local bar = c["Window!aom-window !aom-tv-gauge R::RatingBar ProgressBar"]
	for _, k in ipairs({ "size", "minSize", "maxSize" }) do T.eq(bar[k][1] .. "x" .. bar[k][2], "40x12", k) end
	T.truthy(c["Window!aom-window !aom-tv-gauge R::RatingBar!rating-bar-value-0 ProgressBar"].borderColor)
end)
