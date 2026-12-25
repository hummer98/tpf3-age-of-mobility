-- core/l10n.lua and core/text.lua pick: TF3's 13 languages, the
-- per-language translation files, the run-time lines in a language other
-- than ja / en. The translation files here are fakes (put in
-- package.loaded), but for the run-time lines, made in the real ones too;
-- tests/core/locale_tool_test.lua checks the real files' entries.
local T = ...
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"

local PREFIX = T.registry.STRING_PREFIX
local ERA_BODY = PREFIX .. "era_and_region__s__era_europe_1900"

-- fakes: lang -> table, put where require finds them; a language not in
-- files has no translation at all ({}), whatever its real file has by now;
-- nil puts the real files back. Every call starts from nothing cached.
local function fake(files)
	for _, lang in ipairs(l10n.LANGS) do package.loaded[l10n.modulePath(lang)] = files and (files[lang] or {}) or nil end
	l10n.reset()
end

-- runs fn with the fakes and takes them away even when it fails
local function withLocales(files, fn)
	fake(files)
	local saved = _G._
	_G._ = nil
	local ok, err = pcall(fn)
	_G._ = saved
	fake(nil)
	if not ok then error(err, 0) end
end

local function entry(s, en) return { text = s, src = l10n.hash(en) } end

------------------------------------------------------------------------
-- the language codes
------------------------------------------------------------------------

T.test("normalize: TF3's 13 codes as the game names them, whatever the case or form", function()
	T.eq(#l10n.LANGS, 13)
	for _, l in ipairs(l10n.LANGS) do
		T.eq(l10n.normalize(l), l)
		T.eq(l10n.normalize(l:upper()), l, l .. " upper")
		T.eq(l10n.normalize(l:lower()), l, l .. " lower")
		T.eq(l10n.normalize((l:gsub("_", "-"))), l, l .. " with -")
	end
	local cases = {
		ja_JP = "ja", ["ja-JP"] = "ja", JA = "ja", en_US = "en", ["de-AT"] = "de", de_CH = "de", fr_CA = "fr",
		ko_KR = "ko", ru_RU = "ru", pt = "pt_BR", pt_PT = "pt_BR", ["pt-br"] = "pt_BR",
		zh = "zh_CN", ["zh-Hans"] = "zh_CN", zh_SG = "zh_CN", zh_HK = "zh_TW", ["zh-Hant"] = "zh_TW", ["zh-hant-tw"] = "zh_TW",
		[" de "] = "de",
	}
	for code, want in pairs(cases) do T.eq(l10n.normalize(code), want, code) end
end)

T.test("normalize: a language TF3 does not have, and no code at all, are en", function()
	for _, code in ipairs({ "xx", "eo", "sv_SE", "", "_", "-", "123", "c" }) do T.eq(l10n.normalize(code), "en", code) end
	T.eq(l10n.normalize(nil), "en")
	T.eq(l10n.normalize(5), "en")
	T.eq(l10n.normalize({}), "en")
	T.eq(l10n.normalize(T.mock.userdata and T.mock.userdata() or newproxy and newproxy() or {}), "en", "userdata")
end)

T.test("language: the profile's code normalized (pt-BR, zh_TW), en without one", function()
	local saved = _G.app
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "pt-BR" } end } end }
	T.eq(text.language(), "pt_BR")
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "zh_TW" } end } end }
	T.eq(text.language(), "zh_TW")
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = 12 } end } end }
	T.eq(text.language(), "en", "not a string")
	_G.app = saved
end)

T.test("hasCjkFont: as the game's fonts are (tools/font_charsets.lua), for every language", function()
	local fonts = dofile(T.root .. "/tools/font_charsets.lua")
	for _, l in ipairs(l10n.LANGS) do T.eq(l10n.hasCjkFont(l), fonts.langs[l]:find("cjk", 1, true) ~= nil, l) end
	T.eq(l10n.hasCjkFont(nil), false, "no language: en")
end)

T.test("langsOf: ja and en always, the asked language when it is another of TF3's", function()
	T.eq(table.concat(l10n.langsOf(nil), ","), "ja,en")
	T.eq(table.concat(l10n.langsOf("ja"), ","), "ja,en")
	T.eq(table.concat(l10n.langsOf("en"), ","), "ja,en")
	T.eq(table.concat(l10n.langsOf("xx"), ","), "ja,en")
	T.eq(table.concat(l10n.langsOf("de"), ","), "ja,en,de")
	T.eq(table.concat(l10n.langsOf("zh_CN"), ","), "ja,en,zh_CN")
end)

------------------------------------------------------------------------
-- staleness and the fallback order
------------------------------------------------------------------------

T.test("hash: 8 hex digits, the same for the same text, another for another", function()
	T.truthy(l10n.hash("Off"):match("^%x%x%x%x%x%x%x%x$"))
	T.eq(l10n.hash("Off"), l10n.hash("Off"))
	T.truthy(l10n.hash("Off") ~= l10n.hash("Off "))
	T.truthy(l10n.hash("") ~= l10n.hash("a"))
	T.eq(l10n.hash(nil), l10n.hash("nil"), "never raises")
end)

T.test("resolve: ok, missing, stale shown in English, stale era body kept (the one setting)", function()
	T.eq(select(2, l10n.resolve(nil, "k", "Off")), "missing")
	T.eq(select(2, l10n.resolve({}, "k", "Off")), "missing")
	T.eq(select(2, l10n.resolve({ text = "" , src = l10n.hash("Off") }, "k", "Off")), "missing")
	T.eq(select(2, l10n.resolve("Aus", "k", "Off")), "missing")
	local s, st = l10n.resolve(entry("Aus", "Off"), "k", "Off")
	T.eq(s, "Aus"); T.eq(st, "ok")
	s, st = l10n.resolve(entry("Aus", "Off"), "k", "Off now")
	T.eq(s, nil); T.eq(st, "stale")
	T.truthy(l10n.keepsStale(ERA_BODY))
	T.truthy(not l10n.keepsStale(ERA_BODY .. "_title"), "the title is a short text")
	T.truthy(l10n.keepsStale(PREFIX .. "era_and_region__r__era_europe_1900_systems"), "a decade's written lines, as its body")
	T.truthy(not l10n.keepsStale(PREFIX .. "era_and_region__r__exp_start"), "the run-time pieces are short texts")
	T.truthy(not l10n.keepsStale(nil))
	s, st = l10n.resolve(entry("Alt", "old"), ERA_BODY, "new")
	T.eq(s, "Alt"); T.eq(st, "stale")
	-- the setting is one list: emptied, the body goes back to English too
	local saved = l10n.KEEP_STALE
	l10n.KEEP_STALE = {}
	T.eq(l10n.resolve(entry("Alt", "old"), ERA_BODY, "new"), nil)
	l10n.KEEP_STALE = saved
end)

T.test("pick: translation file, then the table's language, then en; never raises", function()
	local t = { ja = "題", en = "Title", fr = "Titre (table)" }
	withLocales({ de = { k = entry("Titel", "Title") }, fr = {} }, function()
		T.eq(text.pick(t, "de", "k"), "Titel", "the file")
		T.eq(text.pick(t, "fr", "k"), "Titre (table)", "no entry: the table's own")
		T.eq(text.pick(t, "es", "k"), "Title", "neither: en")
		T.eq(text.pick(t, "de", nil), "Title", "no key: no file")
		T.eq(text.pick(t, "ja", "k"), "題")
		T.eq(text.pick(t, "en", "k"), "Title")
		T.eq(text.pick(t, "xx", "k"), "Title", "an unknown language reads en")
		T.eq(text.pick(t, nil, "k"), "Title")
		T.eq(text.pick({ ja = "題", en = "Title now" }, "de", "k"), "Title now", "stale short text: English")
		T.eq(text.pick("plain", "de", "k"), "plain")
		T.eq(text.pick(nil, "de", "k"), "")
		T.eq(text.pick({}, "de", "k"), "")
		T.eq(text.pick({ ja = "だけ" }, "de", "k"), "", "no en")
		local cyc = { ja = "題", en = "Title" }
		cyc.self = cyc
		T.eq(text.pick(cyc, "de", "k"), "Titel", "a table pointing at itself")
		T.eq(text.pick(newproxy and newproxy() or io.stdout, "de", "k"), "", "userdata")
	end)
end)

T.test("pick: a broken or missing translation file is an empty language", function()
	withLocales({}, function()
		package.loaded[l10n.modulePath("de")] = nil
		T.eq(text.pick({ ja = "題", en = "Title" }, "de", "k"), "Title", "the real file: no such key")
		l10n.reset()
		package.loaded[l10n.modulePath("de")] = "not a table"
		T.eq(text.pick({ ja = "題", en = "Title" }, "de", "k"), "Title")
		l10n.reset()
		package.loaded[l10n.modulePath("de")] = { k = "a string, not an entry", j = { text = 5 } }
		T.eq(text.pick({ ja = "題", en = "Title" }, "de", "k"), "Title")
		T.eq(text.pick({ ja = "題", en = "Title" }, "de", "j"), "Title")
		T.eq(#l10n.load("ja"), 0, "no file for a source language")
		T.eq(next(l10n.load("xx")), nil)
		T.eq(l10n.load("de", function() error("cannot read") end).k, "a string, not an entry", "cached: read once a state")
		l10n.reset()
		T.eq(next(l10n.load("de", function() error("cannot read") end)), nil, "a require that raises")
	end)
end)

T.test("get: _ first, then the translation file under the strings.json key, then the table", function()
	local key = T.registry.stringKey("a", "title")
	withLocales({ de = { [key] = entry("Titel", "Title") } }, function()
		T.eq(text.get("a", "title", { ja = "題", en = "Title" }, "de"), "Titel")
		T.eq(text.get("a", "title", { ja = "題", en = "Title" }, "fr"), "Title")
		_G._ = function(k) return k == key and "von _" or k end
		T.eq(text.get("a", "title", { ja = "題", en = "Title" }, "de"), "von _")
		_G._ = nil
	end)
end)

T.test("punct: ja and Chinese full-width, the others Latin, a file may set its own", function()
	-- the marks of a language whose file sets none
	withLocales({}, function()
		for _, lang in ipairs(l10n.LANGS) do
			local cjk = lang == "ja" or lang == "zh_CN" or lang == "zh_TW"
			T.eq(l10n.punct(lang, "colon"), cjk and "： " or ": ", lang .. " colon")
			T.eq(l10n.punct(lang, "list"), cjk and "、" or ", ", lang .. " list")
		end
		T.eq(l10n.punct("de", "nothing"), "")
	end)
	-- the real files: ja and en never change, the others give some mark
	withLocales(nil, function()
		T.eq(l10n.punct("ja", "colon"), "： "); T.eq(l10n.punct("ja", "list"), "、")
		T.eq(l10n.punct("en", "colon"), ": "); T.eq(l10n.punct("en", "list"), ", ")
		for _, lang in ipairs(l10n.LANGS) do
			for name in pairs(l10n.PUNCT) do T.truthy(l10n.punct(lang, name):find("%S"), lang .. " " .. name) end
		end
	end)
	T.truthy(l10n.isCjk("zh_CN") and not l10n.isCjk("ko") and not l10n.isCjk(nil))
	withLocales({ fr = { [l10n.punctKey("colon")] = entry(" : ", ": ") } }, function()
		T.eq(text.punct("fr", "colon"), " : ")
		T.eq(text.punct("xx", "colon"), ": ")
	end)
end)

------------------------------------------------------------------------
-- the run-time lines in another language
------------------------------------------------------------------------

local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local SHOW = { speeds = true, emissions = true, sensitivity = true, controls = true, boosts = true,
	cleanMaintenance = true, cleanDepot = true, express = 1.2, expressFirst = true, subsidy = 1, inflation = 3 }
local REGIONS = { "europe", "north_america", "japan", "nowhere" }

-- fn(where, lang, lines, plain) for the lines of every region, decade and
-- language, plain being the same made without a language. ja and en are
-- the plain ones and the count is the ja's, whatever the files have
local function eachLines(fn)
	for _, r in ipairs(REGIONS) do
		for d = 1900, 2030, 10 do
			local plain = texts.runtimeLines(r, d, SHOW)
			for _, lang in ipairs(l10n.LANGS) do
				local l = texts.runtimeLines(r, d, SHOW, lang)
				local where = r .. d .. " " .. lang
				if not l10n.SOURCE[lang] then T.eq(plain[lang], nil, "no extra language unasked") end
				T.eq(table.concat(l.ja, "\n"), table.concat(plain.ja, "\n"), where .. ": ja")
				T.eq(table.concat(l.en, "\n"), table.concat(plain.en, "\n"), where .. ": en")
				T.eq(#l[lang], #plain.ja, where .. " lines")
				fn(where, lang, l[lang], plain)
			end
		end
	end
end

-- s without its figures (digits, their marks, the space before a %)
local function words(s) return (s:gsub("\194\160", ""):gsub("[%d%.,]", "")) end

T.test("run-time lines, no translation: ja and en exactly as without a language; the others the English, line for line", function()
	local L = dofile(T.root .. "/tools/locale.lua")
	withLocales({}, function()
		eachLines(function(where, lang, lines, plain)
			if not l10n.SOURCE[lang] and not l10n.isCjk(lang) then
				-- untranslated: the English, line for line, in the same order
				-- (the figures the code makes in lang's way: core/number.lua)
				for i, s in ipairs(lines) do
					T.eq(words(s), words(plain.en[i]), where)
					T.truthy(L.sameNumbers(s, plain.en[i], lang), where .. ": " .. s)
				end
				if lang == "ko" then T.eq(table.concat(lines, "\n"), table.concat(plain.en, "\n"), where) end
			end
		end)
	end)
end)

T.test("run-time lines, the real files: ja and en as without a language; every language the same lines in the same order", function()
	local L = dofile(T.root .. "/tools/locale.lua")
	withLocales(nil, function()
		eachLines(function(where, lang, lines, plain)
			for i, s in ipairs(lines) do
				-- the words are the translator's; the numbers (a year, km/h, %)
				-- tell which line it is
				if not l10n.SOURCE[lang] then
					T.truthy(L.sameNumbers(s, plain.en[i], lang), where .. " line " .. i .. ": " .. s .. " ~= " .. plain.en[i])
				end
				T.truthy(s:find("%S") and not s:find("{%d}"), where .. " line " .. i .. ": " .. s)
			end
		end)
	end)
end)

T.test("run-time lines: a translation shows; Chinese takes the ja marks and sentences", function()
	-- between towns: the only class the lines state (D-20261126-04)
	local why = texts.expected.reasons.europe[1900].intercity
	local wk = text.runtimeKey("era_and_region", "exp_why_europe_1900_intercity")
	local lk = text.runtimeKey("era_and_region", "exp_label_intercity")
	withLocales({
		de = { [wk] = entry("Zu Fuss.", why.en), [lk] = entry("Erwartet zwischen Städten", texts.expected.label.intercity.en) },
		zh_CN = { [wk] = entry("步行。 马车。", why.en) },
	}, function()
		local de = texts.expectedLines("europe", 1900, "de")
		T.truthy(de.de[1]:find("^Erwartet zwischen Städten .-km/h: Zu Fuss%.$"), de.de[1])
		local zh = texts.expectedLines("europe", 1900, "zh_CN")
		T.truthy(zh.zh_CN[1]:find("km/h： 步行。马车。", 1, true), zh.zh_CN[1])
		T.eq(#zh.zh_CN, #zh.ja)
		-- a stale reason: the English again (a short text)
		l10n.reset()
		package.loaded[l10n.modulePath("de")] = { [wk] = entry("Zu Fuss.", "an older English") }
		T.truthy(texts.expectedLines("europe", 1900, "de").de[1]:find(why.en, 1, true))
	end)
end)

T.test("run-time lines: templates fill in any language (express, subsidy, inflation, price levels)", function()
	local ef = require "hummer_age_of_mobility::/features/express_fare/model.lua"
	local rates = require "hummer_age_of_mobility::/features/transit_subsidy/rates.lua"
	local pi = require "hummer_age_of_mobility::/core/price_index.lua"
	local lineKey = text.runtimeKey("express_fare", "era_line")
	local lvlKey = text.runtimeKey("core", "price_level")
	withLocales({ de = {
		[lineKey] = entry("Schwelle {1}{2}km/h, {3}, {4}km/h, {5}. {6}", ef.ERA_TEXT.line.en),
		[lvlKey] = entry("\"{1}\" (Preise {2}, Löhne {3})", pi.TEXT.level.en),
	} }, function()
		local l = ef.eraLines("europe", 1930, true, "de")
		T.truthy(l.de[1]:find("^Schwelle %d+km/h, %+%d+\194\160%%, %d+km/h, %+%d+\194\160%%%. "), l.de[1])
		T.eq(l.en[1], ef.eraLines("europe", 1930, true).en[1])
		T.eq(pi.levelText(3, "de"), "\"Normal\" (Preise 1,5\194\160%, Löhne 2,5\194\160%)")
		T.eq(pi.levelText(3, "fr"), "\"Normal\" (prices 1,5\194\160% a year, wages 2,5\194\160% a year)", "no translation: the English, the figures French")
		T.eq(pi.levelText(3, "ko"), pi.levelText(3, "en"))
		local s = rates.lines("europe", 1970, 1, "de")
		T.eq((s.de[1]:gsub("\194\160%%", "%%")), s.en[1], "no translation: the English line, the figures German")
		-- the subsidy's percents, a whole one and one with a fraction
		local fig = rates.lines("europe", 1970, 0.75, "de").de[1]:match("%d.*%%")
		T.eq(rates.lines("europe", 1970, 0.75, "nl").nl[1]:match("%d.*%%"), (fig:gsub("\194\160", "")))
		T.eq(rates.lines("europe", 1970, 0.75, "en").en[1]:match("%d.*%%"), (fig:gsub(",", "."):gsub("\194\160", "")))
		T.truthy(fig:find("%d,%d"), fig)
		T.eq(#rates.lines("europe", 1900, 1, "de").de, 0, "no change: no line in any language")
	end)
end)

T.test("decadeText: the written systems lines translated as one text, kept only line for line", function()
	-- (no decade has written systems lines today: all are made at run
	-- time; two put in for the test)
	local t = texts.decades.europe[1900]
	local imp = t.impacts
	local saved = imp.systems
	imp.systems = { ja = { "一の行", "二の行" }, en = { "Line one", "Line two" } }
	local ok, e = pcall(function()
		local en = table.concat(t.impacts.systems.en, "\n")
		local key = text.runtimeKey("era_and_region", "era_europe_1900_systems")
		local n = #t.impacts.systems.en
		T.truthy(n >= 1)
		local good = {}
		for i = 1, n do good[i] = "Zeile " .. i end
		-- numbers must match the English in a real file; the fake is not checked
		withLocales({ de = { [key] = entry(table.concat(good, "\n"), en) } }, function()
			local d = texts.decadeText("europe", 1900, SHOW, "de")
			T.eq(d.impacts.systems.de[1], "Zeile 1")
			T.eq(#d.impacts.systems.de, #d.impacts.systems.ja)
			T.eq(texts.joinLines(d.impacts.systems).de:sub(1, 7), "Zeile 1")
			local plain = texts.decadeText("europe", 1900, SHOW)
			T.eq(table.concat(d.impacts.systems.ja, "\n"), table.concat(plain.impacts.systems.ja, "\n"))
			T.eq(plain.impacts.systems.de, nil)
			l10n.reset()
			package.loaded[l10n.modulePath("de")] = { [key] = entry("eine Zeile zu viel\n" .. table.concat(good, "\n"), en) }
			T.eq(texts.decadeText("europe", 1900, SHOW, "de").impacts.systems.de[1], t.impacts.systems.en[1], "lines differ: English")
		end)
	end)
	imp.systems = saved
	if not ok then error(e, 0) end
end)

T.test("view: sale-end lines in any language, one row a name, in the same order", function()
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local src = { "1950年: 販売終了 — 甲、乙" }
	local meta = { [src[1]] = { year = 1950, ends = {
		{ ja = "甲", en = "A", files = { "a.mdl" } }, { ja = "乙", en = "B", files = { "b.mdl" } } } } }
	local look = function(f) return true, f == "a.mdl" and 1950 or 1960 end
	local rowKey = text.runtimeKey("aom_window", "ended_row")
	withLocales({ de = { [rowKey] = entry("{1} – {2}", view.ENDED.row.en) } }, function()
		local models = { meta = meta, look = look }
		local de = view.vehicleRows(src, { "1950: off sale — A, B" }, "de", models)
		T.eq(#de.ended, 1, "B no longer ends in 1950")
		T.eq(de.ended[1].text, "1950 – A")
		local ja = view.vehicleRows(src, src, "ja", models)
		T.eq(ja.ended[1].text, "1950年: 甲")
		T.eq(view.vehicleLines(src, src, "ja", models)[1], "1950年: 販売終了 — 甲")
		T.eq(view.vehicleLines(src, { "1950: off sale — A, B" }, "fr", models)[1], "1950: off sale — A")
		T.eq(view.vehicleLines(src, { "x", "y" }, "de", models)[2], "y", "not line for line: as it is")
	end)
end)

