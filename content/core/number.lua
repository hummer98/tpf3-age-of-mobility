-- The figures the mod writes itself (money, indices, factors, percents,
-- km/h, years, counts) in the player's language: the one place that knows
-- a language's decimal mark, its thousands separator and its percent sign.
-- "$110,520" reads as 110.52 dollars to a German, whose game writes
-- "$5.433.758". Pure Lua (no api).
--
-- docs/terms_i18n.md section 3 has the same marks as a table for the
-- translators; tests/core/number_test.lua holds the two together.
--
-- For texts the player reads only. A log line, a saved value, a key and a
-- string read back (tonumber, a pattern) call these without a language, or
-- string.format: those must not change with the player's language. A year
-- is not a figure: it goes in as it is (tostring).
local M = {}

-- U+00A0, a space the game does not wrap at (the plain one would leave
-- "110" at the end of a line and "520" on the next). Lato has it.
local NBSP = "\194\160"

-- en, ja, ko, zh_CN, zh_TW, and any code not in M.MARKS (nil too).
-- Four digits are grouped already, in every language. times: before a
-- factor (the English texts write x1.5, the translations into languages with a decimal comma ×1,5)
M.DEFAULT = { decimal = ".", group = ",", percent = "%", times = "x" }
-- Decimal, group and percent are what the game writes: it formats by the
-- ICU 61 it carries, with the locales of its lang.lua (es_ES, ...), whose
-- values were read outside the game and agree with a German screen
-- (2026-12-24). Newer ICU data leaves four Spanish and Polish digits
-- together; the game's does not.
M.MARKS = {
	de = { decimal = ",", group = ".", percent = NBSP .. "%", times = "×" },
	es = { decimal = ",", group = ".", percent = NBSP .. "%", times = "×" },
	fr = { decimal = ",", group = NBSP, percent = NBSP .. "%", times = "×" },
	it = { decimal = ",", group = ".", percent = "%", times = "×" },
	nl = { decimal = ",", group = ".", percent = "%", times = "×" },
	pl = { decimal = ",", group = NBSP, percent = "%", times = "×" },
	pt_BR = { decimal = ",", group = ".", percent = "%", times = "×" },
	ru = { decimal = ",", group = NBSP, percent = NBSP .. "%", times = "×" },
}

-- lang's marks. lang: one of core/l10n.lua's languages (text.language())
function M.marks(lang)
	return lang ~= nil and M.MARKS[lang] or M.DEFAULT
end

-- s, a figure as Lua writes it ("12.8"), with lang's decimal mark
function M.write(s, lang)
	return (tostring(s):gsub("%.", M.marks(lang).decimal))
end

-- v with a fixed number of decimals: 15 -> "15.0", "15,0"
function M.decimal(v, places, lang)
	return M.write(string.format("%." .. places .. "f", tonumber(v) or 0), lang)
end

-- v with at most places (1 or more) decimals, the zeros at the end left
-- out: 0.65, not 0.65000000000000002; 3, not 3.00
function M.short(v, places, lang)
	local s = string.format("%." .. places .. "f", tonumber(v) or 0):gsub("0+$", ""):gsub("%.$", "")
	return M.write(s, lang)
end

-- v rounded to a whole number, with lang's separators: 1234567 ->
-- "1,234,567", "1.234.567"; an ASCII minus
function M.whole(v, lang)
	v = math.floor((tonumber(v) or 0) + 0.5)
	local s = string.format("%.0f", math.abs(v))
	s = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""):gsub(",", M.marks(lang).group)
	return (v < 0 and "-" or "") .. s
end

-- a percent: v a whole number, or a figure already written (M.short). A
-- number that is not whole (nan and inf too, which %d raises on in the
-- game's Lua) as tostring has it: a strange value shows, the card stays
function M.percent(v, lang)
	if type(v) == "number" then
		local whole = v == math.floor(v) and math.abs(v) < math.huge
		v = whole and string.format("%d", v) or M.write(v, lang)
	end
	return v .. M.marks(lang).percent
end

-- a factor: "x0.75", "×0,75"; figure as M.percent's
function M.times(figure, lang)
	return M.marks(lang).times .. figure
end

return M
