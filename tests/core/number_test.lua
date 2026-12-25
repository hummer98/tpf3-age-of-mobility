-- core/number.lua: the figures the mod writes, in the 13 languages; the
-- marks held against the translators' table (docs/terms_i18n.md section 3).
local T = ...
local number = require "hummer_age_of_mobility::/core/number.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local NBSP = "\194\160"
-- written as the game had them before core/number.lua: not one character
-- may change
local ENGLISH = { "en", "ja", "ko", "zh_CN", "zh_TW" }

T.test("the English way in en, ja, ko, zh_CN, zh_TW, without a language and for an unknown one", function()
	local langs = { "xx", "" }
	for _, l in ipairs(ENGLISH) do langs[#langs + 1] = l end
	local function check(l)
		local w = tostring(l)
		T.eq(number.whole(1234567, l), "1,234,567", w); T.eq(number.whole(1234, l), "1,234", w); T.eq(number.whole(999, l), "999", w)
		T.eq(number.whole(-110520, l), "-110,520", w); T.eq(number.whole(0, l), "0", w); T.eq(number.whole(99.5, l), "100", w)
		T.eq(number.decimal(15, 1, l), "15.0", w); T.eq(number.decimal(2.884, 2, l), "2.88", w); T.eq(number.decimal(412.4, 0, l), "412", w)
		T.eq(number.short(0.75, 2, l), "0.75", w); T.eq(number.short(1.5, 2, l), "1.5", w)
		T.eq(number.percent(5, l), "5%", w); T.eq(number.times("0.75", l), "x0.75", w)
	end
	check(nil)
	for _, l in ipairs(langs) do check(l) end
end)

T.test("the languages with a decimal comma, each written out", function()
	-- 0.75, 1234, 12345, 1234567, 5 %
	local WANT = {
		de = { "0,75", "1.234", "12.345", "1.234.567", "5" .. NBSP .. "%" },
		es = { "0,75", "1.234", "12.345", "1.234.567", "5" .. NBSP .. "%" },
		fr = { "0,75", "1" .. NBSP .. "234", "12" .. NBSP .. "345", "1" .. NBSP .. "234" .. NBSP .. "567", "5" .. NBSP .. "%" },
		it = { "0,75", "1.234", "12.345", "1.234.567", "5%" },
		nl = { "0,75", "1.234", "12.345", "1.234.567", "5%" },
		pl = { "0,75", "1" .. NBSP .. "234", "12" .. NBSP .. "345", "1" .. NBSP .. "234" .. NBSP .. "567", "5%" },
		pt_BR = { "0,75", "1.234", "12.345", "1.234.567", "5%" },
		ru = { "0,75", "1" .. NBSP .. "234", "12" .. NBSP .. "345", "1" .. NBSP .. "234" .. NBSP .. "567", "5" .. NBSP .. "%" },
	}
	local n = 0
	for l, w in pairs(WANT) do
		n = n + 1
		T.eq(number.decimal(0.75, 2, l), w[1], l)
		for i, v in ipairs({ 1234, 12345, 1234567 }) do T.eq(number.whole(v, l), w[i + 1], l) end
		T.eq(number.percent(5, l), w[5], l)
		T.eq(number.whole(-1234567, l), "-" .. w[4], l)
		T.eq(number.times("0,75", l), "×0,75", l)
		T.eq(number.decimal(15, 1, l), "15,0", l); T.eq(number.short(3, 2, l), "3", l); T.eq(number.short(100, 1, l), "100", l)
	end
	-- every language of the game is in one of the two tests
	T.eq(n + #ENGLISH, #l10n.LANGS)
	for l in pairs(number.MARKS) do T.truthy(WANT[l], l .. " has marks and no line here") end
end)

T.test("nothing readable: 0, as the callers had it", function()
	T.eq(number.whole(nil, "de"), "0"); T.eq(number.decimal("x", 1, "de"), "0,0"); T.eq(number.short(nil, 2), "0")
end)

T.test("percent: nan, inf and a number not whole do not raise, as tostring has them", function()
	for _, v in ipairs({ 0 / 0, 1 / 0, -1 / 0, 2.5 }) do
		T.eq(number.percent(v), tostring(v) .. "%"); T.eq(number.percent(v, "en"), tostring(v) .. "%")
	end
	T.eq(number.percent(1 / 0, "de"), "inf" .. NBSP .. "%"); T.eq(number.percent(2.5, "de"), "2,5" .. NBSP .. "%")
	T.eq(number.percent(-20, "en"), "-20%")
end)

-- the table's row of a language: decimal, separator, percent as written
-- there; a language without a row (en, ja) has nothing to compare
T.test("the marks are the translators' table's (docs/terms_i18n.md section 3)", function()
	local f = assert(io.open(T.root .. "/docs/terms_i18n.md"))
	local doc = f:read("*a")
	f:close()
	local part = doc:match("\n## 3%..-\n(|.-)\n\n")
	T.truthy(part, "the table of section 3")
	local rows = 0
	for line in part:gmatch("[^\n]+") do
		local c = {}
		for x in line:gmatch("|([^|]*)") do c[#c + 1] = x:match("^%s*(.-)%s*$") end
		local lang = c[1]
		if l10n.KNOWN[lang] then
			rows = rows + 1
			-- the table writes the space as a plain one and says "改行しない空白"
			local function want(cell, figure)
				if cell:find("改行しない空白", 1, true) then figure = figure:gsub(" ", NBSP) end
				return figure
			end
			T.eq(number.decimal(1.5, 1, lang), c[3]:match("^1[%.,]5"), lang .. ": decimal mark")
			T.eq(number.whole(1000000, lang), want(c[4], c[4]:match("^1.000.000")), lang .. ": separator")
			T.eq(c[4]:find("桁から", 1, true), nil, lang .. ": every language groups from four digits, no exception in the code")
			T.eq(number.percent(5, lang), want(c[5], c[5]:match("^5 ?%%")), lang .. ": percent")
		end
	end
	T.eq(rows, #l10n.LANGS - 2, "a row for every language but en and ja")
end)

T.test("every character of the marks is in the language's font", function()
	local L, fonts = dofile(T.root .. "/tools/locale.lua"), dofile(T.root .. "/tools/font_charsets.lua")
	for l, m in pairs(number.MARKS) do
		local s = number.decimal(1.5, 1, l) .. number.whole(1234567, l) .. number.percent(5, l) .. m.times
		T.truthy(fonts.charsets[fonts.langs[l] or ""], l .. ": a font table")
		T.eq(#L.missingGlyphs(s, l, fonts), 0, l)
	end
end)

T.test("the statistics' amounts, rounded into the next digit and unit too; the inflation levels", function()
	local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
	local index = require "hummer_age_of_mobility::/core/price_index.lua"
	-- the figure alone: the unit's text is the translator's
	local function figure(v, l) return (stats.money(v, l):match("%d[%d%.,\194\160]*%d")) end
	for _, c in ipairs({ { 2.28e6, "2,28", "2.28" }, { 9.996e6, "10,0", "10.0" }, { 999.6e3, "1,00", "1.00" }, { 1508e9, "1.508", "1,508" } }) do
		T.eq(figure(c[1], "de"), c[2]); T.eq(figure(c[1], "en"), c[3])
	end
	T.eq(figure(1508e9, "ru"), "1" .. NBSP .. "508")
	local de, en = index.levelsText("de"), index.levelsText("en")
	T.truthy(en:find("1.5%", 1, true) and en:find("2.5%", 1, true), en)
	T.truthy(de:find("1,5" .. NBSP .. "%", 1, true) and de:find("2,5" .. NBSP .. "%", 1, true) and not de:find("%d%.%d"), de)
end)
