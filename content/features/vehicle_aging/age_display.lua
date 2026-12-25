-- The age vanilla's windows show follows the powered vehicles
-- (D-20261216-12). Vanilla's age of a consist is that of its oldest part
-- (gui/line_vehicle_mgmt/vehicle_util.tl getMinPurchaseTimeAndLifespan),
-- so a train with a new locomotive and old wagons read as old in the
-- statistics' vehicle table and the line window (and UI Overhaul's rows,
-- which ask the same function), while this feature ages it by its powered
-- parts (D-20261215-07) and its card shows the locomotive's age.
--
-- How: getMinPurchaseTimeAndLifespan is wrapped in vehicle_util's module
-- table, from age_display.script.lua's prepare (the GUI's react state, as
-- vehicle_emissions' shop wraps vehicle_store_util). Every caller reads
-- the function from the table at each call (vanilla's getAge, line_eow,
-- statistic_vehicles; UI Overhaul's lvm_rows, line_vehicles,
-- statistics_vehicles), so this one function is enough; getAge is not
-- wrapped (it would be twice). The answer is { purchaseTime, lifespan }
-- of the card's bar part (model.displayPart). Vanilla's own function
-- answers whenever that part cannot be told (the consist not narrowed to
-- powered parts, nothing readable), the feature is off, or anything here
-- fails: the age shown is never worse than vanilla's. Wagons' purchase
-- times and the ageing itself are not touched.
--
-- Pure: vehicle_util, the parts' reader and the model come as arguments.
local M = {}

M.PREFIX = "[AgeOfMobility] vehicle_aging: "
-- a marker on vanilla's module table: a second prepare in the same Lua
-- state does not wrap again, it sets the switch the wrapped function reads
M.MARK = "__aomAgeDisplay"
M.FN = "getMinPurchaseTimeAndLifespan"

-- While the switch is still open (deferred: neither the params nor the
-- saved state could be read at prepare), the wrapped function reads it
-- again at its first call and then at every RETRY_CALLS-th: the
-- statistics table calls it for every vehicle at each sort, and a read
-- per call would cost two engine reads each time.
M.RETRY_CALLS = 200

-- what this Lua state did and does, for the readout (vehicle_eow.script.lua
-- sends it with its read; docs/vehicle_aging_ingame.md 0b). pending: the
-- switch is still open; deferred: this load's prepare left it open (read
-- later); source: where it was read ("params", "saved state"; "deferred"
-- while open)
local stats = { installed = false, on = nil, pending = false, deferred = false, source = nil, reason = nil, calls = 0, aom = 0, vanilla = {}, errors = 0 }
-- error kinds already logged (one line each)
local logged = {}

local function say(fn, line)
	if fn then pcall(fn, line) end
end

-- A copy of the counts: { installed, on, pending, deferred, source, reason, calls,
-- aom, vanilla = { [why] = n }, errors }.
function M.report()
	local v = {}
	for k, n in pairs(stats.vanilla) do v[k] = n end
	return { installed = stats.installed, on = stats.on, pending = stats.pending, deferred = stats.deferred, source = stats.source,
		reason = stats.reason, calls = stats.calls, aom = stats.aom, vanilla = v, errors = stats.errors }
end

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

local function fallback(why)
	stats.vanilla[why] = (stats.vanilla[why] or 0) + 1
end

local function failed(kind, err, sayFn)
	stats.errors = stats.errors + 1
	if logged[kind] then return end
	logged[kind] = true
	say(sayFn, M.PREFIX .. "a vehicle's age shown as vanilla's after an error (" .. kind .. "): " .. tostring(err))
end

local function followLine(sayFn, source)
	say(sayFn, M.PREFIX .. "vanilla's vehicle ages follow the powered vehicles (" .. tostring(source) .. ")")
end

-- the part for tv, or nil and why (model.displayPart)
local function pick(deps, tv)
	return deps.model.displayPart(deps.parts.partsOf(tv))
end

-- the open switch read again (mark.readEnabled: on, source); a reader
-- that raises or still cannot tell leaves it open. Once read it is kept:
-- on, AoM's ages; off, vanilla's function for good (in this Lua state,
-- until the next prepare)
local function settle(mark, sayFn)
	local ok, on, source = pcall(mark.readEnabled)
	if not ok or on == nil then return end
	mark.on, mark.source = on == true, source
	stats.on, stats.pending, stats.source = mark.on, false, source
	if mark.on then
		stats.reason = nil
		followLine(sayFn, "deferred, " .. tostring(source))
	else
		stats.reason = "off"
		say(sayFn, M.PREFIX .. "vanilla's vehicle ages left as vanilla's: off (deferred, " .. tostring(source) .. ")")
	end
end

local function wrap(util, mark, deps, sayFn)
	local original = mark.original
	util[M.FN] = function(tv, ...)
		stats.calls = stats.calls + 1
		if mark.on == nil then
			mark.waited = (mark.waited or 0) + 1
			if mark.waited % M.RETRY_CALLS == 1 or M.RETRY_CALLS <= 1 then settle(mark, sayFn) end
			if mark.on == nil then
				fallback("pending")
				return original(tv, ...)
			end
		end
		if not mark.on then
			fallback("off")
			return original(tv, ...)
		end
		local ok, d, why = pcall(pick, deps, tv)
		if not ok then
			failed("parts", d, sayFn)
			return original(tv, ...)
		end
		if d == nil then
			fallback(why or "not readable")
			return original(tv, ...)
		end
		local buy, life = type(d) == "table" and num(d.purchase) or nil, type(d) == "table" and num(d.lifespan) or nil
		if not buy or not life or life <= 0 then
			failed("answer", "not a part's purchase and lifespan", sayFn)
			return original(tv, ...)
		end
		stats.aom = stats.aom + 1
		return { buy, life }
	end
end

-- deps: { util = vanilla's vehicle_util table, enabled = the feature's
-- switch (true / false; nil: not readable), source = where it was read
-- ("params", "saved state"), readEnabled = optional function () -> on,
-- source (nil: still not readable) to read it again later, parts = a
-- parts reader (parts.lua new()), model = vehicle_aging/model.lua }.
-- say(line): the log. One line per call: wrapped, deferred, or why not.
-- Not readable with no way to read it later counts as off (D-20261216-12
-- plan, filled point 4); with readEnabled the function is wrapped with
-- the switch open (vanilla's answers until it is read, change 4 of the
-- plan's record): a game with the feature off must keep vanilla's ages,
-- so the doubt goes to vanilla's side either way.
function M.install(deps, sayFn)
	if type(deps) ~= "table" then return false end
	local function leave(reason, from)
		stats.reason = reason
		say(sayFn, M.PREFIX .. "vanilla's vehicle ages left as vanilla's: " .. reason .. (from and (" (" .. from .. ")") or ""))
		return false
	end
	local util = deps.util
	if type(util) ~= "table" then return leave("vehicle_util not loaded") end
	local on = deps.enabled
	local source = deps.source or "params"
	local defer = on == nil and type(deps.readEnabled) == "function"
	local mark = util[M.MARK]
	if type(mark) ~= "table" then
		if on == nil and not defer then return leave("settings not readable") end
		if on == false then
			stats.on, stats.source = false, source
			return leave("off", source)
		end
		if type(util[M.FN]) ~= "function" then return leave("function missing") end
		mark = { original = util[M.FN] }
		util[M.MARK] = mark
		wrap(util, mark, deps, sayFn)
		stats.installed = true
	end
	-- wrapped now or by an earlier prepare in this Lua state: the switch
	mark.readEnabled, mark.waited = deps.readEnabled, 0
	if defer then
		mark.on, mark.source = nil, "deferred"
		stats.on, stats.pending, stats.deferred, stats.source, stats.reason = nil, true, true, "deferred", nil
		say(sayFn, M.PREFIX .. "vanilla's vehicle ages: switch deferred (settings not readable yet; vanilla's ages until they are)")
		return true
	end
	mark.on, mark.source = on == true, source
	stats.on, stats.pending, stats.deferred, stats.source = mark.on, false, false, source
	if on == nil then return leave("settings not readable") end
	if on == false then return leave("off", source) end
	stats.reason = nil
	followLine(sayFn, source)
	return true
end

-- The GUI script's side (vehicle_aging.lua F.gui.handleEvent): the last
-- report the vehicle window's read brought from the react state (its
-- M.report()), with the game time it came at, for the read-only readout,
-- which cannot read the react state itself. nil before the window was
-- first opened in this load (and with the feature off: its GUI side does
-- not run). A read without a report keeps the last.
local last = nil

function M.remember(d, at)
	if type(d) ~= "table" then return end
	local out = {}
	for _, k in ipairs({ "installed", "on", "pending", "deferred", "source", "reason", "calls", "aom", "errors" }) do
		local ok, v = pcall(function() return d[k] end)
		if ok then out[k] = v end
	end
	out.vanilla = {}
	local okV, v = pcall(function() return d.vanilla end)
	if okV and type(v) == "table" then
		for k, n in pairs(v) do out.vanilla[k] = n end
	end
	out.at = at
	last = out
end

-- a copy of the last report (M.remember), nil when none came yet
function M.lastReport()
	if last == nil then return nil end
	local out = {}
	for k, v in pairs(last) do out[k] = v end
	out.vanilla = {}
	for k, n in pairs(last.vanilla) do out.vanilla[k] = n end
	return out
end

-- Whether the game script has vehicle_aging on, from AoM's saved game
-- script state (st: the whole table; core.on is the core's bookkeeping of
-- the switches, core/dispatch.lua). nil when nothing is recorded: the
-- second way of prepare when getModParams cannot be read there.
function M.onFromGameState(st)
	local core = type(st) == "table" and st.core or nil
	local on = type(core) == "table" and core.on or nil
	if type(on) ~= "table" or next(on) == nil then return nil end
	return on.vehicle_aging == true
end

return M
