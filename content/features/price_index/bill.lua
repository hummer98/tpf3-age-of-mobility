-- The bill of price_index, as plain arithmetic on two ledger snapshots (no
-- engine calls, so the tests run it as it runs in game).
--
-- A snapshot (made by the GUI, ledger.lua) holds, per carrier and kind,
-- the values of vanilla's finance table summed since the company began
-- (negative for costs), the vehicle count per carrier, the game time it was
-- read at, its month (year * 12 + month - 1) and year, and its number (one
-- more than the snapshot before).
--   { n = 12, at = 5629000, month = 22811, year = 1900, read = true,
--     total = { ["RAIL.track"] = -9000, ... },
--     vehicles = { RAIL = 3, ROAD = 10 } }
-- kinds: track and street (upkeep of tracks / roads: vanilla has no year
-- factor on them, unlike buildings), vehicle (vehicle running costs: read,
-- not surcharged, M.BILL_RUNNING), vmaint (vehicle maintenance, its own
-- row in vanilla's finance window; read, not surcharged, M.BILL_VMAINT).
-- alias: { [carrier] = carrier } for a carrier whose rows the table hands
-- out as another's (ledger.readTable: in game the TRAM rows came back as
-- the ROAD rows to the unit, 2026-11-16); its rows are not in total, they
-- are read once under the other.
-- What a key spent between two snapshots is the change of its total. The
-- mod's own bookings land in
-- the same rows (that is the point: the finance window shows them there),
-- so what was booked since the older snapshot is taken out again; the rest
-- is vanilla's nominal amount.
local M = {}

-- signal upkeep (MAINTENANCE / INFRASTRUCTURE / SIGNAL): billed like the
-- tracks they stand on (D-20261116-55); vanilla gives signals no year
-- factor either. A switch for the tests and for taking it out again.
M.BILL_SIGNALS = true
-- vehicle running costs (MAINTENANCE / VEHICLE): not surcharged
-- (D-20261124-05). Their index is written into the models' runningCosts
-- instead (catalogue_price.lua, kind running), so the shop and the vehicle
-- window show what is paid; the row then holds nominal x index already,
-- and a surcharge on it would put the index on twice (P x P). The row is
-- still read: its amount goes to the log and the telemetry, and the crew
-- is booked into it (taken out again next month as before). Only a switch
-- for the tests: on together with the running kind, it bills twice.
M.BILL_RUNNING = false
-- vehicle maintenance (MAINTENANCE / VEHICLE_MAINTENANCE): not surcharged
-- either. Vanilla works it out from the running costs: with runningCosts
-- written x P its row moved x P as well (aom-ops-ship-large-4, two
-- AoM builds compared: each half-month booking 17,910 -> 67,410 =
-- x 3.764 at P 3.763, in game 2026-11-24), so a surcharge on it put the
-- index on twice. Read as before (log, telemetry, transit_subsidy reads
-- the rows itself). A switch for the tests and for taking it back.
M.BILL_VMAINT = false
M.KINDS = { "track", "street", "vehicle", "vmaint" }
if M.BILL_SIGNALS then M.KINDS[#M.KINDS + 1] = "signal" end

-- Whether a kind's nominal gets nominal x (index - 1) billed.
function M.surcharged(kind)
	if kind == "vehicle" then return M.BILL_RUNNING == true end
	if kind == "vmaint" then return M.BILL_VMAINT == true end
	return true
end
M.CARRIERS = { "ROAD", "RAIL", "TRAM", "WATER", "AIR", "OTHER" }
-- vanilla's revenue rows (INCOME), read for the log only (the surcharge
-- and the crew against what comes in; decision 2026-11-16:
-- measure first) and never billed. The finance table has one revenue row per
-- carrier and no passenger / cargo split (finances_util.getKeyLabel:
-- "Revenue"; the mechanics probe's table dump, 2026-11-16).
M.INCOME = "income"
-- the crew only: a gap longer than this between two crew bills (months of
-- the game's clock) is billed as this many months, for a save played on without the
-- GUI sending (or with the feature off and its data kept) must not get
-- years of crew at once. The surcharge has no such limit: it is worked out
-- from the change of the table's totals, so whatever was not read for a
-- long time comes in the next bill, all of it
M.MAX_MONTHS = 12

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

function M.key(carrier, kind)
	return tostring(carrier) .. "." .. tostring(kind)
end

-- The carrier whose row a carrier's entries land in and are read from
-- (itself unless the snapshot says the table merges it into another).
function M.rowCarrier(alias, carrier)
	local a = type(alias) == "table" and alias[carrier] or nil
	return type(a) == "string" and a or carrier
end

-- The mod's bookings that are in the table of snapshot n ({ [key] = sum })
-- and those that are not yet (kept for the next one). An entry carries the
-- number of the last snapshot taken when it was sent (n): it went out after
-- that table was read, and the next one is read only once every entry of a
-- bill is out. The number, not a game time (the GUI's clock and the game
-- script's are not compared) and not the month (a month can hold more than
-- one snapshot). An entry without a number (an older version's, tagged with
-- a month) counts as in the table.
function M.splitBooked(log, n)
	local inTable, later = {}, {}
	n = num(n)
	for _, e in ipairs(type(log) == "table" and log or {}) do
		local sent = num(e.n)
		if n and sent and sent >= n then
			later[#later + 1] = e
		elseif type(e.key) == "string" then
			inTable[e.key] = (inTable[e.key] or 0) + (num(e.amount) or 0)
		end
	end
	return inTable, later
end

local function round(x)
	if x >= 0 then return math.floor(x + 0.5) end
	return -math.floor(-x + 0.5)
end
M.round = round

-- The change of one key's total from prev to now (negative: spent). A key
-- missing from a table read had nothing in it.
function M.delta(prevTotal, nowTotal, key)
	local a = type(prevTotal) == "table" and num(prevTotal[key]) or 0
	local b = type(nowTotal) == "table" and num(nowTotal[key]) or 0
	return b - a
end

-- The bill for the time between prev and now.
--   prev       the last snapshot whose table was read, nil when there is
--              none (no surcharge then)
--   booked     { [key] = amount } the mod booked since prev (negative)
--   priceIndex the price index of the billed time (prev's year)
--   wageIndex  the wage index of the year at the crew bill before
--   fixedYear  the fixed cost per vehicle and year in base-year money
--   crewFactor function(carrier) -> the crew's factor for that carrier
--              (core/price_index.lua crewFactor, handed in so this file
--              requires nothing); nil: 1 for every carrier
--   months     the months of crew to bill
-- Returns { charges = { { carrier, kind, amount } ... } (amount negative:
-- a cost), nominal = { [kind] = positive amount }, takenOut = { [kind] =
-- the mod's own bookings taken out of the rows, positive }, read = both
-- tables were there, surcharge = total
-- (positive), fixed = total (positive), vehicles = count, fixedBy /
-- vehiclesBy = { [carrier] = crew billed / count } (carriers with a
-- vehicle only), months, income = { total = n, [carrier] = n } (positive:
-- revenue; nil without both tables) }.
function M.compute(prev, now, booked, priceIndex, wageIndex, fixedYear, crewFactor, months)
	months = math.max(0, math.min(num(months) or 0, M.MAX_MONTHS))
	local read = type(prev) == "table" and now.read == true
	booked = type(booked) == "table" and booked or {}
	-- an aliased carrier's entries are in the other's row (they were sent
	-- under it, or, from an older version, under their own carrier into
	-- the merged row): taken out there
	local alias = type(now.alias) == "table" and now.alias or {}
	-- a carrier read as another's in the older snapshot but as its own now
	-- has no base of its own: its whole total would show as one month, so
	-- this snapshot is its base only
	local noBase = {}
	if read and type(prev.alias) == "table" then
		for c in pairs(prev.alias) do
			if not alias[c] then noBase[c] = true end
		end
	end
	if next(alias) ~= nil then
		local folded = {}
		for k, v in pairs(booked) do
			local c, kind = tostring(k):match("^([^.]+)%.(.+)$")
			local key = c and M.key(M.rowCarrier(alias, c), kind) or k
			folded[key] = (folded[key] or 0) + (num(v) or 0)
		end
		booked = folded
	end
	priceIndex = num(priceIndex) or 1
	wageIndex = num(wageIndex) or 1
	local out = { charges = {}, nominal = {}, takenOut = {}, read = read, surcharge = 0, fixed = 0, vehicles = 0, months = months }
	for _, kind in ipairs(M.KINDS) do out.nominal[kind], out.takenOut[kind] = 0, 0 end
	-- upkeep and running costs: only with both tables
	if read then
		for _, carrier in ipairs(M.CARRIERS) do
			for _, kind in ipairs(M.KINDS) do
				local k = M.key(carrier, kind)
				-- an aliased carrier's rows are read under the other
				if not alias[carrier] and not noBase[carrier] then
					local spent = M.delta(prev.total, now.total, k)
					local own = num(booked[k]) or 0
					out.takenOut[kind] = out.takenOut[kind] - own
					local vanilla = spent - own
					-- a refund (bulldozing) or a row the bookings did not reach
					-- is not a cost to scale
					local nominal = vanilla < 0 and -vanilla or 0
					out.nominal[kind] = out.nominal[kind] + nominal
					local extra = M.surcharged(kind) and round(nominal * (priceIndex - 1)) or 0
					if extra > 0 then
						out.charges[#out.charges + 1] = { carrier = carrier, kind = kind, amount = -extra }
						out.surcharge = out.surcharge + extra
					end
				end
			end
		end
	end
	-- what came in over the same time
	if read then
		out.income = { total = 0 }
		for _, carrier in ipairs(M.CARRIERS) do
			local k = M.key(carrier, M.INCOME)
			local v = (alias[carrier] or noBase[carrier]) and 0 or M.delta(prev.total, now.total, k)
			if v ~= 0 then
				out.income[carrier] = v
				out.income.total = out.income.total + v
			end
		end
	end
	-- the crew: per vehicle, whatever its size (D-20261116-08), x the
	-- carrier's factor (D-20261216-17: buses and trucks x0.4, trams x0.7).
	-- Rounded once per carrier, as before, so a carrier at x1 bills to the
	-- unit what it billed before the factor came in
	local perMonth = (num(fixedYear) or 0) / 12 * wageIndex
	local vehicles = type(now.vehicles) == "table" and now.vehicles or {}
	out.fixedBy, out.vehiclesBy = {}, {}
	for _, carrier in ipairs(M.CARRIERS) do
		local n = num(vehicles[carrier]) or 0
		if n > 0 then
			out.vehicles = out.vehicles + n
			out.vehiclesBy[carrier] = n
			local f = type(crewFactor) == "function" and num(crewFactor(carrier)) or 1
			local fee = round(n * perMonth * f * months)
			out.fixedBy[carrier] = fee > 0 and fee or 0
			if fee > 0 then
				-- in the row it is read from, so that the next bill takes it out
				out.charges[#out.charges + 1] = { carrier = M.rowCarrier(alias, carrier), kind = "vehicle", amount = -fee, fixed = true }
				out.fixed = out.fixed + fee
			end
		end
	end
	return out
end

-- A month of the game's clock, a twelfth of getDefaultYearDuration's
-- 1,461,000 ms (in game), for when that cannot be read: the crew is billed
-- all the same. A day is a 30.4375th of it at every calendar speed.
M.MONTH_MS = 121750
M.MONTH_DAYS = 365.25 / 12
-- days of a month gone before it is billed: the bookings at a month's start
-- are in the table by then (price_index.lua's top)
M.READ_DAYS = 7

-- The last month of the game's clock that can be billed at game time `at`
-- (months counted from 0 at game time 0).
function M.dueMonth(at, monthMs)
	return math.floor((at - monthMs * M.READ_DAYS / M.MONTH_DAYS) / monthMs)
end

-- An older version's crew month as one of the game's clock. It billed by
-- the calendar, on the 8th of a month or the first look after. crewMonth:
-- the calendar month it billed up to; at, month, day: the game time and
-- date now (day nil: the date has none). The month due nearest to the last
-- 8th, less the months whose 8th went by without a bill (normally none).
-- The nearest, not the last one: the 8th falls up to three days before or
-- after the game clock's 7 days at speed 1, and a bill would come twice
-- or be a month late.
function M.carryOver(crewMonth, at, month, day, monthMs)
	local since = 0
	if day then since = day >= 8 and day - 8 or day - 8 + M.MONTH_DAYS end
	local unpaid = month - crewMonth - ((day and day < 8) and 1 or 0)
	unpaid = math.max(0, math.min(unpaid, M.MAX_MONTHS))
	return M.dueMonth(at - since * monthMs / M.MONTH_DAYS + monthMs / 2, monthMs) - unpaid
end

-- The months of game time between two snapshots, 1 when the times cannot be
-- read.
function M.span(prevAt, nowAt, monthMs)
	local a, b, ms = num(prevAt), num(nowAt), num(monthMs)
	if not a or not b or not ms or ms <= 0 then return 1 end
	return (b - a) / ms
end

-- The months a bill's amounts are shared out over: at least one, for
-- vanilla books the upkeep 15 days at a time, and a shorter time may
-- hold a whole one of these. Not rounded: 1.0 to 1.5 months may hold three,
-- which taken as one month would be x3 the bill of a single one,
-- and a right bill would be held (what is held is never billed).
local function share(span)
	return math.max(1, num(span) or 1)
end

-- the span of the state's last bill (an older version's has only its
-- calendar months)
local function lastSpan(last)
	return num(last.span) or (num(last.to) or 0) - (num(last.from) or 0)
end

-- The insurance against a bill feeding on itself (2026-11-16: the
-- nominal grew x7.8 a month, the surcharge with it, -0.79 to -7.4 bn in
-- three months): the kinds whose nominal a month is JUMP_FACTOR times the
-- last bill's or more. The last bill counts only when it was a whole one
-- (not the first after a starting point taken mid-month, not one without a
-- table read) and its amount was at least JUMP_MIN a month, so a
-- start from nearly nothing is not held. last: the state's last bill
-- ({ span, partial, [kind] = nominal }); span: this bill's (M.span).
-- Returns a list of { kind, before, now } (amounts a month), empty when
-- nothing jumped.
M.JUMP_FACTOR = 3
M.JUMP_MIN = 20000
function M.jumps(last, res, span)
	local out = {}
	if type(last) ~= "table" or type(res) ~= "table" or last.partial then return out end
	local lm, nm = share(lastSpan(last)), share(span)
	for _, kind in ipairs(M.KINDS) do
		-- a kind without a surcharge has nothing to hold, and no bill of ours
		-- can feed it
		if M.surcharged(kind) then
			local before = (num(last[kind]) or 0) / lm
			local now = (num(res.nominal and res.nominal[kind]) or 0) / nm
			if before >= M.JUMP_MIN and now >= M.JUMP_FACTOR * before then
				out[#out + 1] = { kind = kind, before = before, now = now }
			end
		end
	end
	return out
end

-- The check on a bill's time (2026-11-16, aom-long-12m: tracks and roads
-- came out at 0.5, 1, 1.5 and 0.5 months' upkeep, the table read before
-- the month's first bookings in some months and after them in others):
-- the upkeep of tracks and roads, steady from month to month unless the
-- network changes, against the last whole bill. Returns the ratio (a
-- month now / a month then) when it is off by more than UNEVEN_FACTOR
-- either way and the last bill had at least UNEVEN_MIN a month, else nil.
-- span: as in M.jumps. For the log only, nothing is held.
M.UNEVEN_FACTOR = 1.25
M.UNEVEN_MIN = 1000
-- months of game time under which a bill is not compared: it may hold none
-- of vanilla's bookings
M.UNEVEN_SPAN = 0.75
function M.uneven(last, res, span)
	if type(last) ~= "table" or type(res) ~= "table" or last.partial then return nil end
	if (num(span) or 1) < M.UNEVEN_SPAN or lastSpan(last) < M.UNEVEN_SPAN then return nil end
	local before = ((num(last.track) or 0) + (num(last.street) or 0)) / share(lastSpan(last))
	if before < M.UNEVEN_MIN then return nil end
	local n = type(res.nominal) == "table" and res.nominal or {}
	local r = ((num(n.track) or 0) + (num(n.street) or 0)) / share(span) / before
	if r > M.UNEVEN_FACTOR or r < 1 / M.UNEVEN_FACTOR then return r end
	return nil
end

-- A build's surcharge (price_index.lua, 5.): its kinds in the pending
-- list, booked in CONSTRUCTION / STREET or TRACK
M.BUILD_STREET = "build_street"
M.BUILD_TRACK = "build_track"

local function field(o, k)
	if o == nil then return nil end
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

local function count(list)
	if list == nil then return 0 end
	local ok, n = pcall(function() return #list end)
	return ok and tonumber(n) or 0
end

-- the street proposal's added segments (the field's name as Public Roads
-- 6460963 tries them)
local SEGMENT_FIELDS = { "addedSegments", "segmentsToAdd", "edgesToAdd", "addedEdges" }

-- What a build adds: nil + why for a build that gets no surcharge, else
-- the kind (M.BUILD_TRACK when any added segment is a track, M.BUILD_STREET
-- otherwise). Only builds of streets and tracks (with their bridges,
-- tunnels, crossings, signals and terrain): a build that adds or removes a
-- construction (a station, a depot, an industry) is priced by the year
-- table already (2.), and its cost cannot be split from the rest, so the
-- whole build stays as vanilla charged it.
function M.buildKind(param)
	local proposal = field(param, 1)
	if proposal == nil then return nil, "no proposal" end
	if count(field(proposal, "toAdd")) > 0 or count(field(proposal, "toRemove")) > 0 then
		return nil, "constructions in the build (the year table prices them)"
	end
	local sp = field(proposal, "proposal")
	local segs
	for _, k in ipairs(SEGMENT_FIELDS) do
		segs = field(sp, k)
		if segs ~= nil then break end
	end
	local n = count(segs)
	if n == 0 then return nil, "no segment added" end
	for i = 1, n do
		local seg = field(segs, i)
		local te = field(seg, "trackEdge")
		local tt = tonumber(field(te, "trackType"))
		-- TF3's SegmentAndEntity has type (1: track); Public Roads tells a
		-- track by comp.roadType; trackEdge is TPF2's: any of them
		local rt = field(field(seg, "comp"), "roadType")
		if tonumber(field(seg, "type")) == 1 or (tt ~= nil and tt >= 0)
			or (rt ~= nil and tostring(rt):upper():find("TRACK", 1, true)) then return M.BUILD_TRACK end
	end
	return M.BUILD_STREET
end


return M
