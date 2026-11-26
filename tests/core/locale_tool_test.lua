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

-- fakes: lang -> table, put where require finds them; nil puts the real
-- files back. Every call starts from nothing cached.
local function fake(files)
	for _, lang in ipairs(l10n.LANGS) do package.loaded[l10n.modulePath(lang)] = files and files[lang] or nil end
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
		-- the level tables (view.lua stepTable, rules.inflation), the events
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
		p = io.popen('cd "' .. T.root .. '" && luajit tools/generate.lua --stale --json "' .. dir .. '" de 2>&1; echo "rc=$?"')
		out = p:read("*a")
		p:close()
		T.truthy(out:find("rc=0", 1, true), out)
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
