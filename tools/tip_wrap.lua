-- The line breaks of the settings' tooltips. The game draws them without
-- wrapping, and a line wider than the screen loses its beginning off the
-- left edge (in-game check 2026-12-29). generate.lua breaks what is still
-- too wide when it writes strings.json: a break written by hand would have
-- to be redone in 13 languages with every change of a text (D-20261229-01).
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local width = require "hummer_age_of_mobility::/features/aom_window/text_width.lua"

local M = {}

-- the tooltip's font at the text size "large", and the widest line allowed
-- there: 45 Japanese characters, 44% of a 1920 px screen (D-20261229-01)
M.SIZE, M.WIDEST = 18.7, 842

-- What a break costs, by what is before it: the breaks of the least sum are
-- taken. Only the order and the rough distances matter; tuned by reading the
-- results in Japanese and English.
local COST = {
	line = 20, -- each line more: short sentences that fit together stay so
	sentence = 0, clause = 40, bracket = 60, list = 80, space = 80,
	-- between two characters of Japanese (a particle or an ending, then a new
	-- word; inside what looks like one word) and of Chinese
	jaWord = 80, jaInside = 190, zh = 110,
	inBracket = 70, inQuote = 250, number = 150, dash = 100,
	stub = 50, -- a word or two of a sentence or a clause cut off from the rest
	short = 160, -- a line of next to nothing; falls to 0 at SHORT of WIDEST
}
local SHORT, STUB = 0.4, 0.2

local function set(s)
	local t = {}
	for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[ch] = true end
	return t
end
local OPEN, CLOSE = set("([（［【《〈"), set(")]）］】》〉")
local NOT_FIRST = set("、。，．；：！？）］】》〉」』”’»…‥・·／/ー々〜～%％‰ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ),.;:!?]")
local NOT_LAST = set("（［【《〈「『“‘«„([$＄#")
local SENTENCE, CLAUSE = set("。！？"), set("、，；：")
-- the quotation marks: “ opens in English and Chinese, closes in German
local QUOTE_OPEN, QUOTE_CLOSE = set("「『«„"), set("」』»”")

-- a character lines may break beside without a space: Chinese and Japanese
-- letters and punctuation (Korean breaks at its spaces only)
local function isWide(ch) return ch:byte() >= 0xE3 and ch:byte() <= 0xE9 or ch:byte() == 0xEF end
local function isKana(ch) return ch >= "ぁ" and ch <= "ゖ" end
local function isKatakana(ch) return ch >= "ァ" and ch <= "ー" end
local function isLower(ch)
	return ch:find("^%l$") ~= nil or ch >= "ß" and ch <= "ÿ" or ch >= "а" and ch <= "џ"
end

-- The places line may be broken: { [i] = cost }, a break after character i
-- (at a space: in its place)
local function breaks(chars, lang)
	local out = {}
	local n, brackets, quoted, straight, single = #chars, 0, 0, false, false
	for i, ch in ipairs(chars) do
		if OPEN[ch] then brackets = brackets + 1
		elseif CLOSE[ch] then brackets = math.max(0, brackets - 1)
		elseif ch == '"' then straight = not straight
		-- (a ’ alone is an apostrophe)
		elseif ch == "‘" or ch == "’" then single = ch == "‘"
		elseif QUOTE_OPEN[ch] or ch == "“" and lang ~= "de" then quoted = quoted + 1
		elseif QUOTE_CLOSE[ch] or ch == "“" then quoted = math.max(0, quoted - 1) end
		local a, b = ch, chars[i + 1]
		local cost
		if ch == " " and i > 1 and i < n then
			a = chars[i - 1]
			-- the end of a sentence may have a quote or a bracket closed after it
			local e = i - 1
			while e > 1 and (chars[e] == '"' or CLOSE[chars[e]] or QUOTE_CLOSE[chars[e]]) do e = e - 1 end
			if chars[e]:find("^[.!?]$") and not isLower(b) then
				-- "No. 5", "ca. 10": a short word before a number is cut short
				local w = e
				while w > 1 and chars[w - 1] ~= " " do w = w - 1 end
				cost = (b:find("^%d$") and e - w < 4 and chars[e] == ".") and COST.number or COST.sentence
			elseif chars[e]:find("^[,;:]$") or SENTENCE[a] or CLAUSE[a] or a == "—" or a == "–" then cost = COST.clause
			elseif OPEN[b] then cost = COST.bracket
			elseif b == "—" or b == "–" then cost = COST.dash
			elseif a:find("^%d$") or b:find("^%d$") then cost = COST.number
			else cost = COST.space end
			if NOT_FIRST[b] or NOT_LAST[a] then cost = nil end
		elseif b and b ~= " " and ch ~= " " and lang ~= "ko" and (isWide(a) or isWide(b)) and not NOT_FIRST[b] and not NOT_LAST[a] then
			if SENTENCE[a] then cost = COST.sentence
			elseif CLAUSE[a] then cost = COST.clause
			elseif OPEN[b] then cost = COST.bracket
			elseif a == "・" or a == "／" then cost = COST.list
			elseif a:find("^[%d.,]$") then cost = COST.number + COST.zh
			elseif CLOSE[a] or QUOTE_CLOSE[a] then cost = lang == "ja" and COST.jaInside or COST.zh
			elseif lang ~= "ja" then cost = COST.zh
			elseif QUOTE_OPEN[b] then cost = COST.jaWord
			elseif isKana(a) and not isKana(b) and a ~= "お" and a ~= "ご" then cost = COST.jaWord
			else cost = COST.jaInside end
		end
		if cost then
			if brackets > 0 then cost = cost + COST.inBracket end
			if quoted > 0 or straight or single then cost = cost + COST.inQuote end
			out[i] = cost
		end
	end
	return out
end

-- one line of a text, as the lines it is broken into
local function wrapLine(line, lang)
	if width.px(line, lang, M.SIZE) <= M.WIDEST then return line end
	local chars, upTo = {}, { [0] = 0 }
	for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		chars[#chars + 1] = ch
		upTo[#chars] = upTo[#chars - 1] + width.px(ch, lang, M.SIZE)
	end
	local cuts = breaks(chars, lang)
	local n = #chars
	cuts[n] = 0
	local ends = { 0 }
	for i = 1, n do if cuts[i] and cuts[i] <= COST.clause then ends[#ends + 1] = i end end
	for i, c in pairs(cuts) do
		if c > COST.clause then
			for _, e in ipairs(ends) do
				if e > 0 and math.abs(upTo[i] - upTo[e]) < STUB * M.WIDEST then cuts[i] = c + COST.stub; break end
			end
		end
	end
	-- best[i]: the least cost of the text up to a break after i
	local best, from = { [0] = 0 }, {}
	local stops = { 0 }
	for i = 1, n do
		if cuts[i] then
			local e = (i < n and chars[i] == " ") and i - 1 or i
			for _, s in ipairs(stops) do
				local w = upTo[e] - upTo[s]
				local lack = math.max(0, 1 - w / (SHORT * M.WIDEST))
				local c = best[s] + cuts[i] + COST.line + COST.short * lack
				-- a word too wide by itself still gets its line
				if w > M.WIDEST then c = c + 1e4 + w end
				if not best[i] or c < best[i] then best[i], from[i] = c, s end
			end
			stops[#stops + 1] = i
		end
	end
	local out, i = {}, n
	while i > 0 do
		local e = (i < n and chars[i] == " ") and i - 1 or i
		table.insert(out, 1, table.concat(chars, "", from[i] + 1, e))
		i = from[i]
	end
	return table.concat(out, "\n")
end

local known = {}

-- text with its lines that are too wide broken; every other line, and the
-- breaks it has, stay as they are. A break takes the place of a space, or
-- comes between two characters of Japanese or Chinese: nothing else changes.
function M.wrap(text, lang)
	local key = lang .. "\0" .. text
	if not known[key] then
		local out = {}
		for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = wrapLine(line, lang) end
		known[key] = table.concat(out, "\n")
	end
	return known[key]
end

return M
