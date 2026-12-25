-- The statistics tab's figures (D-20261215-11, the plan's decisions 1-11
-- and its acceptance U3-U7, U9): what pays and
-- what costs over the last whole months. Pure: the finance table's month
-- columns, AoM's bill ring, the lines' balances and the indices go in as
-- plain tables (stats_live.lua reads them in the GUI, stats_readout.lua for
-- the remote probe's eval), the card's and the tables' values come out
-- (the layout since 2026-12-25: D-20261225-02). No game API
-- is called here, so the tests can feed made-up tables.
--
-- Sign of the inputs: the journal's (a cost negative, an income positive),
-- as the finance table and the bill ring keep them. Sign of the outputs: a
-- cost is a positive amount, a balance is income - cost.
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

-- the period: the finance table is read with this many month columns, the
-- last of them the month under way, which is left out (the tab compares
-- whole months, as vanilla's line window compares a year)
M.COLUMNS = 13
M.MONTHS = M.COLUMNS - 1
-- the finance table's columns that reach back over the 12 months before
-- those too: read apart (stats_live.lua), once a month column
M.PREV_COLUMNS = 2 * M.MONTHS + 1
-- table 1's carriers, in the order shown; the finance table has no tram rows
-- (they are ROAD's, research ch. 1), so there is no TRAM row either
M.CARRIERS = { "RAIL", "ROAD", "WATER", "AIR" }
-- the general rows (no carrier): warehouses and the like, and AoM's
-- industry upgrades (bill ring kind upgrades, carrier OTHER)
M.GENERAL = "OTHER"
-- table 1's row of the loan interest (not a carrier of the journal's)
M.INTEREST = "INTEREST"
-- table 1's row of the subsidies without a carrier: the game's own
M.SUBSIDY = "SUBSIDY"
-- the filter's option for every carrier together
M.ALL = "all"
-- lines in each of table 3's lists
M.TOP = 5

-- the finance kinds stats_live.lua sorts a row into (by its unfolded key)
-- that are maintenance, i.e. a carrier's cost in table 1
M.MAINTENANCE = { "vehicle", "vmaint", "track", "street", "signal", "infra_other", "maint_other" }
-- table 2's rows; the order breaks a tie between equal amounts
M.COST_ROWS = { "running", "crew", "aging", "vmaint", "infra", "stations", "upgrades", "interest" }
-- the rows AoM itself adds (the AoM badge)
M.AOM = { crew = true, aging = true, upgrades = true }

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the month columns summed for a finance table of `columns` columns: all
-- but the last (the month under way), at most M.MONTHS; 0 when there is
-- only the month under way (or nothing). current false: the table has no
-- column for the month under way yet (the column comes with the month's
-- first booking: ledger.lua saw it for the year columns, the telemetry on
-- a month's first day), so every column is a whole month.
function M.months(columns, current)
	columns = num(columns)
	if not columns then return 0 end
	local whole = math.floor(columns) - (current == false and 0 or 1)
	return math.max(0, math.min(M.MONTHS, whole))
end

-- TRAM -> ROAD, as the finance table and the bill ring keep it; nil / an
-- unknown value stays as it is (no row for it)
function M.carrierKey(carrier)
	if carrier == "TRAM" then return "ROAD" end
	return carrier
end

------------------------------------------------------------------------
-- the finance table's columns summed
------------------------------------------------------------------------

-- fin (stats_live.readFinance): { columns = number of header columns,
-- by = { [carrier] = { [kind] = { value per column } } }, interest =
-- { value per column } }. Returns { n, by = { [carrier] = { [kind] = sum } },
-- interest = sum }: the n columns before the last one (columns - n ..
-- columns - 1; with fin.current false, the last n), in the journal's sign.
-- skip: that many whole columns further back (nil: none).
function M.sumFinance(fin, n, skip)
	local out = { n = n or 0, by = {}, interest = 0 }
	if type(fin) ~= "table" then return out end
	local cols = num(fin.columns) or 0
	local last = (fin.current == false and cols or cols - 1) - (num(skip) or 0)
	n = math.max(0, math.min(num(n) or 0, last))
	out.n = n
	if n == 0 then return out end
	local from, to = last - n + 1, last
	local function sum(values)
		local s = 0
		if type(values) ~= "table" then return s end
		for i = from, to do s = s + (num(values[i]) or 0) end
		return s
	end
	for carrier, kinds in pairs(type(fin.by) == "table" and fin.by or {}) do
		if type(kinds) == "table" then
			local o = {}
			for kind, values in pairs(kinds) do o[kind] = sum(values) end
			out.by[carrier] = o
		end
	end
	out.interest = sum(fin.interest)
	return out
end

-- The 12 months before the period's 12 (fin: the table read with
-- M.PREV_COLUMNS), summed as sumFinance; nil unless every one of the 24
-- months is there: a part of a year beside a whole one would mislead.
function M.sumPrevious(fin)
	if type(fin) ~= "table" then return nil end
	local whole = (num(fin.columns) or 0) - (fin.current == false and 0 or 1)
	if whole < 2 * M.MONTHS then return nil end
	return M.sumFinance(fin, M.MONTHS, M.MONTHS)
end

local function kindOf(sums, carrier, kind)
	local c = type(sums) == "table" and type(sums.by) == "table" and sums.by[carrier] or nil
	return type(c) == "table" and num(c[kind]) or 0
end

-- a carrier's maintenance rows together (journal sign: negative)
local function maintenance(sums, carrier)
	local s = 0
	for _, k in ipairs(M.MAINTENANCE) do s = s + kindOf(sums, carrier, k) end
	return s
end

-- whether a carrier has a value over the period: something in its INCOME
-- or MAINTENANCE rows, the ones table 1 shows (a carrier the company never
-- used reads as all 0; one with only a subsidy, a build, a purchase or
-- other rows has no income or cost to show: no row, and no filter option)
local function hasValue(sums, carrier)
	if kindOf(sums, carrier, "income") ~= 0 then return true end
	for _, k in ipairs(M.MAINTENANCE) do
		if kindOf(sums, carrier, k) ~= 0 then return true end
	end
	return false
end
M.hasValue = hasValue

------------------------------------------------------------------------
-- table 1: the balance by carrier
------------------------------------------------------------------------

-- sums: M.sumFinance; ring: billRing.recent over the same months. Returns
-- { n, rows = { { carrier, income, cost, subsidy, balance, incomeBar,
-- costBar, ringSubsidy } }, total = { the same without bars, none },
-- options = { the carriers with a value }, hasSubsidy }.
-- The rows: each of M.CARRIERS with a value; then what has no carrier,
-- M.GENERAL (warehouses, AoM's industry upgrades: every general
-- MAINTENANCE row), M.INTEREST (the loan's) and M.SUBSIDY (the general
-- SUBSIDY rows, where the game books its own subsidies), each only when it
-- is not 0. In those a value the row does not have is nil (the screen's
-- "-"), and the subsidies' row has no bars.
-- income: the INCOME rows; cost: every MAINTENANCE row (AoM's bookings in
-- them included); subsidy: the SUBSIDY rows (TRAM's under ROAD); balance =
-- income - cost + subsidy (decided 2026-12-16, D-20261215-11). The total
-- is the rows' sum, so it is the whole company's; none = true (no values)
-- without a row.
-- ringSubsidy: the bill ring's subsidy, for the readout to set against the
-- rows. hasSubsidy: a carrier has a subsidy (else the tab leaves the
-- column out: the game's own, in ordinary games, have their row and need
-- none). The bars: the income and the cost over the largest of all of them.
function M.table1(sums, ring, n)
	n = num(n) or 0
	local out = { n = n, rows = {}, options = {}, hasSubsidy = false }
	local total = { income = 0, cost = 0, subsidy = 0, balance = 0, ringSubsidy = billRing.pick(ring, nil, "subsidy"), none = true }
	local function add(row)
		row.balance = (row.income or 0) - (row.cost or 0) + (row.subsidy or 0)
		total.income = total.income + (row.income or 0)
		total.cost = total.cost + (row.cost or 0)
		total.subsidy = total.subsidy + (row.subsidy or 0)
		total.balance = total.balance + row.balance
		total.none = false
		out.rows[#out.rows + 1] = row
	end
	local function orNil(v) return v ~= 0 and v or nil end
	if n > 0 then
		for _, c in ipairs(M.CARRIERS) do
			if hasValue(sums, c) then
				add({ carrier = c, income = kindOf(sums, c, "income"), cost = -maintenance(sums, c), subsidy = kindOf(sums, c, "subsidy"),
					ringSubsidy = billRing.pick(ring, c, "subsidy") })
				out.options[#out.options + 1] = c
				if kindOf(sums, c, "subsidy") ~= 0 then out.hasSubsidy = true end
			end
		end
		local general = { carrier = M.GENERAL, income = orNil(kindOf(sums, M.GENERAL, "income")), cost = -maintenance(sums, M.GENERAL) }
		if general.income or general.cost ~= 0 then add(general) end
		local interest = -(num(type(sums) == "table" and sums.interest) or 0)
		if interest ~= 0 then add({ carrier = M.INTEREST, cost = interest }) end
		local subsidy = kindOf(sums, M.GENERAL, "subsidy")
		if subsidy ~= 0 then add({ carrier = M.SUBSIDY, subsidy = subsidy, ringSubsidy = billRing.pick(ring, M.GENERAL, "subsidy") }) end
	end
	if total.none then total.income, total.cost, total.subsidy, total.balance = nil, nil, nil, nil end
	local top = 0
	for _, r in ipairs(out.rows) do top = math.max(top, r.income or 0, r.cost or 0) end
	for _, r in ipairs(out.rows) do
		if r.carrier ~= M.SUBSIDY then
			r.incomeBar = top > 0 and math.max(0, r.income or 0) / top or 0
			r.costBar = top > 0 and math.max(0, r.cost or 0) / top or 0
		end
	end
	out.total = total
	return out
end

------------------------------------------------------------------------
-- table 2: where the money goes
------------------------------------------------------------------------

-- filter: M.ALL (or nil) or a carrier. opts: { vehicles = the vehicles now
-- of that filter, crewYear = one vehicle's crew cost a year now (at x1),
-- parts = M.crewParts' } for the crew row's count and tooltip, pastLife =
-- the vehicles past their lifespan now (M.ALL only: not counted by carrier)
-- for the ageing row. Returns { n, filter, none, rows = { { key, amount,
-- aom, share, pct, bar } }, total, aom }, the rows largest first, a row of
-- 0 left out; aom: the sum of AoM's own rows:
--   running   the VEHICLE rows - the ring's crew - aging (vanilla's own)
--   crew      the ring's crew (AoM)       aging  the ring's aging (AoM)
--   vmaint    VEHICLE_MAINTENANCE
--   infra     INFRASTRUCTURE / TRACK, STREET, SIGNAL (AoM's upkeep
--             differences in them: not apart)
--   stations  the other INFRASTRUCTURE rows and any other MAINTENANCE row
--             that is not AoM's upgrades
--   upgrades  the ring's upgrades (AoM), M.ALL only
--   interest  the loan interest, M.ALL only
-- M.ALL also takes the general rows (no carrier), so the total is table
-- 1's cost: its total's with M.ALL, that carrier's with a carrier. share =
-- amount / total, pct its percent as a whole number, the rows' adding up
-- to 100 (with a negative row: each rounded alone); bar = amount / the
-- largest amount.
function M.table2(sums, ring, n, filter, opts)
	n = num(n) or 0
	filter = filter or M.ALL
	local out = { n = n, filter = filter, rows = {}, total = 0, aom = 0, none = n <= 0 }
	if n <= 0 then return out end
	local all = filter == M.ALL
	local carriers = all and { M.GENERAL } or { filter }
	if all then
		for _, c in ipairs(M.CARRIERS) do carriers[#carriers + 1] = c end
	end
	local a = { running = 0, crew = 0, aging = 0, vmaint = 0, infra = 0, stations = 0 }
	for _, c in ipairs(carriers) do
		local crew = -billRing.pick(ring, c, "crew")
		local aging = -billRing.pick(ring, c, "aging")
		a.running = a.running - kindOf(sums, c, "vehicle") - crew - aging
		a.crew = a.crew + crew
		a.aging = a.aging + aging
		a.vmaint = a.vmaint - kindOf(sums, c, "vmaint")
		a.infra = a.infra - kindOf(sums, c, "track") - kindOf(sums, c, "street") - kindOf(sums, c, "signal")
		a.stations = a.stations - kindOf(sums, c, "infra_other") - kindOf(sums, c, "maint_other")
	end
	if all then
		-- every carrier key: a booking without a carrier is OTHER's. They
		-- are in the MAINTENANCE / OTHER rows, summed into stations above
		a.upgrades = -billRing.pick(ring, nil, "upgrades")
		a.stations = a.stations - a.upgrades
		a.interest = -(num(type(sums) == "table" and sums.interest) or 0)
	end
	local order = {}
	for i, k in ipairs(M.COST_ROWS) do order[k] = i end
	for _, k in ipairs(M.COST_ROWS) do
		local v = a[k]
		if v ~= nil and v ~= 0 then
			out.rows[#out.rows + 1] = { key = k, amount = v, aom = M.AOM[k] == true }
			out.total = out.total + v
			if M.AOM[k] then out.aom = out.aom + v end
		end
	end
	table.sort(out.rows, function(x, y)
		if x.amount ~= y.amount then return x.amount > y.amount end
		return order[x.key] < order[y.key]
	end)
	local positive = out.total > 0
	for _, r in ipairs(out.rows) do
		r.share = out.total ~= 0 and r.amount / out.total or 0
		if r.amount < 0 then positive = false end
		r.pct = math.floor(r.share * 100 + 0.5)
		if r.key == "crew" and type(opts) == "table" then
			r.vehicles, r.perVehicleYear = num(opts.vehicles), num(opts.crewYear)
			r.parts = type(opts.parts) == "table" and opts.parts or nil
		elseif r.key == "aging" and all and type(opts) == "table" then
			r.pastLife = num(opts.pastLife)
		end
	end
	-- whole percents that add up to 100 (the largest remainders get the
	-- rest), when every row is a cost: rounding each alone can miss by
	-- more than 1 (eight rows of 12.5% gave 104)
	if positive then
		local byRest, used = {}, 0
		for i, r in ipairs(out.rows) do
			r.pct = math.floor(r.share * 100)
			used = used + r.pct
			byRest[i] = r
		end
		table.sort(byRest, function(x, y)
			local a, b = x.share * 100 - x.pct, y.share * 100 - y.pct
			if a ~= b then return a > b end
			return x.amount > y.amount
		end)
		for i = 1, math.min(#byRest, 100 - used) do byRest[i].pct = byRest[i].pct + 1 end
	end
	local top = 0
	for _, r in ipairs(out.rows) do top = math.max(top, r.amount) end
	for _, r in ipairs(out.rows) do r.bar = top > 0 and math.max(0, r.amount) / top or 0 end
	return out
end

------------------------------------------------------------------------
-- the card on top: the whole at a glance
------------------------------------------------------------------------

-- One option's figures, each from the tables under it so they agree: t1
-- (M.table1), t2 (that option's M.table2), prev (M.table1 of the 12 months
-- before, or nil). Returns { none = true } without values, else { income,
-- cost, subsidy, balance, aom (AoM's own costs), aomShare (of the cost;
-- nil at a cost of 0), aomPct (the percent the card shows: the pct of t2's
-- AoM rows added up, so it agrees with the table under it, where aomShare
-- rounded alone can be 1 or 2 off; nil as aomShare), prev = { income,
-- cost, subsidy, balance } or nil }; a carrier without a value in the 12
-- months before reads 0 there.
function M.card(t1, t2, prev, filter)
	local function of(t)
		if filter == nil or filter == M.ALL then return not t.total.none and t.total or nil end
		for _, r in ipairs(t.rows) do if r.carrier == filter then return r end end
		return nil
	end
	local function figures(r)
		r = r or {}
		return { income = r.income or 0, cost = r.cost or 0, subsidy = r.subsidy or 0, balance = r.balance or 0 }
	end
	local row = of(t1)
	if not row then return { none = true } end
	local out = figures(row)
	out.aom = t2 and t2.aom or 0
	out.aomShare = out.cost > 0 and out.aom / out.cost or nil
	if out.aomShare then
		out.aomPct = 0
		for _, r in ipairs(t2 and t2.rows or {}) do
			if r.aom then out.aomPct = out.aomPct + r.pct end
		end
	end
	if prev then out.prev = figures(of(prev)) end
	return out
end

------------------------------------------------------------------------
-- table 3: the lines
------------------------------------------------------------------------

-- One line's figures. line: { id, name, carrier, vehicles, all, running,
-- vmaint, agingMonth } as stats_live.readLine reads it: all / running /
-- vmaint the line's calculateBalance over the period (all entries, the
-- VEHICLE ones, the VEHICLE_MAINTENANCE ones; journal sign), agingMonth the
-- vehicles' ageing bills this month (vehicle_aging's s.veh c, positive).
-- AoM's crew and ageing are not in the line's account (research 3.1), so
-- they are added from the state now: vehicles x crewYear x n / 12 and
-- agingMonth x n (the state now, not the months' record: the plan's
-- simple form; a line bought or sold within the months reads off).
-- crewYearBy: { [carrier] = one vehicle's crew a year } (the crew differs
-- by carrier, D-20261216-09: a bus line at x0.4, a tram line at x0.7,
-- D-20261216-17): the line's carrier's amount, crewYear (the x1 amount)
-- for a line whose carrier is not in it.
-- r.crewYear: the amount used.
function M.lineRow(line, n, crewYear, crewYearBy)
	local own = type(crewYearBy) == "table" and line.carrier ~= nil and num(crewYearBy[line.carrier]) or nil
	n, crewYear = num(n) or 0, own or num(crewYear) or 0
	local all, running, vmaint = num(line.all) or 0, num(line.running) or 0, num(line.vmaint) or 0
	local vehicles = num(line.vehicles) or 0
	local r = { id = line.id, name = line.name, carrier = line.carrier, key = M.carrierKey(line.carrier), vehicles = vehicles, crewYear = crewYear }
	r.income = all - running - vmaint
	r.vanillaCost = -(running + vmaint)
	r.crew = vehicles * crewYear * n / 12
	r.aging = (num(line.agingMonth) or 0) * n
	r.cost = r.vanillaCost + r.crew + r.aging
	r.balance = r.income - r.cost
	return r
end

-- lines: nil while they are still being read (status "pending"), else the
-- list of stats_live.readLine. Returns { status, n, filter, count, failed,
-- losing, losingCount, losingTotal, top }: status "pending", "none" (no
-- line with a vehicle in the filter, or n 0), "failed" (every such line's
-- balance unreadable) or "ready"; count the lines in it; failed the lines
-- left out because their balance could not be read (readLine's failed: their
-- 0s would rank as figures). losing: the M.TOP worst of the lines below 0,
-- worst first, losingCount and losingTotal (negative) of all of those; top:
-- the M.TOP best of the others, best first. So no line is in both, and
-- either can be empty. A line without vehicles is left out.
function M.table3(lines, n, crewYear, filter, crewYearBy)
	filter = filter or M.ALL
	local out = { n = num(n) or 0, filter = filter, losing = {}, losingCount = 0, losingTotal = 0, top = {}, count = 0, failed = 0 }
	-- no whole month: nothing to show (the screen writes "-"); the reader
	-- does not read the lines then either
	if out.n <= 0 then
		out.status = "none"
		return out
	end
	if type(lines) ~= "table" then
		out.status = "pending"
		return out
	end
	local rows = {}
	for _, l in ipairs(lines) do
		if type(l) == "table" and (num(l.vehicles) or 0) > 0 and (filter == M.ALL or M.carrierKey(l.carrier) == filter) then
			if l.failed then
				out.failed = out.failed + 1
			else
				rows[#rows + 1] = M.lineRow(l, n, crewYear, crewYearBy)
			end
		end
	end
	out.count = #rows
	if #rows == 0 then
		out.status = out.failed > 0 and "failed" or "none"
		return out
	end
	table.sort(rows, function(a, b)
		if a.balance ~= b.balance then return a.balance > b.balance end
		return (num(a.id) or 0) < (num(b.id) or 0)
	end)
	for i, r in ipairs(rows) do
		if r.balance < 0 then
			out.losingCount = out.losingCount + 1
			out.losingTotal = out.losingTotal + r.balance
		elseif i <= M.TOP then
			out.top[i] = r
		end
	end
	for i = 1, math.min(M.TOP, out.losingCount) do out.losing[i] = rows[#rows - i + 1] end
	out.status = "ready"
	return out
end

------------------------------------------------------------------------
-- the values now: indices and fleet. No table of the screen's since
-- D-20261225-02 (the counts stand in table 2's rows); the readout keeps
-- them, to check the crew and the lines against
------------------------------------------------------------------------

-- input: { price, wage (the indices now), crewYear (one vehicle's crew
-- cost a year now, at x1), crewYearBy ({ [carrier] = the same by carrier:
-- buses and trucks x0.4, trams x0.7, D-20261216-17; nil while
-- price_index is off),
-- vehicles = { [carrier] = count } (TRAM folded into ROAD here), pastLife
-- (vehicle_aging's vehicles past their lifespan at its last month, nil
-- when unknown) }. Returns { price, wage, crewYear, crewYearBy, vehicles =
-- { total, by = { [carrier] = count } }, pastLife }.
function M.table4(input)
	input = type(input) == "table" and input or {}
	local by, total = {}, 0
	for c, v in pairs(type(input.vehicles) == "table" and input.vehicles or {}) do
		v = num(v)
		if v and v > 0 then
			local k = M.carrierKey(c)
			by[k] = (by[k] or 0) + v
			total = total + v
		end
	end
	local crewBy = nil
	if type(input.crewYearBy) == "table" then
		crewBy = {}
		for c, v in pairs(input.crewYearBy) do crewBy[c] = num(v) end
	end
	return { price = num(input.price), wage = num(input.wage), crewYear = num(input.crewYear), crewYearBy = crewBy,
		vehicles = { total = total, by = by }, pastLife = num(input.pastLife) }
end

-- The crew row's tooltip parts for a filter (table 2), one by crew factor
-- (D-20261216-09, D-20261216-17): the buses and trucks (carrier ROAD), the
-- trams (TRAM; "road & tram" holds both, as the ledger books the trams
-- under ROAD) and the others together. vehicles: by carrier, TRAM not
-- folded (input.vehicles); crewYearBy as table4's (a carrier not in it, or
-- no table: crewYear). Returns { { group = "road" | "tram" | "other",
-- vehicles, perVehicleYear } } in that order, a part without vehicles
-- left out (a part's amount a year each = its sum over its count: one
-- amount while every carrier in it is at the same factor), or nil without
-- an amount (price_index off).
M.CREW_ROAD = "ROAD"
M.CREW_TRAM = "TRAM"
M.CREW_GROUPS = { "road", "tram", "other" }
function M.crewParts(vehicles, filter, crewYear, crewYearBy)
	crewYear = num(crewYear)
	local by = type(crewYearBy) == "table" and crewYearBy or {}
	if crewYear == nil and next(by) == nil then return nil end
	local g = { road = { n = 0, sum = 0 }, tram = { n = 0, sum = 0 }, other = { n = 0, sum = 0 } }
	for c, v in pairs(type(vehicles) == "table" and vehicles or {}) do
		v = num(v)
		if v and v > 0 and (filter == nil or filter == M.ALL or M.carrierKey(c) == filter) then
			local each = num(by[c]) or crewYear
			if each == nil then return nil end
			local p = (c == M.CREW_ROAD and g.road) or (c == M.CREW_TRAM and g.tram) or g.other
			p.n, p.sum = p.n + v, p.sum + v * each
		end
	end
	local out = {}
	for _, k in ipairs(M.CREW_GROUPS) do
		if g[k].n > 0 then out[#out + 1] = { group = k, vehicles = g[k].n, perVehicleYear = g[k].sum / g[k].n } end
	end
	return out
end

------------------------------------------------------------------------
-- all of it
------------------------------------------------------------------------

-- input: { fin (M.sumFinance's), prevFin (the table read with
-- M.PREV_COLUMNS, nil: not read yet or not readable), ring (the bill ring
-- as saved, or nil), nowCol (the column now: the finance table's last),
-- lines (nil: still being read; false: not read), price, wage, crewYear,
-- crewYearBy, vehicles, pastLife }. Returns { period = { n, columns, nowCol,
-- from, to }, sums, ring = billRing.recent over the same n months, options
-- = { M.ALL, the carriers with a value }, prev = { from, to, sums, t1 } (the
-- 12 months before, nil unless both periods are whole years), t1, t2 = {
-- [option] = table2 }, card = { [option] = M.card }, t3 = { [option] =
-- table3 } (nil when lines is false), t4 }.
function M.build(input)
	input = type(input) == "table" and input or {}
	local fin = type(input.fin) == "table" and input.fin or nil
	local n = fin and M.months(fin.columns, fin.current) or 0
	local nowCol = num(input.nowCol)
	if nowCol == nil then n = 0 end
	local sums = M.sumFinance(fin, n)
	local ring = billRing.recent(input.ring, nowCol, n)
	local out = { period = { n = n, columns = fin and num(fin.columns) or 0, nowCol = nowCol,
		from = nowCol and nowCol - n or nil, to = nowCol and nowCol - 1 or nil }, sums = sums, ring = ring }
	-- the 12 months before: every cost from the finance table, the general
	-- rows too (the ring holds 13 columns only)
	local before = n == M.MONTHS and M.sumPrevious(input.prevFin) or nil
	if before then
		out.prev = { from = nowCol - 2 * M.MONTHS, to = nowCol - M.MONTHS - 1, sums = before, t1 = M.table1(before, nil, M.MONTHS) }
	end
	out.t4 = M.table4(input)
	out.t1 = M.table1(sums, ring, n)
	out.options = { M.ALL }
	for _, c in ipairs(out.t1.options) do out.options[#out.options + 1] = c end
	out.t2, out.card = {}, {}
	for _, o in ipairs(out.options) do
		local vehicles = o == M.ALL and out.t4.vehicles.total or (out.t4.vehicles.by[o] or 0)
		out.t2[o] = M.table2(sums, ring, n, o, { vehicles = vehicles, crewYear = input.crewYear,
			parts = M.crewParts(input.vehicles, o, input.crewYear, input.crewYearBy), pastLife = out.t4.pastLife })
		out.card[o] = M.card(out.t1, out.t2[o], out.prev and out.prev.t1, o)
	end
	-- the lines whose balance could not be read (left out of table 3)
	out.linesFailed = 0
	for _, l in ipairs(type(input.lines) == "table" and input.lines or {}) do
		if type(l) == "table" and l.failed then out.linesFailed = out.linesFailed + 1 end
	end
	if input.lines ~= false then
		out.t3 = {}
		for _, o in ipairs(out.options) do
			out.t3[o] = M.table3(input.lines or nil, n, input.crewYear, o, input.crewYearBy)
		end
	end
	return out
end

------------------------------------------------------------------------
-- amounts as the tab writes them
------------------------------------------------------------------------

-- An amount in a unit, {1} the figure: ja "4.12 億" / "1,508 万", en
-- "$412M" / "$15.1M" / "$966K" (aom-design, the goal's figures), and the
-- amounts below the smallest unit (plain). Run-time texts of aom_window
-- ("money_<name>", M.moneyStrings), so a language writes the unit and the
-- currency its own way ("{1} Mio. $"). Two scales: ja, zh and ko count in
-- ten thousands and hundred millions (e4, e8), the others in thousands,
-- millions and billions (k, m, b); langs: the languages that translate a
-- unit (tools/locale.lua), so nobody is asked for one never shown.
local MYRIAD = { ko = true, zh_CN = true, zh_TW = true }
local WESTERN = {}
for _, l in ipairs(l10n.LANGS) do
	if not l10n.SOURCE[l] and not MYRIAD[l] then WESTERN[l] = true end
end
M.MONEY = {
	plain = { ja = "{1}", en = "${1}" },
	k = { ja = "${1}K", en = "${1}K", langs = WESTERN },
	m = { ja = "${1}M", en = "${1}M", langs = WESTERN },
	b = { ja = "${1}B", en = "${1}B", langs = WESTERN },
	e4 = { ja = "{1} 万", en = "${1} ten thousand", langs = MYRIAD },
	e8 = { ja = "{1} 億", en = "${1} hundred million", langs = MYRIAD },
}
local MONEY_ID = "aom_window"

-- M.MONEY as { key = { ja, en } } for the feature's F.runtimeStrings
function M.moneyStrings()
	local out = {}
	for name, t in pairs(M.MONEY) do out["money_" .. name] = t end
	return out
end

-- the units of lang, largest first: { { size, text with {1} } }. ko and zh
-- without both of their own units translated yet: the English ones, as
-- every untranslated text
local function unitsOf(lang)
	if lang == "ja" then return { { 1e8, M.MONEY.e8.ja }, { 1e4, M.MONEY.e4.ja } } end
	if MYRIAD[lang] then
		local function own(name) return l10n.lookup(lang, text.runtimeKey(MONEY_ID, "money_" .. name), M.MONEY[name].en) end
		local e8, e4 = own("e8"), own("e4")
		if e8 and e4 then return { { 1e8, e8 }, { 1e4, e4 } } end
	end
	local function unit(name) return text.runtime(MONEY_ID, "money_" .. name, M.MONEY[name], lang) end
	return { { 1e9, unit("b") }, { 1e6, unit("m") }, { 1e3, unit("k") } }
end
local MINUS = "\226\136\146" -- U+2212, the tab's minus sign

-- x (>= 1) in three significant digits: "4.12", "41.2", "412"; 1,000 and
-- more as a whole number with separators ("1,508"), in lang. Returns the text and the
-- value it rounded to (to see whether rounding reached the next unit).
local function sig3(x, lang)
	local d = x >= 100 and 0 or (x >= 10 and 1 or 2)
	local m = 10 ^ d
	local r = math.floor(x * m + 0.5) / m
	-- rounding up a digit (9.995 -> 10.0): one decimal fewer
	if d > 0 and r >= 10 ^ (3 - d) then return sig3(r, lang) end
	if r >= 1000 then return number.whole(r, lang), r end
	return number.decimal(r, d, lang), r
end

-- v written with units ({ { size, text } }, largest first; M.money has the
-- form). Returns the text and the amount it says, without its sign.
local function write(v, lang, plus, units)
	v = num(v) or 0
	local sign = v < 0 and MINUS or (plus and v > 0 and "+" or "")
	local a = math.abs(v)
	for i, u in ipairs(units) do
		if a >= u[1] or (i == #units and math.floor(a + 0.5) >= u[1]) then
			local figure, r = sig3(a / u[1], lang)
			local said = r * u[1]
			-- rounded up into the unit above (9,999.6 万 -> 1.00 億)
			local up = units[i - 1]
			if up and said >= up[1] then figure = sig3(said / up[1], lang); u = up end
			return sign .. text.fill(u[2], figure), said
		end
	end
	local i = math.floor(a + 0.5)
	if i == 0 then sign = "" end
	return sign .. text.fill(text.runtime(MONEY_ID, "money_plain", M.MONEY.plain, lang), number.whole(i, lang)), i
end

-- v in lang (its units: unitsOf), with a "-" (U+2212) in front of a
-- negative amount and, when plus is true, a "+" in front of a positive
-- one. Three significant digits in a unit (ja 億・万, en B・M・K);
-- 1,000 and more of the largest unit, and ja's 万 from 1,000 万, as a
-- whole number with commas; below the smallest unit a whole number.
function M.money(v, lang, plus)
	return (write(v, lang, plus, unitsOf(lang)))
end

-- The languages whose billion is too long for table 3's columns
-- (window.css.lua ST.T3_LANG): there it goes a font step smaller, and in
-- Spanish in millions too ("1.420 M $" for "1,42 mil M $"). In Russian
-- millions are no shorter ("1 420 млн $").
M.LINE_BILLION = { es = "millions", ru = "billions" }

-- an amount of table 3 as M.money writes it, and whether it is to be
-- smaller: by the amount written, so one rounded up to a billion is
function M.lineMoney(v, lang, plus)
	local how = M.LINE_BILLION[lang]
	if not how then return M.money(v, lang, plus), false end
	local units = unitsOf(lang)
	if how == "millions" then table.remove(units, 1) end
	local s, said = write(v, lang, plus, units)
	return s, said >= 1e9
end

return M
