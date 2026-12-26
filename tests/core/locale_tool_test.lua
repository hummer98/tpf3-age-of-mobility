-- tools/locale.lua and generate.lua's languages: the catalogue of
-- translatable texts, strings.json's 13 blocks, the checks of the
-- translation files (fakes here, and the real ones), --stale.
local T = ...
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local G = dofile(T.root .. "/tools/generate.lua")
local L = dofile(T.root .. "/tools/locale.lua")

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

local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local SHOW = { speeds = true, emissions = true, sensitivity = true, controls = true, boosts = true,
	cleanMaintenance = true, cleanDepot = true, express = 1.2, expressFirst = true, subsidy = 1, inflation = 3 }
local REGIONS = { "europe", "north_america", "japan", "nowhere" }

-- every run-time key a builder asks for while making the lines and the
-- window in lang
local function askedKeys(lang, fn)
	local asked = {}
	local real = l10n.lookup
	l10n.lookup = function(l, k, en)
		if l == lang then asked[k] = true end
		return real(l, k, en)
	end
	local ok, err = pcall(fn)
	l10n.lookup = real
	if not ok then error(err, 0) end
	return asked
end

T.test("run-time lines: every key they read is in the catalogue of translatable texts", function()
	local r = T.registry.loadIndex()
	T.eq(#r.errors, 0)
	local byKey = L.catalog(G.rows(r.list, "en"), G.rows(r.list, "ja"), r.list)
	withLocales({}, function()
		local asked = askedKeys("de", function()
			for _, reg in ipairs(REGIONS) do
				for d = 1900, 2030, 10 do
					texts.runtimeLines(reg, d, SHOW, "de")
					texts.decadeText(reg, d, SHOW, "de")
				end
			end
			for lvl = 0, 6 do texts.inflationLines(lvl, "de") end
			require("hummer_age_of_mobility::/core/price_index.lua").levelsText("de")
			require("hummer_age_of_mobility::/core/restart_notice.script.lua").build({ load = "a", core = "b" }, "de")
		end)
		-- the keys made outside the builders: the AoM window's setting names
		-- and values (aom_window.lua optionLabel, view.lua features list),
		-- the level tables (view.lua stepTable), the inflation levels' names
		-- (price_index.lua levelText), the events
		-- (a hidden feature has no settings to name: tools/generate.lua)
		for _, f in ipairs(r.list) do if not f.hidden then
			asked[text.paramNameKey(f.id)] = true
			for _, p in ipairs(f.params or {}) do
				asked[text.paramNameKey(f.id, p.key)] = true
				for j in ipairs(p.values) do asked[text.paramValueKey(f.id, p.key, j)] = true end
			end
		end end
		for _, kind in ipairs({ "pollution", "boost" }) do
			local m = require("hummer_age_of_mobility::/features/industry_upgrades/" .. kind .. ".lua")
			for i in ipairs(m.STEPS) do asked[texts.stepNameKey(kind, i)] = true end
		end
		for i in ipairs(require("hummer_age_of_mobility::/core/price_index.lua").LEVELS) do
			asked[text.runtimeKey("core", "price_level_name_" .. i)] = true
		end
		local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
		for k in pairs(askedKeys("de", function()
			for _, ev in ipairs(events.ORDER) do events.popup({ event = ev, lang = "de", ui = function(x) return x end }) end
			local extras = require "hummer_age_of_mobility::/features/aom_window/extras.lua"
			local function none() return nil end
			for _, ev in ipairs(extras.ORDER) do
				extras.popup({ event = ev, lang = "de", company = { marks = {} }, test = {}, ui = function(x) return x end, tierName = none, nameOf = none, pictureOf = none, dateText = none })
			end
		end)) do asked[k] = true end
		local n = 0
		for k in pairs(asked) do
			n = n + 1
			T.truthy(byKey[k], "asked but not in the catalogue: " .. k)
		end
		T.truthy(n > 100, "the builders went through the translation file: " .. n)
	end)
end)

------------------------------------------------------------------------
-- strings.json and the checks of the files
------------------------------------------------------------------------

local FS = {
	{ id = "notes", name = { ja = "注記", en = "Notes" }, description = { ja = "説明", en = "Explains things" },
		strings = { title = { ja = "題", en = "Title" }, body = { ja = "本文 {1}", en = "Body {1} in 1900" } },
		runtimeStrings = { line = { ja = "行", en = "Line" } } },
}
local K_TITLE, K_BODY = T.registry.stringKey("notes", "title"), T.registry.stringKey("notes", "body")

local function blocks(sj)
	local out = {}
	for lang, body in sj:gmatch('\n\t"([%a_]+)": {\n(.-)\n\t}') do out[lang] = body end
	return out
end

T.test("strings.json: 13 blocks, en and ja as before, the others translated or English", function()
	local none = blocks(G.stringsJson(FS, {}))
	local sj = G.stringsJson(FS, { de = { [K_TITLE] = entry("Titel", "Title"), [K_BODY] = entry("Text {1}", "an older English") } })
	local b = blocks(sj)
	local n = 0
	for _, l in ipairs(l10n.LANGS) do
		T.truthy(b[l], "block " .. l)
		n = n + 1
	end
	T.eq(n, 13)
	T.eq(b.en, none.en, "a translation never changes en")
	T.eq(b.ja, none.ja, "nor ja")
	T.truthy(sj:find('"en": {', 1, true) < sj:find('"ja": {', 1, true) and sj:find('"ja": {', 1, true) < sj:find('"de": {', 1, true), "en, ja first")
	T.truthy(b.de:find('"' .. K_TITLE .. '": "Titel"', 1, true))
	T.truthy(b.de:find('"' .. K_BODY .. '": "Body {1} in 1900"', 1, true), "stale short text: English")
	T.eq(b.fr, b.en, "no translation at all: the English")
	local _, keysEn = b.en:gsub('\n', "")
	local _, keysDe = b.de:gsub('\n', "")
	T.eq(keysDe, keysEn, "every key in every block")
	T.eq(b.de:find("__r__", 1, true), nil, "the run-time texts stay out of strings.json")
	-- the era body keeps a stale translation
	local era = { { id = "era_and_region", name = { ja = "時代", en = "Era" },
		strings = { era_europe_1900 = { ja = "本文", en = "Body now" } } } }
	T.truthy(blocks(G.stringsJson(era, { de = { [ERA_BODY] = entry("Alter Text", "Body before") } })).de:find('"Alter Text"', 1, true))
end)

local function catalogOf(fs)
	return L.catalog(G.rows(fs, "en"), G.rows(fs, "ja"), fs)
end

T.test("check: keys of strings.json or the run-time texts only; {n}, numbers and lines as the English", function()
	local byKey, order = catalogOf(FS)
	T.eq(byKey[K_BODY].kind, "strings")
	T.eq(byKey[T.registry.runtimeKey("notes", "line")].kind, "runtime")
	T.truthy(byKey[T.registry.runtimeKey("core", "restart_title")], "the core's run-time texts")
	T.truthy(byKey[l10n.punctKey("colon")], "the joining marks")
	local good = L.check(byKey, order, "de", { [K_BODY] = entry("Text {1} von 1900", "Body {1} in 1900") })
	T.eq(#good.errors, 0, table.concat(good.errors, "; "))
	T.eq(#good.missing, #order - 1)
	local function errs(t)
		local r = L.check(byKey, order, "de", t)
		return #r.errors, table.concat(r.errors, "; ")
	end
	local unk = L.check(byKey, order, "de", { nokey = entry("x", "x") })
	T.eq(#unk.errors, 0, "a key nobody has: not an error (a text removed must not stop the build)")
	T.eq(unk.unknown[1], "nokey")
	T.eq(#unk.warnings, 1)
	T.eq(L.textFor({ nokey = entry("x", "x") }, K_TITLE, "Title"), "Title")
	T.eq(errs({ [K_BODY] = entry("Text {2} 1900", "Body {1} in 1900") }), 1, "other {n}")
	T.eq(errs({ [K_BODY] = entry("Text {1} {1} 1900", "Body {1} in 1900") }), 1, "{1} twice")
	T.eq(errs({ [K_BODY] = entry("Text {1} 1901", "Body {1} in 1900") }), 1, "another number")
	T.eq(errs({ [K_BODY] = entry("Text {1}\n1900", "Body {1} in 1900") }), 1, "another line")
	T.eq(errs({ [K_BODY] = { text = "Text {1} 1900", src = "nothex!!" } }), 1, "src not a hash")
	T.eq(errs({ [K_BODY] = { text = "Text {1} 1900" } }), 1, "no src")
	T.eq(errs({ [K_BODY] = { text = "", src = l10n.hash("x") } }), 1, "empty")
	T.eq(errs({ [K_BODY] = "Text" }), 1, "not an entry")
	T.eq(errs({ [K_BODY] = { text = "Text {1} 1900", src = l10n.hash("Body {1} in 1900"), note = "x" } }), 1, "unknown field")
	T.eq(#L.check(byKey, order, "de", { [1] = entry("x", "x") }).unknown, 1, "a number key")
	T.eq(#L.check(byKey, order, "de", "not a table").errors, 1)
	-- a stale entry: told, its mismatches are warnings (the English moved)
	local st = L.check(byKey, order, "de", { [K_BODY] = entry("Text {1} 1899", "Body {1} in 1899") })
	T.eq(#st.errors, 0)
	T.eq(#st.stale, 1)
	T.truthy(#st.warnings >= 1)
	-- the numbers may be written the language's way
	T.eq(L.numbers("1,5 % von 1.000"), L.numbers("1.5% of 1,000"))
	T.eq(L.holes("{2}a{1}{1}"), "1,1,2")
end)

T.test("check: spaces at the edges as the English (joined pieces), else a warning", function()
	local byKey, order = catalogOf(FS)
	T.eq(#L.check(byKey, order, "de", { [K_TITLE] = entry(" Titel", "Title") }).warnings, 1)
	T.eq(#L.check(byKey, order, "de", { [K_TITLE] = entry("Titel ", "Title") }).warnings, 1)
	T.eq(#L.check(byKey, order, "de", { [K_TITLE] = entry("Titel", "Title") }).warnings, 0)
end)

T.test("check: a short text much wider than its English is a warning, not an error", function()
	local byKey, order = catalogOf(FS)
	local r = L.check(byKey, order, "de", { [K_TITLE] = entry("Ein sehr langer Titel", "Title") })
	T.eq(#r.errors, 0)
	T.eq(#r.warnings, 1, "21 for 5")
	T.eq(#L.check(byKey, order, "de", { [K_TITLE] = entry("Titel", "Title") }).warnings, 0)
	T.eq(#L.check(byKey, order, "zh_CN", { [K_TITLE] = entry("标题标题标题", "Title") }).warnings, 1, "CJK counts double")
	T.eq(L.width("ab"), 2); T.eq(L.width("題"), 2); T.eq(L.width("é"), 1)
end)

T.test("the real translation files: readable, no error, only known keys", function()
	local r = T.registry.loadIndex()
	local locales, readErrors = G.locales(T.root)
	T.eq(#readErrors, 0, table.concat(readErrors, "; "))
	local _, _, checks = G.checkLocales(r.list, locales)
	local warnings = 0
	for _, lang in ipairs(L.targets()) do
		T.truthy(checks[lang], lang)
		T.eq(#checks[lang].errors, 0, table.concat(checks[lang].errors, "; "))
		T.eq(#checks[lang].unknown, 0, lang .. ": keys the mod does not have: " .. table.concat(checks[lang].unknown, ", "))
		warnings = warnings + #checks[lang].warnings
	end
	if warnings > 0 then print("NOTE translation warnings (luajit tools/generate.lua shows them): " .. warnings) end
	T.eq(#L.targets(), 11)
end)

T.test("readFile: a file is data (no globals), a missing one empty, a broken one an error", function()
	local dir = T.tempDir("aom_l10n_test")
	-- the folder goes even when a check fails
	local ok, err = pcall(function()
		os.execute('mkdir -p "' .. dir .. '/content/translations"')
		local function put(lang, s)
			local f = assert(io.open(dir .. "/content/translations/" .. lang .. ".lua", "wb")); f:write(s); f:close()
		end
		T.eq(next(L.readFile(dir, "de")), nil, "missing")
		put("de", 'return { k = { text = "x", src = "00000000" } }')
		T.eq(L.readFile(dir, "de").k.text, "x")
		put("de", "return os.exit(3)")
		T.eq(L.readFile(dir, "de"), nil, "no globals in a translation file")
		put("de", "return {")
		T.eq(L.readFile(dir, "de"), nil)
		put("de", "return 5")
		T.eq(L.readFile(dir, "de"), nil)
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(err, 0) end
end)

T.test("--stale: one line per language; --json the texts to translate with their src", function()
	local p = io.popen('cd "' .. T.root .. '" && luajit tools/generate.lua --stale 2>&1; echo "rc=$?"')
	local out = p:read("*a")
	p:close()
	T.truthy(out:find("rc=0", 1, true), out)
	for _, lang in ipairs(L.targets()) do T.truthy(out:find("\n?" .. lang .. ": %d+ of %d+ translated, %d+ missing, %d+ stale"), lang .. "\n" .. out) end
	local dir = T.tempDir("aom_l10n_test")
	-- the folder goes even when a check fails
	local ok, err = pcall(function()
		-- in a checkout (links to this one) whose German has nothing yet:
		-- the real file may have nothing left to translate
		os.execute('root="$(cd "' .. T.root .. '" && pwd)" && cd "' .. dir .. '" && mkdir -p repo/content/translations'
			.. ' && for f in "$root"/*; do [ "${f##*/}" = content ] || ln -s "$f" repo/; done'
			.. ' && for f in "$root"/content/*; do [ "${f##*/}" = translations ] || ln -s "$f" repo/content/; done')
		local de = assert(io.open(dir .. "/repo/content/translations/de.lua", "wb"))
		de:write("return {}\n")
		de:close()
		p = io.popen('cd "' .. dir .. '/repo" && luajit tools/generate.lua --stale --json "' .. dir .. '" de 2>&1; echo "rc=$?"')
		out = p:read("*a")
		p:close()
		T.truthy(out:find("rc=0", 1, true), out)
		T.truthy(out:find("de: 0 of %d+ translated"), out)
		T.eq(out:find("\nfr:", 1, true), nil, "only the language named")
		local f = io.open(dir .. "/de.json", "rb")
		T.truthy(f, "de.json written")
		local json = f:read("*a")
		f:close()
		T.truthy(json:find('"key": "hummer_age_of_mobility_', 1, true))
		T.truthy(json:find('"src": "%x%x%x%x%x%x%x%x", "en": ".-", "ja": "'))
		local py = io.popen("command -v python3 2>/dev/null"):read("*l")
		if py and py ~= "" then
			local ok = os.execute(py .. ' -I -c "import json,sys; d=json.load(open(sys.argv[1], encoding=\'utf-8\')); assert d and all(set(x) >= {\'key\',\'src\',\'en\',\'ja\',\'state\'} for x in d)" "' .. dir .. '/de.json"')
			T.truthy(ok == 0 or ok == true, "json.load")
		end
		p = io.popen('cd "' .. T.root .. '" && luajit tools/generate.lua --stale xx 2>&1; echo "rc=$?"')
		out = p:read("*a")
		p:close()
		T.truthy(out:find("rc=2", 1, true), "an unknown language: " .. out)
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(err, 0) end
end)

T.test("todo: missing and stale with the hash to give the new translation and the old text", function()
	local byKey, order = catalogOf(FS)
	local list = L.todo(byKey, order, "de", { [K_TITLE] = entry("Titel", "Title"), [K_BODY] = entry("Alt {1} 1900", "older") })
	local seen = {}
	for _, x in ipairs(list) do seen[x.key] = x end
	T.eq(seen[K_TITLE], nil, "translated: not listed")
	T.eq(seen[K_BODY].state, "stale")
	T.eq(seen[K_BODY].old, "Alt {1} 1900")
	T.eq(seen[K_BODY].src, l10n.hash("Body {1} in 1900"))
	T.eq(seen[K_BODY].ja, "本文 {1}")
	T.eq(#list, #order - 1)
	T.truthy(L.todoJson({}, G.str) == "[\n]\n")
end)

T.test("registry: other languages may be in a text table; empty or not a string is refused", function()
	local function errs(f) return T.registry.validate(f, f.id) end
	local base = function(extra)
		local f = { id = "x", name = { ja = "名", en = "Name", de = "Name (de)" }, params = { { key = "k", name = { ja = "k", en = "k" },
			values = { { value = 1, ja = "一", en = "one", fr = "un" } } } } }
		for k, v in pairs(extra or {}) do f[k] = v end
		return f
	end
	T.eq(#errs(base()), 0, table.concat(errs(base()), "; "))
	local f = base(); f.name.de = ""
	T.eq(#errs(f), 1)
	f = base(); f.params[1].values[1].it = 5
	T.eq(#errs(f), 1)
	f = base(); f.params[1].values[1].xx = "?"
	T.eq(#errs(f), 1, "not a language: unknown field")
	T.eq(#errs(base({ runtimeStrings = { line = { ja = "行", en = "Line" } } })), 0)
	T.eq(#errs(base({ runtimeStrings = { line = { ja = "行" } } })), 1, "runtime texts need ja and en")
	T.eq(#errs(base({ runtimeStrings = { Bad = { ja = "行", en = "Line" } } })), 1)
	T.eq(T.registry.runtimeKey("x", "line"), PREFIX .. "x__r__line")
end)

-- a hidden feature is never on (registry.options, D-20261126-21), so its
-- run-time texts are not asked of the translators; one not hidden is
T.test("checkLocales: a hidden feature's run-time texts are left out of the catalogue (--stale, --json)", function()
	local function fs(hidden)
		return { { id = "notes", name = { ja = "メモ", en = "Notes" }, description = { ja = "説明", en = "About" },
			defaultEnabled = false, hidden = hidden, runtimeStrings = { line = { ja = "行", en = "Line" } } } }
	end
	local key = T.registry.runtimeKey("notes", "line")
	local byKey, order = G.checkLocales(fs(true), {})
	T.eq(byKey[key], nil, "hidden: not in the catalogue")
	for _, k in ipairs(order) do T.truthy(k ~= key, "hidden: not in the order") end
	byKey = G.checkLocales(fs(nil), {})
	T.eq(byKey[key] and byKey[key].kind, "runtime", "shown: a run-time text")
	-- the real index: transit_subsidy is hidden, so none of its keys
	local r = T.registry.loadIndex()
	local _, realOrder = G.checkLocales(r.list, {})
	local ts = T.registry.runtimeKey("transit_subsidy", "")
	T.truthy(next(r.byId.transit_subsidy.runtimeStrings), "transit_subsidy has run-time texts to leave out")
	for _, k in ipairs(realOrder) do
		T.eq(k:find(ts, 1, true), nil, "transit_subsidy's run-time text asked: " .. k)
	end
end)

------------------------------------------------------------------------
-- numbers as values, the font, texts left in English, the glossary, the
-- forms after a number
------------------------------------------------------------------------

T.test("numbers: the same value written the language's way passes, another value does not", function()
	for _, x in ipairs({
		{ "44 million people", "4400万人", "zh_CN" }, { "44 million", "4,400萬", "zh_TW" }, { "44 million", "4,400만 명", "ko" },
		{ "120 million", "1億2000萬", "zh_TW" }, { "120 million", "1억 2,000만", "ko" }, { "13.8 billion francs", "138亿法郎", "zh_CN" },
		{ "35,000", "3.5万", "zh_CN" }, { "35,000", "3万5000", "zh_CN" }, { "5-10 million", "500万〜1000万", "zh_CN" }, { "5-10 million", "500-1000万", "zh_CN" },
		{ "a million", "100万", "zh_CN" }, { "two million", "200万", "zh_CN" }, { "half a million", "50만", "ko" },
		{ "5.8 trillion", "5.8万亿", "zh_CN" }, { "5.8 trillion", "5万8000亿", "zh_CN" }, { "5.8 trillion", "5兆8000億", "zh_TW" }, { "5.8 trillion", "5.8조", "ko" },
		{ "2.33 million", "233万", "zh_CN" }, { "2.33 million", "233만", "ko" }, { "1.2 billion", "12億", "zh_TW" }, { "1.2 billion", "12억", "ko" },
		{ "2.5 billion", "2,5 Milliarden", "de" }, { "1,000", "1 000", "ru" }, { "1.5%", "1,5 %", "de" },
		{ "In October 1973", "1973年10月", "zh_CN" }, { "In October 1973", "1973년 10월", "ko" }, { "6 May to 4 June", "5月6日至6月4日", "zh_TW" },
		{ "In April 1987, three", "1987年4月，3个", "zh_CN" },
		{ "early 20th century, 1905", "a principios del siglo XX, 1905", "es" }, { "the 20th century", "le XXe siècle", "fr" }, { "the 20th century", "il XX secolo", "it" },
		{ "the 20th century", "początek XX wieku", "pl" }, { "the 20th century", "o século XX", "pt_BR" }, { "the 20th century", "начало XX\194\160века", "ru" },
		{ "the 20th century", "20世纪", "zh_CN" }, { "the 20th century", "20세기", "ko" }, { "the 20th century", "de 20e eeuw", "nl" },
		{ "nineteenth century", "19. Jahrhundert", "de" }, { "mid-nineteenth century", "19世纪中叶", "zh_CN" }, { "nineteenth-century curves", "19世紀的彎道", "zh_TW" },
		{ "nineteenth century", "XIX secolo", "it" }, { "nineteenth century", "neunzehntes Jahrhundert", "de" }, { "nineteenth century", "19-й век", "ru" },
		{ "half a century", "ein halbes Jahrhundert", "de" },
		-- the ordinal alone beside a century
		{ "the early 20th century as in the 21st", "20世纪初和21世纪一样", "zh_CN" }, { "the early 20th century as in the 21st", "20세기 초나 21세기나", "ko" },
		{ "the early 20th century as in the 21st", "im frühen 20. wie im 21. Jahrhundert", "de" }, { "the early 20th century as in the 21st", "im 20. Jahrhundert wie im 21.", "de" },
		{ "the early 20th century as in the 21st", "début du XXe siècle comme au XXIe", "fr" }, { "the early 20th century as in the 21st", "del siglo XX como en el XXI", "es" },
		{ "the early 20th century as in the 21st", "в начале XX века и в XXI", "ru" }, { "the 20th century, Victor Emmanuel III", "XX secolo, Vittorio Emanuele III", "it" },
		-- a day and a month of one number
		{ "on 5 May 1950", "1950年5月5日", "zh_CN" }, { "on 5 May 1950", "1950년 5월 5일", "ko" }, { "10 October", "10月10日", "zh_TW" },
		-- numbers in characters, read whole
		{ "15 minutes", "十五分钟", "zh_CN" }, { "20 years", "二十年", "zh_TW" }, { "10 years", "십 년", "ko" }, { "a million", "一百万", "zh_CN" },
		{ "3,000 people", "3천 명", "ko" }, { "10 million", "1千万", "zh_CN" }, { "10 million", "천만 명", "ko" }, { "20 million", "2천만", "ko" }, { "12 cars", "열두 량", "ko" },
		{ "2 lines", "두 노선", "ko" }, { "250 km", "两百五十公里", "zh_CN" }, { "from March to April 1950", "1950年3〜4月", "zh_CN" }, { "3 kinds", "三种", "zh_CN" }, { "{1} hundred million", "{1}亿", "zh_CN" },
	}) do T.truthy(L.sameNumbers(x[2], x[1], x[3]), x[1] .. " = " .. x[2]) end
	for _, x in ipairs({
		{ "44 million", "440万", "zh_CN" }, { "44 million", "44万", "zh_CN" }, { "44 million", "4400", "zh_CN" }, { "44 million", "44만", "ko" },
		{ "5.8 trillion", "5.8亿", "zh_CN" }, { "5.8 trillion", "5.8万", "zh_CN" }, { "5.8 trillion", "5万800亿", "zh_CN" }, { "5.8 billion", "5.8万亿", "zh_CN" },
		{ "2.33 million", "23.3万", "zh_CN" }, { "2.33 million", "2330万", "zh_CN" }, { "2.33 million", "234만", "ko" }, { "1.2 billion", "1.2億", "zh_TW" },
		{ "1.2 billion", "120억", "ko" }, { "5-10 million", "500-100万", "zh_CN" },
		-- a month only against its own name, once, and only as a month
		{ "In April 1987", "1987年5月", "zh_CN" }, { "In 1987", "1987年10月", "zh_CN" }, { "In October 1987", "1987年10个", "zh_CN" },
		{ "In October 1987", "1987年10月和10月", "zh_CN" }, { "In October 1987", "1978年10월", "ko" }, { "It may rise in 1987", "1987年5月", "zh_CN" },
		{ "In October 1987", "Im 10. Monat 1987", "de" },
		-- another month, a day left out, though the number is elsewhere
		{ "in February 1986 one", "1986年1月", "zh_CN" }, { "6 May 1994", "1994年6月", "zh_CN" }, { "In October 1973, two trains", "1973年2月两列", "zh_CN" },
		{ "5 May 1950", "1950年5月", "zh_CN" }, { "5 May 1950", "1950년 5월", "ko" }, { "6 May 1994", "1994년 6월 5일", "ko" }, { "5 May 1950", "1950年5月6日", "zh_CN" }, { "two trains on 1 December 1990", "1990年12月2日1列", "zh_CN" },
		{ "the early 20th century as in the 21st", "20世纪初和22世纪一样", "zh_CN" }, { "the early 20th century as in the 21st", "del siglo XX como en el XIX", "es" },
		{ "the early 20th century as in the 21st", "im 20. wie im 22. Jahrhundert", "de" },
		{ "10 cars", "十五节", "zh_CN" }, { "5 cars", "五十节", "zh_CN" }, { "2 lines", "二十条", "zh_CN" }, { "1 town", "한국의 도시", "ko" }, { "3 towns", "세계의 도시", "ko" },
		{ "4 lines", "네트워크", "ko" }, { "one town, 1 km", "한 도시", "ko" }, { "3,000 people", "3백 명", "ko" }, { "10 million", "1百万", "zh_CN" }, { "1 train", "一直运行", "zh_CN" },
		-- another century, a century the English does not have, a figure that is
		-- no century
		{ "early 20th century", "siglo XIX", "es" }, { "the 20th century", "XXIe siècle", "fr" }, { "the 20th century", "19世纪", "zh_CN" },
		{ "nineteenth century", "18. Jahrhundert", "de" }, { "nineteenth century", "XVIII век", "ru" }, { "nineteenth century", "18世紀", "zh_TW" },
		{ "nineteenth century", "19 Jahre", "de" }, { "almost a century", "19. Jahrhundert", "de" }, { "the 20th century, 1905", "siglo XX, 1906", "es" },
		{ "the 20th century", "el siglo", "es" }, { "the 20th century and the nineteenth century", "XX wiek i XX wiek", "pl" },
		-- a year or an amount changed beside words that are numbers
		{ "Two trains in 1964", "1965年2列", "zh_CN" }, { "Three towns, 40 km", "3个城镇，30公里", "zh_CN" },
		-- the other languages: the English's digits, nothing looser
		{ "the 1950s", "gli anni ’50", "it" }, { "2.5 billion", "2.500 millones", "es" }, { "1,000", "1000", "pl" }, { "three kinds", "3 Arten", "de" },
		{ "1,000", "10000", "pl" }, { "3 km", "2 km", "de" }, { "1900 and 1901", "1900", "ko" }, { "", "1900", "ko" },
	}) do T.truthy(not L.sameNumbers(x[2], x[1], x[3]), x[1] .. " is not " .. x[2]) end
end)

-- what the English spells out, in figures: "forty-nine years" is "49년" in
-- every Korean text, and a translator must not have to write "마흔아홉 해"
-- for this check
T.test("numbers: what the English spells out may be in figures", function()
	for _, x in ipairs({
		{ "a term of forty-nine years", "49년 동안", "ko" }, { "forty-four years after opening", "개통 후 44년", "ko" }, { "Twenty-five came", "来了25人", "zh_CN" },
		{ "the twenty-first train", "第21列", "zh_TW" }, { "its thirtieth year", "30年目", "ja" }, { "two hundred trains", "200대", "ko" },
		{ "a hundred and twenty trains", "120列", "zh_CN" }, { "two hundred thousand people", "20万人", "ja" }, { "one hundred trains", "100대", "ko" },
		-- a scale word with no number before it is one of it
		{ "and the billion dollars was gone", "10억 달러가 바닥났고", "ko" }, { "a billion", "10亿", "zh_CN" }, { "one million", "100万", "ja" }, { "per million passengers", "승객 100만 명당", "ko" },
		-- fractions
		{ "cut to one-fifth", "5분의 1로", "ko" }, { "below a fifth", "5분의 1 아래로", "ko" }, { "a thirty-seventh of it", "37분의 1", "ko" }, { "a tenth", "10分の1", "ja" },
		{ "two thirds", "3分之2", "zh_CN" }, { "one-fifth", "5分之一", "zh_CN" }, { "the twenty-fifth train", "25번째 열차", "ko" }, { "a quarter of four trains", "4대의 4분의 1", "ko" }, { "three quarters", "4분의 3", "ko" }, { "a quarter", "1/4", "zh_TW" }, { "half the trains", "2분의 1", "ko" },
		{ "only a fifth of 40 trains", "40대의 5분의 1만", "ko" }, { "a fifth, then a fifth train", "5분의 1, 그리고 5번째 열차", "ko" },
		-- the coins of the New York fare, as cents
		{ "The nickel subway", "5센트 지하철", "ko" }, { "The nickel subway", "5セントの地下鉄", "ja" }, { "the nickel fare rose to a dime", "5美分的票价涨到10美分", "zh_CN" },
		{ "five cents; the nickel; seven-cent; the nickel", "5센트, 5센트, 7센트, 5센트", "ko" }, { "a nickel for 5 trains", "5센트로 5대", "ko" }, { "a nickel for 5 trains", "5대에 니켈 한 닢", "ko" },
		{ "the twenty-first century", "21세기", "ko" }, { "the twenty-first century", "siglo XXI", "es" },
		-- a small number in figures before a date with the same day
		{ "over five years, and on 5 January 2025", "5년에 걸쳐, 2025년 1월 5일", "ko" }, { "ten times by 10 May", "10回、5月10日までに", "ja" },
		{ "one line from 1 May", "自5月1日起1条", "zh_CN" }, { "five days from 5 May", "5月5日から5日間", "ja" }, { "from 6 to 8 May, 8 trains", "8列，5月6日至8日", "zh_CN" },
		{ "on 6 May 1994", "1994年五月六日", "zh_CN" }, { "between 6 and 7 May", "5月6日、7日", "ja" },
		{ "on 6 May 1994", "1994年5月6号", "zh_CN" }, { "on 6 May 1994", "1994年5月6號", "zh_TW" }, { "Line One opened in March", "3月1号线开通", "zh_CN" },
		{ "the 5th of May", "5月5日", "ja" }, { "the 70 March trains", "3月的70列", "zh_CN" },
		-- a month before a capital may be a month
		{ "The Russian October Revolution", "10월 혁명", "ko" }, { "celebrate May Day", "5월", "ko" }, { "The war ended. October Revolution came.", "10월 혁명", "ko" },
		{ "The Russian October Revolution", "러시아 혁명", "ko" }, { "Opened 5 May President Obama", "5월 5일 오바마 대통령", "ko" }, { "the financier August Belmont, on 1 July 1948", "금융가 오거스트 벨몬트, 1948년 7월 1일", "ko" },
		-- a fraction in figures or as "one in five" beside one in words
		{ "1/4 of it, then a fifth", "4분의 1, 그리고 5분의 1", "ko" }, { "one in five, then a third", "5분의 1, 그리고 3분의 1", "ko" },
		{ "half of them, and one train in five", "절반, 5분의 1", "ko" }, { "half of them, four out of five", "절반, 5분의 4", "ko" }, { "a fifth, then four out of five", "5분의 1, 5분의 4", "ko" },
		{ "a third, and one train in five", "3분의 1, 5분의 1", "ko" }, { "a fifth, and of four trains three", "5분의 1, 4분의 3", "ko" }, { "one half of them, of five trains one", "절반, 5분의 1", "ko" }, { "half of them, one-in-five", "절반, 5분의 1", "ko" }, { "a fifth, then another third of it", "5분의 1, 3분의 1", "ko" }, { "one-third, then the other third", "3분의 1, 3분의 1", "ko" }, { "half of them, of five trains one", "절반, 5분의 1", "ko" },
		{ "a third of them; every ten minutes, one train", "3分の1、10分の1本", "ja" }, { "a third of them; every 10 minutes, one train", "3分の1、10分の1本", "ja" },
		-- the number of a thing after a month, not its day
		{ "Engine One came in March", "3月1号机车", "zh_CN" }, { "platform one in March", "3月1號站台", "zh_TW" }, { "Car One came in March", "3月1号车", "zh_CN" }, { "building one in March", "3月1号楼", "zh_CN" },
		{ "Hikari 1 in October", "10月1号", "ja" }, { "Hikari One in October", "10月1号", "ja" }, { "on 6 May the line opened", "5月6号线路开通", "zh_CN" },
		{ "5 and 6 May", "5月5号、6号", "zh_CN" }, { "6 to 8 May", "5月6至8号", "zh_CN" }, { "on 6 May", "五月六号", "zh_CN" },
		{ "The Russian October Revolution, 20 trains", "10月20辆", "zh_CN" }, { "The Russian October Revolution, 20 trains", "10月20趟", "zh_CN" }, { "The Russian October Revolution, 20 trains in 3 days", "10月20辆3日", "zh_CN" },
		{ "in October Congress met on the 3rd", "10월 3일", "ko" },
	}) do T.truthy(L.sameNumbers(x[2], x[1], x[3]), x[1] .. " = " .. x[2]) end
end)

-- the texts whose ordinary Korean this check refused, as they are (cut to
-- the sentences with numbers); then every figure of them changed, left out
-- and swapped with the one after it
T.test("numbers: the Korean texts that had to be bent pass as they read best; no wrong figure in them does", function()
	for _, x in ipairs({
		-- a digit's place has a name, no figure
		{ "The 1s digit", "일의 자리", "ko" }, { "The 10s digit", "십의 자리", "ko" }, { "The 100s digit", "백의 자리", "ko" }, { "The 1000s digit", "천의 자리", "ko" },
		{ "The 10000s digit", "만의 자리", "ko" }, { "The 100000s digit", "십만의 자리", "ko" }, { "The 1000000s digit", "백만의 자리", "ko" },
		{ "The 1000s digit", "千の位", "ja" }, { "The 1s digit", "一の位", "ja" }, { "The 1s digit", "个位", "zh_CN" }, { "The 100000s digit", "十萬位", "zh_TW" },
	}) do T.truthy(L.sameNumbers(x[2], x[1], x[3]), x[1] .. " = " .. x[2]) end
	for _, x in ipairs({
		{ "The 1000s digit", "백의 자리", "ko" }, { "The 1000s digit", "만의 자리", "ko" }, { "The 100000s digit", "만의 자리", "ko" }, { "The 10s digit", "십만의 자리", "ko" },
		{ "The 1000s digit", "자리", "ko" }, { "The 1000s digit", "백만의 자리", "ko" }, { "The 10s digit of 1000 numbers", "십의 자리", "ko" }, { "1000 numbers", "천의 자리", "ko" },
		{ "The 1000s digit", "百の位", "ja" }, { "The 10s digit", "个位", "zh_CN" },
	}) do T.truthy(not L.sameNumbers(x[2], x[1], x[3]), x[1] .. " is not " .. x[2]) end
	for _, x in ipairs({
		{ "The default, 2,000,000, is a fifth to two fifths of vanilla's first loan offer (5-10 million)", "기본값 2,000,000은 바닐라의 첫 대출 제의(500만~1000만)의 5분의 1에서 5분의 2 수준" },
		{ "at 15.8 cents, about a thirty-seventh of the $5.83. Ten years on, in April 1966. On 5 May its Fairland put in; working two shifts from about six in the morning, the port had unloaded about a hundred by ten that night, 470,000 TEU (twenty-foot equivalent units)",
			"15.8센트로, 5.83달러의 약 37분의 1이었습니다. 10년 뒤인 1966년 4월. 5월 5일, 입항했습니다. 아침 6시 무렵부터 2교대로 일해 그날 밤 10시까지 약 100개를 내렸습니다. 약 47만 TEU(20피트 컨테이너 환산 단위)" },
		{ "The fare was a single nickel (the Dual Contracts of 1913) at five cents for forty-nine years, while keeping the nickel; \"the nickel fare.\" a seven-cent fare, lost in 1929, would not give up the nickel. Only on 1 July 1948, forty-four years after opening, did the nickel fare rise to a dime.",
			"운임은 5센트짜리 니켈 동전 한 닢(1913년의 이중 계약) 49년 동안 5센트로, 한편 5센트를 지키는 것은 \"5센트 운임\" 7센트 운임, 1929년 패소, 5센트를 포기하려 하지 않았습니다. 5센트 운임이 마침내 10센트로 오른 것은 개통 후 44년이 지난 1948년 7월 1일이었습니다.",
			-- (the "single" of "a single nickel", said by "한 닢")
			spare = "1" },
		{ "The nickel subway", "5센트 지하철" },
		{ "opened on 24 July, and the billion dollars meant to last until 1 November was gone by 30 July. Two billion more, signed on 7 August; it ended on 24 August. 677,081 cars; in July and August; the following ten months",
			"7월 24일에 시작되자, 11월 1일까지 쓰기로 한 10억 달러가 7월 30일까지 바닥났습니다. 20억 달러를 추가, 8월 7일에 서명, 8월 24일에 끝났습니다. 677,081대, 7월과 8월, 이후 10개월 동안" },
		{ "On 15 November 2021, 66 billion for rail over five years, since 1971. Thirteen times before passing in January 2024. On 5 January 2025 New York began; a car paid 9 dollars",
			"2021년 11월 15일, 5년에 걸쳐 660억 달러, 1971년 이래. 13번 실패한 끝에 2024년 1월에 통과. 2025년 1월 5일 뉴욕은, 승용차는 9달러" },
	}) do
		local en, s = x[1], x[2]
		T.truthy(L.sameNumbers(s, en, "ko"), s)
		local function wrong(text)
			if text ~= s then T.truthy(not L.sameNumbers(text, en, "ko"), en .. " is not " .. text) end
		end
		for a, n, b in s:gmatch("()(%d+)()") do
			local head, tail, v = s:sub(1, a - 1), s:sub(b), tonumber(n)
			-- (spare: a number the English has in words and the text in none)
			for _, y in ipairs({ head:find("%d%.$") and n .. "1" or n .. "0", tostring(v + 1), tostring(v + 10), tostring(v + 100), tostring(math.floor(v / 10)) }) do
				if y ~= x.spare then wrong(head .. y .. tail) end
			end
			-- left out: but for what the English spells out, which no one can
			-- ask for in figures
			if en:find("%f[%d]" .. n .. "%f[%D]") then
				local _, inS = s:gsub("%f[%d]" .. n .. "%f[%D]", "")
				local _, inEn = en:gsub("%f[%d]" .. n .. "%f[%D]", "")
				if inS == inEn then wrong(head .. tail) end
			end
		end
		-- the month and the day
		for a, m, d, b in s:gmatch("()(%d+)월 (%d+)일()") do wrong(s:sub(1, a - 1) .. d .. "월 " .. m .. "일" .. s:sub(b)) end
	end
end)

T.test("numbers: in a whole text, too, only the English's fraction passes", function()
	local x = assert(loadfile(T.root .. "/tests/core/locale_long_text.lua"))()
	T.truthy(L.sameNumbers(x.ko, x.en, "ko"), "the text itself")
	for _, y in ipairs({ "37분의 2", "37분의 3", "37분의 10", "36분의 1", "10분의 1", "1분의 37", "37분의 1.5" }) do
		local s, n = x.ko:gsub("37분의 1", y)
		T.eq(n, 1)
		T.truthy(not L.sameNumbers(s, x.en, "ko"), y)
	end
end)

-- (all of these failed before the figures for spelled numbers, too)
T.test("numbers: a spelled number changed, a figure left out, a day and a month swapped still fail", function()
	for _, x in ipairs({
		-- one number changed
		{ "forty-nine years", "48년", "ko" }, { "forty-nine years", "94년", "ko" }, { "forty-nine years", "39年", "zh_CN" }, { "the twenty-first train", "第22列", "zh_TW" },
		{ "the twenty-first train", "第12列", "zh_TW" }, { "two hundred trains", "300대", "ko" }, { "two hundred thousand", "2万", "ja" },
		{ "the billion dollars", "1억 달러", "ko" }, { "the billion dollars", "100억 달러", "ko" }, { "the billion dollars", "20억 달러", "ko" }, { "a few million", "100万", "zh_CN" }, { "the 44 million", "100만", "ko" }, { "millions of people", "100만 명", "ko" },
		{ "a thirty-seventh", "36분의 1", "ko" }, { "a thirty-seventh", "37분의 2", "ko" }, { "a fifth", "1분의 5", "ko" }, { "a fifth", "6분의 1", "ko" }, { "two thirds", "3分之1", "zh_CN" },
		{ "a fifth train", "1대", "ko" },
		{ "The nickel subway", "10센트 지하철", "ko" }, { "The nickel subway", "5달러 지하철", "ko" }, { "nickel ore", "5톤", "ko" }, { "to a dime", "5센트로", "ko" }, { "the nickel", "5센트, 5센트", "ko" },
		{ "five years, on 5 January 2025", "6년, 2025년 1월 5일", "ko" }, { "five years, on 5 January 2025", "5년, 2025년 1월 6일", "ko" },
		{ "the twenty-first century", "22세기", "ko" }, { "the twenty-first century", "siglo XX", "es" }, { "forty-nine years", "49 Jahre", "de" },
		-- one left out
		{ "forty-nine years, 9.1 miles", "49년", "ko" }, { "forty-nine years from 1913", "49년", "ko" }, { "one-fifth, 5 km", "오분의 일", "ko" },
		{ "a billion dollars, 15.8 miles", "10억 달러, 15마일", "ko" }, { "a nickel and 28 stations", "5센트", "ko" }, { "on 5 January 2025", "2025년 1월", "ko" },
		-- another fraction, though each of its numbers is a word somewhere
		{ "a thirty-seventh of it, two shifts", "2교대, 37분의 2", "ko" }, { "a thirty-seventh of it, two shifts", "37분의 2", "ko" }, { "two fifths, three trains", "5분의 3", "ko" }, { "a fifth", "5분의 1.5", "ko" }, { "two fifths", "5分之二十", "zh_CN" }, { "a fifth", "5분의 1억", "ko" },
		{ "a fifth of it", "5분의 1, 5대", "ko" },
		-- a coin is no number of anything else
		{ "the nickel", "5년", "ko" }, { "the nickel", "5개", "ko" },
		-- "a" may be the 1 in characters: no proof of the figure
		{ "a town, 1 km", "一个城镇", "zh_CN" },
		-- (a digit's place that is ten times another's)
		{ "the 10000s digit, 10 trains", "10만의 자리", "ko" },
		-- the number of a thing is no day
		{ "On 1 October, platform one", "10月，一号站台", "zh_CN" }, { "On 1 October, engine one", "10月、一号", "ja" },
		-- a count beside a century is no century
		{ "the nineteenth century, twenty-one trains", "siglo XXI", "es" }, { "in the nineteenth century twenty-one trains", "21. Jahrhundert", "de" }, { "in the nineteenth century twenty-five trains", "25世纪", "zh_CN" },
		-- (a person is no month)
		{ "the financier August Belmont, on 1 July 1948", "금융가 오거스트 벨몬트, 1948년 9월 1일", "ko" },
		-- the day and the month swapped
		{ "five years, on 5 January 2025", "5년, 2025년 5월 1일", "ko" }, { "on 6 May 1994", "1994年6月5日", "zh_CN" }, { "one line, on 1 July 1948", "1개, 1948년 1월 7일", "ko" },
	}) do T.truthy(not L.sameNumbers(x[2], x[1], x[3]), x[1] .. " is not " .. x[2]) end
end)

-- a number of the same value elsewhere hid these before: "forty-nine" was
-- 40 and 9, a date's day any figure
T.test("numbers: part of a spelled number, a date's day left out beside its number fail", function()
	for _, x in ipairs({
		{ "forty-nine years", "40년", "ko" }, { "forty-nine years", "9년", "ko" }, { "five years, until the 5th of May", "5년, 5월까지", "ko" },
		{ "a fifth of it, two trains", "5분의 2", "ko" },
	 { "a fifth of a hundred million", "5분의 1억", "ko" }, { "a fifth, then one of it", "1분의 5", "ko" },
		{ "On 1 October, platform one", "10月，1号站台", "zh_CN" }, { "On 1 October, gate one", "10月，1号", "zh_CN" }, { "On 5 May", "5月，五号机车", "zh_CN" }, { "On 5 May", "5月、五号", "ja" }, { "On 1 October, engine one", "10月、1号", "ja" },
		{ "the financier August Belmont, 6 to 8 July", "8月6至8日", "zh_CN" }, { "the financier August Belmont, 6 to 8 July", "8月6-8号", "zh_CN" }, { "two million", "2명", "ko" }, { "two hundred trains", "100대", "ko" },
		{ "twenty-one cars, 21 km", "二十一节", "zh_CN" }, { "a fifth of it in 1 year", "5분의 1", "ko" }, { "over five years, and on 5 January 2025", "5년에 걸쳐, 2025년 1월", "ko" }, { "ten times by 10 May", "5月までに10回", "ja" },
		{ "on 6 May 1994", "1994年六月", "zh_CN" }, { "the financier August Belmont, on 1 July 1948", "금융가 오거스트 벨몬트, 1948년 8월 1일", "ko" }, { "on 10 October", "十月", "zh_TW" },
	}) do T.truthy(not L.sameNumbers(x[2], x[1], x[3]), x[1] .. " is not " .. x[2]) end
end)

-- every figure of the mod's own Japanese that agrees with its English,
-- one at a time made another number: none passes but a small one that the
-- English has in words somewhere ("two trains … first"), as nothing tells
-- which word a figure stands for; never a year, an amount or a date
T.test("numbers: no single changed figure of the real texts passes", function()
	local byKey = G.checkLocales(T.registry.loadIndex().list, {})
	local tried, words, passed = 0, 0, {}
	for k, c in pairs(byKey) do
		if c.ja:find("%d") and L.sameNumbers(c.ja, c.en, "ja") then
			for a, n, b in c.ja:gmatch("()(%d+)()") do
				-- ({1} is no figure)
				if c.ja:sub(a - 1, a - 1) ~= "{" then
					local v = tonumber(n)
					for _, x in ipairs({ tostring(v + 1), tostring(math.abs(v - 1)), n .. "0", tostring(v + 10) }) do
						-- (not "1.50" for "1.5", "00" for "0")
						if tonumber(x) ~= v and not (c.ja:sub(a - 1, a - 1) == "." and x == n .. "0") then
							tried = tried + 1
							local pass = L.sameNumbers(c.ja:sub(1, a - 1) .. x .. c.ja:sub(b), c.en, "ja")
							if pass then words = words + 1 end
							if pass and (tonumber(x) > 12 or v > 12 or c.ja:sub(b, b + 2) == "月" or (c.ja:sub(b, b + 2) == "日" and c.ja:sub(a - 3, a - 1) == "月")) then
								passed[#passed + 1] = k .. ": " .. n .. " -> " .. x .. " in " .. c.ja:sub(math.max(1, a - 12), b + 12)
							end
						end
					end
				end
			end
		end
	end
	T.truthy(tried > 2000, "figures tried: " .. tried)
	T.eq(#passed, 0, table.concat(passed, "\n"))
	T.truthy(words < tried / 100, "passed for a word of the English: " .. words .. " of " .. tried)
	print("NOTE figures changed: " .. tried .. ", passed for a word of the English: " .. words)
end)

T.test("check: a scale word of another size, a number's digits in another order: warnings in the other languages", function()
	local function slips(lang, s, en) return #L.scaleSlips(s, en, lang) end
	for _, x in ipairs({
		{ "de", "44 Tausend", "44 million" }, { "de", "13,8 Billionen Francs", "13.8 billion francs" }, { "es", "1,2 billones", "1.2 billion" }, { "fr", "1,2 billion", "1.2 billion" },
		{ "it", "1,2 milioni", "1.2 billion" }, { "it", "5,8 mila miliardi", "5.8 billion" }, { "it", "5,8 miliardi", "5.8 trillion" }, { "nl", "2 biljoen", "2 billion" }, { "pl", "2 bln", "2 billion" }, { "pt_BR", "2 milhões", "2 billion" }, { "ru", "2 млн", "2 billion" },
		{ "de", "44", "44 million" }, { "de", "zwei Milliarden", "two million" }, { "de", "5,3 km", "3.5 km" }, { "ru", "44 млрд и 2 млн", "44 million and 2 billion" },
	}) do T.truthy(slips(x[1], x[2], x[3]) > 0, x[1] .. ": " .. x[2]) end
	for _, x in ipairs({
		{ "de", "44 Millionen", "44 million" }, { "de", "13,8 Mrd. Francs", "13.8 billion francs" }, { "de", "5,8 Billionen", "5.8 trillion" }, { "es", "1,2 mil millones", "1.2 billion" },
		{ "es", "5,8 billones", "5.8 trillion" }, { "es", "44\194\160millones", "44 million" }, { "fr", "1,2 milliard", "1.2 billion" }, { "fr", "5,8 billions", "5.8 trillion" },
		{ "it", "5,8 mille miliardi", "5.8 trillion" }, { "it", "5,8 mila miliardi", "5.8 trillion" }, { "it", "5 mila persone", "5 thousand people" }, { "it", "1,2 miliardi", "1.2 billion" }, { "nl", "1,2 miljard", "1.2 billion" }, { "pl", "1,2 mld", "1.2 billion" }, { "pl", "5,8 biliona", "5.8 trillion" },
		{ "pt_BR", "1,2 bilhão", "1.2 billion" }, { "pt_BR", "5,8 trilhões", "5.8 trillion" }, { "ru", "1,2 миллиарда", "1.2 billion" }, { "ru", "5,8 трлн", "5.8 trillion" },
		{ "de", "5–10 Millionen", "5-10 million" }, { "de", "3,5 km, 1.000 t", "3.5 km, 1,000 t" }, { "fr", "1\194\160000 t", "1,000 t" }, { "de", "1950, 200 Züge", "200 trains in 1950" },
		{ "de", "eine Million", "a million" }, { "zh_CN", "44万", "44 million" },
	}) do T.eq(slips(x[1], x[2], x[3]), 0, x[1] .. ": " .. x[2]) end
	local byKey, order = catalogOf({ { id = "notes", name = { ja = "注記", en = "Notes" }, description = { ja = "説明", en = "Explains things" },
		strings = { x = { ja = "4400万人", en = "44 million people here" } } } })
	local r = L.check(byKey, order, "de", { [T.registry.stringKey("notes", "x")] = entry("44 Milliarden Leute hier", "44 million people here") })
	T.eq(#r.errors, 0); T.truthy(#r.warnings > 0, "a warning")
end)

T.test("check: a month the English names and a Chinese or Korean text leaves out is a warning", function()
	local function slips(lang, s, en) return #L.monthSlips(s, en, lang) end
	for _, x in ipairs({
		{ "zh_CN", "1973年", "In October 1973" }, { "ko", "1973년", "In October 1973" }, { "zh_TW", "1973年10個", "In October 1973" },
		{ "zh_CN", "1950年3月", "from March to April 1950" }, { "zh_CN", "1973年10月", "In October 1973 and October 1974" },
		{ "zh_CN", "十一月", "January" }, { "zh_CN", "《八月炮火》", "The Guns of September" },
		-- a name is no month, but nothing tells: only a warning
		{ "zh_CN", "梅先生", "Mr May" }, { "zh_CN", "国会", "In October Congress" }, { "zh_CN", "总统", "On 5 May President Obama" },
		{ "zh_CN", "金融家奥古斯特·贝尔蒙特", "the financier August Belmont" }, { "zh_CN", "战争结束", "The war ended. October Revolution came." },
	}) do T.eq(slips(x[1], x[2], x[3]), 1, x[1] .. ": " .. x[2] .. " / " .. x[3]) end
	for _, x in ipairs({
		{ "zh_CN", "1973年10月", "In October 1973" }, { "ko", "1973년 10월", "In October 1973" }, { "zh_TW", "5月6日至6月4日", "6 May to 4 June" },
		{ "zh_CN", "1950年3〜4月", "from March to April 1950" }, { "zh_CN", "1973年十月", "In October 1973" }, { "zh_CN", "十一月和一月", "November and January" },
		{ "zh_CN", "可能上升", "It may rise" }, { "ko", "10월 혁명", "The Russian October Revolution" }, { "zh_CN", "", "" },
		-- the other languages write the name
		{ "de", "1973", "In October 1973" },
	}) do T.eq(slips(x[1], x[2], x[3]), 0, x[1] .. ": " .. x[2] .. " / " .. x[3]) end
	-- months in characters: each once, a longer one not also as the shorter
	-- in it, and only before 月
	for _, x in ipairs({
		{ "十月", "October", 0 }, { "十月", "October and October", 1 }, { "十月和十月", "October and October", 0 }, { "十一月", "November and January", 1 },
		{ "十二月", "December and February", 1 }, { "十二月和二月", "December and February", 0 }, { "三月至四月", "March to April", 0 },
		{ "十个月", "October", 1 }, { "一月、二月、三月", "January, February, March and April", 1 }, { "1973年10月和十月", "October and October", 0 },
	}) do T.eq(slips("zh_CN", x[1], x[2]), x[3], x[1] .. " / " .. x[2]) end
	-- what to do is in the warning: the month as the language writes it
	T.eq(L.monthSlips("1973년", "In October 1973", "ko")[1],
		"write \"October\" as 10월 (the English has it 1 time, this text 0); leave it only if it is part of a name there")
	T.truthy(L.monthSlips("1973年10月", "October 1973, October 1974", "zh_CN")[1]:find("as 10月 (the English has it 2 times, this text 1)", 1, true))
	local byKey, order = catalogOf({ { id = "notes", name = { ja = "注記", en = "Notes" }, description = { ja = "説明", en = "Explains things" },
		strings = { x = { ja = "1973年10月に始まる", en = "It began in October 1973" } } } })
	local function check(s) return L.check(byKey, order, "zh_CN", { [T.registry.stringKey("notes", "x")] = entry(s, "It began in October 1973") }) end
	local r = check("始于1973年")
	T.eq(#r.errors, 0, "never an error"); T.eq(#r.warnings, 1)
	T.truthy(r.warnings[1]:find("October", 1, true), r.warnings[1])
	T.eq(#check("始于1973年10月").warnings, 0)
end)

local WITH = L.loadChecks(T.root)

-- the errors and warnings of one text (lang, the translation, its English)
local function checkOne(lang, s, en, with)
	local fs = { { id = "notes", name = { ja = "注記", en = "Notes" }, description = { ja = "説明", en = "Explains things" }, strings = { x = { ja = "文", en = en } } } }
	local byKey, order = catalogOf(fs)
	local r = L.check(byKey, order, lang, { [T.registry.stringKey("notes", "x")] = entry(s, en) }, with or WITH)
	return #r.errors, #r.warnings, table.concat(r.errors, "; ") .. " | " .. table.concat(r.warnings, "; ")
end

T.test("check: a character the language's font does not have is an error", function()
	local n, _, why = checkOne("de", "Fahrt 中", "Trip now")
	T.eq(n, 1, why)
	T.truthy(why:find("中 (U+4E2D)", 1, true), why)
	for _, x in ipairs({ { "de", "Größe – „Übergang“ → 5" }, { "pl", "Zażółć gęślą jaźń" }, { "ru", "Съешь ещё, «ёлка» — №" }, { "ko", "속도와 거리" },
		{ "zh_CN", "速度与距离，“站”" }, { "zh_TW", "速度與距離，「站」" }, { "fr", "Œuvre à l’été" } }) do
		T.eq(#L.missingGlyphs(x[2], x[1], WITH.fonts), 0, x[1] .. " " .. x[2])
	end
	T.eq(L.missingGlyphs("・a・", "ru", WITH.fonts)[1], "・ (U+30FB)", "once")
	T.eq(#L.missingGlyphs("😀", "zh_CN", WITH.fonts), 1)
	T.eq(#L.missingGlyphs("中", "de", nil), 0, "no table: not checked")
	-- the mod's own English and Japanese have none
	local r = T.registry.loadIndex()
	local byKey = G.checkLocales(r.list, {})
	for k, c in pairs(byKey) do
		T.eq(#L.missingGlyphs(c.en, "en", WITH.fonts), 0, k .. " en")
		T.eq(#L.missingGlyphs(c.ja, "ja", WITH.fonts), 0, k .. " ja")
	end
end)

T.test("check: a text left as the English is an error but for tools/locale_same.lua's", function()
	T.eq(checkOne("de", "Title", "Title"), 1)
	T.eq(checkOne("de", "Titel", "Title"), 0)
	T.eq(checkOne("de", "Erste Zeile\nSecond line", "First line\nSecond line"), 1, "one line of two")
	for _, s in ipairs({ "x0.5", "{1} km/h", "120,000", "OK", "→", "{1} ({2})" }) do T.eq(checkOne("de", s, s), 0, s) end
	local fs = { { id = "aom_window", name = { ja = "窓", en = "Window" }, description = { ja = "説明", en = "Explains things" },
		runtimeStrings = { vehicle_ice_1 = { ja = "ICE 1", en = "ICE 1" }, vehiclex = { ja = "x", en = "Some word" } } } }
	local byKey, order = catalogOf(fs)
	local function errs(key, s) return #L.check(byKey, order, "fr", { [key] = entry(s, s) }, WITH).errors end
	T.eq(errs(T.registry.runtimeKey("aom_window", "vehicle_ice_1"), "ICE 1"), 0, "a vehicle's name")
	T.eq(errs(T.registry.runtimeKey("aom_window", "vehiclex"), "Some word"), 1)
	T.eq(errs("mod_name", byKey.mod_name.en), 0, "the mod's name")
	local title = PREFIX .. "aom_window__s__window_title"
	local real1, order1 = G.checkLocales(T.registry.loadIndex().list, {})
	T.eq(#L.check(real1, order1, "fr", { [title] = entry(real1[title].en, real1[title].en) }, WITH).errors, 0, "the window's title")
	-- a key allowed for some languages only
	local key = T.registry.runtimeKey("aom_window", "vehiclex")
	local with = { same = { keys = { aom_window__r__vehiclex = { fr = true } } } }
	T.eq(#L.check(byKey, order, "fr", { [key] = entry("Some word", "Some word") }, with).errors, 0)
	T.eq(#L.check(byKey, order, "de", { [key] = entry("Some word", "Some word") }, with).errors, 1)
	-- one line of a longer text, for the languages it is the same in
	local line = "1970: Schöma Tm 2/2 (tram, diesel, 70 km/h)"
	T.eq(checkOne("it", "Primo\n" .. line, "First\n" .. line), 0)
	T.eq(checkOne("de", "Erstes\n" .. line, "First\n" .. line), 1)
	-- every line of the list is a key the mod has
	local real = G.checkLocales(T.registry.loadIndex().list, {})
	for _, l in ipairs(L.targets()) do
		for k in pairs(WITH.same[l] or {}) do T.truthy(real[PREFIX .. k], "locale_same.lua " .. l .. ": no such key: " .. k) end
	end
	local de = PREFIX .. "aom_window__s__col_level"
	T.eq(#L.check(real, {}, "de", { [de] = entry(real[de].en, real[de].en) }, WITH).errors, 0, "a word spelled the same in German")
	T.eq(#L.check(real, {}, "fr", { [de] = entry(real[de].en, real[de].en) }, WITH).errors, 1, "not in French")
	for k in pairs(WITH.same.keys) do T.truthy(real[k] or real[PREFIX .. k], "locale_same.lua: no such key: " .. k) end
end)

T.test("check: a glossary term not used is a warning; the glossary read from any table that names the languages", function()
	local terms = L.readTerms([[
# Terms

| 語 | English | de（ドイツ語） | `zh_CN` | note |
|---|:---:|---|---|---|
| 公害 | **pollution** | Verschmutzung | 污染 | base.mo |
| 閉じる | Close | Schliessen | 关闭 | a button |
| 商品貨物 | goods cargo | Stückgut | 货品 | |
| 貨物 | cargo | Güter | 货物 | |
| 評価 | rating | Bewertung | 评分 | |
| 認定 | rating | Einstufung | 评定 | |
| 路線 | line / route | Linie; Strecke (rail) | 线路、路线 | |
| 無し | freight | — | | |

text between | not a table

| | ru | en |
|--|--|--|
| 1 | Город | town |

| language | pollution control | depot |
|---|---|---|
| en | pollution control | depot |
| fr | dépollution | dépôt |
]])
	local byEn = {}
	for _, t in ipairs(terms) do byEn[t.en] = t end
	T.eq(byEn.pollution.de[1], "Verschmutzung"); T.eq(byEn.pollution.zh_CN[1], "污染")
	T.eq(#byEn.line.de, 2); T.eq(byEn.route.de[2], "Strecke"); T.eq(#byEn.line.zh_CN, 2)
	T.eq(byEn.freight.de, nil, "a dash is no form")
	T.eq(byEn.town.ru[1], "Город")
	T.eq(byEn.depot.fr[1], "dépôt", "a table with a row a language")
	T.eq(#L.readTerms("no table here"), 0)
	T.eq(#L.readTerms("| a | b |\n|---|---|\n| en | x |"), 0, "a table without two languages")
	local with = { terms = terms }
	local function warns(lang, s, en) return select(2, checkOne(lang, s, en, with)) end
	T.eq(warns("de", "Der Schmutz in den Orten steigt", "The pollution in places rises"), 1)
	T.eq(warns("de", "Die Verschmutzungen steigen", "The pollution in places rises"), 0, "an ending")
	T.eq(warns("de", "Alle Strecken sind offen", "All the lines are open"), 0, "a plural, the second form")
	T.eq(warns("de", "Alle Wege sind offen", "All the lines are open"), 1)
	T.eq(warns("de", "Alles online verfügbar", "All of it is online"), 0, "not inside another word")
	T.eq(warns("de", "Nahe dem Ort liegt es", "Close to the place it lies"), 0, "a button's word in a sentence")
	T.eq(#L.termsMissed("Zumachen", "Close", "de", terms), 1); T.eq(#L.termsMissed("Schliessen", "Close", "de", terms), 0)
	T.eq(warns("de", "Nur Stückgut fährt hier", "Only goods cargo goes here"), 0, "the longer term covers cargo")
	T.eq(warns("de", "Nur Güter fahren hier", "Only goods cargo goes here"), 1)
	T.eq(warns("de", "Die Einstufung einer Strecke", "The rating of a line"), 0, "either meaning")
	T.eq(warns("ru", "В городе много людей теперь", "Many people live in the town"), 0, "Город / городе")
	T.eq(warns("zh_CN", "这里的公害很严重", "The pollution here is bad"), 1)
	T.eq(checkOne("de", "Der Schmutz in den Orten steigt", "The pollution in places rises", with), 0, "never an error")
	T.eq(warns("es", "La suciedad de aquí aumenta", "The pollution in places rises"), 0, "a language the glossary lacks")
end)

T.test("check: Russian and Polish nouns after a number: a wrong form, a word after an {n} are warnings", function()
	local function slips(lang, s, en) return #L.pluralSlips(s, en or "", lang) end
	for _, x in ipairs({ { "ru", "5 года" }, { "ru", "21 лет" }, { "ru", "12 дня" }, { "ru", "2 месяцев" }, { "ru", "3 год" }, { "pl", "5 lata" }, { "pl", "22 lat" },
		{ "pl", "21 rok" }, { "pl", "2 miesięcy" } }) do T.eq(slips(x[1], x[2]), 1, x[2]) end
	for _, x in ipairs({ { "ru", "5 лет" }, { "ru", "21 год" }, { "ru", "2 года, 12 дней" }, { "ru", "в 1945 году и 1945 года" }, { "ru", "1,5 года" }, { "ru", "3 раза" },
		{ "pl", "5 lat, 22 lata, 1 rok" }, { "pl", "2 miesiące" }, { "de", "5 Jahr" }, { "ru", "5 мая 1945 года" } }) do T.eq(slips(x[1], x[2]), 0, x[2]) end
	T.eq(slips("ru", "Осталось {1} города", "{1} more towns"), 1)
	T.eq(slips("ru", "Городов: {1}", "{1} more towns"), 0)
	T.eq(slips("ru", "{1} мин.", "{1} minutes"), 0, "shortened")
	T.eq(slips("pl", "{1} linii", "{1} lines"), 1)
	T.eq(slips("pl", "{1} linii", "{1} is new"), 0, "a name, not a count")
	local e, w = checkOne("ru", "Ещё {1} города", "{1} more towns")
	T.eq(e, 0); T.eq(w, 1)
end)

T.test("a text for some languages only (langs) is not asked of the others", function()
	local fs = { { id = "notes", name = { ja = "注記", en = "Notes" }, description = { ja = "説明", en = "Explains things" },
		runtimeStrings = { unit = { ja = "万", en = "ten thousand", langs = { ko = true } } } } }
	local byKey, order = catalogOf(fs)
	local k = T.registry.runtimeKey("notes", "unit")
	local function has(lang, t)
		for _, x in ipairs(L.todo(byKey, order, lang, t or {})) do if x.key == k then return true end end
		return false
	end
	T.eq(has("ko"), true); T.eq(has("de"), false)
	local r = L.check(byKey, order, "de", { [k] = entry("zehntausend", "ten thousand") })
	T.eq(#r.errors, 0); T.truthy(r.warnings[1]:find("not shown in de", 1, true))
	-- the statistics' units: every language gets one scale or the other
	local real = G.checkLocales(T.registry.loadIndex().list, {})
	local function key(n) return T.registry.runtimeKey("aom_window", "money_" .. n) end
	for _, lang in ipairs(L.targets()) do
		T.truthy(real[key("e8")].langs[lang] ~= real[key("b")].langs[lang], lang)
		T.eq(real[key("plain")].langs, nil)
	end
end)
