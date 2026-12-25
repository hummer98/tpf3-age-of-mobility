-- The ledger snapshot price_index bills from (bill.lua has its shape),
-- read in the GUI: vanilla's finance window reads the same table there
-- (finances_table.tl, computeFinanceTable), while the finance util called
-- from a game script raised std::exception (calculateBalance, 2026-11-15).
-- Main thread only (gui.update), never from a react render or step.
-- transit_subsidy reads its snapshot with this module too (readTable,
-- date), and bill.lua's key / delta / rowCarrier: keep them for both.
--
-- The table is read as the company's whole time in one column. Its usual
-- columns are a default year of game time each, whatever the calendar
-- speed, and the header names the dates they fall on at that speed: "1953"
-- at speed 1, "1/53 - 6/53" or "1954 - 1955" once the speed was changed (in
-- game 2026-12-24). A column cannot be told by its year there, and does not
-- need to be: what a bill wants is the change since the table read before.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"

local M = {}

-- columns asked of the finance table: one holds everything (WIDE_YEARS);
-- were there more, all of them are summed
M.COLUMNS = 4
-- default years a column is wide: longer than any game, and in ms (1,000 x
-- 1,461,000) still inside 32 bits
M.WIDE_YEARS = 1000

-- The month key (year * 12 + month - 1), year and day of the month (1..,
-- nil when the date has none) of the game's date, nil when it cannot be
-- read.
function M.date()
	local now = engine.gameTime()
	if not now then return nil end
	local ok, d = pcall(api.engine.util.getCalendarDate, now)
	if not ok or d == nil then return nil end
	local okY, y, m = pcall(function() return tonumber(d.year), tonumber(d.month) end)
	if not okY or not y or not m then return nil end
	-- apart: a date without a day still has its month
	local okD, day = pcall(function() return tonumber(d.day) end)
	return y * 12 + m - 1, y, okD and day or nil
end

local function field(t, k)
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

-- the kind (bill.KINDS, or bill.INCOME for revenue) of a finance row key
-- unfolded to { type, maintenance, construction }, nil for the rows not
-- read
function M.kindOf(J, unfolded)
	local t, m, c = field(unfolded, 1), field(unfolded, 2), field(unfolded, 3)
	-- read for the log, never billed (bill.INCOME)
	if t ~= nil and t == J.Type.INCOME then return bill.INCOME end
	if t ~= J.Type.MAINTENANCE then return nil end
	if m == J.Maintenance.VEHICLE then return "vehicle" end
	if m == J.Maintenance.VEHICLE_MAINTENANCE then return "vmaint" end
	if m ~= J.Maintenance.INFRASTRUCTURE then return nil end
	if c == J.Construction.TRACK then return "track" end
	if c == J.Construction.STREET then return "street" end
	if bill.BILL_SIGNALS and c == J.Construction.SIGNAL then return "signal" end
	return nil
end

-- A carrier's rows as one string (every column of every row, in order),
-- to tell two carriers the table hands out the same rows for; nil when
-- there is nothing in them that is not 0 (two empty carriers are not
-- one). The values only, not the keys: whether a row key holds the
-- carrier is not known, and identical amounts in every row and column
-- are not two carriers' by chance.
local function signature(rows)
	local parts, any = {}, false
	for _, r in ipairs(rows) do
		local vals = {}
		for i = 1, engine.maxn(r.values) do
			local v = tonumber(r.values[i]) or 0
			if v ~= 0 then any = true end
			vals[#vals + 1] = tostring(v)
		end
		parts[#parts + 1] = table.concat(vals, ",")
	end
	if not any then return nil end
	table.sort(parts)
	return table.concat(parts, ";")
end

-- The finance rows, each summed since the company began: { [bill.key] =
-- value } (negative for costs), nil and the carriers whose rows are
-- another's ({ [carrier] = carrier }), or nil + why.
-- The alias: in game (aom-long-12m, 2026-11-16) the TRAM rows came back
-- equal to the ROAD rows, revenue included, to the unit three months
-- running. Read as two carriers, every amount in that row counted twice
-- and the mod's entries of one carrier, landing in the shared row, were
-- not taken out under the other: the nominal grew by the surcharge x
-- (index - 1) a month. A carrier whose journal value is an earlier one's,
-- or whose rows are an earlier carrier's to the unit, is read once, under
-- the earlier carrier.
function M.readTable()
	local J = api.type.JournalEntry
	local okY, yearMs = pcall(api.util.getDefaultYearDuration)
	yearMs = okY and tonumber(yearMs) or nil
	if not yearMs or yearMs <= 0 then return nil, "the year's length cannot be read" end
	local okC, config = pcall(function()
		local c = api.type.ChartConfig.new()
		c.interval = math.floor(yearMs) * M.WIDE_YEARS
		c.count = M.COLUMNS
		return c
	end)
	if not okC then return nil, "ChartConfig: " .. tostring(config) end
	local okF, fd = pcall(api.engine.util.finance.computeFinanceTable, api.engine.util.getPlayer(), config)
	if not okF or fd == nil then return nil, "computeFinanceTable: " .. tostring(fd) end
	-- nothing in it at all: not read, for taken as "nothing spent so far" the
	-- next table would hold the company's whole history as new
	local columns = engine.maxn(engine.vec(field(fd, "header")))
	if columns == 0 then return nil, "the finance table has no column" end
	local total = {}
	local alias = {}
	local byValue, bySig = {}, {}
	for _, carrier in ipairs(bill.CARRIERS) do
		local cj = field(J.Carrier, carrier)
		if cj ~= nil and byValue[cj] ~= nil then alias[carrier] = byValue[cj] end
		if cj ~= nil and not alias[carrier] then
			byValue[cj] = carrier
			-- rows first, the unfolding after: no calls back into the
			-- engine from inside its walk (CONTRIBUTING)
			local rows = {}
			local okW, err = pcall(function()
				fd:foreach_transport(function(key, values) rows[#rows + 1] = { key = key, values = engine.vec(values) } end, cj)
			end)
			if not okW then return nil, "foreach_transport " .. carrier .. ": " .. tostring(err) end
			local sig = signature(rows)
			if sig ~= nil and bySig[sig] ~= nil then
				alias[carrier] = bySig[sig]
				rows = {}
			elseif sig ~= nil then
				bySig[sig] = carrier
			end
			for _, r in ipairs(rows) do
				local okU, unfolded = pcall(function() return fd:unfoldKey(r.key) end)
				local kind = okU and M.kindOf(J, unfolded) or nil
				if kind then
					local k = bill.key(carrier, kind)
					-- a kind may come in more than one row: summed
					local sum = total[k] or 0
					for i = 1, columns do sum = sum + (tonumber(r.values[i]) or 0) end
					total[k] = sum
				end
			end
		end
	end
	return total, nil, alias
end

-- the carrier's name (bill.CARRIERS) of an api.type.enum.Carrier value
local function carrierName(v)
	local E = api.type.enum and api.type.enum.Carrier
	if E == nil or v == nil then return nil end
	for _, name in ipairs(bill.CARRIERS) do
		if field(E, name) == v then return name end
	end
	return nil
end

-- { [carrier] = count } of the transport vehicles (a train is one vehicle
-- however long). All of them, also stopped ones or ones in a depot: the
-- decision does not say, either works, kept so for now.
function M.vehicles()
	local out = {}
	local ok, list = pcall(engine.entitiesWith, api.type.ComponentType.TRANSPORT_VEHICLE)
	if not ok then return out end
	for _, v in ipairs(list) do
		local tv = engine.getComp(v, api.type.ComponentType.TRANSPORT_VEHICLE)
		local name = tv and carrierName(field(tv, "carrier")) or nil
		if name then out[name] = (out[name] or 0) + 1 end
	end
	return out
end

-- The snapshot of month (with its year; day: the day of the month it was
-- read on), number n, plus why the table was not read (nil when it was).
-- at: the GUI's game time, compared with the times of other snapshots only
-- (never with the game script's clock).
function M.snapshot(n, month, year, day)
	local total, why, alias = M.readTable()
	return { n = n, month = month, year = year, day = day, at = engine.gameTime(), read = total ~= nil, total = total or {},
		alias = alias, vehicles = M.vehicles() }, why
end

return M
