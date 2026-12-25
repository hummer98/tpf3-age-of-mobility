-- core/text.lua: a feature's own texts through _(), with its table as fallback
local T = ...
local text = require "hummer_age_of_mobility::/core/text.lua"

local FALLBACK = { ja = "題", en = "Title" }

T.test("text: no _ = the fallback in the language, en for others", function()
	_G._ = nil
	T.eq(text.get("a", "title", FALLBACK, "ja"), "題")
	T.eq(text.get("a", "title", FALLBACK, "en"), "Title")
	T.eq(text.get("a", "title", FALLBACK, "de"), "Title")
	T.eq(text.get("a", "title", FALLBACK, nil), "Title")
	T.eq(text.get("a", "title", "plain", "ja"), "plain")
	T.eq(text.get("a", "title", nil, "ja"), "")
	T.eq(text.get("a", "title", { ja = "だけ" }, "en"), "", "no en and no ja for en")
end)

T.test("text: _ translates the generated key; an unknown key or a raising _ falls back", function()
	local asked
	_G._ = function(k) asked = k; return k == text.key("a", "title") and "Translated" or k end
	T.eq(text.get("a", "title", FALLBACK, "ja"), "Translated")
	T.eq(asked, T.registry.STRING_PREFIX .. "a__s__title")
	T.eq(text.get("a", "other", FALLBACK, "ja"), "題", "_ hands the key back = unknown")
	_G._ = function() error("no translator") end
	T.eq(text.get("a", "title", FALLBACK, "en"), "Title")
	_G._ = function() return "" end
	T.eq(text.get("a", "title", FALLBACK, "en"), "Title")
	_G._ = nil
end)

-- Regression: the game's own calls are callable values whose type() may be
-- "table" (api's in the GUI); a type() == "function" check refused them
T.test("text: _ as a callable table translates; false (base/init.lua) or a plain table falls back", function()
	_G._ = setmetatable({}, { __call = function(_, k) return k == text.key("a", "title") and "Translated" or k end })
	T.eq(type(_G._), "table")
	T.eq(text.get("a", "title", FALLBACK, "ja"), "Translated")
	T.eq(text.get("a", "other", FALLBACK, "ja"), "題")
	_G._ = false
	T.eq(text.get("a", "title", FALLBACK, "ja"), "題")
	_G._ = {}
	T.eq(text.get("a", "title", FALLBACK, "en"), "Title", "not callable: the call fails in pcall")
	_G._ = nil
end)

T.test("language: TF3's code from the profile or api.util, en for anything else or nothing", function()
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local w = T.mock.world()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja_JP" } end } end }
	T.eq(text.language(), "ja")
	_G.app = nil
	api.util.getLanguage = function() return { code = "ja" } end
	T.eq(text.language(), "ja")
	api.util.getLanguage = function() error("not ready") end
	T.eq(text.language(), "en")
	api.util.getLanguage = function() return { code = "fr" } end
	T.eq(text.language(), "fr")
	api.util.getLanguage = function() return { code = "eo" } end
	T.eq(text.language(), "en", "not one of TF3's languages")
	_G.api = nil
	T.eq(text.language(), "en")
	T.truthy(w)
end)
