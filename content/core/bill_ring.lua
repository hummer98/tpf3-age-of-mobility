-- The bill ring: what AoM itself booked into the player's journal, by the
-- finance table's month column it went into, carrier and kind.
--
-- Why: AoM's bookings land in vanilla's rows (the crew and the ageing
-- surcharge in MAINTENANCE / VEHICLE, the upkeep differences in
-- INFRASTRUCTURE / TRACK, STREET, SIGNAL, the industry upgrades in
-- MAINTENANCE / OTHER), and the finance table cannot tell them apart
-- afterwards. The AoM window's statistics tab shows them apart (the
-- vehicle running cost = the VEHICLE row - crew - ageing), so each
-- booking is remembered here as it is sent. Kept in the core, not in a
-- feature: every money feature writes into the one ring, and it stays
-- readable while the statistics tab's feature is off.
--
-- Where: the engine state's core table (core.ring), beside core.perf. The
-- features reach it through ctx.ring (core/dispatch.lua): add in the game
-- script, read in the game script and the GUI. A feature calls M.note(ctx,
-- ...), which does nothing when ctx has no ring (a test's own ctx, an old
-- core).
--
-- Shape (saved): { v = M.VERSION, start = the column of the first
-- booking, cols = { ["<column>"] = { [carrier] = { [kind] = amount } } } }
--   column  floor(gameTime / floor(getDefaultYearDuration() / 12)): the
--           finance table's month columns (ChartConfig.interval of a
--           twelfth of the year). The booking's own column: AoM books
--           with time = -1 (the time it is sent), so it lands in the column
--           of the moment it was sent, not of the month it bills.
--           Keys are strings: the state keeps no sparse number keys.
--   carrier ROAD, RAIL, WATER, AIR, or OTHER for a booking without one
--           (the upgrades). TRAM is kept under ROAD: the finance table has
--           no tram rows (they are ROAD's).
--   kind    crew (price_index: the fixed crew cost), aging (vehicle_aging:
--           the ageing surcharge), track / street / signal (price_index:
--           the upkeep difference), upgrades (industry_upgrades: upkeep and
--           fitting), subsidy (transit_subsidy). Any other string is kept
--           as given (a switch in price_index/bill.lua could bill running
--           or vmaint).
--   amount  the sign of the journal entry as sent: a cost negative, an
--           income (subsidy) positive. The same sign as the finance
--           table's rows, so a row minus the ring's part of it is the rest.
--
-- M.COLUMNS columns are kept: the column now (the month under way) and
-- the 12 before it. A booking in a newer column drops the oldest.
-- Construction surcharges (CONSTRUCTION) and the industries' closures and
-- invitations (Type OTHER) are not kept: the statistics tab leaves
-- investments out.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- raised when the saved shape changes: a ring in another shape starts
-- empty (the features' stateVersion rule without a migrate)
M.VERSION = 1
M.COLUMNS = 13
-- the carrier key of a booking without a carrier: the finance table puts
-- such a booking in its general rows, which are Carrier OTHER's, so a
-- booking of carrier OTHER shares the key (they share the row as well)
M.NONE = "OTHER"

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

-- TRAM -> ROAD (the finance table's rows); nil / "" / not a string -> OTHER
function M.carrierKey(carrier)
	if type(carrier) ~= "string" or carrier == "" then return M.NONE end
	if carrier == "TRAM" then return "ROAD" end
	return carrier
end

-- ms of one month column, nil when the year cannot be read
function M.monthMs()
	local ok, y = pcall(function() return api.util.getDefaultYearDuration() end)
	y = ok and num(y) or nil
	if not y or y < 12 then return nil end
	return math.floor(y / 12)
end

function M.column(gameTime, monthMs)
	gameTime, monthMs = num(gameTime), num(monthMs)
	if not gameTime or not monthMs or monthMs <= 0 then return nil end
	return math.floor(gameTime / monthMs)
end

-- the column the game is in now, nil when the clock cannot be read
function M.nowColumn()
	return M.column(engine.gameTime(), M.monthMs())
end

-- a ring of this shape, or nil
local function valid(ring)
	return type(ring) == "table" and ring.v == M.VERSION and type(ring.cols) == "table"
end

local function newest(ring)
	local top
	for k in pairs(ring.cols) do
		local c = tonumber(k)
		if c and (top == nil or c > top) then top = c end
	end
	return top
end

-- Adds amount to the ring (changed in place, or a new one when ring is
-- nil or of another shape). Returns the ring and whether anything was
-- added. Nothing is added for an amount of 0 / nil / not a number, a
-- column that cannot be told, a kind that is not a string, or a column
-- older than the ring keeps.
function M.add(ring, col, carrier, kind, amount)
	if not valid(ring) then ring = nil end
	amount, col = num(amount), num(col)
	if not amount or amount == 0 or not col or type(kind) ~= "string" or kind == "" then return ring, false end
	col = math.floor(col)
	ring = ring or { v = M.VERSION, cols = {} }
	local top = newest(ring)
	if top and col <= top - M.COLUMNS then return ring, false end
	local key = tostring(col)
	local c = ring.cols[key] or {}
	ring.cols[key] = c
	local ck = M.carrierKey(carrier)
	local row = c[ck] or {}
	c[ck] = row
	row[kind] = (num(row[kind]) or 0) + amount
	local start = num(ring.start)
	if start == nil or col < start then ring.start = col end
	-- the oldest columns go once a newer one is in
	top = (top == nil or col > top) and col or top
	-- clearing a field while pairs walks the table is allowed
	for k in pairs(ring.cols) do
		local n = tonumber(k)
		if n == nil or n <= top - M.COLUMNS then ring.cols[k] = nil end
	end
	return ring, true
end

------------------------------------------------------------------------
-- reading (pure: the ring as saved in, numbers out)
------------------------------------------------------------------------

-- One column's amount, by carrier and kind; carrier or kind nil sums
-- over all of them (carrier "TRAM" reads ROAD's). 0 for nothing booked.
function M.at(ring, col, carrier, kind)
	if not valid(ring) or num(col) == nil then return 0 end
	local c = ring.cols[tostring(math.floor(col))]
	if type(c) ~= "table" then return 0 end
	local sum = 0
	local want = carrier ~= nil and M.carrierKey(carrier) or nil
	for ck, row in pairs(c) do
		if (want == nil or ck == want) and type(row) == "table" then
			for k, v in pairs(row) do
				if kind == nil or k == kind then sum = sum + (num(v) or 0) end
			end
		end
	end
	return sum
end

-- The sum over the columns from..to (both included).
function M.sum(ring, from, to, carrier, kind)
	from, to = num(from), num(to)
	if not from or not to then return 0 end
	local sum = 0
	for col = math.floor(from), math.floor(to) do sum = sum + M.at(ring, col, carrier, kind) end
	return sum
end

-- The last whole months before the column now (the month under way is
-- left out, as the statistics tab leaves out the finance table's last
-- column). n: how many columns; nil = the ring's own count, 12 once the
-- ring is a year old, fewer before (the columns from its first booking
-- on). Pass the finance table's count to sum the same months as its rows.
-- Returns { n, from, to, by = { [carrier] = { [kind] = amount } },
-- kinds = { [kind] = amount over the carriers }, total }; n 0 (from > to,
-- everything 0) for a ring with nothing in it or a column now not known.
function M.recent(ring, nowCol, n)
	nowCol = num(nowCol)
	local out = { n = 0, by = {}, kinds = {}, total = 0 }
	if nowCol == nil then return out end
	nowCol = math.floor(nowCol)
	n = num(n)
	if n == nil then
		local start = valid(ring) and num(ring.start) or nil
		n = start and math.min(M.COLUMNS - 1, nowCol - start) or 0
	end
	n = math.max(0, math.min(M.COLUMNS - 1, math.floor(n)))
	out.n, out.from, out.to = n, nowCol - n, nowCol - 1
	if n == 0 or not valid(ring) then return out end
	for col = out.from, out.to do
		local c = ring.cols[tostring(col)]
		if type(c) == "table" then
			for ck, row in pairs(c) do
				if type(row) == "table" then
					for k, v in pairs(row) do
						v = num(v) or 0
						out.by[ck] = out.by[ck] or {}
						out.by[ck][k] = (out.by[ck][k] or 0) + v
						out.kinds[k] = (out.kinds[k] or 0) + v
						out.total = out.total + v
					end
				end
			end
		end
	end
	return out
end

-- A recent() result's amount by carrier and kind (either nil = all).
function M.pick(res, carrier, kind)
	if type(res) ~= "table" or type(res.by) ~= "table" then return 0 end
	local want = carrier ~= nil and M.carrierKey(carrier) or nil
	local sum = 0
	for ck, row in pairs(res.by) do
		if want == nil or ck == want then
			for k, v in pairs(row) do
				if kind == nil or k == kind then sum = sum + (num(v) or 0) end
			end
		end
	end
	return sum
end

------------------------------------------------------------------------
-- the handle in ctx (core/dispatch.lua) and the features' call
------------------------------------------------------------------------

-- ctx.ring for one state wrapper (core/state.lua). add(carrier, kind,
-- amount) books into core.ring in the column now (game script only: a
-- read-only wrapper adds nothing); read() hands out a copy of the ring
-- (nil when nothing is saved, the state is unreadable or the ring is of
-- another shape); now() the column now. The state is read on the first
-- call only, as with the features' slices.
function M.handle(st)
	local h = {}
	function h.add(carrier, kind, amount)
		if st.readOnly or st:isBroken() then return false end
		local col = M.nowColumn()
		if col == nil then return false end
		local core = st:coreData()
		local ring, added = M.add(core.ring, col, carrier, kind, amount)
		if added then
			core.ring = ring
			st:markDirty()
		end
		return added
	end
	function h.read()
		if st:isBroken() then return nil end
		local ring = st:coreData().ring
		if not valid(ring) then return nil end
		return copy(ring)
	end
	h.now = M.nowColumn
	return h
end

-- A feature's booking, once sent: into the ring when ctx has one. Never
-- raises (a failed note must not take the bill's own hook down); true
-- when it was added.
function M.note(ctx, carrier, kind, amount)
	local r = type(ctx) == "table" and ctx.ring or nil
	if type(r) ~= "table" or type(r.add) ~= "function" then return false end
	local ok, added = pcall(r.add, carrier, kind, amount)
	return ok and added == true
end

return M
