-- The AoM window's statistics tab, stage 3 (D-20261215-11): the screen.
-- stats_view.lua (the tables in words and amounts) and stats_ui.lua (the
-- widgets) from a sample snapshot made by stats.build, in ja and en; a
-- missing or early snapshot must not raise. The window's wiring is in
-- aom_window_test.lua.
local T = ...
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
local statsUi = require "hummer_age_of_mobility::/features/aom_window/stats_ui.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local ui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"

local NOW = 20

local function uiOf(lang)
	return function(k)
		local t = tabs.UI[k]
		if not t then error("no text " .. tostring(k), 2) end
		return t[lang == "ja" and "ja" or "en"]
	end
end

-- n whole months of v, then the month under way (left out)
local function cols(v, n)
	local t = {}
	for i = 1, n do t[i] = v end
	t[n + 1] = v > 0 and 9999 or -999
	return t
end

-- ROAD and RAIL earn, WATER loses, AIR has nothing; crew on the ring (AoM)
local function snap(over)
	local n = (over and over.months) or 12
	local function c(v) return cols(v, n) end
	local fin = {
		columns = n + 1,
		by = {
			ROAD = { income = c(100), vehicle = c(-30), vmaint = c(-10), street = c(-5) },
			RAIL = { income = c(200), vehicle = c(-80), track = c(-10) },
			WATER = { income = c(10), vehicle = c(-40) },
			AIR = { income = c(0), vehicle = c(0) },
			OTHER = { maint_other = c(-4) },
		},
		interest = c(-7),
	}
	local r
	for col = NOW - n, NOW - 1 do
		r = billRing.add(r, col, "ROAD", "crew", -10)
		r = billRing.add(r, col, "RAIL", "crew", -20)
		r = billRing.add(r, col, nil, "upgrades", -4)
	end
	local input = { fin = fin, ring = r, nowCol = NOW, price = 2.345, wage = 3, crewYear = 1200,
		vehicles = { ROAD = 4, RAIL = 3, WATER = 1 }, pastLife = 2,
		lines = {
			{ id = 101, name = "Bus 1", carrier = "ROAD", vehicles = 2, all = 900, running = -100 },
			{ id = 102, name = "Rail A", carrier = "RAIL", vehicles = 1, all = 300 },
			{ id = 103, name = "Ferry", carrier = "WATER", vehicles = 1, all = -500 },
		} }
	for k, v in pairs(over or {}) do if k ~= "months" then input[k] = v end end
	if over and over.lines == "nil" then input.lines = nil end
	return stats.build(input)
end

local function rowByCarrier(t1, c)
	for _, r in ipairs(t1.rows) do if r.carrier == c then return r end end
end

local function rowByKey(rows, k)
	for _, r in ipairs(rows) do if r.key == k then return r end end
end

local function optionKeys(m)
	local t = {}
	for i, o in ipairs(m.options) do t[i] = o.key end
	return table.concat(t, ",")
end

------------------------------------------------------------------------
-- stats_view.model
------------------------------------------------------------------------

T.test("view card: balance (with the period, signed, coloured), income, expenses, AoM's costs; the grey lines", function()
	local s = snap()
	local m = statsView.model(s, "ja", uiOf("ja"))
	T.eq(m.n, 12); T.eq(m.period, "（直近 12 か月）")
	local c = m.card.all
	T.eq(#c, 4)
	T.eq(c[1].title, "収支（直近 12 か月）"); T.eq(c[2].title, "収入"); T.eq(c[3].title, "費用")
	T.eq(c[4].title, "の費用"); T.eq(c[4].badge, true, "the AoM tag before the words")
	T.eq(c[1].value, stats.money(s.t1.total.balance, "ja", true)); T.eq(c[1].cls, "pos")
	T.eq(c[2].value, stats.money(s.t1.total.income, "ja")); T.eq(c[2].cls, nil)
	T.eq(c[3].value, stats.money(s.t1.total.cost, "ja"))
	T.eq(c[4].value, stats.money(s.card.all.aom, "ja"))
	T.eq(c[4].sub, "費用の " .. math.floor(s.card.all.aom / s.t1.total.cost * 100 + 0.5) .. "%")
	-- no 12 months before, no subsidies: neither line
	for i = 1, 3 do T.eq(c[i].sub, nil); T.eq(c[i].extra, nil) end
	-- a filter: that mode's row, its loss in the negative colour
	T.eq(m.card.WATER[1].value, rowByCarrier(m.t1, "WATER").cells[3]); T.eq(m.card.WATER[1].cls, "neg")
	T.eq(m.card.WATER[4].value, "0")
	-- the 12 months before under the first three, the balance with its sign
	s.card.all.prev = { income = 30000, cost = 50000, subsidy = 0, balance = -20000 }
	s.card.all.subsidy = 70000
	c = statsView.model(s, "ja", uiOf("ja")).card.all
	T.eq(c[1].sub, "前の 12 か月 " .. stats.money(-20000, "ja", true))
	T.eq(c[2].sub, "前の 12 か月 " .. stats.money(30000, "ja")); T.eq(c[3].sub, "前の 12 か月 " .. stats.money(50000, "ja"))
	T.eq(c[2].extra, "ほかに助成金 " .. stats.money(70000, "ja"), "with subsidies: why balance is not income - expenses")
	T.eq(c[1].extra, nil)
	c = statsView.model(s, "en", uiOf("en")).card.all
	T.eq(c[1].sub, "Previous 12 months:\n" .. stats.money(-20000, "en", true)); T.eq(c[2].extra, "Plus subsidies: " .. stats.money(70000, "en"))
end)

T.test("view table 1: the modes with a value, what has no carrier, the interest, the total; signed coloured balance, two bars a row", function()
	local s = snap()
	local m = statsView.model(s, "ja", uiOf("ja"))
	T.eq(m.t1.title, "輸送手段ごとの収支", "the period is the card's")
	T.eq(table.concat(m.t1.header, "|"), "|収入|費用|収支")
	T.eq(m.t1.legend.income .. "|" .. m.t1.legend.cost, "収入|費用")
	local names = {}
	for i, r in ipairs(m.t1.rows) do names[i] = r.name end
	T.eq(table.concat(names, "|"), "鉄道|道路・トラム|船|産業・倉庫など|融資利息", "no row for the airplanes")
	local road, water, other = rowByCarrier(m.t1, "ROAD"), rowByCarrier(m.t1, "WATER"), rowByCarrier(m.t1, "OTHER")
	T.eq(road.cls[3], "pos")
	T.eq(road.cls[1], nil, "income and cost uncoloured")
	T.eq(water.cls[3], "neg")
	T.truthy(road.cells[3]:find("^%+"), "a gain with its sign: " .. road.cells[3])
	T.truthy(water.cells[3]:find("^\226\136\146"), "a loss with the minus sign: " .. water.cells[3])
	T.eq(other.cells[1], "—", "no income"); T.eq(other.cells[2], stats.money(48, "ja")); T.eq(other.cls[3], "neg")
	T.eq(rowByCarrier(m.t1, "RAIL").incomeBar, 1, "the largest")
	T.truthy(water.costBar > water.incomeBar and water.incomeBar > 0)
	T.eq(other.incomeBar, 0)
	T.eq(m.t1.total.name, "合計")
	T.eq(m.t1.total.carrier, nil); T.eq(m.t1.total.incomeBar, nil)
	T.eq(m.t1.total.cells[3], stats.money(s.t1.total.balance, "ja", true))
end)

T.test("view table 2: filter options (all + modes with a value), AoM rows flagged, share as text and bar, crew tooltip, the counts under two names", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	T.eq(m.options[1].key, "all"); T.eq(m.options[1].label, "すべて")
	T.eq(optionKeys(m), "all," .. table.concat(snap().options, ","):gsub("^all,", ""))
	T.eq(optionKeys(m):find("AIR", 1, true), nil, "AIR has no value: no option")
	local t2 = m.t2.all
	T.eq(t2.title, "費用の内訳"); T.eq(t2.message, nil)
	local crew, running = rowByKey(t2.rows, "crew"), rowByKey(t2.rows, "running")
	T.eq(crew.name, "乗務員の固定費")
	T.eq(crew.aom, true, "an AoM cost: the badge")
	T.eq(running.aom, false)
	T.truthy(crew.share:find("%%$"))
	T.truthy(crew.bar > 0 and crew.bar < 1)
	-- buses and trucks apart from the others (D-20261216-09)
	T.truthy(crew.tip and crew.tip:find("^今：バス・トラック 1 台 年 .*、ほか 1 台 年 "), tostring(crew.tip))
	T.eq(running.tip, nil)
	T.eq(crew.note, "8 台"); T.eq(running.note, nil)
	-- the ageing row: the vehicles past their lifespan, all modes only
	local s = snap()
	s.t2.all.rows[2] = { key = "aging", amount = 5, share = 0.1, pct = 10, bar = 0.1, aom = true, pastLife = 1555 }
	T.eq(statsView.model(s, "ja", uiOf("ja")).t2.all.rows[2].note, "耐用年数を過ぎた車両 1,555 台")
	T.eq(statsView.model(s, "en", uiOf("en")).t2.all.rows[2].note, "Vehicles past their lifespan: 1,555")
	-- a carrier's own table
	T.truthy(m.t2.ROAD and #m.t2.ROAD.rows > 0)
	T.eq(rowByKey(m.t2.ROAD.rows, "interest"), nil, "interest is the company's, not a mode's")
end)

T.test("view table 3: the losing lines and the best, titled with the counts, rows with ids, the mode's icon, coloured balance; filter", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	local t3 = m.t3.all
	T.eq(t3.status, "ready")
	T.eq(table.concat(t3.header, "|"), "路線||車両|収入|費用|収支|", "the icon's and the button's columns have no head")
	T.eq(#t3.lists, 2)
	local losing, top = t3.lists[1], t3.lists[2]
	T.eq(losing.which, "losing"); T.eq(top.which, "top")
	-- by balance after the AoM part (Bus 1's crew of 2 vehicles a year)
	T.truthy(losing.title:find("^赤字の路線（%d / 3 本、計 \226\136\146"), losing.title)
	T.eq(losing.rows[1].id, 103, "the worst first")
	T.eq(losing.rows[1].balanceCls, "neg")
	local modes = {}
	for _, l in ipairs(t3.lists) do for _, r in ipairs(l.rows) do modes[r.id] = r.mode end end
	T.eq(modes[101], "道路", "a road line, not table 1's road & tram"); T.eq(modes[102], "鉄道")
	T.eq(losing.rows[1].icon, "::/gui/layers/icons/filter/vehicle_ship.tga"); T.eq(losing.rows[1].mode, "船")
	T.eq(#m.t3.RAIL.lists[1].rows + #m.t3.RAIL.lists[2].rows, 1)
	-- 11 lines, 4 of them below 0
	local many = {}
	for i = 1, 11 do many[i] = { id = i, name = "L" .. i, carrier = i == 1 and "TRAM" or "RAIL", vehicles = 1, all = 10000 * (7.5 - i) } end
	local s = snap({ lines = many, crewYear = 0 })
	m = statsView.model(s, "ja", uiOf("ja"))
	T.eq(m.t3.all.lists[1].title, "赤字の路線（4 / 11 本、計 " .. stats.money(-80000, "ja") .. "）")
	T.eq(m.t3.all.lists[1].rows[1].id, 11)
	T.eq(m.t3.all.lists[2].title, "収支の高い路線（上位 5）")
	T.eq(m.t3.all.lists[2].rows[1].id, 1); T.eq(m.t3.all.lists[2].rows[1].balanceCls, "pos")
	T.eq(m.t3.all.lists[2].rows[1].icon, "::/gui/layers/icons/filter/vehicle_tram.tga", "a tram its own icon")
	T.eq(m.t3.all.lists[2].rows[1].mode, "トラム")
	m = statsView.model(s, "en", uiOf("en"))
	T.eq(m.t3.all.lists[1].title, "Lines making a loss (4 of 11, total " .. stats.money(-80000, "en") .. ")")
	T.eq(m.t3.all.lists[2].title, "Top 5 lines by balance")
	-- a carrier without an icon: none, no raise
	many[1].carrier = "BUS?"
	T.eq(statsView.model(snap({ lines = many, crewYear = 0 }), "ja", uiOf("ja")).t3.all.lists[2].rows[1].icon, nil)
end)

T.test("A3 view table 3: 0 losing, 0 profitable, 3 profitable; calculating, no lines, failed: plain titles and one message", function()
	local function lists(lines, lang)
		lang = lang or "ja"
		local t3 = statsView.model(snap({ lines = lines, crewYear = 0 }), lang, uiOf(lang)).t3.all
		return t3.lists[1], t3.lists[2], t3.status
	end
	local function of(...)
		local t = {}
		for i, v in ipairs({ ... }) do t[i] = { id = i, name = "L" .. i, carrier = "RAIL", vehicles = 1, all = v } end
		return t
	end
	local losing, top = lists(of(3, 2, 1))
	T.eq(losing.title, "赤字の路線"); T.eq(losing.message, "赤字の路線はありません"); T.eq(#losing.rows, 0)
	T.eq(top.title, "収支の高い路線（上位 3）"); T.eq(top.message, nil); T.eq(#top.rows, 3)
	losing, top = lists(of(-3, -2))
	T.eq(losing.title, "赤字の路線（2 / 2 本、計 " .. stats.money(-5, "ja") .. "）"); T.eq(losing.message, nil)
	T.eq(top.title, "収支の高い路線"); T.eq(top.message, "黒字の路線はありません")
	for _, x in ipairs({ { "nil", "pending", "集計中…", "Calculating..." }, { {}, "empty", "路線がありません", "No lines" },
		{ { { id = 1, carrier = "RAIL", vehicles = 1, failed = true } }, "failed", "—", "—" } }) do
		local a, b, status = lists(x[1])
		T.eq(status, x[2])
		T.eq(a.title, "赤字の路線"); T.eq(b.title, "収支の高い路線")
		T.eq(a.message, x[3]); T.eq(b.message, x[3])
		a, b = lists(x[1], "en")
		T.eq(a.title, "Lines making a loss"); T.eq(b.title, "Top lines by balance"); T.eq(b.message, x[4])
	end
end)

T.test("view lineSize: a set of column widths for every language, unknown as English", function()
	T.eq(statsView.lineSize("pt_BR"), "pt-br"); T.eq(statsView.lineSize("ja"), "ja")
	T.eq(statsView.lineSize("zh_CN"), "zh"); T.eq(statsView.lineSize("zh_TW"), "zh")
	T.eq(statsView.lineSize("xx"), "en"); T.eq(statsView.lineSize(nil), "en")
	T.eq(statsView.model(snap(), "de", uiOf("en")).t3.all.class, "de")
end)

T.test("view period: the card's balance always tagged (12 too, one month its own words), tables 1 and 2 never, table 3 below 12 only; 0 months: no tag, every value dash", function()
	local ja, en = uiOf("ja"), uiOf("en")
	T.eq(statsView.periodTag(0, ja), nil)
	T.eq(statsView.periodTag(1, ja), "（直近 1 か月）")
	T.eq(statsView.periodTag(1, en), "(last month)")
	T.eq(statsView.periodTag(4, en), "(last 4 months)")
	T.eq(statsView.periodTag(12, ja), "（直近 12 か月）")
	T.eq(statsView.periodTag(12, en), "(last 12 months)")
	T.eq(statsView.periodTag(13, en), "(last 12 months)", "never more than a year")
	local y = statsView.model(snap(), "en", en)
	T.eq(y.card.all[1].title, "Balance (last 12 months)")
	T.eq(y.t1.title, "Balance by mode"); T.eq(y.t2.all.title, "Cost breakdown")
	T.eq(y.t3.all.lists[2].title, "Top lines by balance", "table 3: no tag for a whole year")
	local one = statsView.model(snap({ months = 1, crewYear = 0 }), "en", en)
	T.eq(one.card.all[1].title, "Balance (last month)"); T.eq(one.t1.title, "Balance by mode")
	T.eq(one.t3.all.lists[2].title, "Top 2 lines by balance (last month)")
	local m = statsView.model(snap({ months = 4, crewYear = 0 }), "ja", ja)
	T.eq(m.n, 4)
	T.eq(m.card.all[1].title, "収支（直近 4 か月）")
	T.eq(m.t3.all.lists[1].title, "赤字の路線（1 / 3 本、計 " .. stats.money(-500, "ja") .. "）（直近 4 か月）")
	T.eq(m.t3.all.lists[2].title, "収支の高い路線（上位 2）（直近 4 か月）")
	-- no whole month: no tag, dashes, table 3 no message but the dash
	local z = stats.build({ fin = { columns = 1, by = {} }, nowCol = NOW, lines = {} })
	m = statsView.model(z, "ja", ja)
	T.eq(m.n, 0)
	T.eq(m.period, nil)
	T.eq(m.t1.title, "輸送手段ごとの収支")
	T.eq(m.card.all[1].title, "収支")
	for _, c in ipairs(m.card.all) do T.eq(c.value, "—"); T.eq(c.sub, nil) end
	T.eq(#m.t1.rows, 0)
	T.eq(m.t1.total.cells[1], "—")
	T.eq(#m.t2.all.rows, 0); T.eq(m.t2.all.message, "—")
	T.eq(m.t3.all.status, "none")
	for _, l in ipairs(m.t3.all.lists) do T.eq(l.message, "—") end
end)

T.test("view: a nil, empty or odd snapshot does not raise; every value dash, table 3 calculating", function()
	for _, s in ipairs({ false, "x", 5 }) do
		T.truthy(pcall(statsView.model, s, "ja", uiOf("ja")))
	end
	local m = statsView.model(nil, "en", uiOf("en"))
	T.eq(m.n, 0)
	T.eq(#m.t1.rows, 0); T.eq(m.t1.total.cells[1], "—")
	T.eq(optionKeys(m), "all")
	for _, c in ipairs(m.card.all) do T.eq(c.value, "—", c.key) end
	T.eq(m.t2.all.message, "—")
	T.eq(m.t3.all.status, "pending")
	T.eq(m.t3.all.lists[1].message, "Calculating...")
	-- a snapshot without a period: no whole month
	m = statsView.model({}, "ja", uiOf("ja"))
	T.eq(m.t3.all.status, "none")
	local ok, err = pcall(statsView.model, { period = { n = 3 }, t1 = { rows = { {}, 5 }, total = 1 }, options = { "all", "RAIL" },
		t2 = { all = { rows = { {}, "x" } } }, t3 = { all = { status = "ready", top = { {}, 7 } } }, card = { all = { prev = 3 }, RAIL = 5 } }, "ja", uiOf("ja"))
	T.truthy(ok, tostring(err))
end)

T.test("view filterOf / shown: an option not in the model falls back to all; shown carries that option's tables", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	T.eq(statsView.filterOf(m, "RAIL"), "RAIL")
	T.eq(statsView.filterOf(m, "AIR"), "all")
	T.eq(statsView.filterOf(m, nil), "all")
	T.eq(statsView.filterOf(nil, "RAIL"), "all")
	local s = statsView.shown(m, "RAIL")
	T.eq(s.filter, "RAIL")
	T.eq(s.t2, m.t2.RAIL); T.eq(s.t3, m.t3.RAIL); T.eq(s.t1, m.t1); T.eq(s.card, m.card.RAIL)
	T.eq(statsView.shown(nil, "RAIL"), nil)
end)

T.test("view table 2: a negative share (a cost given back) with the tab's minus sign, as its amounts", function()
	local s = { period = { n = 12 }, options = { "all" }, t2 = { all = { total = 100, rows = {
		{ key = "running", amount = 120, share = 1.2, pct = 120, bar = 1 }, { key = "upgrades", amount = -20, share = -0.2, pct = -20 } } } } }
	local m = statsView.model(s, "ja", uiOf("ja"))
	T.eq(m.t2.all.rows[1].share, "120%")
	T.eq(m.t2.all.rows[2].share, "\226\136\14620%")
	T.eq(m.t2.all.rows[2].bar, 0, "no bar")
end)

------------------------------------------------------------------------
-- stats_ui.content
------------------------------------------------------------------------

local function mockBuiltin()
	local b = { type = { Orientation = { Horizontal = "h", Vertical = "v" }, ScrollBarPolicy = { AlwaysOff = "off" },
		ImageViewScaling = { AutoFit = "fit" } } }
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

local function classOf(t) return t.meta and t.meta.class or "" end

-- every node of the tree, in order
local function nodes(tree)
	local out = {}
	local function walk(t)
		if type(t) ~= "table" then return end
		if t.w then out[#out + 1] = t end
		for k, v in pairs(t) do
			if k ~= "type" and k ~= "meta" and type(v) == "table" then
				if v.w then walk(v) else for _, x in ipairs(v) do walk(x) end end
			end
		end
	end
	walk(tree)
	return out
end

local function find(tree, pred)
	local out = {}
	for _, n in ipairs(nodes(tree)) do if pred(n) then out[#out + 1] = n end end
	return out
end

local function hasClass(n, cls)
	for c in (classOf(n) .. ","):gmatch("%s*([^,]+),") do if c == cls then return true end end
	return false
end

local function texts(tree)
	local t = {}
	for _, n in ipairs(find(tree, function(n) return n.w == "TextView" end)) do t[#t + 1] = n.text end
	return table.concat(t, "|")
end

T.test("ui: the card on top, table 1 beside table 2, the losing lines beside the best; the titles in gold heading classes", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	local tree = statsUi.content(mockBuiltin(), m, {}, {}, ui)
	T.eq(tree.w, "BoxLayout")
	T.eq(tree.orientation, "v")
	T.eq(#tree.children, 3)
	T.truthy(hasClass(tree.children[1], "aom-stat-top"))
	for i, want in ipairs({ { "輸送手段ごとの収支", "費用の内訳" }, { "赤字の路線（", "収支の高い路線" } }) do
		local pair = tree.children[i + 1]
		T.eq(pair.orientation, "h"); T.eq(#pair.children, 2)
		for k, col in ipairs({ "l", "r" }) do
			local c = pair.children[k]
			T.truthy(hasClass(c, "aom-stat-col-" .. col))
			T.eq(#c.layout.children, 2, "the title and its card")
			T.truthy(texts(c.layout.children[1]):find(want[k], 1, true), want[k])
			T.eq(#find(c, function(n) return hasClass(n, "aom-stat-heading-" .. col) end), 1)
			T.truthy(hasClass(c.layout.children[2], "aom-stat-card"))
		end
	end
	-- the indices and the per-vehicle column are gone (D-20261225-02)
	T.eq(texts(tree):find("物価指数", 1, true), nil); T.eq(texts(tree):find("1 台あたり", 1, true), nil)
end)

T.test("view card: the percent under AoM's costs = the tagged rows' percents of table 2 added up, whatever the filter", function()
	local function last(v) local t = cols(0, 12); t[12], t[13] = v, 0; return t end
	-- 6.47% on RAIL, twice 10.4% on ROAD: 6 and 21 rounded alone
	local ring = billRing.add(billRing.add(nil, NOW - 1, "ROAD", "crew", -1040), NOW - 1, "ROAD", "aging", -1040)
	local s = snap({ ring = billRing.add(ring, NOW - 1, "RAIL", "crew", -886), fin = { columns = 13, by = {
		RAIL = { vehicle = last(-6596 - 886), vmaint = last(-3446), track = last(-2762) },
		ROAD = { vehicle = last(-4045 - 1040 - 1040), vmaint = last(-2045), street = last(-1830) } } } })
	local m = statsView.model(s, "en", uiOf("en"))
	local said = {}
	for _, o in ipairs(m.options) do
		local sum = 0
		for _, r in ipairs(m.t2[o.key].rows) do if r.aom then sum = sum + tonumber(r.share:match("^%d+")) end end
		local aom = m.card[o.key][4]
		T.eq(aom.key, "aom")
		T.eq(aom.sub, sum .. "% of expenses", o.key)
		said[o.key] = sum
	end
	T.eq(said.RAIL, 7); T.eq(said.ROAD, 20)
	-- no costs: no line
	m = statsView.model(snap({ fin = { columns = 13, by = { RAIL = { income = last(5) } } }, ring = false }), "en", uiOf("en"))
	T.eq(m.card.all[4].sub, nil)
end)

T.test("table 3 in Spanish and Russian: a cell of a billion a font step smaller, its column and colour kept; the title's sum, the card and tables 1 and 2 as before", function()
	local function months(v) local t = cols(0, 12); t[12], t[13] = v, 0; return t end
	local s = snap({ crewYear = 0, fin = { columns = 13, by = { RAIL = { income = months(1.42e9), vehicle = months(-2e9) } } }, ring = false, lines = {
		{ id = 1, name = "A", carrier = "RAIL", vehicles = 1, all = 5.76e8, running = -8.44e8 },
		{ id = 2, name = "B", carrier = "RAIL", vehicles = 1, all = -1.5e9, running = -1.9e9 },
	} })
	for lang, want in pairs({ es = { small = "1.420 M $", loss = "\226\136\1461.500 M $", other = "1,42 mil M $", sum = "1,50 mil M $" },
		ru = { small = "1,42 млрд $", loss = "\226\136\1461,50 млрд $", other = "1,42 млрд $", sum = "1,50 млрд $" }, de = { small = false } }) do
		local m = statsView.model(s, lang, uiOf("en"))
		local best, worst = m.t3.all.lists[2].rows[1], m.t3.all.lists[1].rows[1]
		local tree = statsUi.content(mockBuiltin(), m, {}, {}, ui)
		local function plain(x) return (x:gsub("\194\160", " ")) end
		-- every number cell of table 3: its size by its text
		local seen = {}
		for _, name in ipairs({ "num", "signed" }) do
			for _, c in ipairs(find(tree, function(x) return x.w == "TextView" and hasClass(x, "aom-stat-t3-" .. name .. "-" .. lang) and not hasClass(x, "aom-cell-header") end)) do
				local small = hasClass(c, "font-scale-annotation")
				T.eq(hasClass(c, "font-scale-body"), not small, "one size")
				seen[plain(c.text)] = { small, hasClass(c, "aom-stat-neg"), hasClass(c, "aom-stat-pos") }
			end
		end
		T.eq(plain(m.card.all[2].value), want.other or plain(stats.money(1.42e9, lang)))
		T.eq(m.t1.rows[1].cells[1], stats.money(1.42e9, lang))
		T.eq(m.t2.all.rows[1].amount, stats.money(2e9, lang))
		T.truthy(m.t3.all.lists[1].title:find(stats.money(-1.5e9, lang), 1, true), "the title's sum")
		T.eq(statsView.shown(m, "all").t3.lists[2].rows[1].income, best.income)
		if want.small then
			T.eq(plain(best.income), want.small); T.eq(plain(worst.balance), want.loss)
			T.eq(seen[want.small][1], true); T.eq(seen[want.loss][1], true); T.eq(seen[want.loss][2], true, "red")
			T.eq(seen[plain(best.cost)][1], false); T.eq(seen[plain(best.balance)][1], false); T.eq(seen[plain(best.balance)][3], true, "blue")
		else
			T.eq(best.income, stats.money(1.42e9, lang)); T.eq(worst.balance, stats.money(-1.5e9, lang, true))
			for text, x in pairs(seen) do T.eq(x[1], false, lang .. " " .. text) end
		end
	end
end)

T.test("ui card: titles, values and the grey lines each in a row of four; the balance larger; a row nothing is in left out", function()
	local s = snap()
	local function rowsOf(snapshot)
		local top = statsUi.content(mockBuiltin(), statsView.model(snapshot, "ja", uiOf("ja")), {}, {}, ui).children[1]
		return find(top, function(n) return hasClass(n, "aom-stat-top-row") end), top
	end
	-- the share under AoM's costs only: three rows
	local rows, top = rowsOf(s)
	T.eq(#rows, 3)
	for _, r in ipairs(rows) do
		T.eq(#find(r, function(n) return hasClass(n, "aom-stat-top-cell") end), 4)
		T.eq(#find(r, function(n) return hasClass(n, "aom-stat-top-line") end), 3)
	end
	local values = find(rows[2], function(n) return n.w == "TextView" end)
	T.truthy(hasClass(values[1], "font-scale-title-1")); T.truthy(hasClass(values[1], "aom-stat-pos"))
	for i = 2, 4 do T.truthy(hasClass(values[i], "font-scale-headline")) end
	-- the AoM tag before its words
	local tag = find(rows[1], function(n) return hasClass(n, "aom-stat-top-tag") end)[1].layout.children
	T.truthy(hasClass(tag[1], "aom-logo-badge")); T.eq(tag[2].text, "の費用")
	T.eq(#find(top, function(n) return n.w == "ComboBox" end), 1)
	-- with the 12 months before and subsidies: a row more
	s.card.all.prev = { income = 1, cost = 2, subsidy = 0, balance = -1 }
	s.card.all.subsidy = 5
	rows = rowsOf(s)
	T.eq(#rows, 4)
	T.truthy(texts(rows[3]):find("前の 12 か月", 1, true)); T.truthy(texts(rows[4]):find("ほかに助成金", 1, true))
	-- no figures: titles and dashes
	T.eq(#rowsOf(nil), 2)
end)

T.test("ui: balances coloured, bars as ProgressBars in 0..1, the legend, AoM badge or its space, the notes and the tooltip", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	local tree = statsUi.content(mockBuiltin(), m, {}, {}, ui)
	local neg = find(tree, function(n) return n.w == "TextView" and hasClass(n, "aom-stat-neg") end)
	T.truthy(#find(tree, function(n) return n.w == "TextView" and hasClass(n, "aom-stat-pos") end) >= 2)
	T.truthy(#neg >= 2, "losses (WATER, the ferry): " .. #neg)
	for _, n in ipairs(neg) do T.truthy(n.text:find("^\226\136\146"), n.text) end
	local function bars(cls) return #find(tree, function(n) return n.w == "ProgressBar" and hasClass(n, cls) end) end
	T.eq(bars("aom-stat-bar-income"), #m.t1.rows); T.eq(bars("aom-stat-bar-cost"), #m.t1.rows)
	T.eq(bars("aom-stat-bar"), #m.t2.all.rows)
	-- each bar as long as its own figure
	local function lengths(cls, rows, field)
		local drawn, want = {}, {}
		for _, n in ipairs(find(tree, function(x) return x.w == "ProgressBar" and hasClass(x, cls) end)) do drawn[#drawn + 1] = string.format("%.4f", n.value) end
		for _, r in ipairs(rows) do want[#want + 1] = string.format("%.4f", r[field]) end
		T.eq(table.concat(drawn, " "), table.concat(want, " "), cls)
		return table.concat(drawn, " ")
	end
	T.truthy(lengths("aom-stat-bar-income", m.t1.rows, "incomeBar") ~= lengths("aom-stat-bar-cost", m.t1.rows, "costBar"), "two different figures")
	lengths("aom-stat-bar", m.t2.all.rows, "bar")
	for _, p in ipairs(find(tree, function(n) return n.w == "ProgressBar" end)) do T.truthy(p.value >= 0 and p.value <= 1) end
	T.eq(#find(tree, function(n) return hasClass(n, "aom-stat-t1-bars") end), #m.t1.rows + 1, "the total keeps the bars' room")
	T.eq(texts(find(tree, function(n) return hasClass(n, "aom-stat-key") end)[1]), "収入|費用")
	-- the bars right of the name, their header the legend
	local card1 = tree.children[2].children[1].layout.children[2].layout.children
	T.truthy(hasClass(card1[1].layout.children[1], "aom-stat-key"))
	for i = 2, #card1 do
		T.truthy(hasClass(card1[i].layout.children[1], "aom-stat-t1-name")); T.truthy(hasClass(card1[i].layout.children[2], "aom-stat-t1-bars"))
	end
	T.eq(#find(card1[1], function(n) return hasClass(n, "aom-stat-swatch-income") or hasClass(n, "aom-stat-swatch-cost") end), 2)
	local card2 = tree.children[2].children[2]
	local aom = 0
	for _, r in ipairs(m.t2.all.rows) do if r.aom then aom = aom + 1 end end
	T.truthy(aom >= 2)
	T.eq(#find(card2, function(n) return hasClass(n, "aom-logo-badge") end), aom)
	T.eq(#find(card2, function(n) return hasClass(n, "aom-stat-badge-space") end), #m.t2.all.rows - aom)
	T.eq(#find(card2, function(n) return hasClass(n, "aom-stat-head") end), 0, "no header, no total")
	T.eq(texts(find(card2, function(n) return hasClass(n, "aom-stat-t2-note") end)), "8 台")
	T.eq(#find(tree, function(n) return n.w == "TextView" and n.meta and n.meta.tooltip and n.meta.tooltip:find("^今：") end), 1)
	-- every row's ground by its number
	for _, card in ipairs(find(tree, function(n) return hasClass(n, "aom-stat-card") end)) do
		local i = 0
		for _, r in ipairs(card.layout.children) do
			if not hasClass(r, "aom-stat-head") then
				i = i + 1
				T.truthy(hasClass(r, i % 2 == 1 and "aom-stat-odd" or "aom-stat-even"))
			end
		end
	end
end)

T.test("ui: the filter is one ComboBox (all + modes with a value) in the card on top; a choice calls back, the same does not", function()
	local m = statsView.model(snap(), "en", uiOf("en"))
	local chosen = {}
	local tree = statsUi.content(mockBuiltin(), m, { statsFilter = "RAIL" }, { onStatsFilter = function(k) chosen[#chosen + 1] = k end }, ui)
	local combos = find(tree, function(n) return n.w == "ComboBox" end)
	T.eq(#combos, 1)
	local cb = combos[1]
	T.eq(cb.value, "RAIL")
	T.eq(#cb.items, #m.options)
	T.eq(cb.items[1].value, "all"); T.eq(cb.items[1].content.text, "All")
	T.eq(cb.items[2].content.text, "Rail")
	T.truthy(cb.items[1].meta.localKey ~= cb.items[2].meta.localKey)
	T.eq(find(tree.children[1], function(n) return n.w == "ComboBox" end)[1], cb)
	cb.onValueChange("RAIL")
	T.eq(#chosen, 0, "the same option: no call")
	cb.onValueChange("WATER")
	T.eq(chosen[1], "WATER")
	-- the chosen filter's tables: table 3 shows RAIL's line only
	T.eq(texts(tree):find("Bus 1", 1, true), nil)
	T.truthy(texts(tree):find("Rail A", 1, true))
	-- a filter that went away: all
	tree = statsUi.content(mockBuiltin(), m, { statsFilter = "AIR" }, {}, ui)
	T.eq(find(tree, function(n) return n.w == "ComboBox" end)[1].value, "all")
	T.truthy(texts(tree):find("Bus 1", 1, true))
end)

T.test("ui: table 3's icons and buttons (framed, the line manager icon, the tooltip) open their line; calculating and no lines: one row a list", function()
	local m = statsView.model(snap(), "ja", uiOf("ja"))
	local opened = {}
	local tree = statsUi.content(mockBuiltin(), m, nil, { onLine = function(id) opened[#opened + 1] = id end }, ui)
	local btns = find(tree, function(n) return n.w == "Button" end)
	T.eq(#btns, 3)
	for _, bt in ipairs(btns) do
		T.truthy(hasClass(bt, "aom-stat-open"))
		T.truthy(hasClass(bt, "secondary"), "framed")
		T.eq(bt.meta.tooltip, "路線ウィンドウを開く")
		T.eq(bt.content.w, "ImageView")
		T.eq(bt.content.path, "::/gui/hud/icons/line_vehicle_manager.tga")
	end
	-- a row's cells: the language's widths; the header the same, with no word
	-- over the icons and the buttons
	local function n(cls) return #find(tree, function(x) return hasClass(x, cls) end) end
	T.eq(n("aom-stat-t3-num-ja"), 2 * (3 + 2)); T.eq(n("aom-stat-t3-signed-ja"), 5)
	T.eq(n("aom-stat-t3-veh-ja"), 5); T.eq(n("aom-stat-t3-name-ja"), 5); T.eq(n("aom-stat-t3-mode"), 5); T.eq(n("aom-stat-t3-btn"), 5)
	local icons = find(tree, function(x) return x.w == "ImageView" and hasClass(x, "aom-stat-t3-icon") end)
	T.eq(#icons, 3)
	local tips = {}
	for _, x in ipairs(find(tree, function(x) return hasClass(x, "aom-stat-t3-mode") end)) do tips[#tips + 1] = x.meta.tooltip end
	T.eq(#tips, 3, "the mode's name in the tooltip")
	local want = {}
	for _, l in ipairs(m.t3.all.lists) do for _, r in ipairs(l.rows) do want[#want + 1] = r.id end end
	btns[1].onClick(); btns[3].onClick()
	T.eq(table.concat(opened, ","), want[1] .. "," .. want[3])
	-- no callback: no raise
	statsUi.content(mockBuiltin(), m, nil, nil, ui)
	T.truthy(pcall(find(statsUi.content(mockBuiltin(), m, nil, nil, ui), function(n) return n.w == "Button" end)[1].onClick))
	-- calculating / no lines: the header and one message row, no button
	for lang, want in pairs({ ja = "集計中…", en = "Calculating..." }) do
		tree = statsUi.content(mockBuiltin(), statsView.model(snap({ lines = "nil" }), lang, uiOf(lang)), {}, {}, ui)
		T.eq(#find(tree, function(n) return n.w == "Button" end), 0)
		local msg = find(tree, function(n) return hasClass(n, "aom-stat-msg") end)
		T.eq(#msg, 2); T.eq(msg[1].text, want); T.eq(msg[2].text, want)
	end
	tree = statsUi.content(mockBuiltin(), statsView.model(snap({ lines = {} }), "ja", uiOf("ja")), {}, {}, ui)
	T.eq(find(tree, function(n) return hasClass(n, "aom-stat-msg") end)[1].text, "路線がありません")
end)

T.test("ui: a nil snapshot's model lays out without raising, in ja and en", function()
	for _, lang in ipairs({ "ja", "en" }) do
		local m = statsView.model(nil, lang, uiOf(lang))
		local ok, tree = pcall(statsUi.content, mockBuiltin(), m, nil, nil, ui)
		T.truthy(ok, tostring(tree))
		T.eq(#find(tree, function(n) return n.w == "ProgressBar" end), 0)
		T.eq(#find(tree, function(n) return n.w == "ComboBox" end), 1)
	end
end)

T.test("view table 1: subsidies (a carrier's SUBSIDY rows) a column between expenses and balance, in the balance, uncoloured; none: no column", function()
	local function withSubsidy(lang)
		-- as stats.build gives it: subsidies in ROAD
		local fin = { columns = 13, by = { ROAD = { income = cols(100, 12), vehicle = cols(-30, 12), subsidy = cols(20, 12) },
			RAIL = { income = cols(200, 12), vehicle = cols(-80, 12) } } }
		local s = stats.build({ fin = fin, nowCol = NOW, lines = {} })
		return statsView.model(s, lang, uiOf(lang)), s
	end
	local m, s = withSubsidy("ja")
	T.eq(m.t1.subsidy, true)
	T.eq(table.concat(m.t1.header, "|"), "|収入|費用|助成金|収支")
	local road = rowByCarrier(m.t1, "ROAD")
	T.eq(#road.cells, 4)
	T.eq(road.cells[3], stats.money(240, "ja"))
	T.eq(road.cls[3], nil, "the subsidies uncoloured, as the income")
	T.eq(road.cls[4], "pos")
	T.eq(road.cells[4], stats.money((100 - 30 + 20) * 12, "ja", true), "income - cost + subsidies")
	T.eq(rowByCarrier(m.t1, "RAIL").cells[3], stats.money(0, "ja"))
	T.eq(rowByCarrier(m.t1, "AIR"), nil)
	T.eq(m.t1.total.cells[3], stats.money(240, "ja"))
	T.eq(m.t1.total.cells[4], stats.money(s.t1.total.balance, "ja", true))
	T.eq(table.concat(withSubsidy("en").t1.header, "|"), "|Income|Expenses|Subsidies|Balance")
	-- the UI: a fourth amount, table 1 in the wider column and table 2 in the
	-- narrower; table 3's two as ever
	local tree = statsUi.content(mockBuiltin(), m, {}, {}, ui)
	local function n(t, cls) return #find(t, function(x) return hasClass(x, cls) end) end
	T.truthy(hasClass(tree.children[2].children[1], "aom-stat-col-wide")); T.truthy(hasClass(tree.children[2].children[2], "aom-stat-col-narrow"))
	T.truthy(hasClass(tree.children[3].children[1], "aom-stat-col-l"))
	T.eq(n(tree, "aom-stat-bar-narrow"), #m.t2.all.rows); T.eq(n(tree, "aom-stat-t2-name-narrow"), #m.t2.all.rows)
	T.eq(n(tree, "aom-stat-t1-num"), 3 * (#m.t1.rows + 2)); T.eq(n(tree, "aom-stat-t1-signed"), #m.t1.rows + 2)
	T.truthy(texts(tree):find("助成金", 1, true))
	-- without subsidies: three amounts, the halves
	local none = statsView.model(snap(), "ja", uiOf("ja"))
	T.eq(none.t1.subsidy, false)
	T.eq(#rowByCarrier(none.t1, "ROAD").cells, 3)
	local noneTree = statsUi.content(mockBuiltin(), none, {}, {}, ui)
	T.eq(texts(noneTree):find("助成金", 1, true), nil)
	T.eq(n(noneTree, "aom-stat-t1-num"), 2 * (#none.t1.rows + 2))
	T.eq(n(noneTree, "aom-stat-col-wide") + n(noneTree, "aom-stat-t2-name-narrow"), 0)
	-- the game's own subsidies, without a carrier: a row, the halves kept;
	-- beside a carrier's: the row's amount in the column too
	local function own(carrierToo)
		local fin = { columns = 13, by = { RAIL = { income = cols(200, 12), vehicle = cols(-80, 12), subsidy = carrierToo and cols(20, 12) or nil },
			OTHER = { subsidy = cols(6, 12) } } }
		local v = statsView.model(stats.build({ fin = fin, nowCol = NOW, lines = {} }), "ja", uiOf("ja"))
		return v, rowByCarrier(v.t1, "SUBSIDY"), statsUi.content(mockBuiltin(), v, {}, {}, ui)
	end
	local v, r, t = own(false)
	T.eq(v.t1.subsidy, false)
	T.eq(r.name, "助成金"); T.eq(table.concat(r.cells, "|"), "—|—|" .. stats.money(72, "ja", true)); T.eq(r.cls[3], "pos")
	T.eq(v.card.all[2].extra, "ほかに助成金 " .. stats.money(72, "ja"))
	T.eq(n(t, "aom-stat-col-wide"), 0); T.eq(n(t, "aom-stat-col-l"), 2)
	T.eq(n(t, "aom-stat-bar-income"), 1, "the train's only"); T.eq(n(t, "aom-stat-t1-bars"), 3, "the bars' room kept")
	v, r, t = own(true)
	T.eq(v.t1.subsidy, true)
	T.eq(table.concat(r.cells, "|"), "—|—|" .. stats.money(72, "ja") .. "|" .. stats.money(72, "ja", true))
	T.eq(n(t, "aom-stat-col-wide"), 1)
	-- a nil snapshot: no column
	T.eq(statsView.model(nil, "ja", uiOf("ja")).t1.subsidy, false)
end)
