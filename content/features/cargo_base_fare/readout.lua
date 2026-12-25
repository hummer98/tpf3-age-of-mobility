-- The read-only readout of cargo_base_fare for the remote probe's eval
-- (D-20261130-15; how to call it: docs/cargo_base_fare_ingame.md):
-- nothing is written and no event is sent, so it also works in a player's
-- game, with no command sent before. It reads the settings from the mod
-- params and the counts from the game script's saved state: a worker's
-- buffer reaches the state within seconds (FLUSH_SECS), so the last
-- seconds may be missing.
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local fare = require "hummer_age_of_mobility::/features/cargo_base_fare/fare.lua"

local M = {}

-- AoM's game script as the engine names it (vehicle_aging/readout.lua)
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"
M.ID = "cargo_base_fare"
-- the handler times core/perf.lua keeps, by feature: this one and the one
-- the e2e compares it with (E5)
M.PERF_FEATURES = { "cargo_base_fare", "cargo_freshness" }
M.PERF_KIND = "event:OnCalcTicketPrice"

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v then return nil end
	return v
end

-- the whole saved state of AoM's game script, or nil and why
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

-- on and F from the game's mod params; nil and why when unreadable
local function settings()
	local ok, all = pcall(function() return api.engine.config.getModParams() end)
	if not ok or type(all) ~= "table" then return nil, "params unreadable" end
	local okF, f = pcall(require, registry.modulePath(M.ID))
	if not okF or type(f) ~= "table" then return nil, "feature unreadable" end
	local o = registry.options({ f }, all[registry.MOD_ID])[M.ID]
	return o
end

-- a copy of a stats table with only numbers, plus the average multiplier
local function stats(c)
	if type(c) ~= "table" then return nil end
	local out = {}
	for k, v in pairs(c) do
		if num(v) then out[k] = num(v) end
	end
	local charged = out.charged or 0
	if charged > 0 then out.mulAvg = (out.mulSum or 0) / charged end
	return out
end

-- Everything in one table:
--   on, F (1900 money), km (F as the distance it is worth at fare.RATE),
--   params (why the settings could not be read);
--   month, cur (the open month), total (since switched on), summary
--   (the closed month: { month, v }), seen (simEntities kept);
--   recent: the last items, oldest first, { sim, sl, line, base, mul,
--   dest, t (game ms), charge = base x (mul - 1): F for a charged item };
--   perf: [month] = { [feature] = { n, us, max } } of the fare handler
--   (core/perf.lua, while perf_meter is on); state: why the saved state
--   could not be read.
function M.inspect()
	local out = {}
	local o, why = settings()
	if o then
		out.on = o.enabled == true
		out.F = num(o.amount)
		if out.F then out.km = out.F / fare.RATE / 1000 end
	else
		out.params = why
	end
	local r, whyS = root()
	if not r then
		out.state = whyS
		return out
	end
	local s = type(r.f) == "table" and r.f[M.ID] or nil
	if type(s) ~= "table" then
		out.state = "no " .. M.ID .. " slice"
	else
		out.month = num(s.month)
		out.cur, out.total = stats(s.cur), stats(s.total)
		if type(s.month_summary) == "table" then
			out.summary = { month = num(s.month_summary.month), v = stats(s.month_summary.v) }
		end
		out.seen = type(s.seen) == "table" and #s.seen or 0
		out.recent = {}
		for _, e in ipairs(type(s.recent) == "table" and s.recent or {}) do
			if type(e) == "table" then
				local base, mul = num(e.base), num(e.mul)
				out.recent[#out.recent + 1] = { sim = e.sim, sl = num(e.sl), line = num(e.line), base = base, mul = mul,
					dest = e.dest, t = num(e.t), charge = base and mul and base * (mul - 1) or nil }
			end
		end
	end
	local months = type(r.core) == "table" and type(r.core.perf) == "table" and r.core.perf.months or nil
	if type(months) == "table" then
		out.perf = {}
		for month, m in pairs(months) do
			local b = type(m) == "table" and m.b or nil
			local row = {}
			for _, id in ipairs(M.PERF_FEATURES) do
				local e = type(b) == "table" and type(b[id]) == "table" and b[id][M.PERF_KIND] or nil
				if type(e) == "table" then row[id] = { n = num(e.n), us = num(e.us), max = num(e.max) } end
			end
			out.perf[month] = row
		end
	end
	return out
end

return M
