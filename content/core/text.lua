-- A feature's own texts (F.strings) at runtime. tools/generate.lua writes
-- them to strings.json under registry.stringKey(id, key), so the game's _()
-- translates them like any other string, in the player's language, and a
-- translator can add a language there (content/translations/<code>.lua, which
-- generate.lua writes into strings.json). Where _ is missing (a worker,
-- the tests) or does not know the key (strings.json from before an
-- update), the language's translation file, then the feature's own
-- { ja, en } table is the fallback (M.pick).
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local M = {}

M.key = registry.stringKey
-- the key of a text made at run time, outside strings.json
M.runtimeKey = registry.runtimeKey

-- strings.json's key of a setting's name (tools/generate.lua keys): the
-- feature's on/off switch for key nil
function M.paramNameKey(id, key)
	return registry.STRING_PREFIX .. registry.paramKey(id, key) .. "_name"
end

-- strings.json's key of a setting's j-th value (not the on/off switch's:
-- those share <prefix>off / <prefix>on)
function M.paramValueKey(id, key, j)
	return registry.STRING_PREFIX .. registry.paramKey(id, key) .. "_v" .. tostring(j)
end

-- The text of t ({ ja, en, ... } or a plain string) in lang, in this
-- order: the translation file of lang under key (core/l10n.lua; checked
-- against t.en, so a stale one falls back as l10n.KEEP_STALE says), t's
-- own text in lang, t.en. lang: one of l10n.LANGS (anything else is read
-- as en); key nil: no translation file. Never raises; "" when nothing is
-- found.
function M.pick(t, lang, key)
	lang = l10n.KNOWN[lang] and lang or "en"
	local en
	if type(t) == "table" then en = t.en elseif type(t) == "string" then en = t end
	-- (only against an English: a translation is checked by its hash)
	if key ~= nil and type(en) == "string" and not l10n.SOURCE[lang] then
		local s = l10n.lookup(lang, key, en)
		if s then return s end
	end
	if type(t) == "table" then
		local s = t[lang]
		if type(s) ~= "string" then s = t.en end
		return type(s) == "string" and s or ""
	end
	return type(t) == "string" and t or ""
end

-- M.pick of a run-time text of feature id (or "core") under its key
function M.runtime(id, key, t, lang)
	return M.pick(t, lang, registry.runtimeKey(id, key))
end

-- s with {1}, {2}, ... replaced by the arguments (a missing one by "")
function M.fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) return tostring(args[tonumber(i)] or "") end))
end

-- id, key: the feature and its F.strings key. fallback: the { ja, en }
-- table (or a plain string). lang: one of l10n.LANGS for the fallback (en
-- for anything else). Never raises; "" when nothing is found.
function M.get(id, key, fallback, lang)
	local k = registry.stringKey(id, key)
	-- the global the game defines in GUI and res scripts
	local tr = _
	-- not a type check: in a Lua state where the game itself defines _ it
	-- may be a callable engine value whose type() is not "function" (as
	-- api's calls are); false (base/init.lua) or nil is none. Called in pcall
	if tr then
		local ok, s = pcall(tr, k)
		-- _ hands back the key itself for a key it does not know
		if ok and type(s) == "string" and s ~= "" and s ~= k then return s end
	end
	return M.pick(fallback, lang, k)
end

-- The head of a bulleted line in lang: Japanese "・"; any other language
-- (nil too) ASCII "- ". The game's English font draws no "・" (an empty
-- box in the English windows, seen in the game 2026-11-22), and whether it
-- has "•" is not known (base's English texts use neither).
function M.bullet(lang)
	if lang == "ja" then return "・" end
	return "- "
end

-- The player's language (app in the GUI, api.util as a fallback) as one
-- of l10n.LANGS (l10n.normalize: TF3's code whatever its case or form):
-- the language the fallbacks are read in. en for a language TF3 does not
-- have, and where neither can be read (a worker, the tests).
function M.language()
	local code
	if app and app.getUserProfile then
		local ok, v = pcall(function() return app.getUserProfile():getLanguage().code end)
		if ok and type(v) == "string" then code = v end
	end
	if not code and api and api.util and api.util.getLanguage then
		local ok, v = pcall(function() return api.util.getLanguage().code end)
		if ok and type(v) == "string" then code = v end
	end
	return l10n.normalize(code)
end

-- l10n's joining mark (colon, list) in lang
function M.punct(lang, name)
	return l10n.punct(l10n.KNOWN[lang] and lang or "en", name)
end

-- whether lang is written without spaces between sentences (ja, zh)
function M.isCjk(lang)
	return l10n.isCjk(lang)
end

return M
