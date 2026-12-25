-- The languages beyond ja and en: TF3's 13 language codes, the per-language
-- translation files (content/translations/<code>.lua) and the rules both the
-- game (core/text.lua) and tools/generate.lua read them by. Pure Lua (no
-- api), so the tests and the tools use it as is.
--
-- The features keep their texts in { ja, en } tables (the source); a
-- translation lives in its own file, one per language, keyed like
-- strings.json, with the hash of the English it was made from:
--   return { ["<key>"] = { text = "...", src = "<M.hash of the en text>" }, ... }
-- A key not there (or a stale one, by M.keepsStale) falls back to en, so a
-- language grows by adding lines to its file and nothing else.
local M = {}

-- (The folder is not "locale": the game defines its own languages in
-- base's locale/<code>.lang.lua, and a mod's folder of the same name
-- must not be taken for one.)
-- TF3's languages: base/content/locale.zip locale/<code>.lang.lua and
-- base/strings/<code>/ (the game's own folder names). en first: the
-- fallback. ja and en are the source languages, written in the features.
M.LANGS = { "en", "de", "es", "fr", "it", "nl", "pl", "pt_BR", "ru", "ja", "ko", "zh_CN", "zh_TW" }
M.SOURCE = { en = true, ja = true }
M.KNOWN = {}
for _, l in ipairs(M.LANGS) do M.KNOWN[l] = true end

-- lower-case form -> TF3's code ("pt_br", "pt-br", "zh_cn" ...)
local LOWER = {}
for _, l in ipairs(M.LANGS) do LOWER[l:lower()] = l end

-- One of M.LANGS for whatever the game or a caller hands in: the case and
-- "-" or "_" do not matter, a region suffix is dropped ("ja_JP", "de-AT"),
-- and a language TF3 has once (pt, zh) takes its one form (zh_HK and the
-- Traditional script to zh_TW). Anything else, and nil, is en.
function M.normalize(code)
	if type(code) ~= "string" then return "en" end
	local c = code:lower():gsub("%-", "_"):gsub("%s", "")
	if LOWER[c] then return LOWER[c] end
	local base, rest = c:match("^([a-z]+)_?(.*)$")
	if not base then return "en" end
	if base == "zh" then
		if rest == "tw" or rest == "hk" or rest == "mo" or rest:find("hant", 1, true) then return "zh_TW" end
		return "zh_CN"
	end
	if base == "pt" then return "pt_BR" end
	return LOWER[base] or "en"
end

-- The languages a builder of run-time lines makes for lang: ja and en (as
-- they always did, { ja = {lines}, en = {lines} }) and lang when it is
-- another of M.LANGS; nil or anything else: ja and en only.
function M.langsOf(lang)
	if type(lang) == "string" and M.KNOWN[lang] and not M.SOURCE[lang] then return { "ja", "en", lang } end
	return { "ja", "en" }
end

-- Languages written without spaces between sentences, whose colon and list
-- separator are full-width: the ja rules (texts.lua sentences) for Chinese
-- too. Korean spaces its words and uses the Latin marks.
M.CJK = { ja = true, zh_CN = true, zh_TW = true }

function M.isCjk(lang) return M.CJK[lang] == true end

-- Languages whose usual font draws Japanese, Korean and Chinese (Noto Sans
-- CJK in the game's locale/<code>.lang.lua, tools/font_charsets.lua). The
-- others have Lato, which draws each such character as a boxed "?".
M.CJK_FONT = { ja = true, ko = true, zh_CN = true, zh_TW = true }

function M.hasCjkFont(lang) return M.CJK_FONT[lang] == true end

-- The joining marks of the texts made at run time: { cjk, other }. "colon"
-- ends a label before its reason (a space after it, so the game's wrap can
-- break there: texts.lua sentences), "list" separates names in a list.
-- A translation file may set its own under M.punctKey(name) (French
-- " : ", say).
M.PUNCT = {
	colon = { "： ", ": " },
	list = { "、", ", " },
}

-- the translation file key of a joining mark
function M.punctKey(name)
	return "hummer_age_of_mobility_core__r__punct_" .. tostring(name)
end

------------------------------------------------------------------------
-- staleness
------------------------------------------------------------------------

-- djb2 of the English text a translation was made from, as 8 hex digits
-- (the src of an entry). Below 2^53 at every step, so exact in any Lua.
function M.hash(s)
	s = tostring(s)
	local h = 5381
	for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
	return string.format("%08x", h)
end

-- THE setting for stale translations (D-20261120-02, to be looked at again
-- when translating starts): keys matching one of these keep a translation
-- whose English has changed since (the era introductions' main texts: a
-- small edit there should not turn eleven languages back to English at
-- once); every other stale key shows the English (buttons, settings,
-- headings: a stale short text is more likely wrong than old).
M.KEEP_STALE = {
	"^hummer_age_of_mobility_era_and_region__s__era_[a-z_]+_%d+$",
	-- a decade's written "Changes to the game" lines, read at run time
	-- (none are written today: texts.lua runtimeStrings)
	"^hummer_age_of_mobility_era_and_region__r__era_[a-z_]+_%d+_systems$",
}

function M.keepsStale(key)
	if type(key) ~= "string" then return false end
	for _, p in ipairs(M.KEEP_STALE) do
		if key:find(p) then return true end
	end
	return false
end

-- The text of entry for key against the English en now: text, state.
-- state "ok", "stale" (kept or not by M.keepsStale: text nil when not),
-- "missing" (no entry, or not a usable one). en nil: no check (ok).
function M.resolve(entry, key, en)
	if type(entry) ~= "table" or type(entry.text) ~= "string" or entry.text == "" then return nil, "missing" end
	if en == nil or entry.src == M.hash(en) then return entry.text, "ok" end
	if M.keepsStale(key) then return entry.text, "stale" end
	return nil, "stale"
end

------------------------------------------------------------------------
-- the translation files
------------------------------------------------------------------------

function M.modulePath(lang)
	return "hummer_age_of_mobility::/translations/" .. tostring(lang) .. ".lua"
end

-- per Lua state: lang -> the file's table ({} when it cannot be read)
local loaded = {}
-- per Lua state: lang -> key -> { en, text } of the last answer, so a
-- long text is hashed once, not on every draw
local answers = {}

-- The translation table of lang ({} for ja / en, an unknown language or a
-- file that is missing or broken). requireFn: require (tests inject).
function M.load(lang, requireFn)
	if not M.KNOWN[lang] or M.SOURCE[lang] then return {} end
	if loaded[lang] then return loaded[lang] end
	local ok, t = pcall(requireFn or require, M.modulePath(lang))
	loaded[lang] = (ok and type(t) == "table") and t or {}
	return loaded[lang]
end

-- forget what was loaded (tests; a GUI never needs it)
function M.reset()
	loaded, answers = {}, {}
end

-- The translation of key in lang for the English en now (M.resolve), or
-- nil: lang a source language, no file, no entry, or stale and not kept.
function M.lookup(lang, key, en)
	if type(key) ~= "string" or not M.KNOWN[lang] or M.SOURCE[lang] then return nil end
	local byKey = answers[lang]
	if not byKey then
		byKey = {}
		answers[lang] = byKey
	end
	local a = byKey[key]
	if a and a.en == en then return a.text end
	local ok, entry = pcall(function() return M.load(lang)[key] end)
	local text = nil
	if ok then text = M.resolve(entry, key, en) end
	byKey[key] = { en = en, text = text }
	return text
end

-- The joining mark name (M.PUNCT) in lang: the translation file's own,
-- else the CJK or the other form.
function M.punct(lang, name)
	local p = M.PUNCT[name]
	if not p then return "" end
	local own = M.lookup(lang, M.punctKey(name), nil)
	if own then return own end
	return M.isCjk(lang) and p[1] or p[2]
end

-- the joining marks as { key = { ja, en, zh_CN, zh_TW } } for the catalogue
-- of run-time texts (tools/generate.lua --stale, the tests)
function M.punctStrings()
	local out = {}
	for name, p in pairs(M.PUNCT) do
		out[M.punctKey(name)] = { ja = p[1], en = p[2], zh_CN = p[1], zh_TW = p[1] }
	end
	return out
end

return M
