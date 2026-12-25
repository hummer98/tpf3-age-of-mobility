-- The AoM window's statistics tab, stage 2 (D-20261215-11, D-20261225-02):
-- the card and the tables made from the finance table's month columns, the bill ring and
-- the lines (aom_window/stats.lua), the GUI reader (stats_live.lua) and the
-- read-only readout (stats_readout.lua). The plan's acceptance U3-U7, U9.
local T = ...
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/stats_live.lua"
local readout = require "hummer_age_of_mobility::/features/aom_window/stats_readout.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local P = require "hummer_age_of_mobility::/core/price_index.lua"

local MINUS = "\226\136\146"

-- journal enums as numbers; the vehicles' carrier enum another set (the
-- code maps them by name), as price_index_test.lua has them
local J = {
	Type = { LOAN = 0, INTEREST = 1, CONSTRUCTION = 2, ACQUISITION = 3, MAINTENANCE = 4, INCOME = 5, OTHER = 6, SUBSIDY = 7 },
	Maintenance = { VEHICLE = 0, INFRASTRUCTURE = 1, OTHER = 2, VEHICLE_MAINTENANCE = 3 },
	Construction = { STREET = 0, TRACK = 1, SIGNAL = 2, STATION = 3, DEPOT = 4, BULLDOZER = 5, WAREHOUSE = 6, OTHER = 7 },
	Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, OTHER = 3, AIR = 4, WATER = 5 },
}
local CARRIER_ENUM = { ROAD = 10, RAIL = 11, TRAM = 12, OTHER = 13, AIR = 14, WATER = 15 }

-- 12 whole months of v each, then the month under way (left out)
local function cols(v, current, n)
	local t = {}
	for i = 1, (n or 13) - 1 do t[i] = v end
	t[#t + 1] = current or 0
	return t
end

-- the mock's year is 1200 ms: a month column is 100 ms; the column now
local NOW = 20

-- The sample: per month ROAD income 100, VEHICLE -30, VMAINT -10, STREET
-- -5, a depot -2; RAIL income 200, VEHICLE -80, VMAINT -20, TRACK -10,
-- SIGNAL -1, MAINTENANCE / OTHER -1; WATER income 10, VEHICLE -40; AIR
-- nothing; general: a warehouse -3, MAINTENANCE / OTHER -4 (the upgrades),
-- SUBSIDY 6; interest -7. The month under way holds -999 / 9999 in every
-- row (must not count).
local function sampleFin(n)
	n = n or 13
	local function c(v) return cols(v, v > 0 and 9999 or -999, n) end
	return {
		columns = n,
		by = {
			ROAD = { income = c(100), vehicle = c(-30), vmaint = c(-10), street = c(-5), infra_other = c(-2) },
			RAIL = { income = c(200), vehicle = c(-80), vmaint = c(-20), track = c(-10), signal = c(-1), maint_other = c(-1) },
			WATER = { income = c(10), vehicle = c(-40) },
			AIR = { income = c(0), vehicle = c(0) },
			OTHER = { infra_other = c(-3), maint_other = c(-4), subsidy = c(6) },
		},
		interest = c(-7),
	}
end

-- the ring of the same months: per month ROAD crew -10, RAIL crew -20,
-- TRAM ageing -2 (ROAD's), RAIL ageing -5, upgrades -4, ROAD subsidy 6;
-- the column now has large amounts that must not count
local function sampleRing(months)
	local r
	for col = NOW - (months or 12), NOW - 1 do
		r = billRing.add(r, col, "ROAD", "crew", -10)
		r = billRing.add(r, col, "RAIL", "crew", -20)
		r = billRing.add(r, col, "TRAM", "aging", -2)
		r = billRing.add(r, col, "RAIL", "aging", -5)
		r = billRing.add(r, col, nil, "upgrades", -4)
		r = billRing.add(r, col, "ROAD", "subsidy", 6)
	end
	for _, k in ipairs({ "crew", "aging", "subsidy" }) do r = billRing.add(r, NOW, "RAIL", k, -100000) end
	r = billRing.add(r, NOW, nil, "upgrades", -100000)
	return r
end

local function rowOf(t1, carrier)
	for _, r in ipairs(t1.rows) do if r.carrier == carrier then return r end end
end

local function costRow(t2, key)
	for _, r in ipairs(t2.rows) do if r.key == key then return r end end
end

-- over: fields to change; NONE for a field to leave out (pairs skips a nil)
local NONE = {}
local function build(over)
	local input = { fin = sampleFin(), ring = sampleRing(), nowCol = NOW, lines = {}, price = 2, wage = 3,
		crewYear = 1200, vehicles = { ROAD = 4, TRAM = 2, RAIL = 3, WATER = 1 }, pastLife = 2 }
	for k, v in pairs(over or {}) do
		if v == NONE then input[k] = nil else input[k] = v end
	end
	return stats.build(input)
end

------------------------------------------------------------------------
-- U3 table 1
------------------------------------------------------------------------

T.test("U3 table 1: the 12 columns before the month under way, summed by carrier", function()
	local b = build()
	T.eq(b.period.n, 12)
	T.eq(b.period.from, NOW - 12)
	T.eq(b.period.to, NOW - 1)
	local road, rail, water = rowOf(b.t1, "ROAD"), rowOf(b.t1, "RAIL"), rowOf(b.t1, "WATER")
	T.eq(road.income, 1200)
	T.eq(road.cost, (30 + 10 + 5 + 2) * 12, "every MAINTENANCE row of the carrier")
	T.eq(road.balance, 1200 - 564)
	T.eq(rail.income, 2400)
	T.eq(rail.cost, (80 + 20 + 10 + 1 + 1) * 12)
	T.eq(rail.balance, 2400 - 1344)
	T.eq(water.balance, 120 - 480, "a loss is negative")
	-- the rows in table 1's order; the general costs and the interest last
	local order = {}
	for i, r in ipairs(b.t1.rows) do order[i] = r.carrier end
	T.eq(table.concat(order, ","), "RAIL,ROAD,WATER,OTHER,INTEREST,SUBSIDY")
end)

T.test("U3 table 1: a carrier without a value has no row, and is not an option of the filter", function()
	local b = build()
	T.eq(rowOf(b.t1, "AIR"), nil, "AIR all 0")
	T.eq(table.concat(b.t1.options, ","), "RAIL,ROAD,WATER", "no option for what has no carrier")
	T.eq(table.concat(b.options, ","), "all,RAIL,ROAD,WATER")
	T.eq(b.t2.AIR, nil)
	T.eq(b.t3.AIR, nil)
	-- a carrier missing from the table altogether
	local fin = sampleFin()
	fin.by.AIR = nil
	T.eq(rowOf(build({ fin = fin }).t1, "AIR"), nil)
end)

T.test("A4 table 1: what has no carrier in a row of its own, the interest in another; each left out at 0; the total the whole company's", function()
	local b = build()
	local other, interest = rowOf(b.t1, "OTHER"), rowOf(b.t1, "INTEREST")
	T.eq(other.cost, (3 + 4) * 12, "the warehouse and the upgrades")
	T.eq(other.income, nil); T.eq(other.subsidy, nil, "the subsidies are not in it")
	T.eq(other.balance, -84)
	T.eq(interest.cost, 84, "a loan"); T.eq(interest.balance, -84)
	T.eq(interest.income, nil); T.eq(interest.subsidy, nil)
	local t = b.t1.total
	T.eq(t.income, 1200 + 2400 + 120)
	T.eq(t.cost, 564 + 1344 + 480 + 84 + 84)
	T.eq(t.subsidy, 72)
	T.eq(t.balance, t.income - t.cost + t.subsidy)
	T.eq(t.none, false)
	-- no loan, no general rows: neither row
	local fin = sampleFin()
	fin.by.OTHER, fin.interest = nil, cols(0)
	b = build({ fin = fin })
	T.eq(rowOf(b.t1, "OTHER"), nil); T.eq(rowOf(b.t1, "INTEREST"), nil)
	T.eq(b.t1.total.cost, 564 + 1344 + 480)
	-- a general income alone is a row too
	fin.by.OTHER = { income = cols(2) }
	T.eq(rowOf(build({ fin = fin }).t1, "OTHER").income, 24)
end)

T.test("A4 table 1: the bars, the income and the cost over the largest of all of them", function()
	local b = build()
	local rail, water, other = rowOf(b.t1, "RAIL"), rowOf(b.t1, "WATER"), rowOf(b.t1, "OTHER")
	T.near(rail.incomeBar, 1)
	T.near(rail.costBar, 1344 / 2400)
	T.near(water.incomeBar, 120 / 2400); T.near(water.costBar, 480 / 2400)
	T.eq(other.incomeBar, 0); T.near(other.costBar, 84 / 2400)
	T.eq(b.t1.total.incomeBar, nil, "the total has none")
	-- a negative income (not real): no bar, nothing past 1
	local fin = sampleFin()
	fin.by.WATER.income = cols(-1000)
	for _, r in ipairs(build({ fin = fin }).t1.rows) do
		if r.carrier ~= "SUBSIDY" then T.truthy(r.incomeBar >= 0 and r.incomeBar <= 1 and r.costBar >= 0 and r.costBar <= 1, r.carrier) end
	end
end)

T.test("U3 table 1: the subsidies = the SUBSIDY rows over the N columns, in the balance; the ring's apart; none: no column", function()
	local fin = sampleFin()
	fin.by.OTHER.subsidy = nil
	local b = build({ fin = fin })
	local road = rowOf(b.t1, "ROAD")
	T.eq(road.subsidy, 0)
	T.eq(b.t1.hasSubsidy, false)
	T.eq(road.balance, 1200 - 564)
	T.eq(road.ringSubsidy, 72, "the ring's ROAD subsidy kept apart, the month now left out")
	T.eq(b.t1.total.ringSubsidy, 72)
	T.eq(b.t1.total.subsidy, 0)
	-- the carrier's own SUBSIDY row: the subsidies, income and cost as they were
	fin.by.ROAD.subsidy = cols(50)
	fin.by.WATER.subsidy = cols(5)
	b = build({ fin = fin })
	road = rowOf(b.t1, "ROAD")
	T.eq(b.t1.hasSubsidy, true)
	T.eq(rowOf(b.t1, "SUBSIDY"), nil, "a carrier's alone: no row of the game's own")
	T.eq(road.subsidy, 600, "12 columns, the month under way left out")
	T.eq(road.income, 1200)
	T.eq(road.cost, 564)
	T.eq(road.balance, 1200 - 564 + 600, "income - cost + subsidies")
	T.eq(rowOf(b.t1, "WATER").balance, 120 - 480 + 60)
	T.eq(rowOf(b.t1, "RAIL").subsidy, 0)
	T.eq(b.t1.total.subsidy, 660)
	-- the game's own alone, without a carrier: a row, no column
	b = build({ fin = { columns = 13, by = { RAIL = { income = cols(10) }, OTHER = { subsidy = cols(6) } } } })
	T.eq(b.t1.hasSubsidy, false)
	T.eq(rowOf(b.t1, "OTHER"), nil, "nothing for industries and warehouses")
	local own = rowOf(b.t1, "SUBSIDY")
	T.eq(own.subsidy, 72); T.eq(own.balance, 72)
	T.eq(own.income, nil); T.eq(own.cost, nil); T.eq(own.incomeBar, nil); T.eq(own.costBar, nil)
	T.eq(b.t1.total.balance, 120 + 72); T.eq(b.t1.total.income, 120); T.eq(b.t1.total.cost, 0)
	T.eq(b.card.all.subsidy, 72); T.eq(b.card.all.balance, 192)
	T.eq(b.card.RAIL.subsidy, 0, "no carrier's")
	-- both: the row and the column
	fin = sampleFin()
	fin.by.ROAD.subsidy = cols(50)
	b = build({ fin = fin })
	T.eq(b.t1.hasSubsidy, true)
	T.eq(rowOf(b.t1, "SUBSIDY").subsidy, 72); T.eq(rowOf(b.t1, "ROAD").subsidy, 600)
	T.eq(b.t1.total.subsidy, 672)
	T.eq(b.t1.total.balance, b.t1.total.income - b.t1.total.cost + 672)
	-- a carrier with a subsidy alone has no value: no row, no column
	fin = sampleFin()
	fin.by.OTHER.subsidy = nil
	fin.by.AIR = { subsidy = cols(9) }
	b = build({ fin = fin })
	T.eq(rowOf(b.t1, "AIR"), nil)
	T.eq(b.t1.hasSubsidy, false)
end)

T.test("U3 table 1: one carrier only; the TRAM key read as ROAD", function()
	local fin = { columns = 13, by = { RAIL = { income = cols(10), vehicle = cols(-4) } }, interest = cols(0) }
	local b = build({ fin = fin, ring = NONE })
	T.eq(table.concat(b.options, ","), "all,RAIL")
	T.eq(rowOf(b.t1, "RAIL").balance, 72)
	T.near(rowOf(b.t1, "RAIL").incomeBar, 1)
	T.eq(#b.t1.rows, 1)
	T.eq(stats.carrierKey("TRAM"), "ROAD")
	T.eq(stats.carrierKey("RAIL"), "RAIL")
end)

------------------------------------------------------------------------
-- U4 table 2
------------------------------------------------------------------------

T.test("U4 table 2: running = the VEHICLE rows - the ring's crew - ageing; AoM's rows marked", function()
	local t2 = build().t2.all
	T.eq(costRow(t2, "running").amount, (30 + 80 + 40) * 12 - (10 + 20) * 12 - (2 + 5) * 12)
	T.eq(costRow(t2, "crew").amount, 360)
	T.eq(costRow(t2, "aging").amount, 84, "the tram's ageing in ROAD's, summed")
	T.eq(costRow(t2, "vmaint").amount, 360)
	T.eq(costRow(t2, "infra").amount, (5 + 10 + 1) * 12, "track, street, signal")
	T.eq(costRow(t2, "stations").amount, (2 + 1 + 3) * 12, "other infrastructure, other maintenance, the warehouse")
	T.eq(costRow(t2, "upgrades").amount, 48)
	T.eq(costRow(t2, "interest").amount, 84)
	T.truthy(costRow(t2, "crew").aom)
	T.truthy(costRow(t2, "aging").aom)
	T.truthy(costRow(t2, "upgrades").aom)
	T.eq(costRow(t2, "running").aom, false)
	T.eq(costRow(t2, "interest").aom, false)
	-- the crew row's tooltip figures: the vehicles now (TRAM in ROAD's) x a year
	T.eq(costRow(t2, "crew").vehicles, 10)
	T.eq(costRow(t2, "crew").perVehicleYear, 1200)
	-- the ageing row: the vehicles past their lifespan, not by carrier
	T.eq(costRow(t2, "aging").pastLife, 2)
	T.eq(costRow(build().t2.RAIL, "aging").pastLife, nil)
	T.eq(costRow(build({ pastLife = NONE }).t2.all, "aging").pastLife, nil)
end)

T.test("U4 table 2: largest first (a tie in the fixed order), shares add up to 100 +-1, bar = amount / largest", function()
	local t2 = build().t2.all
	local keys = {}
	for i, r in ipairs(t2.rows) do keys[i] = r.key end
	T.eq(table.concat(keys, ","), "running,crew,vmaint,infra,aging,interest,stations,upgrades")
	local pct, share = 0, 0
	for i, r in ipairs(t2.rows) do
		if i > 1 then T.truthy(t2.rows[i - 1].amount >= r.amount) end
		pct, share = pct + r.pct, share + r.share
	end
	T.truthy(math.abs(pct - 100) <= 1, "pct " .. pct)
	T.near(share, 1, 1e-9)
	T.eq(t2.total, 2556)
	T.near(t2.rows[1].bar, 1)
	T.near(costRow(t2, "crew").bar, 360 / 1356)
	-- shares that round to 101: three equal rows
	local fin = { columns = 13, by = { RAIL = { vehicle = cols(-1), vmaint = cols(-1), track = cols(-1) } }, interest = cols(0) }
	local t = build({ fin = fin, ring = NONE }).t2.all
	local p = 0
	for _, r in ipairs(t.rows) do p = p + r.pct end
	T.truthy(math.abs(p - 100) <= 1, "pct " .. p)
end)

T.test("A4 table 2: all = table 1's total cost, whatever the general rows hold", function()
	local b = build()
	T.eq(b.t2.all.total, b.t1.total.cost)
	T.eq(b.t2.all.aom, 360 + 84 + 48, "AoM's own rows")
	-- a general MAINTENANCE / OTHER beyond AoM's upgrades is not lost
	local fin = sampleFin()
	fin.by.OTHER.maint_other = cols(-10)
	b = build({ fin = fin })
	T.eq(costRow(b.t2.all, "upgrades").amount, 48)
	T.eq(costRow(b.t2.all, "stations").amount, (2 + 1 + 3 + 6) * 12)
	T.eq(b.t2.all.total, b.t1.total.cost)
	-- without the ring too
	b = build({ ring = NONE })
	T.eq(b.t2.all.total, b.t1.total.cost)
	T.eq(b.t2.all.aom, 0)
	-- the period's total is the finance table's alone, as the 12 months
	-- before is: another ring moves nothing between them
	local want = build().t1.total.cost
	T.eq(b.t1.total.cost, want)
	T.eq(build({ ring = billRing.add(sampleRing(), NOW - 2, nil, "upgrades", -5000) }).t1.total.cost, want)
	T.eq(build({ ring = billRing.add(sampleRing(), NOW - 2, nil, "upgrades", -5000) }).t2.all.total, want)
	local whole = 0
	for _, kinds in pairs(b.sums.by) do for _, k in ipairs(stats.MAINTENANCE) do whole = whole - (kinds[k] or 0) end end
	T.eq(want, whole - b.sums.interest)
end)

------------------------------------------------------------------------
-- the card on top and the 12 months before
------------------------------------------------------------------------

-- the finance table read back over the 12 months before: n columns, the
-- last the month under way (current false: a whole month); RAIL income 1 and
-- vehicles -3 in the older ones, 200 and -80 in the last 12 whole months
local function prevFin(n, current)
	local income, vehicle, infra, interest = {}, {}, {}, {}
	local whole = current == false and n or n - 1
	for i = 1, n do
		local old = i <= whole - 12
		income[i] = i > whole and 9999 or old and 1 or 200
		vehicle[i] = i > whole and -999 or old and -3 or -80
		infra[i], interest[i] = old and -2 or -50, old and -1 or -50
	end
	return { columns = n, current = current, by = { RAIL = { income = income, vehicle = vehicle }, OTHER = { infra_other = infra } }, interest = interest }
end

T.test("A1 the card = table 1's total, and with a filter that carrier's row; the balance = income - expenses + subsidies", function()
	local fin = sampleFin()
	fin.by.ROAD.subsidy = cols(50)
	local b = build({ fin = fin })
	T.eq(b.card.all.subsidy, 672)
	for _, o in ipairs(b.options) do
		local c, row = b.card[o], o == "all" and b.t1.total or rowOf(b.t1, o)
		for _, k in ipairs({ "income", "cost", "subsidy", "balance" }) do T.eq(c[k], row[k], o .. " " .. k) end
		T.eq(c.balance, c.income - c.cost + c.subsidy, o)
		T.eq(c.cost, b.t2[o].total, o .. ": the expenses broken down in table 2")
		T.eq(c.aom, b.t2[o].aom, o)
		T.eq(c.prev, nil)
	end
	T.near(b.card.all.aomShare, 492 / 2556)
	T.eq(b.card.RAIL.aom, 240 + 60)
	-- no costs: no share; no whole month: no figures
	b = build({ fin = { columns = 13, by = { RAIL = { income = cols(5) } } }, ring = NONE })
	T.eq(b.card.all.aom, 0); T.eq(b.card.all.aomShare, nil)
	T.eq(build({ fin = sampleFin(1) }).card.all.none, true)
end)

-- table 2's percents of AoM's own rows added up, as the player would
local function aomPcts(t2)
	local s, rows = 0, 0
	for _, r in ipairs(t2.rows) do if r.aom then s, rows = s + r.pct, rows + 1 end end
	return s, rows
end

T.test("A1 the card's percent of AoM's costs = its rows' percents in table 2 added up, whatever the filter", function()
	local function last(v) local t = cols(0); t[12] = v; return t end
	local function rounded(c) return math.floor(c.aomShare * 100 + 0.5) end
	-- the test game's figures: 886 of 13,690 is 6.47%, 6 rounded alone but 7
	-- in the breakdown, whose percents add up to 100
	local fin = { columns = 13, by = { RAIL = { vehicle = last(-6596 - 886), vmaint = last(-3446), track = last(-2762) } } }
	local b = build({ fin = fin, ring = billRing.add(nil, NOW - 1, "RAIL", "crew", -886) })
	T.eq(b.card.all.cost, 13690); T.eq(rounded(b.card.all), 6)
	T.eq(costRow(b.t2.all, "crew").pct, 7)
	for _, o in ipairs({ "all", "RAIL" }) do T.eq(b.card[o].aomPct, 7, o) end
	-- a carrier with two rows of AoM's, 10.4% each: 21 rounded alone, 10 + 10
	fin.by.ROAD = { vehicle = last(-4045 - 1040 - 1040), vmaint = last(-2045), street = last(-1830) }
	local ring = billRing.add(billRing.add(nil, NOW - 1, "ROAD", "crew", -1040), NOW - 1, "ROAD", "aging", -1040)
	ring = billRing.add(ring, NOW - 1, "RAIL", "crew", -886)
	b = build({ fin = fin, ring = ring })
	T.eq(rounded(b.card.ROAD), 21); T.eq(b.card.ROAD.aomPct, 20)
	for _, o in ipairs({ "all", "ROAD", "RAIL" }) do T.eq(b.card[o].aomPct, (aomPcts(b.t2[o])), o) end
	T.eq(select(2, aomPcts(b.t2.ROAD)), 2)
	-- a cost given back: each row rounded alone, 10 + 10 - 2 (18.8% in all)
	fin = { columns = 13, by = { ROAD = { vehicle = last(-812 - 104 - 104) }, OTHER = { maint_other = last(20) } } }
	ring = billRing.add(billRing.add(nil, NOW - 1, "ROAD", "crew", -104), NOW - 1, "ROAD", "aging", -104)
	ring = billRing.add(ring, NOW - 1, nil, "upgrades", 20)
	b = build({ fin = fin, ring = ring })
	T.eq(costRow(b.t2.all, "upgrades").pct, -2)
	T.eq(rounded(b.card.all), 19); T.eq(b.card.all.aomPct, 18)
	-- the ordinary sample, every option; no costs: no percent
	b = build()
	for _, o in ipairs(b.options) do T.eq(b.card[o].aomPct, (aomPcts(b.t2[o])), o) end
	T.eq(build({ fin = { columns = 13, by = { RAIL = { income = cols(5) } } }, ring = NONE }).card.all.aomPct, nil)
end)

T.test("A2 the 12 months before: only with all 24 months (25 columns, or 24 without the month under way's)", function()
	for _, x in ipairs({ { 12 }, { 13 }, { 23 }, { 24 }, { 23, false }, { 25, nil, true }, { 24, false, true }, { 25, false, true }, { 40, nil, true } }) do
		local b = build({ prevFin = prevFin(x[1], x[2]) })
		local what = x[1] .. " columns, current " .. tostring(x[2])
		T.eq(b.prev ~= nil, x[3] == true, what)
		T.eq(b.card.all.prev ~= nil, x[3] == true, what)
		if x[3] then
			T.eq(b.prev.from, NOW - 24); T.eq(b.prev.to, NOW - 13)
			local c = b.card.all.prev
			T.eq(c.income, 12, what); T.eq(c.cost, (3 + 2 + 1) * 12, what .. ": the general rows and the interest in it")
			T.eq(c.balance, 12 - 72, what)
			T.eq(b.card.RAIL.prev.cost, 36); T.eq(b.card.RAIL.prev.balance, -24)
			T.eq(b.card.ROAD.prev.income, 0, "nothing then: 0")
		end
	end
	-- the period short of a year: not compared with a whole one
	T.eq(build({ fin = sampleFin(5), prevFin = prevFin(25) }).prev, nil)
	-- a loan then only
	T.eq(stats.sumPrevious(nil), nil); T.eq(stats.sumPrevious({}), nil)
end)

T.test("U4 table 2: a carrier: only its values, no upgrades and interest, the total its table 1 cost", function()
	local b = build()
	local rail = b.t2.RAIL
	T.eq(rail.filter, "RAIL")
	T.eq(costRow(rail, "upgrades"), nil)
	T.eq(costRow(rail, "interest"), nil)
	T.eq(costRow(rail, "running").amount, 960 - 240 - 60)
	T.eq(costRow(rail, "crew").amount, 240)
	T.eq(costRow(rail, "aging").amount, 60)
	T.eq(costRow(rail, "stations").amount, 12, "the carrier's MAINTENANCE / OTHER, not the warehouse")
	T.eq(rail.total, rowOf(b.t1, "RAIL").cost)
	T.eq(costRow(rail, "crew").vehicles, 3, "that carrier's vehicles")
	for _, c in ipairs({ "ROAD", "WATER" }) do T.eq(b.t2[c].total, rowOf(b.t1, c).cost, c) end
	T.eq(costRow(b.t2.ROAD, "crew").vehicles, 6, "the trams in ROAD's")
end)

T.test("U4 table 2: a row of 0 is left out", function()
	local water = build().t2.WATER
	T.eq(#water.rows, 1, "WATER has only its VEHICLE row")
	T.eq(water.rows[1].key, "running")
	T.eq(water.rows[1].pct, 100)
	-- no ring at all: no crew, ageing, upgrades rows
	local all = build({ ring = NONE }).t2.all
	T.eq(costRow(all, "crew"), nil)
	T.eq(costRow(all, "aging"), nil)
	T.eq(costRow(all, "upgrades"), nil)
	T.eq(costRow(all, "running").amount, 1800, "the whole VEHICLE rows")
	-- no interest
	local fin = sampleFin()
	fin.interest = nil
	T.eq(costRow(build({ fin = fin }).t2.all, "interest"), nil)
end)

------------------------------------------------------------------------
-- U5 table 3
------------------------------------------------------------------------

-- n lines with balances n, n-1, ..., 1 (each 1 vehicle, no AoM part)
local function linesOf(n)
	local out = {}
	for i = 1, n do out[i] = { id = i, name = "L" .. i, carrier = "RAIL", vehicles = 1, all = (n - i + 1), running = 0, vmaint = 0 } end
	return out
end

local function ids(list)
	local t = {}
	for i, r in ipairs(list) do t[i] = tostring(r.id) end
	return table.concat(t, ",")
end

-- a line of each balance (id = its place)
local function balances(...)
	local out = {}
	for i, v in ipairs({ ... }) do out[i] = { id = i, name = "L" .. i, carrier = "RAIL", vehicles = 1, all = v } end
	return out
end

T.test("A3 table 3: the lines below 0 worst first, the others best first, 5 each; no line in both", function()
	local t = stats.table3(linesOf(0), 12, 0)
	T.eq(t.status, "none")
	T.eq(#t.top, 0); T.eq(#t.losing, 0)
	-- 0 losing, 3 profitable
	t = stats.table3(linesOf(3), 12, 0)
	T.eq(t.status, "ready")
	T.eq(ids(t.top), "1,2,3")
	T.eq(#t.losing, 0); T.eq(t.losingCount, 0); T.eq(t.losingTotal, 0)
	-- 0 profitable
	t = stats.table3(balances(-1, -5, -3), 12, 0)
	T.eq(t.status, "ready")
	T.eq(#t.top, 0)
	T.eq(ids(t.losing), "2,3,1")
	T.eq(t.losingCount, 3); T.eq(t.losingTotal, -9); T.eq(t.count, 3)
	-- 3 profitable (one at 0) and 7 losing: the count and the total of all 7
	t = stats.table3(balances(10, -1, -2, 0, -3, -4, 5, -5, -6, -7), 12, 0)
	T.eq(ids(t.top), "1,7,4", "a balance of 0 is no loss")
	T.eq(ids(t.losing), "10,9,8,6,5")
	T.eq(t.losingCount, 7); T.eq(t.losingTotal, -28); T.eq(t.count, 10)
	T.eq(t.bottom, nil)
	-- more than 5 profitable
	T.eq(ids(stats.table3(linesOf(11), 12, 0).top), "1,2,3,4,5")
end)

T.test("U5 table 3: a line without vehicles is left out; nil while pending", function()
	local list = linesOf(3)
	list[2].vehicles = 0
	local t = stats.table3(list, 12, 0)
	T.eq(ids(t.top), "1,3")
	T.eq(t.count, 2)
	T.eq(stats.table3(nil, 12, 0).status, "pending")
	-- only lines without vehicles: "none"
	T.eq(stats.table3({ { id = 1, vehicles = 0, all = 5 } }, 12, 0).status, "none")
end)

T.test("U5 table 3: the AoM part (vehicles x a year + the month's ageing x 12) in the cost", function()
	-- all = income + running + vmaint (journal sign)
	local line = { id = 7, name = "X", carrier = "TRAM", vehicles = 4, all = 5000, running = -1000, vmaint = -200, agingMonth = 10 }
	local r = stats.lineRow(line, 12, 1200)
	T.eq(r.income, 6200)
	T.eq(r.vanillaCost, 1200)
	T.eq(r.crew, 4 * 1200)
	T.eq(r.aging, 120)
	T.eq(r.cost, 1200 + 4800 + 120)
	T.eq(r.balance, 6200 - 6120)
	T.eq(r.perVehicle, nil, "no per-vehicle figure since D-20261225-02")
	T.eq(r.key, "ROAD", "a tram line under ROAD")
	-- the same through table3, and the filter
	local t = stats.table3({ line, { id = 8, carrier = "RAIL", vehicles = 1, all = 1 } }, 12, 1200, "ROAD")
	T.eq(ids(t.top), "7")
	T.eq(t.top[1].balance, 80)
	T.eq(ids(stats.table3({ line }, 12, 1200, "RAIL").top), "")
	T.eq(stats.table3({ line }, 12, 1200, "RAIL").status, "none")
end)

T.test("U5 table 3: through build, per option", function()
	local lines = {
		{ id = 1, carrier = "TRAM", vehicles = 2, all = 900, running = -100, vmaint = -50 },
		{ id = 2, carrier = "BUS?", vehicles = 1, all = 100 },
		{ id = 3, carrier = "RAIL", vehicles = 1, all = 300 },
	}
	local b = build({ lines = lines })
	T.eq(b.t3.all.count, 3)
	T.eq(b.t3.ROAD.count, 1)
	T.eq(b.t3.RAIL.count, 1)
	T.eq(b.t3.WATER.status, "none")
	-- pending while lines is nil; no table 3 when lines is false
	T.eq(build({ lines = NONE }).t3.all.status, "pending")
	T.eq(build({ lines = false }).t3, nil)
end)

------------------------------------------------------------------------
-- U6 the first months
------------------------------------------------------------------------

T.test("U6 5 columns: the 4 whole months summed, n = 4 (the ring too)", function()
	local b = build({ fin = sampleFin(5), ring = sampleRing(12) })
	T.eq(b.period.n, 4)
	T.eq(stats.months(5), 4)
	T.eq(rowOf(b.t1, "ROAD").income, 400)
	T.eq(rowOf(b.t1, "ROAD").ringSubsidy, 24, "the ring over the same 4 months")
	T.eq(costRow(b.t2.all, "crew").amount, 120)
	T.eq(b.ring.n, 4)
	T.eq(b.t2.all.total, b.t1.total.cost)
end)

T.test("U6 n < 12: the line's AoM part over n months (a year x n / 12, the month's ageing x n)", function()
	local line = { id = 1, vehicles = 3, all = 0, agingMonth = 5 }
	local r = stats.lineRow(line, 4, 1200)
	T.eq(r.crew, 3 * 1200 * 4 / 12)
	T.eq(r.aging, 20)
	local b = build({ fin = sampleFin(5), lines = { line } })
	T.eq(b.t3.all.losing[1].crew, 1200)
	T.eq(b.t3.all.losing[1].aging, 20)
end)

T.test("U6 / R2 no column for the month under way yet: every column a whole month, the same months as the ring", function()
	-- column i holds i (13 whole months; the first must not count)
	local v = {}
	for i = 1, 13 do v[i] = i end
	local fin = { columns = 13, current = false, by = { RAIL = { income = v } } }
	T.eq(stats.months(13, false), 12)
	T.eq(stats.months(5, false), 5)
	T.eq(stats.months(1, false), 1)
	T.eq(stats.sumFinance(fin, 12).by.RAIL.income, 91 - 1, "columns 2..13")
	fin.current = nil
	T.eq(stats.sumFinance(fin, 12).by.RAIL.income, 78, "columns 1..12")
	local b = build({ fin = { columns = 13, current = false, by = sampleFin().by, interest = cols(-7) } })
	-- the sample's last column (-999 / 9999) is a whole month now
	T.eq(rowOf(b.t1, "ROAD").income, 100 * 11 + 9999)
end)

T.test("U6 1 column (the month under way only): n = 0, everything none and 0, nothing raises", function()
	local b = build({ fin = sampleFin(1) })
	T.eq(b.period.n, 0)
	T.eq(#b.t1.rows, 0)
	T.truthy(b.t1.total.none)
	T.eq(b.t1.total.balance, nil)
	T.eq(table.concat(b.options, ","), "all")
	T.truthy(b.t2.all.none)
	T.eq(#b.t2.all.rows, 0)
	T.eq(b.ring.n, 0)
	T.eq(stats.months(1), 0)
	T.eq(stats.months(0), 0)
	T.eq(stats.months(nil), 0)
	T.eq(stats.months(40), 12)
end)

T.test("L1 n = 0: table 3 none, also with lines", function()
	T.eq(stats.table3(linesOf(3), 0, 0).status, "none")
	T.eq(stats.table3(nil, 0, 0).status, "none")
	T.eq(build({ fin = sampleFin(1), lines = linesOf(3) }).t3.all.status, "none")
end)

T.test("R3 table 2: percents add up to exactly 100 where rounding alone gives 104", function()
	local r
	r = billRing.add(r, NOW - 1, "RAIL", "crew", -10)
	r = billRing.add(r, NOW - 1, "RAIL", "aging", -10)
	r = billRing.add(r, NOW - 1, nil, "upgrades", -10)
	local sums = { by = { RAIL = { vehicle = -30, vmaint = -10, track = -10, infra_other = -10 }, OTHER = { maint_other = -10 } }, interest = -10 }
	local t2 = stats.table2(sums, billRing.recent(r, NOW, 1), 1, stats.ALL)
	T.eq(#t2.rows, 8)
	local p = 0
	for _, row in ipairs(t2.rows) do
		T.near(row.share, 0.125)
		T.truthy(row.pct == 12 or row.pct == 13)
		p = p + row.pct
	end
	T.eq(p, 100)
end)

T.test("edge: nil and empty inputs do not raise", function()
	local b = stats.build(nil)
	T.eq(b.period.n, 0)
	T.eq(#b.t1.rows, 0)
	T.eq(b.t3.all.status, "none", "no whole month")
	T.eq(b.t4.vehicles.total, 0)
	b = stats.build({ fin = { columns = 13, by = {} }, nowCol = NOW, lines = {} })
	T.eq(b.period.n, 12)
	T.truthy(b.t1.total.none)
	T.eq(b.t3.all.status, "none")
	-- the column now unknown: no period
	b = stats.build({ fin = sampleFin(), nowCol = nil })
	T.eq(b.period.n, 0)
	-- a ring of another shape: as empty
	b = build({ ring = { v = 99, cols = {} } })
	T.eq(costRow(b.t2.all, "crew"), nil)
	T.eq(stats.sumFinance(nil, 12).interest, 0)
	T.eq(stats.table1(nil, nil, 12).total.none, true)
	T.eq(stats.table2(nil, nil, 12).total, 0)
	T.eq(stats.table4(nil).vehicles.total, 0)
end)

T.test("the values now (the readout's t4): indices, the crew a year, vehicles by carrier (TRAM in ROAD) and past their lifespan", function()
	local t4 = build().t4
	T.eq(t4.price, 2)
	T.eq(t4.wage, 3)
	T.eq(t4.crewYear, 1200)
	T.eq(t4.vehicles.total, 10)
	T.eq(t4.vehicles.by.ROAD, 6)
	T.eq(t4.vehicles.by.TRAM, nil)
	T.eq(t4.vehicles.by.RAIL, 3)
	T.eq(t4.pastLife, 2)
	T.eq(build({ pastLife = NONE }).t4.pastLife, nil)
end)

------------------------------------------------------------------------
-- U7 amounts
------------------------------------------------------------------------

T.test("U7 money ja: 億 and 万 in three digits, 1,508 万, 0, negative, 999, 1,000, rounding", function()
	T.eq(stats.money(412000000, "ja"), "4.12 億")
	T.eq(stats.money(15080000, "ja"), "1,508 万")
	T.eq(stats.money(966000, "ja"), "96.6 万")
	T.eq(stats.money(0, "ja"), "0")
	T.eq(stats.money(-0.3, "ja"), "0", "no minus on a 0")
	T.eq(stats.money(-412000000, "ja"), MINUS .. "4.12 億")
	T.eq(stats.money(-15080000, "ja"), MINUS .. "1,508 万")
	T.eq(stats.money(999, "ja"), "999")
	T.eq(stats.money(1000, "ja"), "1,000")
	T.eq(stats.money(9999, "ja"), "9,999")
	T.eq(stats.money(10000, "ja"), "1.00 万")
	T.eq(stats.money(999500, "ja"), "100 万", "99.95 万 rounds up to 100")
	T.eq(stats.money(999400, "ja"), "99.9 万")
	T.eq(stats.money(99999999, "ja"), "1.00 億", "9,999.99 万 into the unit above")
	T.eq(stats.money(1500000000, "ja"), "15.0 億", "10 億 and more")
	T.eq(stats.money(123456789012, "ja"), "1,235 億")
	T.eq(stats.money(412000000, "ja", true), "+4.12 億")
	T.eq(stats.money(0, "ja", true), "0")
	T.eq(stats.money(nil, "ja"), "0")
end)

T.test("U7 money en: $412M, $15.1M, $966K, 0, negative, 999, 1,000, rounding, billions", function()
	T.eq(stats.money(412000000, "en"), "$412M")
	T.eq(stats.money(15080000, "en"), "$15.1M")
	T.eq(stats.money(966000, "en"), "$966K")
	T.eq(stats.money(0, "en"), "$0")
	T.eq(stats.money(-966000, "en"), MINUS .. "$966K")
	T.eq(stats.money(999, "en"), "$999")
	T.eq(stats.money(1000, "en"), "$1.00K")
	T.eq(stats.money(999500, "en"), "$1.00M", "999.5K into the unit above")
	T.eq(stats.money(999.6, "en"), "$1.00K")
	T.eq(stats.money(1500000000, "en"), "$1.50B")
	T.eq(stats.money(2345000000000, "en"), "$2,345B")
	T.eq(stats.money(1508000, nil), "$1.51M", "English when the language is not ja")
	T.eq(stats.money(-1508000, "en", true), MINUS .. "$1.51M")
end)

T.test("U7 line money: a billion marked small in Spanish and Russian, in millions in Spanish; as written, after rounding; all else as money", function()
	local NB = "\194\160"
	local function is(v, lang, plus, want, small)
		local s, mark = stats.lineMoney(v, lang, plus)
		T.eq(s, want, lang .. " " .. v); T.eq(mark, small, lang .. " " .. v .. ": small")
	end
	is(1420000000, "es", nil, "1.420" .. NB .. "M" .. NB .. "$", true)
	is(9900000000, "es", true, "+9.900" .. NB .. "M" .. NB .. "$", true)
	is(-1420000000, "es", true, MINUS .. "1.420" .. NB .. "M" .. NB .. "$", true)
	is(1420000000, "ru", nil, "1,42" .. NB .. "млрд" .. NB .. "$", true)
	is(-1420000000, "ru", true, MINUS .. "1,42" .. NB .. "млрд" .. NB .. "$", true)
	-- rounded up to a billion, and just not
	is(999600000, "es", nil, "1.000" .. NB .. "M" .. NB .. "$", true)
	is(999600000, "ru", nil, "1,00" .. NB .. "млрд" .. NB .. "$", true)
	is(999400000, "es", nil, "999" .. NB .. "M" .. NB .. "$", false)
	is(999400000, "ru", nil, "999" .. NB .. "млн" .. NB .. "$", false)
	for _, lang in ipairs(require("hummer_age_of_mobility::/core/l10n.lua").LANGS) do
		for _, v in ipairs({ 0, 999, 999.6, 12345, 999500, 15080000, 844000000, 999400000, 999600000, 1420000000, 99e9 }) do
			for _, x in ipairs({ v, -v }) do
				if not ((lang == "es" or lang == "ru") and v >= 999600000) then
					is(x, lang, true, stats.money(x, lang, true), false)
				end
			end
		end
	end
	-- the other figures of the tab keep their billions
	T.eq(stats.money(1420000000, "es"), "1,42" .. NB .. "mil" .. NB .. "M" .. NB .. "$")
	T.eq(stats.money(1420000000, "ru"), "1,42" .. NB .. "млрд" .. NB .. "$")
end)

------------------------------------------------------------------------
-- the game: finance table, lines, vehicles, the saved state
------------------------------------------------------------------------

-- row keys of the mock finance table
local KEYS = {
	income = { J.Type.INCOME, J.Maintenance.OTHER, J.Construction.OTHER },
	vehicle = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE, J.Construction.OTHER },
	vmaint = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE_MAINTENANCE, J.Construction.OTHER },
	track = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.TRACK },
	street = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STREET },
	signal = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.SIGNAL },
	station = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STATION },
	warehouse = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.WAREHOUSE },
	maint_other = { J.Type.MAINTENANCE, J.Maintenance.OTHER, J.Construction.OTHER },
	subsidy = { J.Type.SUBSIDY, J.Maintenance.OTHER, J.Construction.OTHER },
	build = { J.Type.CONSTRUCTION, J.Maintenance.OTHER, J.Construction.TRACK },
}
local KEY_ID = {}
do
	local i = 0
	for name in pairs(KEYS) do i = i + 1; KEY_ID[name] = i end
end

-- A game at column NOW with the sample finance table (by journal carrier
-- number: { { row name, values } }), lines, vehicles and AoM's state.
-- w.lines[id] = { vehicles = { id... }, balance = { all, running, vmaint } }
-- w.vehicleCarrier[id] = carrier name.
local function game(opts)
	opts = opts or {}
	local w = T.mock.world()
	P._resetForTests()
	live.reset()
	w.year = 1950
	w.gameTime = NOW * 100 + 50
	api.type.JournalEntry = { Type = J.Type, Maintenance = J.Maintenance, Construction = J.Construction, Carrier = J.Carrier }
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.ChartConfig = { new = function() return {} end }
	local fin = opts.fin or sampleFin()
	-- the table as the engine hands it: rows by journal carrier
	local rows = {}
	local function addRows(carrier, kinds)
		for kind, values in pairs(kinds) do
			local name = (kind == "infra_other") and "station" or kind
			rows[carrier] = rows[carrier] or {}
			rows[carrier][#rows[carrier] + 1] = { KEY_ID[name], values }
		end
	end
	for carrier, kinds in pairs(fin.by) do addRows(J.Carrier[carrier], kinds) end
	-- the engine's TRAM: ROAD's rows to the unit (unless a test says otherwise)
	if opts.tramRows then addRows(J.Carrier.TRAM, opts.tramRows)
	else rows[J.Carrier.TRAM] = rows[J.Carrier.ROAD] end
	-- a construction row in RAIL: not maintenance
	rows[J.Carrier.RAIL][#rows[J.Carrier.RAIL] + 1] = { KEY_ID.build, cols(-500) }
	-- the header as the engine writes it: "MM/YY" of each column, the last
	-- the column now (opts.lastCol: another, as before a month's first
	-- booking); the mock calendar: a column a month, 1950 at column 0
	-- months not padded, as the game writes them ("1/00", "10/46")
	local function label(c) return string.format("%d/%02d", c % 12 + 1, (1950 + math.floor(c / 12)) % 100) end
	api.engine.util.getCalendarDate = function(t)
		local c = math.floor(t / 100)
		return { year = 1950 + math.floor(c / 12), month = c % 12 + 1, day = 1 + math.floor((t % 100) / 4) }
	end
	local header = {}
	local lastCol = opts.lastCol or NOW
	for i = 1, fin.columns do header[i] = label(lastCol - fin.columns + i) end
	w.header = header
	w.tableCalls, w.prevCalls, w.balanceCalls, w.configs = 0, 0, 0, {}
	w.lines, w.vehicleCarrier = {}, {}
	api.engine.util.finance = {
		computeFinanceTable = function(player, config)
			w.configs[#w.configs + 1] = { interval = config.interval, count = config.count }
			-- the table back over the 12 months before, counted apart:
			-- opts.prev's rows, else as many months as the game has
			local rows, header, fin = rows, header, fin
			if config.count == stats.PREV_COLUMNS then
				w.prevCalls = w.prevCalls + 1
				if w.prevFails then error("std::exception") end
				if opts.prev then
					fin, rows, header = opts.prev, {}, {}
					for carrier, kinds in pairs(fin.by) do
						local list = {}
						for kind, values in pairs(kinds) do list[#list + 1] = { KEY_ID[(kind == "infra_other") and "station" or kind], values } end
						rows[J.Carrier[carrier]] = list
					end
					for i = 1, fin.columns do header[i] = label(lastCol - fin.columns + i) end
				end
			else
				w.tableCalls = w.tableCalls + 1
			end
			if w.financeFails then error("std::exception") end
			T.eq(player, 99)
			return {
				header = T.mock.userdata(header),
				interest = T.mock.userdata(fin.interest or {}),
				foreach_transport = function(_self, fn, carrier)
					for _, r in ipairs(rows[carrier] or {}) do fn(r[1], T.mock.userdata(r[2])) end
				end,
				unfoldKey = function(_self, key)
					for name, id in pairs(KEY_ID) do if id == key then return T.mock.userdata(KEYS[name]) end end
				end,
			}
		end,
		calculateBalance = function(list, from, to, only, mt)
			w.balanceCalls = w.balanceCalls + 1
			T.eq(only, true)
			T.eq(math.floor(from), from, "an integer time")
			T.eq(math.floor(to), to, "an integer time")
			w.lastSpan = { from, to }
			local e = list[1]
			local b = w.lines[e] and w.lines[e].balance or (w.vehicleBalance and w.vehicleBalance[e]) or { all = 0, running = 0, vmaint = 0 }
			-- a line whose balance the engine will not give
			if b == "fail" then error("std::exception") end
			if mt == nil then return b.all end
			if mt == J.Maintenance.VEHICLE then return b.running end
			if mt == J.Maintenance.VEHICLE_MAINTENANCE then return b.vmaint end
			error("unexpected maintenance type " .. tostring(mt))
		end,
	}
	api.engine.system.lineSystem.getLinesForPlayer = function(player)
		T.eq(player, 99)
		local list = {}
		for id in pairs(w.lines) do list[#list + 1] = id end
		table.sort(list)
		return T.mock.userdata(list)
	end
	api.engine.system.transportVehicleSystem = { getLineVehicles = function(line)
		return T.mock.userdata(w.lines[line] and w.lines[line].vehicles or {})
	end }
	w.line = function(id, carrier, vehicles, balance)
		local vs = {}
		for i = 1, vehicles do
			local v = id * 100 + i
			vs[i] = v
			w.add(v, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM[carrier] })
		end
		w.lines[id] = { vehicles = vs, balance = balance }
	end
	-- AoM's state: the ring, vehicle_aging's slice
	w.state.data = { core = { on = {}, subs = {}, ring = opts.ring or sampleRing() },
		f = { vehicle_aging = opts.aging or { last = { aged = 3 }, veh = {} } }, v = { vehicle_aging = 1 } }
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		T.eq(name, readout.AOM_GS)
		return 500
	end }
	w.add(500, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.state.data end
	end }))
	-- price_index and vehicle_aging on, fixed cost 60,000 (index 3)
	w.modParams = { price_index = 2, price_index__fixed_cost = 3, vehicle_aging = 2 }
	return w
end

T.test("readFinance: month columns (interval = a twelfth of the year, 13), rows by kind, TRAM = ROAD read once", function()
	local w = game()
	local fin = live.readFinance()
	T.eq(w.configs[1].interval, 100)
	T.eq(w.configs[1].count, 13)
	T.eq(fin.columns, 13)
	T.eq(fin.header[13], "9/51", "column 20: September 1951 in the mock calendar")
	T.eq(fin.current, nil, "the last column is the month under way")
	T.eq(fin.alias.TRAM, "ROAD")
	T.eq(fin.by.TRAM, nil)
	T.eq(fin.by.ROAD.income[1], 100, "not doubled by TRAM's copy")
	T.eq(fin.by.ROAD.infra_other[1], -2, "a station row in infra_other")
	T.eq(fin.by.RAIL.construction[1], -500, "construction kept apart, not maintenance")
	T.eq(fin.by.OTHER.subsidy[2], 6)
	T.eq(fin.interest[1], -7)
	-- through build: the same as the sample's
	local b = stats.build({ fin = fin, ring = sampleRing(), nowCol = NOW, lines = {} })
	local s = build()
	for _, c in ipairs(s.t1.options) do
		T.eq(rowOf(b.t1, c).balance, rowOf(s.t1, c).balance, c)
		T.eq(rowOf(b.t1, c).cost, rowOf(s.t1, c).cost, c)
	end
	T.eq(b.t2.all.total, s.t2.all.total)
end)

T.test("readFinance: TRAM rows of their own are added to ROAD's; a failing table gives nil and why", function()
	local w = game({ tramRows = { income = cols(50), vehicle = cols(-7) } })
	local fin = live.readFinance()
	T.eq(fin.alias, nil)
	T.eq(fin.by.ROAD.income[1], 150)
	T.eq(fin.by.ROAD.vehicle[1], -37)
	w.financeFails = true
	local none, why = live.readFinance()
	T.eq(none, nil)
	T.truthy(tostring(why):find("computeFinanceTable", 1, true), why)
	api.type.JournalEntry = nil
	T.eq((live.readFinance()), nil)
end)

T.test("readLine: {line} over the period, carrier of its first vehicle, the vehicles' ageing this month", function()
	local w = game()
	w.line(1, "TRAM", 2, { all = 900, running = -100, vmaint = -50 })
	local l = live.readLine(1, 800, 2000, { ["101"] = { c = 4 }, ["102"] = { c = 6 }, ["999"] = { c = 50 } })
	T.eq(l.carrier, "TRAM")
	T.eq(l.vehicles, 2)
	T.eq(l.all, 900)
	T.eq(l.running, -100)
	T.eq(l.vmaint, -50)
	T.eq(l.agingMonth, 10)
	T.eq(l.name, "e1")
	T.eq(w.balanceCalls, 3)
	-- no Maintenance enum: never the whole account as running costs
	api.type.JournalEntry = { Type = J.Type }
	local l2 = live.readLine(1, 800, 2000, nil)
	T.eq(l2.running, 0)
	T.truthy(l2.failed)
	-- a line without vehicles
	w.line(2, "RAIL", 0, { all = 0, running = 0, vmaint = 0 })
	T.eq(live.readLine(2, 0, 100, nil).vehicles, 0)
	T.eq(live.readLine(2, 0, 100, nil).carrier, nil)
end)

------------------------------------------------------------------------
-- the reader (GUI)
------------------------------------------------------------------------

local function source(w)
	return {
		ring = function() return sampleRing() end,
		now = billRing.nowColumn,
		aging = function() return { last = { aged = 3 }, veh = {} } end,
		priceOn = true, fixedCost = 60000,
	}
end

local function logger(w)
	return {
		info = function(m) w.logs[#w.logs + 1] = m end,
		warn = function(m) w.logs[#w.logs + 1] = "WARNING " .. m end,
		over = function(label, value, limit, detail)
			if value <= limit then return false end
			w.logs[#w.logs + 1] = label .. " " .. value .. " > " .. limit .. ": " .. tostring(detail)
			return true
		end,
	}
end

T.test("R2 readFinance: the last column the month before (the new one not booked yet) is told; the reader reads again", function()
	local w = game({ lastCol = NOW - 1 })
	local fin = live.readFinance(NOW)
	T.eq(fin.current, false)
	T.eq(fin.header[13], "8/51")
	-- a month of two digits, and the turn of the year
	T.eq(live.headerMonth("10/46"), 10)
	T.eq(select(2, live.headerMonth("1/00")), 0)
	T.eq(live.headerMonth("Aug 51"), nil)
	-- a header in another form: the usual reading
	w.header[13] = "Aug 51"
	T.eq(live.readFinance(NOW).current, nil)
	w.header[13] = "8/51"
	-- the reader: the 13 columns as whole months, then again until it comes
	w.tableCalls = 0
	live.setOpen(true)
	live.step(source(w), logger(w))
	local snap = live.snapshot(source(w))
	T.eq(snap.period.n, 12)
	T.eq(rowOf(snap.t1, "ROAD").income, 100 * 11 + 9999, "the last column now a whole month")
	T.eq(live.status().current, false)
	for _ = 1, live.STALE_FRAMES - 1 do live.step(source(w), logger(w)) end
	T.eq(w.tableCalls, 1)
	-- the new column comes
	for i = 1, 12 do w.header[i] = w.header[i + 1] end
	w.header[13] = "9/51"
	live.step(source(w), logger(w))
	T.eq(w.tableCalls, 2, "read again after STALE_FRAMES")
	T.eq(live.status().current, nil)
	T.eq(live.snapshot(source(w)).period.n, 12)
	for _ = 1, live.STALE_FRAMES * 2 do live.step(source(w), logger(w)) end
	T.eq(w.tableCalls, 2, "not again once the column is there")
	live.setOpen(false)
end)

T.test("R2 the first year: n changes when the new column comes, the lines read again over the new span", function()
	local w = game({ lastCol = NOW - 1, fin = sampleFin(5) })
	w.line(1, "RAIL", 1, { all = 10, running = 0, vmaint = 0 })
	live.setOpen(true)
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	T.eq(live.snapshot(source(w)).period.n, 5)
	T.eq(live.snapshot(source(w)).t3.all.status, "ready")
	T.eq(w.lastSpan[1], (NOW - 5) * 100)
	-- the new column: 5 columns, the last the month under way
	for i = 1, 4 do w.header[i] = w.header[i + 1] end
	w.header[5] = "9/51"
	-- up to the frame that reads the table again
	for _ = 1, live.STALE_FRAMES do
		live.step(source(w), logger(w))
		if live.status().current == nil then break end
	end
	T.eq(live.snapshot(source(w)).period.n, 4)
	T.eq(live.snapshot(source(w)).t3.all.status, "pending", "the lines again")
	live.step(source(w), logger(w))
	T.eq(live.snapshot(source(w)).t3.all.status, "ready")
	T.eq(w.lastSpan[1], (NOW - 4) * 100)
	live.setOpen(false)
end)

T.test("reader: nothing read while the tab is closed", function()
	local w = game()
	for i = 1, 40 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	T.eq(live.isOpen(), false)
	T.eq(live.step(source(w), logger(w)), false)
	T.eq(w.tableCalls, 0)
	T.eq(w.balanceCalls, 0)
	T.eq(live.snapshot(source(w)), nil)
end)

T.test("reader: on open the finance table once, then 15 lines a frame; table 3 pending until all are in", function()
	local w = game()
	for i = 1, 40 do w.line(i, "RAIL", 1, { all = i * 10, running = 0, vmaint = 0 }) end
	live.setOpen(true)
	T.truthy(live.step(source(w), logger(w)))
	T.eq(w.tableCalls, 1)
	T.eq(w.balanceCalls, 0, "no lines in the frame of the finance table")
	local snap = live.snapshot(source(w))
	T.eq(snap.period.n, 12)
	T.eq(snap.t3.all.status, "pending")
	T.eq(rowOf(snap.t1, "RAIL").balance, rowOf(build().t1, "RAIL").balance, "table 1 at once")
	live.step(source(w), logger(w))
	T.eq(w.balanceCalls, 15 * 3)
	T.eq(live.status().linesRead, 15)
	T.eq(live.snapshot(source(w)).t3.all.status, "pending")
	live.step(source(w), logger(w))
	T.eq(w.balanceCalls, 30 * 3)
	live.step(source(w), logger(w))
	T.eq(w.balanceCalls, 40 * 3)
	T.eq(w.tableCalls, 1, "the finance table not again in the same column")
	snap = live.snapshot(source(w))
	T.eq(snap.t3.all.status, "ready")
	T.eq(snap.t3.all.losing[1].id, 1, "the crew makes each a loss, the smallest income the worst")
	-- the span: the 12 whole months, integers
	T.eq(w.lastSpan[1], (NOW - 12) * 100)
	T.eq(w.lastSpan[2], NOW * 100)
	-- the 12 months before in a frame of their own
	T.eq(w.prevCalls, 0)
	T.eq(live.step(source(w), logger(w)), true)
	T.eq(w.prevCalls, 1)
	-- nothing more while nothing moved on
	T.eq(live.step(source(w), logger(w)), false)
	T.eq(w.balanceCalls, 40 * 3)
	-- table 4 from the source
	T.eq(snap.t4.pastLife, 3)
	T.eq(snap.t4.vehicles.total, 40)
	T.eq(snap.t4.vehicles.by.RAIL, 40)
	T.near(snap.t4.wage, P.wageAt(1950, P.currentRates()))
	T.near(snap.t4.crewYear, 60000 * snap.t4.wage)
	live.setOpen(false)
end)

T.test("A5 reader: the 12 months before read once a month column, in a frame of their own, kept over closing; a failure said once, not tried again", function()
	local w = game({ prev = prevFin(25) })
	for i = 1, 3 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	local function steps(n) for _ = 1, n do live.step(source(w), logger(w)) end end
	live.setOpen(true)
	steps(2)
	T.eq(w.prevCalls, 0, "not in the finance table's frame nor the lines'")
	T.eq(live.snapshot(source(w)).card.all.prev, nil)
	local balances, v = w.balanceCalls, live.version()
	steps(1)
	T.eq(w.prevCalls, 1); T.eq(w.tableCalls, 1); T.eq(w.balanceCalls, balances)
	T.eq(w.configs[2].count, 25)
	T.truthy(live.version() > v, "the tab drawn again")
	T.eq(live.snapshot(source(w)).card.all.prev.income, 12)
	T.eq(live.status().prevCol, NOW); T.eq(live.status().prevColumns, 25)
	steps(5)
	T.eq(w.prevCalls, 1)
	-- closed and opened again in the same month: the first table again, not this
	live.setOpen(false); live.setOpen(true)
	steps(6)
	T.eq(w.tableCalls, 2); T.eq(w.prevCalls, 1)
	T.eq(live.snapshot(source(w)).card.all.prev.income, 12)
	-- the next month: read again
	w.gameTime = (NOW + 1) * 100 + 10
	steps(1)
	T.eq(live.snapshot(source(w)).card.all.prev, nil, "last month's 12 months do not stand beside this month's")
	steps(5)
	T.eq(w.prevCalls, 2)
	live.setOpen(false)
	-- it fails: the rest of the tab as without it
	w = game()
	w.prevFails = true
	live.setOpen(true)
	steps(6)
	T.eq(w.prevCalls, 1)
	T.eq(w.logsWith("the 12 months before could not be read"), 1)
	T.truthy(live.status().prevWhy)
	T.eq(live.snapshot(source(w)).card.all.prev, nil)
	T.eq(live.snapshot(source(w)).period.n, 12)
	live.setOpen(false)
	-- a game in its first year: not read at all
	w = game({ fin = sampleFin(5) })
	live.setOpen(true)
	steps(6)
	T.eq(w.prevCalls, 0)
	live.setOpen(false)
end)

T.test("reader: a new month column reads again; closing stops a pass; opening again reads again", function()
	local w = game()
	for i = 1, 20 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	live.setOpen(true)
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	T.eq(live.snapshot(source(w)).t3.all.status, "ready")
	-- the next month
	w.gameTime = (NOW + 1) * 100 + 10
	live.step(source(w), logger(w))
	T.eq(w.tableCalls, 2)
	T.eq(live.snapshot(source(w)).t3.all.status, "pending", "this month's lines not read yet")
	live.step(source(w), logger(w))
	T.eq(live.status().linesRead, 15)
	live.setOpen(false)
	T.eq(live.status().pending, false)
	local calls = w.balanceCalls
	T.eq(live.step(source(w), logger(w)), false)
	T.eq(w.balanceCalls, calls)
	live.setOpen(true)
	live.step(source(w), logger(w))
	T.eq(w.tableCalls, 3, "read again when the tab opens")
	live.setOpen(true)
	T.eq(live.step(source(w), logger(w)), true)
	T.eq(w.tableCalls, 3, "setOpen(true) while open is not a new opening")
	live.setOpen(false)
end)

T.test("reader: 0 lines; the finance table unreadable is said once and the tab has no figures", function()
	local w = game()
	live.setOpen(true)
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	T.eq(live.snapshot(source(w)).t3.all.status, "none")
	live.reset()
	w.financeFails = true
	live.setOpen(true)
	live.step(source(w), logger(w))
	w.gameTime = (NOW + 1) * 100 + 10
	live.step(source(w), logger(w))
	T.eq(w.logsWith("finance table could not be read"), 1)
	local snap = live.snapshot(source(w))
	T.eq(snap.period.n, 0)
	T.truthy(snap.why)
	T.eq(#snap.t1.rows, 0)
	live.setOpen(false)
end)

T.test("reader: a frame over 30 ms is logged once; the time goes to perf_meter as aom_window / stats", function()
	local w = game()
	for i = 1, 20 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	local us, step = 0, 0
	perf._reset()
	perf._setClock(function() us = us + step; return us end)
	perf.configure({ perf_meter = { enabled = true } })
	local ok, err = pcall(function()
		live.setOpen(true)
		step = 1
		live.step(source(w), logger(w))
		T.eq(w.logsWith("stats read ms"), 0, "a fast frame says nothing")
		-- each clock read 20 ms on
		step = 20000
		live.step(source(w), logger(w))
		live.step(source(w), logger(w))
		T.eq(w.logsWith("stats read ms"), 1, "once")
		local b = perf.shared().cur.b
		T.truthy(b.aom_window and b.aom_window.stats, "the bucket")
		T.eq(b.aom_window.stats.n, 3)
	end)
	perf._setClock(nil)
	perf._reset()
	live.setOpen(false)
	if not ok then error(err, 0) end
end)

T.test("reader: the AoM window's gui.update steps it while open only", function()
	local w = game()
	for i = 1, 3 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	api.util.getApplicationTime = function() return 1000 end
	local f = T.feature("aom_window")
	local gui = T.gameScript({ f }, w)
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.tableCalls, 0, "closed: nothing")
	live.setOpen(true)
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.tableCalls, 1)
	gui.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.balanceCalls, 9)
	local snap = live.snapshot(live.ctxSource({ ring = nil, isOn = function() return false end, peek = function() end }))
	T.eq(snap.t3.all.status, "ready")
	-- a reader that raises: one warning, the window's own update goes on
	live.setOpen(false)
	live.setOpen(true)
	local orig = live.step
	live.step = function() error("boom") end
	gui.guiUpdate(nil, w.state, w.guiState)
	gui.guiUpdate(nil, w.state, w.guiState)
	live.step = orig
	T.eq(w.logsWith("statistics: reading failed"), 1)
	live.setOpen(false)
end)

T.test("ctxSource: the ring, the column now, vehicle_aging only while on, price_index's fixed cost", function()
	local w = game()
	local ctx = {
		ring = { read = function() return "R" end, now = function() return 7 end },
		isOn = function(id) return id == "price_index" end,
		peek = function(id) return id == "vehicle_aging" and { last = { aged = 1 } } or nil end,
		optionsOf = function(id) return id == "price_index" and { fixed_cost = 30000 } or nil end,
	}
	local src = live.ctxSource(ctx)
	T.eq(src.ring(), "R")
	T.eq(src.now(), 7)
	T.eq(src.aging(), nil, "vehicle_aging off")
	T.eq(src.priceOn, true)
	T.eq(src.fixedCost, 30000)
	local ix = live.indices(src)
	T.near(ix.crewYear, 30000 * P.wageAt(1950, P.currentRates()))
	-- price_index off: none of them (the tab shows "-", not 1.00 or 0)
	ix = live.indices({ priceOn = false })
	T.eq(ix.price, nil)
	T.eq(ix.wage, nil)
	T.eq(ix.crewYear, nil)
	-- an empty ctx
	src = live.ctxSource({})
	T.eq(src.ring(), nil)
	T.eq(src.aging(), nil)
	T.eq(src.priceOn, false)
	T.eq(src.now(), billRing.nowColumn())
	T.eq(w.gameTime, NOW * 100 + 50)
end)

------------------------------------------------------------------------
-- U9 the readout
------------------------------------------------------------------------

T.test("U9 readout(): the same values as the tables built from the same game", function()
	local w = game()
	w.line(1, "TRAM", 2, { all = 900, running = -100, vmaint = -50 })
	w.line(2, "RAIL", 3, { all = 5000, running = -1000, vmaint = -200 })
	w.line(3, "RAIL", 0, { all = 0, running = 0, vmaint = 0 })
	w.state.data.f.vehicle_aging.veh = { ["201"] = { c = 10 } }
	local r = readout.readout()
	T.eq(r.state, nil)
	T.eq(r.why, nil)
	T.eq(r.period.n, 12)
	T.eq(r.finance.columns, 13)
	T.eq(r.finance.alias.TRAM, "ROAD")
	-- the same as the pure build of the sample
	local s = build()
	for _, c in ipairs(s.t1.options) do T.eq(rowOf(r.tables.t1, c).balance, rowOf(s.t1, c).balance, c) end
	T.eq(r.tables.t2.all.total, s.t2.all.total)
	T.eq(r.tables.t2.RAIL.total, s.t2.RAIL.total)
	-- the lines: the vehicle-less one out, the AoM part in
	T.eq(r.tables.t3.all.count, 2)
	local wage = P.wageAt(1950, P.currentRates())
	local rail = r.tables.t3.RAIL.losing[1]
	T.eq(rail.id, 2)
	T.near(rail.crew, 3 * 60000 * wage)
	T.eq(rail.aging, 120)
	T.eq(r.tables.t3.ROAD.losing[1].id, 1)
	T.eq(r.tables.t3.ROAD.losingCount, 1)
	T.eq(r.tables.t3.ROAD.losingTotal, r.tables.t3.ROAD.losing[1].balance)
	-- the rows without a carrier, the card
	T.eq(rowOf(r.tables.t1, "OTHER").cost, 84); T.eq(rowOf(r.tables.t1, "INTEREST").cost, 84)
	T.eq(r.tables.card.all.balance, r.tables.t1.total.balance)
	T.eq(r.tables.card.RAIL.cost, rowOf(r.tables.t1, "RAIL").cost)
	-- 13 columns only: no 12 months before
	T.eq(r.prev.columns, 13); T.eq(r.prev.t1, nil); T.eq(r.prev.from, nil)
	T.eq(r.tables.t4.pastLife, 3)
	T.near(r.tables.t4.crewYear, 60000 * wage)
	T.eq(r.tables.t4.vehicles.total, 5)
	-- the checks
	T.eq(r.check.t1CostMinusRows, 0)
	T.eq(r.check.t2Gap, 0)
	T.eq(r.check.upgrades, 48)
	T.eq(r.check.generalMaintOther, -48)
	T.eq(r.check.subsidyRing, 72)
	T.eq(r.check.subsidyRows, 72)
	T.eq(r.check.crewRing.RAIL, -240)
	T.eq(r.check.lineIncome.RAIL, 6200)
	T.eq(r.shown, nil, "nothing drawn yet")
	-- what the screen drew, once stage 3 tells it
	live.setShown({ x = 1 }, 5)
	T.eq(readout.readout({ lines = false }).shown.x, 1)
	live.setShown(nil, nil)
end)

T.test("U9 readout: the 12 months before (columns, months, sums, table 1); why when they cannot be read", function()
	local w = game({ prev = prevFin(24, false), lastCol = NOW - 1 })
	local r = readout.readout({ lines = false })
	T.eq(r.prev.columns, 24)
	T.eq(r.prev.from, NOW - 24); T.eq(r.prev.to, NOW - 13)
	T.eq(r.prev.sums.by.RAIL.income, 12)
	T.eq(r.prev.t1.total.cost, 72)
	T.eq(r.tables.card.all.prev.balance, r.prev.t1.total.balance)
	w.prevFails = true
	r = readout.readout({ lines = false })
	T.truthy(r.prev.why); T.eq(r.prev.t1, nil)
end)

T.test("U9 readout({ lines = false }): no line read, no table 3", function()
	local w = game()
	w.line(1, "RAIL", 1, { all = 1, running = 0, vmaint = 0 })
	local r = readout.readout({ lines = false })
	T.eq(w.balanceCalls, 0)
	T.eq(r.tables.t3, nil)
	T.eq(r.lines, nil)
	T.eq(rowOf(r.tables.t1, "RAIL").balance, rowOf(build().t1, "RAIL").balance)
end)

T.test("U9 readout(line): the row as table 3 makes it and the vehicles' figures", function()
	local w = game()
	w.line(2, "RAIL", 3, { all = 5000, running = -1000, vmaint = -200 })
	w.vehicleBalance = { [201] = { all = 10, running = -1, vmaint = -2 } }
	w.state.data.f.vehicle_aging.veh = { ["201"] = { c = 10 } }
	local r = readout.readout(2)
	T.eq(r.n, 12)
	T.eq(r.line.vehicles, 3)
	T.eq(r.row.income, 6200)
	T.eq(r.row.aging, 120)
	T.eq(#r.vehicles, 3)
	T.eq(r.vehicles[1].entity, 201)
	T.eq(r.vehicles[1].all, 10)
	T.eq(r.vehicles[1].running, -1)
	T.eq(r.vehicles[1].agingMonth, 10)
	T.eq(r.from, (NOW - 12) * 100)
	T.eq(r.to, NOW * 100)
end)

T.test("U9 readout: AoM window off, an empty or unreadable state, features off: no raise", function()
	local w = game()
	w.modParams = { aom_window = 1, price_index = 1, vehicle_aging = 1 }
	w.state.data = nil
	local r = readout.readout()
	T.eq(r.period.n, 12, "the finance table still read")
	T.eq(r.tables.t4.pastLife, nil, "vehicle_aging off")
	T.eq(r.tables.t4.crewYear, nil, "price_index off")
	T.eq(r.tables.t4.price, nil)
	T.eq(r.tables.t4.wage, nil)
	T.eq(costRow(r.tables.t2.all, "crew"), nil, "no ring")
	api.engine.system.gameScriptSystem.getEntityForGameScript = function() error("boom") end
	r = readout.readout({ lines = false })
	T.truthy(r.state)
	w.financeFails = true
	r = readout.readout()
	T.truthy(r.why)
	T.eq(r.period.n, 0)
	T.eq(r.tables.t3.all.status, "none")
	-- n 0: no line read
	w.line(9, "RAIL", 1, { all = 1, running = 0, vmaint = 0 })
	local calls = w.balanceCalls
	readout.readout()
	T.eq(w.balanceCalls, calls)
	T.eq(readout.readout(5).line.vehicles, 0, "an unknown line")
end)

------------------------------------------------------------------------
-- the review of 41e6d46b (aom-design)
------------------------------------------------------------------------

T.test("R2 read again without the new column: the same values build no new tables (version kept); new values do", function()
	local w = game({ lastCol = NOW - 1 })
	live.setOpen(true)
	-- the finance table, then the (no) lines' pass done
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	T.eq(live.snapshot(source(w)).t3.all.status, "none")
	local v0 = live.version()
	-- every STALE_FRAMES the table is read again, the same values
	for _ = 1, live.STALE_FRAMES * 3 do live.step(source(w), logger(w)) end
	T.truthy(w.tableCalls >= 3, "read again: " .. w.tableCalls)
	T.eq(live.version(), v0, "nothing changed: no rebuild")
	-- the new column comes: a change
	for i = 1, 12 do w.header[i] = w.header[i + 1] end
	w.header[13] = "9/51"
	for _ = 1, live.STALE_FRAMES do live.step(source(w), logger(w)) end
	T.truthy(live.version() > v0, "the new values: a rebuild")
	live.setOpen(false)
end)

T.test("table 3: a line whose balance could not be read is left out and counted (snapshot, readout check), said once; all of them: failed", function()
	local w = game()
	w.line(1, "RAIL", 1, { all = 50, running = 0, vmaint = 0 })
	w.line(2, "RAIL", 1, "fail")
	w.line(3, "ROAD", 1, "fail")
	live.setOpen(true)
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	local snap = live.snapshot(source(w))
	T.eq(snap.linesFailed, 2)
	T.eq(snap.t3.all.status, "ready")
	T.eq(snap.t3.all.count, 1)
	T.eq(snap.t3.all.failed, 2)
	T.eq(snap.t3.all.losing[1].id, 1, "the one read")
	T.eq(#snap.t3.all.losing + #snap.t3.all.top, 1, "no 0s ranked for the others")
	T.eq(w.logsWith("2 of 3 lines' balance could not be read"), 1)
	T.eq(live.status().linesFailed, 2)
	-- the next month's pass: not said again
	w.gameTime = (NOW + 1) * 100 + 10
	live.step(source(w), logger(w))
	live.step(source(w), logger(w))
	T.eq(w.logsWith("lines' balance could not be read"), 1)
	live.setOpen(false)
	-- the readout's check
	local r = readout.readout()
	T.eq(r.check.linesFailed, 2)
	-- every line of a filter failed: table 3 "failed", the screen "-"
	local b = stats.build({ fin = sampleFin(), nowCol = NOW, lines = {
		{ id = 1, carrier = "RAIL", vehicles = 1, all = 5 }, { id = 2, carrier = "ROAD", vehicles = 1, failed = true } } })
	T.eq(b.t3.ROAD.status, "failed")
	T.eq(b.t3.RAIL.status, "ready")
	local m = require("hummer_age_of_mobility::/features/aom_window/stats_view.lua").model(b, "ja", function(k)
		return require("hummer_age_of_mobility::/features/aom_window/tabs.lua").UI[k].ja end)
	for _, l in ipairs(m.t3.ROAD.lists) do T.eq(l.message, "—") end
	T.eq(m.t3.ROAD.status, "failed")
	T.eq(stats.table3({ { id = 2, vehicles = 1, failed = true } }, 12, 0).status, "failed")
end)

T.test("reader state on the shared table: open, lines read / total, last read time, failures, slowest frame; the readout's live", function()
	local w = game()
	for i = 1, 20 do w.line(i, "RAIL", 1, { all = i, running = 0, vmaint = 0 }) end
	w.line(21, "RAIL", 1, "fail")
	api.util.getApplicationTime = function() return 4321 end
	local us = 0
	perf._reset()
	perf._setClock(function() us = us + 2000; return us end)
	local ok, err = pcall(function()
		live.setOpen(true)
		T.eq(live.reader().open, true, "told on open")
		live.step(source(w), logger(w))
		live.step(source(w), logger(w))
		local r = live.reader()
		T.eq(r.linesRead, 15); T.eq(r.linesTotal, 21)
		T.eq(r.readAt, 4321)
		T.truthy(r.maxMs and r.maxMs > 0, tostring(r.maxMs))
		live.step(source(w), logger(w))
		r = live.reader()
		T.eq(r.pending, false)
		T.eq(r.prevMs, nil, "the 12 months before not read yet")
		T.eq(r.linesRead, 21); T.eq(r.linesTotal, 21)
		T.eq(r.linesFailed, 1)
		-- an eval elsewhere: another copy of the module reads the same
		T.eq(readout.readout({ lines = false }).live.linesFailed, 1)
		-- the frame of the 12 months before by itself, not the slowest one
		local slowest, step = r.maxMs, 1000
		perf._setClock(function() us = us + step; return us end)
		live.step(source(w), logger(w))
		r = live.reader()
		T.eq(r.prevCol, NOW, "read in this frame")
		T.truthy(r.prevMs and r.prevMs > 0 and r.prevMs < slowest, tostring(r.prevMs))
		local was = r.prevMs
		live.step(source(w), logger(w))
		T.eq(live.reader().prevMs, was, "a frame without that read leaves it")
		live.setOpen(false)
		T.eq(live.reader().open, false)
	end)
	perf._setClock(nil)
	perf._reset()
	live.setOpen(false)
	if not ok then error(err, 0) end
end)

T.test("a value: a mode with only a subsidy, a build, a purchase or other rows has none (no row, no filter option)", function()
	local fin = sampleFin()
	fin.by.AIR = { subsidy = cols(50), construction = cols(-900), acquisition = cols(-300), other = cols(-4) }
	local b = build({ fin = fin })
	T.eq(rowOf(b.t1, "AIR"), nil)
	T.eq(table.concat(b.options, ","), "all,RAIL,ROAD,WATER")
	T.eq(stats.hasValue(b.sums, "AIR"), false)
	-- an income or a maintenance row alone is a value
	fin.by.AIR = { income = cols(1) }
	T.eq(stats.hasValue(build({ fin = fin }).sums, "AIR"), true)
	fin.by.AIR = { maint_other = cols(-1) }
	T.eq(stats.hasValue(build({ fin = fin }).sums, "AIR"), true)
	fin.by.AIR = { income = cols(0), vehicle = cols(0) }
	T.eq(stats.hasValue(build({ fin = fin }).sums, "AIR"), false)
end)

T.test("the values now with price_index off: indices and the crew cost none; vehicle_aging off: past their lifespan none", function()
	local w = game()
	local src = source(w)
	src.priceOn = false
	src.aging = function() return nil end
	live.setOpen(true)
	live.step(src, logger(w))
	local snap = live.snapshot(src)
	T.eq(snap.t4.price, nil); T.eq(snap.t4.wage, nil); T.eq(snap.t4.crewYear, nil)
	T.eq(snap.t4.pastLife, nil)
	T.truthy(snap.t4.vehicles, "the fleet still counted")
	live.setOpen(false)
	local m = require("hummer_age_of_mobility::/features/aom_window/stats_view.lua").model(snap, "ja", function(k)
		return require("hummer_age_of_mobility::/features/aom_window/tabs.lua").UI[k].ja end)
	T.eq(costRow(m.t2.all, "crew").tip, nil); T.eq(costRow(m.t2.all, "aging").note, nil)
end)

T.test("U3 table 1: a TRAM SUBSIDY row goes into ROAD's subsidies (read from the finance table)", function()
	local w = game({ tramRows = { income = cols(50), subsidy = cols(9) } })
	local fin = live.readFinance(NOW)
	T.eq(fin.by.TRAM, nil)
	local b = stats.build({ fin = fin, nowCol = NOW })
	local road = rowOf(b.t1, "ROAD")
	T.eq(road.subsidy, 9 * 12, "the tram's subsidies under ROAD")
	T.eq(road.income, (100 + 50) * 12)
	T.eq(b.t1.hasSubsidy, true)
	T.eq(w.tableCalls, 1)
end)

T.test("U9 readout: table 1's rows with subsidy (the rows' sum), ringSubsidy (the ring's) and whether the column is shown", function()
	local fin = sampleFin()
	fin.by.ROAD.subsidy = cols(50)
	local w = game({ fin = fin })
	local r = readout.readout({ lines = false })
	local road = rowOf(r.tables.t1, "ROAD")
	T.eq(road.subsidy, 600)
	T.eq(road.ringSubsidy, 72)
	T.eq(road.balance, road.income - road.cost + road.subsidy)
	T.eq(r.tables.t1.hasSubsidy, true)
	T.eq(r.tables.t1.total.subsidy, 672, "the general one too")
	-- the game's own only: the column not shown, its row there
	local own = game() and readout.readout({ lines = false }).tables.t1
	T.eq(own.hasSubsidy, false); T.eq(rowOf(own, "SUBSIDY").balance, 72)
	-- none at all: neither
	fin = sampleFin()
	fin.by.OTHER.subsidy = nil
	w = game({ fin = fin })
	T.eq(readout.readout({ lines = false }).tables.t1.hasSubsidy, false)
end)

------------------------------------------------------------------------
-- the crew by carrier (D-20261216-09; D-20261216-17: buses and trucks
-- x0.4, trams x0.7), U6-U8 of D-20261216-09's plan, U4-U5 of
-- D-20261216-17's
------------------------------------------------------------------------

-- one vehicle's crew a year by carrier as stats_live hands it in (the
-- base 1200, ROAD x0.4, TRAM x0.7)
local BY = { ROAD = 480, RAIL = 1200, TRAM = 840, WATER = 1200, AIR = 1200, OTHER = 1200 }

T.test("crew U6 table 3: a line's crew at its own carrier's amount (bus x0.4, tram x0.7, unknown the base)", function()
	local bus = { id = 1, carrier = "ROAD", vehicles = 2, all = 10000 }
	local r = stats.lineRow(bus, 12, 1200, BY)
	T.eq(r.crew, 2 * 480)
	T.eq(r.crewYear, 480)
	local tram = stats.lineRow({ id = 2, carrier = "TRAM", vehicles = 2, all = 0 }, 12, 1200, BY)
	T.eq(tram.crew, 2 * 840); T.eq(tram.key, "ROAD", "still under ROAD")
	T.eq(stats.lineRow({ id = 5, carrier = "RAIL", vehicles = 2, all = 0 }, 12, 1200, BY).crew, 2 * 1200, "a train line whole")
	T.eq(stats.lineRow({ id = 3, vehicles = 2 }, 12, 1200, BY).crew, 2 * 1200, "no carrier: the base")
	T.eq(stats.lineRow({ id = 4, carrier = "BUS?", vehicles = 2 }, 12, 1200, BY).crew, 2 * 1200, "an unknown carrier: the base")
	-- n months: x n / 12
	T.eq(stats.lineRow(bus, 6, 1200, BY).crew, 2 * 480 * 6 / 12)
	T.eq(stats.lineRow({ id = 2, carrier = "TRAM", vehicles = 3 }, 6, 1200, BY).crew, 3 * 840 * 6 / 12)
	-- no table (an older caller): every line the base
	T.eq(stats.lineRow(bus, 12, 1200).crew, 2 * 1200)
	-- price_index off: no crew
	T.eq(stats.lineRow(bus, 12, nil, nil).crew, 0)
	-- table 3's order follows these amounts: the bus line would be last
	-- with the whole crew (4000 - 4 x 1200 < 0), first with its own
	local lines = { { id = 10, carrier = "ROAD", vehicles = 4, all = 4000 }, { id = 11, carrier = "RAIL", vehicles = 1, all = 2000 } }
	T.eq(ids(stats.table3(lines, 12, 1200, stats.ALL, BY).top), "10,11")
	local whole = stats.table3(lines, 12, 1200, stats.ALL)
	T.eq(ids(whole.top) .. "/" .. ids(whole.losing), "11/10")
	-- through build
	local b = build({ lines = lines, crewYearBy = BY })
	T.eq(ids(b.t3.all.top), "10,11")
	T.eq(b.t3.ROAD.top[1].crew, 4 * 480)
end)

local function parts(row)
	local t = {}
	for i, p in ipairs(row.parts or {}) do t[i] = p.group .. " " .. p.vehicles .. " x " .. p.perVehicleYear end
	return table.concat(t, ", ")
end

T.test("crew U5 table 2: the crew row's tooltip parts, one by factor: buses and trucks, trams, the others", function()
	-- vehicles ROAD 4, TRAM 2, RAIL 3, WATER 1
	local b = build({ crewYearBy = BY })
	T.eq(parts(costRow(b.t2.all, "crew")), "road 4 x 480, tram 2 x 840, other 4 x 1200")
	T.eq(costRow(b.t2.all, "crew").vehicles, 10, "the total kept")
	-- road & tram (the ledger puts the trams in ROAD's row): two parts
	T.eq(parts(costRow(b.t2.ROAD, "crew")), "road 4 x 480, tram 2 x 840")
	T.eq(costRow(b.t2.ROAD, "crew").vehicles, 6)
	T.eq(parts(costRow(b.t2.RAIL, "crew")), "other 3 x 1200", "no bus, no tram: the others only")
	-- the parts add up to the vehicles x their carrier's amount
	T.eq(table.concat(b.options, ","), "all,RAIL,ROAD,WATER", "the filters this sample offers")
	for _, o in ipairs(b.options) do
		local want = 0
		for c, v in pairs({ ROAD = 4, TRAM = 2, RAIL = 3, WATER = 1 }) do
			if o == "all" or stats.carrierKey(c) == o then want = want + v * BY[c] end
		end
		local sum = 0
		-- straight from crewParts: the sample's ring has no crew for WATER,
		-- so its table 2 has no crew row to carry them
		for _, p in ipairs(stats.crewParts({ ROAD = 4, TRAM = 2, RAIL = 3, WATER = 1 }, o, 1200, BY)) do
			sum = sum + p.vehicles * p.perVehicleYear
		end
		T.near(sum, want, 1e-9, o)
	end
	-- table 4: the amounts by carrier beside the base
	T.eq(b.t4.crewYear, 1200)
	T.eq(b.t4.crewYearBy.ROAD, 480); T.eq(b.t4.crewYearBy.RAIL, 1200); T.eq(b.t4.crewYearBy.TRAM, 840)
	-- price_index off: no amounts, no parts
	local off = build({ crewYear = NONE, crewYearBy = NONE })
	T.eq(costRow(off.t2.all, "crew").parts, nil)
	T.eq(off.t4.crewYearBy, nil)
	-- no buses at all: the others only
	local nobus = build({ crewYearBy = BY, vehicles = { RAIL = 3 } })
	T.eq(parts(costRow(nobus.t2.all, "crew")), "other 3 x 1200")
	-- road without trams: the buses only; trams only: the trams only
	local notram = build({ crewYearBy = BY, vehicles = { ROAD = 2, RAIL = 1 } })
	T.eq(parts(costRow(notram.t2.ROAD, "crew")), "road 2 x 480")
	local tramsOnly = build({ crewYearBy = BY, vehicles = { TRAM = 5, RAIL = 0 } })
	T.eq(parts(costRow(tramsOnly.t2.all, "crew")), "tram 5 x 840", "a part without vehicles left out")
	-- a carrier at x1 but RAIL (water, air) is in the others with the trains
	local mixed = build({ crewYearBy = BY, vehicles = { RAIL = 1, WATER = 2, AIR = 1 } })
	T.eq(parts(costRow(mixed.t2.all, "crew")), "other 4 x 1200")
end)

T.test("crew U5 view: the crew tooltip by part; price_index off: none", function()
	local view = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local function uiOf(lang) return function(k) return tabs.UI[k][lang] end end
	local b = build({ crewYearBy = BY })
	local m = view.model(b, "ja", uiOf("ja"))
	local crew = costRow(m.t2.all, "crew")
	T.eq(crew.tip, "今：バス・トラック 1 台 年 " .. stats.money(480, "ja") .. " × 4 台、トラム 1 台 年 " .. stats.money(840, "ja")
		.. " × 2 台、ほか 1 台 年 " .. stats.money(1200, "ja") .. " × 4 台")
	T.eq(costRow(m.t2.ROAD, "crew").tip, "今：バス・トラック 1 台 年 " .. stats.money(480, "ja") .. " × 4 台、トラム 1 台 年 "
		.. stats.money(840, "ja") .. " × 2 台", "road & tram: two parts")
	T.eq(costRow(m.t2.RAIL, "crew").tip, "今：1 台 年 " .. stats.money(1200, "ja") .. " × 3 台", "others only: the one amount's words")
	local en = view.model(b, "en", uiOf("en"))
	T.eq(costRow(en.t2.all, "crew").tip, "Now: buses and trucks " .. stats.money(480, "en") .. " a year each x 4, trams "
		.. stats.money(840, "en") .. " a year each x 2, others " .. stats.money(1200, "en") .. " a year each x 4")
	-- one part only (no two factors mixed): the one amount's words
	local bo = view.model(build({ crewYearBy = BY, vehicles = { ROAD = 2 } }), "ja", uiOf("ja"))
	T.eq(costRow(bo.t2.all, "crew").tip, "今：1 台 年 " .. stats.money(480, "ja") .. " × 2 台", "buses only")
	T.eq(costRow(bo.t2.ROAD, "crew").tip, "今：1 台 年 " .. stats.money(480, "ja") .. " × 2 台", "road without trams")
	local to = view.model(build({ crewYearBy = BY, vehicles = { TRAM = 3 } }), "ja", uiOf("ja"))
	T.eq(costRow(to.t2.ROAD, "crew").tip, "今：1 台 年 " .. stats.money(840, "ja") .. " × 3 台", "trams only")
	-- price_index off: no tooltip
	local off = view.model(build({ crewYear = NONE, crewYearBy = NONE }), "ja", uiOf("ja"))
	T.eq(costRow(off.t2.all, "crew").tip, nil)
	-- the keys in both languages, the {n} the callers fill
	for _, k in ipairs({ "stats_crew_tip_now",
		"stats_crew_tip_road", "stats_crew_tip_tram", "stats_crew_tip_other", "stats_crew_tip_sep" }) do
		T.truthy(type(tabs.UI[k]) == "table" and tabs.UI[k].ja and tabs.UI[k].en, k)
	end
	for _, k in ipairs({ "stats_crew_tip_road", "stats_crew_tip_tram", "stats_crew_tip_other" }) do
		for _, l in ipairs({ "ja", "en" }) do
			T.truthy(tabs.UI[k][l]:find("{1}", 1, true) and tabs.UI[k][l]:find("{2}", 1, true) and not tabs.UI[k][l]:find("{3}", 1, true), k .. " " .. l)
		end
	end
	T.eq(tabs.UI.stats_crew_tip_tram.ja, "トラム 1 台 年 {1} × {2} 台")
	T.eq(tabs.UI.stats_crew_tip_tram.en, "trams {1} a year each x {2}")
end)

T.test("crew U6/U8 stats_live and readout: crewYearBy from the core, a line's row at its carrier's amount, nothing written", function()
	local w = game()
	local wage = P.wageAt(1950, P.currentRates())
	local ix = live.indices({ priceOn = true, fixedCost = 60000 })
	T.near(ix.crewYear, 60000 * wage)
	for _, c in ipairs(live.FINANCE_CARRIERS) do T.near(ix.crewYearBy[c], P.crewYear(60000, wage, c), 1e-9, c) end
	T.near(ix.crewYearBy.ROAD, 24000 * wage, 1e-6)
	T.near(ix.crewYearBy.TRAM, 42000 * wage, 1e-6)
	T.eq(live.indices({ priceOn = false }).crewYearBy, nil)
	w.line(1, "TRAM", 2, { all = 900, running = -100, vmaint = -50 })
	w.line(4, "ROAD", 3, { all = 9000, running = -100, vmaint = -50 })
	w.line(2, "RAIL", 1, { all = 5000, running = -1000, vmaint = -200 })
	local before = #w.sent
	local r = readout.readout({ lines = false })
	T.near(r.tables.t4.crewYearBy.ROAD, 24000 * wage, 1e-6)
	T.near(r.tables.t4.crewYearBy.TRAM, 42000 * wage, 1e-6)
	T.near(r.tables.t4.crewYearBy.RAIL, 60000 * wage)
	T.near(r.tables.t4.crewYearBy.TRAM, 0.7 * r.tables.t4.crewYearBy.RAIL, 1e-6)
	-- the lines in the whole readout: the same amounts as the screen's
	r = readout.readout()
	local road = r.tables.t3.ROAD
	local byId = {}
	for _, list in ipairs({ road.top, road.losing }) do for _, x in ipairs(list) do byId[x.id] = x end end
	T.near(byId[4].crew, 3 * 24000 * wage, 1e-6, "a bus line at x0.4")
	T.near(byId[1].crew, 2 * 42000 * wage, 1e-6, "a tram line at x0.7")
	-- one line: the row and the amounts it used
	local one = readout.readout(4)
	T.near(one.row.crew, 3 * 24000 * wage * one.n / 12, 1e-6)
	T.near(one.crewYearBy.ROAD, 24000 * wage, 1e-6)
	T.near(one.row.crew, byId[4].crew, 1e-6, "readout(line) = table 3's row")
	T.near(readout.readout(1).row.crew, 2 * 42000 * wage * readout.readout(1).n / 12, 1e-6)
	T.eq(#w.sent, before, "nothing sent")
end)

T.test("money in the other languages: their own units, zh and ko in ten thousands and hundred millions, English until translated", function()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local function key(n) return T.registry.runtimeKey("aom_window", "money_" .. n) end
	local function with(lang, own, fn)
		local t = {}
		for n, s in pairs(own) do t[key(n)] = { text = s, src = l10n.hash(stats.MONEY[n].en) } end
		package.loaded[l10n.modulePath(lang)] = t
		l10n.reset()
		local ok, err = pcall(fn)
		package.loaded[l10n.modulePath(lang)] = nil
		l10n.reset()
		if not ok then error(err, 0) end
	end
	with("zh_CN", { e4 = "{1}万", e8 = "{1}亿", plain = "{1}" }, function()
		T.eq(stats.money(412000000, "zh_CN"), "4.12亿")
		T.eq(stats.money(-15080000, "zh_CN"), MINUS .. "1,508万")
		T.eq(stats.money(99999999, "zh_CN"), "1.00亿")
		T.eq(stats.money(9999, "zh_CN", true), "+9,999")
	end)
	with("ko", { e4 = "{1}만" }, function()
		T.eq(stats.money(412000000, "ko"), "$412M", "one of the two missing: the English, not a mix")
	end)
	with("de", { m = "{1} Mio. $", plain = "{1} $" }, function()
		T.eq(stats.money(412000000, "de"), "412 Mio. $")
		T.eq(stats.money(966000, "de"), "$966K", "not translated yet")
		T.eq(stats.money(-12, "de"), MINUS .. "12 $")
	end)
	with("fr", {}, function() T.eq(stats.money(412000000, "fr"), "$412M", "no translation at all") end)
end)
