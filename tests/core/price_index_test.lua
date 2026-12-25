-- core/price_index.lua: the price index every money feature multiplies by
-- (1 until a price index feature exists); never a value that breaks a price.
local T = ...

local P = require "hummer_age_of_mobility::/core/price_index.lua"

T.test("price index: 1 by default, without api", function()
	local oldApi = _G.api
	_G.api = nil
	local ok, v = pcall(P.value)
	_G.api = oldApi
	T.truthy(ok, tostring(v))
	T.eq(v, 1)
	T.eq(P.value({ options = {} }), 1)
end)

T.test("price index: the source's value, ctx passed on", function()
	local old = P.source
	local seen
	P.source = function(ctx) seen = ctx; return 1.75 end
	local ctx = { id = "x" }
	local v = P.value(ctx)
	P.source = old
	T.eq(v, 1.75)
	T.eq(seen, ctx)
end)

T.test("price index: a failing or odd source gives 1", function()
	local old = P.source
	for _, src in ipairs({
		function() error("broken") end,
		function() return nil end,
		function() return "x" end,
		function() return 0 end,
		function() return -2 end,
		function() return 0 / 0 end,
		function() return math.huge end,
	}) do
		P.source = src
		T.eq(P.value(), 1)
	end
	P.source = function() return "2" end
	T.eq(P.value(), 2)
	P.source = old
end)

-- the indices (D-20261115-41, D-20261116-08): 1 in 1900, compounded yearly
T.test("price index curve: 1 in 1900 and before, 1.5% a year, about 6 in 2020", function()
	T.eq(P.priceAt(1900), 1)
	T.eq(P.priceAt(1850), 1)
	T.eq(P.priceAt(nil), 1)
	T.near(P.priceAt(1901), 1.015, 1e-12)
	T.near(P.priceAt(2020), 1.015 ^ 120, 1e-9)
	T.truthy(P.priceAt(2020) > 5.5 and P.priceAt(2020) < 6.5, "about 6: " .. P.priceAt(2020))
	local last = 0
	for y = 1900, 2100 do
		local v = P.priceAt(y)
		T.truthy(v > last, "grows every year: " .. y)
		last = v
	end
	-- one value per calendar year (the engine's year table steps the same way)
	T.eq(P.priceAt(1934.9), P.priceAt(1934))
end)

T.test("wage index: 2.5% a year, above the price index after 1900", function()
	T.eq(P.wageAt(1900), 1)
	T.near(P.wageAt(2020), 1.025 ^ 120, 1e-9)
	T.eq(P.wageAt(1900), P.priceAt(1900))
	for y = 1901, 2100, 7 do T.truthy(P.wageAt(y) > P.priceAt(y), "wage > price in " .. y) end
end)

T.test("year table: one entry a year, the price index, 1 before 1900", function()
	local t = P.yearTable(P.rates())
	T.eq(t[1850], 1); T.eq(t[1899], 1); T.eq(t[1900], 1)
	T.near(t[1934], 1.015 ^ 34, 1e-12)
	T.eq(t[2150], P.priceAt(2150))
	local n = 0
	for _ in pairs(t) do n = n + 1 end
	T.eq(n, P.TABLE_TO - P.TABLE_FROM + 1)
	T.eq(P.yearTable(P.rates(), 1900, 1902)[1903], nil)
end)

-- option A of the late economy, ready to switch on (2026-11-16): off by
-- default; set, both indices and the year table stop growing at that year
T.test("cap year: none by default; set, both indices keep that year's value", function()
	T.eq(P.CAP_YEAR, nil)
	T.truthy(P.priceAt(2100) > P.priceAt(2020) and P.wageAt(2100) > P.wageAt(2020), "grows on past 2020")
	local p2020, w2020, p2010 = P.priceAt(2020), P.wageAt(2020), P.priceAt(2010)
	P.CAP_YEAR = 2020
	local ok, err = pcall(function()
		T.eq(P.priceAt(2100), p2020); T.eq(P.wageAt(2100), w2020)
		T.eq(P.priceAt(2021), p2020)
		T.eq(P.priceAt(2020), p2020); T.eq(P.priceAt(2010), p2010)
		T.eq(P.priceAt(1850), 1)
		local t = P.yearTable(P.rates())
		T.eq(t[2150], p2020); T.eq(t[2019], P.priceAt(2019))
	end)
	P.CAP_YEAR = nil
	if not ok then error(err, 0) end
end)

-- D-20261115-72, D-20261117-05: vanilla's inflation setting is the speed
-- of both indices, the same factor on both, normal unchanged
T.test("inflation setting: read from base's params", function()
	T.eq(P.level({ [""] = { [P.SETTING_KEY] = 4 } }), 4)
	T.eq(P.level({ [""] = { [P.SETTING_KEY] = 0 } }), nil)
	T.eq(P.level({ [""] = { [P.SETTING_KEY] = 6 } }), nil)
	T.eq(P.level({ [""] = { [P.SETTING_KEY] = 2.5 } }), nil)
	T.eq(P.level({ [""] = { [P.SETTING_KEY] = "x" } }), nil)
	T.eq(P.level({ [""] = {} }), nil)
	T.eq(P.level({ [""] = 3 }), nil)
	T.eq(P.level({}), nil)
	T.eq(P.level(nil), nil)
end)

T.test("inflation setting: normal is the standard rates, as before", function()
	local r = P.rates(P.NORMAL_LEVEL)
	T.eq(P.NORMAL_LEVEL, 3)
	T.eq(r.price, 0.015); T.eq(r.wage, 0.025); T.eq(r.level, 3); T.eq(r.factor, 1)
	T.eq(P.PRICE_GROWTH, 0.015); T.eq(P.WAGE_GROWTH, 0.025)
	-- the default argument of priceAt / wageAt / yearTable is normal too
	T.near(P.priceAt(2020), 1.015 ^ 120, 1e-9)
	T.near(P.wageAt(2020), 1.025 ^ 120, 1e-9)
	T.eq(P.yearTable(P.rates(3))[1960], P.yearTable(P.rates())[1960])
end)

T.test("inflation setting: each level's rates, the same factor on both indices", function()
	local want = { { 0, 0 }, { 0.0075, 0.0125 }, { 0.015, 0.025 }, { 0.018, 0.03 }, { 0.021, 0.035 } }
	T.eq(#P.LEVELS, 5)
	for level = 1, 5 do
		local r = P.rates(level)
		T.near(r.price, want[level][1], 1e-12, "price " .. level)
		T.near(r.wage, want[level][2], 1e-12, "wage " .. level)
		T.eq(r.level, level)
		-- one factor: each rate is its standard rate x the level's factor
		T.near(r.price, P.PRICE_GROWTH * r.factor, 1e-12)
		T.near(r.wage, P.WAGE_GROWTH * r.factor, 1e-12)
		T.eq(r.factor, P.LEVELS[level].factor)
		if level > 1 then
			T.truthy(r.factor > P.rates(level - 1).factor, "levels in vanilla's order, none to very high")
		end
	end
	-- none: neither index moves, ever
	local none = P.rates(1)
	T.eq(P.priceAt(2046, none), 1); T.eq(P.wageAt(2100, none), 1)
	for _, v in pairs(P.yearTable(none)) do T.eq(v, 1) end
end)

T.test("inflation setting: unreadable or odd levels count as normal", function()
	for _, bad in ipairs({ nil, 0, 6, 2.5, -1, "3", "x", true, {} }) do
		local r = P.rates(bad)
		T.eq(r.price, 0.015, tostring(bad)); T.eq(r.wage, 0.025, tostring(bad))
		T.eq(r.level, nil, tostring(bad)); T.eq(r.factor, 1)
	end
	local w = T.mock.world()
	api.engine.config.getModParams = function() return { [""] = { [P.SETTING_KEY] = 5 }, hummer_age_of_mobility = {} } end
	P._resetForTests()
	T.eq(P.currentRates().level, 5)
	T.near(P.currentRates().price, 0.021, 1e-12)
	T.near(P.currentRates().wage, 0.035, 1e-12)
	-- the indices the money features read follow it
	w.year = 1950
	local ctx = { isOn = function(id) return id == "price_index" end }
	T.near(P.source(ctx), 1.021 ^ 50, 1e-9)
	T.near(P.wage(ctx), 1.035 ^ 50, 1e-9)
	-- unreadable params: normal rates, and read again next time
	P._resetForTests()
	w.paramsFail = true
	api.engine.config.getModParams = function() error("not ready") end
	T.eq(P.currentRates().level, nil)
	T.eq(P.currentRates().price, 0.015)
	T.eq(P.currentRates().wage, 0.025)
	api.engine.config.getModParams = function() return { [""] = { [P.SETTING_KEY] = 2 } } end
	T.eq(P.currentRates().level, 2)
	-- params without base's settings: normal, not kept, so the level is
	-- taken once it can be read (else fares would stay normal while the
	-- buildings' table has the real level)
	P._resetForTests()
	api.engine.config.getModParams = function() return { hummer_age_of_mobility = {} } end
	T.eq(P.currentRates().price, 0.015)
	T.eq(P.currentRates().level, nil)
	api.engine.config.getModParams = function() return { [""] = { [P.SETTING_KEY] = 5 } } end
	T.eq(P.currentRates().level, 5)
	-- once read, kept
	api.engine.config.getModParams = function() return { [""] = { [P.SETTING_KEY] = 1 } } end
	T.eq(P.currentRates().level, 5)
	P._resetForTests()
end)

-- the late game stays sane at every level: 2046 (the save the design was
-- measured on, D-20261115-14) at most about x2.4 normal's price index, and
-- the wage index over the price index (how much dearer a crew gets against
-- fares) at most x1.75 normal's
T.test("inflation setting: the 2046 indices stay within bounds at every level", function()
	local n = P.rates(3)
	local nP, nW = P.priceAt(2046, n), P.wageAt(2046, n)
	T.near(nP, 8.79, 0.01); T.near(nW, 36.79, 0.01)
	local prevP, prevW = 0, 0
	for level = 1, 5 do
		local r = P.rates(level)
		local p, w = P.priceAt(2046, r), P.wageAt(2046, r)
		T.truthy(p >= prevP and w >= prevW, "grows with the level " .. level)
		prevP, prevW = p, w
		T.truthy(p <= nP * 2.4, "price 2046 at level " .. level .. ": " .. p)
		T.truthy((w / p) <= (nW / nP) * 1.75, "wage over price 2046 at level " .. level .. ": " .. w / p)
		T.truthy(w >= p, "wages never fall behind prices")
	end
	T.near(P.priceAt(2046, P.rates(5)), 20.79, 0.01)
	T.near(P.wageAt(2046, P.rates(5)), 151.8, 0.1)
end)

T.test("inflation setting: the player-facing words", function()
	T.eq(P.percent(0.015), "1.5%"); T.eq(P.percent(0.0075), "0.75%"); T.eq(P.percent(0), "0%")
	T.eq(P.percent(0.03), "3%"); T.eq(P.percent(0.021), "2.1%")
	-- vanilla's name of the setting and of its levels (base.mo)
	for _, w in ipairs({ "バニラ", "「インフレ」", "物価と賃金の上がる速さ", "ランクによる運賃の減額", "AoM が止めて" }) do
		T.truthy(P.EXPLAIN.ja:find(w, 1, true), "ja: " .. w)
	end
	for _, w in ipairs({ "vanilla", "\"Inflation\"", "prices and wages rise", "rank-based fare cut" }) do
		T.truthy(P.EXPLAIN.en:find(w, 1, true), "en: " .. w)
	end
	T.eq(P.EXPLAIN.ja:find("インフレ係数", 1, true), nil, "vanilla's screen says インフレ")
	T.eq(P.EXPLAIN.ja:find("詳細設定", 1, true), nil, "vanilla's tab is ゲームプレイ設定")
	T.truthy(P.EXPLAIN.ja:find("ゲームプレイ設定「インフレ」（「経済」の欄", 1, true))
	T.truthy(P.EXPLAIN.ja:find("難易度", 1, true), "the difficulty presets set it")
	T.truthy(P.CHANGE_NOTE.ja:find("1900年から", 1, true)); T.truthy(P.CHANGE_NOTE.en:find("from 1900", 1, true))
	local names = { "なし", "低い", "普通", "高い", "とても高い" }
	for i, l in ipairs(P.LEVELS) do T.eq(l.ja, names[i]) end
	T.eq(P.levelText(3, "ja"), "「普通」（物価 年1.5%、賃金 年2.5%）")
	T.eq(P.levelText(1, "en"), "\"None\" (prices 0% a year, wages 0% a year)")
	T.eq(P.levelText(5, "ja"), "「とても高い」（物価 年2.1%、賃金 年3.5%）")
	T.truthy(P.levelText(nil, "ja"):find("読めないので「普通」", 1, true))
	T.truthy(P.levelText(0, "en"):find("taken as \"Normal\"", 1, true))
	local all = P.levelsText("ja")
	for i, l in ipairs(P.LEVELS) do
		T.truthy(all:find("「" .. l.ja .. "」物価 年" .. P.percent(P.rates(i).price), 1, true), l.ja)
	end
	T.truthy(P.levelsText("en"):find("Very High 2.1% / 3.5%", 1, true))
end)

T.test("source / wage: the year's index while price_index is on, 1 otherwise", function()
	local w = T.mock.world()
	P._resetForTests()
	local on = { isOn = function(id) return id == "price_index" end }
	local off = { isOn = function() return false end }
	w.year = 2020
	T.near(P.value(on), 1.015 ^ 120, 1e-9)
	T.near(P.wage(on), 1.025 ^ 120, 1e-9)
	T.eq(P.value(off), 1); T.eq(P.wage(off), 1)
	T.eq(P.value(nil), 1); T.eq(P.wage(nil), 1)
	T.eq(P.value({}), 1)
	w.year = 1900
	T.eq(P.value(on), 1)
	-- no year yet (load time): 1
	w.year = nil
	T.eq(P.value(on), 1); T.eq(P.wage(on), 1)
	P._resetForTests()
end)

-- U1 (D-20261216-17, replacing D-20261216-09's half): the crew's factor by
-- carrier, one table for the bill, the statistics tab and transit_subsidy
T.test("crew factor U1: ROAD x0.4, TRAM x0.7, every other carrier and anything odd x1", function()
	T.eq(P.crewFactor("ROAD"), 0.4)
	T.eq(P.crewFactor("TRAM"), 0.7)
	for _, c in ipairs({ "RAIL", "WATER", "AIR", "OTHER" }) do T.eq(P.crewFactor(c), 1, c) end
	for _, c in ipairs({ nil, 3, "", "road", "tram", "BUS", {} }) do T.eq(P.crewFactor(c), 1, tostring(c)) end
	T.eq(P.crewFactor(), 1)
	local W = P.wageAt(1955)
	T.near(P.crewYear(60000, W, "ROAD"), 24000 * W, 1e-6)
	T.near(P.crewYear(60000, W, "TRAM"), 42000 * W, 1e-6)
	T.eq(P.crewYear(60000, W, "RAIL"), 60000 * W)
	T.eq(P.crewYear(60000, W, "WATER"), 60000 * W)
	T.eq(P.crewYear(60000, W, "AIR"), 60000 * W)
	T.eq(P.crewYear(60000, W, nil), 60000 * W)
	-- an unreadable setting or index: none rather than a broken amount
	T.eq(P.crewYear(nil, W, "ROAD"), nil)
	T.eq(P.crewYear(60000, nil, "TRAM"), nil)
	T.eq(P.crewYear("x", W, "RAIL"), nil)
	-- every key of the table is a carrier the bill counts (a typo would
	-- leave that carrier at x1 without a word)
	local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"
	local known = {}
	for _, c in ipairs(bill.CARRIERS) do known[c] = true end
	local n = 0
	for k, f in pairs(P.CREW_FACTOR) do
		n = n + 1
		T.truthy(known[k], "CREW_FACTOR key " .. tostring(k) .. " is in bill.CARRIERS")
		T.eq(type(f), "number", k)
	end
	T.eq(n, 2, "ROAD and TRAM only (the decision: buses and trucks, trams; the rest whole)")
end)
