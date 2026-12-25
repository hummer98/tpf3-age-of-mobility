-- The guard of the booster step swap (swap.lua), by its result: once a game
-- month (emission_factors' game script), each industry the swap is for has
-- its EMISSION_EMITTER compared with two forecasts of the vanilla update,
-- with the swap working (the index without the booster step, x f) and
-- without it (with the step, x f: what the update gives when the swap does
-- not reach it, e.g. a later build reading the productivity some other
-- way). The swap is given up for the save (factors.GUARD_KEY, off) when an
-- industry looks unswapped two looks in a row; the update then gets the
-- factors with the step ratio everywhere.
-- The forecast copies the vanilla formula (emissions.script.tl 113-148 and
-- 174-216, build 40464: index = (1 + producing + boost + workers) x 0.5
-- when the output stocks are full, the subconstruction's levels lerped at
-- it, x the weight x ecoFactor x missionEmissionsScriptFactor; 40459-40462
-- put the weight on the index instead, a preview no longer handed out, and
-- stable 40444 has no weight, so both read the same there) only to
-- watch: what the update sends is still the vanilla update's own
-- (D-20261116-49). Telling the two shapes apart by the ratios of the
-- levels alone would not do: on stable 40444 pollution and noise rise
-- alike. A copy gone stale falls back where it should not: the harm is
-- pollution cut more than the level says, not less.
-- Not counted: industries whose two forecasts are within TOL (idle, no
-- booster step in the engine's answer), full output stocks (the halved
-- index, not measured in game), parts that cannot be read.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- how far apart the two forecasts must be to tell them apart, and how far
-- a value may be off the swapped forecast (a share of it)
M.TOL = 0.10
-- looks in a row an industry looks unswapped before the swap is given up:
-- one look may fall on a cargo running out or right after a load, while
-- the workers' views (wrap.REFRESH_S) and the factors (industry_upgrades,
-- every few seconds) catch up
M.STRIKES = 2
-- industries whose values the record keeps (inspect)
M.KEEP = 8
-- industries looked at a month at most (each a few component reads)
M.MAX_LOOK = 200
-- the formula the forecast copies, kept in the record (formula): a record
-- written with another one is dropped, off and streak with it, so an off
-- a stale copy raised (40459-40462's weight on the index, on a 40464
-- engine) does not stay in the save. 2: build 40464's.
M.FORMULA = 2

local ISU = "::/game_mechanics/industries/industry_spawn_util.tl"
local META = "::/game_mechanics/emission/emission_metadata.tl"

-- per Lua state: the modules read (false: not there)
local cache = {}

function M.reset()
	cache = {}
end

local function clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

-- noise and pollution of a subconstruction's levels ({ { noise,
-- pollution }, ... }, idle first) at an emission index, as the vanilla
-- update reads them: the entry at floor(index) clamped to the list, lerped
-- towards the next one by the fraction (an index below 1 keeps its
-- fraction: 0.91 is idle 91% of the way to producing). nil when the entry
-- lacks either.
function M.at(levels, idx)
	local n = type(levels) == "table" and #levels or 0
	if n == 0 or type(idx) ~= "number" then return nil end
	local s = idx % 1
	local a = clamp(math.floor(idx), 1, n)
	local cur = levels[a]
	if type(cur) ~= "table" or cur.noise == nil or cur.pollution == nil then return nil end
	local noise, pollution = cur.noise, cur.pollution
	if s ~= 0 then
		local b = clamp(a + 1, 1, n)
		local nx = levels[b]
		if b ~= a and type(nx) == "table" and nx.noise ~= nil and nx.pollution ~= nil then
			noise = cur.noise + (nx.noise - cur.noise) * s
			pollution = cur.pollution + (nx.pollution - cur.pollution) * s
		end
	end
	return noise, pollution
end

-- The two forecasts of an industry's summed emission: effP, effQ (the
-- swap working) and notP, notQ (the booster step counted), from its
-- subconstructions' levels (levelsList), the engine's productivity answer
-- (info: producing, boostFromRule, boostFromPersonCapacity), full output
-- stocks, the weight (1 where the build has none), the factor f handed to
-- the swapped update and missionEmissionsScriptFactor. nil without levels.
-- The weight scales the output, not the index (build 40464): the step
-- stays on the level, a big industry emits past the last level's value.
function M.predict(levelsList, info, full, weight, f, mef)
	info = type(info) == "table" and info or {}
	local p = info.producing == true
	local base = 1 + (p and 1 or 0) + ((p and info.boostFromPersonCapacity == true) and 1 or 0)
	local step = (p and info.boostFromRule == true) and 1 or 0
	local scale = full and 0.5 or 1
	local k = (tonumber(weight) or 1) * (tonumber(f) or 1) * (tonumber(mef) or 1)
	local out = { effP = 0, effQ = 0, notP = 0, notQ = 0, idxEff = base * scale, idxNot = (base + step) * scale }
	local any = false
	for _, levels in ipairs(type(levelsList) == "table" and levelsList or {}) do
		local n1, p1 = M.at(levels, out.idxEff)
		local n2, p2 = M.at(levels, out.idxNot)
		if n1 and n2 then
			any = true
			out.effP, out.effQ = out.effP + p1 * k, out.effQ + n1 * k
			out.notP, out.notQ = out.notP + p2 * k, out.notQ + n2 * k
		end
	end
	return any and out or nil
end

-- "off": pollution or noise, where the forecasts are told apart, is more
-- than TOL off the swapped one and nearer the unswapped one; "ok": none
-- is; "same": neither can be told apart; "unreadable": no values
function M.judge(p, q, pred)
	if type(pred) ~= "table" or type(p) ~= "number" or type(q) ~= "number" then return "unreadable" end
	local told, off = false, false
	for _, m in ipairs({ { p, pred.effP, pred.notP }, { q, pred.effQ, pred.notQ } }) do
		local a, eff, nt = m[1], m[2], m[3]
		local d = math.abs(nt - eff)
		if d > M.TOL * math.abs(eff) and d > 1e-9 then
			told = true
			local da = math.abs(a - eff)
			if da > M.TOL * math.abs(eff) and math.abs(a - nt) < da then off = true end
		end
	end
	if not told then return "same" end
	return off and "off" or "ok"
end

local function module(path)
	if cache[path] == nil then
		local ok, m = pcall(ug_require, path)
		cache[path] = ok and type(m) == "table" and m or false
	end
	return cache[path] or nil
end

-- The weight of the 40459 update (getStockListSizeFactor / the economy's
-- defaultIndustryProductivity; emissions.script.tl 211-214, build 40464).
-- Stable 40444 has neither the weight nor industry_spawn_util.tl: 1 when
-- the module is not there (D-20261212-12). The mod's view of the state
-- always says normalizeEmissionsOnProductivity (factors.view).
local function weightOf(sl)
	local isu = module(ISU)
	if not isu or type(isu.getStockListSizeFactor) ~= "function" then return 1 end
	local ok, w = pcall(function()
		local rep = api.res.economyRep
		local eco = rep.get(rep.find(api.res.getBaseConfig().economyId))
		local dip = tonumber(eco.defaultIndustryProductivity)
		if not dip or dip <= 0 then return 1 end
		return isu.getStockListSizeFactor(sl) / dip
	end)
	return ok and tonumber(w) or 1
end

-- The levels of a subconstruction (emission_metadata, as the update reads
-- them) as a plain list; nil when they cannot be read
local function levelsOf(sub)
	local meta = module(META)
	if not meta then return nil end
	local sc = engine.getComp(sub, api.type.ComponentType.SUBCONSTRUCTION)
	if not sc then return nil end
	local ok, out = pcall(function()
		local m = meta.subconstructionInstance.get(sc.metadata)
		if m == nil then return nil end
		local list = {}
		for i = 1, #m do list[i] = { noise = tonumber(m[i].noise), pollution = tonumber(m[i].pollution) } end
		return list
	end)
	return ok and out or nil
end

-- One industry the swap is for, f its swapped factor: { e, verdict, p, q
-- (EMISSION_EMITTER summed over its construction), effP, effQ, notP, notQ }.
-- Read in the game script's Lua state, where the engine's own
-- getIndustryProductivityInfo answers (the swap is in place only inside
-- the emissions update, and inactive outside it).
function M.read(industry, f)
	local r = { e = industry }
	local ok, err = pcall(function()
		local info = api.engine.util.industry.getIndustryProductivityInfo(industry)
		local i = { producing = info.producing == true, boostFromRule = info.boostFromRule == true,
			boostFromPersonCapacity = info.boostFromPersonCapacity == true }
		local sl = api.engine.getComponent(industry, api.type.ComponentType.STOCK_LIST)
		local outEnum = api.type.enum.StockListType.OutputStock
		local cap, used, has = 0, 0, false
		for k, s in ipairs(engine.vec(sl.stocks)) do
			if s.type == outEnum then
				cap = cap + s.capacity
				used = used + api.engine.system.simEntityAtStockSystem.getStockCount(industry, k - 1)
				has = true
			end
		end
		if has and cap == used then r.verdict = "full"; return end
		local con = api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(industry)
		local c = api.engine.getComponent(con, api.type.ComponentType.CONSTRUCTION)
		local list, p, q = {}, 0, 0
		for _, sub in ipairs(engine.vec(c.subconstructions)) do
			local em = engine.getComp(sub, api.type.ComponentType.EMISSION_EMITTER)
			if em then
				p, q = p + em.pollutionPower, q + em.noisePower
				local lv = levelsOf(sub)
				if lv == nil then error("no emission levels for subconstruction " .. tostring(sub)) end
				list[#list + 1] = lv
			end
		end
		local mef = api.res.getBaseConfig().advancedOptions.missionEmissionsScriptFactor
		local pred = M.predict(list, i, false, weightOf(sl), f, mef)
		r.p, r.q = p, q
		if pred then r.effP, r.effQ, r.notP, r.notQ = pred.effP, pred.effQ, pred.notP, pred.notQ end
		r.verdict = M.judge(p, q, pred)
	end)
	if not ok then r.verdict, r.why = "unreadable", tostring(err) end
	return r
end

-- The industries the swap is for (targets: { [industry] = true }, f from
-- map, the swapped factors), read in order of their numbers, MAX_LOOK at
-- most.
function M.look(targets, map)
	local list = {}
	for e in pairs(type(targets) == "table" and targets or {}) do list[#list + 1] = e end
	table.sort(list)
	local out = {}
	for i = 1, math.min(#list, M.MAX_LOOK) do
		local e = list[i]
		out[i] = M.read(e, type(map) == "table" and map[e] or 1)
	end
	return out, #list
end

local function num(x)
	return type(x) == "number" and string.format("%.4g", x) or tostring(x)
end

-- A saved record as it counts now: nil when it is not a table or was
-- written for another formula than M.FORMULA (no formula: before the mark,
-- 40459-40462's copy). Every reader of off goes through here.
function M.current(rec)
	if type(rec) ~= "table" or rec.formula ~= M.FORMULA then return nil end
	return rec
end

-- whether rec is a record of another formula (it is there, but dropped)
function M.stale(rec)
	return type(rec) == "table" and rec.formula ~= M.FORMULA
end

-- The next record from the last (prev, factors.GUARD_KEY's) and a month's
-- results (M.look). Returns it and whether this look gave the swap up.
-- record: formula (M.FORMULA), off, why, offMonth, streak (looks in a row
-- with an industry off), month, last = { month, targets, counted (ok +
-- off), off, ok, same, full, unreadable (how many of each), industries
-- (KEEP of them, those off first: the values compared) }. A prev of
-- another formula starts over (M.current).
function M.check(prev, results, month, targets)
	prev = M.current(prev) or {}
	local rec = { formula = M.FORMULA, off = prev.off, why = prev.why, offMonth = prev.offMonth, streak = tonumber(prev.streak) or 0, month = month }
	if rec.off then rec.last = prev.last; return rec, false end
	results = type(results) == "table" and results or {}
	local last = { month = month, targets = targets or #results, counted = 0, off = 0, ok = 0, same = 0, full = 0, unreadable = 0, industries = {} }
	local first
	for _, r in ipairs(results) do
		local v = r.verdict
		if last[v] ~= nil then last[v] = last[v] + 1 end
		if v == "ok" or v == "off" then last.counted = last.counted + 1 end
		if v == "off" and not first then first = r end
	end
	for _, want in ipairs({ "off", "ok", "same", "full", "unreadable" }) do
		for _, r in ipairs(results) do
			if r.verdict == want and #last.industries < M.KEEP then
				last.industries[#last.industries + 1] = { e = r.e, verdict = r.verdict, p = r.p, q = r.q,
					effP = r.effP, effQ = r.effQ, notP = r.notP, notQ = r.notQ, why = r.why }
			end
		end
	end
	rec.last = last
	rec.streak = last.off > 0 and rec.streak + 1 or 0
	if rec.streak < M.STRIKES then return rec, false end
	rec.off, rec.offMonth = true, month
	rec.why = string.format("industry %s: pollution %s noise %s, swapped %s / %s, not swapped %s / %s (%d looks in a row)",
		tostring(first and first.e), num(first and first.p), num(first and first.q), num(first and first.effP),
		num(first and first.effQ), num(first and first.notP), num(first and first.notQ), rec.streak)
	return rec, true
end

return M
