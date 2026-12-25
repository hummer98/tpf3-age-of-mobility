-- price_index and transit_subsidy at every calendar speed: the monthly flow
-- played look by look over a finance table shaped as it was in game
-- (aom_e2e_20261224/R1c): its columns are a default year of game time each,
-- whatever the calendar speed, the header names the calendar dates those
-- columns fall on ("1953" only while they fall on calendar years, else
-- "1/53 - 6/53"), and vanilla books upkeep 15 days (60,000 ms) at a time,
-- counted from game time 0 (worked out from that run's rail totals).
local T = ...

local P = require "hummer_age_of_mobility::/core/price_index.lua"
local subsidyRates = require "hummer_age_of_mobility::/features/transit_subsidy/rates.lua"
T.unhide("transit_subsidy")

local PI_LEDGER = "price_index.ledger"
local PI_CARRY_OVER = "price_index.carry_over"
local TS_LEDGER = "transit_subsidy.ledger"
local YEAR_MS, MONTH_MS, DAY_MS = 1461000, 121750, 4000
-- vanilla's upkeep steps: as seen in game, and an even half of the month
local STEP_MS, HALF_MS = 60000, 60875
local FIXED = 60000
local LOOK_MS = 4000

local J = {
	Type = { LOAN = 0, INTEREST = 1, CONSTRUCTION = 2, ACQUISITION = 3, MAINTENANCE = 4, INCOME = 5, OTHER = 6, SUBSIDY = 7 },
	Maintenance = { VEHICLE = 0, INFRASTRUCTURE = 1, OTHER = 2, VEHICLE_MAINTENANCE = 3 },
	Construction = { STREET = 0, TRACK = 1, SIGNAL = 2, STATION = 3, DEPOT = 4, BULLDOZER = 5, WAREHOUSE = 6, OTHER = 7 },
	Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, OTHER = 3, AIR = 4, WATER = 5 },
}
local CARRIER_ENUM = { ROAD = 10, RAIL = 11, TRAM = 12, OTHER = 13, AIR = 14, WATER = 15 }
local CARRIER_OF = {}
for name, v in pairs(J.Carrier) do CARRIER_OF[v] = name end
-- finance row keys
local KEYS = {
	track = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.TRACK },
	street = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.STREET },
	signal = { J.Type.MAINTENANCE, J.Maintenance.INFRASTRUCTURE, J.Construction.SIGNAL },
	vehicle = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE, J.Construction.OTHER },
	vmaint = { J.Type.MAINTENANCE, J.Maintenance.VEHICLE_MAINTENANCE, J.Construction.OTHER },
	income = { J.Type.INCOME, J.Maintenance.OTHER, J.Construction.OTHER },
	subsidy = { J.Type.SUBSIDY, J.Maintenance.OTHER, J.Construction.OTHER },
}
local SURCHARGED = { track = true, street = true, signal = true }

-- vanilla's bookings each step of the game's clock
local HALF = {
	{ "RAIL", "track", -16820 }, { "RAIL", "signal", -12000 }, { "ROAD", "street", -30000 },
	{ "ROAD", "vehicle", -300000 }, { "RAIL", "vehicle", -200000 }, { "RAIL", "vmaint", -50000 },
	{ "RAIL", "income", 900000 },
}

-- days since 1970-01-01 <-> year, month, day (the proleptic calendar)
local function dayNumber(y, m, d)
	if m <= 2 then y = y - 1 end
	local era = math.floor(y / 400)
	local yoe = y - era * 400
	local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
	return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
end
local function civil(n)
	n = math.floor(n) + 719468
	local era = math.floor(n / 146097)
	local doe = n - era * 146097
	local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
	local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
	local mp = math.floor((5 * doy + 2) / 153)
	local d = doy - math.floor((153 * mp + 2) / 5) + 1
	local m = mp + (mp < 10 and 3 or -9)
	return yoe + era * 400 + (m <= 2 and 1 or 0), m, d
end

-- A game: opts.year (its 1 January, or the 1st of opts.month, is game time
-- 0), opts.from (game time the mod starts at; vanilla booked from 0),
-- opts.half (what vanilla books a step, HALF), opts.step (STEP_MS),
-- opts.phase (when in the step it books), opts.names
-- (the features), opts.params, opts.merged (the TRAM rows are ROAD's),
-- opts.fleet ({ [carrier] = count }), opts.speed.
local function game(opts)
	opts = opts or {}
	local w = T.mock.world()
	P._resetForTests()
	local g = { w = w, t = 0, real = 1000, entries = {}, by = {}, bills = {}, paid = {}, booked = {}, speed = opts.speed or 1,
		names = opts.names or { "price_index" }, half = opts.half or HALF, step = opts.step or STEP_MS, phase = opts.phase or 0, factor = 1 }
	local segments = { { t = 0, day = dayNumber(opts.year or 1950, opts.month or 1, 1), speed = g.speed } }

	local function dayAt(t)
		local s = segments[1]
		for i = #segments, 1, -1 do
			if t >= segments[i].t then s = segments[i] break end
		end
		return s.day + (t - s.t) / DAY_MS * s.speed
	end
	function g.date(t)
		local y, m, d = civil(dayAt(t or g.t))
		return { year = y, month = m, day = d }
	end
	function g.setSpeed(v)
		if v == g.speed then return end
		segments[#segments + 1] = { t = g.t, day = dayAt(g.t), speed = v }
		g.speed = v
	end

	local function add(carrier, kind, amount, own)
		if opts.merged and carrier == "TRAM" then carrier = "ROAD" end
		local k = carrier .. "." .. kind
		g.entries[#g.entries + 1] = { t = g.t, key = k, amount = amount, own = own }
		g.by[carrier] = g.by[carrier] or {}
		local cols = g.by[carrier][kind] or {}
		g.by[carrier][kind] = cols
		local c = math.floor(g.t / YEAR_MS)
		cols[c] = (cols[c] or 0) + amount
		g.firstCol, g.lastCol = g.firstCol or c, c
	end
	g.add = add

	-- the header as the game writes it: the calendar dates of a column's
	-- ends at today's calendar speed
	local function label(from, to)
		local y1, m1, d1 = civil(dayAt(from) + 0.5)
		local y2, m2, d2 = civil(dayAt(to) - 0.75)
		if m1 == 1 and d1 <= 2 and m2 == 12 and d2 >= 30 then
			return y1 == y2 and tostring(y1) or (y1 .. " - " .. y2)
		end
		return string.format("%d/%02d - %d/%02d", m1, y1 % 100, m2, y2 % 100)
	end
	function g.table(config)
		g.tableCalls = (g.tableCalls or 0) + 1
		g.readIndex = #g.entries
		if g.unreadable then error("std::exception") end
		local interval, count = config.interval or YEAR_MS, config.count
		local wide = interval > YEAR_MS
		local list, header = {}, {}
		if wide then
			list[1], header[1] = "all", label(0, interval)
		elseif g.firstCol then
			for c = math.max(g.firstCol, g.lastCol - count + 1), g.lastCol do
				list[#list + 1] = c
				header[#header + 1] = label(c * YEAR_MS, (c + 1) * YEAR_MS)
			end
		end
		g.header = header
		return {
			header = T.mock.userdata(header),
			foreach_transport = function(_self, fn, carrier)
				local name = CARRIER_OF[carrier]
				if opts.merged and name == "TRAM" then name = "ROAD" end
				for kind, cols in pairs(g.by[name] or {}) do
					local vals = {}
					for i, c in ipairs(list) do
						if c == "all" then
							vals[i] = 0
							for _, v in pairs(cols) do vals[i] = vals[i] + v end
						else
							vals[i] = cols[c] or 0
						end
					end
					fn(kind, T.mock.userdata(vals))
				end
			end,
			unfoldKey = function(_self, key) return KEYS[key] end,
		}
	end

	api.type.JournalEntry = { Type = J.Type, Maintenance = J.Maintenance, Construction = J.Construction, Carrier = J.Carrier,
		new = function() return { category = {} } end }
	api.type.enum.Carrier = CARRIER_ENUM
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.type.ChartConfig = { new = function() return {} end }
	api.cmd.makeJournalBookAssetCmd = function(_player, entry) return { kind = "journal", entry = entry } end
	api.engine.util.getCalendarDate = function(t) return g.date(t) end
	api.engine.util.finance = { computeFinanceTable = function(_player, config) return g.table(config) end }
	api.engine.util.vehicle = { getRunningCost = function() return 10000 end }
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end }
	api.util.getDefaultYearDuration = function() return YEAR_MS end
	api.util.getApplicationTime = function() return g.real end
	w.modParams = opts.params or {}
	local id = 500
	for carrier, n in pairs(opts.fleet or { ROAD = 4, RAIL = 3 }) do
		for _ = 1, n do
			id = id + 1
			w.add(id, "TRANSPORT_VEHICLE", { carrier = CARRIER_ENUM[carrier], line = 7, config = { capacities = T.mock.userdata({ 40 }) } })
		end
	end

	function g.slice(name) return w.state.data and w.state.data.f and w.state.data.f[name or "price_index"] end
	-- a load: new Lua states on the saved state (the GUI's own is not saved)
	function g.reload()
		g.gui, g.script = T.worker(g.names, w), T.worker(g.names, w)
		w.guiState.data = nil
	end
	g.reload()

	-- the clock moves to t, vanilla booking its steps on the way
	function g.advance(t)
		while true do
			local next_ = (math.floor((g.t - g.phase) / g.step) + 1) * g.step + g.phase
			if next_ > t then break end
			g.t = next_
			for _, e in ipairs(g.half) do
				add(e[1], e[2], e[3] * (SURCHARGED[e[2]] and g.factor or 1))
			end
		end
		g.t = t
	end

	-- the journal commands sent since the last call land in the rows
	local applied = 0
	function g.land()
		for i = applied + 1, #w.sent do
			local c = w.sent[i]
			if c.kind == "journal" then
				local cat = c.entry.category
				local kind
				if cat.type == J.Type.SUBSIDY then kind = "subsidy"
				elseif cat.maintenance == J.Maintenance.VEHICLE then kind = "vehicle"
				elseif cat.construction == J.Construction.TRACK then kind = "track"
				elseif cat.construction == J.Construction.STREET then kind = "street"
				else kind = "signal" end
				add(CARRIER_OF[cat.carrier], kind, c.entry.amount, true)
				local d = g.date()
				g.booked[#g.booked + 1] = string.format("%d-%02d-%02d %s.%s %d", d.year, d.month, d.day, CARRIER_OF[cat.carrier], kind, c.entry.amount)
			end
		end
		applied = #w.sent
	end

	-- a snapshot reaches the game script; what it billed goes to g.bills
	function g.deliver(p, index)
		local before = g.slice() and g.slice().pending
		local n0 = type(before) == "table" and #before or 0
		g.script.handleEvent(nil, w.state, "", "hummer_age_of_mobility", PI_LEDGER, p)
		local s = g.slice()
		local b = { p = p, at = p.at, t = g.t, charges = {}, fixed = 0, index = index, month = p.month,
			read = s.snap ~= nil and s.snap.at == p.at and p.read }
		for i = n0 + 1, #(s.pending or {}) do
			local c = s.pending[i]
			if c.fixed then b.fixed = b.fixed - c.amount
			else b.charges[c.carrier .. "." .. c.kind] = -c.amount end
		end
		local ms = s.month_summary
		b.held = b.fixed > 0 and ms and ms.v.held or 0
		b.months = b.fixed > 0 and s.last.months or 0
		g.bills[#g.bills + 1] = b
		return b
	end

	-- transit_subsidy's snapshot alike, what it pays in g.paid
	function g.deliverSubsidy(p, index)
		g.script.handleEvent(nil, w.state, "", "hummer_age_of_mobility", TS_LEDGER, p)
		local pay = {}
		for _, c in ipairs(g.slice("transit_subsidy").pending or {}) do pay[c.carrier] = c.amount end
		g.paid[#g.paid + 1] = { p = p, index = index, pay = pay }
	end

	-- One look: the GUI reads and sends when it is due, the game script
	-- takes the snapshot and books from update. opts.late(g): the update
	-- does not book now (a build in progress).
	function g.look()
		w.gameTime, w.year = g.t, g.date().year
		g.real = g.real + 3
		local n = #w.sent
		g.gui.guiUpdate(nil, w.state, w.guiState)
		for i = n + 1, #w.sent do
			local c = w.sent[i]
			if c.kind == "event" then
				if c.name == PI_LEDGER then g.deliver(c.p, g.readIndex)
				elseif c.name == PI_CARRY_OVER then g.script.handleEvent(nil, w.state, "", "hummer_age_of_mobility", c.name, c.p)
				elseif c.name == TS_LEDGER then g.deliverSubsidy(c.p, g.readIndex) end
			end
		end
		if not (opts.late and opts.late(g)) then
			g.script.update(nil, w.state, 1)
			g.land()
		end
	end
	function g.play(ms, step)
		local stop = g.t + ms
		while g.t < stop do
			g.advance(math.min(stop, g.t + (step or LOOK_MS)))
			g.look()
		end
	end

	if opts.from then g.advance(opts.from) end
	return g
end

-- fn with the seconds clock of the game's own (os.time steps with the looks)
local function timed(fn)
	return function()
		local realTime, current = os.time, nil
		os.time = function() return current and math.floor(current.real) or 0 end
		local ok, err = xpcall(function() fn(function(opts) current = game(opts) return current end) end, debug.traceback)
		os.time = realTime
		if not ok then error(err, 0) end
	end
end

-- the last month of the game's clock the crew can be billed for at t: a
-- month is due once 7 days of it are gone
local function dueMonth(t) return math.floor((t - 7 * DAY_MS) / MONTH_MS) end

-- the crew of so many months (1) for the fleet's vehicles, each carrier
-- rounded on its own, at the wage index of a calendar month's year
local function crewOf(fleet, month, months)
	local W, sum = P.wageAt(math.floor(month / 12)), 0
	for c, n in pairs(fleet) do sum = sum + math.floor(n * FIXED / 12 * W * P.crewFactor(c) * (months or 1) + 0.5) end
	return sum
end

-- Every bill against the journal itself: what vanilla booked between two
-- tables read x (the index of the older one's year - 1), each row within
-- 0.5; the crew one month's worth for each month of the game's clock gone
-- by, at the wages of the bill before. opts.late: bills may come late, of
-- more than a month; opts.carried: an older version's save, whose crew the
-- caller checks. Returns the total surcharged.
local function check(g, tag, opts)
	opts = opts or {}
	local fleet = opts.fleet or { ROAD = 4, RAIL = 3 }
	local base, total, unread = nil, 0, false
	for i, b in ipairs(g.bills) do
		local at = string.format("%s: bill %d at %d", tag, i, b.t)
		if b.read and base then
			local nominal = {}
			for k = base.index + 1, b.index do
				local e = g.entries[k]
				if not e.own then nominal[e.key] = (nominal[e.key] or 0) - e.amount end
			end
			local Pi = P.priceAt(base.p.year)
			for _, e in ipairs(g.half) do
				local key = e[1] .. "." .. e[2]
				if SURCHARGED[e[2]] then
					local want = (nominal[key] or 0) * (Pi - 1)
					T.near(b.charges[key] or 0, want, 0.5 + 1e-6, at .. " " .. key)
					if not unread and not opts.late then
						-- (an older version at a slow calendar speed left up to 1.5
						-- months of upkeep unread, and a month may go by to the
						-- first bill)
						T.truthy((nominal[key] or 0) <= (opts.carried and 6 or 3) * -e[3], at .. " " .. key .. ": more steps in one bill than a month holds")
					end
				end
			end
			for k in pairs(b.charges) do T.truthy(SURCHARGED[k:match("%.(.+)$")], at .. ": " .. k) end
		else
			T.eq(next(b.charges), nil, at .. ": no surcharge")
		end
		for _, v in pairs(b.charges) do total = total + v end
		if b.read then base, unread = b, false else unread = true end
		if not opts.carried then
			local gone = i > 1 and dueMonth(b.at) - dueMonth(g.bills[i - 1].at) or 0
			if i > 1 then T.truthy(gone == 1 or opts.late and gone > 1, at .. ": months since the bill before: " .. gone) end
			T.eq(b.fixed, i > 1 and crewOf(fleet, g.bills[i - 1].month, gone) or 0, at .. ": the crew")
		end
	end
	T.truthy(base, tag .. ": a table was read")
	-- nothing due is left unbilled
	T.eq(dueMonth(g.bills[#g.bills].at), dueMonth(g.t), tag .. ": the last month billed")
	T.eq(g.w.logsWith("nominal x3 or more"), 0, tag .. ": the insurance held a bill")
	return total
end

------------------------------------------------------------------------
-- calendar speed 1: nothing changes
------------------------------------------------------------------------

-- what the code before billed there (the file says how it was written)
local GOLDEN = assert(loadfile(T.root .. "/tests/features/price_index_speed_golden.lua", "t", {}))()
local function goldenBills(name)
	local out = {}
	for l in GOLDEN[name].rows:gmatch("[^\n]+") do
		local v = {}
		for x in l:gmatch("%d+") do v[#v + 1] = tonumber(x) end
		for _ = 1, v[1] do
			out[#out + 1] = { fixed = v[2], held = v[6], charges = { ["ROAD.street"] = v[3], ["RAIL.track"] = v[4], ["RAIL.signal"] = v[5] } }
		end
	end
	T.eq(#out, GOLDEN[name].bills, name)
	return out
end

-- one line a day: the entries booked on it
local function byDay(booked)
	local out = {}
	for _, l in ipairs(booked) do
		local day, rest = l:match("^(%S+) (.+)$")
		if out[#out] and out[#out]:sub(1, #day) == day then out[#out] = out[#out] .. ", " .. rest else out[#out + 1] = l end
	end
	return out
end

-- transit_subsidy with price_index at speed 1, 24 months from November 1978
local function subsidyOne(new)
	local g = new({ year = 1978, from = 10 * MONTH_MS, names = { "price_index", "transit_subsidy" }, params = { transit_subsidy = 2 },
		step = HALF_MS, phase = 30000 })
	g.play(24 * MONTH_MS)
	return g
end
local function subsidyLines(g)
	local out = {}
	for _, l in ipairs(byDay(g.booked)) do
		local line = l:sub(1, 10)
		for c, a in l:gmatch("(%u+)%.subsidy (%d+)") do line = line .. " " .. c .. " " .. a end
		-- (price_index books on days of its own)
		if #line > 10 then out[#out + 1] = line end
	end
	return out
end

-- written by the code before the table was read as one column (789290bb)
local OLD_SUBSIDY = [[
1978-12-08 ROAD 150000 RAIL 125000
1979-01-08 ROAD 163724 RAIL 150733
1979-02-08 ROAD 238724 RAIL 213233
1979-03-08 ROAD 89068 RAIL 88877
1979-04-08 ROAD 164068 RAIL 151377
1979-05-08 ROAD 164068 RAIL 151377
1979-06-08 ROAD 164068 RAIL 151377
1979-07-08 ROAD 164068 RAIL 151377
1979-08-08 ROAD 164068 RAIL 151377
1979-09-08 ROAD 164068 RAIL 151377
1979-10-08 ROAD 164068 RAIL 151377
1979-11-08 ROAD 164068 RAIL 151377
1979-12-08 ROAD 164068 RAIL 151377
1980-01-08 ROAD 164068 RAIL 151377
1980-02-08 ROAD 262508 RAIL 242202
1980-03-08 ROAD 263071 RAIL 243258
1980-04-08 ROAD 263071 RAIL 243258
1980-05-08 ROAD 263071 RAIL 243258
1980-06-08 ROAD 263071 RAIL 243258
1980-07-08 ROAD 263071 RAIL 243258
1980-08-08 ROAD 263071 RAIL 243258
1980-09-08 ROAD 263071 RAIL 243258
1980-10-08 ROAD 263071 RAIL 243258
]]

T.test("speed 1: 24 months and 20 years: the crew as the code before billed it, the upkeep at most one step of vanilla's apart", timed(function(new)
	local moved, twice = 0, {}
	for _, c in ipairs({ { 1900, 1 }, { 1920, 1 }, { 1953, 1 }, { 1920, 7 } }) do
		local name = string.format("%d-%02d", c[1], c[2])
		local old, g = goldenBills(name), new({ year = c[1], month = c[2] })
		g.play(243 * MONTH_MS)
		check(g, name)
		T.eq(#g.bills - 1, #old, name .. ": bills")
		T.eq(g.bills[1].month, GOLDEN[name].first, name .. ": the starting point")
		for _, e in ipairs(HALF) do
			local key = e[1] .. "." .. e[2]
			-- apart: whole steps moved so far, and the money that makes
			local steps, apart, moves, sums = 0, 0, 0, { 0, 0 }
			for i = 1, SURCHARGED[e[2]] and #old or 0 do
				local b, tag = g.bills[i + 1], name .. " bill " .. i .. " " .. key
				T.eq(b.month, g.bills[i].month + 1, tag .. ": one a calendar month")
				T.eq(b.fixed, old[i].fixed, tag .. ": the crew")
				local step = -e[3] * (P.priceAt(g.bills[i].p.year) - 1)
				local d = (b.charges[key] or 0) - old[i].charges[key]
				local n = step > 0 and math.floor(d / step + 0.5) or 0
				T.near(d, n * step, 1 + 1e-6, tag .. ": whole steps")
				steps, apart = steps + n, apart + n * step
				moves = moves + math.abs(n)
				-- a read is at most one step before or after the old one. A bill is
				-- between two reads: were the first a step early and the second a
				-- step late, it would hold two more than it did
				T.truthy(math.abs(steps) <= 1, tag .. ": steps in all " .. steps)
				if math.abs(n) > 1 then twice[#twice + 1] = tag .. ": " .. n end
				sums[1], sums[2] = sums[1] + (b.charges[key] or 0), sums[2] + old[i].charges[key]
				-- all of them back in place: the sum too, but for the year's rise
				-- on a step that moved over a year's end
				if steps == 0 and (i == 24 or i == #old) then
					T.near(sums[1], sums[2], i + moves * -e[3] * P.priceAt(g.bills[i].p.year) * 0.016, tag .. ": the sum")
				end
			end
			moved = moved + moves
		end
	end
	T.truthy(moved > 0, "the runs hold a step that moved")
	-- the one bill of these 968 where that happens
	T.eq(table.concat(twice, ", "), "1920-07 bill 188 RAIL.track: 2, 1920-07 bill 188 RAIL.signal: 2, 1920-07 bill 188 ROAD.street: 2")
end))

T.test("speed 1: the network x4: one bill held as before, the crew billed all the same", timed(function(new)
	local g, old = new({ year = 1950, from = 10 * MONTH_MS }), goldenBills("x4")
	g.play(14.3 * MONTH_MS)
	g.factor = 4
	g.play(3 * MONTH_MS)
	g.factor = 1
	g.play(6.7 * MONTH_MS)
	T.eq(#g.bills - 1, #old)
	for i, o in ipairs(old) do
		T.eq(g.bills[i + 1].fixed, o.fixed, "crew " .. i)
		T.eq(g.bills[i + 1].held > 0, o.held > 0, "held " .. i)
	end
	T.eq(g.w.logsWith("nominal x3 or more"), 1)
end))

T.test("speed 1: transit_subsidy pays what the code before paid", timed(function(new)
	T.eq(table.concat(subsidyLines(subsidyOne(new)), "\n") .. "\n", OLD_SUBSIDY)
end))

------------------------------------------------------------------------
-- other calendar speeds
------------------------------------------------------------------------

T.test("the header the mock writes is the one seen in game at speed 1 and once the speed was changed (R1c)", timed(function(new)
	local g = new({ year = 1953 })
	g.play(2 * MONTH_MS)
	g.table({ count = 4 })
	T.eq(table.concat(g.header, " | "), "1953")
	g.setSpeed(0.25)
	g.play(MONTH_MS)
	g.setSpeed(1)
	g.play(12 * MONTH_MS)
	g.table({ count = 4 })
	T.eq(#g.header, 2)
	for _, h in ipairs(g.header) do T.truthy(h:match("^%d+/%d%d %- %d+/%d%d$"), h) end
	local two = new({ year = 1954, speed = 2 })
	two.play(2 * MONTH_MS)
	two.table({ count = 4 })
	T.eq(two.header[1], "1954 - 1955")
end))

-- plays a list of { speed, months of game time }
local function plan(g, list, step)
	for _, s in ipairs(list) do
		g.setSpeed(s[1])
		g.play(s[2] * MONTH_MS, step)
	end
end

T.test("speeds 0 to 4 back and forth, back to 1 in between: every upkeep billed once, the crew once a month of the game's clock", timed(function(new)
	local g = new({ year = 1953, from = 2.3 * MONTH_MS })
	plan(g, { { 1, 3 }, { 0.25, 5 }, { 1, 4 }, { 2, 5 }, { 0, 3 }, { 4, 4 }, { 0.5, 4 }, { 1, 3 }, { 4, 2 }, { 1, 3 } })
	T.truthy(check(g, "fixed") > 0)
	T.eq(g.w.logsWith("finance table not read"), 0)
end))

T.test("each speed on its own: the crew weighs the same against the running costs", timed(function(new)
	for _, step in ipairs({ STEP_MS, HALF_MS }) do
		local first
		for _, speed in ipairs({ 1, 0, 0.25, 0.5, 2, 4 }) do
			local tag = "speed " .. speed .. ", steps of " .. step
			local g = new({ year = 1950, speed = speed, step = step })
			g.play(30 * MONTH_MS)
			check(g, tag)
			local crew = 0
			for _, b in ipairs(g.bills) do crew = crew + b.fixed / P.wageAt(math.floor(b.month / 12)) end
			first = first or crew
			T.near(crew / first, 1, 0.03, tag)
			T.eq(#g.bills, 30, tag)
		end
	end
end))

T.test("200 random runs of 36 months through the speeds, loads in between: the same", timed(function(new)
	local seed = 20261224
	-- an own generator: the same runs under every Lua
	local function rnd(n)
		seed = (seed * 16807) % 2147483647
		return seed % n + 1
	end
	local speeds, steps, all = { 0, 0.25, 0.5, 1, 2, 4 }, { 4000, 8000, 16000 }, 0
	for run = 1, 200 do
		local list, left = {}, 360
		while left > 0 do
			local n = math.min(left, rnd(60))
			list[#list + 1] = { speeds[rnd(#speeds)], n / 10 }
			left = left - n
		end
		local text = {}
		for i, s in ipairs(list) do text[i] = s[1] .. "x" .. s[2] end
		local g = new({ year = 1950 + rnd(40), from = rnd(1200) * 1000,
			step = run % 2 == 0 and STEP_MS or HALF_MS, phase = run % 4 < 2 and 0 or rnd(60) * 1000 })
		for _, s in ipairs(list) do
			g.setSpeed(s[1])
			g.play(s[2] * MONTH_MS, steps[rnd(#steps)])
			if rnd(3) == 1 then g.reload() end
		end
		all = all + check(g, "run " .. run .. " (" .. table.concat(text, " ") .. ")")
	end
	T.truthy(all > 0)
end))

------------------------------------------------------------------------
-- nothing twice
------------------------------------------------------------------------

T.test("speed 2 over a year change: the column that names both years is not counted twice (R1c: 395,370)", timed(function(new)
	local g = new({ year = 1954, from = 0.5 * MONTH_MS, speed = 2 })
	g.play(24 * MONTH_MS)
	check(g, "speed 2")
end))

T.test("own entries: several bills in one calendar month, the read day right after a bill, bookings held back past the next one", timed(function(new)
	local slow = new({ year = 1960, from = 0.2 * MONTH_MS, speed = 0.25 })
	slow.play(12 * MONTH_MS)
	check(slow, "0.25")
	local perMonth, most = {}, 0
	for _, b in ipairs(slow.bills) do
		perMonth[b.month] = (perMonth[b.month] or 0) + 1
		most = math.max(most, perMonth[b.month])
	end
	T.truthy(most >= 4, "bills in one calendar month: " .. most)
	-- stopped on the 5th until a bill, then the 8th within a few looks
	local g = new({ year = 1960, from = 7 * DAY_MS })
	while not (g.date().day == 5 and g.date().month == 4) do g.play(DAY_MS) end
	g.setSpeed(0)
	local n = #g.bills
	while #g.bills == n do g.play(DAY_MS) end
	T.truthy(g.bills[#g.bills].fixed > 0, "with the crew")
	g.setSpeed(1)
	g.play(4 * DAY_MS)
	T.truthy(g.date().day >= 8, "past the 8th")
	T.eq(#g.bills, n + 1, "the calendar's 8th asks for nothing")
	g.play(3 * MONTH_MS)
	check(g, "right after")
	-- every booking held back 40 looks, more than a month: no table is read
	-- meanwhile, the months gone by come in one bill
	local waited, longest = 0, 0
	local h = new({ year = 1960, from = 7 * DAY_MS, late = function(x)
		local s = x.slice()
		if s and type(s.pending) == "table" and #s.pending > 0 then
			waited = waited + 1
			longest = math.max(longest, waited)
			if waited <= 40 then return true end
		end
		waited = 0
		return false
	end })
	h.play(12.1 * MONTH_MS)
	T.eq(longest, 41)
	h.play(0.4 * MONTH_MS)
	local two = 0
	for _, b in ipairs(h.bills) do two = two + (b.months == 2 and 1 or 0) end
	T.truthy(two > 0, "bills of two months")
	while dueMonth(h.bills[#h.bills].at) ~= dueMonth(h.t) do h.play(DAY_MS) end
	check(h, "held back", { late = true })
end))

T.test("TRAM handed out as ROAD's rows: once, at every speed", timed(function(new)
	local half = { { "ROAD", "street", -30000 }, { "TRAM", "street", -12000 }, { "RAIL", "track", -16820 }, { "ROAD", "vehicle", -300000 } }
	local g = new({ year = 1955, from = MONTH_MS, half = half, merged = true, fleet = { RAIL = 2 } })
	plan(g, { { 1, 3 }, { 2, 8 }, { 0.5, 4 }, { 1, 3 } })
	-- the row holds both carriers' upkeep: checked as one entry of it
	g.half = { { "ROAD", "street", -42000 }, { "RAIL", "track", -16820 } }
	check(g, "merged", { fleet = { RAIL = 2 } })
	T.eq(g.slice().snap.alias.TRAM, "ROAD")
end))

------------------------------------------------------------------------
-- the calendar standing still
------------------------------------------------------------------------

T.test("speed 0 for 24 months of game time: the crew and the upkeep each month of the game's clock, nothing large after it", timed(function(new)
	for _, c in ipairs({ { day = 3 }, { day = 15 }, { day = 3, fresh = true } }) do
		local tag = "stopped on day " .. c.day .. (c.fresh and ", a new game" or "")
		local g = new({ year = 1951 })
		if not c.fresh then g.play(6 * MONTH_MS) end
		while g.date().day ~= c.day do g.play(DAY_MS) end
		g.setSpeed(0)
		local n, t0 = #g.bills, g.t
		T.eq(n > 0, not c.fresh, tag .. ": a starting point before")
		g.play(24 * MONTH_MS)
		T.eq(#g.bills - n, dueMonth(g.t) - dueMonth(t0), tag .. ": one read a month")
		for i = math.max(n + 1, 2), #g.bills do
			T.truthy(g.bills[i].t - g.bills[i - 1].t <= MONTH_MS + 2 * LOOK_MS, tag .. ": the gap before read " .. i)
		end
		-- a bill in one calendar month names it once and counts the game's
		local d = g.date()
		local label = string.format("bill %d-%02d: price index", d.year, d.month)
		T.truthy(g.w.logsWith(label) >= 22, tag .. ": " .. g.w.logsWith(label) .. " lines " .. label)
		local due = dueMonth(g.bills[#g.bills].at)
		T.eq(g.w.logsWith(string.format("| 1 month(s) of the game's clock (%d..%d)", due - 1, due)), 1, tag)
		g.setSpeed(1)
		g.play(3 * MONTH_MS)
		check(g, tag)
	end
end))

------------------------------------------------------------------------
-- a table that cannot be read
------------------------------------------------------------------------

T.test("a table not read: told as before, its upkeep once with the next one read, no reads or lines beyond the usual", timed(function(new)
	for _, speed in ipairs({ 0, 0.25, 1, 2 }) do
		local tag = "speed " .. speed
		local g = new({ year = 1955, from = MONTH_MS })
		g.play(3 * MONTH_MS)
		g.setSpeed(speed)
		g.unreadable = true
		local n, calls, t0 = #g.bills, g.tableCalls, g.t
		g.play(7 * MONTH_MS)
		local unread = #g.bills - n
		T.eq(g.tableCalls - calls, unread, tag .. ": one read each")
		T.eq(unread, dueMonth(g.t) - dueMonth(t0), tag .. ": one a month of the game's clock")
		T.eq(g.w.logsWith("finance table not read (computeFinanceTable: "), unread, tag)
		T.eq(g.w.logsWith("no surcharge | "), unread, tag)
		T.eq(g.w.logsWith("income: table not read"), unread, tag)
		g.unreadable = false
		n = #g.bills
		while #g.bills == n do g.play(DAY_MS) end
		T.truthy((g.bills[#g.bills].charges["RAIL.track"] or 0) > 7 * 2 * 16820 * (P.priceAt(1955) - 1) * 0.9, tag .. ": the upkeep of the months not read")
		g.setSpeed(1)
		g.play(3 * MONTH_MS)
		check(g, tag)
	end
end))

------------------------------------------------------------------------
-- transit_subsidy
------------------------------------------------------------------------

T.test("transit_subsidy: at every speed what the vehicle rows spent, once, paid by the calendar month", timed(function(new)
	local g = new({ year = 1981, from = 2 * MONTH_MS, names = { "price_index", "transit_subsidy" }, params = { transit_subsidy = 2 } })
	plan(g, { { 1, 2 }, { 0.25, 9 }, { 1, 3 }, { 2, 14 }, { 0, 4 }, { 4, 5 }, { 1, 2 } })
	check(g, "price_index beside it")
	local rate, seen, sum = subsidyRates.rateOf("europe", 1985), {}, 0
	for i = 2, #g.paid do
		local a, b = g.paid[i - 1], g.paid[i]
		T.truthy(b.p.read, "read")
		T.truthy(b.p.month > a.p.month and not seen[b.p.month], "once a calendar month")
		seen[b.p.month] = true
		local spent = { ROAD = 0, RAIL = 0 }
		for k = a.index + 1, b.index do
			local e = g.entries[k]
			local c, kind = e.key:match("^(%u+)%.(.+)$")
			if kind == "vehicle" or kind == "vmaint" then spent[c] = spent[c] - e.amount end
		end
		for c, v in pairs(spent) do
			-- every vehicle here carries passengers on a line
			T.near(b.pay[c] or 0, v * rate, 0.5 + 1e-6, "payment " .. i .. " " .. c)
			sum = sum + v
		end
	end
	T.truthy(#g.paid > 20 and sum > 0)
	T.eq(g.w.logsWith("transit_subsidy: WARNING"), 0)
end))

T.test("transit_subsidy: a save of the version before (year columns) starts from a starting point", timed(function(new)
	local g = new({ year = 1981, from = 14 * MONTH_MS, names = { "price_index", "transit_subsidy" }, params = { transit_subsidy = 2 },
		step = HALF_MS, phase = 30000 })
	local month = 1982 * 12 + 1
	g.w.state.data = { f = { transit_subsidy = { snap = { month = month - 1, year = 1982, day = 8, at = g.t - MONTH_MS, read = true,
		ytd = { ["ROAD.vehicle"] = { y1981 = -7000000, y1982 = -10000 } }, years = { y1982 = true, y1981 = true },
		weights = { ROAD = { all = 1, pass = 1, n = 1, np = 1 } } } } }, v = { transit_subsidy = 1 } }
	g.play(4 * MONTH_MS)
	T.eq(next(g.paid[1].pay), nil, "the first table: a starting point")
	T.truthy(#g.paid >= 4)
	for i = 2, #g.paid do T.near(g.paid[i].pay.ROAD, 600000 * 0.4, 0.5 * 600000 * 0.4 + 40000, "a month's worth " .. i) end
end))

------------------------------------------------------------------------
-- saves
------------------------------------------------------------------------

T.test("a load right after a bill, before its bookings and between two bills: nothing twice, nothing left out", timed(function(new)
	for _, speed in ipairs({ 0, 0.25, 1, 4 }) do
		local g = new({ year = 1953, from = MONTH_MS })
		g.play(3 * MONTH_MS)
		g.setSpeed(speed)
		for _ = 1, 40 do
			g.play(3 * LOOK_MS)
			g.reload()
		end
		g.setSpeed(1)
		g.play(2 * MONTH_MS)
		check(g, "loads at speed " .. speed)
	end
	local held = true
	local g = new({ year = 1953, from = MONTH_MS, late = function() return held end })
	while not (g.slice() and g.slice().pending) do g.play(LOOK_MS) end
	g.reload()
	held = false
	g.play(4 * MONTH_MS)
	check(g, "loaded with entries to send")
end))

-- the version before's state: year columns under the snapshot's ytd, the
-- bookings tagged with a calendar month
local function oldState(g, o)
	return { f = { price_index = {
		snap = { month = o.month, year = math.floor(o.month / 12), day = 8, at = o.at, read = o.read ~= false,
			ytd = { ["RAIL.track"] = { y1953 = -900000, y1954 = -20000 }, ["ROAD.street"] = { y1953 = -900000 }, ["RAIL.income"] = { y1954 = 5 } },
			years = { y1953 = true, y1954 = true }, vehicles = { RAIL = 3, ROAD = 4 }, signals = true },
		bookedLog = { { key = "RAIL.track", amount = -5000, month = o.month }, { key = "RAIL.vehicle", amount = -7000, month = o.month } },
		pending = { { carrier = "RAIL", kind = "track", amount = -1234 }, { carrier = "RAIL", kind = "vehicle", amount = -4321, fixed = true } },
		last = { from = o.month - 1, to = o.month, track = 33640, street = 60000, signal = 24000, vehicle = 1000000, vmaint = 0 },
	} }, v = { price_index = 1 } }
end

T.test("a save of the version before: its entries go out, one starting point, no month's crew lost or doubled", timed(function(new)
	for _, speed in ipairs({ 0, 0.25, 1, 4 }) do
		for _, at in ipairs({ "kept", "old", "none" }) do
			local tag = "speed " .. speed .. ", the time " .. at
			-- 10 February 1954: February's bill is the state's last
			local g = new({ year = 1953, from = 13.35 * MONTH_MS })
			local d = g.date()
			T.eq(d.year * 12 + d.month, 1954 * 12 + 2)
			T.truthy(d.day >= 9)
			local month = 1954 * 12 + 1
			g.w.state.data = oldState(g, { month = month, at = at == "kept" and g.t - 2 * DAY_MS or at == "old" and g.t - 9 * MONTH_MS or nil })
			g.reload()
			g.setSpeed(speed)
			g.play(2 * LOOK_MS)
			T.eq(#g.booked >= 2, true, tag .. ": the entries to send")
			T.truthy(g.booked[1]:find("RAIL.track -1234", 1, true) and g.booked[2]:find("RAIL.vehicle -4321", 1, true), tag)
			g.play(6 * MONTH_MS)
			g.setSpeed(1)
			g.play(3 * MONTH_MS)
			-- the starting point: no surcharge from the old rows; check() bills
			-- from there on; the crew a month at a time from the 8th on, which is
			-- where month 13 of the game's clock is due
			T.eq(next(g.bills[1].charges), nil, tag)
			for i, b in ipairs(g.bills) do
				T.eq(b.fixed, crewOf({ ROAD = 4, RAIL = 3 }, i > 1 and g.bills[i - 1].month or month), tag .. ": the crew of bill " .. i)
			end
			T.eq(#g.bills, dueMonth(g.t) - 13, tag .. ": bills")
			check(g, tag, { carried = true })
			for _, e in ipairs(g.slice().bookedLog) do
				T.eq(e.month, nil, tag .. ": an old booking still kept")
			end
		end
	end
end))

-- A game saved by a version that billed by the calendar month, loaded by
-- this one. That version's bills are played here by its own rule: the crew
-- and the table at the first look on or after the 8th of a calendar month;
-- form "read": also the table alone 1.5 months after the last read, one
-- column's totals (a6f7b6ee); form "years": the 0.9.x state. o: speed (from
-- the third month on; 1 before), at (the save's game time), unpaid (how
-- many of its last crew bills never came), pending (its last entries not
-- sent yet), now (the speed after the load). Returns the game, the game
-- time of the last crew bill and of the last 8th it would have billed on.
local function oldSave(new, o)
	local g = new({ year = 1953, phase = o.phase })
	local crew, snaps, tried = {}, {}, 0
	local function read(month, d)
		local total = {}
		for c, kinds in pairs(g.by) do
			for kind, cols in pairs(kinds) do
				local sum = 0
				for _, v in pairs(cols) do sum = sum + v end
				total[c .. "." .. kind] = sum
			end
		end
		tried = g.t
		snaps[#snaps + 1] = { month = month, year = d.year, day = d.day, at = g.t, total = total, index = #g.entries }
	end
	while g.t < o.at do
		if g.t >= 2 * MONTH_MS then g.setSpeed(o.speed or 1) end
		g.advance(math.min(o.at, g.t + LOOK_MS))
		local d = g.date()
		local month = d.year * 12 + d.month - 1
		if d.day >= 8 and (#crew == 0 or month ~= crew[#crew].month) then
			crew[#crew + 1] = { month = month, at = g.t }
			read(month, d)
			crew[#crew].snap = #snaps
		elseif o.form == "read" and g.t - tried >= 1.5 * MONTH_MS then
			read(month, d)
		end
	end
	local last = crew[#crew - (o.unpaid or 0)]
	-- without its last bills it read no table after the one kept either
	local k = (o.unpaid or 0) > 0 and last.snap or #snaps
	local snap, before = snaps[k], snaps[k - 1]
	local function spent(key) return (before.total[key] or 0) - (snap.total[key] or 0) end
	local entry = { key = "RAIL.track", amount = -5000 }
	local s = { bookedLog = {},
		last = { from = before.month, to = snap.month, track = spent("RAIL.track"), street = spent("ROAD.street"), signal = spent("RAIL.signal"),
			vehicle = spent("ROAD.vehicle"), vmaint = 0 } }
	if o.form == "read" then
		s.seq, s.crewMonth, s.triedAt = k, last.month, snap.at
		s.last.span = (snap.at - before.at) / MONTH_MS
		s.snap = { n = k, month = snap.month, year = snap.year, day = snap.day, at = snap.at, total = snap.total }
		entry.n = k
	else
		s.snap = { month = last.month, year = math.floor(last.month / 12), day = 8, at = last.at, read = true,
			ytd = { ["RAIL.track"] = { y1953 = -900000 } }, years = { y1953 = true }, vehicles = { RAIL = 3, ROAD = 4 }, signals = true }
		entry.month = last.month
	end
	if o.pending then
		s.pending = { { carrier = "RAIL", kind = "track", amount = -5000 } }
	else
		-- sent right after the table was read
		g.add("RAIL", "track", -5000, true)
		s.bookedLog[1] = entry
	end
	g.w.state.data = { f = { price_index = s }, v = { price_index = 1 } }
	if o.form == "read" then
		g.bills[1] = { p = { year = snap.year }, at = snap.at, t = snap.at, charges = {}, fixed = 0, months = 0, index = snap.index, month = snap.month, read = true }
	end
	g.reload()
	g.setSpeed(o.now)
	return g, last, crew[#crew].at
end

-- the bills that came after the load
local function newBills(g, o)
	local out = {}
	for i = o.form == "read" and 2 or 1, #g.bills do out[#out + 1] = g.bills[i] end
	return out
end

-- the crew of a save's first bills: the months each was for, at the wages
-- of the bill before it
local function checkCarried(g, o, last, tag)
	local month = last.month
	for i, b in ipairs(newBills(g, o)) do
		T.truthy(b.months >= 1, tag .. ": bill " .. i)
		T.eq(b.fixed, crewOf({ ROAD = 4, RAIL = 3 }, month, b.months), tag .. ": the crew of bill " .. i)
		month = b.month
	end
	check(g, tag, { carried = true, late = (o.unpaid or 0) > 0 })
	local s = g.slice()
	T.eq(s.triedAt, nil, tag)
	T.truthy(s.snap.total and not s.snap.ytd, tag)
end

T.test("a save of an older version at speed 1: a month of the game's clock between its last bill and the next, whatever the speed after", timed(function(new)
	local n = 0
	for _, form in ipairs({ "read", "years" }) do
		-- every second day over two months of saves
		for day = 0, 60, 2 do
			local o = { form = form, at = (5 + (day % 7)) * MONTH_MS + day * DAY_MS, pending = day % 4 == 0, now = ({ 0, 0.25, 0.5, 1, 2, 4 })[n % 6 + 1] }
			n = n + 1
			local tag = string.format("%s, day %d, speed %s", form, day, o.now)
			local g, last = oldSave(new, o)
			-- loads before the first bill: carried over once only
			for _ = 1, 4 do
				g.play(LOOK_MS)
				g.reload()
			end
			g.play(5 * MONTH_MS)
			local before = last.at
			for i, b in ipairs(newBills(g, o)) do
				local gap = (b.at - before) / MONTH_MS
				T.truthy(gap >= 0.9 and gap <= 1.1, tag .. ": bill " .. i .. " after " .. gap .. " months")
				T.eq(b.months, 1, tag)
				before = b.at
			end
			checkCarried(g, o, last, tag)
		end
	end
end))

T.test("a save of an older version at another speed: never more than a month at once, the insurance quiet", timed(function(new)
	for _, form in ipairs({ "read", "years" }) do
		for _, speed in ipairs({ 0, 0.25, 0.5, 2, 4 }) do
			for i = 0, 30 do
				local o = { form = form, speed = speed, at = (6 + i * 0.13) * MONTH_MS, now = i % 2 == 0 and 1 or speed, phase = (i * 7 % 60) * 1000 }
				local tag = string.format("%s, saved at speed %s, %s", form, speed, i)
				local g, last = oldSave(new, o)
				g.play(4 * MONTH_MS)
				for _, b in ipairs(newBills(g, o)) do T.eq(b.months, 1, tag) end
				checkCarried(g, o, last, tag)
			end
		end
	end
end))

T.test("a save of an older version with crew never billed: those months once, at most 12", timed(function(new)
	for _, form in ipairs({ "read", "years" }) do
		for _, unpaid in ipairs({ 1, 3, 20 }) do
			for day = 0, 30, 3 do
				local o = { form = form, unpaid = unpaid, at = 26 * MONTH_MS + day * DAY_MS, now = day % 2 == 0 and 1 or 4 }
				local tag = string.format("%s, %d unpaid, day %d", form, unpaid, day)
				local g, last, eighth = oldSave(new, o)
				g.play(5 * MONTH_MS)
				local list, sum = newBills(g, o), 0
				for i, b in ipairs(list) do
					sum = sum + b.months
					T.truthy(b.months <= 12, tag)
					if i > 2 then T.eq(b.months, 1, tag .. ": bill " .. i) end
				end
				-- the months unpaid and those gone by since the last 8th
				local since = (list[#list].at - eighth) / MONTH_MS
				local want = math.min(unpaid, 12) + math.floor(since + 0.5)
				T.truthy(sum == want or unpaid == 20 and sum == want - 1, tag .. ": months billed " .. sum .. ", " .. want .. " gone by")
				checkCarried(g, o, last, tag)
			end
		end
	end
end))
