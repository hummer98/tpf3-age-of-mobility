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
	for _, w in ipairs({ "期待速度の{3}倍の速さで、最大の×{4}になります", "up to x{4}, reached at {3} times the expected speed",
		"compared with no boost",
		"基準と率は時代とともに上がり、どの文化圏でも同じです", "are the same in every cultural region" }) do
		T.truthy(s:find(w, 1, true), w)
	end
	for _, w in ipairs({ "against no boost", "keeps the town's pollution rating up", "時代紹介で知らせます",
		-- D-20261127-05: the speed tab's rows say town experience
		"Experience at most x{4}", "Lose no experience", "add up: experience x2.0" }) do
		T.eq(s:find(w, 1, true), nil, w)
	end
	local ps = T.feature("passenger_speed_xp").description
	T.truthy(ps.ja:find("旅客の少ない町は、測れる人数が少ないので、ボーナスが弱まります。", 1, true))
	T.truthy(ps.en:find("Towns with few passengers have fewer to measure, so the bonus is weaker.", 1, true))
	T.eq(ps.ja:find("抜き取って", 1, true), nil)
end)

-- the introduction's express fares paragraph: two thresholds by decade
-- (express and limited express), so the English says them in the plural
-- (aom-text, 2026-12-02)
T.test("wording: the introduction's express fares paragraph says thresholds, plural", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local en = tabs.strings().intro_p2_3_res.en
	T.truthy(en:find("at or above the thresholds are rated", 1, true), en)
	T.eq(en:find("the threshold are", 1, true), nil, en)
end)

-- the UI's Japanese says 追加・設置 (and the like), not the spoken 「足す」
-- 「置く」 (D-20261208-05: 「全般的に「足す」は口語なのでUI用語として採用し
-- ないようにしたいです」「「置く」もです。UI用語なら「設置」ですよね」).
-- Seen: 足 with 足す's endings (足し・足す・足さ・足せ・足そ), 置 with 置く's
-- (置い・置か・置き・置く・置け・置こ).
-- Not seen: 足・置 after another kanji, the Sino-Japanese words (設置か,
-- 設置から, 配置か, 不足して, 補足します), and 置き換え (replace, a word of
-- its own; the only other word the texts have that these see). Left out as
-- above: the era history (its words are the writing of history, not the
-- UI's: 満足し, 発足し, 据え置か, 置かれ …)
local TASU_OKU_OK = { "置き換" }
local TASU_OKU = {}
for _, kv in ipairs({ { "足", { "し", "す", "さ", "せ", "そ" } }, { "置", { "い", "か", "き", "く", "け", "こ" } } }) do
	for _, c in ipairs(kv[2]) do TASU_OKU[#TASU_OKU + 1] = kv[1] .. c end
end

-- a kanji of the CJK block (U+4E00..U+9FFF: lead byte E4..E9) ends at i
local function kanjiBefore(s, i)
	local b = i >= 3 and s:byte(i - 2)
	return b and b >= 0xE4 and b <= 0xE9
end

local function spoken(text)
	local s = tostring(text)
	-- a mark, not "", so the text either side does not join into a match
	for _, ok in ipairs(TASU_OKU_OK) do s = s:gsub(ok, "|") end
	for _, w in ipairs(TASU_OKU) do
		local from = 1
		while true do
			local a, b = s:find(w, from, true)
			if not a then break end
			if not kanjiBefore(s, a - 1) then return w end
			from = b + 1
		end
	end
	return nil
end

T.test("wording: no spoken 「足す」「置く」 in the UI's Japanese (strings.json's ja with mod_desc, but the era history)", function()
	local r = T.registry.loadIndex()
	local seen = 0
	for _, row in ipairs(G.rows(r.list, "ja")) do
		local key, text = row[1], row[2]
		if type(text) == "string" and not skipped(key) then
			seen = seen + 1
			local w = spoken(text)
			T.eq(w, nil, key .. ": " .. tostring(w) .. " in " .. text)
		end
	end
	T.truthy(seen > 500, "the rows were read: " .. seen)
	T.eq(spoken(G.description(r.list, "ja")), nil, "mod_desc")
	for _, f in ipairs(r.list) do
		if type(f.description) == "table" then T.eq(spoken(f.description.ja), nil, f.id .. " description") end
		for _, p in ipairs(f.params or {}) do
			T.eq(spoken(p.name and p.name.ja), nil, f.id .. "." .. p.key .. " name")
			T.eq(spoken(p.tooltip and p.tooltip.ja), nil, f.id .. "." .. p.key .. " tooltip")
		end
	end
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	for key, t in pairs(tabs.strings()) do
		if type(t) == "table" and type(t.ja) == "string" then T.eq(spoken(t.ja), nil, key .. ": " .. t.ja) end
	end
	local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
	for key, t in pairs(hints.TEXTS) do T.eq(spoken(t.ja), nil, "hint " .. key) end
	-- the check sees the spoken words, and only those
	for _, s in ipairs({ "駅を置きます", "線路を足します", "置ける場所", "足さない", "置く", "積み足し" }) do T.truthy(spoken(s), s) end
	for _, s in ipairs({ "駅を設置します", "設置されます", "設置から10年", "設置か撤去か", "配置します", "不足しています", "補足します", "考え方を置き換えています", "その足かせ", "足りています", "置換" }) do T.eq(spoken(s), nil, s) end
end)

-- the express fares' speed is measured on the running time, the stops not
-- counted (D-20261221-10): no text calls it by the old measure's names,
-- which hold the stops, or defines it by the lap with them
local OLD_SPEED = { "停車込みの平均", "表定速度", "average speed with stops", "scheduled speed",
	"停車を含む1周の時間", "over a lap with stops", "stops included" }

local function oldSpeed(text)
	local s = tostring(text):lower()
	for _, w in ipairs(OLD_SPEED) do
		if s:find(w, 1, true) then return w end
	end
	return nil
end

T.test("wording: no text names the express fares' speed as one with stops (strings.json, the run-time lines, the event, mod.io, the READMEs, design.md)", function()
	local seen = 0
	local function check(where, v)
		if type(v) == "string" then
			seen = seen + 1
			T.eq(oldSpeed(v), nil, where .. ": " .. v)
		elseif type(v) == "table" then
			for k, x in pairs(v) do check(where .. "." .. tostring(k), x) end
		end
	end
	local r = T.registry.loadIndex()
	for _, lang in ipairs({ "ja", "en" }) do
		for _, row in ipairs(G.rows(r.list, lang)) do check(lang .. " " .. row[1], row[2]) end
		check("mod_desc " .. lang, G.description(r.list, lang))
	end
	T.truthy(seen > 1000, "the rows were read: " .. seen)
	for _, f in ipairs(r.list) do
		check(f.id .. " description", f.description)
		check(f.id .. " runtimeStrings", f.runtimeStrings)
	end
	-- the era introduction's lines as they are filled, every decade
	local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"
	local lines = 0
	for d = 1900, 2030, 10 do
		local l = model.eraLines("europe", d, true)
		if l then lines = lines + #l.ja + #l.en; check("eraLines " .. d, l) end
	end
	T.truthy(lines > 0, "the era lines were made")
	local event = require "hummer_age_of_mobility::/features/express_fare/event_text.lua"
	T.truthy(event.game.ja[1]:find("走行時の平均速度", 1, true), event.game.ja[1])
	T.truthy(event.game.en[1]:find("average running speed", 1, true), event.game.en[1])
	check("event game", event.game)
	for _, p in ipairs({ "strings.json", "_metadata/modinfo.json", "docs/modio_description.md", "README.md", "README.ja.md", "docs/design.md" }) do
		T.eq(oldSpeed(readFile(p)), nil, p)
	end
	-- the check sees the old names, a capital too, and not the new one
	for _, s in ipairs({ "停車込みの平均速度", "鉄道でいう表定速度", "Average speed with stops: 94 km/h", "the scheduled speed",
		"直線距離の合計 ÷ 停車を含む1周の時間", "the straight line over a lap with stops", "Stops included" }) do
		T.truthy(oldSpeed(s), s)
	end
	for _, s in ipairs({ "走行時の平均速度", "average running speed" }) do T.eq(oldSpeed(s), nil, s) end
end)
