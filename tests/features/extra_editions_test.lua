-- aom_window's extra editions (extras.lua, paper_ui.lua, paper.css.lua):
-- one window per milestone of the company, by day; its paper's figures,
-- names and days from the save; the form without a picture; nothing for a
-- rating while express fares are off. The window's way through the game
-- (after the events, once, the marks) is tested in aom_window_test.lua.
local T = ...

local ROOT = "hummer_age_of_mobility::/features/aom_window/"
local extras = require(ROOT .. "extras.lua")
local company = require(ROOT .. "company.lua")
local texts = require(ROOT .. "extra_text.lua")
local tabs = require(ROOT .. "tabs.lua")
local ui = require(ROOT .. "ui.lua")
local text = require "hummer_age_of_mobility::/core/text.lua"

local LANGS = require("hummer_age_of_mobility::/core/l10n.lua").LANGS
local TIER = { ja = { express = "急行", limited = "特急", super = "超特急" }, en = { express = "Express", limited = "Limited express", super = "Super express" } }

local function mark(n, kmh, y, m, d, more)
	local e = { n = n, kmh = kmh, y = y, m = m, d = d, model = "a.mdl", name = "Saved", line = "Main line" }
	for k, v in pairs(more or {}) do e[k] = v end
	return e
end

local function full()
	return company.clean({ marks = {
		express = mark(1, 58.6, 1908, 4, 1), speed100 = mark(2, 100, 1926, 8, 14), limited = mark(3, 84.2, 1937, 6, 1),
		speed200 = mark(4, 203.6, 1968, 5, 23), super = mark(5, 163.2, 1993, 9, 1), speed300 = mark(6, 301.8, 2018, 3, 9) } })
end

local function input(key, more)
	local lang = more and more.lang or "ja"
	local t = { event = key, company = full(), lang = lang,
		ui = function(k) return tabs.UI[k][lang] or tabs.UI[k].en end,
		tierName = function(tier) return (TIER[lang] or TIER.en)[tier] end,
		nameOf = function(e) return e.model and "Now " .. e.model or e.name end,
		pictureOf = function(e) return e.model and e.model .. ".png" or nil end,
		dateText = function(e) return e.y .. "/" .. e.m .. "/" .. e.d end }
	for k, v in pairs(more or {}) do t[k] = v end
	return t
end

local function has(tree, s, seen)
	seen = seen or {}
	if type(tree) ~= "table" or seen[tree] then return tree == s end
	seen[tree] = true
	for _, v in pairs(tree) do if has(v, s, seen) then return true end end
	return false
end

T.test("every milestone has an edition with every text in Japanese and English", function()
	T.eq(table.concat(extras.ORDER, " "), "extra_express extra_limited extra_super extra_speed100 extra_speed200 extra_speed300")
	local n = 0
	for _, key in ipairs(company.ORDER) do
		for _, f in ipairs({ "kind", "headline", "subhead", "title", "body", "button" }) do
			for _, lang in ipairs({ "ja", "en" }) do T.truthy(#texts[key][f][lang] > 0, key .. " " .. f .. " " .. lang) end
		end
	end
	for k in pairs(extras.runtimeStrings()) do
		n = n + 1
		T.truthy(k:find("^[a-z0-9_]+$"), k)
	end
	T.eq(n, 36)
end)

T.test("due: by day, each once, none of the ratings with express fares off, none skipped", function()
	local c, seen, got = full(), {}, {}
	while true do
		local key = extras.due(c, true, seen, nil)
		if not key then break end
		got[#got + 1], seen[key] = key, true
	end
	T.eq(table.concat(got, " "), "extra_express extra_speed100 extra_limited extra_speed200 extra_super extra_speed300")
	T.eq(extras.due(c, false, nil, nil), "extra_speed100")
	T.eq(extras.due(c, false, { extra_speed100 = true }, { extra_speed200 = true }), "extra_speed300")
	T.eq(extras.due(c, true, T.mock.userdata({}), "x"), "extra_express")
	T.eq(extras.due(company.clean(nil), true), nil, "a new game")
	c.marks.express.skipped = true
	T.eq(extras.due(c, true), "extra_speed100")
end)

T.test("popup: the texts as they are, the figures and names of the save, in the era popup's shape", function()
	local forms = { express = "side", limited = "past", super = "front", speed100 = "record", speed200 = "record", speed300 = "front" }
	for _, lang in ipairs({ "ja", "en" }) do
		for key, m in pairs(extras.MARK) do
			local p = extras.popup(input(key, { lang = lang }))
			local t, e = texts[m], full().marks[m]
			T.eq(p.event, key)
			T.eq(p.title, lang == "ja" and "号外" or "Extra!")
			T.eq(p.heading, t.kind[lang])
			T.eq(p.paper.headline, t.headline[lang]); T.eq(p.paper.subhead, t.subhead[lang])
			T.eq(#p.sections, 1)
			T.eq(p.sections[1].label, t.title[lang]); T.eq(p.sections[1].lines[1], t.body[lang])
			T.eq(p.button, t.button[lang])
			T.eq(p.paper.form, forms[m])
			T.eq(p.paper.vehicle, "Now a.mdl"); T.eq(p.paper.line, "Main line")
			T.eq(p.paper.picture, "a.mdl.png")
			T.eq(p.paper.value, string.format("%.1f", e.kmh))
			T.eq(p.paper.label, tabs.UI[company.KMH[m] and "extra_top_speed" or "extra_service"][lang])
			T.eq(p.paper.reached, company.KMH[m])
			T.eq(p.pending, nil)
		end
	end
	T.eq(extras.popup(input("extra_super", { pending = "extra_super" })).pending, "extra_super")
	T.eq(extras.popup(input("extra_super", { pending = "extra_express" })).pending, nil)
	T.eq(extras.popup(input("pcc")), nil)
	T.eq(extras.popup(input(nil)), nil)
	T.eq(extras.popup(input("extra_super", { company = company.clean({}) })), nil, "not reached")
end)

-- (a text without a translation falls back to English: core/l10n_test.lua)
T.test("popup: in a translated language, the translation file's texts", function()
	local de = dofile(T.root .. "/content/translations/de.lua")
	local ui = function(k) return text.get("aom_window", k, tabs.UI[k], "de") end
	for key, m in pairs(extras.MARK) do
		local p = extras.popup(input(key, { lang = "de", ui = ui }))
		local function check(shown, k, en)
			T.truthy(de[k], "not in de.lua: " .. k)
			T.eq(shown, de[k].text, k)
			T.truthy(shown ~= en, k .. ": not the English")
		end
		local shown = { kind = p.heading, headline = p.paper.headline, subhead = p.paper.subhead,
			title = p.sections[1].label, body = p.sections[1].lines[1], button = p.button }
		for _, f in ipairs({ "kind", "headline", "subhead", "title", "body", "button" }) do
			check(shown[f], text.runtimeKey("aom_window", key .. "_" .. f), texts[m][f].en)
		end
		local label = company.KMH[m] and "extra_top_speed" or "extra_service"
		check(p.paper.label, text.key("aom_window", label), tabs.UI[label].en)
	end
end)

T.test("popup: only the limited express's paper has the company's way so far; the milestones before it, the oldest first", function()
	for key in pairs(extras.MARK) do T.eq(extras.popup(input(key)).paper.past ~= nil, key == "extra_limited", key) end
	local past = extras.popup(input("extra_limited")).paper.past
	T.eq(past.title, "会社の歩み")
	T.eq(#past.rows, 2)
	T.eq(past.rows[1].name, "急行"); T.eq(past.rows[1].date, "1908/4/1")
	T.eq(past.rows[2].name, "時速100km"); T.eq(past.rows[2].date, "1926/8/14")
	T.eq(extras.popup(input("extra_limited", { lang = "en" })).paper.past.rows[2].name, "100 km/h")
	T.eq(extras.popup(input("extra_limited", { company = company.clean({ marks = { limited = mark(1, 84, 1930, 1, 1) } }) })).paper.form, "side")
	local alone = company.clean({ marks = { limited = mark(1, 84, 1930, 1, 1) } })
	T.eq(extras.popup(input("extra_limited", { company = alone })).paper.past, nil, "the first of all: none")
end)

T.test("popup: no picture: the speed in its place; no line: none named", function()
	local c = full()
	for _, m in ipairs(company.ORDER) do c.marks[m].model, c.marks[m].line = nil, nil end
	for key in pairs(extras.MARK) do
		local p = extras.popup(input(key, { company = c })).paper
		T.eq(p.form, "figures"); T.eq(p.picture, nil); T.eq(p.past, nil)
		T.eq(p.vehicle, "Saved"); T.eq(p.line, nil)
	end
end)

T.test("popup: a test view shows a milestone not reached with sample figures, with or without a picture, and leaves the save's table", function()
	local none = company.clean({})
	for key in pairs(extras.MARK) do
		T.eq(extras.popup(input(key, { company = none, test = {} })).paper.form, "figures", "no train to picture")
		T.truthy(extras.popup(input(key, { company = none, test = { model = "b.mdl" } })).paper.picture)
		T.eq(extras.popup(input(key, { test = { noPicture = true } })).paper.form, "figures")
	end
	T.eq(next(none.marks), nil)
	T.eq(extras.popup(input("extra_super", { test = {} })).paper.value, "163.2")
	T.eq(#extras.popup(input("extra_limited", { company = none, test = { model = "b" } })).paper.past.rows, 2)
end)

T.test("buttons: by day, named by year and milestone", function()
	local b = extras.buttons(full(), true, input("extra_express"))
	T.eq(#b, 6)
	T.eq(b[1].key, "extra_express"); T.eq(b[1].label, "1908年　急行")
	T.eq(b[2].label, "1926年　時速100km")
	T.eq(extras.buttons(full(), true, input("extra_express", { lang = "en" }))[2].label, "1926: 100 km/h")
	T.eq(#extras.buttons(full(), false, input("extra_express")), 3)
	T.eq(#extras.buttons(company.clean(nil), true, input("extra_express")), 0)
end)

T.test("records: both with train, line and year; a dash without one; the average running speed only while express fares are on", function()
	local c = full()
	c.speed = mark(nil, 301.84, 2018, 3, 9)
	local r = extras.records(c, true, input("extra_express"))
	T.eq(r.title, "会社の最高記録"); T.eq(#r.items, 2)
	local a, b = r.items[1], r.items[2]
	T.eq(a.title, "最高速度"); T.eq(a.value, "301.8"); T.eq(a.unit, "km/h"); T.eq(a.picture, "a.mdl.png")
	T.eq(a.vehicle, "Now a.mdl"); T.eq(a.line, "Main line"); T.eq(a.year, "2018年")
	T.eq(a.tip, "この会社の列車が、これまでに実際に出した最高の速度です。")
	T.eq(b.title, "最高営業速度"); T.eq(b.value, "—"); T.eq(b.unit, nil); T.eq(b.vehicle, nil); T.eq(b.year, nil)
	T.eq(#extras.records(c, false, input("extra_express")).items, 1)
	T.eq(extras.records(company.clean(nil), true, input("x", { lang = "en" })).items[1].value, "—")
	-- in the tab: over everything else, every widget in the tree
	local statsUi = require(ROOT .. "stats_ui.lua")
	local statsView = require(ROOT .. "stats_view.lua")
	local model = statsView.model(nil, "ja", input("x").ui)
	local function tree(recs)
		local B = T.mock.builtin()
		local root = statsUi.content(B.b, model, {}, {}, ui, recs)
		T.eq(#B.outside(root), 0, table.concat(B.outside(root), " | "))
		return B.tree(root)
	end
	local t = tree(r)
	for _, s in ipairs({ "会社の最高記録", "301.8", a.tip, b.tip, "a.mdl.png", "Main line", "2018年" }) do T.truthy(has(t, s), s) end
	T.truthy(has(t.children[1], "会社の最高記録"), "the first card")
	T.eq(has(t.children[1], model.t1.title), false); T.truthy(has(t.children[3], model.t1.title), "the others in their order")
	T.eq(has(tree(nil), "会社の最高記録"), false)
end)

-- the width of a record's texts on the statistics tab (window.css.lua)
local function recordWidth()
	local rules = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then return { makeAdder = function() return function(sel, t) rules[sel] = t end end } end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	local r = rules["Window!aom-window TextView!aom-stat-rec-line"]
	T.eq(r.textAutoWrap, true)
	return r.maxSize[1]
end
local BODY = { small = 14, medium = 17, large = 19 }

local function topSpeed(more, given)
	local c = full()
	c.speed, c.service = mark(nil, 287.4, 1998, 3, 9, more), mark(nil, 163.2, 1993, 9, 1, more)
	return extras.records(c, true, input("x", given))
end

T.test("records: the top speed's two stations behind its line's name; without them, or with half of them, as before", function()
	local ends = { line = "東西本線", from = "新大阪", to = "岡山" }
	local r = topSpeed(ends)
	T.eq(r.items[1].line, "東西本線（新大阪 → 岡山）"); T.eq(r.items[1].leg, nil); T.eq(r.items[1].year, "1998年")
	T.eq(r.items[2].line, "東西本線", "not on the average running speed"); T.eq(r.items[2].leg, nil)
	T.eq(topSpeed({ from = "Leeds", to = "York" }, { lang = "en", font = "large" }).items[1].line, "Main line (Leeds → York)")
	-- (a name is no pattern and no place to fill in)
	T.eq(topSpeed({ line = "%1 {2}", from = "{1}", to = "100%" }, { lang = "en" }).items[1].line, "%1 {2} ({1} → 100%)")
	for i, x in ipairs({ {}, { from = "Leeds" }, { to = "York" } }) do
		local a = topSpeed(x).items[1]
		T.eq(a.line, "Main line", "half " .. i); T.eq(a.leg, nil)
	end
	local c = full()
	c.speed = company.clean({ speed = { kmh = 90, from = "Leeds", to = "York" } }).speed
	local a = extras.records(c, true, input("x")).items[1]
	T.eq(a.line, nil, "no line, no stations"); T.eq(a.leg, nil)
	-- the editions say nothing of them
	c = full()
	c.speed = mark(nil, 301, 2018, 3, 9, ends)
	for _, key in ipairs(extras.ORDER) do
		local p = extras.popup(input(key, { company = c }))
		T.eq(has(p, "新大阪"), false); T.eq(p.paper.line, "Main line")
	end
end)

T.test("records: line and stations in one line when they fit, else the stations in a row of their own; every name whole, in 13 languages at every text size", function()
	local W = require(ROOT .. "text_width.lua")
	local room = recordWidth()
	T.eq(extras.REC_LINE_W, room, "the width the sheet gives")
	local statsUi = require(ROOT .. "stats_ui.lua")
	local model = require(ROOT .. "stats_view.lua").model(nil, "ja", input("x").ui)
	local names = {
		{ line = "Main line", from = "Leeds", to = "York", rows = 1 },
		{ line = "Newcastle upon Tyne - Edinburgh Waverley Express", from = "Newcastle upon Tyne Central Station", to = "Edinburgh Waverley Station", rows = 2 },
		{ line = ("Frankfurt am Main - Bremerhaven "):rep(4) .. "1", from = ("Санкт-Петербург Главный "):rep(4) .. "2", to = ("Łódź Fabryczna "):rep(5) .. "3", rows = 2 },
		{ line = ("東京国際空港連絡急行線"):rep(5), from = ("新大阪中央駅"):rep(5), to = ("岡山貨物"):rep(6), rows = 2, cjk = true },
		{ line = ("서울특별시 부산광역시 "):rep(5) .. "1", from = ("부산항만역"):rep(5), to = ("서울중앙역"):rep(5), rows = 2, cjk = true },
	}
	for _, lang in ipairs(LANGS) do
		for font, size in pairs(BODY) do
			local ui2 = function(k) return text.get("aom_window", k, tabs.UI[k], lang) end
			for i, n in ipairs(names) do
				local what = lang .. " " .. font .. " " .. i
				local r = topSpeed(n, { lang = lang, font = font, ui = ui2 })
				local a = r.items[1]
				if n.rows == 1 then
					T.eq(a.leg, nil, what)
					T.truthy(W.oneLine(a.line, lang, size) <= room, what)
					for _, s in ipairs({ n.line, n.from .. " → " .. n.to }) do T.truthy(a.line:find(s, 1, true), what) end
				else
					T.eq(a.line, n.line, what); T.eq(a.leg, n.from .. " → " .. n.to, what)
				end
				-- what the game may not break is never wider than the column
				for _, s in ipairs({ a.line, a.leg }) do
					for word in s:gmatch("[^ ]+") do
						if not n.cjk then T.truthy(W.drawn(word, lang, size) <= room, what .. " " .. word) end
					end
				end
				local B = T.mock.builtin()
				local tree = B.tree(statsUi.content(B.b, model, {}, {}, ui, r))
				T.truthy(has(tree, a.line), what)
				if a.leg then T.truthy(has(tree, a.leg), what) end
				T.eq(r.items[2].line, n.line, what); T.eq(r.items[2].leg, nil)
			end
			-- at the edge: a letter more goes to the second row, none is lost
			local before
			for k = 1, 90 do
				local a = topSpeed({ line = ("a"):rep(k), from = "B", to = "C" }, { lang = lang, font = font, ui = ui2 }).items[1]
				local whole = text.fill(ui2("st_group_with"), ("a"):rep(k), "B → C")
				T.eq(a.leg == nil, W.oneLine(whole, lang, size) <= room, lang .. " " .. font .. " " .. k)
				if before == false then T.truthy(a.leg, "never back to one line") end
				before = a.leg == nil
			end
			T.eq(before, false)
		end
	end
	-- a text size that cannot be read: as the large one
	local n = { line = ("a"):rep(60), from = "B", to = "C" }
	T.truthy(topSpeed(n, { lang = "en", font = "large" }).items[1].leg)
	T.truthy(topSpeed(n, { lang = "en" }).items[1].leg)
	T.eq(topSpeed(n, { lang = "en", font = "small" }).items[1].leg, nil)
end)

T.test("a line's width as the game's wrap counts it: each piece up to where it may break rounded up to a half", function()
	local W = require(ROOT .. "text_width.lua")
	T.eq(W.oneLine("", "en", 17), 0)
	local function up(s, lang) return math.ceil(W.drawn(s, lang, 17) * 2 - 1e-9) / 2 end
	T.near(W.oneLine("Leeds", "en", 17), up("Leeds", "en"), 1e-9)
	T.near(W.oneLine("Leeds York-Hull", "en", 17), up("Leeds ", "en") + up("York-", "en") + up("Hull", "en"), 1e-9)
	T.near(W.oneLine("한국 a", "ko", 17), up("한", "ko") + up("국", "ko") + up(" ", "ko") + up("a", "ko"), 1e-9)
	T.truthy(W.oneLine("\255\254", "en", 17) >= 0, "not UTF-8: no error")
end)

T.test("records: a test view's names in place of the record's, the record as it was", function()
	local c = full()
	c.speed, c.service = mark(nil, 287.4, 1998, 3, 9, { from = "P", to = "Q" }), mark(nil, 163.2, 1993, 9, 1)
	local function shown(test, own) return extras.records(own or c, true, input("x", { lang = "en", test = test })).items end
	local a = shown({ line = "L", from = "A", to = "B" })
	T.eq(a[1].line, "L (A → B)"); T.eq(a[1].value, "287.4"); T.eq(a[2].line, "Main line")
	T.eq(shown({ line = "L" })[1].line, "L", "no stations given: the look without them")
	T.eq(shown({ from = "A", to = "B" })[1].line, "Main line (A → B)")
	T.eq(c.speed.line, "Main line"); T.eq(c.speed.from, "P")
	-- a company without a record: figures of a sample
	a = shown({ line = "L", from = "A", to = "B" }, company.clean(nil))
	T.eq(a[1].line, "L (A → B)"); T.eq(a[1].value, "301.8"); T.eq(a[2].value, "—")
	T.eq(shown(nil, company.clean(nil))[1].value, "—")
	T.eq(extras.SAMPLE.speed300.line, nil)
end)

T.test("the paper: every widget in its tree, the figures and names on it, every class with a rule", function()
	local rules = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then return { makeAdder = function() return function(sel, t) rules[sel] = t end end } end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/paper.css.lua", "t", env))()
	env.data()
	local function styled(cls)
		for sel in pairs(rules) do if sel:sub(-#cls - 1) == "!" .. cls then return true end end
		return false
	end
	for key, m in pairs(extras.MARK) do
		for _, bare in ipairs({ false, true }) do
			local pop = extras.popup(input(key, { test = { noPicture = bare } }))
			local B = T.mock.builtin()
			local root = ui.eraPopup(B.b, pop, {}, { open = {} })
			T.eq(#B.outside(root), 0, key .. ": " .. table.concat(B.outside(root), " | "))
			local tree = B.tree(root)
			for _, s in ipairs({ pop.paper.headline, pop.paper.subhead, pop.paper.date, pop.paper.value, "Now a.mdl", "Main line", texts[m].title.ja, texts[m].body.ja }) do
				T.truthy(has(tree, s), key .. " shows " .. s)
			end
			T.eq(has(tree, "a.mdl.png"), not bare)
			local function classes(t, seen)
				if type(t) ~= "table" or seen[t] then return end
				seen[t] = true
				if type(t.meta) == "table" and t.meta.class then
					for cls in t.meta.class:gmatch("aom%-xt%-[%w%-]+") do T.truthy(styled(cls), "no rule for " .. cls) end
				end
				for _, v in pairs(t) do classes(v, seen) end
			end
			classes(tree, {})
		end
	end
	-- every picture leaves its words room, the largest text size too
	for sel, t in pairs(rules) do
		if sel:find("photo%-%w+$") and t.size then T.truthy(t.size[2] >= 100, sel .. " " .. t.size[2]) end
	end
	-- and the words their line at the large text size (headline 34, the line
	-- under it 21, the way so far 17; bold a little wider than Regular)
	local px = require(ROOT .. "text_width.lua").px
	for m, t in pairs(texts) do
		for _, lang in ipairs({ "ja", "en" }) do
			T.truthy(px(t.headline[lang], lang, 34) * 1.05 <= 524, m .. " headline " .. lang)
			T.truthy(px(t.subhead[lang], lang, 21) <= 524, m .. " subhead " .. lang)
		end
	end
	T.truthy(px("Average running speed", "en", 17) <= rules["Window!aom-era-window !aom-xt-column-side"].maxSize[1])
	local function rule(font, sel) return rules["!font-" .. font .. " Window!aom-era-window " .. sel] end
	for font, z in pairs({ small = { body = 14, note = 12 }, medium = { body = 17, note = 15 }, large = { body = 19, note = 17 } }) do
		-- the train and its line each a line of their own under the picture
		for _, form in ipairs({ "side", "past", "record" }) do
			for lang, names in pairs({ ja = { "LNER クラス A4", "ロンドン - マンチェスター" }, en = { "Shinkansen Series 0", "London - Manchester" } }) do
				for _, s in ipairs(names) do T.truthy(px(s, lang, z.note) <= rule(font, "!aom-xt-caption-" .. form).maxSize[1], font .. " " .. form .. " " .. s) end
			end
		end
		-- the front form's last line: the speed's place is its own, the names have the rest
		local names, speed = rule(font, "!aom-xt-foot-names"), rule(font, "!aom-xt-foot-speed")
		T.eq(names.maxSize[1], names.minSize[1]); T.eq(speed.maxSize[1], speed.minSize[1])
		T.truthy(names.maxSize[1] + speed.maxSize[1] + 12 <= 524, font)
		for _, lang in ipairs({ "ja", "en" }) do
			for _, k in ipairs({ "extra_service", "extra_top_speed" }) do T.truthy(px(tabs.UI[k][lang], lang, z.note) <= speed.maxSize[1], font .. " " .. k) end
			T.truthy(px("301.8", lang, z.body) * 1.05 + 5 + px("km/h", lang, z.body) <= speed.maxSize[1])
			for _, s in ipairs(lang == "ja" and { "新幹線500系", "ロンドン - マンチェスター" } or { "TGV Duplex", "Fuxing Hao CR400AF", "Newcastle upon Tyne - Edinburgh" }) do
				T.truthy(px(s, lang, z.note) <= names.maxSize[1], font .. " " .. s)
			end
		end
	end
	local side = rules["!font-large Window!aom-era-window !aom-xt-column-past"].maxSize[1]
	T.truthy(px("Limited expressSeptember 30, 1926", "en", 17) <= side, "the way so far: " .. px("Limited expressSeptember 30, 1926", "en", 17))
end)

-- meta.tooltip breaks at "\n" only. The longest line the window's tooltips
-- had is 403 at 19 (chip_no_town_tip); here the longest sentence that
-- stands in one line (625), well inside the 800 base wraps its own
-- tooltips at
local TIP_W = 640
T.test("the records' tooltips: no line wider than the limit, in both languages at every text size", function()
	local px = require(ROOT .. "text_width.lua").px
	for _, key in ipairs({ "stats_rec_speed_tip", "stats_rec_service_tip" }) do
		for _, lang in ipairs({ "ja", "en" }) do
			for _, size in ipairs({ 14, 17, 19 }) do
				for l in (tabs.UI[key][lang] .. "\n"):gmatch("(.-)\n") do
					T.truthy(px(l, lang, size) <= TIP_W, key .. " " .. lang .. " " .. size .. ": " .. math.floor(px(l, lang, size)) .. " " .. l)
				end
			end
		end
	end
end)

-- The paper's boxes as the game lays them out, from the sheet's rules at a
-- text size (measured on its frames, build 40464, 2026-12-26): padding and
-- border are added outside a size; a text's line stands its font's ascent
-- and descent high, each rounded up to a half (Korean and Chinese are drawn
-- at 0.81 of the size, rounded to a half); a column in a Component is as wide as
-- its widest child, at the box's left, unless a child stretches (gravity
-- -1), and only then are the others centred or put right in the box
local FONT = {
	small = { ["title-0"] = 36, ["title-1"] = 29, ["title-2"] = 23, headline = 16, body = 14, annotation = 12 },
	medium = { ["title-0"] = 39, ["title-1"] = 32, ["title-2"] = 26, headline = 19, body = 17, annotation = 15 },
	large = { ["title-0"] = 41, ["title-1"] = 34, ["title-2"] = 28, headline = 21, body = 19, annotation = 17 },
}
local function lineHeight(size, lang)
	local cjk = lang == "ja" or lang == "ko" or lang == "zh_CN" or lang == "zh_TW"
	if cjk and lang ~= "ja" then size = math.floor(size * 0.81 * 2 + 0.5) / 2 end
	local function up(x) return math.ceil(x * 2 - 1e-9) / 2 end
	return up(size * (cjk and 1.069 or 0.987)) + up(size * (cjk and 0.293 or 0.213))
end
local function sheet()
	local rules = {}
	local env = setmetatable({}, { __index = _G })
	env.require = function() return { makeAdder = function() return function(sel, t) rules[sel] = t end end } end
	assert(loadfile(T.root .. "/content/features/aom_window/paper.css.lua", "t", env))()
	env.data()
	return rules
end
local function style(t, rules, font)
	local p = {}
	for cls in (t.meta and t.meta.class or ""):gmatch("aom%-xt%-[%w%-]+") do
		for _, el in ipairs({ "", t.w }) do
			for _, pre in ipairs({ "", "!font-" .. font .. " " }) do
				for k, v in pairs(rules[pre .. "Window!aom-era-window " .. el .. "!" .. cls] or {}) do p[k] = v end
			end
		end
	end
	return p
end
-- what padding, border and margin add across (side 2, 4) or down (1, 3)
local function around(p, a, z)
	local n = 0
	for _, k in ipairs({ "padding", "borderWidth", "margin" }) do if p[k] then n = n + p[k][a] + p[k][z] end end
	return n
end
-- the height t takes; boxes: called with each fixed box's class, height and
-- what is in it
local function height(t, rules, font, lang, boxes)
	local p, inner = style(t, rules, font), 0
	if t.w == "TextView" then
		inner = FONT[font][t.meta.class:match("font%-scale%-([%w%-]+)")] 
		inner = lineHeight(inner, lang)
	elseif t.w == "BoxLayout" then
		for _, x in ipairs(t.children) do
			local h = height(x, rules, font, lang, boxes)
			inner = t.orientation == "v" and inner + h or math.max(inner, h)
		end
	elseif t.layout then
		inner = height(t.layout, rules, font, lang, boxes)
	end
	if p.size and p.size[2] >= 0 then
		if t.layout then boxes(t.meta.class, p.size[2], inner) end
		inner = p.size[2]
	end
	return inner + around(p, 1, 3)
end
-- the least width t takes (a text's not known here: 0)
local function width(t, rules, font)
	local p, inner = style(t, rules, font), 0
	for _, x in ipairs(t.w == "BoxLayout" and t.children or { t.layout }) do
		local w = width(x, rules, font)
		inner = t.orientation == "h" and inner + w or math.max(inner, w)
	end
	local fixed = p.minSize and p.minSize[1] or -1
	return (fixed >= 0 and fixed or inner) + around(p, 2, 4)
end
local function walk(t, f)
	f(t)
	if t.layout then walk(t.layout, f) end
	for _, x in ipairs(t.children or {}) do walk(x, f) end
end
-- every form's page, with and without a picture, at every text size
local function pages(f)
	local rules = sheet()
	local b = setmetatable({ type = { Orientation = { Horizontal = "h", Vertical = "v" } } }, { __index = function(_, name)
		return function(p) p.w = name return p end
	end })
	local paperUi = require(ROOT .. "paper_ui.lua")
	-- three milestones before the limited express: the longest way so far
	local c = full()
	c.marks.speed200.n, c.marks.limited.n = 3, 4
	local n = 0
	for _, font in ipairs({ "small", "medium", "large" }) do
		for _, key in ipairs(extras.ORDER) do
			for _, bare in ipairs({ false, true }) do
				local p = extras.popup(input(key, { company = c, test = { noPicture = bare } })).paper
				if key == "extra_limited" and not bare then T.eq(#p.past.rows, 3) end
				f(paperUi.paper(b, p), rules, font, font .. " " .. key .. (bare and " without a picture" or ""), p)
				n = n + 1
			end
		end
	end
	T.eq(n, 36)
end

T.test("the paper's height: every form, with and without a picture, at every text size in every language: nothing runs over the page or a fixed box", function()
	pages(function(page, rules, font, what)
		for _, lang in ipairs(LANGS) do
			local seen = 0
			height(page, rules, font, lang, function(class, room, used)
				seen = seen + 1
				T.truthy(used <= room, what .. " " .. lang .. " " .. class .. ": " .. used .. " > " .. room)
			end)
			T.truthy(seen > 0)
		end
	end)
end)

T.test("the paper's height: only the limited express's page is higher, at the large text size, by what its three rows need; no picture is smaller", function()
	local most = 0
	pages(function(page, rules, font, what, p)
		local tall = p.form == "past" and font == "large"
		local size = style(page, rules, font).size
		T.eq(size[2], tall and 332 or 313, what)
		if tall then
			for _, lang in ipairs(LANGS) do
				height(page, rules, font, lang, function(class, _, used) if class:find("aom%-xt%-paper") then most = math.max(most, used) end end)
			end
		end
	end)
	T.truthy(most > 331 and most <= 332, "no more than needed: " .. most)
	local rules = sheet()
	for font, z in pairs({ small = { 176, 180, 196 }, medium = { 157, 161, 242 }, large = { 143, 148, 274 } }) do
		for form, w in pairs({ side = 328, past = 508 - z[3], record = 328, front = 524 }) do
			local photo = style({ w = "ImageView", meta = { class = "aom-xt-photo-" .. form } }, rules, font)
			T.eq(photo.size[1], w - 2, font .. " " .. form); T.eq(photo.size[2], (form == "front" and z[2] or z[1]) - 2, font .. " " .. form)
		end
	end
end)

T.test("the limited express's page at the large text size: with fewer milestones before it, the picture stays at the top and the figures in the middle", function()
	pages(function(page, rules, font, what, p)
		if p.form ~= "past" then return end
		local body
		for _, x in ipairs(page.layout.children) do if x.meta.class == "aom-xt-body" then body = x end end
		local photo, side = body.layout.children[1], body.layout.children[2]
		T.eq(style(photo, rules, font).gravity[2], 0, what)
		local z = style(side, rules, font)
		T.eq(z.gravity[2], 0.5, what)
		-- the room of three rows, whatever is in it
		T.eq(z.size and z.size[2] or -1, font == "large" and 189 or -1, what)
	end)
end)

T.test("the names: cut where the game's fonts say, and not when they fit", function()
	local W = require(ROOT .. "text_width.lua")
	-- names that fit their place, by the fonts of base/content/locale.zip:
	-- 230.3 of 234 px, 221.5 of 282 (Korean is drawn smaller), 282.1 of 524
	local function paper(key, lang, test) return extras.popup(input(key, { lang = lang, font = "large", test = test })).paper end
	T.eq(paper("extra_limited", "ja", { vehicle = "オーストリア連邦鉄道 1042形" }).vehicle, "オーストリア連邦鉄道 1042形")
	T.eq(paper("extra_super", "ko", { line = "프랑크푸르트 암 마인 – 브레머하펜 12" }).line, "프랑크푸르트 암 마인 – 브레머하펜 12")
	-- the longest beginning that fits with its ellipsis, 2 px kept free: worked
	-- out from the font files (hmtx) apart from text_width.lua, at 12, 15, 17
	local ROOM = { { 12, 312 }, { 15, 266 }, { 17, 234 } }
	for _, c in ipairs({
		{ "de", "Schnellzuglokomotive „Köln – Łódź“ der Königlich Preußischen Staatseisenbahnen",
			"Schnellzuglokomotive „Köln – Łódź“ der Königlich Preußi…", "Schnellzuglokomotive „Köln – Łódź“ d…", "Schnellzuglokomotive „Köln…" },
		{ "ru", "Электропоезд серии 0 сети Синкансэн – «Большой манёвр»",
			"Электропоезд серии 0 сети Синкансэн – «Большой м…", "Электропоезд серии 0 сети Синкан…", "Электропоезд серии 0 сети…" },
		{ "ja", "オーストリア連邦鉄道 1042形 – 急行用 電気機関車 ABC",
			"オーストリア連邦鉄道 1042形 – 急行用 電気機関車 ABC", "オーストリア連邦鉄道 1042形 – 急行…", "オーストリア連邦鉄道 1042…" },
		{ "ko", "프랑크푸르트 암 마인 – 브레머하펜 12 급행 열차 노선 서울 부산",
			"프랑크푸르트 암 마인 – 브레머하펜 12 급행 열차 노선 서울 부산", "프랑크푸르트 암 마인 – 브레머하펜 12 급행 열차 노…", "프랑크푸르트 암 마인 – 브레머하펜 1…" },
		{ "zh_CN", "普尔曼重型 28-1 型高级座席车 – 北京 上海 特别快车 第 12 号 列车",
			"普尔曼重型 28-1 型高级座席车 – 北京 上海 特别快车 第 12 号 列车", "普尔曼重型 28-1 型高级座席车 – 北京 上海 特别…", "普尔曼重型 28-1 型高级座席车 – 北…" },
		{ "zh_TW", "普爾曼重型 28-1 型高級座席車 – 台北 高雄 特別快車 第 12 號 列車",
			"普爾曼重型 28-1 型高級座席車 – 台北 高雄 特別快車 第 12 號 列車", "普爾曼重型 28-1 型高級座席車 – 台北 高雄 特別…", "普爾曼重型 28-1 型高級座席車 – 台…" },
	}) do
		for i, r in ipairs(ROOM) do T.eq(W.fit(c[2], c[1], r[1], r[2]), c[2 + i], c[1] .. " " .. r[1]) end
	end
	-- the widths themselves, from the font files
	for _, c in ipairs({ { "en", "–", 17, 9.86 }, { "en", "…", 17, 12.75 }, { "ja", "–", 17, 8.5 }, { "ja", "…", 17, 13.447 }, { "ja", "形", 17, 17 },
		{ "ko", "한", 17, 12.88 }, { "ko", "한", 15, 11.04 }, { "ko", "한", 12, 9.2 }, { "zh_CN", "重", 17, 14 }, { "zh_TW", "重", 15, 12 }, { "zh_TW", "重", 12, 10 } }) do
		T.near(W.drawn(c[2], c[1], c[3]), c[4], 1e-6, c[1] .. " " .. c[2] .. " " .. c[3])
	end
end)

T.test("the names: beside figures the train's under its picture, as wide as it, and the line's across the page; the other forms' in the places they had", function()
	pages(function(page, rules, font, what, p)
		local function place(s)
			local at
			walk(page, function(t)
				local c = t.layout and t.layout.orientation == "v" and t.layout.children or {}
				for _, x in ipairs(c) do if x.w == "TextView" and x.text == s then at = t end end
			end)
			return at, style(at, rules, font).maxSize[1]
		end
		local photo = p.picture and style({ w = "ImageView", meta = { class = "aom-xt-photo-" .. p.form } }, rules, font).size[1] + 2
		local vehicle, vw = place(p.vehicle)
		local line, lw = place(p.line)
		if p.form == "figures" then
			T.eq(vehicle, line); T.eq(vw, 524, what)
		elseif p.form == "front" then
			T.eq(vehicle, line); T.eq(vw, ({ small = 352, medium = 312, large = 282 })[font], what)
		else
			T.eq(vw, photo, what); T.eq(lw, 524, what)
			local last = page.layout.children[#page.layout.children]
			T.eq(last, line, what .. ": the line's name is the page's last")
		end
		-- extras.lua cuts them at these widths
		local names = extras.NAME_W[p.form]
		T.eq(names.vehicle[font], vw, what .. " vehicle"); T.eq(names.line[font], lw, what .. " line")
	end)
end)

T.test("the names: one too long for its place ends in an ellipsis and fits with it, one that fits is not touched", function()
	local W = require(ROOT .. "text_width.lua")
	local SIZE = { small = 12, medium = 15, large = 17 }
	local LETTER = "[%z\1-\127\194-\244][\128-\191]*"
	local long = { ("Frankfurt am Main – Bremerhaven "):rep(6), ("Санкт-Петербург – Нижний Новгород "):rep(6), ("東京国際空港連絡急行線"):rep(8), ("서울특별시 부산광역시 "):rep(9) }
	for _, lang in ipairs(LANGS) do
		for font, size in pairs(SIZE) do
			for _, key in ipairs(extras.ORDER) do
				for _, bare in ipairs({ false, true }) do
					for _, s in ipairs(long) do
						local p = extras.popup(input(key, { lang = lang, font = font, test = { noPicture = bare, vehicle = s, line = s } })).paper
						for _, f in ipairs({ "vehicle", "line" }) do
							local room, shown = extras.NAME_W[p.form][f][font], p[f]
							local what = lang .. " " .. font .. " " .. key .. " " .. f .. ": " .. shown
							T.eq(shown:sub(-3), "…", what)
							T.truthy(W.drawn(shown, lang, size) <= room - W.SLACK, what)
							local head = shown:sub(1, -4)
							T.eq(s:sub(1, #head), head, what)
							T.eq((head:gsub(LETTER, "")), "", what .. ": whole letters")
							T.truthy(not head:find(" $"), what)
							-- and no shorter than it must be: a letter more does not fit
							local more = s:sub(#head + 1):match("^ *" .. LETTER)
							T.truthy(W.drawn(head .. more .. "…", lang, size) > room - W.SLACK, what)
						end
					end
					local p = extras.popup(input(key, { lang = lang, font = font, test = { noPicture = bare, vehicle = "4-4-2 Atlantic", line = "Köln – Łódź" } })).paper
					T.eq(p.vehicle, "4-4-2 Atlantic"); T.eq(p.line, "Köln – Łódź")
				end
			end
		end
	end
	local p = extras.popup(input("extra_limited", { lang = "en", font = "large", test = { line = "Frankfurt am Main – Bremerhaven 12" } })).paper
	T.eq(p.line, "Frankfurt am Main – Bremerhaven 12")
	-- none, empty, the very width, a hair less, not UTF-8
	T.eq(W.fit(nil, "en", 17, 100), nil); T.eq(W.fit("", "en", 17, 100), "")
	local s = "Main line"
	local w = W.drawn(s, "en", 17)
	T.eq(W.fit(s, "en", 17, w + W.SLACK), s)
	T.eq(W.fit(s, "en", 17, w + W.SLACK - 0.1):sub(-3), "…")
	T.eq(W.fit("\255" .. s:rep(9), "en", 17, 50), "\255" .. s:rep(9))
	-- a text size that cannot be read: as the large one
	local q = { vehicle = long[1], line = long[1] }
	T.eq(extras.popup(input("extra_express", { lang = "en", test = q })).paper.line, extras.popup(input("extra_express", { lang = "en", font = "large", test = q })).paper.line)
end)

T.test("the paper's width: 556 whatever room the window has, its rules and pictures ending on one line, nothing beyond it", function()
	pages(function(page, rules, font, what, p)
		T.eq(width(page, rules, font), 556, what)
		for _, x in ipairs(page.layout.children) do
			local w = width(x, rules, font)
			T.truthy(w <= 524, what .. " " .. (x.meta.class or "") .. ": " .. w)
			if x.meta.class:find("aom%-xt%-rule") or x.meta.class:find("aom%-xt%-frame") or x.meta.class == "aom-xt-body" or x.meta.class == "aom-xt-foot" then
				T.eq(w, 524, what .. " " .. x.meta.class)
			end
		end
	end)
end)

T.test("the paper: what is centred or put right is so in the whole box: its column is stretched by a child, or full already", function()
	local checked = {}
	pages(function(page, rules, font, what)
		walk(page, function(t)
			local col = t.layout
			if not col or col.orientation ~= "v" then return end
			local placed, stretched = false, false
			for _, x in ipairs(col.children) do
				local g = style(x, rules, font).gravity
				if g and g[1] > 0 then placed = true end
				if g and g[1] == -1 then stretched = true end
			end
			if not placed and not stretched then return end
			checked[t.meta.class] = true
			local room = style(t, rules, font)
			room = (room.minSize or room.size)[1]
			T.truthy(room > 0, what)
			T.truthy(stretched or width(col, rules, font) >= room, what .. " " .. t.meta.class .. ": the column shrinks to its words")
		end)
	end)
	for _, class in ipairs({ "aom-xt-paper, aom-xt-page", "aom-xt-figures", "aom-xt-caption-figures", "aom-xt-foot-speed", "aom-xt-record" }) do
		T.truthy(checked[class], class)
	end
end)

T.test("the paper: a text stretched across its column stands where the others in it do: centred, the front form's speed and the record's names at the right", function()
	local at = { ["aom-xt-figures"] = 0.5, ["aom-xt-caption-figures"] = 0.5, ["aom-xt-foot-speed"] = 1,
		["aom-xt-caption-record"] = 1, ["aom-xt-caption-line"] = 1 }
	local seen = {}
	pages(function(page, rules, font, what)
		walk(page, function(t)
			local col = t.layout
			if not col or col.orientation ~= "v" then return end
			for _, x in ipairs(col.children) do
				local p = style(x, rules, font)
				if x.w == "TextView" and p.gravity and p.gravity[1] == -1 then
					local class = t.meta.class
					seen[class] = true
					T.eq((p.textAlignment or { 0 })[1], at[class], what .. " " .. class)
				end
			end
		end)
	end)
	for class in pairs(at) do T.truthy(seen[class], class) end
end)

T.test("the names under the record's picture end at its right edge, the other pages' start at the left", function()
	local seen = {}
	pages(function(page, rules, font, what, p)
		-- the boxes of the two names, and the picture's frame
		local names, frame, body = {}, nil, nil
		walk(page, function(t)
			local class = t.meta and t.meta.class or ""
			if class:find("aom%-xt%-frame%-") then frame = t end
			if class == "aom-xt-body" then body = t end
			for _, x in ipairs(t.layout and t.layout.children or {}) do
				if x.w == "TextView" and (x.text == p.vehicle or x.text == p.line) then names[#names + 1] = { box = t, text = x } end
			end
		end)
		T.eq(#names, p.line and 2 or 1, what)
		seen[p.form] = true
		for i, n in ipairs(names) do
			local st = style(n.text, rules, font)
			local right = st.gravity[1] == -1 and (st.textAlignment or { 0 })[1] == 1
			T.eq(right, p.form == "record", what .. " " .. i)
			if p.form == "record" then
				T.eq(st.margin, nil, what); T.eq(st.padding, nil, what)
				local room = style(n.box, rules, font)
				T.eq(room.minSize[1], room.maxSize[1], what)
				-- under the picture, which ends the row; under the row, both the page's width
				T.eq(room.minSize[1], width(i == 1 and frame or body, rules, font), what .. " " .. i)
				T.eq((room.margin or { 0, 0 })[2], 0, what); T.eq(room.padding, nil, what)
			elseif p.form ~= "figures" then
				T.eq(st.gravity[1], 0, what .. " " .. i)
			end
		end
		if p.form == "record" then T.eq(width(body, rules, font), 524, what) end
	end)
	for _, form in ipairs({ "side", "past", "record", "front", "figures" }) do T.truthy(seen[form], form) end
end)

T.test("a test view's own vehicle and line names stand on the paper, over the sample's and a milestone's; without them nothing changes", function()
	for _, sample in ipairs({ true, false }) do
		local p = extras.popup(input("extra_express", { test = { noPicture = true, sample = sample, vehicle = "V", line = "L" } })).paper
		T.eq(p.vehicle, "V"); T.eq(p.line, "L"); T.eq(p.form, "figures")
	end
	local real = extras.popup(input("extra_express")).paper
	local plain = extras.popup(input("extra_express", { test = {} })).paper
	T.eq(plain.vehicle, real.vehicle); T.eq(plain.line, real.line)
end)

T.test("the unit of a speed: the language's own on every paper and in both records, no other beside it, and it fits its place", function()
	local px = require(ROOT .. "text_width.lua").px
	local own = { nl = "km/u", ru = "км/ч", zh_CN = "千米/时" }
	local langs = require("hummer_age_of_mobility::/core/l10n.lua").LANGS
	T.eq(#langs, 13)
	local rules = sheet()
	local b = setmetatable({ type = { Orientation = { Horizontal = "h", Vertical = "v" } } }, { __index = function(_, name)
		return function(p) p.w = name return p end
	end })
	local paperUi = require(ROOT .. "paper_ui.lua")
	for _, lang in ipairs(langs) do
		local unit = own[lang] or "km/h"
		local ui = function(k) return text.get("aom_window", k, tabs.UI[k], lang) end
		-- as the language's other texts write it (Japanese has its own way there)
		if lang ~= "ja" then T.eq(ui("mark_speed"), "{1} " .. unit, lang) end
		local c = full()
		c.speed, c.service = mark(nil, 301.8, 2018, 3, 9), mark(nil, 163.2, 1993, 9, 1)
		for _, it in ipairs(extras.records(c, true, input("extra_express", { lang = lang, ui = ui })).items) do T.eq(it.unit, unit, lang) end
		for _, key in ipairs(extras.ORDER) do
			for _, bare in ipairs({ false, true }) do
				local p = extras.popup(input(key, { lang = lang, ui = ui, test = { noPicture = bare } })).paper
				local shown = 0
				walk(paperUi.paper(b, p), function(t)
					if t.w ~= "TextView" then return end
					if t.text == unit then shown = shown + 1 end
					if unit ~= "km/h" then T.eq(t.text:find("km/h", 1, true), nil, lang .. " " .. key .. ": " .. t.text) end
				end)
				T.eq(shown, 1, lang .. " " .. key)
			end
		end
		-- the widest speed (bold a little wider than Regular) and the unit
		local speed = extras.kmh(888.8, lang)
		for font, z in pairs(FONT) do
			local function room(class) return style({ w = "Component", meta = { class = class } }, rules, font).maxSize[1] end
			local function pair(value, scale, gap) return px(value, lang, z[scale]) * 1.05 + 5 + px(unit, lang, z[gap]) end
			T.truthy(pair(speed, "body", "body") <= room("aom-xt-foot-speed"), lang .. " " .. font .. " front")
			for _, form in ipairs({ "side", "past" }) do T.truthy(pair(speed, "title-2", "body") <= room("aom-xt-column-" .. form), lang .. " " .. font .. " " .. form) end
			T.truthy(px(unit, lang, z.headline) <= room("aom-xt-record"), lang .. " " .. font .. " record")
			T.truthy(pair(speed, "title-0", "title-2") <= room("aom-xt-figures"), lang .. " " .. font .. " figures")
		end
	end
	for _, name in ipairs({ "paper_ui.lua", "extras.lua" }) do
		local f = assert(io.open(T.root .. "/content/features/aom_window/" .. name))
		local code = f:read("*a"):gsub("%-%-[^\n]*", "")
		f:close()
		T.eq(code:find("km/h", 1, true), nil, name .. " writes the unit itself")
	end
end)

T.test("the nameplate: an uncompressed 32-bit picture with its alpha", function()
	local f = assert(io.open(T.root .. "/content/features/aom_window/nameplate.tga", "rb"))
	local h = f:read(18)
	local size = f:seek("end")
	f:close()
	T.eq(h:byte(3), 2); T.eq(h:byte(17), 32)
	T.eq(size, 18 + (h:byte(13) + 256 * h:byte(14)) * (h:byte(15) + 256 * h:byte(16)) * 4)
end)
