-- The read-only readout of the statistics tab for the remote probe's eval
-- (D-20261130-15; how to call it: docs/aom_stats_ingame.md): nothing is
-- written and no event is sent, so it also works in a player's game. It
-- reads the game afresh each call (the eval runs once): the finance table,
-- the bill ring and vehicle_aging's slice from the game script's saved
-- state (as vehicle_aging/readout.lua reads it), and, unless asked not to,
-- every line. It does not need the AoM window to be on or open.
--
--   readout()                 everything, every line read now (heavy: three
--                             calculateBalance a line, in one go)
--   readout({ lines = false })  the same without the lines (table 3 nil)
--   readout(<line id>)        that line: its row as table 3 makes it and
--                             the figures under it, by vehicle
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/stats_live.lua"

local M = {}

-- AoM's game script as the engine names it (price_index/catalogue_price.lua)
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"

-- the game script's saved state (its root table), or nil and why
local function root()
	local ok, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.AOM_GS)
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		local t = c.state
		if type(t) ~= "table" then
			local n = c.state_native
			t = n ~= nil and n:asTable() or nil
		end
		return t
	end)
	if not ok then return nil, "not read: " .. tostring(st) end
	if type(st) ~= "table" then return nil, "not read: no state" end
	return st
end
-- (company_readout.lua reads it too)
M.root = root

-- a feature's options as the core reads them (registry.options on the mod
-- params; aom_window.lua optionValue's way); nil when unreadable
local function options(id)
	local ok, f = pcall(require, registry.modulePath(id))
	if not ok or type(f) ~= "table" then return nil end
	local okp, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okp and type(all) == "table" and all[registry.MOD_ID] or {}
	local okv, opts = pcall(registry.options, { f }, raw)
	return okv and type(opts) == "table" and opts[id] or nil
end

-- stats_live's source from the saved state (no ctx in the eval)
function M.stateSource()
	local st, why = root()
	local core = st and type(st.core) == "table" and st.core or {}
	local f = st and type(st.f) == "table" and st.f or {}
	local po = options("price_index")
	local ao = options("vehicle_aging")
	return {
		ring = function() return core.ring end,
		now = billRing.nowColumn,
		aging = function()
			if not (type(ao) == "table" and ao.enabled == true) then return nil end
			return type(f.vehicle_aging) == "table" and f.vehicle_aging or nil
		end,
		priceOn = type(po) == "table" and po.enabled == true,
		fixedCost = type(po) == "table" and tonumber(po.fixed_cost) or nil,
		why = why,
	}
end

local function round(v) return math.floor(v + 0.5) end

-- the figures to check the tables against (the plan's E1)
local function checks(built, fin)
	local c = {}
	local s, t1 = built.sums, built.t1
	local maint = 0
	for _, kinds in pairs(s.by) do
		for _, k in ipairs(stats.MAINTENANCE) do maint = maint + (kinds[k] or 0) end
	end
	-- table 1's cost total = every maintenance row + the interest
	c.t1CostMinusRows = (t1.total.cost or 0) + maint + (s.interest or 0)
	-- table 2 (all) = table 1's cost
	c.t2Gap = round(built.t2[stats.ALL].total - (t1.total.cost or 0))
	c.generalInfra = -((s.by[stats.GENERAL] or {}).infra_other or 0)
	c.upgrades = -billRing.pick(built.ring, nil, "upgrades")
	c.interest = -(s.interest or 0)
	-- the ring's industry upgrades against the general MAINTENANCE / OTHER
	-- row (other mods may book there too)
	c.generalMaintOther = (s.by[stats.GENERAL] or {}).maint_other or 0
	-- the ring's subsidy against the SUBSIDY rows (by carrier, and general)
	c.subsidyRing = billRing.pick(built.ring, nil, "subsidy")
	local sub = 0
	for _, kinds in pairs(s.by) do sub = sub + (kinds.subsidy or 0) end
	c.subsidyRows = sub
	-- the vehicle rows' AoM part (crew + ageing) by carrier, to set
	-- against the sum of every vehicle's calculateBalance(VEHICLE)
	c.vehicleRows, c.crewRing, c.agingRing = {}, {}, {}
	for _, carrier in ipairs(stats.CARRIERS) do
		c.vehicleRows[carrier] = (s.by[carrier] or {}).vehicle or 0
		c.crewRing[carrier] = billRing.pick(built.ring, carrier, "crew")
		c.agingRing[carrier] = billRing.pick(built.ring, carrier, "aging")
	end
	-- lines read: their income summed by carrier, against table 1's
	if type(built.lines) == "table" then
		local inc = {}
		for _, l in ipairs(built.lines) do
			local k = stats.carrierKey(l.carrier) or "?"
			inc[k] = (inc[k] or 0) + ((l.all or 0) - (l.running or 0) - (l.vmaint or 0))
		end
		c.lineIncome = inc
	end
	-- the lines whose balance could not be read (left out of table 3)
	c.linesFailed = built.linesFailed
	c.alias = fin and fin.alias or nil
	return c
end

-- one line: readout(line)
local function oneLine(line, src, fin, col)
	local n = stats.months(fin and fin.columns, fin and fin.current)
	local from, to = live.span(col, n)
	local aging = src.aging()
	local l = live.readLine(line, from or 0, to or 0, type(aging) == "table" and aging.veh or nil, true)
	local ix = live.indices(src)
	local out = { line = l, row = stats.lineRow(l, n, ix.crewYear, ix.crewYearBy), n = n, from = from, to = to, crewYear = ix.crewYear,
		crewYearBy = ix.crewYearBy }
	out.vehicles = {}
	local okJ, MT = pcall(function() return api.type.JournalEntry.Maintenance end)
	MT = okJ and MT or {}
	for i, v in ipairs(l.vehicleIds or {}) do
		local function bal(mt)
			local ok, x = pcall(function()
				if mt == nil then return api.engine.util.finance.calculateBalance({ v }, from, to, true) end
				return api.engine.util.finance.calculateBalance({ v }, from, to, true, mt)
			end)
			return ok and tonumber(x) or nil
		end
		local rec = type(aging) == "table" and type(aging.veh) == "table" and aging.veh[tostring(v)] or nil
		out.vehicles[i] = { entity = v, all = bal(nil), running = MT.VEHICLE ~= nil and bal(MT.VEHICLE) or nil,
			vmaint = MT.VEHICLE_MAINTENANCE ~= nil and bal(MT.VEHICLE_MAINTENANCE) or nil, agingMonth = type(rec) == "table" and tonumber(rec.c) or nil }
	end
	return out
end

-- readout(arg): see the head of this file. Returns { period, finance =
-- { header, columns, alias, sums (the n columns summed by carrier and
-- kind, interest) }, prev = { columns, header, from, to, sums, t1 (the 12
-- months before; from .. t1 nil unless all 24 months are there), why },
-- ring = { the bill ring's sums over the same months }, tables = { options,
-- card = { [option] }, t1, t2 = { [option] }, t3 = { [option] } (nil
-- without the lines), t4 (the indices and the fleet now) }, check,
-- shown (what the screen drew last, nil
-- until stage 3), live (the GUI reader's state, when this Lua state has
-- it), state (why the saved state could not be read, nil when it was),
-- why (why the finance table could not be read) }.
function M.readout(arg)
	local src = M.stateSource()
	local col = tonumber(src.now())
	local fin, why = live.readFinance(col)
	if type(arg) ~= "table" and arg ~= nil then
		local out = oneLine(tonumber(arg) or arg, src, fin, col)
		out.state, out.why = src.why, why
		return out
	end
	local withLines = not (type(arg) == "table" and arg.lines == false)
	local lines = false
	local n = stats.months(fin and fin.columns, fin and fin.current)
	if withLines and n <= 0 then lines = {} end
	if withLines and n > 0 then
		local from, to = live.span(col, n)
		local aging = src.aging()
		local veh = type(aging) == "table" and aging.veh or nil
		lines = {}
		for _, id in ipairs(live.lineIds()) do lines[#lines + 1] = live.readLine(id, from or 0, to or 0, veh) end
	end
	local prevFin, prevWhy = live.readPrevious(col, fin)
	local built = stats.build(live.input(fin, col, lines, src, live.vehicles(), prevFin))
	local prev = built.prev or {}
	built.lines = lines or nil
	local shown, shownAt = live.shown()
	return {
		period = built.period,
		finance = { header = fin and fin.header, columns = fin and fin.columns, alias = fin and fin.alias,
			current = fin and fin.current, sums = built.sums },
		prev = { columns = prevFin and prevFin.columns, header = prevFin and prevFin.header, from = prev.from, to = prev.to,
			sums = prev.sums, t1 = prev.t1, why = prevWhy },
		ring = built.ring,
		tables = { options = built.options, card = built.card, t1 = built.t1, t2 = built.t2, t3 = built.t3, t4 = built.t4 },
		lines = lines or nil,
		check = checks(built, fin),
		shown = shown,
		shownAt = shownAt,
		-- the GUI script's reader (its state on the shared table: this
		-- module's own copy may never have read), else this copy's
		live = live.reader() or live.status(),
		state = src.why,
		why = why,
	}
end

return M
