-- The statistics tab's reader (D-20261215-11): the game values its card
-- and tables are made of (aom_window/stats.lua makes them), read in the GUI.
-- Main thread only (gui.update, gui.handleEvent, or the remote probe's
-- read-only eval), never from a react render or step: as the finance
-- table in price_index/ledger.lua and the towns in aom_window/live.lua.
--
-- When (the plan's decision 2): nothing is read while the tab is closed.
-- While it is open, the finance table (13 month columns) and the vehicles
-- are read when it opens and once each time the month column moves on;
-- the lines are read again at the same times, M.LINES_PER_FRAME lines a
-- frame (a big map has 200 lines and more, each three calculateBalance),
-- and table 3 shows "pending" until all are in. The finance table that
-- reaches back over the 12 months before (25 columns) is read in a frame of
-- its own after the lines and kept until the month column moves on: those
-- months do not change, and no frame carries both reads. Whether the tab is open is
-- told from outside (M.setOpen: the window's screen, stage 3).
--
-- Each engine call is in a pcall: a value that cannot be read is left out
-- (0 or nil), the others still come.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"

local M = {}

-- lines read per frame while a pass runs (the plan: 15; E5 measures it)
M.LINES_PER_FRAME = 15
-- one line when a frame's reading takes longer than this (ms, core/perf's
-- clock): the AoM window's town table's limit (aom_window.lua SLOW_READ_MS)
M.SLOW_MS = 30
-- the carriers read from the finance table; TRAM is folded into ROAD
-- (readFinance), OTHER is the general rows
M.FINANCE_CARRIERS = { "ROAD", "RAIL", "TRAM", "WATER", "AIR", "OTHER" }
-- frames between two reads of a finance table that has no column for the
-- month under way yet (it comes with the month's first booking)
M.STALE_FRAMES = 60
-- what the log calls the frame that reads the 12 months before
M.PREV_WHAT = "the 12 months before"
-- the shared table of this Lua state (see shared())
M.KEY = "__hummer_aom_stats"

local function field(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

------------------------------------------------------------------------
-- the finance table
------------------------------------------------------------------------

-- the kind (stats.MAINTENANCE, or income / subsidy / construction /
-- acquisition / other) of a finance row unfolded to { type, maintenance,
-- construction }; nil for a row not known
function M.kindOf(J, unfolded)
	local t, m, c = field(unfolded, 1), field(unfolded, 2), field(unfolded, 3)
	if t == nil then return nil end
	local T = J.Type
	if t == T.INCOME then return "income" end
	if t == T.SUBSIDY then return "subsidy" end
	if t == T.CONSTRUCTION then return "construction" end
	if t == T.ACQUISITION then return "acquisition" end
	if t ~= T.MAINTENANCE then return "other" end
	if m == J.Maintenance.VEHICLE then return "vehicle" end
	if m == J.Maintenance.VEHICLE_MAINTENANCE then return "vmaint" end
	if m == J.Maintenance.INFRASTRUCTURE then
		if c == J.Construction.TRACK then return "track" end
		if c == J.Construction.STREET then return "street" end
		if c == J.Construction.SIGNAL then return "signal" end
		return "infra_other"
	end
	-- MAINTENANCE / OTHER (AoM's industry upgrades) and any other
	return "maint_other"
end

-- the values of all rows, to tell two carriers' rows apart (ledger.lua's
-- way: TRAM gave ROAD's rows to the unit in game, 2026-11-16); nil when
-- everything is 0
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

-- The month of column col as the table's header names it: month and the
-- year's last two digits, from the calendar date in the middle of the
-- column (the columns start 0-2 days off the calendar's months); nil when
-- the date cannot be read.
function M.columnMonth(col, monthMs)
	if not col or not monthMs then return nil end
	local ok, d = pcall(api.engine.util.getCalendarDate, math.floor((col + 0.5) * monthMs))
	if not ok or d == nil then return nil end
	local okY, y, m = pcall(function() return tonumber(d.year), tonumber(d.month) end)
	if not okY or not y or not m then return nil end
	return m, y % 100
end

-- A header cell as numbers (month, two-digit year), nil for another form.
-- Read as numbers, not compared as text: the months are not padded
-- ("1/00", "10/46" in the telemetry's records), as the telemetry mod reads
-- them too.
function M.headerMonth(text)
	local m, y = tostring(text or ""):match("^%s*(%d+)%s*/%s*(%d+)%s*$")
	if not m then return nil end
	return tonumber(m), tonumber(y) % 100
end

-- The finance table in month columns: ChartConfig{ interval = a twelfth of
-- the default year, count = count or stats.COLUMNS } (the plan's decision 1; in
-- game 2026-12-15 13 columns came, the last the month under way). Returns
-- { columns, header = { text }, by = { [carrier] = { [kind] = { value per
-- column } } }, interest = { value per column }, alias = { TRAM = "ROAD" }
-- or nil, current }, or nil and why. current: false when the last column
-- is not the month under way (col: the column now) but the month before,
-- whose column the table hands out until the new month's first booking
-- (stats then takes every column as a whole month); nil when that cannot
-- be told (taken as there).
-- TRAM's rows go into ROAD's: in game the table had no tram rows of its
-- own (foreach_transport(TRAM) gave ROAD's, research ch. 1), so they are
-- dropped when they are ROAD's to the unit (or TRAM's journal value is
-- ROAD's) and added to ROAD otherwise (a build that books trams apart).
function M.readFinance(col, count)
	local okJ, J = pcall(function() return api.type.JournalEntry end)
	if not okJ or J == nil then return nil, "api.type.JournalEntry: " .. tostring(J) end
	local monthMs = billRing.monthMs()
	if not monthMs then return nil, "the year's length cannot be read" end
	local okC, config = pcall(function()
		local c = api.type.ChartConfig.new()
		c.interval = monthMs
		c.count = count or stats.COLUMNS
		return c
	end)
	if not okC then return nil, "ChartConfig: " .. tostring(config) end
	local okF, fd = pcall(api.engine.util.finance.computeFinanceTable, api.engine.util.getPlayer(), config)
	if not okF or fd == nil then return nil, "computeFinanceTable: " .. tostring(fd) end
	local header = {}
	for i, h in ipairs(engine.vec(field(fd, "header"))) do header[i] = tostring(h) end
	local out = { columns = #header, header = header, by = {}, interest = engine.vec(field(fd, "interest")) }
	local hm, hy = M.headerMonth(header[#header])
	local wm, wy = M.columnMonth(col, monthMs)
	if hm and wm and not (hm == wm and hy == wy) then
		-- only the month before is a missing new column; anything else keeps
		-- the usual reading
		local pm, py = M.columnMonth(col and col - 1, monthMs)
		if hm == pm and hy == py then out.current = false end
	end
	local raw, sigs, values = {}, {}, {}
	for _, carrier in ipairs(M.FINANCE_CARRIERS) do
		local cj = field(J.Carrier, carrier)
		if cj ~= nil then
			values[carrier] = cj
			-- rows first, the unfolding after: no calls back into the engine
			-- from inside its walk (CONTRIBUTING)
			local rows = {}
			local okW, err = pcall(function()
				fd:foreach_transport(function(key, v) rows[#rows + 1] = { key = key, values = engine.vec(v) } end, cj)
			end)
			if not okW then return nil, "foreach_transport " .. carrier .. ": " .. tostring(err) end
			raw[carrier] = rows
			sigs[carrier] = signature(rows)
		end
	end
	if raw.TRAM and (values.TRAM == values.ROAD or (sigs.TRAM ~= nil and sigs.TRAM == sigs.ROAD)) then
		out.alias = { TRAM = "ROAD" }
		raw.TRAM = nil
	end
	for carrier, rows in pairs(raw) do
		local key = stats.carrierKey(carrier)
		local by = out.by[key] or {}
		out.by[key] = by
		for _, r in ipairs(rows) do
			local okU, unfolded = pcall(function() return fd:unfoldKey(r.key) end)
			local kind = okU and M.kindOf(J, unfolded) or nil
			if kind then
				local acc = by[kind] or {}
				by[kind] = acc
				-- a kind may come in more than one row: summed by column
				for i = 1, out.columns do acc[i] = (acc[i] or 0) + (tonumber(r.values[i]) or 0) end
			end
		end
	end
	return out
end

------------------------------------------------------------------------
-- the lines
------------------------------------------------------------------------

-- the player's lines (ids), {} when they cannot be listed
function M.lineIds()
	local ok, list = pcall(function()
		return api.engine.system.lineSystem.getLinesForPlayer(api.engine.util.getPlayer())
	end)
	if not ok then return {} end
	return engine.vec(list)
end

-- the carrier's name of an api.type.enum.Carrier value (the vehicles'
-- enum, not the journal's)
local function carrierName(v)
	local E = field(field(api.type, "enum"), "Carrier")
	if E == nil or v == nil then return nil end
	for _, name in ipairs(M.FINANCE_CARRIERS) do
		if field(E, name) == v then return name end
	end
	return nil
end

-- calculateBalance over [from, to] with maintenance and income entries
-- only (vanilla's line window: {line}, true); mt a JournalEntry.Maintenance
-- or nil for all. nil when it fails.
local function balance(list, from, to, mt)
	local ok, v = pcall(function()
		if mt == nil then return api.engine.util.finance.calculateBalance(list, from, to, true) end
		return api.engine.util.finance.calculateBalance(list, from, to, true, mt)
	end)
	return ok and num(v) or nil
end

-- One line over [from, to] (integer game times): { id, name, carrier (of
-- its first vehicle, TRAM kept: stats folds it), vehicles, all, running,
-- vmaint (calculateBalance of {line}: all entries, Maintenance.VEHICLE,
-- Maintenance.VEHICLE_MAINTENANCE; 0 when unreadable, then failed = true),
-- agingMonth (the vehicles' ageing bills this month, vehicle_aging's s.veh
-- c) }. veh: vehicle_aging's s.veh (nil: no ageing). list: true to keep
-- the vehicle ids (readout(line)).
function M.readLine(line, from, to, veh, list)
	local r = { id = line, name = engine.nameOf(line), vehicles = 0, all = 0, running = 0, vmaint = 0, agingMonth = 0 }
	local okV, vl = pcall(function() return api.engine.system.transportVehicleSystem.getLineVehicles(line) end)
	local vehicles = okV and engine.vec(vl) or {}
	r.vehicles = #vehicles
	if list then r.vehicleIds = vehicles end
	if vehicles[1] ~= nil then
		local tv = engine.getComp(vehicles[1], api.type.ComponentType.TRANSPORT_VEHICLE)
		r.carrier = tv and carrierName(field(tv, "carrier")) or nil
	end
	if type(veh) == "table" then
		for _, v in ipairs(vehicles) do
			local rec = veh[tostring(v)]
			r.agingMonth = r.agingMonth + (type(rec) == "table" and num(rec.c) or 0)
		end
	end
	-- the journal's Maintenance enum (api.type.enum.Maintenance was nil in
	-- game; the probe's finance reader takes it from here too)
	local MT = field(field(api.type, "JournalEntry"), "Maintenance")
	local mv, mm = field(MT, "VEHICLE"), field(MT, "VEHICLE_MAINTENANCE")
	local all = balance({ line }, from, to, nil)
	-- without the enum value the call would read every entry: none then
	local running = mv ~= nil and balance({ line }, from, to, mv) or nil
	local vmaint = mm ~= nil and balance({ line }, from, to, mm) or nil
	if all == nil or running == nil or vmaint == nil then r.failed = true end
	r.all, r.running, r.vmaint = all or 0, running or 0, vmaint or 0
	return r
end

------------------------------------------------------------------------
-- where the rest comes from: the GUI's ctx, or the saved state (readout)
------------------------------------------------------------------------

-- A source: { ring() = the bill ring (a copy, or nil), now() = the column
-- now, aging() = vehicle_aging's slice (or nil), priceOn = price_index on,
-- fixedCost = its setting fixed_cost }. From a feature's ctx in the GUI.
function M.ctxSource(ctx)
	local opts = type(ctx) == "table" and type(ctx.optionsOf) == "function" and ctx.optionsOf("price_index") or nil
	return {
		ring = function() return type(ctx.ring) == "table" and ctx.ring.read() or nil end,
		now = function() return type(ctx.ring) == "table" and ctx.ring.now() or billRing.nowColumn() end,
		aging = function()
			if type(ctx.isOn) == "function" and ctx.isOn("vehicle_aging") ~= true then return nil end
			return type(ctx.peek) == "function" and ctx.peek("vehicle_aging") or nil
		end,
		priceOn = type(ctx.isOn) == "function" and ctx.isOn("price_index") == true,
		fixedCost = type(opts) == "table" and num(opts.fixed_cost) or nil,
	}
end

-- The indices now and one vehicle's crew cost a year now: price_index's
-- own figures (core/price_index.lua: this year's index at the inflation
-- setting; the crew: fixed_cost x the wage index, what its monthly bill
-- charges a twelfth of). crewYear at x1, crewYearBy by carrier
-- (core crewYear: buses and trucks x0.4, trams x0.7, D-20261216-17), over
-- FINANCE_CARRIERS (bill.CARRIERS' names, without requiring the bill
-- here). None of them while price_index is off: the tab shows "-" (an
-- index of 1.00 or a crew of 0 would read as AoM's figures)
function M.indices(src)
	if not (type(src) == "table" and src.priceOn) then return {} end
	local y = priceIndex.year()
	local rates = priceIndex.currentRates()
	local price = y and priceIndex.priceAt(y, rates) or nil
	local wage = y and priceIndex.wageAt(y, rates) or nil
	local fixed = num(src.fixedCost)
	local crewYearBy = nil
	if wage and fixed then
		crewYearBy = {}
		for _, c in ipairs(M.FINANCE_CARRIERS) do crewYearBy[c] = priceIndex.crewYear(fixed, wage, c) end
	end
	return { price = price, wage = wage, crewYear = (wage and fixed) and priceIndex.crewYear(fixed, wage, nil) or nil, crewYearBy = crewYearBy }
end

-- vehicle_aging's vehicles past their lifespan at its last month (nil
-- when it is off or has no month yet)
local function pastLife(aging)
	return type(aging) == "table" and type(aging.last) == "table" and num(aging.last.aged) or nil
end

-- the vehicles now by carrier (price_index's count: every transport
-- vehicle, a train one, as its crew bill counts them)
function M.vehicles()
	-- required here: the AoM window's file is read in every Lua state, the
	-- ledger (and its bill) is wanted only where the tab is read
	local ok, v = pcall(function() return require("hummer_age_of_mobility::/features/price_index/ledger.lua").vehicles() end)
	return ok and v or {}
end

-- The input of stats.build from a finance table read (fin), the lines
-- (nil: pending, false: not read) and the source, with the period's times;
-- prevFin: the table of the 12 months before (M.readPrevious), or nil.
function M.input(fin, nowCol, lines, src, vehicles, prevFin)
	local ix = M.indices(src)
	return { fin = fin, prevFin = prevFin, ring = src.ring(), nowCol = nowCol, lines = lines, price = ix.price, wage = ix.wage,
		crewYear = ix.crewYear, crewYearBy = ix.crewYearBy, vehicles = vehicles, pastLife = pastLife(src.aging()) }
end

-- The finance table back over the 12 months before the period too, or nil
-- and why; not read (nil alone) while the period (fin's) is short of a
-- year, when there cannot be 24 months.
function M.readPrevious(col, fin)
	if type(fin) ~= "table" or stats.months(fin.columns, fin.current) < stats.MONTHS then return nil end
	return M.readFinance(col, stats.PREV_COLUMNS)
end

-- the period's game times for calculateBalance (integers): from the first
-- of the n columns before nowCol to the start of nowCol (the finance
-- table's month columns are the multiples of a twelfth of the year)
function M.span(nowCol, n)
	local m = billRing.monthMs()
	if not m or not nowCol then return nil end
	return math.floor((nowCol - n) * m), math.floor(nowCol * m)
end

------------------------------------------------------------------------
-- the reader (one per GUI Lua state)
------------------------------------------------------------------------

-- open: the tab is open; opened: it opened since the last step; fin: {
-- col, data, vehicles } the last finance read; prev: { col, data, why }
-- the last read of the 12 months before (kept while the tab is closed);
-- pass: the lines being read
-- { col, ids, i, rows, from, to, veh, slowSaid }; lines: { col, rows } the
-- last pass done; version: counts the changes of what snapshot gives
local R = { open = false, version = 0 }

-- what M.snapshot gives changed (a finance read, a pass begun or done)
local function changed() R.version = (R.version or 0) + 1 end

-- the reader's state where an eval reads it (below, with the shown values)
local publish

-- whether two finance reads hold the same values (tables compared key by
-- key; a read again that changed nothing builds no new tables)
local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not same(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- A number that changes whenever M.snapshot would give something else:
-- the screen builds the snapshot again (and redraws) only then, not every
-- frame (stats_live.snapshot copies the ring and builds every table)
function M.version() return R.version or 0 end

function M.setOpen(open)
	open = open == true
	if open and not R.open then R.opened = true end
	if not open then R.pass = nil end
	R.open = open
	publish()
end

function M.isOpen() return R.open == true end

function M.reset() R = { open = false, version = 0 } end

local function startPass(col, n, src)
	local from, to = M.span(col, n)
	local aging = src.aging()
	-- no whole month: table 3 has nothing to show, no line is read
	R.pass = { col = col, ids = n > 0 and M.lineIds() or {}, i = 0, rows = {}, from = from or 0, to = to or 0,
		veh = type(aging) == "table" and aging.veh or nil }
end

-- One frame's work (gui.update, every frame). src: M.ctxSource; log:
-- ctx.log. Reads nothing while the tab is closed. Returns true when it
-- read something.
function M.step(src, log)
	if not R.open then return false end
	local t0 = perf.now()
	local tp = perf.start()
	local col = num(src.now())
	if col == nil then return false end
	local did, what = false, nil
	-- a table without the month under way's column, read again now and
	-- then until the column is there (the lines need not: their span is
	-- by time)
	R.frames = (R.frames or 0) + 1
	if R.fin and R.fin.col == col and R.fin.data and R.fin.data.current == false and not R.opened
		and R.frames - (R.fin.frame or 0) >= M.STALE_FRAMES then
		local fin, why = M.readFinance(col)
		local before = stats.months(R.fin.data.columns, R.fin.data.current)
		-- only values that changed make new tables (the same read again
		-- every STALE_FRAMES until the new column is there)
		if fin and not same(fin, R.fin.data) then
			R.fin.data, R.fin.why = fin, why
			changed()
		end
		R.fin.frame = R.frames
		did, what = true, "finance again"
		-- the months changed (the first year: one column fewer once the new
		-- one is there): the lines again over the new span
		if stats.months(R.fin.data.columns, R.fin.data.current) ~= before then
			R.pass, R.lines = nil, nil
			startPass(col, stats.months(R.fin.data.columns, R.fin.data.current), src)
		end
	end
	if R.opened or R.fin == nil or R.fin.col ~= col then
		local fin, why = M.readFinance(col)
		R.fin = { col = col, data = fin, why = why, vehicles = M.vehicles(), frame = R.frames }
		did, what = true, "finance"
		changed()
		if fin == nil and why ~= nil and not R.finSaid then
			-- once per GUI Lua state: the tab then shows no figures
			R.finSaid = true
			if log then log.warn("statistics: the finance table could not be read: " .. tostring(why)) end
		end
		-- the lines again with the finance table (opened, or a new month)
		R.pass, R.lines = nil, nil
		startPass(col, stats.months(fin and fin.columns, fin and fin.current), src)
	end
	R.opened = false
	local p = R.pass
	if p and not did then
		local first, last = p.i + 1, math.min(#p.ids, p.i + M.LINES_PER_FRAME)
		local n = stats.months(R.fin.data and R.fin.data.columns, R.fin.data and R.fin.data.current)
		for i = first, last do
			local row = M.readLine(p.ids[i], p.from, p.to, p.veh)
			p.rows[#p.rows + 1] = row
			if row.failed then p.failed = (p.failed or 0) + 1 end
		end
		p.i = last
		did, what = true, (last - first + 1) .. " of " .. #p.ids .. " lines"
		if p.i >= #p.ids then
			R.lines = { col = p.col, n = n, rows = p.rows, failed = p.failed or 0 }
			R.pass = nil
			changed()
			if (p.failed or 0) > 0 and not R.lineFailSaid then
				-- once per GUI Lua state: table 3 leaves these lines out
				R.lineFailSaid = true
				if log then log.warn("statistics: " .. p.failed .. " of " .. #p.ids .. " lines' balance could not be read: left out of the table") end
			end
		end
	end
	-- the 12 months before, in a frame of its own after the lines
	if not did and (R.prev == nil or R.prev.col ~= col) then
		local data, why = M.readPrevious(col, R.fin.data)
		R.prev = { col = col, data = data, why = why }
		if data then changed() end
		if why ~= nil and not R.prevSaid then
			-- once per GUI Lua state: the card then has no earlier year
			R.prevSaid = true
			if log then log.warn("statistics: the 12 months before could not be read: " .. tostring(why)) end
		end
		if data or why then did, what = true, M.PREV_WHAT end
	end
	if did then
		perf.stop("aom_window", "stats", tp)
		local t1 = t0 and perf.now() or nil
		if t1 then
			local ms = (t1 - t0) / 1000
			if ms > (R.maxMs or 0) then R.maxMs = ms end
			if what == M.PREV_WHAT then R.prevMs = ms end
		end
		R.readAt = clock.now()
		publish()
		if t1 and log and not R.slowSaid and log.over("stats read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, M.SLOW_MS, what) then
			-- once per GUI Lua state: E5 reads it, a slow map would repeat it
			R.slowSaid = true
		end
	end
	return did
end

-- What the tab shows now (stats.build): nil until the tab has been open
-- for a frame; table 3 "pending" while the lines of this month are read.
function M.snapshot(src)
	if R.fin == nil then return nil end
	local lines = nil
	if R.lines and R.lines.col == R.fin.col then lines = R.lines.rows end
	local out = stats.build(M.input(R.fin.data, R.fin.col, lines, src, R.fin.vehicles,
		R.prev and R.prev.col == R.fin.col and R.prev.data or nil))
	out.why = R.fin.why
	return out
end

-- the reader's own state, for the readout: open, the lines read of the
-- lines to read (the pass under way, else the last one done), the 12 months
-- before (prevCol the column they were read in, prevColumns the columns the
-- table gave, prevMs that frame's ms, prevWhy why not), when it last
-- read (getApplicationTime, s), the lines whose balance could not be read,
-- the slowest frame's ms; nil fields while unknown
function M.status()
	local p, l = R.pass, R.lines
	return { open = R.open, col = R.fin and R.fin.col, finance = R.fin and (R.fin.data ~= nil) or nil,
		pending = p ~= nil, current = R.fin and R.fin.data and R.fin.data.current,
		linesRead = p and p.i or (l and #l.rows) or nil, linesTotal = p and #p.ids or (l and #l.rows) or nil,
		linesCol = l and l.col or nil, linesFailed = p and (p.failed or 0) or (l and l.failed) or nil,
		prevCol = R.prev and R.prev.col, prevColumns = R.prev and R.prev.data and R.prev.data.columns, prevWhy = R.prev and R.prev.why,
		prevMs = R.prevMs and math.floor(R.prevMs * 10 + 0.5) / 10 or nil,
		readAt = R.readAt, maxMs = R.maxMs and math.floor(R.maxMs * 10 + 0.5) / 10 or nil, version = R.version }
end

------------------------------------------------------------------------
-- what the screen last drew (stage 3 writes it), for the readout
------------------------------------------------------------------------

-- one table per Lua state on the string library table, as core/perf.lua
-- keeps its numbers: the remote probe's eval may run in another
-- environment of the same Lua state, where this module's locals are not
-- the GUI script's
local function shared()
	local ok, t = pcall(function()
		local s = string[M.KEY]
		if type(s) ~= "table" then
			s = {}
			string[M.KEY] = s
		end
		return s
	end)
	return ok and type(t) == "table" and t or {}
end

-- the reader's state (M.status) on the shared table: an eval in another
-- environment of the GUI Lua state has its own copy of this module, whose
-- R never read anything (stats_readout's live)
publish = function()
	local s = shared()
	s.reader = M.status()
end

-- the reader's state as the GUI script's reader last left it (nil before it
-- ran in this Lua state)
function M.reader()
	return shared().reader
end

-- the values the tab drew (stage 3), with the application time it drew them
function M.setShown(values, at)
	local s = shared()
	s.shown = values
	s.shownAt = at
end

function M.shown()
	local s = shared()
	return s.shown, s.shownAt
end

return M
