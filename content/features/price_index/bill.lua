-- The monthly bill of price_index, as plain arithmetic on two ledger
-- snapshots (no engine calls, so the tests run it as it runs in game).
--
-- A snapshot (made by the GUI, ledger.lua) holds, per carrier and kind,
-- vanilla's finance table values of the current calendar year and the one
-- before (year to date, negative for costs), the vehicle count per carrier,
-- and its month (year * 12 + month - 1) and year.
--   { month = 22811, year = 1900, read = true,
--     ytd = { ["RAIL.track"] = { y1900 = -1200, y1899 = -9000 }, ... },
--     vehicles = { RAIL = 3, ROAD = 10 } }
-- kinds: track and street (upkeep of tracks / roads: vanilla has no year
-- factor on them, unlike buildings), vehicle (vehicle running costs: read,
-- not surcharged, M.BILL_RUNNING), vmaint (vehicle maintenance, its own
-- row in vanilla's finance window; read, not surcharged, M.BILL_VMAINT).
-- years: the year columns the GUI found in the table ({ y1900 = true }),
-- at: the game time it read the table.
-- alias: { [carrier] = carrier } for a carrier whose rows the table hands
-- out as another's (ledger.readTable: in game the TRAM rows came back as
-- the ROAD rows to the unit, 2026-11-16); its rows are not in ytd, they
-- are read once under the other.
-- What a key spent between two snapshots is the change of its year-to-date
-- values over the years from the older snapshot's year on (a year change
-- in between adds the new year's column; in early January the table may
-- not have that column yet, and then December's rest comes from the old
-- year's column alone). The mod's own bookings land in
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
-- written x P its row moved x P as well (aom-ops-ship-large-4, master
-- 5a7e0f7 against 7c317f1: each half-month booking 17,910 -> 67,410 =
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
-- a gap longer than this between two snapshots (months) is billed as this
-- many months of the fixed cost: a save played on without the GUI sending
-- (or with the feature off and its data kept) must not get years at once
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

-- The mod's bookings that are in a snapshot's table ({ [key] = sum }) and
-- those that are not yet (kept for the next one). An entry carries the
-- month of the snapshot billed against when it was sent (month): it went
-- out after that snapshot's table was read and, the next snapshot being
-- read only in a later month, before that one's. The month, not a game
-- time: the GUI's clock and the game script's are not compared (the
-- snapshot's time is the GUI's, a booking's the game script's), and an
-- entry sent late (a build held it) is tagged with the snapshot of its
-- sending, not of its bill. An entry without a month (an older version's)
-- counts as in the table.
function M.splitBooked(log, month)
	local inTable, later = {}, {}
	month = num(month)
	for _, e in ipairs(type(log) == "table" and log or {}) do
		local m = num(e.month)
		if month and m and m >= month then
			later[#later + 1] = e
		elseif type(e.key) == "string" then
			inTable[e.key] = (inTable[e.key] or 0) + (num(e.amount) or 0)
		end
	end
	return inTable, later
end

function M.yearKey(y)
	return "y" .. tostring(math.floor(y))
end

local function round(x)
	if x >= 0 then return math.floor(x + 0.5) end
	return -math.floor(-x + 0.5)
end
M.round = round

-- The change of one key's year-to-date values from prev to now (negative:
-- spent), over the years from prevYear on.
function M.delta(prevYtd, nowYtd, prevYear)
	prevYtd = type(prevYtd) == "table" and prevYtd or {}
	nowYtd = type(nowYtd) == "table" and nowYtd or {}
	local d = 0
	for k, v in pairs(nowYtd) do
		local y = type(k) == "string" and tonumber(k:match("^y(%d+)$")) or nil
		local n = num(v)
		if y and n and prevYear and y >= prevYear then
			d = d + n - (num(prevYtd[k]) or 0)
		end
	end
	return d
end

-- The bill for the time between prev and now.
--   booked     { [key] = amount } the mod booked since prev (negative)
--   priceIndex, wageIndex   the indices of the billed time (prev's year)
--   fixedYear  the fixed cost per vehicle and year in base-year money
-- Returns { charges = { { carrier, kind, amount } ... } (amount negative:
-- a cost), nominal = { [kind] = positive amount }, takenOut = { [kind] =
-- the mod's own bookings taken out of the rows, positive }, surcharge = total
-- (positive), fixed = total (positive), vehicles = count, months, income =
-- { total = n, [carrier] = n, noBase = true when the older snapshot had
-- no revenue rows } (positive: revenue; nil when a table was not read) }
-- or nil
-- when there is nothing to bill against (no prev, the same month, time
-- going back).
function M.compute(prev, now, booked, priceIndex, wageIndex, fixedYear)
	if type(prev) ~= "table" or type(now) ~= "table" then return nil end
	local pm, nm = num(prev.month), num(now.month)
	if not pm or not nm or nm <= pm then return nil end
	local months = math.min(nm - pm, M.MAX_MONTHS)
	booked = type(booked) == "table" and booked or {}
	-- an aliased carrier's entries are in the other's row (they were sent
	-- under it, or, from an older version, under their own carrier into
	-- the merged row): taken out there
	local alias = type(now.alias) == "table" and now.alias or {}
	-- a carrier read as another's in the older snapshot but as its own now
	-- has no base of its own: its year to date would show as one month
	-- (as with the signals' and the revenue's first month), so this month
	-- is its base only
	local noBase = {}
	if type(prev.alias) == "table" then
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
	local out = { charges = {}, nominal = {}, takenOut = {}, surcharge = 0, fixed = 0, vehicles = 0, months = months }
	-- a year change with the old year's column missing from the new table:
	-- what was spent between the older snapshot and the year's end is lost
	-- (told in the log)
	local py = num(prev.year)
	if py and num(now.year) and num(now.year) > py and type(now.years) == "table" and not now.years[M.yearKey(py)] then
		out.lostYear = py
	end
	for _, kind in ipairs(M.KINDS) do out.nominal[kind], out.takenOut[kind] = 0, 0 end
	-- upkeep and running costs: only when both tables were read
	if prev.read and now.read then
		local pYtd = type(prev.ytd) == "table" and prev.ytd or {}
		local nYtd = type(now.ytd) == "table" and now.ytd or {}
		-- the first bill after signals were switched in: the older
		-- snapshot has no signal rows, and the year to date would show as
		-- one month (as with the revenue); that month is the base only
		local skip = {}
		if prev.signals ~= true then
			skip.signal = true
			out.signalNoBase = M.BILL_SIGNALS or nil
		end
		for _, carrier in ipairs(M.CARRIERS) do
			for _, kind in ipairs(M.KINDS) do
				local k = M.key(carrier, kind)
				-- an aliased carrier's rows are read under the other
				if not skip[kind] and not alias[carrier] and not noBase[carrier] then
					local spent = M.delta(pYtd[k], nYtd[k], num(prev.year))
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
	-- what came in over the same time (nil: a table not read)
	if prev.read and now.read then
		local pYtd = type(prev.ytd) == "table" and prev.ytd or {}
		local nYtd = type(now.ytd) == "table" and now.ytd or {}
		out.income = { total = 0 }
		-- a snapshot saved before the revenue was read (the first bill
		-- after the update) has no revenue rows: the whole year to date
		-- would show as one month, so the month is told to have no base
		local base = false
		for k in pairs(pYtd) do
			if type(k) == "string" and k:sub(-#M.INCOME - 1) == "." .. M.INCOME then base = true break end
		end
		if not base then out.income.noBase = true end
		for _, carrier in ipairs(M.CARRIERS) do
			local k = M.key(carrier, M.INCOME)
			if alias[carrier] or noBase[carrier] then k = nil end
			local v = k and M.delta(pYtd[k], nYtd[k], num(prev.year)) or 0
			if v ~= 0 then
				out.income[carrier] = v
				out.income.total = out.income.total + v
			end
		end
	end
	-- the crew: per vehicle, whatever its size (D-20261116-08)
	local perMonth = (num(fixedYear) or 0) / 12 * wageIndex
	local vehicles = type(now.vehicles) == "table" and now.vehicles or {}
	for _, carrier in ipairs(M.CARRIERS) do
		local n = num(vehicles[carrier]) or 0
		if n > 0 then
			out.vehicles = out.vehicles + n
			local fee = round(n * perMonth * months)
			if fee > 0 then
				-- in the row it is read from, so that next month takes it out
				out.charges[#out.charges + 1] = { carrier = M.rowCarrier(alias, carrier), kind = "vehicle", amount = -fee, fixed = true }
				out.fixed = out.fixed + fee
			end
		end
	end
	return out
end

-- The insurance against a bill feeding on itself (2026-11-16: the
-- nominal grew x7.8 a month, the surcharge with it, -0.79 to -7.4 bn in
-- three months): the kinds whose nominal a month is JUMP_FACTOR times the
-- last bill's or more. The last bill counts only when it was a whole one
-- (not the first after a starting point taken mid-month, not one with a
-- year's rest lost) and its amount was at least JUMP_MIN a month, so a
-- start from nearly nothing is not held. last: the state's last bill
-- ({ from, to, partial, [kind] = nominal }). Returns a list of
-- { kind, before, now } (amounts a month), empty when nothing jumped.
M.JUMP_FACTOR = 3
M.JUMP_MIN = 20000
function M.jumps(last, res)
	local out = {}
	if type(last) ~= "table" or type(res) ~= "table" or last.partial then return out end
	local lm = (num(last.to) or 0) - (num(last.from) or 0)
	local nm = num(res.months) or 0
	if lm <= 0 or nm <= 0 then return out end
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
-- For the log only, nothing is held.
M.UNEVEN_FACTOR = 1.25
M.UNEVEN_MIN = 1000
function M.uneven(last, res)
	if type(last) ~= "table" or type(res) ~= "table" or last.partial then return nil end
	local lm = (num(last.to) or 0) - (num(last.from) or 0)
	local nm = num(res.months) or 0
	if lm <= 0 or nm <= 0 then return nil end
	local before = ((num(last.track) or 0) + (num(last.street) or 0)) / lm
	if before < M.UNEVEN_MIN then return nil end
	local n = type(res.nominal) == "table" and res.nominal or {}
	local r = ((num(n.track) or 0) + (num(n.street) or 0)) / nm / before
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
