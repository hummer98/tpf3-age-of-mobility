-- industry_upgrades' texts after D-20261120-26 (U7): the names chosen for
-- group A's boost levels, pollution control's first step and the raw
-- industries' steps; the texts that follow the industry's group (the
-- boost's tooltip in the construction menu and its card's short lines: a
-- raw industry's without the trade volume); the run-time keys the era
-- introduction and the AoM window name the levels by; the draft's
-- placeholders and notes never shown.
local T = ...

local f = T.feature("industry_upgrades")
local ef = T.feature("emission_factors")
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local C = pollution.cargo

------------------------------------------------------------------------
-- the names
------------------------------------------------------------------------

T.test("names: group A's boost levels 1, 2 and 4 by the chosen names, level 3 and the rest every group's", function()
	local want = { [1] = { "炉の増設", "Extra furnaces" }, [2] = { "炉の大型化", "Larger furnaces" }, [4] = { "連続式設備への転換", "Continuous processes" } }
	for i, s in ipairs(boost.STEPS) do
		local w = want[i]
		if w then
			T.eq(s.aName.ja, w[1]); T.eq(s.aName.en, w[2])
			T.eq(view.stepKey(i, boost, groups.A), "step_a_" .. s.key)
			T.eq(f.strings["step_a_" .. s.key].ja, w[1])
			T.truthy(s.aName.ja ~= s.name.ja, "A's name differs from the others'")
		else
			T.eq(s.aName, nil, "level " .. i)
			T.eq(view.stepKey(i, boost, groups.A), "step_" .. s.key)
		end
		-- B, C, D, another mod's works, none: the plain names (raw: its own,
		-- the next test)
		for _, g in ipairs({ groups.B, groups.C, groups.D, "other", "x" }) do
			T.eq(view.stepKey(i, boost, g), "step_" .. s.key, g)
		end
		T.eq(view.stepKey(i, boost), "step_" .. s.key)
		T.eq(f.strings["step_" .. s.key].ja, s.name.ja)
	end
	-- the plain names are the ones of before (opt「3. a」: only where they no longer fit)
	T.eq(boost.STEPS[1].name.ja, "作業場の増築"); T.eq(boost.STEPS[3].name.ja, "機械化")
	-- pollution control has no A names
	for i in ipairs(pollution.STEPS) do T.eq(view.stepKey(i, pollution, groups.A), "step_" .. pollution.STEPS[i].key) end
end)

T.test("names: pollution control's first step and every raw step by the chosen names", function()
	T.eq(pollution.STEPS[1].name.ja, "沈殿・ろ過設備"); T.eq(pollution.STEPS[1].name.en, "Settling tanks and filters")
	-- the second step on keeps its name
	T.eq(pollution.STEPS[2].name.ja, "サイクロン集塵機")
	local raw = { "沈殿池", "散水による防じん", "土留め・緑化", "表土の保全と復元", "排水処理設備", "排水の高度処理", "流出防止の完備" }
	local rawEn = { "Settling ponds", "Dust-suppression sprays", "Retaining walls and planting", "Topsoil conservation and restoration",
		"Waste-water treatment plant", "Advanced waste-water treatment", "Full spill containment" }
	for i, s in ipairs(pollution.STEPS) do
		T.eq(s.rawName.ja, raw[i], "step " .. i); T.eq(s.rawName.en, rawEn[i], "step " .. i)
		T.eq(f.strings["step_raw_" .. s.key].ja, raw[i])
	end
	-- the names differ from step to step (no two the same at a raw industry)
	local seen = {}
	for _, n in ipairs(raw) do T.eq(seen[n], nil, n); seen[n] = true end
end)

T.test("names: the raw industries' boost levels by the chosen names (2026-11-23, 案A), under step_raw_<key>; no other group gets them", function()
	local want = {
		{ "作業員小屋", "Workers' huts" }, { "宿舎", "Bunkhouses" }, { "食堂", "Canteen" }, { "社宅", "Company housing" },
		{ "診療所", "Works clinic" }, { "福利厚生センター", "Staff welfare centre" }, { "職住一体の街", "Live-work district" },
	}
	T.eq(#boost.STEPS, #want)
	local seen = {}
	for i, s in ipairs(boost.STEPS) do
		T.eq(s.rawName.ja, want[i][1], "level " .. i); T.eq(s.rawName.en, want[i][2], "level " .. i)
		T.truthy(s.rawName.ja ~= s.name.ja, "level " .. i .. " named apart")
		T.eq(seen[s.rawName.ja], nil); seen[s.rawName.ja] = true
		T.eq(view.stepKey(i, boost, groups.RAW), "step_raw_" .. s.key)
		T.eq(f.strings["step_raw_" .. s.key].ja, want[i][1]); T.eq(f.strings["step_raw_" .. s.key].en, want[i][2])
		-- never another group's, nor a group not read
		for _, g in ipairs({ groups.A, groups.B, groups.C, groups.D, "other", "Raw", "x", false, {} }) do
			T.truthy(view.stepKey(i, boost, g) ~= "step_raw_" .. s.key, tostring(g))
		end
		T.eq(view.stepKey(i, boost), "step_" .. s.key)
	end
	-- strings.json (tools/generate.lua) holds the keys in ja and en
	local sj = assert(io.open(T.root .. "/strings.json")):read("*a")
	local function section(lang)
		local a = assert(sj:find('\n\t"' .. lang .. '": {', 1, true), lang)
		local b = sj:find('\n\t}', a, true) or #sj
		return sj:sub(a, b)
	end
	local ja, en = section("ja"), section("en")
	for i, s in ipairs(boost.STEPS) do
		local k = '"' .. registry.stringKey(f.id, "step_raw_" .. s.key) .. '": '
		T.truthy(ja:find(k .. '"' .. want[i][1] .. '"', 1, true), "ja " .. s.key)
		T.truthy(en:find(k .. '"' .. want[i][2] .. '"', 1, true), "en " .. s.key)
	end
end)

T.test("card: a raw industry's boost names its levels by the raw names (fitted row, buy, next level); a works keeps the factory ones", function()
	local S = view.strings()
	local function tr(k) return S[k] and S[k].ja or k end
	local function model(group)
		return view.model({ status = "ok", construction = 1, group = group, raw = group == groups.RAW or nil, balance = 1e9, sections = {
			{ kind = "boost", status = "ok", step = 1, upkeep = 10, live = { running = true, stocks = {} }, locked = 4,
				options = { { step = 2, cost = 5, upkeep = 1, needs = {} } } } } }, tr)
	end
	local function blocks(m)
		local out = {}
		for _, part in ipairs(m.cards[1].parts) do for _, b in ipairs(part) do out[#out + 1] = b end end
		return out
	end
	local function find(m, t)
		for _, b in ipairs(blocks(m)) do if b.t == t then return b end end
	end
	local function locked(m)
		for _, b in ipairs(blocks(m)) do if b.t == "text" and b.text:find("次のレベル", 1, true) then return b.text end end
	end
	local raw = model(groups.RAW)
	T.eq(find(raw, "fitted").text, "増産　作業員小屋（レベル1）")
	T.eq(find(raw, "buy").items[1].name, "宿舎（レベル2）")
	T.eq(locked(raw), "次のレベル: 社宅（1935年から）")
	T.eq(view.texts(raw):find("作業場の増築", 1, true), nil, "no factory name at a raw industry")
	for _, g in ipairs({ groups.B, groups.D, "other" }) do
		local m = model(g)
		T.eq(find(m, "fitted").text, "増産　作業場の増築（レベル1）", g)
		T.eq(find(m, "buy").items[1].name, "工場棟の増築（レベル2）", g)
		T.eq(locked(m), "次のレベル: 流れ作業の機械化（1935年から）", g)
		T.eq(view.texts(m):find("作業員小屋", 1, true), nil, g)
	end
	-- group A: its furnace names, never the raw ones
	local a = model(groups.A)
	T.eq(find(a, "fitted").text, "増産　炉の増設（レベル1）")
	T.eq(locked(a), "次のレベル: 連続式設備への転換（1935年から）")
	-- no group read: the factory names
	T.eq(find(model(nil), "fitted").text, "増産　作業場の増築（レベル1）")
	-- the level-down button names the number alone, whatever the group
	local down = view.model({ status = "ok", construction = 1, group = groups.RAW, raw = true, balance = 1e9, sections = {
		{ kind = "boost", status = "ok", step = 2, upkeep = 10, live = { running = true, stocks = {} },
			options = { { step = 1, cost = 5, upkeep = 1, needs = {} } } } } }, tr)
	T.eq(find(down, "fitted").text, "増産　宿舎（レベル2）")
	T.eq(find(down, "fitted").down.label, "レベル1 に下げる")
end)

T.test("card: none fitted and nothing offered says \"from {year}\" only while no level is out (not a later level's year when level 1 cannot be built)", function()
	local S = view.strings()
	local function tr(k) return S[k] and S[k].ja or k end
	local function texts(kind, locked, options)
		return view.texts(view.model({ status = "ok", construction = 1, balance = 1e9, sections = {
			{ kind = kind, status = "ok", step = 0, locked = locked, options = options or {} } } }, tr))
	end
	-- before any level is out: the first level's year
	T.truthy(texts("pollution", 1):find("公害対策は1910年から導入できます。", 1, true))
	-- 1910-1929 with level 1 left out (too many stocks, a hidden cargo):
	-- no year of level 2, nor "next technology", for a level it cannot reach
	local t = texts("pollution", 2)
	T.eq(t:find("導入できます", 1, true), nil, t)
	T.eq(t:find("1930", 1, true), nil, t)
	-- later too (e.g. 1960, levels 1-4 out), and the other kinds alike
	t = texts("pollution", 5)
	T.eq(t:find("1970", 1, true), nil, t)
	t = texts("boost", 3)
	T.eq(t:find("導入できます", 1, true), nil, t)
	T.eq(t:find("次のレベル: ", 1, true), nil, t)
	T.truthy(texts("boost", 1):find("増産は", 1, true))
	-- a level offered (even greyed, no cargo left): the next level's line stays
	t = texts("pollution", 2, { { step = 1, cost = 5, upkeep = 1, needs = {}, noCargo = true } })
	T.truthy(t:find("次の技術: ", 1, true), t)
	T.truthy(t:find("1930年から", 1, true), t)
	T.eq(t:find("導入できます", 1, true), nil, t)
	-- fitted, the next level left out (level 2 fits, level 3's stocks too
	-- many): no year of a later level either; only the level down is offered
	local function fitted(locked, options)
		return view.texts(view.model({ status = "ok", construction = 1, balance = 1e9, sections = {
			{ kind = "pollution", status = "ok", step = 2, upkeep = 10, live = { running = true, stocks = {} }, locked = locked,
				options = options } } }, tr))
	end
	t = fitted(5, { { step = 1, cost = 0, upkeep = 1, needs = {} } })
	T.eq(t:find("次の技術: ", 1, true), nil, t)
	T.eq(t:find("1990", 1, true), nil, t)
	-- the next level offered: the line of the one after stays
	t = fitted(5, { { step = 1, cost = 0, upkeep = 1, needs = {} }, { step = 3, cost = 5, upkeep = 1, needs = {} } })
	T.truthy(t:find("1990年から", 1, true), t)
	-- the top of the year fitted: the next level is the one not out yet
	t = fitted(3, { { step = 1, cost = 0, upkeep = 1, needs = {} } })
	T.truthy(t:find("次の技術: ", 1, true) and t:find("1950年から", 1, true), t)
end)

T.test("names: the run-time keys of the level names, A's and the raw ones' too (era introduction, AoM window)", function()
	local rs = f.runtimeStrings
	for i, s in ipairs(boost.STEPS) do
		T.eq(rs["step_boost_" .. i].ja, s.name.ja)
		if s.aName then T.eq(rs["step_boost_a_" .. i].en, s.aName.en) else T.eq(rs["step_boost_a_" .. i], nil) end
		T.eq(rs["step_boost_raw_" .. i].ja, s.rawName.ja)
	end
	for i, s in ipairs(pollution.STEPS) do
		T.eq(rs["step_pollution_" .. i].ja, s.name.ja)
		T.eq(rs["step_pollution_raw_" .. i].ja, s.rawName.ja)
		T.eq(rs["step_pollution_a_" .. i], nil)
	end
	-- valid keys (lower case, digits, _): the registry takes the feature
	T.truthy(registry.runtimeKey(f.id, "step_boost_a_1"):find("__r__step_boost_a_1$"))
	for k in pairs(rs) do T.truthy(k:match("^[a-z][a-z0-9_]*$") and not k:find("__", 1, true), k) end
end)

------------------------------------------------------------------------
-- the texts by the industry's group
------------------------------------------------------------------------

local function con(file, stocksList, rules)
	return {
		isIndustry = true,
		params = { { key = "inputEnabled", values = { "Off", "On" }, defaultIndex = 2 } },
		updateScript = { fileName = file .. ".script@updateFn",
			params = { stockListConfig = { stocks = stocksList, rules = rules },
				emissionConfig = { main = { { noise = 2, pollution = 10 }, { noise = 20, pollution = 250 } } } } },
	}
end
local function coal()
	return con("coal_mine", { { type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 } },
		{ { input = { { 0 } }, output = { [C("coal")] = 16 }, capacity = 20 }, { input = { { 13 } }, output = {}, capacity = 4, booster = true } })
end
local function steel()
	return con("steel_mill", { { type = "INPUT_STOCK", cargoType = C("iron_ore"), capacity = 100 }, { type = "INPUT_STOCK", cargoType = C("coal"), capacity = 100 },
		{ type = "OUTPUT_STOCK", cargoType = C("steel"), capacity = 400 } },
		{ { input = { { 1, 1 } }, output = { [C("steel")] = 1 }, capacity = 20 } })
end
local function param(d, key)
	for _, p in ipairs(d.params) do if p.key == key then return p end end
end

T.test("tooltip: the boost's param in the construction menu, by group - the raw text at a raw industry, the processing one with the levels' pollution filled", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ ef, f }, T.options({ ef, f }, {}), addModifier)
	local raw = param(w.applyModifiers("loadConstruction", "::/industries/coal_mine/coal_mine.con", coal()), boost.PARAM_KEY)
	-- U6: the boost through workers and food, no factors named
	T.eq(raw.tooltip, view.fill(view.STRINGS.boost_how_raw.en, 30, 150, 20, "1.75", "12", 10, 15))
	T.truthy(raw.tooltip:find("(30 at level 1 up to 150 at level 7; vanilla 20)", 1, true), raw.tooltip)
	-- D-20261214-05: vanilla's bonus from 10 at every level, the full boost at level 1's 15
	T.truthy(raw.tooltip:find("With 10 workers arrived by line", 1, true), raw.tooltip)
	T.truthy(raw.tooltip:find("grows with the level (15 at level 1)", 1, true), raw.tooltip)
	T.truthy(raw.tooltip:find("raises the number of workers", 1, true), raw.tooltip)
	T.truthy(raw.tooltip:find("up to x1.75 at level 1 and x12 at level 7 at the number for the full boost", 1, true), "the pollution factors filled")
	T.eq(raw.tooltip:find("{", 1, true), nil, "no placeholder left")
	local works = param(w.applyModifiers("loadConstruction", "::/industries/steel_mill/steel_mill.con", steel()), boost.PARAM_KEY)
	local want = view.fill(view.STRINGS.boost_how.en, "1.75", "12")
	T.eq(works.tooltip, want)
	T.truthy(works.tooltip:find("x1.75 at level 1 up to x12 at level 7", 1, true), works.tooltip)
	T.eq(works.tooltip:find("{", 1, true), nil, "no placeholder left")
	-- from boost.lua's levels, not written in the text
	T.truthy(view.STRINGS.boost_how.ja:find("×{1}", 1, true) and view.STRINGS.boost_how.ja:find("×{2}", 1, true))
	-- group A's names in the menu's values, the plain ones at a raw industry
	T.eq(works.values[2], boost.STEPS[1].aName.en); T.eq(works.values[4], boost.STEPS[3].name.en)
	T.eq(raw.values[2], boost.STEPS[1].rawName.en); T.eq(raw.values[8], boost.STEPS[7].rawName.en)
	T.eq(works.values[8], boost.STEPS[7].name.en)
	-- pollution control's tooltip is one for every group
	local pr = param(w.applyModifiers("loadConstruction", "::/industries/coal_mine/coal_mine.con", coal()), pollution.PARAM_KEY)
	T.eq(pr.tooltip, view.STRINGS.how.en)
end)

T.test("card: the boost's short how-it-works - a raw industry's workers and food (U6, no trade volume line while it is not gated)", function()
	T.eq(table.concat(view.boostCardHow(false), ","), "gated_how_boost,gated_how_gate")
	T.eq(table.concat(view.boostCardHow(true), ","), "gated_how_boost_raw,gated_how_workers")
	T.truthy(view.STRINGS.gated_how_boost_raw and view.STRINGS.gated_how_boost_raw.ja)
	T.truthy(view.STRINGS.gated_how_workers and view.STRINGS.gated_how_workers.en)
	-- gated again (raw_boost.GATED): the trade volume's line comes back
	local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
	rawBoost.GATED = true
	local ok, err = pcall(function() T.eq(table.concat(view.boostCardHow(true), ","), "gated_how_boost_raw,gated_how_workers,gated_how_gate") end)
	rawBoost.GATED = false
	assert(ok, err)
	T.eq(view.boostHowKey(true), "boost_how_raw"); T.eq(view.boostHowKey(false), "boost_how"); T.eq(view.boostHowKey(nil), "boost_how")
	local function tr(k) return view.STRINGS[k] and view.STRINGS[k].ja or k end
	local function model(group)
		return view.model({ status = "ok", construction = 1, group = group, balance = 1e9,
			sections = { { kind = "boost", status = "ok", step = 0, options = {} } } }, tr)
	end
	local raw = model(groups.RAW).cards[1]
	T.eq(raw.id, "boost"); T.eq(#raw.how, 2); T.eq(raw.how[1], view.STRINGS.gated_how_boost_raw.ja); T.eq(raw.how[2], view.STRINGS.gated_how_workers.ja)
	for _, g in ipairs({ groups.A, groups.B, groups.D, "x" }) do
		local c = model(g).cards[1]
		T.eq(#c.how, 2, tostring(g)); T.eq(c.how[1], view.STRINGS.gated_how_boost.ja); T.eq(c.how[2], view.STRINGS.gated_how_gate.ja)
	end
	-- no group read (nil): as a works, the line of before
	T.eq(#model(nil).cards[1].how, 2)
end)

------------------------------------------------------------------------
-- the draft's notes never shown
------------------------------------------------------------------------

T.test("texts: no 【要確認】, TO CONFIRM or {p..} placeholder of the draft in what the player sees", function()
	local function check(where, s)
		if type(s) ~= "string" then return end
		for _, w in ipairs({ "【", "要確認", "TO CONFIRM", "{p", "バニラのまま", "罰" }) do T.eq(s:find(w, 1, true), nil, where .. ": " .. w) end
	end
	for k, v in pairs(f.strings) do check(k, v.ja); check(k, v.en) end
	for k, v in pairs(f.runtimeStrings) do check(k, v.ja); check(k, v.en) end
	check("description", f.description.ja); check("description", f.description.en)
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local function walk(t, path)
		for k, v in pairs(t) do
			if type(v) == "string" then check(path .. "." .. tostring(k), v) elseif type(v) == "table" then walk(v, path .. "." .. tostring(k)) end
		end
	end
	walk(tabs, "tabs")
	-- the description in the draft's words (the boost by group; the raw
	-- industries' through workers and food, U6)
	T.truthy(f.description.ja:find("加工産業の増産はバニラのブースターと同じく", 1, true))
	T.eq(f.description.ja:find("原料産業は食品・繊維・紙の工場と同じ", 1, true), nil, "the bridge's words gone")
	T.truthy(f.description.ja:find("原料産業の増産は労働者の定員を増やし", 1, true))
	T.truthy(f.description.en:find("raw industry the boost raises the number of workers", 1, true))
	T.eq(f.description.ja:find("板材", 1, true), nil, "the cargo of before")
	-- the agreed words (D-20261118-18 and the rest): 「ペナルティ」 in the how
	-- texts, saying whose (D4: the industry gets none)
	T.truthy(view.STRINGS.boost_how.ja:find("産業にペナルティは付きません", 1, true))
	T.truthy(view.STRINGS.how.ja:find("産業にペナルティは付きません", 1, true))
	T.eq(view.STRINGS.boost_how.ja:find("ペナルティはありません", 1, true), nil)
	T.eq(view.STRINGS.how.ja:find("ペナルティはありません", 1, true), nil)
	-- not the raw boost's (D-20261120-26, 2026-11-21: without workers it does not work)
	T.eq(view.STRINGS.boost_how_raw.ja:find("ペナルティ", 1, true), nil)
	T.eq(view.STRINGS.boost_how_raw.en:find("nothing worse", 1, true), nil)
	T.eq(view.STRINGS.install.ja, "{1} で導入")
end)

-- the raw boost's food as the code takes it since 19ea3f3 (raw_boost.lua
-- M.allowedFoods: only the foods the map's economy shows), so the four
-- foods are not listed as if every map had them; the window is named as
-- vanilla's (産業ウィンドウ, its parts セクション / section)
T.test("texts: the raw boost's food is one the map's climate has; the industry window's sections", function()
	-- マップ, as vanilla's menus say (aom-text, 2026-11-26)
	for _, t in ipairs({ f.description, view.STRINGS.boost_how_raw }) do
		T.truthy(t.ja:find("そのマップの気候で手に入り", 1, true), t.ja)
		T.eq(t.ja:find("地図", 1, true), nil, t.ja)
		T.truthy(t.en:find("any one of the foods the map's climate has that it does not make", 1, true), t.en)
		T.eq(t.ja:find("魚・肉・野菜・缶詰", 1, true), nil)
		T.eq(t.en:find("fish, meat, vegetables and canned food", 1, true), nil)
	end
	T.truthy(f.description.ja:find("産業ウィンドウの「公害対策」「増産」「在庫の増強」のセクションから", 1, true))
	T.truthy(f.description.en:find("\"Storage\" sections fit", 1, true))
end)

-- storage enlarges every stock of the industry (D-20261126-27, replacing
-- D-20261116-70): the section's how and the AoM window's row say all of
-- them, and no player's text keeps the old note that a raw industry's
-- vanilla booster stock stays
T.test("texts: storage's how and the AoM window's row say every stock (D-20261126-27), no booster stock left out", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local how = view.STRINGS.storage_how
	T.truthy(how.ja:find("^産業のすべての在庫を、レベルごとに ×1.5、×2、×2.5 にします。貨物も取引量も要りません。"), how.ja)
	T.truthy(how.en:find("^All of the industry's stocks x1.5, x2 or x2.5 by level. Neither cargo nor trade volume is needed;"), how.en)
	local rows
	local function walk(t, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if type(t.title) == "table" and t.title.ja == "在庫の増強" and type(t.rows) == "table" then rows = t.rows end
		for _, v in pairs(t) do walk(v, seen) end
	end
	walk(tabs, {})
	T.truthy(rows, "the storage table")
	T.truthy(rows[1].res.ja:find("レベル1・2・3で、産業のすべての在庫が50%・100%・150%増えます。貨物も取引量も要りません。設置費は、そのレベルの維持費の2年分です。", 1, true), rows[1].res.ja)
	T.truthy(rows[1].res.en:find("Levels 1, 2 and 3 enlarge all of the industry's stocks by 50%, 100% and 150%. It needs neither cargo nor trade volume. The fitting cost is two years of the level's upkeep;", 1, true), rows[1].res.en)
	-- the row's words are the model's numbers
	local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"
	T.eq(#storage.STEPS, 3)
	for lv, m in ipairs({ 1.5, 2, 2.5 }) do T.eq(storage.multiplier(lv), m, "level " .. lv) end
	T.eq(storage.COST_MONTHS, 24)
	local texts = { how.ja, how.en, rows[1].res.ja, rows[1].res.en }
	for _, k in ipairs({ "boost_how_raw", "gated_how_boost_raw", "food_rule", "gated_how_storage" }) do
		local s = view.STRINGS[k]
		if s then texts[#texts + 1] = s.ja; texts[#texts + 1] = s.en end
	end
	for _, t in ipairs(texts) do
		for _, old in ipairs({ "ブースターの貨物の在庫", "などの在庫はそのまま", "vanilla booster cargo", "booster stock" }) do
			T.eq(t:find(old, 1, true), nil, old .. ": " .. t)
		end
	end
end)

-- the raw boost's tooltip says the vanilla boosters work as before (told
-- there only since D-20261225-12): "stay as they are" read as their stock not
-- growing, which storage now does (D-20261126-27)
T.test("texts: the raw boost's tooltip says the vanilla boosters work as before", function()
	local s = view.STRINGS.boost_how_raw
	T.truthy(s.ja:find("原料産業がもともと持つバニラのブースター（炭鉱の道具など）も、そのまま効きます。", 1, true), s.ja)
	T.truthy(s.en:find("(tools at a coal mine and the like) work as before.", 1, true), s.en)
	T.eq(s.ja:find("はそのままです", 1, true), nil); T.eq(s.en:find("stay as they are", 1, true), nil)
end)

-- two foods or more (D-20261126-26 (4)): the section's food rule and the
-- AoM window's food row both say each is consumed but the boost stays one
-- food's
T.test("texts: the food rule and the AoM window's food row say two foods are both consumed, the boost one food's", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local food
	local function walk(t, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if type(t.cond) == "table" and t.cond.ja == "原料産業の食料" then food = t.res end
		for _, v in pairs(t) do walk(v, seen) end
	end
	walk(tabs, {})
	T.truthy(food, "the food row")
	local rule = view.STRINGS.food_rule
	for _, w in ipairs({ "2種類以上を届けると", "それぞれの量ずつ消費", "1種類分" }) do T.truthy(rule.ja:find(w, 1, true), rule.ja) end
	for _, w in ipairs({ "each is consumed", "no bigger than with one" }) do T.truthy(rule.en:find(w, 1, true), rule.en) end
	T.truthy(food.ja:find("2種類以上を届けると、どれも消費されますが、効き目は増えません。", 1, true), food.ja)
	T.truthy(food.en:find("Deliver two or more and all of them are consumed, but the boost is no bigger. ", 1, true), food.en)
	-- beverages joined the foods at tinned food's amount (D-20261202-08),
	-- and a late food's effect on the town is told here only
	-- (D-20261202-11): aom-text's approved wording
	T.truthy(food.ja:find("魚と野菜は肉の2倍、缶詰と飲料は半分の量です。", 1, true), food.ja)
	T.truthy(food.en:find("Fish and vegetables take twice as much as meat, canned food and beverages half. ", 1, true), food.en)
	T.truthy(food.ja:find("期限を過ぎて届くと、近くの町の「配達」の評価が下がります$"), food.ja)
	T.truthy(food.en:find("Food that arrives past its deadline lowers the delivery rating of a nearby town$"), food.en)
end)
