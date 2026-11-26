-- The words of the player's texts (ja) that follow vanilla's translation
-- (D-20261126-24, D-20261126-25): a window is 「〜ウィンドウ」 as base.mo
-- has it (産業ウィンドウ, 車両ウィンドウ, 路線ウィンドウ, 町ウィンドウ), not
-- 「〜の窓」, and a part AoM adds inside a window is a 「セクション」, not a
-- 「カード」. Code names (card.lua and the like) are not texts. Left out:
-- the era introductions' history (a window there is a window).
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")

-- the old words: a window named by its object, and the card
local OLD = { "産業の窓", "車両の窓", "路線の窓", "町の窓", "AoM の窓", "ヒントの窓", "設備の窓",
	"町のウィンドウ", "産業のウィンドウ", "車両のウィンドウ", "路線のウィンドウ", "カード" }

local function bad(text)
	for _, w in ipairs(OLD) do
		if tostring(text):find(w, 1, true) then return w end
	end
	return nil
end

-- the texts' keys left out: the era introductions' written entries (their
-- history: era_<region>_<decade>...)
local function skipped(key)
	return key:find("era_and_region__s__era_", 1, true) ~= nil
end

local function readFile(path)
	local f = assert(io.open(T.root .. "/" .. path, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

T.test("wording: no 「〜の窓」 and no 「カード」 in the player's texts (strings.json's ja, but the era history)", function()
	local r = T.registry.loadIndex()
	local seen = 0
	for _, row in ipairs(G.rows(r.list, "ja")) do
		local key, text = row[1], row[2]
		if type(text) == "string" and not skipped(key) then
			seen = seen + 1
			local w = bad(text)
			T.eq(w, nil, key .. ": " .. tostring(w) .. " in " .. text)
		end
	end
	T.truthy(seen > 500, "the rows were read: " .. seen)
	-- the feature descriptions too (the settings' text)
	for _, f in ipairs(r.list) do
		if type(f.description) == "table" then
			T.eq(bad(f.description.ja), nil, f.id .. " description")
		end
	end
end)

T.test("wording: the AoM window's own tables, the rule hints and the era run-time lines use the vanilla words", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for key, t in pairs(tabs.strings()) do
		if type(t) == "table" and type(t.ja) == "string" then T.eq(bad(t.ja), nil, key .. ": " .. t.ja) end
	end
	local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
	for key, t in pairs(hints.TEXTS) do T.eq(bad(t.ja), nil, "hint " .. key) end
	local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
	local n = 0
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		for _, l in ipairs(texts.upgradeLines(d, true, true).ja) do
			n = n + 1
			T.eq(bad(l), nil, d .. ": " .. l)
			T.truthy(l:find("産業ウィンドウから入れられます。", 1, true), l)
		end
	end
	T.truthy(n > 0, "the upgrade lines were made")
	local efm = require "hummer_age_of_mobility::/features/express_fare/model.lua"
	for k, t in pairs(efm.ERA_TEXT) do T.eq(bad(t.ja), nil, "express_fare " .. k) end
end)

T.test("wording: the mod.io page's and the README's Japanese use the vanilla words", function()
	local page = readFile("docs/modio_description.md")
	local ja = page:match("\n## ja\n(.*)$") or page:match("\n## 日本語\n(.*)$")
	T.truthy(ja, "the Japanese section")
	for line in ja:gmatch("[^\n]+") do T.eq(bad(line), nil, "mod.io: " .. line) end
	for line in readFile("README.ja.md"):gmatch("[^\n]+") do T.eq(bad(line), nil, "README.ja: " .. line) end
	local desc = G.description(T.registry.loadIndex().list, "ja")
	for line in desc:gmatch("[^\n]+") do T.eq(bad(line), nil, "description: " .. line) end
end)

T.test("wording: the mod's description marks its pillars with ●, which every font of the game has (■ is missing in Lato)", function()
	for _, lang in ipairs({ "ja", "en" }) do
		local desc = G.description(T.registry.loadIndex().list, lang)
		T.eq(desc:find("■", 1, true), nil, lang)
		local n = 0
		for _ in desc:gmatch("\n● ") do n = n + 1 end
		T.eq(n, #G.META[lang].pillars, lang .. ": one mark per pillar")
	end
	local modinfo = readFile("_metadata/modinfo.json")
	T.eq(modinfo:find("■", 1, true), nil, "modinfo.json")
	T.eq(readFile("strings.json"):find("■", 1, true), nil, "strings.json")
end)

-- the English follows the same rule: a part AoM adds inside a window is a
-- "section", not a "card" (as 「カード」 → 「セクション」). Left out as
-- above: the era history
local function enCard(text)
	return tostring(text):find("%f[%a][Cc]ards?%f[%A]") ~= nil
end

T.test("wording: no \"card\" in the player's English (strings.json's en, the settings, the AoM window, the hints, mod.io)", function()
	local r = T.registry.loadIndex()
	local seen = 0
	for _, row in ipairs(G.rows(r.list, "en")) do
		local key, text = row[1], row[2]
		if type(text) == "string" and not skipped(key) then
			seen = seen + 1
			T.eq(enCard(text), false, key .. ": " .. text)
		end
	end
	T.truthy(seen > 500, "the rows were read: " .. seen)
	for _, f in ipairs(r.list) do
		if type(f.description) == "table" then
			T.eq(enCard(f.description.en), false, f.id .. " description")
		end
		for _, p in ipairs(f.params or {}) do
			T.eq(enCard(p.name and p.name.en), false, f.id .. "." .. p.key .. " name")
			T.eq(enCard(p.tooltip and p.tooltip.en), false, f.id .. "." .. p.key .. " tooltip")
			for j, v in ipairs(p.values or {}) do T.eq(enCard(v.en), false, f.id .. "." .. p.key .. " value " .. j) end
		end
	end
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for key, t in pairs(tabs.strings()) do
		if type(t) == "table" and type(t.en) == "string" then T.eq(enCard(t.en), false, key .. ": " .. t.en) end
	end
	local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
	for key, t in pairs(hints.TEXTS) do T.eq(enCard(t.en), false, "hint " .. key) end
	local page = readFile("docs/modio_description.md")
	local ja = page:find("\n## ja\n", 1, true) or page:find("\n## 日本語\n", 1, true)
	for line in page:sub(1, ja or #page):gmatch("[^\n]+") do T.eq(enCard(line), false, "mod.io: " .. line) end
	for line in readFile("README.md"):gmatch("[^\n]+") do T.eq(enCard(line), false, "README: " .. line) end
	-- the check sees a card where there is one
	T.eq(enCard("the industry window's card"), true); T.eq(enCard("Cards"), true); T.eq(enCard("cardboard"), false)
end)

-- the mod.io page no longer tells vanilla's "boosted" label on pollution
-- control (D-20261126-11, as the hint lost it); the 0.9.2 reviews'
-- rewordings, word for word
T.test("wording: no vanilla \"boosted\" label on the mod.io page; the reviewed rewordings", function()
	local page = readFile("docs/modio_description.md")
	T.eq(page:find("ブースト中", 1, true), nil, "mod.io ja")
	T.eq(page:find("as boosted", 1, true), nil, "mod.io en")
	T.eq(page:find("約1%", 1, true), nil); T.eq(page:find("about 1% higher", 1, true), nil)
	local all = {}
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for _, t in pairs(tabs.strings()) do
		if type(t) == "table" then all[#all + 1] = tostring(t.ja); all[#all + 1] = tostring(t.en) end
	end
	local function walk(t)
		for _, v in pairs(t) do
			if type(v) == "string" then all[#all + 1] = v elseif type(v) == "table" then walk(v) end
		end
	end
	walk(tabs)
	local s = table.concat(all, "\n")
	for _, w in ipairs({ "経験値は最大で ×{4}。それより速くしても増えません", "Experience at most x{4}; going faster adds no more",
		"compared with no boost", "helps keep the town's pollution rating from falling",
		"基準と特急の率の変化は、時代紹介で確認できます。", "changes to the thresholds and rates can be checked in the era introductions" }) do
		T.truthy(s:find(w, 1, true), w)
	end
	for _, w in ipairs({ "against no boost", "keeps the town's pollution rating up", "時代紹介で知らせます" }) do
		T.eq(s:find(w, 1, true), nil, w)
	end
	local ps = T.feature("passenger_speed_xp").description
	T.truthy(ps.ja:find("旅客の少ない町は、測れる人数が少ないので、ボーナスが弱まります。", 1, true))
	T.truthy(ps.en:find("Towns with few passengers have fewer to measure, so the bonus is weaker.", 1, true))
	T.eq(ps.ja:find("抜き取って", 1, true), nil)
end)
