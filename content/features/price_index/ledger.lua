-- The ledger snapshot price_index bills from (bill.lua has its shape),
-- read in the GUI: vanilla's finance window reads the same table there
-- (finances_table.tl, computeFinanceTable), while the finance util called
-- from a game script raised std::exception (calculateBalance, 2026-11-15).
-- Main thread only (gui.update), never from a react render or step.
-- transit_subsidy reads its snapshot with this module too (readTable,
-- date), and bill.lua's key / delta / rowCarrier: keep them for both.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"

local M = {}

-- columns asked of the finance table: this year and the one before are
-- enough (a snapshot a month), two more cost nothing and help when the
-- order of the columns is not the expected one
M.COLUMNS = 4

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

-- the column of each year in the table's header ({ [year] = column }); a
-- header cell counts for a year when its text holds that year's digits
function M.columns(header, years)
	local out = {}
	local cells = engine.vec(header)
	for i = 1, engine.maxn(cells) do
		local s = cells[i] ~= nil and tostring(cells[i]) or ""
		for _, y in ipairs(years) do
			if out[y] == nil and s:find(tostring(y), 1, true) then out[y] = i end
		end
	end
	return out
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

-- The finance rows: { [bill.key] = { [yearKey] = value } }, the year
-- columns found ({ [yearKey] = true }) and the carriers whose rows are
-- another's ({ [carrier] = carrier }), or nil + why.
-- The alias: in game (aom-long-12m, 2026-11-16) the TRAM rows came back
-- equal to the ROAD rows, revenue included, to the unit three months
-- running. Read as two carriers, every amount in that row counted twice
-- and the mod's entries of one carrier, landing in the shared row, were
-- not taken out under the other: the nominal grew by the surcharge x
-- (index - 1) a month. A carrier whose journal value is an earlier one's,
-- or whose rows are an earlier carrier's to the unit, is read once, under
-- the earlier carrier.
function M.readTable(year, month)
	local J = api.type.JournalEntry
	local okC, config = pcall(function()
		local c = api.type.ChartConfig.new()
		c.count = M.COLUMNS
		return c
	end)
	if not okC then return nil, "ChartConfig: " .. tostring(config) end
	local okF, fd = pcall(api.engine.util.finance.computeFinanceTable, api.engine.util.getPlayer(), config)
	if not okF or fd == nil then return nil, "computeFinanceTable: " .. tostring(fd) end
	local years = { year, year - 1 }
	local cols = M.columns(field(fd, "header"), years)
	-- At the first look of a January the table has no column for the new
	-- year yet ("2043 | 2044 | 2045 | 2046" in 2047, in game 2026-11-16;
	-- the column comes with the year's first booking, the mod's own
	-- included): read it all the same. The old year's column holds
	-- December's rest, which bill.delta takes from it, and the new year's
	-- spending starts from nothing when its column comes. In January only:
	-- later in the year a snapshot without the year would count the year
	-- to date again next month, so there the table stays unread and the
	-- old base is kept.
	local january = month ~= nil and math.floor(month) % 12 == 0
	if cols[year] == nil and not (january and cols[year - 1] ~= nil) then
		local cells = {}
		for _, c in ipairs(engine.vec(field(fd, "header"))) do cells[#cells + 1] = tostring(c) end
		return nil, "no column for " .. tostring(year) .. " in the header (" .. table.concat(cells, " | ") .. ")"
	end
	local found = {}
	for _, y in ipairs(years) do if cols[y] then found[bill.yearKey(y)] = true end end
	local ytd = {}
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
					ytd[k] = ytd[k] or {}
					for _, y in ipairs(years) do
						local v = cols[y] and tonumber(r.values[cols[y]]) or nil
						-- a kind may come in more than one row: summed
						if v then ytd[k][bill.yearKey(y)] = (ytd[k][bill.yearKey(y)] or 0) + v end
					end
				end
			end
		end
	end
	return ytd, found, alias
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
-- read on, for the log), plus why the table was not read (nil when it was).
function M.snapshot(month, year, day)
	local ytd, found, alias = M.readTable(year, month)
	local why = ytd == nil and found or nil
	-- signals: whether the signal rows are in ytd (bill.compute does not
	-- take a missing row for nothing spent). at: the GUI's game time, for
	-- the log only (the game script never compares it with its own clock)
	return { month = month, year = year, day = day, at = engine.gameTime(), read = ytd ~= nil, ytd = ytd or {},
		years = ytd ~= nil and found or {}, alias = ytd ~= nil and alias or nil, vehicles = M.vehicles(),
		signals = bill.BILL_SIGNALS }, why
end

return M
