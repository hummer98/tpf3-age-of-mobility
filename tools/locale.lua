-- The translation files (content/translations/<code>.lua, core/l10n.lua) for
-- tools/generate.lua and the tests: what can be translated (the catalogue:
-- every strings.json key and every run-time text, with its ja and en), the
-- files read as data, their checks, and the list of missing and stale
-- translations (generate.lua --stale). Loaded with dofile after
-- tools/env.lua; returns M.
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local M = {}

-- the core's run-time texts (id "core"): modules with a runtimeStrings()
-- giving { key = { ja, en } }
M.CORE_MODULES = {
	"hummer_age_of_mobility::/core/restart_notice.script.lua",
	"hummer_age_of_mobility::/core/price_index.lua",
}

-- The translatable texts: { key = { ja, en, kind = "strings" | "runtime" } }
-- and the keys in order (strings.json's, then the run-time ones sorted).
-- rows: generate.lua's strings.json rows of en and ja (same keys, same
-- order); features: the loaded features (their F.runtimeStrings).
function M.catalog(rowsEn, rowsJa, features, requireFn)
	requireFn = requireFn or require
	local byKey, order = {}, {}
	for i, r in ipairs(rowsEn) do
		local ja = rowsJa[i]
		byKey[r[1]] = { en = r[2], ja = ja and ja[1] == r[1] and ja[2] or r[2], kind = "strings" }
		order[#order + 1] = r[1]
	end
	local rt = {}
	local function put(key, t)
		if byKey[key] == nil then
			byKey[key] = { en = t.en, ja = t.ja, kind = "runtime" }
			rt[#rt + 1] = key
		end
	end
	for _, f in ipairs(features or {}) do
		for k, t in pairs(type(f.runtimeStrings) == "table" and f.runtimeStrings or {}) do put(registry.runtimeKey(f.id, k), t) end
	end
	for _, path in ipairs(M.CORE_MODULES) do
		local m = requireFn(path)
		for k, t in pairs(m.runtimeStrings()) do put(registry.runtimeKey("core", k), t) end
	end
	for k, t in pairs(l10n.punctStrings()) do put(k, t) end
	table.sort(rt)
	for _, k in ipairs(rt) do order[#order + 1] = k end
	return byKey, order
end

-- The translation file of lang under root, read as data (no globals):
-- its table, or nil and why. A missing file is an empty language ({}).
function M.readFile(root, lang)
	local path = root .. "/content/translations/" .. lang .. ".lua"
	local f = io.open(path, "rb")
	if not f then return {} end
	local src = f:read("*a")
	f:close()
	local chunk, err = load(src, "=" .. path, "t", {})
	if not chunk then return nil, err end
	local ok, t = pcall(chunk)
	if not ok then return nil, path .. ": " .. tostring(t) end
	if type(t) ~= "table" then return nil, path .. ": must return a table" end
	return t
end

-- every language but ja and en: { lang = table }, and the errors of files
-- that cannot be read
function M.readAll(root)
	local out, errors = {}, {}
	for _, lang in ipairs(M.targets()) do
		local t, err = M.readFile(root, lang)
		if t then out[lang] = t else errors[#errors + 1] = err end
	end
	return out, errors
end

-- the languages that have translation files: TF3's but ja and en
function M.targets()
	local out = {}
	for _, l in ipairs(l10n.LANGS) do
		if not l10n.SOURCE[l] then out[#out + 1] = l end
	end
	return out
end

------------------------------------------------------------------------
-- checks
------------------------------------------------------------------------

-- the {n} of s, sorted ("{1}{1}{2}" -> "1,1,2")
local function holes(s)
	local l = {}
	for n in s:gmatch("{(%d+)}") do l[#l + 1] = n end
	table.sort(l)
	return table.concat(l, ",")
end
M.holes = holes

-- the runs of digits of s, sorted: years, km/h, %, $ amounts. The
-- separators between them do not count ("1.5" and "1,5", "1,000" and
-- "1.000" are the same), so each language may write numbers its own way.
local function numbers(s)
	local l = {}
	for n in s:gsub("{%d+}", ""):gmatch("%d+") do l[#l + 1] = n end
	table.sort(l)
	return table.concat(l, ",")
end
M.numbers = numbers

-- Numbers as values, for Chinese and Korean (and Japanese), whose units are
-- ten thousands and hundred millions and whose months are numbers: "44
-- million" = "4400万", "2.33 million" = "233万", "October 1987" =
-- "1987年10月". Every other language has to have the English's digits.
local MYRIAD = { ja = true, ko = true, zh_CN = true, zh_TW = true }

-- the scale words after a figure, longest first where one starts another
local SCALE_EN = { { "hundred million", 1e8 }, { "ten thousand", 1e4 }, { "thousand", 1e3 }, { "million", 1e6 }, { "billion", 1e9 }, { "trillion", 1e12 } }
local SCALE_CJK = { { "万亿", 1e12 }, { "萬億", 1e12 }, { "万億", 1e12 }, { "兆", 1e12 }, { "조", 1e12 }, { "億", 1e8 }, { "亿", 1e8 }, { "억", 1e8 }, { "萬", 1e4 }, { "万", 1e4 }, { "만", 1e4 } }

-- what the English may write in words where the translation has a figure
local SMALL = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10, eleven = 11, twelve = 12,
	thirteen = 13, fourteen = 14, fifteen = 15, sixteen = 16, seventeen = 17, eighteen = 18, nineteen = 19, twenty = 20, thirty = 30, forty = 40,
	fifty = 50, sixty = 60, seventy = 70, eighty = 80, ninety = 90, hundred = 100, hundreds = 100,
	first = 1, second = 2, third = 3, fourth = 4, fifth = 5, sixth = 6, seventh = 7, eighth = 8, ninth = 9, tenth = 10, eleventh = 11,
	twelfth = 12, thirteenth = 13, fourteenth = 14, fifteenth = 15, sixteenth = 16, seventeenth = 17, eighteenth = 18, nineteenth = 19,
	twentieth = 20, thirtieth = 30, fortieth = 40, fiftieth = 50, sixtieth = 60, seventieth = 70, eightieth = 80,
	ninetieth = 90, hundredth = 100, once = 1, twice = 2, double = 2, doubled = 2, doubles = 2, triple = 3, tripled = 3, both = 2, pair = 2, single = 1 }
-- the second part of "forty-nine", "twenty-first"
local ONES = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9,
	first = 1, second = 2, third = 3, fourth = 4, fifth = 5, sixth = 6, seventh = 7, eighth = 8, ninth = 9 }
-- the numbers that count ("two million", "two fifths"): SMALL's without the
-- ordinals and "twice"
local CARDINAL = {}
for w in ("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen " ..
	"twenty thirty forty fifty sixty seventy eighty ninety"):gmatch("%a+") do CARDINAL[w] = SMALL[w] end
-- before a scale word with no number of its own: one of it ("the billion
-- dollars"; not "a few million")
local ONE_OF = { a = true, the = true, that = true, this = true, another = true, per = true }
-- the bottom of a fraction in words, but for the ordinals ("second" is none)
local PARTS = { half = 2, halves = 2, third = 3, thirds = 3, quarter = 4, quarters = 4 }
-- the coins an American fare is named after, in cents
local COINS = { nickel = 5, dime = 10 }
-- (with their capital: "may" is a verb)
local MONTHS = { January = 1, February = 2, March = 3, April = 4, May = 5, June = 6, July = 7, August = 8, September = 9, October = 10,
	November = 11, December = 12, Feb = 2, Apr = 4, Aug = 8, Sept = 9, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
-- a month's name with a capital after it may be a person's ("the financier
-- August Belmont") or a month ("the Russian October Revolution"): nothing
-- tells, but after one of these or a day it is a month ("In October Congress
-- …", "On 5 May President …")
local BEFORE_MONTH = {}
for w in ("a an the in on by from since until till to of and or early late mid last next this that every each during between before after through"):gmatch("%a+") do
	BEFORE_MONTH[w] = true
end
local MONTH_NAME = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local MONTH_CJK = { "一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二" }

-- the figure at the start of s ("1,115", "13.8"): its value and its length
local function figure(s)
	local head = s:match("^%d+")
	local at = #head + 1
	if #head <= 3 then
		while s:find("^,%d%d%d", at) and not s:find("^,%d%d%d%d", at) do
			head = head .. s:sub(at + 1, at + 3)
			at = at + 4
		end
	end
	local dec = s:match("^%.(%d+)", at)
	if dec then head, at = head .. "." .. dec, at + 1 + #dec end
	return tonumber(head), at - 1
end

-- the scale word right after position at of s (a space or, in English, a
-- hyphen between allowed: "35-million-dollar"): its factor and the position
-- after it
local function scaleAt(s, at, scales)
	for _, x in ipairs(scales) do
		for _, gap in ipairs({ "", " ", "-" }) do
			local w = gap .. x[1]
			if s:sub(at, at + #w - 1) == w then return x[2], at + #w end
		end
	end
	return nil, at
end

-- "3千", "5백" after a figure: its hundreds and thousands
local HUNDREDS = { ["百"] = 100, ["백"] = 100, ["千"] = 1000, ["천"] = 1000 }

-- what makes the 号 before it the number of a thing: "1号线", "1号机车", "1号站台"
local NUMBERED = {}
for c in ("线 線 车 車 机 機 站 楼 樓 列 码 碼 月 馆 館 船 店 厂 廠 门 門 桥 橋"):gmatch("%S+") do NUMBERED[c] = true end
-- between the days of one month: "5月6号、7号", "5月6–8日"
local BETWEEN_DAYS = { "-", "–", "〜", "~", "～", "至", "到", "、", "和", "及", "与", "與" }

-- whether the figure that ends before position at of s is a day: true, false,
-- or "maybe" ("3月1号机车"). inDate: it stands right after a month (or that
-- month's other day), else 号 is no day's word; nor is it one in Japanese
local function dayWordAt(s, at, lang, inDate)
	local c = s:sub(at, at + 2)
	if c == "日" or c == "일" then return true end
	if (c ~= "号" and c ~= "號") or lang == "ja" or not inDate then return false end
	return not NUMBERED[s:sub(at + 3, at + 5)] or "maybe"
end

-- the position of the figure after a mark of BETWEEN_DAYS at position at of
-- s (after a day's word or not), or nil
local function nextDayAt(s, at)
	local c = s:sub(at, at + 2)
	if c == "日" or c == "일" or c == "号" or c == "號" then at = at + 3 end
	at = s:match("^ ?()", at)
	for _, x in ipairs(BETWEEN_DAYS) do
		if s:sub(at, at + #x - 1) == x then return s:match("^ ?()%d", at + #x) end
	end
	return nil
end

-- whether the figure that ends before position at of s is an amount in cents
local function isCents(s, at)
	for _, w in ipairs({ "센트", "セント", "美分", "分钱", "分錢" }) do
		if s:find("^ ?" .. w, at) then return true end
	end
	return false
end

local function put(t, v, n)
	local k = string.format("%.10g", v)
	t[k] = (t[k] or 0) + (n or 1)
end

-- the values of the figures in s: { { v = value as text, month = n or nil,
-- day (the day of the month before it; in English before the month's name),
-- nichi (日 or 일 after it, a date's or not, or a date's 号), dated (a month
-- with a day after it), years (years are counted),
-- cents } }. lang: s is a translation into it (nil: the English)
local function values(s, lang)
	local cjk = lang ~= nil
	local scales = cjk and SCALE_CJK or SCALE_EN
	s = s:gsub("{%d+}", "\1")
	local function read(at)
		local v, n = figure(s:sub(at))
		local after = at + n
		local h = cjk and HUNDREDS[s:sub(after, after + 2)]
		if h then v, after = v * h, after + 3 end
		return v, after
	end
	local function isMonth(at) return cjk and (s:sub(at, at + 2) == "月" or s:sub(at, at + 2) == "월") end
	local out = {}
	local i, dayAt, chainAt = 1, nil, nil
	while true do
		local a = s:find("%d", i)
		if not a then break end
		local v
		v, i = read(a)
		local inDate = a == dayAt or a == chainAt
		local dayWord = cjk and dayWordAt(s, i, lang, inDate)
		local nichi = dayWord == true or dayWord == "maybe" and a == dayAt
		local day = a == dayAt and dayWord == true
		chainAt = inDate and nextDayAt(s, i) or nil
		if not cjk then day = v <= 31 and MONTHS[s:match("^%l?%l? (%a+)", i)] ~= nil or MONTHS[s:match("^%l%l of (%a+)", i)] ~= nil end
		local month = isMonth(i)
		local f, after = scaleAt(s, i, scales)
		if f then
			v, i = v * f, after
			-- "1億2000万", "3万5000"
			while cjk do
				local b = s:match("^ ?()%d", i)
				if not b then break end
				local v2, at2 = read(b)
				local f2, after2 = scaleAt(s, at2, scales)
				-- "1万2000亿": ten thousands of hundred millions
				if f == 1e4 and f2 == 1e8 then v, i = (v + v2) * f2, after2 break end
				if (f2 or 1) >= f or (not f2 and b > i) then break end
				v, i, f = v + v2 * (f2 or 1), f2 and after2 or at2, f2 or 1
				if not f2 then break end
			end
		else
			-- "5-10 million": the scale after the second, larger one counts
			-- for both ("in 1960 to 104 million" is no range); "3〜4月": both
			-- are months
			for _, dash in ipairs({ "-", "–", "〜", "~", "～", " to ", " and ", "至", "到" }) do
				if s:sub(i, i + #dash - 1) == dash and s:find("^%d", i + #dash) and (dash ~= " and " or s:sub(1, a - 1):find("[Bb]etween $")) then
					local v2, at2 = read(i + #dash)
					if v2 > v then v = v * (scaleAt(s, at2, scales) or 1) end
					month = month or isMonth(at2)
					break
				end
			end
		end
		dayAt = isMonth(i) and s:match("^ ?()", i + 3) or nil
		local dated = false
		if cjk and dayAt and s:find("^%d", dayAt) then
			local dayEnd = s:match("^%d+()", dayAt)
			local other = nextDayAt(s, dayEnd)
			dated = dayWordAt(s, dayEnd, lang, true) == true or other ~= nil and dayWordAt(s, s:match("^%d+()", other), lang, true) == true
		end
		out[#out + 1] = { v = string.format("%.10g", v), month = month and v or nil, day = day, nichi = nichi,
			dated = dated,
			years = s:find("^ ?年", i) ~= nil or s:find("^ ?년", i) ~= nil, cents = cjk and isCents(s, i) }
	end
	return out
end

-- Numbers written in characters: a run of them is one value ("十五", "两百五
-- 十", "천만"; digits alone are read one by one: "一九五〇")
local DIGIT = { ["〇"] = 0, ["零"] = 0, ["一"] = 1, ["二"] = 2, ["两"] = 2, ["兩"] = 2, ["三"] = 3, ["四"] = 4, ["五"] = 5, ["六"] = 6,
	["七"] = 7, ["八"] = 8, ["九"] = 9, ["일"] = 1, ["이"] = 2, ["삼"] = 3, ["사"] = 4, ["오"] = 5, ["육"] = 6, ["칠"] = 7, ["팔"] = 8, ["구"] = 9 }
local UNIT = { ["十"] = 10, ["百"] = 100, ["千"] = 1000, ["십"] = 10, ["백"] = 100, ["천"] = 1000 }
local BIG = { ["万"] = 1e4, ["萬"] = 1e4, ["만"] = 1e4, ["亿"] = 1e8, ["億"] = 1e8, ["억"] = 1e8 }
local function readRun(run)
	local units = false
	for _, c in ipairs(run) do units = units or UNIT[c] ~= nil or BIG[c] ~= nil end
	local total, section, digit = 0, 0, nil
	for _, c in ipairs(run) do
		if not units then total = total * 10 + DIGIT[c]
		elseif DIGIT[c] then digit = DIGIT[c]
		elseif UNIT[c] then section, digit = section + (digit or 1) * UNIT[c], nil
		else
			section = section + (digit or 0)
			total, section, digit = (total + (section == 0 and 1 or section)) * BIG[c], 0, nil
		end
	end
	return units and total + section + (digit or 0) or total
end
local function set(words)
	local t = {}
	for w in words:gmatch("%S+") do t[w] = true end
	return t
end
-- what a single character has to stand before to be a number ("三种", not
-- "一直"); Korean, too, where a counter follows without a space
local COUNTER = { zh = set("个 個 名 位 辆 輛 列 节 節 条 條 座 架 艘 台 臺 种 種 次 年 月 日 天 小 时 時 分 秒 米 公 千 倍 级 級 层 層 站 处 處 家 所 人 国 國 件 页 頁 项 項 成 段 届 屆 号 號 路 吨 噸 度 世 趟 班 间 間 岁 歲 支 只 隻 本 组 組 类 類 代 期 块 塊 片 套 批 两 兩 回 つ 駅 両 社 階 軒"),
	ko = set("개 명 대 번 년 월 일 시 분 초 곳 량 척 칸 배 층 달 살 종 주 회 권 호 장") }
-- Korean's own numbers, in tens and ones ("열두")
local KO_TENS = { { "열", 10 }, { "스물", 20 }, { "스무", 20 }, { "서른", 30 }, { "마흔", 40 }, { "쉰", 50 }, { "예순", 60 }, { "일흔", 70 }, { "여든", 80 }, { "아흔", 90 } }
local KO_ONES = { { "하나", 1 }, { "한", 1 }, { "둘", 2 }, { "두", 2 }, { "셋", 3 }, { "세", 3 }, { "넷", 4 }, { "네", 4 }, { "다섯", 5 }, { "여섯", 6 },
	{ "일곱", 7 }, { "여덟", 8 }, { "아홉", 9 } }

local function chars(s)
	local out = {}
	for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
	return out
end
local function isHangul(c) return c ~= nil and #c == 3 and c >= "가" and c <= "힣" end

-- the numbers in characters of s: { [value as text] = times }, and those of
-- them that are days ("六日")
local function dayAfter(cs, j, lang)
	local c = cs[j]
	return c == "日" or c == "일" or (c == "号" or c == "號") and lang ~= "ja" and not NUMBERED[cs[j + 1]]
end
local function numerals(s, lang)
	local out, days, cs = {}, {}, chars(s)
	local i = 1
	while i <= #cs do
		local c = cs[i]
		local run, j = {}, i
		while cs[j] and (DIGIT[cs[j]] or UNIT[cs[j]] or BIG[cs[j]]) do run[#run + 1] = cs[j]; j = j + 1 end
		local before = cs[i - 1]
		if #run > 0 and before and before:find("^%d$") then -- part of a figure
			i = j
		elseif lang == "ko" then
			-- only at a word's start, before a space, a counter or the end
			local start = not isHangul(before) and not (before and before:find("^%d$"))
			local value, stop = nil, i
			if start and #run > 0 then
				local after = cs[j]
				local counter = COUNTER.ko[after] or (after == " " and COUNTER.ko[cs[j + 1]])
				if #run > 1 and (counter or not isHangul(after)) or #run == 1 and counter then value, stop = readRun(run), j end
			end
			if start and value == nil and isHangul(c) then
				local rest = table.concat(cs, "", i, math.min(#cs, i + 5))
				local v, n = 0, 0
				for _, x in ipairs(KO_TENS) do if rest:sub(1, #x[1]) == x[1] then v, n = x[2], #x[1] break end end
				for _, x in ipairs(KO_ONES) do if rest:sub(n + 1, n + #x[1]) == x[1] then v, n = v + x[2], n + #x[1] break end end
				local after = cs[i + n / 3]
				if n > 0 and (not isHangul(after) or COUNTER.ko[after]) then value, stop = v, i + n / 3 end
			end
			if value then
				put(out, value)
				if dayAfter(cs, stop, lang) then put(days, value) end
				i = stop
			else i = i + 1 end
		elseif #run > 0 then
			if #run > 1 or COUNTER.zh[cs[j]] then
				put(out, readRun(run))
				if dayAfter(cs, j, lang) then put(days, readRun(run)) end
			end
			i = j
		else i = i + 1 end
	end
	return out, days
end

-- what the English writes in words, by value: { words = the numbers, whole
-- ("forty-nine" is 49, not 40 and 9; "a million", "the billion dollars",
-- "two hundred thousand", "half a million"), months = { [n] = times },
-- maybe = the same for those that may be a person's name, decades = how often it says "decade", fractions = { { top, bottom,
-- words = those of the two that are in words, too: "a fifth" may be a train,
-- "one in five" two numbers; sure = no "half", no "one in five" } }, minutes =
-- { [n] = true } for "ten minutes", coins = { [cents]
-- = times }, said = every number any of these may be written with }
local function worded(en)
	local out = { words = {}, months = {}, maybe = {}, decades = 0, fractions = {}, coins = {}, said = {}, minutes = {} }
	local w, gap = {}, {} -- the words, and what is between each and the next
	for word, sep, next in en:gmatch("(%a+)([^%a]*)()") do
		local name = sep == " " and #w > 0 and not BEFORE_MONTH[w[#w]] and not gap[#w]:find("%d") and en:find("^%u%l", next) and not MONTHS[en:match("^%a+", next)]
		w[#w + 1], gap[#gap + 1] = word:lower(), sep
		local month = MONTHS[word]
		if month then
			local t = name and out.maybe or out.months
			t[month] = (t[month] or 0) + 1
		end
	end
	local function joined(i) return gap[i] == " " or gap[i] == "-" end
	local function word(v) put(out.words, v); put(out.said, v) end
	-- "nine", "forty-nine", "twenty-first": the value, the next word's place
	-- and whether it counts
	local function small(i)
		local v, one = SMALL[w[i]], ONES[w[i + 1]]
		if v and v >= 20 and CARDINAL[w[i]] and gap[i] == "-" and one then return v + one, i + 2, CARDINAL[w[i + 1]] ~= nil end
		return v, i + 1, CARDINAL[w[i]] ~= nil
	end
	local function scaleOf(i)
		for _, x in ipairs(SCALE_EN) do if w[i] == x[1] then return x[2] end end
	end
	-- the bottom of a fraction at word i ("fifth", "thirds", "thirty-seventh")
	local function bottomAt(i)
		if not w[i] then return nil end
		if PARTS[w[i]] then return PARTS[w[i]], i + 1 end
		local v, one = CARDINAL[w[i]], w[i + 1] and w[i + 1]:gsub("s$", "")
		if v and v >= 20 and gap[i] == "-" and ONES[one] and not CARDINAL[one] then return v + ONES[one], i + 2 end
		local s = w[i]:gsub("s$", "")
		if s:find("th$") and SMALL[s] then return SMALL[s], i + 1 end
	end
	local i = 1
	while i <= #w do
		if w[i]:find("^decade") then out.decades = out.decades + 1 end
		if COINS[w[i]] then put(out.coins, COINS[w[i]]) end
		if w[i] == "a" or w[i] == "an" then put(out.said, 1) end
		local v, after, counts = small(i)
		local one = ONE_OF[w[i]] and joined(i)
		local bottom, past
		if counts and joined(after - 1) then bottom, past = bottomAt(after)
		elseif (w[i] == "a" or w[i] == "another" or w[i] == "other") and joined(i) and w[i + 1] ~= "half" then bottom = bottomAt(i + 1) end
		if bottom and counts then
			out.fractions[#out.fractions + 1] = { v, bottom, sure = bottom ~= 2 }
			put(out.said, v); put(out.said, bottom)
			i = past
		elseif bottom then -- (its ordinal is read next, as a word)
			out.fractions[#out.fractions + 1] = { 1, bottom, words = w[i + 1] ~= "quarter" and { bottom } or nil, sure = true }
			i = i + 1
		elseif w[i] == "half" then
			out.fractions[#out.fractions + 1] = { 1, 2 }
			local f = gap[i] == " " and w[i + 1] == "a" and gap[i + 1] == " " and scaleOf(i + 2)
			if f then word(f / 2) end
			i = f and i + 3 or i + 1
		elseif v and not counts and w[i] ~= "hundred" then
			word(v)
			i = after
		else
			-- "one in five", "four out of five", "one train in five": may be
			-- said as a fraction
			if counts then
				local k = joined(after - 1) and after or nil
				if k and w[k] ~= "in" and w[k] ~= "out" then k = joined(k) and k + 1 or nil end
				if k and w[k] == "out" and w[k + 1] == "of" and joined(k) then k = k + 1 elseif k and w[k] ~= "in" then k = nil end
				if k and joined(k) then
					local other, _, counted = small(k + 1)
					if counted and other > v then out.fractions[#out.fractions + 1] = { v, other, words = { v, other } } end
				end
				if w[after] and w[after]:find("^minutes?$") then out.minutes[v] = true end
			end
			-- "two", "two hundred and five", "a hundred", "the billion"
			local at = counts and after or one and i + 1 or i
			if not counts then v = nil end
			if w[at] == "hundred" and (at == i or joined(at - 1)) then
				v, at = (v or 1) * 100, at + 1
				if w[at] == "and" and gap[at - 1] == " " and gap[at] == " " and CARDINAL[w[at + 1]] then
					local more, next = small(at + 1)
					v, at = v + more, next
				end
			end
			while at > i and joined(at - 1) and scaleOf(at) do v, at = (v or 1) * scaleOf(at), at + 1 end
			if v then word(v) end
			i = v and at or i + 1
		end
	end
	return out
end

-- whether a figure of s has a scale word after it
local function scaled(s, scales)
	for at in s:gmatch("%d()") do
		if scaleAt(s, at, scales) then return true end
	end
	return false
end

-- Centuries, in every language: "20th century" is "siglo XX", "XX wiek",
-- "nineteenth century" "19. Jahrhundert", "19世纪". The word for a century
-- with its number before it (ahead: after it)
local CENTURY = { de = { "Jahrhundert" }, es = { "siglo", ahead = true }, fr = { "siècle" }, it = { "secolo" }, nl = { "eeuw" }, pl = { "wiek" },
	pt_BR = { "século", ahead = true }, ru = { "век" }, ko = { "세기" }, zh_CN = { "世纪" }, zh_TW = { "世紀" }, ja = { "世紀" } }
local ROMAN = { I = 1, V = 5, X = 10 }
local function centuryValue(s)
	if s:find("^%d+$") then return tonumber(s) end
	if not s:find("^[IVX]+$") then return nil end
	local v = 0
	for i = 1, #s do
		local a, b = ROMAN[s:sub(i, i)], ROMAN[s:sub(i + 1, i + 1)] or 0
		v = v + (a < b and -a or a)
	end
	return v
end

-- s and en without the numbers of their centuries, or nil when s names a
-- century (in figures) that the English does not
local function withoutCenturies(s, en, lang)
	local words = CENTURY[lang]
	if not words or not en:find("[Cc]entur") then return s, en end
	-- the English's, by number: a list of the places of the figures (false:
	-- in words); near: ordinals without the word ("as in the 21st")
	local want, near = {}, {}
	local function add(t, v, place)
		t[v] = t[v] or {}
		table.insert(t[v], place)
	end
	for at, w, after in en:gmatch("%f[%w]()(%w+)()") do
		local digits = w:match("^(%d+)%l%l$")
		local v = tonumber(digits) or (w:find("th$") and SMALL[w:lower()])
		local tens = CARDINAL[(en:sub(1, at - 1):match("(%a+)%-$") or ""):lower()]
		if tens and tens >= 20 and ONES[w:lower()] and not CARDINAL[w:lower()] then v = tens + ONES[w:lower()] end
		if v then
			local place = digits and { at, #digits } or false
			if en:find("^[ %-][Cc]entur", after) then add(want, v, place)
			elseif v > 10 and v < 30 then add(near, v, place) end
		end
	end
	local cutS, cutEn = {}, {}
	-- takes century v out of the English's; false when it has none
	local function take(v, at, n)
		local l = want[v] and #want[v] > 0 and want[v] or near[v]
		if not l or #l == 0 then return false end
		local place = table.remove(l)
		if place then cutEn[#cutEn + 1] = place end
		cutS[#cutS + 1] = { at, n }
		return true
	end
	local flat = s:gsub("\194\160", "  ") -- (a no-break space: as many bytes)
	local taken = {}
	for _, word in ipairs(words) do
		local from = 1
		while true do
			local a, b = flat:find(word, from, true)
			if not a then break end
			from = b + 1
			local at, number
			if words.ahead then at, number = flat:match("^s?%s+()([%dIVX]+)", b + 1)
			else
				-- "19. ", "XIXe ", "19-м "; in Chinese and Korean right before it
				local head, suffix = flat:sub(1, a - 1), nil
				if MYRIAD[lang] then at, number = head:match("()%f[%d](%d+) ?$")
				else
					at, number, suffix = head:match("()%f[%dIVX]([%dIVX]+)([^%s%d]*)%s+$")
					if suffix and #suffix > 7 then number = nil end
				end
				if number and at > 1 and head:sub(at - 1, at - 1):find("[%w,%.]") then number = nil end
			end
			local v = number and centuryValue(number)
			if v then
				if not take(v, at, #number) then return nil end
				taken[at] = true
			end
		end
	end
	-- "XX … XXI": the second without the word (a king's number is none of
	-- the English's centuries and stays)
	if not MYRIAD[lang] then
		for at, number, after in flat:gmatch("%f[%a]()([IVX][IVX]+)()") do
			local v = not taken[at] and not flat:sub(after, after):find("%u") and centuryValue(number)
			if v then take(v, at, #number) end
		end
	end
	local function without(t, places)
		table.sort(places, function(x, y) return x[1] > y[1] end)
		for _, p in ipairs(places) do t = t:sub(1, p[1] - 1) .. t:sub(p[1] + p[2]) end
		return t
	end
	return without(s, cutS), without(en, cutEn)
end

-- s and en without the names of a number's digits, where they agree: "the
-- 1000s digit" is "천의 자리", "千の位", "千位". The place's name is a word in
-- these languages, which no counter follows; a figure ("1000의 자리") is
-- compared like any other
local function withoutPlaces(s, en)
	if not en:find("%ds digit") then return s, en end
	for _, name in ipairs({ "의 자리", "の位", "位" }) do
		local from = 1
		while true do
			local a, b = s:find(name, from, true)
			if not a then break end
			from = b + 1
			-- the run of number characters that ends right before it
			local run, at = {}, a
			while at > 3 do
				local c = s:sub(at - 3, at - 1)
				if name == "位" and #run == 0 and (c == "个" or c == "個") then c = "一" end
				if not (DIGIT[c] or UNIT[c] or BIG[c]) then break end
				table.insert(run, 1, c)
				at = at - 3
			end
			if #run > 0 and not s:sub(1, at - 1):find("%d$") then
				local x, y = en:find("%f[%w]" .. string.format("%d", readRun(run)) .. "s digit")
				if x then
					en = en:sub(1, x - 1) .. "|" .. en:sub(y + 1)
					s = s:sub(1, at - 1) .. "|" .. s:sub(b + 1)
					from = at + 1
				end
			end
		end
	end
	return s, en
end

-- s without the fractions that the English has in words ("5분의 1" for "a
-- fifth", "1/4" for "a quarter"), top and bottom together; a word used for
-- one is taken out of said's words. nil when s has one of the English's
-- fractions wrong (its bottom or its top is right, but not both, or they are
-- swapped): its two numbers would each find some word ("37분의 2" for "a
-- thirty-seventh, two shifts"). Any other is compared as two numbers, as is
-- one the English has in figures (figures) and what is no fraction ("10分の
-- 2本": two in ten minutes)
local function withoutFractions(s, said, figures)
	if #said.fractions == 0 then return s end
	local parts = {}
	for _, f in ipairs(said.fractions) do if f.sure then parts[#parts + 1] = { f[1], f[2] } end end
	local function wrong(top, bottom)
		if (figures[tostring(bottom)] or 0) > 0 and (figures[tostring(top)] or 0) > 0 or said.minutes[bottom] then return false end
		local near = false
		for _, f in ipairs(parts) do
			near = near or f[1] == top or f[2] == bottom or f[1] == bottom and f[2] == top
		end
		return near
	end
	local function take(top, bottom)
		for i, f in ipairs(said.fractions) do
			if f[1] == top and f[2] == bottom then
				for _, v in ipairs(f.words or {}) do
					local k = tostring(v)
					if said.words[k] then said.words[k] = said.words[k] - 1 end
				end
				table.remove(said.fractions, i)
				return true
			end
		end
		return false
	end
	for _, of in ipairs({ "분의", "分之", "分の" }) do
		local from = 1
		while true do
			local a, bottom, b = s:match("()%f[%d%.,](%d+) ?" .. of .. " ?()", from)
			if not a then break end
			from = b
			local top, after = s:match("^(%d+[%d%.,]*)()", b)
			if top then
				local mark = top:match("[%.,]+$") or ""
				top, after = tonumber((top:sub(1, #top - #mark))) or 0, after - #mark
			else
				top, after = DIGIT[s:sub(b, b + 2)], b + 3 -- ("5分之一")
			end
			if top then
				-- (not of "5분의 1억", "5分之二十"; "1만" is "only 1" there)
				local more = s:sub(after, after + 2)
				local whole = not (UNIT[more] or BIG[more]) or more == "만"
				if whole and take(top, tonumber(bottom)) then
					s = s:sub(1, a - 1) .. "|" .. s:sub(after)
					from = a + 1
				elseif wrong(top, tonumber(bottom)) then return nil end
			end
		end
	end
	return (s:gsub("%f[%d%.,/](%d+)/(%d+)%f[^%d/]", function(top, bottom) return take(tonumber(top), tonumber(bottom)) and "|" or nil end))
end

-- whether s says the numbers of the English en. The digits are the same;
-- or, in the languages above, the values are, but for a month's number
-- (only against the same month's name in the English) and a number one
-- side has in words. Every other number must be in both, as often. A
-- century's number may be Roman, or in figures for the English's word, in
-- every language, if it is the same century.
function M.sameNumbers(s, en, lang)
	s, en = withoutCenturies(s, en, lang)
	if not s then return false end
	local same = numbers(s) == numbers(en)
	if not MYRIAD[lang] then return same end
	-- (the same digits are not the same number where the units differ:
	-- "44 million" is not "44万")
	-- (nor where a month is named: "6 May" is not "6月")
	s, en = withoutPlaces(s, en)
	local inWords = worded(en)
	local months = inWords.months
	local named = next(months) ~= nil or next(inWords.maybe) ~= nil
	if same and not named and not scaled(en, SCALE_EN) and not scaled(s, SCALE_CJK) then return true end
	-- the English's figures; a date's day apart, as only a day stands for it
	local left, days = {}, {}
	for _, x in ipairs(values(en)) do put(x.day and days or left, x.v) end
	for n in en:gmatch("(%d+)[ %-]minute") do inWords.minutes[tonumber(n)] = true end
	s = withoutFractions(s, inWords, left)
	if not s then return false end
	local function take(t, v)
		if (t[v] or 0) <= 0 then return false end
		t[v] = t[v] - 1
		return true
	end
	-- what may stand for fewer things first ("5월 5일 … 5년": the day is the
	-- date's, the years are the English's "five"); what may stand for more
	-- (5 cents: a figure, a word or a nickel) last, when it is known what is
	-- left
	local rest, last = {}, {}
	for _, x in ipairs(values(s, lang)) do
		if x.month and named then
			-- a month only against a month's name, once each; what may be a
			-- person is no month of a date ("8月1日" for "1 July" beside
			-- August Belmont)
			if not take(months, x.month) and (x.dated or not take(inWords.maybe, x.month)) then return false end
		elseif x.day and named then
			-- a date's day is a figure in the English
			if not take(days, x.v) and not take(left, x.v) then return false end
		else table.insert((x.cents or x.years) and last or rest, x) end
	end
	for _, x in ipairs(rest) do
		if not (x.nichi and take(days, x.v)) and not take(left, x.v) and not take(inWords.words, x.v) then return false end
	end
	for _, x in ipairs(last) do
		if take(left, x.v) or x.cents and take(inWords.coins, x.v) or take(inWords.words, x.v) then -- said
		elseif x.v == "10" and x.years and inWords.decades > 0 then inWords.decades = inWords.decades - 1 -- "10年" for a decade
		else return false end
	end
	-- what the English has in words is no proof of a figure left out ("one
	-- town, 1 km")
	local spelled, spelledDays
	local function lacking(t, isDay)
		for v, n in pairs(t) do
			if n > 0 then
				if not spelled then spelled, spelledDays = numerals(s, lang) end
				if isDay and n > (spelledDays[v] or 0) then return true end
				if n > (spelled[v] or 0) - (inWords.said[v] or 0) then return true end
			end
		end
		return false
	end
	return not lacking(left) and not lacking(days, true)
end

local function lineCount(s)
	local _, n = s:gsub("\n", "")
	return n + 1
end

-- whether key is a setting's tooltip ("<feature>_tip",
-- "<feature>__<param>_tip"). The game does not wrap those, so their lines
-- are broken by hand to fit the screen and match nothing: a longer
-- language may need more of them than the English
-- (tests/core/settings_tips_test.lua has the width)
function M.isSettingTip(key)
	return key:find("_tip$") ~= nil and not key:find("__s__", 1, true) and not key:find("__r__", 1, true)
end

-- the width of s on screen in Latin letters: a character of three or four
-- bytes in UTF-8 (CJK, kana, hangul) counts two
function M.width(s)
	local w = 0
	for i = 1, #s do
		local b = s:byte(i)
		if b < 0x80 then w = w + 1
		elseif b >= 0xE0 then w = w + 2
		elseif b >= 0xC0 then w = w + 1 end
	end
	return w
end

-- a short text: a button, a tab, a heading, a table cell or a setting's
-- value. Above SHORT_FACTOR times its English, it is likely to be cut
-- off where the game does not wrap (a warning: only the game can tell).
M.SHORT_WIDTH = 15
M.SHORT_FACTOR = 1.8

------------------------------------------------------------------------
-- checks that need a table of their own (M.loadChecks)
------------------------------------------------------------------------

-- UTF-8 characters of s as code points: { { character, code point } }
local function codepoints(s)
	local out = {}
	for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		local b = ch:byte(1)
		local cp = b < 0x80 and b or (b < 0xE0 and b - 0xC0 or (b < 0xF0 and b - 0xE0 or b - 0xF0))
		for i = 2, #ch do cp = cp * 64 + ch:byte(i) - 128 end
		out[#out + 1] = { ch, cp }
	end
	return out
end

-- the characters of s the font of lang does not have, each once, as
-- "ẞ (U+1E9E)"; fonts: tools/font_charsets.lua. {} without a table
function M.missingGlyphs(s, lang, fonts)
	local runs = type(fonts) == "table" and fonts.charsets[fonts.langs[lang] or ""] or nil
	local out, seen = {}, {}
	if not runs then return out end
	for _, c in ipairs(codepoints(s)) do
		local cp = c[2]
		if cp ~= 10 and not seen[cp] then
			seen[cp] = true
			-- the last run starting at or before cp
			local lo, hi = 1, #runs / 2
			while lo < hi do
				local mid = math.ceil((lo + hi) / 2)
				if runs[2 * mid - 1] <= cp then lo = mid else hi = mid - 1 end
			end
			if cp < runs[2 * lo - 1] or cp > runs[2 * lo] then out[#out + 1] = string.format("%s (U+%04X)", c[1], cp) end
		end
	end
	return out
end

-- whether s has a word to translate: two letters running, apart from the
-- {n} and the units and marks every language may keep
local KEPT = { km = true, kmh = true, ok = true, lv = true }
function M.hasWords(s)
	for w in s:gsub("{%d+}", " "):gsub("km/h", " "):gmatch("%a%a+") do
		if not KEPT[w:lower()] then return true end
	end
	return false
end

-- whether the translation of key may be the English: same is
-- tools/locale_same.lua's table
local function maySame(key, lang, same)
	local k = key:gsub("^" .. registry.STRING_PREFIX, "")
	local v = same.keys and same.keys[k]
	if v == true or (type(v) == "table" and v[lang]) then return true end
	if type(same[lang]) == "table" and same[lang][k] then return true end
	for _, p in ipairs(same.patterns or {}) do if k:find(p) then return true end end
	return false
end

-- the lines of s that are still the English's: all of a one-line text, any
-- line with words of a longer one, wherever the English has it (a setting's
-- tooltip may break its lines elsewhere). Returns the first, or nil
-- (lines: tools/locale_same.lua's, for lang)
function M.leftEnglish(s, en, lang, lines)
	local a, b = {}, {}
	for l in (s .. "\n"):gmatch("(.-)\n") do a[#a + 1] = l end
	for l in (en .. "\n"):gmatch("(.-)\n") do b[l] = true end
	for _, l in ipairs(a) do
		local ok = type(lines) == "table" and lines[l]
		if b[l] and M.hasWords(l) and not (ok == true or (type(ok) == "table" and ok[lang])) then return l end
	end
	return nil
end

-- The glossary (docs/terms_i18n.md) as { { en = term, <lang> = { forms } } }:
-- every Markdown table with a column (or a row) for English and one for a
-- language of core/l10n.lua, whatever else is in it. A head cell counts by
-- the code in it ("de", "`zh_CN`", "de (German)"); "English" and 英語 are
-- en. A cell's forms are separated by " / ", ";" or "、"; what is in
-- brackets is a note, "—" and "-" are none.
function M.readTerms(src)
	local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	local function code(cell)
		local c = cell:gsub("[`*]", "")
		if c:find("English", 1, true) or c:find("英語", 1, true) then return "en" end
		for w in c:gmatch("[%a_%-]+") do
			local l = w:lower():gsub("%-", "_")
			for _, known in ipairs(l10n.LANGS) do if known:lower() == l then return known end end
		end
		return nil
	end
	local function forms(cell)
		local out = {}
		cell = cell:gsub("[`*]", ""):gsub("%b()", ""):gsub("（.-）", ""):gsub(" / ", "\n"):gsub(";", "\n"):gsub("、", "\n"):gsub("<br>", "\n")
		for f in (cell .. "\n"):gmatch("(.-)\n") do
			f = trim(f)
			if f ~= "" and f ~= "-" and f ~= "—" and f ~= "–" then out[#out + 1] = f end
		end
		return out
	end
	local out = {}
	local function take(grid)
		local cols, n = {}, 0
		for i, cell in ipairs(grid[1] or {}) do
			local l = code(cell)
			if l and not cols[l] then cols[l] = i; n = n + 1 end
		end
		if not cols.en or n < 2 then return false end
		for r = 2, #grid do
			for _, en in ipairs(forms(grid[r][cols.en] or "")) do
				local t = { en = en }
				for l, i in pairs(cols) do
					local f = l ~= "en" and forms(grid[r][i] or "") or {}
					if #f > 0 then t[l] = f end
				end
				out[#out + 1] = t
			end
		end
		return true
	end
	local function flush(grid)
		if #grid < 2 or take(grid) then return end
		local turned = {}
		for i = 1, #grid[1] do
			turned[i] = {}
			for r = 1, #grid do turned[i][r] = grid[r][i] or "" end
		end
		take(turned)
	end
	local grid = {}
	for line in (src .. "\n"):gmatch("(.-)\r?\n") do
		local body = line:match("^%s*|(.*)$")
		if body then
			if not body:match("^[%s|:%-]*$") then
				local cells = {}
				for c in (body:gsub("|%s*$", "") .. "|"):gmatch("(.-)|") do cells[#cells + 1] = trim(c) end
				grid[#grid + 1] = cells
			end
		elseif #grid > 0 then
			flush(grid)
			grid = {}
		end
	end
	flush(grid)
	return out
end

-- the glossary terms the English uses (whole words, a plural "s" too) whose
-- translation is in no form in s: { { en, forms } }. Languages that inflect
-- are given some room: of a word only its beginning (all but the last two
-- letters, at least four) has to be there. A longer term is looked for
-- first and covers the shorter ones in it ("goods cargo", then "cargo"); a
-- term listed twice (two meanings) is fine with either's translation; a
-- screen's one word with a capital ("On", "Close", "Next") counts only as
-- the whole text, as such words are everywhere in sentences.
local function lower(s)
	-- ASCII, Latin-1 and Cyrillic capitals (string.lower knows ASCII only)
	s = s:lower()
	s = s:gsub("\195([\128-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end)
	s = s:gsub("\208([\144-\159])", function(c) return "\208" .. string.char(c:byte() + 32) end)
	return (s:gsub("\208([\160-\175])", function(c) return "\209" .. string.char(c:byte() - 32) end))
end
function M.termsMissed(s, en, lang, terms)
	local out = {}
	local low, text = " " .. en:lower():gsub("[^%w%-]", " ") .. " ", lower(s)
	local function has(form)
		if MYRIAD[lang] then return text:find(lower(form), 1, true) ~= nil end
		for w in lower(form):gmatch("%S+") do
			local cps = codepoints(w)
			local keep = {}
			for i = 1, math.max(math.min(#cps, 4), #cps - 2) do keep[i] = cps[i][1] end
			if not text:find(table.concat(keep), 1, true) then return false end
		end
		return true
	end
	-- by term: its forms of every row
	local byTerm, sorted = {}, {}
	for _, t in ipairs(terms or {}) do
		if t[lang] then
			local key = t.en:lower()
			local x = byTerm[key]
			if not x then
				x = { en = t.en, forms = {}, word = " " .. key:gsub("[^%w%-]", " "), label = t.en:find("^%u%l+$") ~= nil }
				byTerm[key] = x
				sorted[#sorted + 1] = x
			end
			x.label = x.label and t.en:find("^%u%l+$") ~= nil
			for _, f in ipairs(t[lang]) do x.forms[#x.forms + 1] = f end
		end
	end
	table.sort(sorted, function(x, y) if #x.word ~= #y.word then return #x.word > #y.word end return x.word < y.word end)
	for _, x in ipairs(sorted) do
		local used = false
		if x.label then used = en == x.en
		else
			for _, w in ipairs({ x.word .. " ", x.word .. "s " }) do
				local a, b = low:find(w, 1, true)
				while a do
					used = true
					low = low:sub(1, a) .. ("|"):rep(b - a - 1) .. low:sub(b)
					a, b = low:find(w, 1, true)
				end
			end
		end
		if used then
			local ok = false
			for _, f in ipairs(x.forms) do ok = ok or has(f) end
			if not ok then out[#out + 1] = { x.en, x.forms } end
		end
	end
	return out
end

-- Russian and Polish nouns by the number before them: one, few (2-4), many
local COUNTED = {
	ru = {
		{ "год", "года", "лет" }, { "день", "дня", "дней" }, { "месяц", "месяца", "месяцев" }, { "неделя", "недели", "недель" },
		{ "минута", "минуты", "минут" }, { "минуту", "минуты", "минут" }, { "час", "часа", "часов" }, { "раз", "раза", "раз" },
		{ "километр", "километра", "километров" }, { "метр", "метра", "метров" }, { "город", "города", "городов" },
		{ "уровень", "уровня", "уровней" }, { "линия", "линии", "линий" }, { "вагон", "вагона", "вагонов" }, { "тип", "типа", "типов" },
		{ "пассажир", "пассажира", "пассажиров" }, { "рабочий", "рабочих", "рабочих" },
	},
	pl = {
		{ "rok", "lata", "lat" }, { "dzień", "dni", "dni" }, { "miesiąc", "miesiące", "miesięcy" }, { "tydzień", "tygodnie", "tygodni" },
		{ "minuta", "minuty", "minut" }, { "minutę", "minuty", "minut" }, { "godzina", "godziny", "godzin" }, { "godzinę", "godziny", "godzin" },
		{ "raz", "razy", "razy" }, { "kilometr", "kilometry", "kilometrów" }, { "metr", "metry", "metrów" }, { "miasto", "miasta", "miast" },
		{ "poziom", "poziomy", "poziomów" }, { "linia", "linie", "linii" }, { "wagon", "wagony", "wagonów" }, { "typ", "typy", "typów" },
		{ "pasażer", "pasażerów", "pasażerów" }, { "pracownik", "pracowników", "pracowników" },
	},
}
-- English words in s after an {n} that is a name, not a count
local VERBS = { is = true, was = true, has = true, its = true, as = true, plus = true, asks = true, wants = true, needs = true, grows = true, rises = true }
local function form(lang, n)
	local d, h = n % 10, n % 100
	if lang == "pl" then
		if n == 1 then return 1 end
	elseif d == 1 and h ~= 11 then return 1 end
	if d >= 2 and d <= 4 and not (h >= 12 and h <= 14) then return 2 end
	return 3
end

-- What to look at in s for the forms ru and pl nouns take after a number:
-- a written number with the wrong one ("5 года"), and an {n} the English
-- counts with ("{1} years"), followed by a whole word: it stays the same
-- whatever the game fills in, so the text has to be put another way
-- ("Лет: {1}") or shortened ("{1} мин."). A list of what to say
function M.pluralSlips(s, en, lang)
	local out = {}
	local nouns = COUNTED[lang]
	if not nouns then return out end
	-- (a no-break space, a thin one)
	local flat = s:gsub("\194\160", " "):gsub("\226\128\175", " ")
	for before, n, word in (" " .. flat .. " "):gmatch("([^%d])(%d+) ([\128-\255%a]+)") do
		local v = tonumber(n)
		-- a decimal's or a group's last digits, and a year as a date
		-- ("1945 года"), say nothing
		if before ~= "," and before ~= "." and not (v >= 1000 and v <= 2200) then
			local w = lower(word)
			local known, good = nil, false
			for _, x in ipairs(nouns) do
				if w == x[1] or w == x[2] or w == x[3] then
					known = known or x[form(lang, v)]
					if w == x[form(lang, v)] then good = true end
				end
			end
			if known and not good then out[#out + 1] = "\"" .. n .. " " .. word .. "\": after " .. n .. " usually \"" .. known .. "\"" end
		end
	end
	for n, word in en:gmatch("{(%d+)} (%l+)") do
		if (word:sub(-1) == "s" and not VERBS[word]) or word == "more" or word == "cargo" then
			local w, after = flat:match("{" .. n .. "} ([\128-\255%a]+)(.?)")
			if w and #codepoints(w) > 2 and after ~= "." then
				out[#out + 1] = "\"{" .. n .. "} " .. w .. "\": the word is the same for 1, 2 and 5; put it so that it need not change"
			end
		end
	end
	return out
end

-- The scale words of the languages that keep the English's figures, by
-- what they are worth; the longest first where one starts another. "=": the
-- whole word only. (billion is 10^12 in most of them)
local SCALE_WORDS = {
	en = { { "million", 1e6 }, { "billion", 1e9 }, { "trillion", 1e12 }, { "thousand", 1e3 } },
	de = { { "million", 1e6 }, { "mio", 1e6 }, { "milliard", 1e9 }, { "mrd", 1e9 }, { "billion", 1e12 }, { "tausend", 1e3 } },
	es = { { "mil millones", 1e9 }, { "millones", 1e6 }, { "millón", 1e6 }, { "billon", 1e12 }, { "billón", 1e12 }, { "=mil", 1e3 } },
	fr = { { "mille milliard", 1e12 }, { "milliard", 1e9 }, { "million", 1e6 }, { "billion", 1e12 }, { "=mille", 1e3 } },
	it = { { "mille miliard", 1e12 }, { "mila miliard", 1e12 }, { "miliard", 1e9 }, { "milion", 1e6 }, { "bilion", 1e12 }, { "=mila", 1e3 }, { "=mille", 1e3 } },
	nl = { { "miljoen", 1e6 }, { "miljard", 1e9 }, { "biljoen", 1e12 }, { "duizend", 1e3 } },
	pl = { { "milion", 1e6 }, { "mln", 1e6 }, { "miliard", 1e9 }, { "mld", 1e9 }, { "bilion", 1e12 }, { "bln", 1e12 }, { "tysi", 1e3 }, { "tys", 1e3 } },
	pt_BR = { { "milhão", 1e6 }, { "milhões", 1e6 }, { "bilhão", 1e9 }, { "bilhões", 1e9 }, { "trilhão", 1e12 }, { "trilhões", 1e12 }, { "=mil", 1e3 } },
	ru = { { "миллион", 1e6 }, { "млн", 1e6 }, { "миллиард", 1e9 }, { "млрд", 1e9 }, { "триллион", 1e12 }, { "трлн", 1e12 }, { "тысяч", 1e3 }, { "тыс", 1e3 } },
}
local SCALE_NAME = { [1e3] = "thousand", [1e6] = "million", [1e9] = "billion", [1e12] = "trillion" }

-- the scale word at position at of the lower-case s: its worth, where it ends
local function scaleWordAt(s, at, words)
	for _, x in ipairs(words) do
		local whole = x[1]:sub(1, 1) == "="
		local w = whole and x[1]:sub(2) or x[1]
		if s:sub(at, at + #w - 1) == w and not (whole and s:sub(at + #w, at + #w):find("[%a\128-\255]")) then return x[2], at + #w end
	end
	return nil
end

-- the figures of the lower-case s: { { digits without their separators,
-- the worth of the scale word after them or nil } }, and how often each
-- scale word of a million and more is in s. spaced: "1 000" is one figure
local function figuresOf(s, words, spaced)
	s = s:gsub("{%d+}", "\1"):gsub("\194\160", " "):gsub("\226\128\175", " ")
	local figures, scales = {}, {}
	local i = 1
	while true do
		local a, b = s:find("%d+", i)
		if not a then break end
		local digits, last = s:sub(a, b), b - a + 1
		while true do
			local more = s:match("^[%.,'](%d+)", b + 1)
			if not more and spaced and last <= 3 then more = s:match("^ (%d%d%d)%f[%D]", b + 1) end
			if not more then break end
			digits, last, b = digits .. more, #more, b + 1 + #more
		end
		local gap = s:match("^[ %-]?()", b + 1)
		figures[#figures + 1] = { digits, (scaleWordAt(s, gap, words)) }
		i = b + 1
	end
	i = 1
	while i <= #s do
		local f, after
		if i == 1 or not s:sub(i - 1, i - 1):find("[%a\128-\255]") then f, after = scaleWordAt(s, i, words) end
		if f and f >= 1e6 then scales[f] = (scales[f] or 0) + 1 end
		i = after or i + 1
	end
	return figures, scales
end

-- In the languages whose figures have to be the English's: a figure with
-- another scale word than the English's ("44 million" = "44 Milliarden"),
-- a scale word more or fewer, a figure whose digits are in another order
-- ("3.5" = "5,3"). A list of what to say
function M.scaleSlips(s, en, lang)
	local out = {}
	local words = SCALE_WORDS[lang]
	if not words or lang == "en" then return out end
	-- (the centuries' figures may be Roman)
	local cs, cen = withoutCenturies(s, en, lang)
	s, en = lower(cs or s), (cs and cen or en):lower()
	local function digitsOf(list)
		local t = {}
		for i, x in ipairs(list) do t[i] = x[1] end
		table.sort(t)
		return table.concat(t, " ")
	end
	local want, wantScales = figuresOf(en, SCALE_WORDS.en, false)
	local got, gotScales = figuresOf(s, words, false)
	if digitsOf(got) ~= digitsOf(want) then
		local spaced = figuresOf(s, words, true)
		if digitsOf(spaced) == digitsOf(want) then got = spaced
		elseif numbers(s) == numbers(en) then
			out[#out + 1] = "a number's figures are in another order than the English's: " .. digitsOf(got) .. " vs " .. digitsOf(want)
		end
	end
	local function lacks(a, b, who)
		for _, x in ipairs(a) do
			if x[2] then
				local ok = false
				for _, y in ipairs(b) do ok = ok or (y[1] == x[1] and y[2] == x[2]) end
				if not ok then out[#out + 1] = "\"" .. x[1] .. " " .. SCALE_NAME[x[2]] .. "\" is in " .. who .. " only: look at the scale word" return end
			end
		end
	end
	lacks(want, got, "the English")
	lacks(got, want, "the translation")
	if #out == 0 and M.hasWords(en) then -- (not "${1}M")
		for _, f in ipairs({ 1e6, 1e9, 1e12 }) do
			if (wantScales[f] or 0) ~= (gotScales[f] or 0) then
				out[#out + 1] = (gotScales[f] or 0) .. " words for " .. SCALE_NAME[f] .. ", the English has " .. (wantScales[f] or 0)
			end
		end
	end
	return out
end

-- In Chinese and Korean, whose months are numbers: a month the English
-- names more often than s has it ("In October 1973" = "1973年"). Only to
-- look at, as a name may be no month (Mr May): the line says what to write
-- and when to leave it.
-- A list of what to say
function M.monthSlips(s, en, lang)
	local out = {}
	if not MYRIAD[lang] then return out end
	local inWords = worded(en)
	local months, want = inWords.months, {}
	for m, n in pairs(inWords.maybe) do months[m] = (months[m] or 0) + n end
	for m, n in pairs(months) do want[m] = n end
	for _, x in ipairs(values(s, lang)) do
		if x.month and months[x.month] then months[x.month] = months[x.month] - 1 end
	end
	-- in characters ("十月"), the longer first ("十一月", then "一月")
	for _, m in ipairs({ 11, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }) do
		local n
		s, n = s:gsub(MONTH_CJK[m] .. "月", "|")
		if months[m] then months[m] = months[m] - n end
	end
	for m = 1, 12 do
		if (months[m] or 0) > 0 then
			out[#out + 1] = "write \"" .. MONTH_NAME[m] .. "\" as " .. m .. (lang == "ko" and "월" or "月") .. " (the English has it " .. want[m] ..
				(want[m] == 1 and " time" or " times") .. ", this text " .. want[m] - months[m] .. "); leave it only if it is part of a name there"
		end
	end
	return out
end

-- The tables of those checks from the repository at root: { fonts, same,
-- terms }; terms nil without docs/terms_i18n.md
function M.loadChecks(root)
	local function data(path)
		local chunk = assert(loadfile(root .. "/" .. path))
		return chunk()
	end
	local out = { fonts = data("tools/font_charsets.lua"), same = data("tools/locale_same.lua") }
	local f = io.open(root .. "/docs/terms_i18n.md", "rb")
	if f then
		out.terms = M.readTerms(f:read("*a"))
		f:close()
	end
	return out
end

-- Checks one language's table t against the catalogue: { errors =
-- {"..."}, warnings = {"..."}, missing = {keys}, stale = {keys}, unknown =
-- {keys the catalogue does not have: warned, never used} } (missing and
-- stale in catalogue order). Errors stop generate.lua: an entry not of the form
-- { text = "...", src = "<8 hex digits>" }, other {n} than the English,
-- other numbers than the English, another number of lines than the
-- English (lines are matched one by one: the vehicle lines, the game
-- lines), but for a setting's tooltip (M.isSettingTip). For a stale entry these are warnings: it was made from another
-- English, and it is listed as stale to be translated again anyway (a
-- changed number in the English must not stop the build). with: M.loadChecks'
-- tables for the further checks (nil: none of them): a character the
-- language's font does not have and a text left as the English are errors,
-- a glossary term not used and a Russian or Polish noun that does not suit
-- its number are warnings.
function M.check(byKey, order, lang, t, with)
	with = with or {}
	local r = { errors = {}, warnings = {}, missing = {}, stale = {}, unknown = {} }
	if type(t) ~= "table" then
		r.errors[1] = lang .. ": the file must return a table"
		return r
	end
	local function err(k, why) r.errors[#r.errors + 1] = lang .. ": " .. tostring(k) .. ": " .. why end
	for k, e in pairs(t) do
		local c = type(k) == "string" and byKey[k] or nil
		if not c then
			-- a warning, not an error: a text removed or renamed in the mod
			-- must not stop the ja / en work until eleven files are mended
			-- (the tests ask the files in the repository to have none)
			r.unknown[#r.unknown + 1] = tostring(k)
			r.warnings[#r.warnings + 1] = lang .. ": " .. tostring(k) .. ": not a key of strings.json or of the run-time texts (a typo, or a text removed since): not used"
		elseif type(e) ~= "table" or type(e.text) ~= "string" or e.text == "" then
			err(k, "{ text = \"...\", src = \"...\" } expected, with a non-empty text")
		elseif type(e.src) ~= "string" or not e.src:match("^%x%x%x%x%x%x%x%x$") then
			err(k, "src must be the 8 hex digits of the English it was made from (generate.lua --stale lists them)")
		else
			for f in pairs(e) do
				if f ~= "text" and f ~= "src" then err(k, "unknown field '" .. tostring(f) .. "'") end
			end
			local en = c.en
			local stale = e.src ~= l10n.hash(en)
			local function bad(why)
				if stale then r.warnings[#r.warnings + 1] = lang .. ": " .. k .. " (stale): " .. why else err(k, why) end
			end
			if holes(e.text) ~= holes(en) then bad("{n} differ from the English: {" .. holes(e.text) .. "} vs {" .. holes(en) .. "}") end
			if not M.sameNumbers(e.text, en, lang) then bad("numbers differ from the English: " .. numbers(e.text) .. " vs " .. numbers(en)) end
			if lineCount(e.text) ~= lineCount(en) and not M.isSettingTip(k) then bad("lines differ from the English: " .. lineCount(e.text) .. " vs " .. lineCount(en)) end
			local glyphs = M.missingGlyphs(e.text, lang, with.fonts)
			if #glyphs > 0 then bad("the game's font for " .. lang .. " does not have " .. table.concat(glyphs, ", ") .. " (drawn as \"?\")") end
			local left = with.same and not maySame(k, lang, with.same) and M.leftEnglish(e.text, en, lang, with.same.lines)
			if left then bad("still the English: \"" .. left:sub(1, 60) .. "\" (meant so: add the key to tools/locale_same.lua)") end
			local function warn(why) r.warnings[#r.warnings + 1] = lang .. ": " .. k .. ": " .. why end
			for _, x in ipairs(M.termsMissed(e.text, en, lang, with.terms)) do
				warn("\"" .. x[1] .. "\" is \"" .. table.concat(x[2], "\" / \"") .. "\" in the glossary (docs/terms_i18n.md)")
			end
			for _, x in ipairs(M.pluralSlips(e.text, en, lang)) do warn(x) end
			for _, x in ipairs(M.scaleSlips(e.text, en, lang)) do warn(x) end
			for _, x in ipairs(M.monthSlips(e.text, en, lang)) do warn(x) end
			-- the pieces joined at run time carry their own edge spaces (" and ",
			-- a leading space before a note): lost, the words run together
			local function edges(s) return (s:match("^%s*") or "") .. "|" .. (s:match("%s*$") or "") end
			if edges(e.text) ~= edges(en) then
				r.warnings[#r.warnings + 1] = lang .. ": " .. k .. ": the spaces at the start or end differ from the English"
			end
			local we = M.width(en)
			if we <= M.SHORT_WIDTH and M.width(e.text) > math.max(we * M.SHORT_FACTOR, we + 2) then
				r.warnings[#r.warnings + 1] = lang .. ": " .. k .. ": " .. M.width(e.text) .. " wide for the English's " .. we ..
					" (a short text: may be cut off in the game)"
			end
		end
	end
	for _, k in ipairs(order) do
		local e = t[k]
		local _, state = l10n.resolve(e, k, byKey[k].en)
		if state == "missing" then r.missing[#r.missing + 1] = k
		elseif state == "stale" then r.stale[#r.stale + 1] = k end
	end
	return r
end

------------------------------------------------------------------------
-- strings.json for one language
------------------------------------------------------------------------

-- the text of key in lang for strings.json: the translation (core/l10n.lua
-- resolve: a stale one only where l10n.KEEP_STALE keeps it), else the
-- English, so the game never shows the bare key
function M.textFor(t, key, en)
	local s = l10n.resolve(type(t) == "table" and t[key] or nil, key, en)
	return s or en
end

------------------------------------------------------------------------
-- the --stale list
------------------------------------------------------------------------

-- The texts lang lacks (missing and stale) as a list of { key, state,
-- en, ja, src (the hash to give the new translation), old (the stale
-- translation) } in catalogue order: what to hand a translator.
function M.todo(byKey, order, lang, t)
	local r = M.check(byKey, order, lang, t)
	local want = {}
	for _, k in ipairs(r.missing) do want[k] = "missing" end
	for _, k in ipairs(r.stale) do want[k] = "stale" end
	local out = {}
	for _, k in ipairs(order) do
		if want[k] then
			local c = byKey[k]
			local e = type(t) == "table" and t[k] or nil
			out[#out + 1] = { key = k, state = want[k], en = c.en, ja = c.ja, src = l10n.hash(c.en),
				old = want[k] == "stale" and type(e) == "table" and e.text or nil }
		end
	end
	return out
end

-- M.todo's list as JSON (str: generate.lua's JSON string writer), one
-- object a line
function M.todoJson(list, str)
	local L = {}
	for i, x in ipairs(list) do
		local parts = { '"key": ' .. str(x.key), '"state": ' .. str(x.state), '"src": ' .. str(x.src),
			'"en": ' .. str(x.en), '"ja": ' .. str(x.ja) }
		if x.old then parts[#parts + 1] = '"old": ' .. str(x.old) end
		L[#L + 1] = "  {" .. table.concat(parts, ", ") .. "}" .. (i < #list and "," or "")
	end
	return "[\n" .. table.concat(L, "\n") .. (#L > 0 and "\n" or "") .. "]\n"
end

return M
